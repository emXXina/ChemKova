// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { DatabaseSync } from 'node:sqlite';

export const TYPES = ['feature', 'improvement', 'bug', 'task', 'epic'];
export const STATUSES = ['new', 'considering', 'planned', 'progress', 'done', 'duplicate', 'declined'];
export const OPEN = ['new', 'considering', 'planned', 'progress'];
// Duplicate is set only by merging.
export const EDIT_STATUSES = STATUSES.filter((s) => s !== 'duplicate');

const SCHEMA = `
CREATE TABLE IF NOT EXISTS milestones (
  id INTEGER PRIMARY KEY,
  version TEXT NOT NULL UNIQUE,
  closed_at TEXT,
  changelog TEXT
);
CREATE TABLE IF NOT EXISTS items (
  id INTEGER PRIMARY KEY,
  type TEXT NOT NULL,
  status TEXT,
  title TEXT NOT NULL,
  body TEXT NOT NULL DEFAULT '',
  lang TEXT,
  source TEXT NOT NULL DEFAULT 'site',
  milestone_id INTEGER REFERENCES milestones(id),
  parent_id INTEGER REFERENCES items(id),
  duplicate_of INTEGER REFERENCES items(id),
  declined_reason TEXT NOT NULL DEFAULT '',
  notes TEXT NOT NULL DEFAULT '',
  is_public INTEGER NOT NULL DEFAULT 1,
  hidden INTEGER NOT NULL DEFAULT 0,
  hold_reason TEXT,
  sort_order REAL NOT NULL DEFAULT 0,
  submitter TEXT,
  github_issue INTEGER,
  done_version TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS voters (
  id TEXT PRIMARY KEY,
  first_seen TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS votes (
  item_id INTEGER NOT NULL REFERENCES items(id),
  voter TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (item_id, voter)
);
CREATE TABLE IF NOT EXISTS comments (
  id INTEGER PRIMARY KEY,
  item_id INTEGER NOT NULL REFERENCES items(id),
  body TEXT NOT NULL,
  by_owner INTEGER NOT NULL DEFAULT 0,
  hidden INTEGER NOT NULL DEFAULT 0,
  hold_reason TEXT,
  voter TEXT,
  created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS outbox (
  id INTEGER PRIMARY KEY,
  to_addr TEXT NOT NULL,
  subject TEXT NOT NULL,
  body TEXT NOT NULL,
  created_at TEXT NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  last_error TEXT,
  sent_at TEXT
);
CREATE TABLE IF NOT EXISTS attachments (
  id INTEGER PRIMARY KEY,
  item_id INTEGER NOT NULL REFERENCES items(id),
  comment_id INTEGER REFERENCES comments(id),
  kind TEXT NOT NULL,
  name TEXT NOT NULL,
  mime TEXT NOT NULL,
  size INTEGER NOT NULL,
  file TEXT NOT NULL,
  shown INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS events (
  id INTEGER PRIMARY KEY,
  item_id INTEGER NOT NULL REFERENCES items(id),
  status TEXT,
  milestone TEXT,
  merged INTEGER,
  part INTEGER,
  part_change TEXT,
  created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS commits (
  hash TEXT PRIMARY KEY,
  date TEXT NOT NULL,
  subject TEXT NOT NULL,
  looked_up_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS github_closings (
  id INTEGER PRIMARY KEY,
  item_id INTEGER,
  issue INTEGER NOT NULL,
  body TEXT NOT NULL,
  reason TEXT NOT NULL,
  commented INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  last_error TEXT,
  sent_at TEXT
);
CREATE TABLE IF NOT EXISTS meta (
  key TEXT PRIMARY KEY,
  value TEXT
);
CREATE INDEX IF NOT EXISTS votes_by_voter ON votes(voter);
CREATE INDEX IF NOT EXISTS comments_by_item ON comments(item_id);
CREATE INDEX IF NOT EXISTS events_by_item ON events(item_id);
CREATE INDEX IF NOT EXISTS items_by_issue ON items(github_issue);
`;

export function semverCompare(a, b) {
  const pa = a.split('.').map(Number);
  const pb = b.split('.').map(Number);
  for (let i = 0; i < 3; i++) {
    if ((pa[i] || 0) !== (pb[i] || 0)) return (pa[i] || 0) - (pb[i] || 0);
  }
  return 0;
}

export function openDatabase(path) {
  const db = new DatabaseSync(path);
  db.exec('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000;');
  db.exec(SCHEMA);
  // Private and hidden were one thing to visitors, so they became one: hidden.
  db.exec('UPDATE items SET hidden = 1, is_public = 1 WHERE is_public = 0');
  // Merges became events of their own.
  if (!db.prepare('PRAGMA table_info(events)').all().some((c) => c.name === 'merged')) {
    db.exec('ALTER TABLE events ADD COLUMN merged INTEGER');
  }
  // So did items joining and leaving projects.
  if (!db.prepare('PRAGMA table_info(events)').all().some((c) => c.name === 'part')) {
    db.exec('ALTER TABLE events ADD COLUMN part INTEGER; ALTER TABLE events ADD COLUMN part_change TEXT');
  }
  // The version and system went into a bug report's own text, so their columns went.
  const columns = db.prepare('PRAGMA table_info(items)').all().map((c) => c.name);
  for (const unused of ['version', 'platform']) {
    if (columns.includes(unused)) db.exec(`ALTER TABLE items DROP COLUMN ${unused}`);
  }
  // A project has no status of its own, so the column that held one for every item may be empty.
  // SQLite can't loosen NOT NULL in place, so the table is built again under the schema above, the
  // way its documentation describes, keeping every row and ID.
  if (db.prepare('PRAGMA table_info(items)').all().find((c) => c.name === 'status').notnull) rebuildItems(db);
  // Nor a milestone or a release it was done in; merging alone still marks one a duplicate.
  db.exec(`UPDATE items SET status = NULL, milestone_id = NULL, done_version = NULL
    WHERE type = 'epic' AND (status IS NULL OR status != 'duplicate')
    AND (status IS NOT NULL OR milestone_id IS NOT NULL OR done_version IS NOT NULL)`);
  // Again, as rebuilding the table drops its indexes.
  db.exec('CREATE INDEX IF NOT EXISTS items_by_issue ON items(github_issue)');
  return new Store(db);
}

function rebuildItems(db) {
  const create = /CREATE TABLE IF NOT EXISTS items \(([\s\S]*?)\n\);/.exec(SCHEMA)[1];
  const columns = db.prepare('PRAGMA table_info(items)').all().map((c) => c.name).join(', ');
  db.exec('PRAGMA foreign_keys = OFF');
  try {
    db.exec('BEGIN');
    try {
      db.exec(`CREATE TABLE items_new (${create}\n);
        INSERT INTO items_new (${columns}) SELECT ${columns} FROM items;
        DROP TABLE items;
        ALTER TABLE items_new RENAME TO items;`);
      if (db.prepare('PRAGMA foreign_key_check').all().length) throw new Error('Rebuilding the items table broke a reference.');
      db.exec('COMMIT');
    } catch (e) {
      db.exec('ROLLBACK');
      throw e;
    }
  } finally {
    db.exec('PRAGMA foreign_keys = ON');
  }
}

export class Store {
  constructor(db) {
    this.db = db;
    this.q = (sql) => db.prepare(sql);
  }

  transaction(fn) {
    this.db.exec('BEGIN');
    try {
      const result = fn();
      this.db.exec('COMMIT');
      return result;
    } catch (e) {
      this.db.exec('ROLLBACK');
      throw e;
    }
  }

  // Items

  createItem(fields, now) {
    const max = this.q('SELECT COALESCE(MAX(sort_order), 0) AS m FROM items').get().m;
    const row = {
      type: 'feature', status: 'new', body: '', lang: null, source: 'site',
      is_public: 1, hidden: 0, hold_reason: null,
      submitter: null, milestone_id: null, parent_id: null, github_issue: null,
      ...fields,
    };
    if (row.type === 'epic') Object.assign(row, { status: null, milestone_id: null });
    const info = this.q(`INSERT INTO items (type, status, title, body, lang, source,
        is_public, hidden, hold_reason, submitter, milestone_id, parent_id, github_issue, sort_order, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(
      row.type, row.status, row.title, row.body, row.lang, row.source,
      row.is_public, row.hidden, row.hold_reason, row.submitter, row.milestone_id, row.parent_id,
      row.github_issue, max + 1, now, now);
    return Number(info.lastInsertRowid);
  }

  item(id) {
    return this.q('SELECT * FROM items WHERE id = ?').get(id);
  }

  githubItems() {
    return this.q("SELECT * FROM items WHERE source = 'github' AND github_issue IS NOT NULL ORDER BY id").all();
  }

  itemByIssue(issue) {
    return this.q('SELECT * FROM items WHERE github_issue = ?').get(issue);
  }

  updateItem(id, fields, now) {
    const keys = Object.keys(fields);
    if (!keys.length) return;
    const sets = keys.map((k) => `${k} = ?`).join(', ');
    this.q(`UPDATE items SET ${sets}, updated_at = ? WHERE id = ?`).run(...keys.map((k) => fields[k]), now, id);
  }

  // Every item with its vote count, and for an epic how many items it has and how many are done.
  allItems() {
    const items = this.q(`SELECT i.*, m.version AS milestone, m.closed_at AS milestone_closed,
        (SELECT COUNT(*) FROM votes v WHERE v.item_id = i.id) AS votes
        FROM items i LEFT JOIN milestones m ON m.id = i.milestone_id`).all();
    const byId = new Map(items.map((i) => [i.id, i]));
    for (const epic of items.filter((i) => i.type === 'epic')) {
      const children = items.filter((c) => c.parent_id === epic.id && !['duplicate', 'declined'].includes(c.status));
      epic.parts = children;
      epic.children = children.length;
      epic.children_done = children.filter((c) => c.status === 'done').length;
    }
    return { items, byId };
  }

  children(id) {
    return this.q('SELECT * FROM items WHERE parent_id = ? ORDER BY sort_order').all(id);
  }

  mergedInto(id) {
    return this.q('SELECT * FROM items WHERE duplicate_of = ? ORDER BY id').all(id);
  }

  // Moves the votes of `from` to `to`, where someone who voted for both counts once. The merged
  // item keeps its text, files and comments, and shows in `to`'s timeline from the time of the merge.
  merge(from, to, now) {
    this.transaction(() => {
      this.q(`INSERT OR IGNORE INTO votes (item_id, voter, created_at)
          SELECT ?, voter, created_at FROM votes WHERE item_id = ?`).run(to, from);
      this.q('DELETE FROM votes WHERE item_id = ?').run(from);
      this.q('UPDATE items SET duplicate_of = ? WHERE duplicate_of = ?').run(to, from);
      this.q('UPDATE events SET item_id = ? WHERE item_id = ? AND merged IS NOT NULL').run(to, from);
      this.updateItem(from, { status: 'duplicate', duplicate_of: to }, now);
      this.addEvent(to, { merged: from }, now);
    });
  }

  // Swaps the item's place with its neighbour among `ids`, the list it is shown in.
  move(id, ids, direction) {
    const at = ids.indexOf(id);
    const other = ids[direction === 'up' ? at - 1 : at + 1];
    if (at < 0 || other === undefined) return;
    const a = this.item(id).sort_order;
    const b = this.item(other).sort_order;
    this.transaction(() => {
      this.q('UPDATE items SET sort_order = ? WHERE id = ?').run(b, id);
      this.q('UPDATE items SET sort_order = ? WHERE id = ?').run(a, other);
    });
  }

  // Gives the items of a list, in their new order, the places they held among themselves.
  reorder(ids) {
    const rows = ids.map((id) => this.item(id));
    if (!rows.length || rows.some((r) => !r) || new Set(ids).size !== ids.length) return;
    const places = rows.map((r) => r.sort_order).sort((a, b) => a - b);
    const set = this.q('UPDATE items SET sort_order = ? WHERE id = ?');
    this.transaction(() => { ids.forEach((id, i) => set.run(places[i], id)); });
  }

  // Votes

  vote(itemId, voter, on, now) {
    this.q('INSERT OR IGNORE INTO voters (id, first_seen) VALUES (?, ?)').run(voter, now);
    if (on) this.q('INSERT OR IGNORE INTO votes (item_id, voter, created_at) VALUES (?, ?, ?)').run(itemId, voter, now);
    else this.q('DELETE FROM votes WHERE item_id = ? AND voter = ?').run(itemId, voter);
  }

  votedBy(voter) {
    return this.q('SELECT item_id FROM votes WHERE voter = ?').all(voter).map((r) => r.item_id);
  }

  votesWithVoters(itemId) {
    return this.q(`SELECT v.created_at, v.voter, w.first_seen FROM votes v
        JOIN voters w ON w.id = v.voter WHERE v.item_id = ? ORDER BY v.created_at`).all(itemId);
  }

  removeVotes(itemId, voters) {
    const del = this.q('DELETE FROM votes WHERE item_id = ? AND voter = ?');
    this.transaction(() => { for (const v of voters) del.run(itemId, v); });
  }

  // Submissions from one browser in the last minutes, for the hold rules.
  recentSubmissions(voter, since) {
    return this.q('SELECT COUNT(*) AS n FROM items WHERE submitter = ? AND created_at >= ?').get(voter, since).n
      + this.q('SELECT COUNT(*) AS n FROM comments WHERE voter = ? AND created_at >= ?').get(voter, since).n;
  }

  // Deletes the item with its votes, comments, files and the items merged into it, and gives
  // back the files to remove from disk. Its own items stay, outside any project.
  deleteItem(id) {
    return this.transaction(() => {
      const ids = [id, ...this.q('SELECT id FROM items WHERE duplicate_of = ?').all(id).map((r) => r.id)];
      const marks = ids.map(() => '?').join(', ');
      const files = this.q(`SELECT file FROM attachments WHERE item_id IN (${marks})`).all(...ids).map((r) => r.file);
      this.q(`DELETE FROM attachments WHERE item_id IN (${marks})`).run(...ids);
      this.q(`DELETE FROM votes WHERE item_id IN (${marks})`).run(...ids);
      this.q(`DELETE FROM comments WHERE item_id IN (${marks})`).run(...ids);
      // Also what other items' timelines say about them, as SQLite gives the next new item the
      // highest id again, which would then take these events for its own.
      this.q(`DELETE FROM events WHERE item_id IN (${marks}) OR part IN (${marks}) OR merged IN (${marks})`).run(...ids, ...ids, ...ids);
      this.q('UPDATE items SET parent_id = NULL WHERE parent_id = ?').run(id);
      this.q(`DELETE FROM items WHERE id IN (${marks})`).run(...ids.slice().reverse());
      return files;
    });
  }

  // What the owner sent as a visitor, before she was herself in the public view too: hers now,
  // without the vote her browser gave it on sending.
  claimItem(id) {
    const it = this.item(id);
    if (!it) return;
    this.transaction(() => {
      if (it.submitter) this.q('DELETE FROM votes WHERE item_id = ? AND voter = ?').run(id, it.submitter);
      this.q("UPDATE items SET source = 'own', submitter = NULL WHERE id = ?").run(id);
    });
  }

  claimComment(id) {
    this.q('UPDATE comments SET by_owner = 1, voter = NULL WHERE id = ?').run(id);
  }

  deleteComment(id) {
    return this.transaction(() => {
      const files = this.q('SELECT file FROM attachments WHERE comment_id = ?').all(id).map((r) => r.file);
      this.q('DELETE FROM attachments WHERE comment_id = ?').run(id);
      this.q('DELETE FROM comments WHERE id = ?').run(id);
      return files;
    });
  }

  // Attachments

  addAttachment(fields, now) {
    const a = { comment_id: null, shown: 0, ...fields };
    this.q(`INSERT INTO attachments (item_id, comment_id, kind, name, mime, size, file, shown, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(a.item_id, a.comment_id, a.kind, a.name, a.mime, a.size, a.file, a.shown, now);
  }

  attachments(itemIds) {
    const marks = itemIds.map(() => '?').join(', ');
    return this.q(`SELECT * FROM attachments WHERE item_id IN (${marks}) ORDER BY id`).all(...itemIds);
  }

  attachment(id) {
    return this.q('SELECT * FROM attachments WHERE id = ?').get(id);
  }

  setAttachmentShown(id, shown) {
    this.q('UPDATE attachments SET shown = ? WHERE id = ?').run(shown ? 1 : 0, id);
  }

  deleteAttachment(id) {
    const a = this.attachment(id);
    this.q('DELETE FROM attachments WHERE id = ?').run(id);
    return a ? [a.file] : [];
  }

  unshownPictures() {
    return this.q("SELECT COUNT(*) AS n FROM attachments WHERE kind = 'image' AND shown = 0").get().n;
  }

  waitingPictures() {
    return this.q(`SELECT a.*, i.title FROM attachments a JOIN items i ON i.id = a.item_id
        WHERE a.kind = 'image' AND a.shown = 0 ORDER BY a.id DESC`).all();
  }

  // Once an item is done or declined, its .chemkova files and the screenshots never shown aren't
  // needed any more; the shown screenshots stay as part of it. Gives back the files to remove.
  pruneFiles(itemIds) {
    if (!itemIds.length) return [];
    const marks = itemIds.map(() => '?').join(', ');
    const where = `item_id IN (${marks}) AND (kind = 'chemkova' OR shown = 0)`;
    const files = this.q(`SELECT file FROM attachments WHERE ${where}`).all(...itemIds).map((r) => r.file);
    this.q(`DELETE FROM attachments WHERE ${where}`).run(...itemIds);
    return files;
  }

  // Comments

  addComment(fields, now) {
    const c = { by_owner: 0, hidden: 0, hold_reason: null, voter: null, ...fields };
    const info = this.q(`INSERT INTO comments (item_id, body, by_owner, hidden, hold_reason, voter, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)`).run(c.item_id, c.body, c.by_owner, c.hidden, c.hold_reason, c.voter, now);
    return Number(info.lastInsertRowid);
  }

  comments(itemIds) {
    const marks = itemIds.map(() => '?').join(', ');
    return this.q(`SELECT * FROM comments WHERE item_id IN (${marks}) ORDER BY created_at, id`).all(...itemIds);
  }

  comment(id) {
    return this.q('SELECT * FROM comments WHERE id = ?').get(id);
  }

  setCommentBody(id, body) {
    this.q('UPDATE comments SET body = ? WHERE id = ?').run(body, id);
  }

  holdComment(id, reason) {
    this.q('UPDATE comments SET hidden = 1, hold_reason = ? WHERE id = ?').run(reason, id);
  }

  setCommentHidden(id, hidden) {
    this.q('UPDATE comments SET hidden = ?, hold_reason = CASE WHEN ? THEN hold_reason ELSE NULL END WHERE id = ?')
      .run(hidden ? 1 : 0, hidden ? 1 : 0, id);
  }

  heldComments() {
    return this.q(`SELECT c.*, i.title FROM comments c JOIN items i ON i.id = c.item_id
        WHERE c.hidden = 1 ORDER BY c.created_at DESC`).all();
  }

  // Events: the owner's changes of an item's status or milestone, the items merged into it
  // (merged, their ID), and items joining or leaving a project (part, the other one's ID, with
  // part_change 'joined' or 'left' on the item and 'added' or 'removed' on the project), shown
  // in its timeline.
  // status is the new status, or null if it stayed; milestone the new version, '' when the
  // item was taken off its milestone, or null if it stayed.

  addEvent(itemId, { status = null, milestone = null, merged = null, part = null, partChange = null }, now) {
    if (status === null && milestone === null && merged === null && part === null) return;
    this.q('INSERT INTO events (item_id, status, milestone, merged, part, part_change, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(itemId, status, milestone, merged, part, partChange, now);
  }

  // Records an item moving out of one project and into another, on both sides.
  projectChanged(itemId, from, to, now) {
    if (from === to) return;
    if (from) {
      this.addEvent(itemId, { part: from, partChange: 'left' }, now);
      this.addEvent(from, { part: itemId, partChange: 'removed' }, now);
    }
    if (to) {
      this.addEvent(itemId, { part: to, partChange: 'joined' }, now);
      this.addEvent(to, { part: itemId, partChange: 'added' }, now);
    }
  }

  events(itemId) {
    return this.q('SELECT * FROM events WHERE item_id = ? ORDER BY created_at, id').all(itemId);
  }

  // Milestones

  milestones() {
    return this.q('SELECT * FROM milestones').all().sort((a, b) => semverCompare(a.version, b.version));
  }

  openMilestones() {
    return this.milestones().filter((m) => !m.closed_at);
  }

  addMilestone(version) {
    this.q('INSERT OR IGNORE INTO milestones (version) VALUES (?)').run(version);
  }

  // Marks the milestone's tickets Done and drafts the changelog from their titles.
  closeMilestone(id, now) {
    const m = this.q('SELECT * FROM milestones WHERE id = ?').get(id);
    if (!m || m.closed_at) return;
    const items = this.q(`SELECT * FROM items WHERE milestone_id = ? AND type != 'epic'
        AND status NOT IN ('duplicate', 'declined') ORDER BY sort_order`).all(id);
    const groups = [['feature'], ['improvement'], ['bug'], ['task']];
    const titles = ['New', 'Improved', 'Fixed', 'Other'];
    const changelog = groups.map((types, i) => {
      const lines = items.filter((it) => types.includes(it.type) && !it.hidden)
        .map((it) => `- ${it.title}`);
      return lines.length ? `### ${titles[i]}\n\n${lines.join('\n')}` : '';
    }).filter(Boolean).join('\n\n');
    this.transaction(() => {
      for (const it of items) {
        this.updateItem(it.id, { status: 'done', done_version: m.version }, now);
        if (it.status !== 'done') this.addEvent(it.id, { status: 'done', milestone: m.version }, now);
      }
      this.q('UPDATE milestones SET closed_at = ?, changelog = ? WHERE id = ?').run(now, changelog, id);
    });
  }

  // Mail queue

  queueMail(to, subject, body, now) {
    this.q('INSERT INTO outbox (to_addr, subject, body, created_at) VALUES (?, ?, ?, ?)').run(to, subject, body, now);
  }

  unsentMail() {
    return this.q('SELECT * FROM outbox WHERE sent_at IS NULL ORDER BY id').all();
  }

  markMail(id, error, now) {
    if (error) this.q('UPDATE outbox SET attempts = attempts + 1, last_error = ? WHERE id = ?').run(error, id);
    else this.q('UPDATE outbox SET sent_at = ?, last_error = NULL WHERE id = ?').run(now, id);
  }

  // GitHub issues waiting to be closed with a comment, once at most per issue.

  queueClosing(itemId, issue, { body, reason }, now) {
    if (this.q('SELECT 1 FROM github_closings WHERE issue = ?').get(issue)) return;
    this.q('INSERT INTO github_closings (item_id, issue, body, reason, created_at) VALUES (?, ?, ?, ?, ?)').run(itemId, issue, body, reason, now);
  }

  waitingClosings() {
    return this.q('SELECT * FROM github_closings WHERE sent_at IS NULL ORDER BY id').all();
  }

  markClosing(id, { commented = false, sent = null, error = null }) {
    if (commented) this.q('UPDATE github_closings SET commented = 1 WHERE id = ?').run(id);
    if (sent) this.q('UPDATE github_closings SET sent_at = ?, last_error = NULL WHERE id = ?').run(sent, id);
    if (error) this.q('UPDATE github_closings SET attempts = attempts + 1, last_error = ? WHERE id = ?').run(error, id);
  }

  // Commits, as GitHub described them when first looked up; a commit never changes.

  commit(prefix) {
    const rows = this.q('SELECT * FROM commits WHERE hash >= ? AND hash < ? LIMIT 2').all(prefix, `${prefix}g`);
    return rows.length === 1 ? rows[0] : null;
  }

  addCommit({ hash, date, subject }, now) {
    this.q('INSERT OR REPLACE INTO commits (hash, date, subject, looked_up_at) VALUES (?, ?, ?, ?)').run(hash, date, subject, now);
  }

  getMeta(key) {
    return this.q('SELECT value FROM meta WHERE key = ?').get(key)?.value ?? null;
  }

  setMeta(key, value) {
    this.q('INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value')
      .run(key, value);
  }
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// Writes the items moved over from ROADMAP.md into a roadmap database, once:
//   node tool/import-roadmap.js tool/roadmap-import.json <database> [--clear]
// --clear empties the database first, for the dev database only. Milestones with a
// closed_at are closed after their items are in, which drafts their changelogs. The commits the
// items name come with their messages, so the server needn't ask GitHub about each of them.

import { openDatabase } from '../src/db.js';
import { readFileSync } from 'node:fs';

const [jsonFile, dbFile] = process.argv.slice(2).filter((a) => !a.startsWith('--'));
if (!jsonFile || !dbFile) {
  console.error('usage: node tool/import-roadmap.js <roadmap-import.json> <database> [--clear]');
  process.exit(2);
}
const data = JSON.parse(readFileSync(jsonFile, 'utf8'));
const store = openDatabase(dbFile);

if (process.argv.includes('--clear')) {
  store.db.exec('PRAGMA foreign_keys = OFF');
  store.transaction(() => {
    for (const t of ['events', 'attachments', 'comments', 'votes', 'voters', 'outbox', 'items', 'milestones', 'meta']) {
      store.db.exec(`DELETE FROM ${t}`);
    }
  });
  store.db.exec('PRAGMA foreign_keys = ON');
}
if (store.getMeta('roadmap_import')) {
  console.error('ROADMAP.md was imported into this database already.');
  process.exit(1);
}

store.transaction(() => {
  for (const m of data.milestones) store.addMilestone(m.version);
  for (const c of data.commits ?? []) store.addCommit(c, new Date().toISOString());
  const milestoneId = new Map(store.milestones().map((m) => [m.version, m.id]));
  const ids = new Map();
  for (const it of data.items) {
    const parent = it.parent ? ids.get(it.parent) : null;
    const id = store.createItem({
      type: it.type, status: it.status, title: it.title, body: it.body, lang: 'en', source: 'own',
      milestone_id: it.milestone ? milestoneId.get(it.milestone) : null, parent_id: parent,
    }, it.created);
    if (it.key) ids.set(it.key, id);
    const extra = {};
    if (it.done_version) extra.done_version = it.done_version;
    if (it.declined_reason) extra.declined_reason = it.declined_reason;
    if (Object.keys(extra).length) store.updateItem(id, extra, it.created);
    if (parent) store.projectChanged(id, null, parent, it.created);
    const at = it.done_at ?? it.created;
    if (it.type !== 'epic') store.addEvent(id, { status: it.status, milestone: it.milestone ?? null }, at);
    if (it.commits?.length) {
      const hs = it.commits;
      const list = hs.length === 1 ? hs[0] : `${hs.slice(0, -1).join(', ')} and ${hs.at(-1)}`;
      store.addComment({ item_id: id, body: `${it.type === 'bug' ? 'Fixed' : 'Done'} in ${list}.`, by_owner: 1 }, new Date(Date.parse(at) + 1000).toISOString());
    }
  }
  store.setMeta('roadmap_import', new Date().toISOString());
});
for (const m of store.milestones()) {
  const closed = data.milestones.find((d) => d.version === m.version)?.closed_at;
  if (closed && !m.closed_at) store.closeMilestone(m.id, closed);
}
console.log(`Imported ${data.items.length} items.`);

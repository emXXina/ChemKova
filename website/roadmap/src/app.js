// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { createHash, randomBytes } from 'node:crypto';
import { OPEN, TYPES, EDIT_STATUSES, semverCompare } from './db.js';
import { strings } from './i18n.js';
import { sign, verify, formToken, holdReasons, suspicion, VOTER, RATE_WINDOW_MS, LINK } from './guard.js';
import * as views from './views.js';
import { COMMIT_HASH, findCommit } from './commits.js';
import { closingFor, githubStatus } from './github.js';
import { MAX_UPLOAD_BYTES, checkFiles, parseMultipart, removeFiles, safeName, storeFile } from './files.js';

const STATIC = {
  'roadmap.css': ['text/css; charset=utf-8', new URL('../public/roadmap.css', import.meta.url)],
  'roadmap.js': ['text/javascript; charset=utf-8', new URL('../public/roadmap.js', import.meta.url)],
  'markdown.js': ['text/javascript; charset=utf-8', new URL('../public/markdown.js', import.meta.url)],
};
// How long visitors can change a comment they sent, as they have no account to do it later.
const OWN_EDIT_MS = 15 * 60 * 1000;
const ADMIN_DAYS = 180;
const MAX_BODY = 64 * 1024;

function parseCookies(header) {
  const out = {};
  for (const part of String(header || '').split(';')) {
    const at = part.indexOf('=');
    if (at > 0) out[part.slice(0, at).trim()] = decodeURIComponent(part.slice(at + 1).trim());
  }
  return out;
}

// Reads the whole body; one that's too large is read to its end and dropped, so the
// browser still gets the page that says so.
function readBody(req, limit) {
  return new Promise((resolve, reject) => {
    let size = 0;
    let chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > limit) chunks = null;
      else if (chunks) chunks.push(c);
    });
    req.on('end', () => resolve(chunks ? Buffer.concat(chunks) : null));
    req.on('error', reject);
  });
}

// The form's fields, with its files in _files; _tooLarge when the body was dropped.
// Ticks or unticks the nth "- [ ]" in a text, as counted where it's shown.
function setCheckbox(text, n, on) {
  let i = 0;
  return text.replace(views.CHECKBOX, (m) => (i++ === n ? m.replace(/\[( |x|X)\]/, on ? '[x]' : '[ ]') : m));
}

async function parseBody(req, limit = MAX_BODY) {
  const type = String(req.headers['content-type'] || '');
  const buffer = await readBody(req, type.startsWith('multipart/form-data') ? limit : MAX_BODY);
  if (!buffer) return { _files: [], _tooLarge: true };
  if (type.startsWith('application/json')) {
    try { return JSON.parse(buffer.toString('utf8') || '{}'); } catch { return {}; }
  }
  const boundary = /boundary=(?:"([^"]+)"|([^;]+))/i.exec(type);
  if (type.startsWith('multipart/form-data') && boundary) {
    const { fields, files } = parseMultipart(buffer, boundary[1] || boundary[2]);
    return { ...fields, _files: files };
  }
  return { ...Object.fromEntries(new URLSearchParams(buffer.toString('utf8'))), _files: [] };
}

const clean = (value, max) => String(value ?? '').replace(/\r\n/g, '\n').trim().slice(0, max + 1);

export function createApp({ store, config, now = () => new Date(), fetchImpl = fetch, kickMail = () => {}, kickGithub = () => {}, commits = new Map() }) {
  const statics = Object.fromEntries(Object.entries(STATIC).map(([k, [type, url]]) => [k, [type, readFileSync(url)]]));
  // Each page links the files with their content's hash, so a browser fetches a changed file at once.
  const assets = Object.fromEntries(Object.entries(statics).map(([k, [, body]]) => [
    k, `/roadmap/static/${k}?v=${createHash('sha256').update(body).digest('hex').slice(0, 10)}`,
  ]));
  const iso = () => now().toISOString();
  const cookieFlags = `; Path=/; HttpOnly; SameSite=Lax${config.secureCookies === false ? '' : '; Secure'}`;
  const filesDir = config.filesDir;

  // Saves a form's checked files. The owner's pictures show at once; everyone else's wait for her.
  function saveFiles(files, { itemId, commentId = null, byOwner }) {
    for (const f of files) {
      store.addAttachment({
        item_id: itemId, comment_id: commentId, kind: f.type.kind, name: safeName(f.filename),
        mime: f.type.mime, size: f.data.length, file: storeFile(filesDir, f.data, f.type.ext),
        shown: byOwner && f.type.kind === 'image' ? 1 : 0,
      }, iso());
    }
  }

  function adminCookie() {
    const exp = now().getTime() + ADMIN_DAYS * 86400e3;
    return `${exp}.${sign(config.secret, `admin:${exp}`)}`;
  }

  function isSignedIn(cookies) {
    const [exp, sig] = String(cookies.ck_admin || '').split('.');
    return Boolean(exp) && Number(exp) > now().getTime() && verify(config.secret, `admin:${exp}`, sig);
  }

  function status() {
    const messages = [];
    let level = 'ok';
    const raise = (l) => { if (l === 'error' || level === 'ok') level = l; };
    const waiting = store.unsentMail().length;
    const mailError = store.getMeta('mail_error');
    if (!config.smtpUser || !config.smtpPass) {
      raise('warn');
      messages.push('Email isn\'t set up (SMTP_USER and SMTP_PASS), so you get no alerts.');
    } else if (mailError) {
      raise('error');
      messages.push(`Sending email fails: ${mailError.replace(/^\S+ /, '')} ${waiting} ${waiting === 1 ? 'email waits' : 'emails wait'} and go out once it works again. If Gmail rejects the login, the app password may have been revoked: make a new one and put it in SMTP_PASS.`);
    } else if (waiting) {
      raise('warn');
      messages.push(`${waiting} ${waiting === 1 ? 'email is' : 'emails are'} waiting to be sent.`);
    }
    const { items } = store.allItems();
    const held = items.filter((i) => i.hidden && i.hold_reason && OPEN.includes(i.status)).length
      + store.heldComments().filter((c) => c.hold_reason).length;
    if (held) {
      raise('warn');
      messages.push(`${held} held ${held === 1 ? 'submission waits' : 'submissions wait'} for your check under Hidden.`);
    }
    for (const github of githubStatus(store, config, now().getTime())) {
      raise(github.level);
      messages.push(github.message);
    }
    const pictures = store.unshownPictures();
    if (pictures) {
      raise('warn');
      messages.push(`${pictures} ${pictures === 1 ? 'screenshot waits' : 'screenshots wait'} for your check under Hidden.`);
    }
    if (!messages.length) messages.push('Everything works.');
    return { level, messages, toCheck: Boolean(held || pictures) };
  }

  function context(req, url) {
    const lang = url.pathname.startsWith('/de/roadmap') ? 'de' : 'en';
    const base = lang === 'de' ? '/de/roadmap' : '/roadmap';
    const cookies = parseCookies(req.headers.cookie);
    const signedIn = isSignedIn(cookies);
    const embed = url.searchParams.get('embed') === '1';
    const ctx = {
      lang, base, t: strings[lang], cookies, signedIn, embed, assets,
      admin: signedIn && cookies.ck_view !== 'public',
      path: url.pathname + url.search,
      rest: url.pathname.slice(base.length).replace(/\/$/, ''),
      query: Object.fromEntries(url.searchParams),
      formToken: formToken(config.secret, now().getTime()),
      url(path, params = {}) {
        const p = new URLSearchParams({ ...params, ...(embed ? { embed: '1' } : {}) }).toString();
        return `${base}${path}${p ? `?${p}` : ''}`;
      },
    };
    if (signedIn) ctx.status = status();
    ctx.preview = (target) => linkPreview(ctx, target);
    return ctx;
  }

  // Opened from a tab of the overview, or from a search, an item's back link returns there. The
  // tabs switch with pushState, so the referrer names the tab that was shown.
  function overviewFrom(ctx, req) {
    let from;
    try { from = new URL(req.headers.referer); } catch { return null; }
    if (from.pathname.replace(/\/$/, '') !== ctx.base) return null;
    const tab = from.searchParams.get('tab');
    const q = from.searchParams.get('q');
    const params = {
      ...(['ideas', 'bugs', 'tasks', 'done', 'hidden'].includes(tab) ? { tab } : {}),
      ...(q ? { q: q.slice(0, 200) } : {}),
    };
    return Object.keys(params).length ? ctx.url('', params) : null;
  }

  // The owner's texts on an item's page: her item, its private notes, her comments and her
  // items merged into it.
  function ownTexts(item) {
    const merged = store.mergedInto(item.id);
    return [item, ...merged].filter((i) => i.source === 'own').map((i) => i.body)
      .concat(item.notes, item.declined_reason, store.comments([item.id, ...merged.map((i) => i.id)]).filter((c) => c.by_owner).map((c) => c.body));
  }

  // Commits named in her texts that the server doesn't know yet are asked of GitHub when she
  // opens the page, as every save leads back to it, and kept, so their links show a preview from
  // then on, for everyone. Visitors' texts link no commits, so only she makes it ask. A commit
  // that can't be found waits ten minutes before it's asked for again, and the page waits for
  // GitHub at most three seconds.
  const lookupFailed = new Map();
  async function lookUpCommits(texts) {
    if (config.lookUpCommits === false) return;
    const t = now().getTime();
    const wanted = new Set(texts.flatMap((text) => String(text ?? '').match(COMMIT_HASH) ?? []));
    const missing = [...wanted].filter((h) => !store.commit(h) && !findCommit(commits, h) && !(t - (lookupFailed.get(h) ?? -Infinity) < 600e3));
    if (!missing.length) return;
    let timer;
    await Promise.race([
      Promise.all(missing.slice(0, 20).map((h) => lookUpCommit(h, t))),
      new Promise((resolve) => { timer = setTimeout(resolve, 3000); }),
    ]);
    clearTimeout(timer);
  }

  async function lookUpCommit(prefix, t) {
    try {
      const r = await fetchImpl(`https://api.github.com/repos/emXXina/ChemKova/commits/${prefix}`, {
        headers: { Accept: 'application/vnd.github+json', 'User-Agent': 'chemkova-roadmap' },
        signal: AbortSignal.timeout(10000),
      });
      if (!r.ok) throw new Error(`GitHub answered ${r.status}`);
      const j = await r.json();
      store.addCommit({ hash: j.sha, date: j.commit.committer.date.slice(0, 10), subject: j.commit.message.split('\n')[0] }, iso());
    } catch {
      lookupFailed.set(prefix, t);
    }
  }

  // Pointing at a commit shows its message and date, and at a link to an item its title and
  // status, if the visitor may see it.
  function linkPreview(ctx, target) {
    if (!target.startsWith('http')) {
      const c = store.commit(target) ?? findCommit(commits, target);
      return c && { title: c.subject.charAt(0).toUpperCase() + c.subject.slice(1), meta: `${c.hash.slice(0, 7)} · ${views.dateText(ctx, `${c.date}T12:00:00Z`)}` };
    }
    if (!target.startsWith(`${config.publicUrl}/`)) return null;
    const m = /^\/(?:de\/)?roadmap\/(\d+)\/?(?:[?#].*)?$/.exec(target.slice(config.publicUrl.length));
    const item = m && store.item(Number(m[1]));
    if (!visible(ctx, item)) return null;
    return { title: item.title, meta: item.type === 'epic' ? ctx.t.types.epic : `${ctx.t.types[item.type]} · ${ctx.t.statuses[item.status]}` };
  }

  function visible(ctx, item) {
    return item && item.status !== 'duplicate' && (ctx.admin || !item.hidden);
  }

  // A project gathers items and has no votes of its own.
  function votable(item) {
    return OPEN.includes(item.status) && item.type !== 'epic';
  }

  function flagSuspicious(items) {
    for (const item of items) {
      if (item.votes < 5) continue;
      const s = suspicion(store.votesWithVoters(item.id));
      item.suspicious = s.reasons;
      item.freshVoters = s.fresh;
    }
  }

  function byVotes(a, b) {
    return b.votes - a.votes || b.created_at.localeCompare(a.created_at);
  }

  function overviewData(ctx) {
    const { items } = store.allItems();
    // A search narrows every tab, so it stays on the tab it was made from.
    const q = (ctx.query.q || '').trim().toLowerCase();
    const matches = (i) => !q || `${i.title}\n${i.body}`.toLowerCase().includes(q);
    const shown = items.filter((i) => visible(ctx, i) && matches(i));
    // A project has no status of its own, so it's listed only as the head of its items.
    const placed = shown.filter((i) => i.type !== 'epic');
    const byId = new Map(items.map((i) => [i.id, i]));
    for (const i of shown) {
      const parent = byId.get(i.parent_id);
      if (parent && visible(ctx, parent)) i.parent = parent;
    }
    if (ctx.admin) flagSuspicious(shown);
    const order = (a, b) => a.sort_order - b.sort_order;
    const planned = placed.filter((i) => ['planned', 'progress'].includes(i.status));
    const open = store.openMilestones();
    // An open milestone shows its finished items too, as what's coming next; they move to Done
    // once it's closed, as it's shipped then.
    const openIds = new Set(open.map((m) => m.id));
    const openVersions = new Set(open.map((m) => m.version));
    const unshipped = (i) => i.status === 'done' && (openIds.has(i.milestone_id) || openVersions.has(i.done_version));
    // A project counts its finished items with the release they're in until it's out.
    for (const p of shown) for (const c of p.parts ?? []) {
      if (unshipped(c)) c.upcoming = openIds.has(c.milestone_id) ? c.milestone : c.done_version;
    }
    const sections = open.map((m, n) => ({
      id: n === 0 ? 'next' : `v${m.version.replace(/\./g, '-')}`,
      title: n === 0 ? ctx.t.next : m.version,
      note: n === 0 ? m.version : '',
      items: placed.filter((i) => i.milestone_id === m.id && (['planned', 'progress'].includes(i.status) || unshipped(i))).sort(order),
    }));
    sections.push({
      id: 'later', title: ctx.t.later, note: ctx.t.laterNote,
      items: planned.filter((i) => !openIds.has(i.milestone_id)).sort(order),
    });
    const roadmap = sections.filter((s) => s.items.length);
    const ideas = shown.filter((i) => ['feature', 'improvement'].includes(i.type)
      && OPEN.includes(i.status)).sort(byVotes);
    const bugs = shown.filter((i) => i.type === 'bug' && OPEN.includes(i.status)).sort(byVotes);
    const done = placed.filter((i) => i.status === 'done' && !unshipped(i));
    const tasks = shown.filter((i) => i.type === 'task' && OPEN.includes(i.status)).sort(byVotes);
    const declinedIdeas = shown.filter((i) => ['feature', 'improvement'].includes(i.type) && i.status === 'declined');
    const declinedBugs = shown.filter((i) => i.type === 'bug' && i.status === 'declined');
    const declinedTasks = shown.filter((i) => i.type === 'task' && i.status === 'declined');
    const hidden = ctx.admin ? items.filter((i) => i.hidden && i.status !== 'duplicate' && matches(i))
      .sort((a, b) => b.created_at.localeCompare(a.created_at)) : [];
    const heldComments = ctx.admin ? store.heldComments().filter((c) => !q || c.body.toLowerCase().includes(q)) : [];
    const waitingPictures = ctx.admin ? store.waitingPictures().filter((p) => !q || p.title.toLowerCase().includes(q)) : [];
    return {
      shown, roadmap, ideas, bugs, done, hidden, heldComments, waitingPictures, tasks, declinedIdeas, declinedBugs, declinedTasks,
      counts: {
        roadmap: roadmap.reduce((n, s) => n + s.items.length, 0),
        ideas: ideas.length, bugs: bugs.length, done: done.length,
        hidden: hidden.length + heldComments.length + waitingPictures.length,
        tasks: tasks.length,
      },
    };
  }

  function overview(ctx) {
    const data = overviewData(ctx);
    const tab = ['ideas', 'bugs', 'tasks', 'done', 'hidden'].includes(ctx.query.tab) && (ctx.query.tab !== 'hidden' || ctx.admin)
      ? ctx.query.tab : 'roadmap';
    let sections;
    if (tab === 'roadmap') sections = data.roadmap;
    else if (tab === 'ideas') sections = [{ note: ctx.t.ideasNote, items: data.ideas, extra: views.declinedList(ctx, data.declinedIdeas) }];
    else if (tab === 'bugs') sections = [{ note: ctx.t.bugsNote, items: data.bugs, extra: views.declinedList(ctx, data.declinedBugs) }];
    else if (tab === 'tasks') sections = [{ note: ctx.t.tasksNote, items: data.tasks, extra: views.declinedList(ctx, data.declinedTasks) }];
    else if (tab === 'hidden') {
      sections = [{
        note: 'Held and hidden items to check, newest first. Only you see this.',
        items: data.hidden, extra: views.waitingPictures(ctx, data.waitingPictures) + views.heldComments(ctx, data.heldComments),
      }];
    } else {
      const versions = [...new Set(data.done.map((i) => i.done_version || ''))]
        .sort((a, b) => (a && b ? semverCompare(b, a) : a ? -1 : 1));
      const closed = new Map(store.milestones().map((m) => [m.version, m.closed_at]));
      const month = (iso) => new Date(iso).toLocaleDateString(ctx.lang === 'de' ? 'de-DE' : 'en-GB', { month: 'long', year: 'numeric', timeZone: 'Europe/Berlin' });
      sections = versions.map((v) => ({
        id: v ? `v${v.replace(/\./g, '-')}` : 'other',
        title: v || ctx.t.doneNoVersion,
        note: v && closed.get(v) ? ctx.t.released(month(closed.get(v))) : '',
        items: data.done.filter((i) => (i.done_version || '') === v).sort((a, b) => a.sort_order - b.sort_order),
      }));
    }
    return views.overview(ctx, { tab, sections, counts: data.counts });
  }

  function itemData(ctx, item) {
    const { byId, items } = store.allItems();
    const full = byId.get(item.id);
    if (ctx.admin) flagSuspicious([full]);
    const merged = store.mergedInto(item.id);
    return {
      full,
      parent: full.parent_id && visible(ctx, byId.get(full.parent_id)) ? byId.get(full.parent_id) : null,
      // Hidden items stay in the list for visitors too, without their titles, as the count of
      // done items includes them.
      children: items.filter((c) => c.parent_id === item.id && c.status !== 'duplicate'
        && (visible(ctx, c) || c.status !== 'declined')).sort((a, b) => a.sort_order - b.sort_order),
      related: (id) => (byId.has(id) ? { ...byId.get(id), shown: visible(ctx, byId.get(id)) } : null),
      merged,
      hasChildren: store.children(item.id).length > 0,
      files: store.attachments([item.id, ...merged.map((m) => m.id)]),
      comments: labelComments(item, merged, store.comments([item.id, ...merged.map((m) => m.id)])),
      events: store.events(item.id),
      epics: items.filter((i) => i.type === 'epic'),
      others: items.filter((i) => i.id !== item.id && i.status !== 'duplicate')
        .sort((a, b) => a.title.localeCompare(b.title, ctx.lang)),
      milestones: store.milestones(),
    };
  }

  // Tells commenters apart on one item by their browser's ID, without showing it: the person
  // who sent the item is Person A, the others B, C, … in order of their first comment. The
  // letters start again on every item, so nobody can be followed from one item to the next. A
  // comment sent without an ID gets a letter of its own. Whoever sent an item merged into this
  // one is an author too.
  function labelComments(item, merged, comments) {
    const letters = new Map([[item.source === 'own' ? 'owner' : item.submitter || 'author', 0]]);
    const authors = new Set([item, ...merged].map((i) => i.submitter).filter(Boolean));
    const letter = (key) => {
      if (!letters.has(key)) letters.set(key, letters.size);
      const n = letters.get(key);
      return n < 26 ? String.fromCharCode(65 + n) : String(n + 1);
    };
    // Who sent a merged item, by the time it was sent among the comments.
    const sent = [
      ...comments.map((c) => ({ at: c.created_at, c })),
      ...merged.map((m) => ({ at: m.created_at, m })),
    ].sort((a, b) => (a.at < b.at ? -1 : a.at > b.at ? 1 : 0));
    for (const { c, m } of sent) {
      if (m) m.who = m.source === 'own' ? { owner: true } : { letter: letter(m.submitter || `item ${m.id}`), author: true };
      else if (c.by_owner) c.who = { owner: true };
      else c.who = { letter: letter(c.voter || `comment ${c.id}`), author: Boolean(c.voter && authors.has(c.voter)) };
    }
    return comments;
  }

  // An item brought in from GitHub closes its issue with a comment once it's done, declined or
  // merged. Something done for an open milestone waits until the milestone is closed, as it
  // hasn't shipped before.
  function closeIssue(id) {
    const item = store.item(id);
    if (!item?.github_issue) return;
    const milestone = store.milestones().find((m) => m.id === item.milestone_id);
    if (item.status === 'done' && milestone && !milestone.closed_at) return;
    if (!['done', 'declined', 'duplicate'].includes(item.status)) return;
    const into = item.duplicate_of ? store.item(item.duplicate_of) : null;
    store.queueClosing(item.id, item.github_issue, closingFor(item, { version: item.done_version, into, publicUrl: config.publicUrl }), iso());
    kickGithub();
  }

  function alertOwner(subject, lines) {
    if (!config.ownerEmail) return;
    store.queueMail(config.ownerEmail, subject, lines.join('\n'), iso());
    kickMail();
  }

  function send(res, { status = 200, html, headers = {} }) {
    res.writeHead(status, {
      'Content-Type': 'text/html; charset=utf-8',
      'Content-Security-Policy': "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; form-action 'self'; base-uri 'none'",
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'same-origin',
      'Cache-Control': 'no-store',
      ...headers,
    });
    res.end(html);
  }

  function redirect(res, location, headers = {}) {
    res.writeHead(303, { Location: location, 'Cache-Control': 'no-store', ...headers });
    res.end();
  }

  function json(res, status, value) {
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(JSON.stringify(value));
  }

  function sameOrigin(req) {
    const origin = req.headers.origin;
    if (!origin) return true;
    if (origin === 'null') return false;
    return new URL(origin).host === req.headers.host || origin === new URL(config.publicUrl).origin;
  }

  function project(id) {
    const p = id ? store.item(Number(id)) : null;
    return p && p.type === 'epic' ? p : null;
  }

  async function submitNew(ctx, req, res) {
    const form = await parseBody(req, MAX_UPLOAD_BYTES);
    const bug = form.type === 'bug';
    const title = clean(form.title, 200);
    let body = clean(form.body, 20000);
    const values = { title, body: form.body, type: form.type, status: form.status };
    const parent = ctx.signedIn ? project(form.parent_id) : null;
    const again = (error) => send(res, views.newPage(ctx, { type: bug ? 'bug' : 'idea', values, error, parent }));
    if (!title) return again(ctx.t.titleMissing);
    if (title.length > 200 || body.length > 20000) return again(ctx.t.tooLong);
    const files = form._tooLarge ? null : checkFiles(form._files);
    if (!files) return again(ctx.t.fileError);
    // The template's headings alone, in either language, are no description.
    const headings = new Set(Object.values(strings).flatMap((s) => [s.bugTemplate, s.ideaTemplate]).join('\n').split('\n').map((l) => l.trim()).filter(Boolean));
    if (body.split('\n').every((l) => !l.trim() || headings.has(l.trim()))) body = '';
    // Signed in, she is herself in the public view too.
    if (ctx.signedIn) {
      let type = TYPES.includes(form.type) ? form.type : 'feature';
      if (parent && type === 'epic') type = 'feature';
      const id = store.createItem({
        type, title, body, lang: ctx.lang, source: 'own', status: EDIT_STATUSES.includes(form.status) ? form.status : 'considering', hidden: form.hidden ? 1 : 0, parent_id: parent?.id ?? null,
      }, iso());
      if (parent) store.projectChanged(id, null, parent.id, iso());
      saveFiles(files, { itemId: id, byOwner: true });
      // Made from a project's page, it leads back there, where more can be added.
      return redirect(res, ctx.url(`/${parent ? parent.id : id}`));
    }
    const voter = VOTER.test(form.voter || '') ? form.voter : null;
    const since = new Date(now().getTime() - RATE_WINDOW_MS).toISOString();
    const reasons = holdReasons({
      secret: config.secret, text: `${title}\n${body}`, honeypot: form.website,
      token: form.t, nowMs: now().getTime(), recent: voter ? store.recentSubmissions(voter, since) : 0,
    });
    const id = store.createItem({
      type: bug ? 'bug' : 'feature', title, body, lang: ctx.lang, submitter: voter,
      hidden: reasons.length ? 1 : 0, hold_reason: reasons.length ? reasons.join(',') : null,
    }, iso());
    saveFiles(files, { itemId: id, byOwner: false });
    if (voter && !reasons.length) store.vote(id, voter, true, iso());
    const held = reasons.length ? ` (held: it ${reasons.map((r) => strings.en.held[r]).join(', and ')})` : '';
    alertOwner(`${bug ? 'New bug' : 'New idea'}${held ? ' (held)' : ''}: ${title}`, [
      `${bug ? 'A new bug report' : 'A new idea'} on chemkova.com${held}:`, '', title, '', body,
      files.length ? `\n${files.length} ${files.length === 1 ? 'file' : 'files'} attached: ${files.map((f) => safeName(f.filename)).join(', ')}` : '',
      '', `${config.publicUrl}/roadmap/${id}`,
    ]);
    return redirect(res, reasons.length ? ctx.url('/thanks') : ctx.url(`/${id}`));
  }

  async function submitComment(ctx, req, res, item) {
    const form = await parseBody(req, MAX_UPLOAD_BYTES);
    const body = clean(form.body, 5000);
    const files = form._tooLarge ? null : checkFiles(form._files);
    if (!files) return redirect(res, `${ctx.url(`/${item.id}`, { fileError: '1' })}#comments-h`);
    if (!body || body.length > 5000) return redirect(res, `${ctx.url(`/${item.id}`)}#comments-h`);
    if (ctx.signedIn) {
      const cid = store.addComment({ item_id: item.id, body, by_owner: 1 }, iso());
      saveFiles(files, { itemId: item.id, commentId: cid, byOwner: true });
      return redirect(res, `${ctx.url(`/${item.id}`)}#c${cid}`);
    }
    const voter = VOTER.test(form.voter || '') ? form.voter : null;
    const since = new Date(now().getTime() - RATE_WINDOW_MS).toISOString();
    const reasons = holdReasons({
      secret: config.secret, text: body, honeypot: form.website, token: form.t,
      nowMs: now().getTime(), recent: voter ? store.recentSubmissions(voter, since) : 0,
    });
    const cid = store.addComment({
      item_id: item.id, body, voter,
      hidden: reasons.length ? 1 : 0, hold_reason: reasons.length ? reasons.join(',') : null,
    }, iso());
    saveFiles(files, { itemId: item.id, commentId: cid, byOwner: false });
    alertOwner(`New comment${reasons.length ? ' (held)' : ''} on #${item.id}: ${item.title}`, [
      `A new comment on “${item.title}”${reasons.length ? ` (held: it ${reasons.map((r) => strings.en.held[r]).join(', and ')})` : ''}:`,
      '', body, files.length ? `\n${files.length} ${files.length === 1 ? 'file' : 'files'} attached: ${files.map((f) => safeName(f.filename)).join(', ')}` : '',
      '', `${config.publicUrl}/roadmap/${item.id}#c${cid}`,
    ]);
    return redirect(res, reasons.length ? `${ctx.url(`/${item.id}`, { held: '1' })}#comments-h` : `${ctx.url(`/${item.id}`)}#c${cid}`);
  }

  async function adminItem(ctx, req, res, item, action) {
    const form = await parseBody(req);
    // From a project's list of items, the change leads back to the project, and from a list of the
    // overview to its tab, with its search.
    const back = /^\/(de\/)?roadmap(\/\d+)?(\?[\w=&%.+~*-]*)?$/.test(form.back || '') ? form.back : ctx.url(`/${item.id}`);
    if (action === 'edit') {
      // A project with items stays a project, and a project is never part of another.
      let type = TYPES.includes(form.type) ? form.type : item.type;
      if (item.type === 'epic' && store.children(item.id).length) type = 'epic';
      if (type === 'epic' && item.parent_id && item.type !== 'epic') type = item.type;
      const parent = form.parent_id ? store.item(Number(form.parent_id)) : null;
      // Each part of the page is edited on its own (the title, each detail under it, the text),
      // so only what the form sent changes.
      const has = (name) => name in form;
      const hidden = has('hidden') ? (['1', 'on'].includes(form.hidden) ? 1 : 0) : item.hidden;
      const fields = {
        title: has('title') ? clean(form.title, 200).slice(0, 200) || item.title : item.title,
        body: has('body') ? clean(form.body, 40000).slice(0, 40000) : item.body,
        type: has('type') ? type : item.type,
        // A project has no status or milestone of its own; its items have them. An item that was a
        // project starts again as under consideration.
        status: type === 'epic' ? (item.status === 'duplicate' ? 'duplicate' : null)
          : EDIT_STATUSES.includes(form.status) ? form.status : item.status ?? 'considering',
        milestone_id: type === 'epic' ? null : has('milestone_id') ? (form.milestone_id ? Number(form.milestone_id) : null) : item.milestone_id,
        parent_id: type === 'epic' ? null : has('parent_id') ? (parent && parent.type === 'epic' && parent.id !== item.id ? parent.id : null) : item.parent_id ?? null,
        hidden,
        hold_reason: hidden ? item.hold_reason : null,
        declined_reason: has('declined_reason') ? clean(form.declined_reason, 2000).slice(0, 2000) : item.declined_reason,
        notes: has('notes') ? clean(form.notes, 20000).slice(0, 20000) : item.notes,
      };
      if (fields.milestone_id && fields.milestone_id !== item.milestone_id && ['new', 'considering'].includes(fields.status)) {
        fields.status = 'planned';
      }
      if (['done', 'declined'].includes(fields.status) && !['done', 'declined'].includes(item.status)) {
        removeFiles(filesDir, store.pruneFiles([item.id, ...store.mergedInto(item.id).map((m) => m.id)]));
      }
      if (type === 'epic') fields.done_version = null;
      if (fields.status === 'done' && !item.done_version && fields.milestone_id) {
        fields.done_version = store.milestones().find((m) => m.id === fields.milestone_id)?.version ?? null;
      }
      store.updateItem(item.id, fields, iso());
      const version = (id) => store.milestones().find((m) => m.id === id)?.version ?? '';
      store.addEvent(item.id, {
        status: fields.status !== item.status ? fields.status : null,
        milestone: fields.milestone_id !== item.milestone_id && type !== 'epic' ? version(fields.milestone_id) : null,
      }, iso());
      store.projectChanged(item.id, item.parent_id ?? null, fields.parent_id, iso());
      if (fields.status !== item.status) closeIssue(item.id);
    } else if (action === 'hide') {
      store.updateItem(item.id, { hidden: 1 }, iso());
    } else if (action === 'unhide') {
      store.updateItem(item.id, { hidden: 0, hold_reason: null }, iso());
    } else if (action === 'merge') {
      const into = store.item(Number(form.into));
      if (into && into.id !== item.id && into.status !== 'duplicate') {
        store.merge(item.id, into.id, iso());
        closeIssue(item.id);
        return redirect(res, ctx.url(`/${into.id}`));
      }
    } else if (action === 'move') {
      // A drag sends the list's new order; the older form, a step up or down among list.
      const ids = (value) => String(value || '').split(',').map(Number).filter(Boolean);
      if (form.order) store.reorder(ids(form.order));
      else store.move(item.id, ids(form.list), form.dir === 'down' ? 'down' : 'up');
      const referer = req.headers.referer;
      return redirect(res, referer && referer.includes('/roadmap') ? new URL(referer).pathname + new URL(referer).search : ctx.url(''));
    } else if (action === 'claim') {
      store.claimItem(item.id);
    } else if (action === 'add-part') {
      const part = store.item(Number(form.part));
      if (item.type === 'epic' && part && part.id !== item.id && part.type !== 'epic' && part.status !== 'duplicate' && part.parent_id !== item.id) {
        store.updateItem(part.id, { parent_id: item.id }, iso());
        store.projectChanged(part.id, part.parent_id ?? null, item.id, iso());
      }
    } else if (action === 'delete') {
      removeFiles(filesDir, store.deleteItem(item.id));
      return redirect(res, form.back && back !== ctx.url(`/${item.id}`) ? back : ctx.url(''));
    } else if (action === 'check') {
      if (item.source === 'own') store.updateItem(item.id, { body: setCheckbox(item.body, Number(form.n), form.on === '1') }, iso());
      return send(res, { status: 204, html: '' });
    } else if (action === 'notes') {
      store.updateItem(item.id, { notes: clean(form.notes, 20000).slice(0, 20000) }, iso());
    } else if (action === 'check-notes') {
      store.updateItem(item.id, { notes: setCheckbox(item.notes, Number(form.n), form.on === '1') }, iso());
      return send(res, { status: 204, html: '' });
    } else if (action === 'clean-votes') {
      const s = suspicion(store.votesWithVoters(item.id));
      store.removeVotes(item.id, s.fresh);
    }
    return redirect(res, back);
  }

  async function signIn(ctx, req, res, url) {
    if (!config.githubClientId || !config.githubClientSecret || !config.adminGithubId) {
      return send(res, { status: 503, html: 'GitHub sign-in isn\'t set up: GITHUB_CLIENT_ID, GITHUB_CLIENT_SECRET and ADMIN_GITHUB_ID are missing.', headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
    }
    const redirectUri = `${config.publicUrl}/roadmap/admin/callback`;
    if (ctx.rest === '/admin') {
      if (ctx.signedIn) return redirect(res, '/roadmap');
      const state = randomBytes(18).toString('base64url');
      const target = new URL('https://github.com/login/oauth/authorize');
      target.search = new URLSearchParams({ client_id: config.githubClientId, redirect_uri: redirectUri, state, allow_signup: 'false' });
      return redirect(res, target.toString(), { 'Set-Cookie': `ck_state=${state}${cookieFlags}; Max-Age=600` });
    }
    const state = url.searchParams.get('state');
    const code = url.searchParams.get('code');
    const fail = (why) => send(res, { status: 403, html: `Sign-in failed: ${why}`, headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Set-Cookie': `ck_state=${cookieFlags}; Max-Age=0` } });
    if (!state || !code || state !== ctx.cookies.ck_state) return fail('the sign-in link expired or came from somewhere else. Open /roadmap/admin again.');
    try {
      const tokenRes = await fetchImpl('https://github.com/login/oauth/access_token', {
        method: 'POST',
        headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
        body: JSON.stringify({ client_id: config.githubClientId, client_secret: config.githubClientSecret, code, redirect_uri: redirectUri }),
      });
      const answer = await tokenRes.json().catch(() => ({}));
      const token = answer.access_token;
      // GitHub names what went wrong, such as incorrect_client_credentials for a wrong secret.
      if (!token) return fail(`GitHub gave no token (${answer.error_description || answer.error || `HTTP ${tokenRes.status}`}).`);
      const userRes = await fetchImpl('https://api.github.com/user', {
        headers: { Authorization: `Bearer ${token}`, Accept: 'application/vnd.github+json', 'User-Agent': 'chemkova-roadmap' },
      });
      const user = await userRes.json();
      if (String(user.id) !== String(config.adminGithubId)) return fail('this GitHub account isn\'t the owner\'s.');
    } catch (err) {
      return fail(`GitHub couldn't be reached (${err.message}).`);
    }
    return redirect(res, '/roadmap', {
      'Set-Cookie': [`ck_admin=${adminCookie()}${cookieFlags}; Max-Age=${ADMIN_DAYS * 86400}`, `ck_state=${cookieFlags}; Max-Age=0`],
    });
  }

  async function handle(req, res) {
    const url = new URL(req.url, 'http://localhost');
    if (!/^\/(de\/)?roadmap(\/|$)/.test(url.pathname)) return send(res, { status: 404, html: 'Not found' });
    const ctx = context(req, url);
    const { rest } = ctx;
    const post = req.method === 'POST';
    if (post && !sameOrigin(req)) return send(res, { status: 403, html: 'Forbidden', headers: { 'Content-Type': 'text/plain' } });

    const file = rest.match(/^\/static\/([a-z.]+)$/);
    if (file && statics[file[1]]) {
      const current = url.search === new URL(assets[file[1]], 'http://localhost').search;
      res.writeHead(200, { 'Content-Type': statics[file[1]][0], 'Cache-Control': current ? 'public, max-age=31536000, immutable' : 'no-cache' });
      return res.end(statics[file[1]][1]);
    }

    if (rest === '/api/mine' && !post) {
      const voter = url.searchParams.get('voter') || '';
      const item = store.item(Number(url.searchParams.get('item')));
      if (!VOTER.test(voter) || !item) return json(res, 200, { comments: [] });
      const ids = [item.id, ...store.mergedInto(item.id).map((m) => m.id)];
      const mine = store.comments(ids).filter((c) => c.voter === voter && !c.by_owner);
      const left = (c) => OWN_EDIT_MS - (now().getTime() - Date.parse(c.created_at));
      return json(res, 200, {
        comments: mine.map((c) => c.id),
        editable: mine.filter((c) => left(c) > 0).map((c) => ({ id: c.id, body: c.body, minutes: Math.ceil(left(c) / 60000) })),
      });
    }
    const own = rest.match(/^\/comments\/(\d+)\/(revise|withdraw)$/);
    if (own && post) {
      // A visitor changes or deletes their own comment within OWN_EDIT_MS of sending it, known by the
      // browser's ID; a minute's grace covers a slow send. A link added now holds it, as when sent.
      const form = await parseBody(req);
      const c = store.comment(Number(own[1]));
      const body = clean(form.body, 5000);
      if (!c || c.by_owner || !VOTER.test(form.voter || '') || form.voter !== c.voter) return send(res, { status: 403, html: 'Only your own comment can be changed.' });
      if (now().getTime() - Date.parse(c.created_at) > OWN_EDIT_MS + 60000) return send(res, { status: 403, html: 'This comment can no longer be changed.' });
      if (own[2] === 'withdraw') {
        removeFiles(filesDir, store.deleteComment(c.id));
        return redirect(res, `${ctx.url(`/${c.item_id}`)}#comments-h`);
      }
      if (!body || body.length > 5000) return redirect(res, `${ctx.url(`/${c.item_id}`)}#c${c.id}`);
      store.setCommentBody(c.id, body);
      const newLink = LINK.test(body) && !LINK.test(c.body);
      if (newLink && !c.hidden) store.holdComment(c.id, 'link');
      if (newLink || c.hidden) {
        const item = store.item(c.item_id);
        alertOwner(`Comment changed${c.hidden || newLink ? ' (held)' : ''} on #${c.item_id}: ${item?.title ?? ''}`, [
          'A comment was changed by its writer:', '', body, '', `${config.publicUrl}/roadmap/${c.item_id}#c${c.id}`,
        ]);
      }
      return redirect(res, newLink || c.hidden ? `${ctx.url(`/${c.item_id}`, { held: '1' })}#comments-h` : `${ctx.url(`/${c.item_id}`)}#c${c.id}`);
    }
    if (rest === '/api/voted' && !post) {
      const voter = url.searchParams.get('voter') || '';
      return json(res, 200, { items: VOTER.test(voter) ? store.votedBy(voter) : [] });
    }
    if (rest === '/api/vote' && post) {
      const body = await parseBody(req);
      const item = store.item(Number(body.item));
      if (!VOTER.test(String(body.voter || '')) || !item || !visible({ admin: false }, item) || !votable(item)) {
        return json(res, 400, { error: 'invalid' });
      }
      store.vote(item.id, body.voter, Boolean(body.on), iso());
      const votes = store.allItems().byId.get(item.id).votes;
      return json(res, 200, { votes, voted: Boolean(body.on) });
    }

    if (rest === '/admin' || rest === '/admin/callback') return signIn(ctx, req, res, url);
    if (rest === '/admin/logout' && post) {
      return redirect(res, ctx.base, { 'Set-Cookie': [`ck_admin=${cookieFlags}; Max-Age=0`, `ck_view=${cookieFlags}; Max-Age=0`] });
    }
    if (rest === '/admin/view' && post && ctx.signedIn) {
      // Back to the same page and tab.
      const from = req.headers.referer && new URL(req.headers.referer);
      const back = from && from.pathname.includes('/roadmap') ? from.pathname + from.search : ctx.base;
      return redirect(res, back, { 'Set-Cookie': ctx.admin ? `ck_view=public${cookieFlags}; Max-Age=${ADMIN_DAYS * 86400}` : `ck_view=${cookieFlags}; Max-Age=0` });
    }

    if (rest === '' && !post) return send(res, overview(ctx));
    if (rest === '/new') {
      if (post) return submitNew(ctx, req, res);
      return send(res, views.newPage(ctx, {
        type: ctx.query.type === 'bug' ? 'bug' : 'idea',
        parent: ctx.admin ? project(ctx.query.parent) : null,
        values: { version: clean(ctx.query.version, 200).slice(0, 200), title: clean(ctx.query.title, 200).slice(0, 200) },
      }));
    }
    if (rest === '/thanks' && !post) return send(res, views.thanksPage(ctx));

    if (ctx.admin) {
      if (rest === '/milestones') {
        if (post) {
          const form = await parseBody(req);
          if (/^\d+\.\d+\.\d+$/.test(form.version || '')) store.addMilestone(form.version);
          return redirect(res, ctx.url('/milestones'));
        }
        const counts = new Map();
        for (const i of store.allItems().items) if (i.milestone_id) counts.set(i.milestone_id, (counts.get(i.milestone_id) || 0) + 1);
        return send(res, views.milestonesPage(ctx, store.milestones(), counts));
      }
      const close = rest.match(/^\/milestones\/(\d+)\/close$/);
      if (close) {
        const milestone = store.milestones().find((m) => m.id === Number(close[1]));
        if (!milestone || milestone.closed_at) return redirect(res, ctx.url('/milestones'));
        if (post) {
          const ids = store.allItems().items.filter((i) => i.milestone_id === milestone.id || store.item(i.duplicate_of ?? 0)?.milestone_id === milestone.id).map((i) => i.id);
          store.closeMilestone(milestone.id, iso());
          removeFiles(filesDir, store.pruneFiles(ids));
          for (const id of ids) if (store.item(id)?.milestone_id === milestone.id) closeIssue(id);
          return redirect(res, ctx.url('/milestones'));
        }
        const items = store.allItems().items.filter((i) => i.milestone_id === milestone.id && i.type !== 'epic' && !['duplicate', 'declined'].includes(i.status))
          .sort((a, b) => a.sort_order - b.sort_order);
        return send(res, views.closeMilestonePage(ctx, milestone, items));
      }
      if (rest === '/admin/test-mail' && post) {
        alertOwner('Test email from the ChemKova roadmap', ['If you read this, email alerts from chemkova.com/roadmap work.']);
        return redirect(res, ctx.url('/milestones'));
      }
      const commentAction = rest.match(/^\/comments\/(\d+)\/(hide|unhide|delete|edit|check|claim)$/);
      if (commentAction && post) {
        const c = store.comment(Number(commentAction[1]));
        if (!c) return redirect(res, ctx.base);
        // Only her own comments can be changed, so nobody's words are put in their mouth.
        if (['edit', 'check'].includes(commentAction[2])) {
          const form = await parseBody(req);
          if (!c.by_owner) return send(res, { status: 403, html: 'Only your own comments can be changed.' });
          if (commentAction[2] === 'check') {
            store.setCommentBody(c.id, setCheckbox(c.body, Number(form.n), form.on === '1'));
            return send(res, { status: 204, html: '' });
          }
          const body = clean(form.body, 5000);
          if (body && body.length <= 5000) store.setCommentBody(c.id, body);
          return redirect(res, `${ctx.url(`/${c.item_id}`)}#c${c.id}`);
        }
        // Her own words, sent before she was herself in the public view too.
        if (commentAction[2] === 'claim') {
          store.claimComment(c.id);
          return redirect(res, `${ctx.url(`/${c.item_id}`)}#c${c.id}`);
        }
        if (commentAction[2] === 'delete') {
          removeFiles(filesDir, store.deleteComment(c.id));
          return redirect(res, `${ctx.url(`/${c.item_id}`)}#comments-h`);
        }
        store.setCommentHidden(c.id, commentAction[2] === 'hide');
        return redirect(res, `${ctx.url(`/${c.item_id}`)}#c${c.id}`);
      }
      const fileAction = rest.match(/^\/files\/(\d+)\/(show|hide|delete)$/);
      if (fileAction && post) {
        const a = store.attachment(Number(fileAction[1]));
        if (!a) return redirect(res, ctx.base);
        if (fileAction[2] === 'delete') removeFiles(filesDir, store.deleteAttachment(a.id));
        else store.setAttachmentShown(a.id, fileAction[2] === 'show');
        const from = req.headers.referer && new URL(req.headers.referer);
        if (from && from.searchParams.get('tab') === 'hidden') return redirect(res, from.pathname + from.search);
        return redirect(res, `${ctx.url(`/${a.item_id}`)}${a.comment_id ? `#c${a.comment_id}` : ''}`);
      }
    }

    // Pictures only once the owner has shown them; .chemkova files only ever to her.
    const fileMatch = rest.match(/^\/files\/(\d+)$/);
    if (fileMatch && !post) {
      const a = store.attachment(Number(fileMatch[1]));
      // A merged item's files show on the item it was merged into.
      const own = a && store.item(a.item_id);
      const item = own?.status === 'duplicate' && own.duplicate_of ? store.item(own.duplicate_of) : own;
      const comment = a?.comment_id ? store.comment(a.comment_id) : null;
      const allowed = a && visible(ctx, item) && (ctx.admin || (a.kind === 'image' && a.shown && !comment?.hidden));
      if (!allowed) return send(res, views.notFoundPage(ctx));
      let data;
      try { data = readFileSync(join(filesDir, a.file)); } catch { return send(res, views.notFoundPage(ctx)); }
      res.writeHead(200, {
        'Content-Type': a.mime,
        'Content-Length': data.length,
        'Content-Disposition': `${a.kind === 'image' ? 'inline' : 'attachment'}; filename*=UTF-8''${encodeURIComponent(a.name)}`,
        'Content-Security-Policy': "default-src 'none'; sandbox",
        'X-Content-Type-Options': 'nosniff',
        'Cache-Control': 'private, no-store',
      });
      return res.end(data);
    }

    const m = rest.match(/^\/(\d+)(?:\/([a-z-]+))?$/);
    if (m) {
      const item = store.item(Number(m[1]));
      if (item && ctx.signedIn && !m[2] && !post) await lookUpCommits(ownTexts(item));
      if (item && item.status === 'duplicate' && item.duplicate_of && !m[2]) return redirect(res, ctx.url(`/${item.duplicate_of}`));
      if (!visible(ctx, item)) return send(res, views.notFoundPage(ctx));
      if (!m[2] && !post) {
        const data = itemData(ctx, item);
        if (ctx.query.held === '1') data.notice = ctx.t.heldComment;
        if (ctx.query.fileError === '1') data.notice = ctx.t.fileError;
        data.back = overviewFrom(ctx, req);
        return send(res, views.itemPage(ctx, data.full, data));
      }
      if (m[2] === 'comment' && post) return submitComment(ctx, req, res, item);
      if (ctx.admin && m[2] === 'delete' && !post) {
        const merged = store.mergedInto(item.id);
        return send(res, views.deleteItemPage(ctx, item, {
          merged: merged.length,
          comments: store.comments([item.id, ...merged.map((x) => x.id)]).length,
          files: store.attachments([item.id, ...merged.map((x) => x.id)]).length,
          children: store.children(item.id).length,
        }));
      }
      if (ctx.admin && post && ['edit', 'hide', 'unhide', 'merge', 'move', 'add-part', 'claim', 'check', 'check-notes', 'notes', 'clean-votes', 'delete'].includes(m[2])) {
        return adminItem(ctx, req, res, item, m[2]);
      }
    }
    return send(res, views.notFoundPage(ctx));
  }

  return async (req, res) => {
    try {
      await handle(req, res);
    } catch (err) {
      if (!res.headersSent) {
        res.writeHead(err.status || 500, { 'Content-Type': 'text/plain; charset=utf-8' });
        res.end(err.status === 413 ? 'Too large' : 'Something went wrong.');
      }
      if (!err.status) console.error(err);
    }
  };
}

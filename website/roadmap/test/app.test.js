// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { start, VOTER_A, VOTER_B } from './helpers.js';
import { openDatabase } from '../src/db.js';
import { parseCommits } from '../src/commits.js';

test('an idea shows at once, with a vote from its author and an alert for the owner', async () => {
  const s = await start();
  const r = await s.req('/roadmap/new', { method: 'POST', form: { title: 'Name to structure', body: 'Please', type: 'feature', t: s.token(), voter: VOTER_A } });
  assert.equal(r.status, 303);
  assert.equal(r.headers.get('location'), '/roadmap/1');
  const page = await (await s.req('/roadmap/1')).text();
  assert.match(page, /Name to structure/);
  assert.match(page, /data-item="1"/);
  assert.equal(s.store.votedBy(VOTER_A)[0], 1);
  const mail = s.store.unsentMail();
  assert.equal(mail.length, 1);
  assert.match(mail[0].subject, /^New idea: Name to structure/);
  const list = await (await s.req('/roadmap?tab=ideas')).text();
  assert.match(list, /Name to structure/);
  await s.close();
});

test("an item's back link returns to the tab and search it was opened from", async () => {
  const s = await start();
  await s.req('/roadmap/new', { method: 'POST', form: { title: 'Name to structure', body: 'Please', type: 'feature', t: s.token(), voter: VOTER_A } });
  const crumb = async (path, referer) => (await (await s.req(path, referer ? { headers: { Referer: referer } } : {})).text()).match(/<p class="crumb"><a href="([^"]*)"/)[1];
  assert.equal(await crumb('/roadmap/1'), '/roadmap');
  assert.equal(await crumb('/roadmap/1', 'http://localhost/roadmap?tab=ideas'), '/roadmap?tab=ideas');
  assert.equal(await crumb('/roadmap/1', 'http://localhost/roadmap?tab=bugs&q=crash'), '/roadmap?tab=bugs&amp;q=crash');
  assert.equal(await crumb('/roadmap/1', 'http://localhost/roadmap'), '/roadmap');
  assert.equal(await crumb('/roadmap/1', 'http://localhost/roadmap?tab=hidden&x=1'), '/roadmap?tab=hidden');
  assert.equal(await crumb('/roadmap/1', 'http://localhost/roadmap/2?tab=ideas'), '/roadmap');
  assert.equal(await crumb('/de/roadmap/1', 'http://localhost/de/roadmap/?tab=ideas'), '/de/roadmap?tab=ideas');
  assert.equal(await crumb('/de/roadmap/1', 'http://localhost/roadmap?tab=ideas'), '/de/roadmap');
  await s.close();
});

test('the template alone counts as no description', async () => {
  const s = await start();
  await s.req('/roadmap/new', { method: 'POST', form: { title: 'Crash', type: 'bug', body: '## What I did\n\n\n## What I expected\n\n\n## What happened instead\n\n\n## ChemKova version and system\n\n', t: s.token() } });
  assert.equal(s.store.item(1).body, '');
  assert.equal(s.store.item(1).type, 'bug');
  await s.close();
});

test('submissions with links, a filled honeypot, no token or too quick are held', async () => {
  const s = await start();
  const cases = [
    [{ title: 'Cheap pills', body: 'see https://spam.example' }, 'link'],
    [{ title: 'Hello', website: 'x' }, 'honeypot'],
    [{ title: 'Hello', t: 'nonsense' }, 'token'],
    [{ title: 'Hello', t: `${s.clock.ms - 1000}.x` }, 'token'],
  ];
  for (const [form, reason] of cases) {
    const r = await s.req('/roadmap/new', { method: 'POST', form: { type: 'feature', t: s.token(), ...form } });
    assert.equal(r.headers.get('location'), '/roadmap/thanks');
    const id = s.store.allItems().items.at(-1).id;
    assert.equal(s.store.item(id).hidden, 1);
    assert.match(s.store.item(id).hold_reason, new RegExp(reason));
    assert.equal((await s.req(`/roadmap/${id}`)).status, 404);
  }
  await s.close();
});

test('a form sent within 3 seconds is held', async () => {
  const s = await start();
  const { formToken } = await import('../src/guard.js');
  const { SECRET } = await import('./helpers.js');
  await s.req('/roadmap/new', { method: 'POST', form: { type: 'feature', title: 'Quick', t: formToken(SECRET, s.clock.ms - 1000) } });
  assert.equal(s.store.item(1).hold_reason, 'fast');
  await s.close();
});

test('a browser that sends many ideas in a short time is held', async () => {
  const s = await start();
  for (let i = 0; i < 4; i++) {
    await s.req('/roadmap/new', { method: 'POST', form: { type: 'feature', title: `Idea ${i}`, t: s.token(), voter: VOTER_A } });
  }
  assert.deepEqual(s.store.allItems().items.map((i) => i.hold_reason), [null, null, null, 'rate']);
  await s.close();
});

test('voting toggles, counts each browser once, and refuses what isn\'t votable', async () => {
  const s = await start();
  const id = s.store.createItem({ title: 'Dark canvas', status: 'considering' }, '2026-12-15T11:00:00Z');
  const vote = (voter, on, item = id) => s.req('/roadmap/api/vote', { method: 'POST', json: { item, voter, on } });
  assert.deepEqual(await (await vote(VOTER_A, true)).json(), { votes: 1, voted: true });
  assert.deepEqual(await (await vote(VOTER_A, true)).json(), { votes: 1, voted: true });
  assert.deepEqual(await (await vote(VOTER_B, true)).json(), { votes: 2, voted: true });
  assert.deepEqual(await (await vote(VOTER_A, false)).json(), { votes: 1, voted: false });
  assert.deepEqual(await (await s.req(`/roadmap/api/voted?voter=${VOTER_B}`)).json(), { items: [id] });
  assert.equal((await vote('short', true)).status, 400);
  const task = s.store.createItem({ title: 'Release', type: 'task' }, '2026-12-15T11:00:00Z');
  assert.deepEqual(await (await vote(VOTER_A, true, task)).json(), { votes: 1, voted: true });
  const bug = s.store.createItem({ title: 'Crash', type: 'bug' }, '2026-12-15T11:00:00Z');
  assert.deepEqual(await (await vote(VOTER_A, true, bug)).json(), { votes: 1, voted: true });
  const epic = s.store.createItem({ title: 'Web version', type: 'epic', status: 'planned' }, '2026-12-15T11:00:00Z');
  s.store.createItem({ title: 'Part', status: 'planned', parent_id: epic }, '2026-12-15T11:00:00Z');
  assert.equal((await vote(VOTER_A, true, epic)).status, 400);
  const done = s.store.createItem({ title: 'Old', status: 'done' }, '2026-12-15T11:00:00Z');
  assert.equal((await vote(VOTER_A, true, done)).status, 400);
  await s.close();
});

test('a project has no votes, stays out of Ideas, shows progress, and says on the roadmap how many items it has elsewhere', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const epic = s.store.createItem({ title: 'Office add-in', type: 'epic', status: 'planned' }, t);
  const a = s.store.createItem({ title: 'Word', status: 'planned', parent_id: epic }, t);
  const b = s.store.createItem({ title: 'PowerPoint', status: 'done', parent_id: epic }, t);
  s.store.vote(a, VOTER_A, true, t);
  s.store.vote(b, VOTER_A, true, t);
  s.store.vote(b, VOTER_B, true, t);
  const e = s.store.allItems().byId.get(epic);
  assert.equal(e.votes, 0);
  assert.equal(e.children, 2);
  assert.equal(e.children_done, 1);
  const page = await (await s.req(`/roadmap/${epic}`)).text();
  assert.match(page, /1 of 2 done/);
  assert.match(page, /<progress value="1" max="2">/);
  assert.match(page, /class="item-head novote"/);
  const done = await (await s.req('/roadmap?tab=done')).text();
  assert.match(done, new RegExp(`<a class="parent" href="/roadmap/${epic}">.*Office add-in</a>`));
  const ideas = await (await s.req('/roadmap?tab=ideas')).text();
  assert.match(ideas, new RegExp(`<a class="title" href="/roadmap/${a}">Word</a><a class="parent" href="/roadmap/${epic}">.*Office add-in</a>`));
  assert.doesNotMatch(ideas, /<details open>|<ol class="items sub">|<progress/);
  assert.doesNotMatch(ideas, new RegExp(`<a class="title" href="/roadmap/${epic}"`));
  const roadmap = await (await s.req('/roadmap')).text();
  assert.doesNotMatch(roadmap, /<progress/);
  assert.match(roadmap, new RegExp(`<li class="more">.*<a href="/roadmap/${epic}">Also in this project: 1 done</a></li>`));
  // Finished for a release that isn't out yet counts with that release, not as done.
  s.store.addMilestone('1.3.0');
  const m = s.store.openMilestones().find((x) => x.version === '1.3.0').id;
  s.store.createItem({ title: 'Excel', status: 'done', milestone_id: m, parent_id: epic }, t);
  const roadmap2 = await (await s.req('/roadmap')).text();
  assert.match(roadmap2, new RegExp(`<a href="/roadmap/${epic}">Also in this project: 1 in 1\\.3\\.0, 1 done</a>`));
  assert.match(roadmap, new RegExp(`<span class="n">1</span><a class="title" href="/roadmap/${epic}"><svg class="epic-icon"`));
  assert.match(roadmap, /<\/details>|<span class="vote none" aria-hidden="true"><\/span>/);
  assert.match(roadmap, new RegExp(`<a class="title" href="/roadmap/${a}">Word</a>.*?<button class="vote" type="button" data-item="${a}"`));
  await s.close();
});

test('a project has no status: none shows, none is set, and it is listed only as the head of its items', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  s.store.addMilestone('1.3.0');
  const m = s.store.openMilestones().find((x) => x.version === '1.3.0').id;
  const project = s.store.createItem({ title: 'Office add-in', type: 'epic', status: 'progress', milestone_id: m }, t);
  const empty = s.store.createItem({ title: 'Lonely project', type: 'epic', status: 'done' }, t);
  const word = s.store.createItem({ title: 'Word', status: 'planned', parent_id: project }, t);
  for (const cookie of [undefined, s.adminCookie]) {
    const roadmap = await (await s.req('/roadmap', { cookie })).text();
    const next = roadmap.slice(roadmap.indexOf('id="next-h"'), roadmap.indexOf('id="later-h"'));
    assert.doesNotMatch(next, /Office add-in/);
    assert.match(roadmap, /<details open><summary>.*Office add-in/);
    assert.doesNotMatch(roadmap, new RegExp(`Change the status of Office add-in`));
    assert.doesNotMatch(await (await s.req('/roadmap?tab=done', { cookie })).text(), /Lonely project/);
    const badge = /class="(?:chip )?badge/;
    assert.doesNotMatch(await (await s.req(`/roadmap/${project}`, { cookie })).text(), badge);
    assert.match(await (await s.req(`/roadmap/${word}`, { cookie })).text(), badge);
  }
  assert.equal(s.store.item(project).status, null);
  assert.equal(s.store.item(project).milestone_id, null);
  await s.req(`/roadmap/${project}/edit`, { method: 'POST', form: { status: 'declined', milestone_id: String(m) }, cookie: s.adminCookie });
  assert.equal(s.store.item(project).status, null);
  assert.equal(s.store.item(project).milestone_id, null);
  // Turned into a feature, it starts again as under consideration, and back into a project, it has none.
  await s.req(`/roadmap/${empty}/edit`, { method: 'POST', form: { type: 'feature' }, cookie: s.adminCookie });
  assert.equal(s.store.item(empty).status, 'considering');
  await s.req(`/roadmap/${empty}/edit`, { method: 'POST', form: { type: 'epic' }, cookie: s.adminCookie });
  assert.equal(s.store.item(empty).status, null);
  assert.equal(s.store.events(project).length, 0);
  assert.ok(s.store.item(empty));
  await s.close();
});

test('a database from before projects lost their status is built again, keeping every row, and its projects keep none', () => {
  const path = join(mkdtempSync(join(tmpdir(), 'roadmap-db-')), 'old.sqlite');
  const old = new DatabaseSync(path);
  old.exec(`CREATE TABLE milestones (id INTEGER PRIMARY KEY, version TEXT NOT NULL UNIQUE, closed_at TEXT, changelog TEXT);
    CREATE TABLE items (id INTEGER PRIMARY KEY, type TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'new', title TEXT NOT NULL,
      body TEXT NOT NULL DEFAULT '', lang TEXT, source TEXT NOT NULL DEFAULT 'site', milestone_id INTEGER REFERENCES milestones(id),
      parent_id INTEGER REFERENCES items(id), duplicate_of INTEGER REFERENCES items(id), declined_reason TEXT NOT NULL DEFAULT '',
      notes TEXT NOT NULL DEFAULT '', is_public INTEGER NOT NULL DEFAULT 1, hidden INTEGER NOT NULL DEFAULT 0, hold_reason TEXT,
      sort_order REAL NOT NULL DEFAULT 0, submitter TEXT, github_issue INTEGER, done_version TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
    CREATE TABLE votes (item_id INTEGER NOT NULL REFERENCES items(id), voter TEXT NOT NULL, created_at TEXT NOT NULL, PRIMARY KEY (item_id, voter));
    INSERT INTO milestones (id, version) VALUES (1, '1.1.0');
    INSERT INTO items (id, type, status, title, milestone_id, done_version, created_at, updated_at)
      VALUES (7, 'epic', 'done', 'Office add-in', 1, '1.1.0', 't', 't');
    INSERT INTO items (id, type, status, title, milestone_id, parent_id, created_at, updated_at)
      VALUES (9, 'feature', 'planned', 'Word', 1, 7, 't', 't');
    INSERT INTO votes VALUES (9, '${VOTER_A}', 't');`);
  old.close();
  const store = openDatabase(path);
  assert.equal(store.db.prepare('PRAGMA table_info(items)').all().find((c) => c.name === 'status').notnull, 0);
  assert.deepEqual(store.db.prepare('PRAGMA foreign_key_check').all(), []);
  const project = store.item(7);
  assert.deepEqual([project.title, project.status, project.milestone_id, project.done_version], ['Office add-in', null, null, null]);
  const word = store.item(9);
  assert.deepEqual([word.status, word.milestone_id, word.parent_id], ['planned', 1, 7]);
  assert.equal(store.allItems().byId.get(9).votes, 1);
  store.db.close();
  // Opened again, nothing is left to do.
  openDatabase(path).db.close();
});

test('the owner picks a new item\'s status in its form', async () => {
  const s = await start();
  const form = await (await s.req('/roadmap/new', { cookie: s.adminCookie })).text();
  assert.match(form, /<div class="new-status" data-not-for="epic"><label for="status">Status<\/label>/);
  assert.match(form, /<option value="considering" selected>/);
  assert.doesNotMatch(await (await s.req('/roadmap/new')).text(), /name="status"/);
  const make = (fields) => s.req('/roadmap/new', { method: 'POST', form: { body: '', ...fields }, cookie: s.adminCookie });
  await make({ title: 'Planned already', type: 'feature', status: 'planned' });
  await make({ title: 'No status given', type: 'task' });
  await make({ title: 'Made up', type: 'bug', status: 'sleeping' });
  await make({ title: 'A project', type: 'epic', status: 'progress' });
  const status = (title) => s.store.allItems().items.find((i) => i.title === title).status;
  assert.equal(status('Planned already'), 'planned');
  assert.equal(status('No status given'), 'considering');
  assert.equal(status('Made up'), 'considering');
  assert.equal(status('A project'), null);
  await s.close();
});

test('the owner clicks an item\'s title to edit it', async () => {
  const s = await start();
  const id = s.store.createItem({ title: 'Planned already' }, '2026-12-15T11:00:00Z');
  assert.match(await (await s.req(`/roadmap/${id}`, { cookie: s.adminCookie })).text(), /<h1 data-view data-edit-on-click/);
  assert.doesNotMatch(await (await s.req(`/roadmap/${id}`)).text(), /data-edit-on-click/);
  await s.close();
});

test('the roadmap lists a milestone\'s items under their project, in each milestone they are in', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  s.store.addMilestone('1.0.2');
  const [m] = s.store.milestones().map((x) => x.id);
  const project = s.store.createItem({ title: 'Office add-in', type: 'epic', status: 'planned' }, t);
  s.store.createItem({ title: 'Alone', status: 'planned', milestone_id: m }, t);
  s.store.createItem({ title: 'Word', status: 'planned', milestone_id: m, parent_id: project }, t);
  s.store.createItem({ title: 'PowerPoint', status: 'planned', milestone_id: m, parent_id: project }, t);
  s.store.createItem({ title: 'LibreOffice', status: 'planned', parent_id: project }, t);
  const page = await (await s.req('/roadmap')).text();
  const next = page.slice(page.indexOf('id="next-h"'), page.indexOf('id="later-h"'));
  const later = page.slice(page.indexOf('id="later-h"'));
  for (const part of [next, later]) {
    assert.match(part, /<details open><summary>.*Office add-in/);
    assert.doesNotMatch(part, /class="parent"/);
  }
  assert.ok(next.indexOf('Office add-in') < next.indexOf('Word') && next.indexOf('Word') < next.indexOf('PowerPoint'));
  assert.doesNotMatch(next, /LibreOffice/);
  assert.match(later, /<ol class="items sub">.*LibreOffice/);
  assert.equal(later.match(/Office add-in<\/a>/g).length, 1);
  await s.close();
});

test('a project lists its items in the owner\'s order, hidden ones by status alone, and its timeline tells who joined and left', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const project = s.store.createItem({ title: 'Office add-in', type: 'epic', status: 'planned' }, t);
  const word = s.store.createItem({ title: 'Word', status: 'planned' }, t);
  const secret = s.store.createItem({ title: 'Secret', status: 'done', parent_id: project, hidden: 1 }, t);
  const edit = (id, fields) => s.req(`/roadmap/${id}/edit`, {
    method: 'POST', cookie: s.adminCookie, form: { title: 'x', type: 'feature', status: 'planned', ...fields },
  });
  await edit(word, { title: 'Word', parent_id: String(project) });
  let pub = await (await s.req(`/roadmap/${project}`)).text();
  assert.match(pub, /1 of 2 done/);
  assert.match(pub, /<li class="s-done unlisted">.*Not public yet/);
  assert.doesNotMatch(pub, /Secret/);
  assert.match(pub, new RegExp(`added <a href="/roadmap/${word}">Word</a> to this project`));
  assert.match(await (await s.req(`/roadmap/${word}`)).text(), new RegExp(`added it to the project <a href="/roadmap/${project}">Office add-in</a>`));
  const parts = async () => {
    const page = await (await s.req(`/roadmap/${project}`, { cookie: s.adminCookie })).text();
    return page.slice(page.indexOf('<ul class="parts movable">'));
  };
  const admin = await parts();
  assert.ok(admin.indexOf('>Word<') < admin.indexOf('>Secret<'));
  await s.req(`/roadmap/${word}/move`, { method: 'POST', form: { dir: 'down', list: `${word},${secret}` }, cookie: s.adminCookie });
  const moved = await parts();
  assert.ok(moved.indexOf('>Secret<') < moved.indexOf('>Word<'));
  await edit(word, { title: 'Word', parent_id: '' });
  pub = await (await s.req(`/roadmap/${project}`)).text();
  assert.match(pub, new RegExp(`took <a href="/roadmap/${word}">Word</a> out of this project`));
  await edit(secret, { title: 'Secret', status: 'done', hidden: '1', parent_id: '' });
  pub = await (await s.req(`/roadmap/${project}`)).text();
  assert.match(pub, /took an item that isn't public yet out of this project/);
  const de = await (await s.req(`/de/roadmap/${word}`)).text();
  assert.match(de, /hat es aus dem Projekt <a [^>]+>Office add-in<\/a> genommen/);
  await s.close();
});

test('the owner ticks checkboxes in her own texts and private notes, links commits and edits her comments', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const own = s.store.createItem({ title: 'Plan', source: 'own', body: 'Steps:\n- [ ] one\n- [x] two\n  - [ ] three' }, t);
  const sent = s.store.createItem({ title: 'Sent', body: '- [ ] not mine' }, t);
  const admin = await (await s.req(`/roadmap/${own}`, { cookie: s.adminCookie })).text();
  assert.match(admin, new RegExp(`<div class="text md" data-check="/roadmap/${own}/check"><p>Steps:</p><ul><li class="task"><input type="checkbox" class="tick" data-n="0"> one</li><li class="task"><input type="checkbox" class="tick" data-n="1" checked> two<ul><li class="task"><input type="checkbox" class="tick" data-n="2"> three`));
  assert.match(await (await s.req(`/roadmap/${own}`)).text(), /<input type="checkbox" class="tick" data-n="0" disabled> one/);
  assert.match(await (await s.req(`/roadmap/${sent}`, { cookie: s.adminCookie })).text(), /<input type="checkbox" class="tick" data-n="0" disabled> not mine/);
  let r = await s.req(`/roadmap/${own}/check`, { method: 'POST', form: { n: '2', on: '1' }, cookie: s.adminCookie });
  assert.equal(r.status, 204);
  assert.equal(s.store.item(own).body, 'Steps:\n- [ ] one\n- [x] two\n  - [x] three');
  await s.req(`/roadmap/${own}/check`, { method: 'POST', form: { n: '1', on: '0' }, cookie: s.adminCookie });
  assert.equal(s.store.item(own).body, 'Steps:\n- [ ] one\n- [ ] two\n  - [x] three');
  assert.equal((await s.req(`/roadmap/${own}/check`, { method: 'POST', form: { n: '0', on: '1' } })).status, 404);

  s.store.updateItem(own, { notes: 'Private:\n- [ ] check stereo' }, t);
  assert.match(await (await s.req(`/roadmap/${own}`, { cookie: s.adminCookie })).text(), new RegExp(`<div class="text md" data-view data-check="/roadmap/${own}/check-notes"><p>Private:</p><ul><li class="task"><input type="checkbox" class="tick" data-n="0">`));
  await s.req(`/roadmap/${own}/check-notes`, { method: 'POST', form: { n: '0', on: '1' }, cookie: s.adminCookie });
  assert.equal(s.store.item(own).notes, 'Private:\n- [x] check stereo');

  await s.req(`/roadmap/${own}/comment`, { method: 'POST', form: { body: 'Note: - [ ] later\n- [ ] ask Finn\nFixed in 3f9c2a1b7d, not in 2026121 or decade or the 1.2.0 release, see https://github.com/emXXina/ChemKova/commit/3f9c2a1b7d' }, cookie: s.adminCookie });
  const note = s.store.comments([own])[0];
  const page = await (await s.req(`/roadmap/${own}`)).text();
  assert.match(page, /Fixed in <a class="commit" href="https:\/\/github.com\/emXXina\/ChemKova\/commit\/3f9c2a1b7d">3f9c2a1<\/a>, not in 2026121 or decade/);
  assert.match(page, /see <a href="https:\/\/github.com\/emXXina\/ChemKova\/commit\/3f9c2a1b7d">https:/);
  assert.equal(page.match(/class="commit"/g).length, 1);
  await s.req(`/roadmap/comments/${note.id}/check`, { method: 'POST', form: { n: '0', on: '1' }, cookie: s.adminCookie });
  assert.match(s.store.comment(note.id).body, /^Note: - \[ \] later\n- \[x\] ask Finn\n/);
  r = await s.req(`/roadmap/comments/${note.id}/edit`, { method: 'POST', form: { body: 'Asked Finn' }, cookie: s.adminCookie });
  assert.equal(r.status, 303);
  assert.equal(s.store.comment(note.id).body, 'Asked Finn');
  const theirs = s.store.addComment({ item_id: own, body: 'Mine', voter: VOTER_A }, t);
  assert.equal((await s.req(`/roadmap/comments/${theirs}/edit`, { method: 'POST', form: { body: 'Changed' }, cookie: s.adminCookie })).status, 403);
  assert.equal(s.store.comment(theirs).body, 'Mine');
  await s.close();
});

test('the new item form can drop its template text, the buttons above the list look alike, and switching views keeps the tab', async () => {
  const s = await start();
  const form = await (await s.req('/roadmap/new?type=bug&version=1.0.0%20on%20Windows%2011')).text();
  assert.match(form, /<button class="link clear-template" type="button" data-for="body" hidden>Remove template text<\/button>/);
  assert.match(form, /data-template="## What I did/);
  assert.match(form, /<p class="hint version-hint">Please add your ChemKova version and system, such as 1\.0\.0 on Windows 11\. ChemKova shows its version when you click the bell/);
  assert.doesNotMatch(form, /name="version"/);
  assert.match(form, /## What happened instead\n\n\n## ChemKova version and system\n1\.0\.0 on Windows 11\n+<\/textarea>/);
  const list = await (await s.req('/roadmap')).text();
  assert.match(list, /<a class="button secondary" href="\/roadmap\/new\?type=bug">Report a bug<\/a>\s*<a class="button secondary" href="\/roadmap\/new">Suggest an idea<\/a>/);
  const own = await (await s.req('/roadmap', { cookie: s.adminCookie })).text();
  assert.match(own, /<div class="actions">\s*<a class="button secondary" href="\/roadmap\/new">New item<\/a>\s*<\/div>/);
  assert.doesNotMatch(own, /Report a bug|Suggest an idea/);
  const r = await s.req('/roadmap/admin/view', { method: 'POST', form: {}, cookie: s.adminCookie, headers: { Referer: 'http://localhost/roadmap?tab=bugs' } });
  assert.equal(r.headers.get('location'), '/roadmap?tab=bugs');
  await s.close();
});

test('finished items stay on the roadmap until their milestone is closed, and only then are Done', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  s.store.addMilestone('1.1.0');
  const [m] = s.store.milestones().map((x) => x.id);
  s.store.createItem({ title: 'Finished early', status: 'done', milestone_id: m, done_version: '1.1.0' }, t);
  s.store.createItem({ title: 'Still to do', status: 'planned', milestone_id: m }, t);
  s.store.createItem({ title: 'Website fix', status: 'done' }, t);
  let roadmap = await (await s.req('/roadmap')).text();
  assert.match(roadmap, /Finished early<\/a><span class="labels"><span class="state s-done" title="Done">/);
  assert.doesNotMatch(roadmap, /class="jump"|class="type"/);
  assert.match(roadmap, /<span class="n">1<\/span>/);
  let done = await (await s.req('/roadmap?tab=done')).text();
  assert.doesNotMatch(done, /Finished early/);
  assert.match(done, /Website fix/);
  await s.req(`/roadmap/milestones/${m}/close`, { method: 'POST', form: {}, cookie: s.adminCookie });
  roadmap = await (await s.req('/roadmap')).text();
  assert.doesNotMatch(roadmap, /Finished early/);
  done = await (await s.req('/roadmap?tab=done')).text();
  assert.match(done, /Finished early/);
  assert.match(done, /Still to do/);
  await s.close();
});

test('the owner edits her private notes in place, and what happened has an icon in the timeline', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const id = s.store.createItem({ title: 'Plan' }, t);
  s.store.updateItem(id, { notes: 'Ask Finn' }, t);
  s.store.addEvent(id, { status: 'planned' }, t);
  const page = await (await s.req(`/roadmap/${id}`, { cookie: s.adminCookie })).text();
  assert.match(page, /<div class="notes" data-editable>\s*<button class="edit-pencil" type="button" data-edit aria-label="Edit the private notes"/);
  assert.match(page, new RegExp(`<form class="inline-edit" method="post" action="/roadmap/${id}/notes" data-stay hidden>`));
  assert.match(page, /<li class="event"><p class="who">/);
  const r = await s.req(`/roadmap/${id}/notes`, { method: 'POST', form: { notes: 'Asked Finn\n- [ ] reply' }, cookie: s.adminCookie });
  assert.equal(r.status, 303);
  assert.equal(s.store.item(id).notes, 'Asked Finn\n- [ ] reply');
  assert.equal((await s.req(`/roadmap/${id}/notes`, { method: 'POST', form: { notes: 'x' } })).status, 404);
  assert.doesNotMatch(await (await s.req(`/roadmap/${id}`)).text(), /Asked Finn/);
  await s.close();
});

test('the owner edits the title, details and text in place, each without touching the rest', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  s.store.addMilestone('1.1.0');
  const [m] = s.store.milestones().map((x) => x.id);
  const id = s.store.createItem({ title: 'Old title', body: 'The text', type: 'bug', milestone_id: m, status: 'planned' }, t);
  s.store.updateItem(id, { notes: 'Mine' }, t);
  const page = await (await s.req(`/roadmap/${id}`, { cookie: s.adminCookie })).text();
  assert.doesNotMatch(page, /admin-edit/);
  assert.match(page, /<div class="title-box" data-editable>\s*<h1 data-view data-edit-on-click title="Click to edit the title">Old title<button class="edit-pencil inline"/);
  assert.match(page, /<details class="pick">\s*<summary class="chip badge outline" title="Change the status"[^>]*><svg[^>]*><rect[^]*?<\/svg>Planned/);
  assert.match(page, /<button type="submit" name="status" value="planned" aria-current="true">/);
  assert.match(page, /<summary class="chip add" title="Add a milestone, a project, or hide it"/);
  assert.match(page, /<form class="inline-edit sent-edit"[^>]*>\s*<textarea name="body"[^>]*data-emoji="Add a smiley" data-md>The text<\/textarea>/);
  assert.match(page, /<details class="admin-more">\s*<summary>More actions<\/summary>/);
  await s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { title: 'New title' }, cookie: s.adminCookie });
  let item = s.store.item(id);
  assert.deepEqual([item.title, item.body, item.milestone_id, item.status, item.notes], ['New title', 'The text', m, 'planned', 'Mine']);
  await s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { body: 'Better text' }, cookie: s.adminCookie });
  item = s.store.item(id);
  assert.deepEqual([item.title, item.body, item.milestone_id], ['New title', 'Better text', m]);
  await s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { status: 'progress' }, cookie: s.adminCookie });
  item = s.store.item(id);
  assert.deepEqual([item.title, item.status, item.milestone_id, item.hidden], ['New title', 'progress', m, 0]);
  await s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { milestone_id: '' }, cookie: s.adminCookie });
  await s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { hidden: '1' }, cookie: s.adminCookie });
  item = s.store.item(id);
  assert.deepEqual([item.status, item.milestone_id, item.hidden, item.title], ['progress', null, 1, 'New title']);
  await s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { hidden: '0' }, cookie: s.adminCookie });
  const visitor = await (await s.req(`/roadmap/${id}`)).text();
  assert.doesNotMatch(visitor, /data-edit|admin-more/);
  assert.match(visitor, /<textarea id="comment"[^>]*data-emoji="Add a smiley"/);
  await s.close();
});

test('milestones are listed newest first', async () => {
  const s = await start();
  s.store.addMilestone('1.0.2');
  s.store.addMilestone('1.1.0');
  const page = await (await s.req('/roadmap/milestones', { cookie: s.adminCookie })).text();
  assert.ok(page.indexOf('<h2>1.1.0') < page.indexOf('<h2>1.0.2'));
  await s.close();
});

test('visitors change their own comment for 15 minutes, and a link added then holds it', async () => {
  const s = await start();
  await s.req('/roadmap/new', { method: 'POST', form: { type: 'feature', title: 'Idea', t: s.token(), voter: VOTER_A } });
  await s.req('/roadmap/1/comment', { method: 'POST', form: { body: 'Frist reply', t: s.token(), voter: VOTER_B } });
  const revise = (body, voter) => s.req('/roadmap/comments/1/revise', { method: 'POST', form: { body, voter } });
  assert.equal((await revise('Not mine', VOTER_A)).status, 403);
  assert.equal((await revise('First reply', VOTER_B)).status, 303);
  assert.equal(s.store.comment(1).body, 'First reply');
  assert.equal(s.store.comment(1).hidden, 0);
  const r = await revise('First reply, see example.com', VOTER_B);
  assert.match(r.headers.get('location'), /held=1/);
  assert.deepEqual([s.store.comment(1).hidden, s.store.comment(1).hold_reason], [1, 'link']);
  await s.req('/roadmap/1/comment', { method: 'POST', form: { body: 'Oops, wrong item', t: s.token(), voter: VOTER_B } });
  const withdraw = (id, voter) => s.req(`/roadmap/comments/${id}/withdraw`, { method: 'POST', form: { voter } });
  assert.equal((await withdraw(2, VOTER_A)).status, 403);
  assert.equal((await withdraw(2, VOTER_B)).status, 303);
  assert.equal(s.store.comment(2), undefined);
  s.clock.ms += 17 * 60 * 1000;
  assert.equal((await revise('Too late', VOTER_B)).status, 403);
  assert.equal((await withdraw(1, VOTER_B)).status, 403);
  assert.deepEqual((await (await s.req(`/roadmap/api/mine?item=1&voter=${VOTER_B}`)).json()).editable, []);
  await s.close();
});

test('the owner can hide a new item right away, and texts are Markdown', async () => {
  const s = await start();
  const form = await (await s.req('/roadmap/new', { cookie: s.adminCookie })).text();
  assert.match(form, /<input type="checkbox" name="hidden" value="1"> Hide it right away/);
  await s.req('/roadmap/new', { method: 'POST', form: { type: 'task', title: 'Secret plan', body: '## Steps\n**Bold** and ~~gone~~', hidden: '1' }, cookie: s.adminCookie });
  assert.equal(s.store.item(1).hidden, 1);
  const page = await (await s.req('/roadmap/1', { cookie: s.adminCookie })).text();
  assert.match(page, /<h4>Steps<\/h4><p><strong>Bold<\/strong> and <s>gone<\/s><\/p>/);
  assert.match(page, /data-markdown="\/roadmap\/static\/markdown\.js\?v=/);
  assert.equal((await s.req('/roadmap/static/markdown.js')).status, 200);
  s.store.updateItem(1, { hidden: 0 }, '2026-12-15T12:00:00Z');
  await s.req('/roadmap/1/comment', { method: 'POST', form: { body: '<b>x</b> [a](javascript:alert(1)) [b](https://x.org)', t: s.token(), voter: VOTER_A } });
  s.store.setCommentHidden(1, false);
  const pub = await (await s.req('/roadmap/1', { cookie: s.adminCookie })).text();
  assert.match(pub, /&lt;b&gt;x&lt;\/b&gt; \[a\]\(javascript:alert\(1\)\) \[b\]\(https:\/\/x\.org\)/);
  await s.close();
});

test('an older database loses its unused version and platform columns and keeps its items', async () => {
  const { DatabaseSync } = await import('node:sqlite');
  const { openDatabase } = await import('../src/db.js');
  const path = join(mkdtempSync(join(tmpdir(), 'roadmap-db-')), 'old.sqlite');
  openDatabase(path).createItem({ title: 'Kept' }, '2026-12-15T11:00:00Z');
  const old = new DatabaseSync(path);
  old.exec("ALTER TABLE items ADD COLUMN version TEXT NOT NULL DEFAULT ''; ALTER TABLE items ADD COLUMN platform TEXT NOT NULL DEFAULT ''");
  old.close();
  const store = openDatabase(path);
  assert.equal(store.item(1).title, 'Kept');
  assert.equal('version' in store.item(1), false);
  assert.equal('platform' in store.item(1), false);
});

test('the roadmap shows the first open milestone as Next and the rest in order', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  s.store.addMilestone('1.3.0');
  s.store.addMilestone('1.2.0');
  const [m12, m13] = s.store.milestones().map((m) => m.id);
  s.store.createItem({ title: 'In 1.3', status: 'planned', milestone_id: m13 }, t);
  s.store.createItem({ title: 'In 1.2', status: 'progress', milestone_id: m12 }, t);
  s.store.createItem({ title: 'Someday', status: 'planned' }, t);
  s.store.createItem({ title: 'Just an idea', status: 'considering' }, t);
  const page = await (await s.req('/roadmap')).text();
  const at = (text) => page.indexOf(text);
  assert.ok(at('id="next-h">Next') < at('In 1.2'));
  assert.ok(at('In 1.2') < at('id="v1-3-0-h">1.3.0'));
  assert.ok(at('In 1.3') < at('id="later-h">Later'));
  assert.ok(at('Someday') > at('id="later-h"'));
  assert.equal(at('Just an idea'), -1);
  assert.match(page, /In progress/);
  await s.close();
});

test('the German page uses German texts and links', async () => {
  const s = await start();
  const page = await (await s.req('/de/roadmap')).text();
  assert.match(page, /<html lang="de">/);
  assert.match(page, /Roadmap &amp; Ideen/);
  assert.match(page, /href="\/de\/roadmap\/new\?type=bug">Fehler melden/);
  assert.match(page, /href="\/roadmap" hreflang="en"/);
  await s.close();
});

test('admin actions need the owner\'s cookie', async () => {
  const s = await start();
  const id = s.store.createItem({ title: 'Idea' }, '2026-12-15T11:00:00Z');
  let r = await s.req(`/roadmap/${id}/hide`, { method: 'POST', form: {} });
  assert.equal(r.status, 404);
  assert.equal(s.store.item(id).hidden, 0);
  r = await s.req(`/roadmap/${id}/hide`, { method: 'POST', form: {}, cookie: s.adminCookie });
  assert.equal(r.status, 303);
  assert.equal(s.store.item(id).hidden, 1);
  r = await s.req(`/roadmap/${id}/hide`, { method: 'POST', form: {}, cookie: `${s.adminCookie}x` });
  assert.equal(r.status, 404);
  r = await s.req(`/roadmap/${id}/unhide`, { method: 'POST', form: {}, cookie: s.adminCookie, headers: { Origin: 'https://evil.example' } });
  assert.equal(r.status, 403);
  await s.close();
});

test('the owner edits, replies, and sees hidden items with their reasons', async () => {
  const s = await start();
  await s.req('/roadmap/new', { method: 'POST', form: { type: 'feature', title: 'Spam', body: 'www.spam.example', t: s.token() } });
  const admin = await (await s.req('/roadmap?tab=hidden', { cookie: s.adminCookie })).text();
  assert.match(admin, /Spam/);
  assert.match(admin, /status warn/);
  const page = await (await s.req('/roadmap/1', { cookie: s.adminCookie })).text();
  assert.match(page, /Held automatically: it contains a link/);
  s.store.addMilestone('1.2.0');
  const r = await s.req('/roadmap/1/edit', {
    method: 'POST', cookie: s.adminCookie,
    form: { title: 'Better title', type: 'improvement', status: 'planned', milestone_id: '1', body: 'x', notes: 'secret', is_public: '1' },
  });
  assert.equal(r.status, 303);
  const item = s.store.item(1);
  assert.equal(item.title, 'Better title');
  assert.equal(item.milestone_id, 1);
  assert.equal(item.notes, 'secret');
  await s.req('/roadmap/1/unhide', { method: 'POST', form: {}, cookie: s.adminCookie });
  await s.req('/roadmap/1/comment', { method: 'POST', form: { body: 'Planned for 1.2.0, see https://chemkova.com' }, cookie: s.adminCookie });
  const pub = await (await s.req('/roadmap/1')).text();
  assert.doesNotMatch(pub, /secret/);
  assert.match(pub, /<li id="c\d+" class="has-icon"><span class="ev-icon"><svg[^]*?<\/span>\s*<p class="who"><strong>Pauline<\/strong><span class="tag dev">Developer/);
  assert.match(pub, /<a href="https:\/\/chemkova.com">/);
  await s.close();
});

test('the public view switch shows the page as everyone sees it', async () => {
  const s = await start();
  s.store.createItem({ title: 'Private task', type: 'task', hidden: 1, status: 'planned' }, '2026-12-15T11:00:00Z');
  assert.match(await (await s.req('/roadmap', { cookie: s.adminCookie })).text(), /Private task/);
  const r = await s.req('/roadmap/admin/view', { method: 'POST', form: {}, cookie: s.adminCookie });
  assert.match(r.headers.get('set-cookie'), /ck_view=public/);
  const page = await (await s.req('/roadmap', { cookie: `${s.adminCookie}; ck_view=public` })).text();
  assert.doesNotMatch(page, /Private task/);
  assert.match(page, /Show admin view/);
  await s.close();
});

test('merging keeps every vote once and both texts, and the old address leads to the new one', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const a = s.store.createItem({ title: 'Lookup names', body: 'Text A', status: 'considering' }, t);
  const b = s.store.createItem({ title: 'Name lookup', body: 'Text B', status: 'considering' }, t);
  s.store.vote(a, VOTER_A, true, t);
  s.store.vote(b, VOTER_A, true, t);
  s.store.vote(b, VOTER_B, true, t);
  const r = await s.req(`/roadmap/${b}/merge`, { method: 'POST', form: { into: String(a) }, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), `/roadmap/${a}`);
  assert.equal(s.store.allItems().byId.get(a).votes, 2);
  assert.equal((await s.req(`/roadmap/${b}`)).headers.get('location'), `/roadmap/${a}`);
  const page = await (await s.req(`/roadmap/${a}`)).text();
  assert.match(page, /Text A/);
  assert.match(page, /merged in a duplicate/);
  assert.match(page, /Text B/);
  await s.close();
});

test('closing a milestone marks its tickets Done and drafts the changelog', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  s.store.addMilestone('1.2.0');
  s.store.createItem({ title: 'Word add-in', type: 'feature', status: 'planned', milestone_id: 1 }, t);
  s.store.createItem({ title: 'Charges lost on paste', type: 'bug', status: 'progress', milestone_id: 1 }, t);
  s.store.createItem({ title: 'Nope', status: 'declined', milestone_id: 1 }, t);
  const ask = await (await s.req('/roadmap/milestones/1/close', { cookie: s.adminCookie })).text();
  assert.match(ask, /Close 1.2.0\?/);
  assert.match(ask, /can&#39;t be undone|can't be undone/);
  assert.equal(s.store.item(1).status, 'planned');
  await s.req('/roadmap/milestones/1/close', { method: 'POST', form: {}, cookie: s.adminCookie });
  assert.equal(s.store.item(1).status, 'done');
  assert.equal(s.store.item(1).done_version, '1.2.0');
  assert.equal(s.store.item(3).status, 'declined');
  assert.equal(s.store.milestones()[0].changelog, '### New\n\n- Word add-in\n\n### Fixed\n\n- Charges lost on paste');
  const done = await (await s.req('/roadmap?tab=done')).text();
  assert.match(done, /id="v1-2-0-h">1.2.0 <small>released December 2026/);
  await s.close();
});

test('the owner adds a task, which shows at once, and picks duplicates by title', async () => {
  const s = await start();
  const form = await (await s.req('/roadmap/new', { cookie: s.adminCookie })).text();
  assert.match(form, /<option value="task">Task<\/option>/);
  assert.match(form, /<option value="feature" selected>/);
  await s.req('/roadmap/new', { method: 'POST', form: { type: 'task', title: 'Record the next short' }, cookie: s.adminCookie });
  assert.equal(s.store.item(1).hidden, 0);
  assert.match(await (await s.req('/roadmap/1')).text(), /<button class="vote big"/);
  s.store.createItem({ title: 'Name lookup' }, '2026-12-15T11:00:00Z');
  const page = await (await s.req('/roadmap/2', { cookie: s.adminCookie })).text();
  assert.match(page, /<optgroup label="Task"><option value="1">Record the next short<\/option><\/optgroup>/);
  await s.close();
});

test('the lists show only what their tab doesn\'t already say', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  s.store.createItem({ title: 'Crash on save', type: 'bug' }, t);
  s.store.createItem({ title: 'Old fix', type: 'bug', status: 'done', done_version: '1.0.0' }, t);
  const bugs = await (await s.req('/roadmap?tab=bugs')).text();
  assert.doesNotMatch(bugs, /class="(n|type|labels|state)"/);
  assert.doesNotMatch(bugs, /<span class="label">New/);
  assert.match(await (await s.req('/roadmap?tab=bugs', { cookie: s.adminCookie })).text(), /<span class="owner-labels"><span class="label pill new">New<\/span><\/span>/);
  const done = await (await s.req('/roadmap?tab=done')).text();
  assert.match(done, /<h3 class="kind-h">Fixed<\/h3>\s*<ol class="items">\s*<li><a class="title" href="\/roadmap\/\d+">Old fix<\/a><\/li>/);
  assert.doesNotMatch(done, /class="vote/);
  assert.match(done, /<section class="milestone release" id="other" aria-labelledby="other-h">\s*<details open>\s*<summary><h2 id="other-h">Without a version<span class="fold" aria-hidden="true"><\/span><\/h2><\/summary>/);
  assert.doesNotMatch(done, /<small>[^<]*items?<\/small>/);
  await s.close();
});

test('the owner reorders the roadmap', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const a = s.store.createItem({ title: 'First', status: 'planned' }, t);
  const b = s.store.createItem({ title: 'Second', status: 'planned' }, t);
  await s.req(`/roadmap/${b}/move`, { method: 'POST', form: { dir: 'up', list: `${a},${b}` }, cookie: s.adminCookie });
  const page = await (await s.req('/roadmap')).text();
  assert.ok(page.indexOf('Second') < page.indexOf('First'));
  const c = s.store.createItem({ title: 'Third', status: 'planned' }, t);
  const admin = await (await s.req('/roadmap', { cookie: s.adminCookie })).text();
  assert.match(admin, new RegExp(`<button class="drag" type="button" data-move="/roadmap/${c}/move" data-id="${c}"`));
  assert.doesNotMatch(page, /class="drag"/);
  await s.req(`/roadmap/${c}/move`, { method: 'POST', form: { order: `${c},${a},${b}` }, cookie: s.adminCookie });
  const dragged = await (await s.req('/roadmap')).text();
  assert.ok(dragged.indexOf('Third') < dragged.indexOf('First') && dragged.indexOf('First') < dragged.indexOf('Second'));
  await s.close();
});

test('a deleted item leaves nothing in other timelines that a new item with its id would take for its own', async () => {
  const s = await start();
  const project = s.store.createItem({ title: 'Office add-in', type: 'epic', status: 'planned' }, '2026-12-15T11:00:00Z');
  const make = (title) => s.req('/roadmap/new', { method: 'POST', form: { title, type: 'feature', body: '', parent_id: String(project) }, cookie: s.adminCookie });
  const idOf = (title) => s.store.allItems().items.findLast((i) => i.title === title).id;
  await make('Test1');
  const first = idOf('Test1');
  await s.req(`/roadmap/${first}/delete`, { method: 'POST', form: {}, cookie: s.adminCookie });
  await make('Test2');
  const second = idOf('Test2');
  assert.equal(second, first);
  const page = await (await s.req(`/roadmap/${project}`, { cookie: s.adminCookie })).text();
  assert.equal(page.match(/added <a [^>]+>Test2<\/a> to this project/g).length, 1);
  await s.close();
});

test('the owner changes the status of a project\'s items, takes them out and deletes them from its list', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const project = s.store.createItem({ title: 'Office add-in', type: 'epic', status: 'planned' }, t);
  const word = s.store.createItem({ title: 'Word', status: 'planned', parent_id: project }, t);
  const excel = s.store.createItem({ title: 'Excel', status: 'planned', parent_id: project }, t);
  const page = await (await s.req(`/roadmap/${project}`, { cookie: s.adminCookie })).text();
  assert.match(page, new RegExp(`<form class="menu" method="post" action="/roadmap/${word}/edit" data-stay><input type="hidden" name="back" value="/roadmap/${project}">`));
  assert.match(page, /aria-label="Take Word out of this project"/);
  assert.match(page, /aria-label="Delete Word"/);
  assert.doesNotMatch(await (await s.req(`/roadmap/${project}`)).text(), /row-actions|st-pick/);
  const back = { back: `/roadmap/${project}` };
  let r = await s.req(`/roadmap/${word}/edit`, { method: 'POST', form: { status: 'progress', ...back }, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), `/roadmap/${project}`);
  assert.equal(s.store.item(word).status, 'progress');
  assert.equal(s.store.item(word).parent_id, project);
  r = await s.req(`/roadmap/${word}/edit`, { method: 'POST', form: { parent_id: '', ...back }, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), `/roadmap/${project}`);
  assert.equal(s.store.item(word).parent_id, null);
  r = await s.req(`/roadmap/${excel}/delete`, { method: 'POST', form: back, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), `/roadmap/${project}`);
  assert.equal(s.store.item(excel), undefined);
  r = await s.req(`/roadmap/${word}/edit`, { method: 'POST', form: { status: 'planned', back: 'https://example.com/' }, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), `/roadmap/${word}`);
  await s.close();
});

test('the owner changes an item\'s status from its mark in the lists, or from the empty place of one', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const idea = s.store.createItem({ title: 'Polymers', status: 'considering' }, t);
  const going = s.store.createItem({ title: 'Peptides', status: 'progress' }, t);
  const page = await (await s.req('/roadmap?tab=ideas', { cookie: s.adminCookie })).text();
  const pick = (id, mark) => new RegExp(`<details class="pick state-pick">\\s*<summary [^>]*>${mark}[\\s\\S]*?</summary>\\s*<form class="menu" method="post" action="/roadmap/${id}/edit" data-stay><input type="hidden" name="back" value="/roadmap\\?tab=ideas">`);
  assert.match(page, pick(idea, '<span class="state none"></span>'));
  assert.match(page, pick(going, '<span class="state s-progress"'));
  assert.doesNotMatch(await (await s.req('/roadmap?tab=ideas')).text(), /state-pick|state none/);
  let r = await s.req(`/roadmap/${idea}/edit`, { method: 'POST', form: { status: 'progress', back: '/roadmap?tab=ideas' }, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), '/roadmap?tab=ideas');
  assert.equal(s.store.item(idea).status, 'progress');
  r = await s.req(`/roadmap/${idea}/edit`, { method: 'POST', form: { status: 'done', back: '/roadmap' }, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), '/roadmap');
  r = await s.req(`/roadmap/${idea}/edit`, { method: 'POST', form: { status: 'planned', back: '/roadmap//example.com' }, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), `/roadmap/${idea}`);
  await s.close();
});

test('signed in, the owner is herself in the public view too, and can mark what she sent as a visitor as hers', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const cookie = `${s.adminCookie}; ck_view=public`;
  assert.doesNotMatch(await (await s.req('/roadmap', { cookie })).text(), /New item/);
  const r = await s.req('/roadmap/new', { method: 'POST', form: { title: 'Sent in public view', type: 'bug', body: '' }, cookie });
  const sent = s.store.allItems().items.find((i) => i.title === 'Sent in public view');
  assert.equal(sent.source, 'own');
  assert.equal(r.headers.get('location'), `/roadmap/${sent.id}`);
  await s.req(`/roadmap/${sent.id}/comment`, { method: 'POST', form: { body: 'Me again' }, cookie });
  assert.equal(s.store.comments([sent.id])[0].by_owner, 1);
  const old = s.store.createItem({ title: 'Sent as a visitor', type: 'bug', submitter: VOTER_A }, t);
  s.store.vote(old, VOTER_A, true, t);
  const c = s.store.addComment({ item_id: old, body: 'Visitor words', voter: VOTER_A }, t);
  const page = await (await s.req(`/roadmap/${old}`, { cookie: s.adminCookie })).text();
  assert.match(page, new RegExp(`action="/roadmap/${old}/claim"`));
  assert.match(page, new RegExp(`action="/roadmap/comments/${c}/claim"`));
  await s.req(`/roadmap/${old}/claim`, { method: 'POST', form: {}, cookie: s.adminCookie });
  await s.req(`/roadmap/comments/${c}/claim`, { method: 'POST', form: {}, cookie: s.adminCookie });
  const after = s.store.allItems().byId.get(old);
  assert.equal(after.source, 'own');
  assert.equal(after.votes, 0);
  assert.equal(s.store.comment(c).by_owner, 1);
  const pub = await (await s.req(`/roadmap/${old}`)).text();
  assert.doesNotMatch(pub, /Person A/);
  assert.equal((await s.req(`/roadmap/${old}/claim`, { method: 'POST', form: {} })).status, 404);
  await s.close();
});

test('the owner adds new and existing items to a project from its page', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const project = s.store.createItem({ title: 'Office add-in', type: 'epic', status: 'planned' }, t);
  const word = s.store.createItem({ title: 'Word', status: 'planned' }, t);
  const page = await (await s.req(`/roadmap/${project}`, { cookie: s.adminCookie })).text();
  assert.match(page, new RegExp(`<a class="button secondary" href="/roadmap/new\\?parent=${project}">\\+ New item in this project</a>`));
  assert.match(page, new RegExp(`<option value="${word}">Word</option>`));
  assert.doesNotMatch(await (await s.req(`/roadmap/${project}`)).text(), /parts-add/);
  await s.req(`/roadmap/${project}/add-part`, { method: 'POST', form: { part: String(word) }, cookie: s.adminCookie });
  assert.equal(s.store.item(word).parent_id, project);
  assert.match(await (await s.req(`/roadmap/${project}`)).text(), new RegExp(`added <a href="/roadmap/${word}">Word</a> to this project`));
  const form = await (await s.req(`/roadmap/new?parent=${project}`, { cookie: s.adminCookie })).text();
  assert.match(form, new RegExp(`<input type="hidden" name="parent_id" value="${project}">`));
  assert.match(form, /New item in “Office add-in”/);
  assert.doesNotMatch(form, /<option value="epic"/);
  const r = await s.req('/roadmap/new', { method: 'POST', form: { title: 'Excel', type: 'feature', body: '', parent_id: String(project) }, cookie: s.adminCookie });
  assert.equal(r.headers.get('location'), `/roadmap/${project}`);
  const excel = s.store.allItems().items.find((i) => i.title === 'Excel').id;
  assert.equal(s.store.item(excel).parent_id, project);
  assert.match(await (await s.req(`/roadmap/${project}`)).text(), new RegExp(`added <a href="/roadmap/${excel}">Excel</a> to this project`));
  await s.close();
});

test('a burst of votes from fresh browsers is flagged and can be removed', async () => {
  const s = await start();
  const id = s.store.createItem({ title: 'Popular', status: 'considering' }, '2026-12-15T11:00:00Z');
  for (let i = 0; i < 9; i++) s.store.vote(id, `voter${String(i).padStart(12, '0')}xx`, true, `2026-12-15T11:0${i}:00Z`);
  s.store.vote(id, VOTER_A, true, '2026-12-15T11:30:00Z');
  const page = await (await s.req(`/roadmap/${id}`, { cookie: s.adminCookie })).text();
  assert.match(page, /9 votes within 10 minutes/);
  await s.req(`/roadmap/${id}/clean-votes`, { method: 'POST', form: {}, cookie: s.adminCookie });
  assert.equal(s.store.allItems().byId.get(id).votes, 0);
  await s.close();
});

test('comments show at once, or after a check when held', async () => {
  const s = await start();
  const id = s.store.createItem({ title: 'Idea' }, '2026-12-15T11:00:00Z');
  let r = await s.req(`/roadmap/${id}/comment`, { method: 'POST', form: { body: 'Me too!', t: s.token() } });
  assert.match(r.headers.get('location'), /#c1$/);
  r = await s.req(`/roadmap/${id}/comment`, { method: 'POST', form: { body: 'buy at shop.example.com', t: s.token() } });
  assert.match(r.headers.get('location'), /held=1/);
  const page = await (await s.req(`/roadmap/${id}?held=1`)).text();
  assert.match(page, /Me too!/);
  assert.doesNotMatch(page, /shop.example/);
  assert.match(page, /after a quick check/);
  await s.close();
});

test('comments name their writers per item, without showing their browser IDs', async () => {
  const s = await start();
  await s.req('/roadmap/new', { method: 'POST', form: { type: 'feature', title: 'Idea', t: s.token(), voter: VOTER_A } });
  const comment = (body, voter) => s.req('/roadmap/1/comment', { method: 'POST', form: { body, t: s.token(), ...(voter ? { voter } : {}) } });
  await comment('First reply', VOTER_B);
  await comment('My own idea, more details', VOTER_A);
  await comment('No ID here');
  await comment('Again from B', VOTER_B);
  await s.req('/roadmap/1/comment', { method: 'POST', form: { body: 'Thanks!' }, cookie: s.adminCookie });
  const page = await (await s.req('/roadmap/1')).text();
  // The person who sent the idea is Person A, the first entry of the timeline.
  const who = [...page.matchAll(/<p class="who"><strong>([^<]+)<\/strong>(<span class="tag[^"]*">([^<]+)<\/span>)?/g)]
    .map((m) => (m[3] ? `${m[1]} (${m[3]})` : m[1]));
  assert.deepEqual(who, ['Person A (Author)', 'Person B', 'Person A (Author)', 'Person C', 'Person B', 'Pauline (Developer)']);
  assert.doesNotMatch(page, new RegExp(VOTER_A));
  assert.deepEqual(await (await s.req(`/roadmap/api/mine?item=1&voter=${VOTER_B}`)).json(), {
    comments: [1, 4],
    editable: [{ id: 1, body: 'First reply', minutes: 15 }, { id: 4, body: 'Again from B', minutes: 15 }],
  });
  s.store.createItem({ title: 'Other' }, '2026-12-15T11:00:00Z');
  await s.req('/roadmap/2/comment', { method: 'POST', form: { body: 'Hi', t: s.token(), voter: VOTER_B } });
  const other = await (await s.req('/roadmap/2')).text();
  assert.match(other, /<li id="c\d+" class="has-icon"><span class="ev-icon"><svg[^]*?<\/span>\s*<p class="who"><strong>Person B<\/strong>/);
  await s.close();
});

// A multipart form, as a browser sends it with files.
function multipart(fields, files) {
  const boundary = '----roadmaptest';
  const parts = [];
  for (const [k, v] of Object.entries(fields)) parts.push(Buffer.from(`--${boundary}\r\nContent-Disposition: form-data; name="${k}"\r\n\r\n${v}\r\n`));
  for (const f of files) {
    parts.push(Buffer.from(`--${boundary}\r\nContent-Disposition: form-data; name="files"; filename="${f.name}"\r\nContent-Type: application/octet-stream\r\n\r\n`), f.data, Buffer.from('\r\n'));
  }
  parts.push(Buffer.from(`--${boundary}--\r\n`));
  return { body: Buffer.concat(parts), type: `multipart/form-data; boundary=${boundary}` };
}

const PNG_BYTES = Buffer.from('89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d4944415478da63f8ffff3f0005fe02fe0dc9c1f10000000049454e44ae426082', 'hex');

test('screenshots wait until the owner shows them, and .chemkova files only she sees', async () => {
  const s = await start();
  const form = multipart({ type: 'bug', title: 'Crash on paste', t: s.token() }, [
    { name: 'screen.png', data: PNG_BYTES },
    { name: 'drawing.chemkova', data: Buffer.from('{"version":9,"molecule":{}}') },
  ]);
  const r = await s.req('/roadmap/new', { method: 'POST', body: form.body, headers: { 'Content-Type': form.type } });
  assert.equal(r.headers.get('location'), '/roadmap/1');
  const [png, drawing] = s.store.attachments([1]);
  assert.equal(png.kind, 'image');
  assert.equal(drawing.kind, 'chemkova');
  assert.equal((await s.req(`/roadmap/files/${png.id}`)).status, 404);
  assert.equal((await s.req(`/roadmap/files/${drawing.id}`)).status, 404);
  let page = await (await s.req('/roadmap/1')).text();
  assert.match(page, /A screenshot appears here after a quick check/);
  assert.match(page, /A .chemkova file is attached, which only Pauline can see/);
  await s.req(`/roadmap/files/${png.id}/show`, { method: 'POST', form: {}, cookie: s.adminCookie });
  const shown = await s.req(`/roadmap/files/${png.id}`);
  assert.equal(shown.status, 200);
  assert.equal(shown.headers.get('content-type'), 'image/png');
  assert.match(shown.headers.get('content-security-policy'), /sandbox/);
  page = await (await s.req('/roadmap/1')).text();
  assert.match(page, new RegExp(`<img src="/roadmap/files/${png.id}"`));
  const download = await s.req(`/roadmap/files/${drawing.id}`, { cookie: s.adminCookie });
  assert.match(download.headers.get('content-disposition'), /^attachment; filename\*=UTF-8''drawing\.chemkova/);
  assert.match(s.store.unsentMail()[0].body, /2 files attached: screen.png, drawing.chemkova/);
  await s.close();
});

test('only PNG, JPG and .chemkova files are taken, judged by their content', async () => {
  const s = await start();
  for (const file of [
    { name: 'paper.pdf', data: Buffer.from('%PDF-1.7 ...') },
    { name: 'fake.png', data: Buffer.from('<svg onload="alert(1)"/>') },
    { name: 'broken.chemkova', data: Buffer.from('not json') },
    { name: 'big.png', data: Buffer.concat([PNG_BYTES, Buffer.alloc(2 * 1024 * 1024)]) },
  ]) {
    const form = multipart({ type: 'feature', title: 'Idea', t: s.token() }, [file]);
    const r = await s.req('/roadmap/new', { method: 'POST', body: form.body, headers: { 'Content-Type': form.type } });
    assert.equal(r.status, 400, file.name);
    assert.match(await r.text(), /Only PNG, JPG and .chemkova files/);
  }
  assert.equal(s.store.allItems().items.length, 0);
  await s.close();
});

test('the owner deletes items, comments and files, and is asked first', async () => {
  const s = await start();
  const t0 = '2026-12-15T11:00:00Z';
  const project = s.store.createItem({ title: 'Office add-in', type: 'epic' }, t0);
  const word = s.store.createItem({ title: 'Word', parent_id: project }, t0);
  const dup = s.store.createItem({ title: 'Word again' }, t0);
  s.store.merge(dup, word, t0);
  s.store.vote(word, VOTER_A, true, t0);
  const cid = s.store.addComment({ item_id: word, body: 'Nice' }, t0);
  const ask = await (await s.req(`/roadmap/${word}/delete`, { cookie: s.adminCookie })).text();
  assert.match(ask, /Delete “Word”\?/);
  assert.match(ask, /its 1 comment, the 1 item merged into it and its votes/);
  await s.req(`/roadmap/comments/${cid}/delete`, { method: 'POST', form: {}, cookie: s.adminCookie });
  assert.equal(s.store.comment(cid), undefined);
  await s.req(`/roadmap/${word}/delete`, { method: 'POST', form: {}, cookie: s.adminCookie });
  assert.equal(s.store.item(word), undefined);
  assert.equal(s.store.item(dup), undefined);
  assert.equal(s.store.item(project).title, 'Office add-in');
  assert.equal((await s.req(`/roadmap/${project}/delete`, { method: 'POST', form: {} })).status, 404);
  await s.close();
});

test('a project with items keeps its type, and a merged item shows in the timeline', async () => {
  const s = await start();
  const t0 = '2026-12-15T11:00:00Z';
  const project = s.store.createItem({ title: 'Web version', type: 'epic', status: 'planned' }, t0);
  s.store.createItem({ title: 'Login', parent_id: project, status: 'declined' }, t0);
  s.store.createItem({ title: 'Export', parent_id: project }, t0);
  await s.req(`/roadmap/${project}/edit`, { method: 'POST', form: { title: 'Web version', type: 'feature', status: 'planned' }, cookie: s.adminCookie });
  assert.equal(s.store.item(project).type, 'epic');
  const page = await (await s.req(`/roadmap/${project}`, { cookie: s.adminCookie })).text();
  assert.match(page, /<span class="chip still" title="A project with items stays a project/);
  assert.match(page, /<li class="s-declined"><details class="pick st-pick">\s*<summary class="st"[^>]*>.*?Declined<span class="chev"[\s\S]*?<\/details><span class="what"><a [^>]+>Login<\/a>/);
  assert.match(page, /0 of 1 done/);
  const a = s.store.createItem({ title: 'Name lookup', body: 'Mine' }, t0);
  const b = s.store.createItem({ title: 'Lookup by name', body: 'Theirs' }, t0);
  await s.req(`/roadmap/${b}/merge`, { method: 'POST', form: { into: String(a) }, cookie: s.adminCookie });
  // The merged text stays its own, and shows in the timeline from the merge on.
  assert.equal(s.store.item(a).body, 'Mine');
  const merged = await (await s.req(`/roadmap/${a}`)).text();
  assert.match(merged, new RegExp(`<li class="merge" id="m${b}"><p class="who"><strong>Pauline</strong> <span>merged in a duplicate</span>`));
  assert.match(merged, /<p class="merged-title">Lookup by name<\/p>\s*<p class="who"><strong>Person B<\/strong><span class="tag">Author<\/span>/);
  assert.match(merged, /<div class="text md"><p>Theirs<\/p><\/div>/);
  await s.close();
});

test('tasks have their own tab for everyone, declined items fold away, and a hidden item can be shown', async () => {
  const s = await start();
  const t0 = '2026-12-15T11:00:00Z';
  s.store.createItem({ title: 'Record a short', type: 'task' }, t0);
  s.store.createItem({ title: 'Spam', hidden: 1, hold_reason: 'link' }, t0);
  s.store.createItem({ title: 'Not for ChemKova', status: 'declined', declined_reason: 'Out of scope' }, t0);
  const hidden = await (await s.req('/roadmap?tab=hidden', { cookie: s.adminCookie })).text();
  assert.match(hidden, /Spam/);
  assert.doesNotMatch(hidden, /Record a short/);
  const tasks = await (await s.req('/roadmap?tab=tasks')).text();
  assert.match(tasks, /<a href="\/roadmap\?tab=tasks" aria-current="page">Tasks/);
  assert.match(tasks, /<button class="vote" type="button" data-item="1"/);
  assert.match(await (await s.req('/de/roadmap?tab=tasks')).text(), />Aufgaben </);
  const ideas = await (await s.req('/roadmap?tab=ideas')).text();
  assert.match(ideas, /<summary>Declined \(1\)<\/summary>/);
  await s.req('/roadmap/2/edit', { method: 'POST', form: { hidden: '0' }, cookie: s.adminCookie });
  assert.equal(s.store.item(2).hidden, 0);
  assert.equal(s.store.item(2).hold_reason, null);
  await s.close();
});

test("why an item was declined holds up to 2000 characters of Markdown, like the owner's other texts", async () => {
  const s = await start();
  s.store.createItem({ title: 'Not for ChemKova', status: 'declined' }, '2026-12-15T11:00:00Z');
  const reason = `First line\n${'x'.repeat(2100)}`;
  await s.req('/roadmap/1/edit', { method: 'POST', form: { declined_reason: reason }, cookie: s.adminCookie });
  assert.equal(s.store.item(1).declined_reason, reason.slice(0, 2000));
  const owner = await (await s.req('/roadmap/1', { cookie: s.adminCookie })).text();
  assert.match(owner, /<form class="inline-edit" method="post" action="\/roadmap\/1\/edit" data-stay hidden><p class="edit-prefix"><strong>Declined:<\/strong><\/p>\s*<textarea name="declined_reason" maxlength="2000"[^>]*data-emoji="[^"]+" data-md>First line\nx{1989}<\/textarea>/);
  await s.req('/roadmap/1/edit', { method: 'POST', form: { declined_reason: 'Done **elsewhere** in 3a8c7b1 😊\n\nSee #2' }, cookie: s.adminCookie });
  const page = await (await s.req('/roadmap/1')).text();
  assert.match(page, /<div class="declined"><strong class="prefix">Declined:<\/strong> <div class="text md"><p>Done <strong>elsewhere<\/strong> in <a class="commit" href="https:\/\/github.com\/emXXina\/ChemKova\/commit\/3a8c7b1">3a8c7b1<\/a> 😊<\/p><p>See #2<\/p><\/div><\/div>/);
  await s.close();
});

test('a milestone makes a new item Planned, and done or declined items lose the files nobody needs', async () => {
  const s = await start();
  s.store.addMilestone('1.2.0');
  const form = multipart({ type: 'bug', title: 'Crash', t: s.token() }, [
    { name: 'a.png', data: PNG_BYTES }, { name: 'b.png', data: PNG_BYTES }, { name: 'c.chemkova', data: Buffer.from('{}') },
  ]);
  await s.req('/roadmap/new', { method: 'POST', body: form.body, headers: { 'Content-Type': form.type } });
  const hidden = await (await s.req('/roadmap?tab=hidden', { cookie: s.adminCookie })).text();
  assert.match(hidden, /Screenshots to check/);
  assert.match(await (await s.req('/roadmap', { cookie: s.adminCookie })).text(), /Check them<\/a>/);
  const [a] = s.store.attachments([1]);
  await s.req(`/roadmap/files/${a.id}/show`, { method: 'POST', form: {}, cookie: s.adminCookie });
  await s.req('/roadmap/1/edit', { method: 'POST', form: { title: 'Crash', type: 'bug', status: 'new', milestone_id: '1' }, cookie: s.adminCookie });
  assert.equal(s.store.item(1).status, 'planned');
  await s.req('/roadmap/1/edit', { method: 'POST', form: { title: 'Crash', type: 'bug', status: 'done', milestone_id: '1' }, cookie: s.adminCookie });
  assert.deepEqual(s.store.attachments([1]).map((f) => f.name), ['a.png']);
  await s.close();
});

test('a pasted picture shows where it stands in the text, once the owner shows it', async () => {
  const s = await start();
  const form = multipart({ type: 'bug', title: 'Arrow jumps', t: s.token(), body: 'Where I started:\n[image: pasted-1.png]\nWhat happened:\n[image: pasted-2.png]' },
    [{ name: 'pasted-1.png', data: PNG_BYTES }, { name: 'pasted-2.png', data: PNG_BYTES }]);
  await s.req('/roadmap/new', { method: 'POST', body: form.body, headers: { 'Content-Type': form.type } });
  let page = await (await s.req('/roadmap/1')).text();
  assert.equal(page.match(/a screenshot appears here after a quick check/g).length, 2);
  assert.doesNotMatch(page, /<ul class="pictures">/);
  const [first] = s.store.attachments([1]);
  await s.req(`/roadmap/files/${first.id}/show`, { method: 'POST', form: {}, cookie: s.adminCookie });
  page = await (await s.req('/roadmap/1')).text();
  assert.match(page, new RegExp(`Where I started:<br><a class="inline-pic" href="/roadmap/files/${first.id}">`));
  assert.equal(page.match(/a screenshot appears here after a quick check/g).length, 1);
  await s.close();
});

test('the owner shows or deletes a picture in the text right where it stands', async () => {
  const s = await start();
  const t0 = '2026-12-15T11:00:00Z';
  const id = s.store.createItem({ title: 'Crash', body: 'Like this:\n[image: shot.png]\nThen it closes.' }, t0);
  s.store.addAttachment({ item_id: id, kind: 'image', name: 'shot.png', mime: 'image/png', size: PNG_BYTES.length, file: 'shot-file.png' }, t0);
  writeFileSync(join(s.filesDir, 'shot-file.png'), PNG_BYTES);
  const [f] = s.store.attachments([id]);
  let page = await (await s.req(`/roadmap/${id}`, { cookie: s.adminCookie })).text();
  assert.match(page, new RegExp(`<a class="inline-pic unshown" href="/roadmap/files/${f.id}">.*?</a><span class="file-actions in-text"><span class="label warn">Hidden</span><button class="link" type="submit" form="file-${f.id}-show">Show publicly</button>`));
  assert.match(page, new RegExp(`<form id="file-${f.id}-show" method="post" action="/roadmap/files/${f.id}/show" data-stay hidden></form>`));
  assert.match(page, new RegExp(`<form id="file-${f.id}-delete" [^>]*data-confirm=`));
  assert.doesNotMatch(await (await s.req(`/roadmap/${id}`)).text(), /file-actions|form="file-/);
  await s.req(`/roadmap/files/${f.id}/show`, { method: 'POST', form: {}, cookie: s.adminCookie });
  page = await (await s.req(`/roadmap/${id}`, { cookie: s.adminCookie })).text();
  assert.match(page, new RegExp(`<span class="file-actions in-text"><button class="link" type="submit" form="file-${f.id}-hide">Hide</button>`));
  assert.match(page, new RegExp(`<form id="file-${f.id}-hide" `));
  await s.close();
});

test('text is escaped everywhere', async () => {
  const s = await start();
  await s.req('/roadmap/new', { method: 'POST', form: { type: 'feature', title: '<script>alert(1)</script>', body: '<b>hi</b>', t: s.token() } });
  const page = await (await s.req('/roadmap/1')).text();
  assert.doesNotMatch(page, /<script>alert/);
  assert.match(page, /&lt;b&gt;hi&lt;\/b&gt;/);
  await s.close();
});

test('signing in with GitHub accepts only the owner', async () => {
  let userId = 42;
  const fetchImpl = async (url) => ({
    json: async () => (String(url).includes('access_token') ? { access_token: 'tok' } : { id: userId }),
  });
  const s = await start({ fetchImpl });
  let r = await s.req('/roadmap/admin');
  assert.match(r.headers.get('location'), /^https:\/\/github.com\/login\/oauth\/authorize\?client_id=cid/);
  const state = new URL(r.headers.get('location')).searchParams.get('state');
  const stateCookie = r.headers.get('set-cookie').split(';')[0];
  r = await s.req(`/roadmap/admin/callback?code=c&state=${state}`, { cookie: stateCookie });
  assert.equal(r.status, 303);
  const cookie = r.headers.getSetCookie().find((c) => c.startsWith('ck_admin=')).split(';')[0];
  assert.match(await (await s.req('/roadmap', { cookie })).text(), /Sign out/);
  r = await s.req(`/roadmap/admin/callback?code=c&state=${state}`, { cookie: 'ck_state=other' });
  assert.equal(r.status, 403);
  userId = 7;
  r = await s.req(`/roadmap/admin/callback?code=c&state=${state}`, { cookie: stateCookie });
  assert.equal(r.status, 403);
  await s.close();
});

test('ideas include planned ones, and a search can be cleared', async () => {
  const s = await start();
  s.store.addMilestone('1.2.0');
  s.store.createItem({ title: 'Planned idea', status: 'planned', milestone_id: 1 }, '2026-12-15T11:00:00Z');
  s.store.createItem({ title: 'Shipped idea', status: 'done' }, '2026-12-15T11:00:00Z');
  const ideas = await (await s.req('/roadmap?tab=ideas')).text();
  assert.match(ideas, /Planned idea/);
  assert.match(ideas, /<span class="state s-planned" title="Planned · 1\.2\.0"><svg[^]*?<\/svg><span class="visually-hidden">Planned<\/span><span class="ver">1\.2\.0<\/span><\/span>/);
  assert.doesNotMatch(ideas, /Shipped idea/);
  const search = await (await s.req('/roadmap?q=idea')).text();
  assert.match(search, /<a class="clear" href="\/roadmap"/);
  const inIdeas = await (await s.req('/roadmap?tab=ideas&q=planned')).text();
  assert.match(inIdeas, /<a href="\/roadmap\?tab=ideas&amp;q=planned" aria-current="page">/);
  assert.match(inIdeas, /<input type="hidden" name="tab" value="ideas">/);
  assert.match(inIdeas, /1 result for/);
  assert.match(inIdeas, /<a class="clear" href="\/roadmap\?tab=ideas"/);
  assert.doesNotMatch(inIdeas, /Shipped idea/);
  assert.doesNotMatch(await (await s.req('/roadmap')).text(), /class="clear"/);
  await s.close();
});

test('pages link the stylesheet and script by their content, so a change is fetched at once', async () => {
  const s = await start();
  const page = await (await s.req('/roadmap')).text();
  const css = page.match(/href="(\/roadmap\/static\/roadmap\.css\?v=[0-9a-f]{10})"/)[1];
  assert.match(page, /src="\/roadmap\/static\/roadmap\.js\?v=[0-9a-f]{10}"/);
  assert.match((await s.req(css)).headers.get('cache-control'), /immutable/);
  assert.equal((await s.req('/roadmap/static/roadmap.css')).headers.get('cache-control'), 'no-cache');
  await s.close();
});

test('every page renders in both languages', async () => {
  const s = await start();
  s.store.createItem({ title: 'Idea', status: 'considering' }, '2026-12-15T11:00:00Z');
  for (const base of ['/roadmap', '/de/roadmap']) {
    for (const path of ['', '?tab=ideas', '?tab=bugs', '?tab=done', '?q=idea', '/new', '/new?type=bug', '/thanks', '/1', '?embed=1']) {
      const r = await s.req(base + path);
      assert.equal(r.status, 200, base + path);
    }
    assert.equal((await s.req(`${base}/99`)).status, 404);
    assert.equal((await s.req(`${base}/milestones`, { cookie: s.adminCookie })).status, 200);
  }
  const embed = await (await s.req('/roadmap?embed=1')).text();
  assert.doesNotMatch(embed, /<header class="top">/);
  assert.match(embed, /href="\/roadmap\/new\?embed=1"/);
  await s.close();
});

test('the owner\'s changes of status and milestone show in the timeline, in German too', async () => {
  const s = await start();
  const id = s.store.createItem({ title: 'Word add-in' }, '2026-12-15T11:00:00Z');
  s.store.addMilestone('1.1.0');
  const m = s.store.milestones()[0].id;
  const edit = (form) => s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { title: 'Word add-in', type: 'feature', ...form }, cookie: s.adminCookie });
  await edit({ status: 'new', milestone_id: String(m) });
  await edit({ status: 'progress', milestone_id: String(m) });
  await edit({ status: 'progress', milestone_id: String(m), notes: 'Nothing that shows' });
  const page = await (await s.req(`/roadmap/${id}`)).text();
  const lines = [...page.matchAll(/<li class="event"><p class="who"><strong>Pauline<\/strong> <span>(.*?)<\/span>/g)].map((x) => x[1].replace(/<\/?b>/g, ''));
  assert.deepEqual(lines, ['planned it for 1.1.0 and set it to Planned', 'set it to In progress']);
  await s.req(`/roadmap/milestones/${m}/close`, { method: 'POST', cookie: s.adminCookie });
  const de = await (await s.req(`/de/roadmap/${id}`)).text();
  assert.match(de, /<strong>Pauline<\/strong> <span>hat es in <b>1\.1\.0<\/b> abgeschlossen<\/span>/);
  await s.close();
});

test('a merged item\'s screenshots stay with its text, shown on the item it was merged into', async () => {
  const s = await start();
  const t0 = '2026-12-15T11:00:00Z';
  const a = s.store.createItem({ title: 'Word add-in', body: 'Mine' }, t0);
  const b = s.store.createItem({ title: 'Word plugin', body: 'Like this:\n[image: shot.png]' }, t0);
  s.store.addAttachment({ item_id: b, kind: 'image', name: 'shot.png', mime: 'image/png', size: PNG_BYTES.length, file: 'shot-file.png', shown: 1 }, t0);
  writeFileSync(join(s.filesDir, 'shot-file.png'), PNG_BYTES);
  await s.req(`/roadmap/${b}/merge`, { method: 'POST', form: { into: String(a) }, cookie: s.adminCookie });
  const page = await (await s.req(`/roadmap/${a}`)).text();
  const entry = page.slice(page.indexOf(`id="m${b}"`));
  assert.match(entry, /<a class="inline-pic" href="\/roadmap\/files\/(\d+)">/);
  const id = entry.match(/files\/(\d+)/)[1];
  assert.equal((await s.req(`/roadmap/files/${id}`)).status, 200);
  await s.close();
});

test('pointing at a commit or an item linked in the owner\'s texts shows a preview, if the visitor may see it', async () => {
  const commits = parseCommits(`${'3f9c2a1b7d'.padEnd(40, '0')}\t2026-12-14\tadds frames to lay drawings out on pages\n`);
  const s = await start({ commits });
  const t = '2026-12-15T11:00:00Z';
  const shown = s.store.createItem({ title: 'Frames', type: 'feature', status: 'planned', source: 'own' }, t);
  const hidden = s.store.createItem({ title: 'Secret plan', source: 'own', hidden: 1 }, t);
  const own = s.store.createItem({ title: 'Plan', source: 'own',
    body: `Done in 3f9c2a1b7d and 1234abc. See https://chemkova.com/roadmap/${shown}, [this](https://chemkova.com/de/roadmap/${hidden}) and https://example.com` }, t);
  const page = await (await s.req(`/roadmap/${own}`)).text();
  assert.match(page, /<a class="commit previewed" href="https:\/\/github.com\/emXXina\/ChemKova\/commit\/3f9c2a1b7d">3f9c2a1<span class="link-preview" role="tooltip"><span class="lp-title">Adds frames to lay drawings out on pages<\/span><span class="lp-meta">3f9c2a1 · 14 December 2026<\/span><\/span><\/a>/);
  assert.match(page, /<a class="commit" href="[^"]+1234abc">1234abc<\/a>/);
  assert.match(page, new RegExp(`<a class="previewed" href="https://chemkova.com/roadmap/${shown}">[^<]+<span class="link-preview" role="tooltip"><span class="lp-title">Frames</span><span class="lp-meta">Feature · Planned</span>`));
  assert.match(page, new RegExp(`<a href="https://chemkova.com/de/roadmap/${hidden}">this</a>`));
  assert.match(page, /<a href="https:\/\/example.com">https:\/\/example.com<\/a>/);
  const admin = await (await s.req(`/roadmap/${own}`, { cookie: s.adminCookie })).text();
  assert.match(admin, /<span class="lp-title">Secret plan<\/span>/);
  await s.close();
});

test('the server asks GitHub about a commit the owner names, once, and keeps what it says', async () => {
  const asked = [];
  const sha = 'abc1234'.padEnd(40, '5');
  const fetchImpl = async (url) => {
    asked.push(url);
    if (url.endsWith('/abc1234')) return new Response(JSON.stringify({ sha, commit: { message: 'fixes the arrows\n\nlong text', committer: { date: '2026-12-18T20:00:00Z' } } }), { status: 200 });
    return new Response('{}', { status: 404 });
  };
  const s = await start({ fetchImpl });
  const t = '2026-12-15T11:00:00Z';
  const own = s.store.createItem({ title: 'Plan', source: 'own', body: 'Done in abc1234 and def5678.' }, t);
  assert.doesNotMatch(await (await s.req(`/roadmap/${own}`)).text(), /link-preview/);
  assert.equal(asked.length, 0);
  const page = await (await s.req(`/roadmap/${own}`, { cookie: s.adminCookie })).text();
  assert.deepEqual(asked.sort(), ['https://api.github.com/repos/emXXina/ChemKova/commits/abc1234', 'https://api.github.com/repos/emXXina/ChemKova/commits/def5678']);
  assert.match(page, /<span class="lp-title">Fixes the arrows<\/span><span class="lp-meta">abc1234 · 18 December 2026<\/span>/);
  assert.match(await (await s.req(`/roadmap/${own}`)).text(), /<span class="lp-title">Fixes the arrows<\/span>/);
  await s.req(`/roadmap/${own}`, { cookie: s.adminCookie });
  assert.equal(asked.length, 2);
  s.clock.ms += 11 * 60e3;
  await s.req(`/roadmap/${own}`, { cookie: s.adminCookie });
  assert.deepEqual(asked.slice(2), ['https://api.github.com/repos/emXXina/ChemKova/commits/def5678']);
  await s.close();
});

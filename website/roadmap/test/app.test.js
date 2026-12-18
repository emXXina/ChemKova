// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { start, VOTER_A, VOTER_B } from './helpers.js';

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

test('the template alone counts as no description', async () => {
  const s = await start();
  await s.req('/roadmap/new', { method: 'POST', form: { title: 'Crash', type: 'bug', body: 'What I did:\n\n\nWhat I expected:\n\n\nWhat happened instead:\n\n\n', t: s.token() } });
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
  const task = s.store.createItem({ title: 'Release', type: 'task', hidden: 1 }, '2026-12-15T11:00:00Z');
  assert.equal((await vote(VOTER_A, true, task)).status, 400);
  const bug = s.store.createItem({ title: 'Crash', type: 'bug' }, '2026-12-15T11:00:00Z');
  assert.deepEqual(await (await vote(VOTER_A, true, bug)).json(), { votes: 1, voted: true });
  const epic = s.store.createItem({ title: 'Web version', type: 'epic', status: 'planned' }, '2026-12-15T11:00:00Z');
  s.store.createItem({ title: 'Part', status: 'planned', parent_id: epic }, '2026-12-15T11:00:00Z');
  s.store.vote(epic + 1, VOTER_B, true, '2026-12-15T11:00:00Z');
  assert.deepEqual(await (await vote(VOTER_A, true, epic)).json(), { votes: 2, voted: true });
  const done = s.store.createItem({ title: 'Old', status: 'done' }, '2026-12-15T11:00:00Z');
  assert.equal((await vote(VOTER_A, true, done)).status, 400);
  await s.close();
});

test('an epic adds up its own votes and its children\'s, and shows progress', async () => {
  const s = await start();
  const t = '2026-12-15T11:00:00Z';
  const epic = s.store.createItem({ title: 'Office add-in', type: 'epic', status: 'planned' }, t);
  const a = s.store.createItem({ title: 'Word', status: 'planned', parent_id: epic }, t);
  const b = s.store.createItem({ title: 'PowerPoint', status: 'done', parent_id: epic }, t);
  s.store.vote(a, VOTER_A, true, t);
  s.store.vote(b, VOTER_A, true, t);
  s.store.vote(b, VOTER_B, true, t);
  s.store.vote(epic, VOTER_B, true, t);
  const e = s.store.allItems().byId.get(epic);
  assert.equal(e.votes, 4);
  assert.equal(e.children, 2);
  assert.equal(e.children_done, 1);
  const page = await (await s.req(`/roadmap/${epic}`)).text();
  assert.match(page, /1 of 2 done/);
  const roadmap = await (await s.req('/roadmap')).text();
  assert.match(roadmap, new RegExp(`<a class="parent" href="/roadmap/${epic}">.*Office add-in</a>`));
  await s.close();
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
  assert.match(pub, /<li id="c\d+" class="dev">/);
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

test('the owner adds a task, which stays hidden, and picks duplicates by title', async () => {
  const s = await start();
  const form = await (await s.req('/roadmap/new', { cookie: s.adminCookie })).text();
  assert.match(form, /<option value="task">Task<\/option>/);
  assert.match(form, /<option value="feature" selected>/);
  await s.req('/roadmap/new', { method: 'POST', form: { type: 'task', title: 'Record the next short' }, cookie: s.adminCookie });
  assert.equal(s.store.item(1).hidden, 1);
  assert.equal((await s.req('/roadmap/1')).status, 404);
  s.store.createItem({ title: 'Name lookup' }, '2026-12-15T11:00:00Z');
  const page = await (await s.req('/roadmap/2', { cookie: s.adminCookie })).text();
  assert.match(page, /<optgroup label="Task"><option value="1">Record the next short<\/option><\/optgroup>/);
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
  assert.deepEqual(await (await s.req(`/roadmap/api/mine?item=1&voter=${VOTER_B}`)).json(), { comments: [1, 4] });
  s.store.createItem({ title: 'Other' }, '2026-12-15T11:00:00Z');
  await s.req('/roadmap/2/comment', { method: 'POST', form: { body: 'Hi', t: s.token(), voter: VOTER_B } });
  const other = await (await s.req('/roadmap/2')).text();
  assert.match(other, /<li id="c\d+">\s*<p class="who"><strong>Person B<\/strong>/);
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
  assert.match(page, /<select name="type" disabled>/);
  assert.match(page, /<span class="st">Declined<\/span><a [^>]+>Login<\/a>/);
  assert.match(page, /0 of 1 done/);
  const a = s.store.createItem({ title: 'Name lookup', body: 'Mine' }, t0);
  const b = s.store.createItem({ title: 'Lookup by name', body: 'Theirs' }, t0);
  await s.req(`/roadmap/${b}/merge`, { method: 'POST', form: { into: String(a) }, cookie: s.adminCookie });
  // The merged text stays its own, and shows in the timeline from the merge on.
  assert.equal(s.store.item(a).body, 'Mine');
  const merged = await (await s.req(`/roadmap/${a}`)).text();
  assert.match(merged, new RegExp(`<li class="merge" id="m${b}"><p class="who"><strong>Pauline</strong> <span>merged in a duplicate</span>`));
  assert.match(merged, /<p class="merged-title">Lookup by name<\/p>\s*<p class="who"><strong>Person B<\/strong><span class="tag">Author<\/span>/);
  assert.match(merged, /<div class="text">Theirs<\/div>/);
  await s.close();
});

test('tasks have their own tab, declined items fold away, and Hidden is a checkbox', async () => {
  const s = await start();
  const t0 = '2026-12-15T11:00:00Z';
  s.store.createItem({ title: 'Record a short', type: 'task', hidden: 1 }, t0);
  s.store.createItem({ title: 'Spam', hidden: 1, hold_reason: 'link' }, t0);
  s.store.createItem({ title: 'Not for ChemKova', status: 'declined', declined_reason: 'Out of scope' }, t0);
  const hidden = await (await s.req('/roadmap?tab=hidden', { cookie: s.adminCookie })).text();
  assert.match(hidden, /Spam/);
  assert.doesNotMatch(hidden, /Record a short/);
  assert.match(await (await s.req('/roadmap?tab=tasks', { cookie: s.adminCookie })).text(), /Record a short/);
  assert.equal((await s.req('/roadmap?tab=tasks')).status, 200);
  assert.doesNotMatch(await (await s.req('/roadmap?tab=tasks')).text(), /Record a short/);
  const ideas = await (await s.req('/roadmap?tab=ideas')).text();
  assert.match(ideas, /<summary>Declined \(1\)<\/summary>/);
  await s.req('/roadmap/2/edit', { method: 'POST', form: { title: 'Spam', type: 'feature', status: 'new' }, cookie: s.adminCookie });
  assert.equal(s.store.item(2).hidden, 0);
  assert.equal(s.store.item(2).hold_reason, null);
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
  assert.match(page, new RegExp(`Where I started:\\n<a class="inline-pic" href="/roadmap/files/${first.id}">`));
  assert.equal(page.match(/a screenshot appears here after a quick check/g).length, 1);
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
  assert.match(ideas, /Planned · 1.2.0/);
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

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { openDatabase } from '../src/db.js';
import { flushClosings, githubStatus, pollIssues } from '../src/github.js';
import { start } from './helpers.js';

const config = { githubIssuesToken: 'test-token', githubRepo: 'emXXina/ChemKova' };
const LIST = 'https://api.github.com/repos/emXXina/ChemKova/issues';

function issue(number, updated, extra = {}) {
  return {
    number, title: `Issue ${number}`, body: `Text of ${number}`, user: { login: `someone${number}` },
    labels: [], created_at: updated, updated_at: updated, ...extra,
  };
}

// A stand-in for GitHub: answers by the request's method and path (without its query), or
// fails as told, and records what it was asked.
function fakeGithub(routes) {
  const calls = [];
  const fetchImpl = async (url, init = {}) => {
    const method = init.method || 'GET';
    calls.push({ method, url, body: init.body ? JSON.parse(init.body) : null, auth: init.headers.Authorization });
    const path = url.split('?')[0];
    const page = new URL(url).searchParams.get('page') || '1';
    const answer = routes[`${method} ${path}#${page}`] ?? routes[`${method} ${path}`];
    if (!answer) throw new Error(`no route for ${method} ${url}`);
    const a = typeof answer === 'function' ? answer(url) : answer;
    if (a instanceof Error) throw a;
    if (a.bytes) return new Response(a.bytes, { status: a.status ?? 200, headers: a.headers ?? {} });
    return new Response(JSON.stringify(a.json ?? {}), { status: a.status ?? 200, headers: a.headers ?? {} });
  };
  return { calls, fetchImpl };
}

const at = (s) => () => s;

test('open issues come in as items, pull requests are left out, and the cursor moves to the newest', async () => {
  const store = openDatabase(':memory:');
  const gh = fakeGithub({
    [`GET ${LIST}`]: { json: [
      issue(3, '2026-12-01T10:00:00Z', { labels: [{ name: 'bug' }] }),
      issue(4, '2026-12-02T10:00:00Z', { pull_request: {} }),
      issue(5, '2026-12-03T10:00:00Z'),
    ] },
  });
  const r = await pollIssues(store, config, gh.fetchImpl, at('2026-12-19T12:00:00Z'));
  assert.equal(r.imported.length, 2);
  const bug = store.itemByIssue(3);
  assert.equal(bug.type, 'bug');
  assert.equal(bug.source, 'github');
  assert.equal(bug.created_at, '2026-12-01T10:00:00Z');
  assert.equal(store.itemByIssue(5).type, 'feature');
  assert.equal(store.itemByIssue(4), undefined);
  assert.equal(store.getMeta('github_cursor'), '2026-12-03T10:00:00Z');
  assert.equal(gh.calls[0].auth, 'Bearer test-token');
  assert.equal(new URL(gh.calls[0].url).searchParams.get('since'), null);

  // The next poll asks from just before the cursor and takes nothing twice.
  const again = await pollIssues(store, config, gh.fetchImpl, at('2026-12-19T12:05:00Z'));
  assert.equal(again.imported.length, 0);
  assert.equal(new URL(gh.calls[1].url).searchParams.get('since'), '2026-12-03T09:59:00.000Z');
  assert.equal(store.allItems().items.length, 2);
});

test('after GitHub was out of reach, every issue opened meanwhile comes in, over all pages', async () => {
  const store = openDatabase(':memory:');
  store.setMeta('github_cursor', '2026-12-01T00:00:00Z');
  const down = fakeGithub({ [`GET ${LIST}`]: { status: 401, json: { message: 'Bad credentials' } } });
  let r = await pollIssues(store, config, down.fetchImpl, at('2026-12-05T08:00:00Z'));
  assert.match(r.error, /refused/);
  r = await pollIssues(store, config, down.fetchImpl, at('2026-12-06T08:00:00Z'));
  assert.equal(store.getMeta('github_cursor'), '2026-12-01T00:00:00Z');
  const [s] = githubStatus(store, config, Date.parse('2026-12-06T08:00:00Z'));
  assert.equal(s.level, 'error');
  assert.match(s.message, /since 2026-12-05 08:00 UTC/);
  assert.match(s.message, /Bad credentials/);

  const next = `${LIST}?page=2`;
  const up = fakeGithub({
    [`GET ${LIST}#1`]: { json: [issue(7, '2026-12-02T00:00:00Z'), issue(8, '2026-12-03T00:00:00Z')], headers: { link: `<${next}>; rel="next"` } },
    [`GET ${LIST}#2`]: { json: [issue(9, '2026-12-07T00:00:00Z')] },
  });
  r = await pollIssues(store, config, up.fetchImpl, at('2026-12-08T08:00:00Z'));
  assert.deepEqual([7, 8, 9].map((n) => Boolean(store.itemByIssue(n))), [true, true, true]);
  assert.equal(new URL(up.calls[0].url).searchParams.get('since'), '2026-11-30T23:59:00.000Z');
  assert.equal(store.getMeta('github_cursor'), '2026-12-07T00:00:00Z');
  assert.deepEqual(githubStatus(store, config, Date.parse('2026-12-08T08:00:00Z')), []);
});

test('a page that fails takes in nothing and keeps the cursor', async () => {
  const store = openDatabase(':memory:');
  store.setMeta('github_cursor', '2026-12-01T00:00:00Z');
  const gh = fakeGithub({
    [`GET ${LIST}#1`]: { json: [issue(7, '2026-12-02T00:00:00Z')], headers: { link: `<${LIST}?page=2>; rel="next"` } },
    [`GET ${LIST}#2`]: new Error('network down'),
  });
  const r = await pollIssues(store, config, gh.fetchImpl, at('2026-12-08T08:00:00Z'));
  assert.match(r.error, /network down/);
  assert.equal(store.itemByIssue(7), undefined);
  assert.equal(store.getMeta('github_cursor'), '2026-12-01T00:00:00Z');
});

test('without a token nothing is asked, and the status line says so', async () => {
  const store = openDatabase(':memory:');
  const gh = fakeGithub({});
  await pollIssues(store, {}, gh.fetchImpl);
  await flushClosings(store, {}, gh.fetchImpl);
  assert.equal(gh.calls.length, 0);
  assert.match(githubStatus(store, {}, Date.now())[0].message, /GITHUB_ISSUES_TOKEN/);
});

test('the status line warns two weeks before the token expires', async () => {
  const store = openDatabase(':memory:');
  const gh = fakeGithub({ [`GET ${LIST}`]: { json: [], headers: { 'github-authentication-token-expiration': '2026-12-30 10:00:00 UTC' } } });
  await pollIssues(store, config, gh.fetchImpl, at('2026-12-10T00:00:00Z'));
  assert.equal(store.getMeta('github_token_expires'), '2026-12-30T10:00:00.000Z');
  assert.deepEqual(githubStatus(store, config, Date.parse('2026-12-10T00:00:00Z')), []);
  assert.match(githubStatus(store, config, Date.parse('2026-12-20T00:00:00Z'))[0].message, /expires on 2026-12-30/);
});

test('declining an issue\'s item closes the issue with one comment, also when the closing first fails', async () => {
  const s = await start();
  const id = s.store.createItem({ title: 'From GitHub', source: 'github', github_issue: 12 }, '2026-12-10T00:00:00Z');
  await s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { status: 'declined', declined_reason: 'Out of scope.' }, cookie: s.adminCookie });
  const [c] = s.store.waitingClosings();
  assert.equal(c.issue, 12);
  assert.equal(c.reason, 'not_planned');
  assert.equal(c.body, `Declined: Out of scope. See https://chemkova.com/roadmap/${id}`);

  const ISSUE = 'https://api.github.com/repos/emXXina/ChemKova/issues/12';
  let patchFails = true;
  const gh = fakeGithub({
    [`POST ${ISSUE}/comments`]: { status: 201 },
    [`PATCH ${ISSUE}`]: () => (patchFails ? { status: 502 } : { json: {} }),
  });
  await flushClosings(s.store, config, gh.fetchImpl, at('2026-12-11T00:00:00Z'));
  assert.equal(s.store.waitingClosings().length, 1);
  // Commented but still open: the owner's status line says so.
  const page = await (await s.req('/roadmap', { cookie: s.adminCookie })).text();
  assert.match(page, /GitHub issue #12 got its closing comment but couldn(’|'|&#39;)t be closed \(GitHub answered 502\)/);
  patchFails = false;
  await flushClosings(s.store, config, gh.fetchImpl, at('2026-12-11T00:05:00Z'));
  assert.equal(s.store.waitingClosings().length, 0);
  assert.deepEqual(githubStatus(s.store, config, Date.parse('2026-12-11T00:05:00Z')), []);
  assert.deepEqual(gh.calls.map((x) => x.method), ['POST', 'PATCH', 'PATCH']);
  assert.deepEqual(gh.calls[2].body, { state: 'closed', state_reason: 'not_planned' });
  await s.close();
});

test('an issue whose item is done for an open milestone is closed when the milestone is', async () => {
  const s = await start();
  s.store.addMilestone('1.1.0');
  const m = s.store.milestones()[0].id;
  const id = s.store.createItem({ title: 'From GitHub', source: 'github', github_issue: 20, status: 'planned', milestone_id: m }, '2026-12-10T00:00:00Z');
  await s.req(`/roadmap/${id}/edit`, { method: 'POST', form: { status: 'done' }, cookie: s.adminCookie });
  assert.equal(s.store.waitingClosings().length, 0);
  await s.req(`/roadmap/milestones/${m}/close`, { method: 'POST', cookie: s.adminCookie });
  const [c] = s.store.waitingClosings();
  assert.equal(c.reason, 'completed');
  assert.equal(c.body, `Done in ChemKova 1.1.0. See https://chemkova.com/roadmap/${id}`);
  await s.close();
});

test('merging an issue\'s item closes the issue, pointing at the item it went into', async () => {
  const s = await start();
  const keep = s.store.createItem({ title: 'Kept', source: 'own' }, '2026-12-10T00:00:00Z');
  const id = s.store.createItem({ title: 'From GitHub', source: 'github', github_issue: 21 }, '2026-12-10T00:00:00Z');
  await s.req(`/roadmap/${id}/merge`, { method: 'POST', form: { into: String(keep) }, cookie: s.adminCookie });
  const [c] = s.store.waitingClosings();
  assert.equal(c.body, `Merged into “Kept” on Roadmap & Ideas, where it goes on: https://chemkova.com/roadmap/${keep}`);
  await s.close();
});

test('an issue\'s item is sent by Person A, like any other, and links the issue', async () => {
  const s = await start();
  const id = s.store.createItem({ title: 'From GitHub', source: 'github', github_issue: 12 }, '2026-12-10T00:00:00Z');
  for (const cookie of [undefined, s.adminCookie]) {
    const page = await (await s.req(`/roadmap/${id}`, { cookie })).text();
    assert.match(page, /<strong>Person A<\/strong><span class="tag">Author<\/span>/);
    assert.match(page, /href="https:\/\/github.com\/emXXina\/ChemKova\/issues\/12">Issue #12 on GitHub/);
  }
  await s.close();
});

const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
const ASSET = 'https://github.com/user-attachments/assets';

test('an issue\'s PNG and JPG pictures become the item\'s own, hidden until shown, and other attachments a note', async () => {
  const store = openDatabase(':memory:');
  const filesDir = mkdtempSync(join(tmpdir(), 'roadmap-gh-'));
  const body = [
    'It crashes.',
    `![Screenshot 2026-12-01.png](${ASSET}/a1)`,
    `<img width="400" alt="image" src="${ASSET}/a2" />`,
    `![image](${ASSET}/a3)`,
    `[crash.log](https://github.com/user-attachments/files/9/crash.log)`,
    `${ASSET}/v1`,
    `![big](${ASSET}/a4)`,
    `![gif](${ASSET}/a5)`,
    `![fifth](${ASSET}/a6)`,
  ].join('\n\n');
  const png = { bytes: PNG, headers: { 'content-type': 'image/png' } };
  const gh = fakeGithub({
    [`GET ${LIST}`]: { json: [issue(30, '2026-12-05T00:00:00Z', { body })] },
    [`GET ${ASSET}/a1`]: png,
    [`GET ${ASSET}/a2`]: png,
    [`GET ${ASSET}/a3`]: { status: 404 },
    [`GET ${ASSET}/v1`]: { bytes: Buffer.alloc(10), headers: { 'content-type': 'video/mp4' } },
    [`GET ${ASSET}/a4`]: { bytes: Buffer.concat([PNG, Buffer.alloc(2 * 1024 * 1024)]), headers: { 'content-type': 'image/png' } },
    [`GET ${ASSET}/a5`]: { bytes: Buffer.from('GIF89a'), headers: { 'content-type': 'image/gif' } },
    [`GET ${ASSET}/a6`]: png,
  });
  await pollIssues(store, { ...config, filesDir }, gh.fetchImpl, at('2026-12-06T00:00:00Z'));
  const item = store.itemByIssue(30);
  assert.equal(item.body, [
    'It crashes.',
    '[image: Screenshot 2026-12-01.png]',
    '[image: image.png]',
    '(picture on GitHub)',
    '(file on GitHub: crash.log)',
    '(video on GitHub)',
    '(picture on GitHub: big)',
    '(picture on GitHub: gif)',
    '[image: fifth.png]',
  ].join('\n\n'));
  const files = store.attachments([item.id]);
  assert.deepEqual(files.map((f) => [f.name, f.kind, f.mime, f.shown]), [
    ['Screenshot 2026-12-01.png', 'image', 'image/png', 0],
    ['image.png', 'image', 'image/png', 0],
    ['fifth.png', 'image', 'image/png', 0],
  ]);
  assert.equal(gh.calls.find((c) => c.url === `${ASSET}/a1`).auth, 'Bearer test-token');
  // Three pictures at most, so a fourth isn't even fetched.
  const more = fakeGithub({
    [`GET ${LIST}`]: { json: [issue(31, '2026-12-07T00:00:00Z', { body: [1, 2, 3, 4].map((n) => `![p${n}](${ASSET}/p${n})`).join('\n') })] },
    [`GET ${ASSET}/p1`]: png, [`GET ${ASSET}/p2`]: png, [`GET ${ASSET}/p3`]: png,
  });
  await pollIssues(store, { ...config, filesDir }, more.fetchImpl, at('2026-12-08T00:00:00Z'));
  assert.equal(store.itemByIssue(31).body, '[image: p1.png]\n[image: p2.png]\n[image: p3.png]\n(picture on GitHub: p4)');
});

test('a picture from GitHub shows in its place once the owner shows it', async () => {
  const s = await start();
  const gh = fakeGithub({
    [`GET ${LIST}`]: { json: [issue(40, '2026-12-05T00:00:00Z', { body: `See:\n\n![shot](${ASSET}/s1)` })] },
    [`GET ${ASSET}/s1`]: { bytes: PNG, headers: { 'content-type': 'image/png' } },
  });
  await pollIssues(s.store, { ...config, filesDir: s.filesDir }, gh.fetchImpl, at('2026-12-06T00:00:00Z'));
  const item = s.store.itemByIssue(40);
  const [f] = s.store.attachments([item.id]);
  assert.equal((await s.req(`/roadmap/files/${f.id}`)).status, 404);
  assert.doesNotMatch(await (await s.req(`/roadmap/${item.id}`)).text(), /\[image: shot.png\]/);
  s.store.setAttachmentShown(f.id, true);
  assert.equal((await s.req(`/roadmap/files/${f.id}`)).status, 200);
  assert.match(await (await s.req(`/roadmap/${item.id}`)).text(), new RegExp(`src="/roadmap/files/${f.id}"`));
  await s.close();
});

test('items brought in before attachments were taken in are tidied once on the next poll', async () => {
  const store = openDatabase(':memory:');
  const filesDir = mkdtempSync(join(tmpdir(), 'roadmap-gh-'));
  const raw = `Broken:\n\n<img width="300" alt="Screenshot" src="${ASSET}/e1" />\n\n[notes.pdf](https://github.com/user-attachments/files/5/notes.pdf)`;
  const id = store.createItem({ title: 'Earlier', source: 'github', github_issue: 50, body: raw }, '2026-12-19T10:00:00Z');
  const plain = store.createItem({ title: 'Plain', source: 'github', github_issue: 51, body: 'No files.' }, '2026-12-19T10:00:00Z');
  const gh = fakeGithub({
    [`GET ${LIST}`]: { json: [] },
    [`GET ${ASSET}/e1`]: { bytes: PNG, headers: { 'content-type': 'image/png' } },
  });
  await pollIssues(store, { ...config, filesDir }, gh.fetchImpl, at('2026-12-19T12:00:00Z'));
  assert.equal(store.item(id).body, 'Broken:\n\n[image: Screenshot.png]\n\n(file on GitHub: notes.pdf)');
  assert.deepEqual(store.attachments([id]).map((f) => [f.name, f.shown]), [['Screenshot.png', 0]]);
  assert.equal(store.item(plain).updated_at, '2026-12-19T10:00:00Z');
  await pollIssues(store, { ...config, filesDir }, gh.fetchImpl, at('2026-12-19T12:05:00Z'));
  assert.equal(gh.calls.filter((c) => c.url === `${ASSET}/e1`).length, 1);
  assert.equal(store.attachments([id]).length, 1);
});

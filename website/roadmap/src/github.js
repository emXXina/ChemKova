// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// Brings issues opened on GitHub in as items, and closes them with a comment once their item is
// done, declined or merged. Nothing else goes to GitHub: no labels, milestones or comments.

import { MAX_FILE_BYTES, MAX_FILES, classify, safeName, storeFile } from './files.js';

const API = 'https://api.github.com';
// Issues updated just before the cursor are asked for again, so one updated in the same second
// as the last one seen isn't missed; those already linked are skipped.
const OVERLAP_MS = 60 * 1000;
export const EXPIRY_WARNING_MS = 14 * 86400e3;

function headers(config, extra = {}) {
  return {
    Accept: 'application/vnd.github+json',
    Authorization: `Bearer ${config.githubIssuesToken}`,
    'User-Agent': 'chemkova-roadmap',
    'X-GitHub-Api-Version': '2022-11-28',
    ...extra,
  };
}

async function call(config, fetchImpl, store, path, { method = 'GET', body } = {}) {
  const r = await fetchImpl(path.startsWith('http') ? path : `${API}${path}`, {
    method,
    headers: headers(config, body ? { 'Content-Type': 'application/json' } : {}),
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(20000),
  });
  // A fine-grained token says when it expires with every answer.
  const expires = r.headers.get('github-authentication-token-expiration');
  if (expires) store.setMeta('github_token_expires', new Date(expires.replace(' UTC', 'Z').replace(' ', 'T')).toISOString());
  if (!r.ok) {
    const answer = await r.json().catch(() => ({}));
    const why = r.status === 401 ? 'the token was refused (expired or revoked)'
      : r.status === 403 && r.headers.get('x-ratelimit-remaining') === '0' ? 'the rate limit is reached'
        : r.status === 404 ? 'the repository wasn\'t found, or the token may not read its issues'
          : `GitHub answered ${r.status}`;
    throw new Error(`${why}${answer.message ? ` (${answer.message})` : ''}`);
  }
  return r;
}

function failed(store, err, now) {
  if (!store.getMeta('github_error_since')) store.setMeta('github_error_since', now);
  store.setMeta('github_error', err.message);
}

function worked(store, now) {
  store.setMeta('github_ok', now);
  store.setMeta('github_error', '');
  store.setMeta('github_error_since', '');
}

// Where GitHub keeps what's attached to an issue: dragged in, a file is put in the text as a link
// to one of these, a picture as Markdown or an <img> tag, a video as the bare address.
const URL_RE = String.raw`https://(?:github\.com/(?:user-attachments/(?:assets|files)/|[\w.-]+/[\w.-]+/(?:assets|files)/)|(?:private-)?user-images\.githubusercontent\.com/)[^\s)"'<>]+`;
const ATTACHMENT = new RegExp([
  String.raw`<img\b[^>]*?\bsrc="(${URL_RE})"[^>]*>`,
  String.raw`!\[([^\]\n]*)\]\((${URL_RE})(?:\s+"[^"]*")?\)`,
  String.raw`\[([^\]\n]+)\]\((${URL_RE})\)`,
  `(${URL_RE})`,
].join('|'), 'g');

// Reads at most max bytes, so a large video isn't fetched whole: null when there's more.
async function readCapped(r, max) {
  if (Number(r.headers.get('content-length')) > max) return null;
  const chunks = [];
  let size = 0;
  for await (const chunk of r.body) {
    size += chunk.length;
    if (size > max) return null;
    chunks.push(Buffer.from(chunk));
  }
  return Buffer.concat(chunks);
}

// An issue's text with its attachments in the site's terms: up to three PNG or JPG pictures of
// up to 2 MB each become the item's own, checked by their content and hidden until the owner
// shows them, standing in the text as [image: name] as a pasted one does; everything else, and
// what can't be fetched, becomes a short note, as the issue they're in is linked from the item.
export async function takeAttachments(body, config, fetchImpl = fetch, { taken = 0, names: had = [] } = {}) {
  const found = [...body.matchAll(ATTACHMENT)];
  const pictures = [];
  const names = new Set(had);
  const unique = (name) => {
    let n = name;
    for (let i = 2; names.has(n); i++) n = name.replace(/(\.\w+)$/, ` (${i})$1`);
    names.add(n);
    return n;
  };
  const replacements = [];
  for (const m of found) {
    const [whole, imgUrl, alt, mdUrl, fileName, fileUrl, bareUrl] = m;
    let note;
    if (fileUrl) {
      note = `(file on GitHub: ${fileName})`;
    } else {
      const url = imgUrl || mdUrl || bareUrl;
      const label = (imgUrl ? /\balt="([^"]*)"/.exec(whole)?.[1] : alt)?.trim() || '';
      const named = label && !/^image$/i.test(label) ? label : '';
      let kind = imgUrl || mdUrl ? 'picture' : 'file';
      let data = null;
      if (config.filesDir && taken + pictures.length < MAX_FILES) {
        try {
          const r = await fetchImpl(url, {
            headers: { Authorization: `Bearer ${config.githubIssuesToken}`, 'User-Agent': 'chemkova-roadmap' },
            signal: AbortSignal.timeout(20000),
          });
          const type = r.headers.get('content-type') || '';
          if (type.startsWith('video/')) kind = 'video';
          else if (type.startsWith('image/')) kind = 'picture';
          if (r.ok && kind === 'picture') data = await readCapped(r, MAX_FILE_BYTES);
        } catch { /* left as a note */ }
      }
      const type = data && classify({ filename: '', data });
      if (type?.kind === 'image') {
        const name = unique(`${safeName(named.replace(/\.(png|jpe?g|gif|svg|webp)$/i, '') || 'image')}.${type.ext}`);
        pictures.push({ name, data, type });
        replacements.push([whole, `[image: ${name}]`]);
        continue;
      }
      note = `(${kind} on GitHub${named ? `: ${named}` : ''})`;
    }
    replacements.push([whole, note]);
  }
  let text = body;
  for (const [from, to] of replacements) text = text.replace(from, () => to);
  return { text, pictures };
}

export function hasAttachments(text) {
  return [...String(text).matchAll(ATTACHMENT)].length > 0;
}

function addPictures(store, config, id, pictures, now) {
  for (const p of pictures) {
    store.addAttachment({
      item_id: id, kind: 'image', name: p.name, mime: p.type.mime, size: p.data.length,
      file: storeFile(config.filesDir, p.data, p.type.ext), shown: 0,
    }, now);
  }
}

// Items brought in before attachments were taken in, still holding GitHub's links in their
// text, get the same treatment; once done their text holds none, so each is done once.
async function tidyEarlier(store, config, fetchImpl, now) {
  for (const item of store.githubItems()) {
    if (!hasAttachments(item.body)) continue;
    const files = store.attachments([item.id]);
    const { text, pictures } = await takeAttachments(item.body, config, fetchImpl, {
      taken: files.filter((f) => f.kind === 'image').length, names: files.map((f) => f.name),
    });
    store.transaction(() => {
      store.updateItem(item.id, { body: text.slice(0, 20000) }, now);
      addPictures(store, config, item.id, pictures, item.created_at);
    });
  }
}

function nextPage(link) {
  const m = /<([^>]+)>;\s*rel="next"/.exec(link || '');
  return m ? m[1] : null;
}

// What an issue becomes: a bug if it's labelled so, otherwise a feature, as both are what the
// site's own forms make.
export function itemFromIssue(issue) {
  const bug = (issue.labels || []).some((l) => /bug/i.test(typeof l === 'string' ? l : l.name));
  return {
    type: bug ? 'bug' : 'feature',
    title: String(issue.title || '').trim().slice(0, 200) || `Issue #${issue.number}`,
    body: String(issue.body || '').replace(/\r\n/g, '\n').trim().slice(0, 20000),
    source: 'github',
    github_issue: issue.number,
  };
}

// Asks for every open issue changed since the cursor, all pages, before taking in any, so the
// cursor moves only past what was read whole. While GitHub can't be reached the cursor stays,
// and the next poll that works brings in all that was opened meanwhile.
export async function pollIssues(store, config, fetchImpl = fetch, now = () => new Date().toISOString()) {
  if (!config.githubIssuesToken) return { imported: [] };
  const cursor = store.getMeta('github_cursor');
  const params = new URLSearchParams({ state: 'open', sort: 'updated', direction: 'asc', per_page: '100' });
  if (cursor) params.set('since', new Date(Date.parse(cursor) - OVERLAP_MS).toISOString());
  const issues = [];
  try {
    let url = `/repos/${config.githubRepo}/issues?${params}`;
    while (url) {
      const r = await call(config, fetchImpl, store, url);
      issues.push(...await r.json());
      url = nextPage(r.headers.get('link'));
    }
  } catch (err) {
    failed(store, err, now());
    return { imported: [], error: err.message };
  }
  // The attachments of new issues are fetched first, as the database is written in one go.
  const fresh = new Map();
  for (const issue of issues) {
    if (issue.pull_request || fresh.has(issue.number) || store.itemByIssue(issue.number)) continue;
    const item = itemFromIssue(issue);
    const { text, pictures } = await takeAttachments(item.body, config, fetchImpl);
    fresh.set(issue.number, { item: { ...item, body: text.slice(0, 20000) }, pictures, created: issue.created_at });
  }
  const imported = [];
  let newest = cursor;
  store.transaction(() => {
    for (const issue of issues) {
      if (!newest || issue.updated_at > newest) newest = issue.updated_at;
    }
    for (const { item, pictures, created } of fresh.values()) {
      if (store.itemByIssue(item.github_issue)) continue;
      const id = store.createItem(item, created);
      addPictures(store, config, id, pictures, created);
      imported.push(id);
    }
    if (newest) store.setMeta('github_cursor', newest);
  });
  worked(store, now());
  await tidyEarlier(store, config, fetchImpl, now());
  return { imported };
}

// The comment an issue is closed with, and how: completed for what's done, not planned for the rest.
export function closingFor(item, { version = null, into = null, publicUrl }) {
  const link = (id) => `${publicUrl}/roadmap/${id}`;
  if (item.status === 'duplicate' && into) {
    return { reason: 'not_planned', body: `Merged into “${into.title}” on Roadmap & Ideas, where it goes on: ${link(into.id)}` };
  }
  if (item.status === 'declined') {
    return { reason: 'not_planned', body: `Declined${item.declined_reason ? `: ${item.declined_reason}` : '.'} See ${link(item.id)}` };
  }
  return { reason: 'completed', body: `${version ? `Done in ChemKova ${version}.` : 'Done.'} See ${link(item.id)}` };
}

// Sends the closing comments that wait, oldest first. Each is a comment and then the closing, so a
// comment that went out isn't sent again when only the closing failed.
export async function flushClosings(store, config, fetchImpl = fetch, now = () => new Date().toISOString()) {
  if (!config.githubIssuesToken) return;
  for (const c of store.waitingClosings()) {
    try {
      if (!c.commented) {
        await call(config, fetchImpl, store, `/repos/${config.githubRepo}/issues/${c.issue}/comments`, { method: 'POST', body: { body: c.body } });
        store.markClosing(c.id, { commented: true });
      }
      await call(config, fetchImpl, store, `/repos/${config.githubRepo}/issues/${c.issue}`, { method: 'PATCH', body: { state: 'closed', state_reason: c.reason } });
      store.markClosing(c.id, { sent: now() });
      worked(store, now());
    } catch (err) {
      store.markClosing(c.id, { error: err.message });
      failed(store, err, now());
      return;
    }
  }
}

// For the owner's status line: each message with its level.
export function githubStatus(store, config, nowMs) {
  if (!config.githubIssuesToken) {
    return [{ level: 'warn', message: 'GitHub issues aren\'t brought in: GITHUB_ISSUES_TOKEN isn\'t set.' }];
  }
  const out = [];
  // An issue that has its closing comment but stays open looks finished to whoever reads it there.
  for (const c of store.waitingClosings().filter((w) => w.commented)) {
    out.push({
      level: 'error',
      message: `GitHub issue #${c.issue} got its closing comment but couldn't be closed${c.last_error ? ` (${c.last_error})` : ''}. It's tried again every 5 minutes without commenting again; you can also close it on GitHub yourself.`,
    });
  }
  const waiting = store.waitingClosings().length;
  const error = store.getMeta('github_error');
  if (error) {
    const since = store.getMeta('github_error_since');
    return [...out, {
      level: 'error',
      message: `Reaching GitHub fails${since ? ` since ${since.slice(0, 16).replace('T', ' ')} UTC` : ''}: ${error}. Issues opened meanwhile come in once it works again${waiting ? `, and ${waiting} ${waiting === 1 ? 'issue waits' : 'issues wait'} to be closed` : ''}. If the token expired or was revoked, make a new one, put it in GITHUB_ISSUES_TOKEN and restart the service.`,
    }];
  }
  const expires = store.getMeta('github_token_expires');
  if (expires && Date.parse(expires) - nowMs < EXPIRY_WARNING_MS) {
    out.push({ level: 'warn', message: `The GitHub token ${Date.parse(expires) < nowMs ? 'expired' : 'expires'} on ${expires.slice(0, 10)}. Make a new one, put it in GITHUB_ISSUES_TOKEN and restart the service.` });
  }
  if (waiting > out.filter((m) => m.level === 'error').length) out.push({ level: 'warn', message: `${waiting} GitHub ${waiting === 1 ? 'issue waits' : 'issues wait'} to be closed.` });
  return out;
}

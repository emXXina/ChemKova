// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { TYPES, EDIT_STATUSES } from './db.js';

export function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[c]);
}

// The owner's own texts may hold links; everyone else's are shown as plain text.
function ownerText(text) {
  return esc(text).replace(/https?:\/\/[^\s<]+[^\s<.,;:!?)]/g, (url) => `<a href="${url}">${url}</a>`);
}

const EXT = '<svg class="ext" viewBox="0 0 16 16" width="16" height="16" aria-hidden="true"><path d="M9 2.5h4.5V7M13.5 2.5 7.5 8.5M11.5 9.5v3a1 1 0 0 1-1 1h-7a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1h3" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';

function header(ctx) {
  const { t, lang } = ctx;
  const home = lang === 'de' ? '/de/index.html' : '/index.html';
  const other = lang === 'de' ? ctx.path.replace(/^\/de/, '') : `/de${ctx.path}`;
  return `<header class="top">
    <div class="wrap">
      <a class="brand" href="${home}"><img src="/assets/icon.svg" alt="" width="28" height="28">ChemKova</a>
      <nav class="main" aria-label="${lang === 'de' ? 'Hauptmenü' : 'Main'}">
        <a href="${home}#start">${lang === 'de' ? 'Loslegen' : 'Get started'}</a>
        <a href="${ctx.base}" aria-current="page">Roadmap</a>
        <a href="https://www.youtube.com/@chemkova">Videos${EXT}<span class="visually-hidden"> (YouTube)</span></a>
      </nav>
      <nav class="top" aria-label="${lang === 'de' ? 'Sprache' : 'Language'}">
        <a href="https://github.com/emXXina/ChemKova">GitHub${EXT}</a>
        <span class="divider" aria-hidden="true"></span>
        ${lang === 'de'
    ? `<a href="${esc(other)}" hreflang="en" lang="en">EN</a><a href="${esc(ctx.path)}" aria-current="true">DE</a>`
    : `<a href="${esc(ctx.path)}" aria-current="true">EN</a><a href="${esc(other)}" hreflang="de" lang="de">DE</a>`}
      </nav>
    </div>
  </header>`.replace(/\n {2}/g, '\n');
}

function footer(ctx) {
  if (ctx.lang === 'de') {
    return `<footer>
    <div class="wrap">
      <span>© 2026 M. Pauline Peters · ChemKova steht unter der <a href="https://github.com/emXXina/ChemKova/blob/main/LICENSE">GPL-3.0-or-later</a> · Screenshots und Videos: <a href="/de/pictures.html">CC BY 4.0</a></span>
      <span class="thanks">Danke an W. Finn P. Peters (B.Sc. Chemie, TU Berlin) für die Beratung in Chemie.</span>
      <nav aria-label="Rechtliches"><a href="/de/pictures.html">Bilder verwenden</a> <a href="/impressum.html">Impressum</a> <a href="/datenschutz.html">Datenschutz</a></nav>
    </div>
  </footer>`;
  }
  return `<footer>
    <div class="wrap">
      <span>© 2026 M. Pauline Peters · ChemKova is licensed under the <a href="https://github.com/emXXina/ChemKova/blob/main/LICENSE">GPL-3.0-or-later</a> · Screenshots and videos: <a href="/pictures.html">CC BY 4.0</a></span>
      <span class="thanks">Thanks to W. Finn P. Peters (B.Sc. in Chemistry, TU Berlin) for advice on the chemistry.</span>
      <nav aria-label="Legal"><a href="/pictures.html">Use the pictures</a> <a href="/impressum.html" lang="de">Impressum</a> <a href="/datenschutz.html" lang="de">Datenschutz</a></nav>
    </div>
  </footer>`;
}

function adminBar(ctx) {
  if (!ctx.signedIn) return '';
  const status = ctx.status;
  return `<div class="adminbar">
    <div class="wrap">
      <p class="status ${status.level}" role="status">${status.messages.map(esc).join(' ')}${status.toCheck && ctx.admin ? ` <a href="${ctx.url('', { tab: 'hidden' })}">Check them</a>` : ''}</p>
      <form method="post" action="/roadmap/admin/view"><button class="link" type="submit">${ctx.admin ? 'Show public view' : 'Show admin view'}</button></form>
      ${ctx.admin ? `<a href="${ctx.url('/milestones')}">Milestones</a>` : ''}
      <form method="post" action="/roadmap/admin/logout"><button class="link" type="submit">Sign out</button></form>
    </div>
  </div>`;
}

export function layout(ctx, { title, body, status = 200 }) {
  const html = `<!doctype html>
<html lang="${ctx.lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${esc(title)} · ChemKova</title>
  <meta name="description" content="${esc(ctx.t.intro)}">
  ${ctx.embed || ctx.signedIn ? '<meta name="robots" content="noindex">' : ''}
  <link rel="icon" href="/assets/icon.svg" type="image/svg+xml">
  <link rel="icon" href="/assets/icon-32.png" type="image/png" sizes="32x32">
  <link rel="stylesheet" href="/style.css">
  <link rel="stylesheet" href="${ctx.assets['roadmap.css']}">
  <script src="${ctx.assets['roadmap.js']}" defer></script>
</head>
<body data-base="/roadmap"${ctx.embed ? ' class="embed"' : ''}>
  ${ctx.embed ? '' : header(ctx)}
  ${adminBar(ctx)}
  <main class="roadmap">
    <div class="wrap">
${body}
    </div>
  </main>
  ${ctx.embed ? '' : footer(ctx)}
</body>
</html>
`;
  return { status, html };
}

function voteButton(ctx, item, big = false) {
  const { t } = ctx;
  const open = ['new', 'considering', 'planned', 'progress'].includes(item.status);
  if (item.type === 'task' || !open) {
    return `<span class="vote static" title="${esc(t.votes(item.votes))}">${item.votes}</span>`;
  }
  const label = `${t.vote}, ${t.votes(item.votes)}`;
  return `<button class="vote${big ? ' big' : ''}" type="button" data-item="${item.id}" aria-pressed="false" aria-label="${esc(label)}">▲ <span class="count">${item.votes}</span></button>`;
}

function labels(ctx, item, showPlanned) {
  const { t } = ctx;
  const out = [];
  if (item.status === 'new') out.push(`<span class="label">${t.labelNew}</span>`);
  if (item.status === 'progress') out.push(`<span class="label">${t.statuses.progress}${showPlanned && item.milestone ? ` · ${esc(item.milestone)}` : ''}</span>`);
  if (item.status === 'declined') out.push(`<span class="label muted">${t.statuses.declined}</span>`);
  if (showPlanned && item.status === 'done') out.push(`<span class="label muted">${t.statuses.done}${item.done_version ? ` · ${esc(item.done_version)}` : ''}</span>`);
  if (showPlanned && item.status === 'planned') out.push(`<span class="label muted">${t.statuses.planned}${item.milestone ? ` · ${esc(item.milestone)}` : ''}</span>`);
  if (ctx.admin && item.hidden) out.push(`<span class="label warn">${t.hiddenLabel}</span>`);
  if (ctx.admin && item.suspicious?.length) out.push('<span class="label warn">Suspicious votes</span>');
  return out.join('');
}

const EPIC_ICON = '<svg class="epic-icon" viewBox="0 0 16 16" width="16" height="16" aria-hidden="true"><path d="M8 1.75 14.25 5 8 8.25 1.75 5Z M1.75 8 8 11.25 14.25 8 M1.75 11 8 14.25 14.25 11" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linejoin="round"/></svg>';

function itemRow(ctx, item, n, moveIds, showPlanned) {
  const move = ctx.admin && moveIds
    ? `<span class="move">${['up', 'down'].map((d) => `<form method="post" action="${ctx.url(`/${item.id}/move`)}"><input type="hidden" name="dir" value="${d}"><input type="hidden" name="list" value="${moveIds.join(',')}"><button type="submit" aria-label="Move ${d}">${d === 'up' ? '↑' : '↓'}</button></form>`).join('')}</span>`
    : '';
  const isEpic = item.type === 'epic';
  const epic = isEpic && item.children
    ? `<span class="progress" title="${esc(ctx.t.progress(item.children_done, item.children))}"><progress class="bar" value="${item.children_done}" max="${item.children}">${esc(ctx.t.progress(item.children_done, item.children))}</progress><span aria-hidden="true">${item.children_done}/${item.children}</span></span>`
    : '';
  const parent = item.parent
    ? `<a class="parent" href="${ctx.url(`/${item.parent.id}`)}">${EPIC_ICON}<span class="visually-hidden">${esc(ctx.t.partOf)} </span>${esc(item.parent.title)}</a>`
    : '';
  const title = `<a class="title" href="${ctx.url(`/${item.id}`)}">${isEpic ? EPIC_ICON : ''}${esc(item.title)}</a>`;
  return `<li${isEpic ? ' class="epic"' : ''}><span class="n">${n}</span>${voteButton(ctx, item)}${parent ? `<span class="what">${title}${parent}</span>` : title}${epic}${labels(ctx, item, showPlanned)}<span class="type">${ctx.t.types[item.type]}</span>${move}</li>`;
}

function itemList(ctx, items, { numbered = true, movable = false, showPlanned = false } = {}) {
  if (!items.length) return `<p class="empty">${ctx.t.emptyList}</p>`;
  const ids = movable ? items.map((i) => i.id) : null;
  return `<ol class="items${numbered ? '' : ' plain'}">\n${items.map((it, i) => itemRow(ctx, it, i + 1, ids, showPlanned)).join('\n')}\n</ol>`;
}

function tabs(ctx, active, counts) {
  const { t } = ctx;
  const q = ctx.query.q ? { q: ctx.query.q } : {};
  const tab = (key, label) => `<a href="${esc(ctx.url('', key === 'roadmap' ? q : { tab: key, ...q }))}"${active === key ? ' aria-current="page"' : ''}>${label} <span class="count">${counts[key]}</span></a>`;
  return `<nav class="tabs" aria-label="${ctx.lang === 'de' ? 'Ansicht' : 'View'}">
        ${tab('roadmap', t.tabRoadmap)}
        ${tab('ideas', t.tabIdeas)}
        ${tab('bugs', t.tabBugs)}
        ${tab('done', t.tabDone)}
        ${ctx.admin ? tab('tasks', 'Tasks') : ''}
        ${ctx.admin ? tab('hidden', t.tabHidden) : ''}
        <form class="search" role="search" method="get" action="${ctx.base}">
          ${ctx.embed ? '<input type="hidden" name="embed" value="1">' : ''}
          ${active !== 'roadmap' ? `<input type="hidden" name="tab" value="${active}">` : ''}
          <input type="search" name="q" value="${esc(ctx.query.q || '')}" placeholder="${esc(t.searchLabel)}" aria-label="${esc(t.searchLabel)}">
          ${ctx.query.q ? `<a class="clear" href="${ctx.url('', active === 'roadmap' ? {} : { tab: active })}" aria-label="${esc(t.clearSearch)}" title="${esc(t.clearSearch)}">×</a>` : ''}
        </form>
      </nav>`;
}

function head(ctx) {
  const { t } = ctx;
  return `<div class="head">
        <div>
          <h1>${esc(t.pageTitle)}</h1>
          <p>${esc(t.intro)}</p>
        </div>
        <div class="actions">
          <a class="button secondary" href="${ctx.url('/new', { type: 'bug' })}">${t.reportBug}</a>
          <a class="button" href="${ctx.url('/new')}">${ctx.admin ? 'New item' : t.suggestIdea}</a>
        </div>
      </div>`;
}

export function overview(ctx, { tab, sections, counts }) {
  const { t } = ctx;
  let content;
  if (tab === 'roadmap' || tab === 'done') {
    const roadmap = tab === 'roadmap';
    const jump = sections.filter((s) => s.items.length);
    content = `<div class="columns">
        <div class="groups">
${roadmap ? '' : `          <p class="note">${t.doneNote}</p>\n`}${sections.length ? sections.map((s) => `          <section class="milestone" id="${s.id}" aria-labelledby="${s.id}-h">
            <h2 id="${s.id}-h">${esc(s.title)} <small>${esc(s.note ? `${s.note} · ` : '')}${t.items(s.items.length)}</small></h2>
            ${itemList(ctx, s.items, { movable: roadmap, numbered: roadmap })}
          </section>`).join('\n') : `<p class="empty">${roadmap ? t.emptyRoadmap : t.emptyList}</p>`}
        </div>
        <aside class="jump" aria-labelledby="jump-h">
          ${jump.length > 1 ? `<h2 id="jump-h">${t.jumpTo}</h2>
          <ul>${jump.map((s) => `<li><a href="#${s.id}">${esc(s.title)}</a><span>${s.items.length}</span></li>`).join('')}</ul>` : ''}
          ${roadmap ? `<p>${t.voteNote}</p>` : ''}
        </aside>
      </div>`;
  } else {
    content = sections.map((s) => `<section class="milestone">
        ${s.note ? `<p class="note">${esc(s.note)}</p>` : ''}
        ${s.title ? `<h2>${esc(s.title)} <small>${t.items(s.items.length)}</small></h2>` : ''}
        ${itemList(ctx, s.items, { numbered: tab !== 'hidden', showPlanned: true })}
        ${s.extra || ''}
      </section>`).join('\n');
  }
  return layout(ctx, {
    title: t.pageTitle,
    body: `      ${head(ctx)}
      ${tabs(ctx, tab, counts)}
      ${ctx.query.q ? `<p class="results" role="status">${esc(t.results(counts[tab], ctx.query.q))}</p>` : ''}
      ${content}`,
  });
}

export function heldComments(ctx, comments) {
  if (!comments.length) return '';
  return `<h2 class="check-h">Hidden comments</h2><ul class="comments">${comments.map((c) => `<li><p class="meta"><a href="${ctx.url(`/${c.item_id}`)}#c${c.id}">#${c.item_id} ${esc(c.title)}</a>${c.hold_reason ? ` · held: ${esc(c.hold_reason.split(',').map((r) => ctx.t.held[r] || r).join(', '))}` : ''}</p><div class="text">${esc(c.body)}</div></li>`).join('')}</ul>`;
}

function commentForm(ctx, item) {
  const { t } = ctx;
  return `<form class="comment-form" method="post" action="${ctx.url(`/${item.id}/comment`)}" enctype="multipart/form-data">
          <h3>${ctx.admin ? 'Reply' : t.addComment}</h3>
          <label class="visually-hidden" for="comment">${t.commentLabel}</label>
          <textarea id="comment" name="body" rows="4" maxlength="5000" required></textarea>
          <label for="files">${t.filesLabel}</label>
          <input id="files" name="files" type="file" multiple accept=".png,.jpg,.jpeg,.chemkova,image/png,image/jpeg">
          <p class="hint">${t.filesHint}</p>
          ${ctx.admin ? '' : spamFields(ctx)}
          ${ctx.admin ? '' : `<p class="hint">${t.publicNote}</p>`}
          <button class="button secondary" type="submit">${t.send}</button>
        </form>`;
}

function spamFields(ctx) {
  return `<div class="hp" aria-hidden="true"><label for="website">${ctx.t.honeypot}</label><input id="website" name="website" tabindex="-1" autocomplete="off"></div>
          <input type="hidden" name="t" value="${ctx.formToken}">
          <input type="hidden" name="voter" value="">`;
}

const COPY_ICON = '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true"><rect x="5.5" y="5.5" width="8" height="8" rx="1.5" fill="none" stroke="currentColor" stroke-width="1.3"/><path d="M10.5 3.5v-.5A1.5 1.5 0 0 0 9 1.5H3A1.5 1.5 0 0 0 1.5 3v6A1.5 1.5 0 0 0 3 10.5h.5" fill="none" stroke="currentColor" stroke-width="1.3"/></svg>';

export function copyable(id, text, rows) {
  return `<div class="copyable">
            <textarea id="${id}" rows="${rows}" readonly>${esc(text)}</textarea>
            <button class="copy" type="button" data-copy="${id}" aria-label="Copy" title="Copy" hidden>${COPY_ICON}</button>
          </div>`;
}

// A description holds the texts merged into it, each after a line "## #18: Its title".
const MERGED_LINE = /^## #(\d+): (.*)$/;

// A pasted picture stands in the text as "[image: its name]", and is shown right there.
const PICTURE_TOKEN = /\[image: ([^\]\n]+)\]/g;

export function picturesIn(text) {
  return new Set([...text.matchAll(PICTURE_TOKEN)].map((m) => m[1]));
}

function withPictures(ctx, html, files) {
  return html.replace(PICTURE_TOKEN, (token, name) => {
    const f = files.find((x) => x.kind === 'image' && esc(x.name) === name);
    if (!f) return token;
    if (!f.shown && !ctx.admin) return `<span class="note">(${ctx.t.pictureWaiting})</span>`;
    return `<a class="inline-pic${f.shown ? '' : ' unshown'}" href="${ctx.url(`/files/${f.id}`)}"><img src="${ctx.url(`/files/${f.id}`)}" alt="${esc(ctx.t.pictureAlt(f.name))}" loading="lazy"></a>`;
  });
}

function textHtml(ctx, text, owner, files) {
  return withPictures(ctx, owner ? ownerText(text) : esc(text), files);
}

function bodyHtml(ctx, text, owner, files = []) {
  const parts = [];
  let chunk = [];
  const flush = () => {
    const joined = chunk.join('\n').trim();
    if (joined) parts.push(`<div class="text">${textHtml(ctx, joined, owner, files)}</div>`);
    chunk = [];
  };
  for (const line of text.split('\n')) {
    const m = line.match(MERGED_LINE);
    if (m) {
      flush();
      parts.push(`<h3 class="merged-h">${ctx.t.mergedFrom(m[1])}: ${esc(m[2])}</h3>`);
    } else chunk.push(line);
  }
  flush();
  return parts.join('\n        ');
}

export function mergedText(item) {
  return `## #${item.id}: ${item.title}\n${item.body.trim()}`.trim();
}

function attachmentList(ctx, all, text = '') {
  const { t } = ctx;
  const inText = picturesIn(text);
  const files = all.filter((f) => !(f.kind === 'image' && inText.has(f.name)));
  const pictures = files.filter((f) => f.kind === 'image' && (f.shown || ctx.admin));
  const others = files.filter((f) => f.kind === 'chemkova');
  const waiting = files.filter((f) => f.kind === 'image' && !f.shown).length;
  if (!pictures.length && !others.length && !waiting) return '';
  const adminButtons = (f) => (ctx.admin ? `<span class="file-actions">
              ${f.kind === 'image' ? `<form method="post" action="${ctx.url(`/files/${f.id}/${f.shown ? 'hide' : 'show'}`)}"><button class="link" type="submit">${f.shown ? 'Hide' : 'Show publicly'}</button></form>` : ''}
              <form method="post" action="${ctx.url(`/files/${f.id}/delete`)}" data-confirm="Delete ${esc(f.name)}? This can't be undone." data-yes="Delete" data-no="Cancel"><button class="link danger" type="submit">Delete</button></form>
            </span>` : '');
  return `<div class="files">
          ${pictures.length ? `<ul class="pictures">${pictures.map((f) => `<li${f.shown ? '' : ' class="unshown"'}>
            <a href="${ctx.url(`/files/${f.id}`)}"><img src="${ctx.url(`/files/${f.id}`)}" alt="${esc(t.pictureAlt(f.name))}" loading="lazy"></a>
            ${ctx.admin && !f.shown ? `<span class="label warn">${t.hiddenLabel}</span>` : ''}${adminButtons(f)}
          </li>`).join('')}</ul>` : ''}
          ${!ctx.admin && waiting ? `<p class="note">${t.picturesWaiting(waiting)}</p>` : ''}
          ${others.length ? (ctx.admin
    ? `<ul class="chemkova-files">${others.map((f) => `<li><a href="${ctx.url(`/files/${f.id}`)}" download>${esc(f.name)}</a> <span class="note">${Math.ceil(f.size / 1024)} KB · only you can see it</span>${adminButtons(f)}</li>`).join('')}</ul>`
    : `<p class="note">${t.chemkovaFiles(others.length)}</p>`) : ''}
        </div>`;
}

function adminItemForm(ctx, item, data) {
  const opt = (values, current, names) => values.map((v) => `<option value="${esc(v)}"${String(v) === String(current ?? '') ? ' selected' : ''}>${esc(names ? names[v] ?? v : v)}</option>`).join('');
  const isProjectWithItems = item.type === 'epic' && data.hasChildren;
  const types = item.parent_id ? TYPES.filter((v) => v !== 'epic') : TYPES;
  const epics = data.epics.filter((e) => e.id !== item.id);
  return `<details class="admin-edit">
        <summary>Edit</summary>
        <form method="post" action="${ctx.url(`/${item.id}/edit`)}">
          <fieldset class="grid">
            <legend>Yours to keep up to date</legend>
            <label>Type <select name="type"${isProjectWithItems ? ' disabled' : ''}>${opt(types, item.type, ctx.t.types)}</select>
              ${isProjectWithItems ? '<small>A project with items stays a project. Move its items out first.</small>' : ''}</label>
            <label>Status <select name="status">${opt(EDIT_STATUSES, item.status, ctx.t.statuses)}</select></label>
            <label>Milestone <select name="milestone_id" title="Giving it a milestone makes a new item Planned."><option value="">None</option>${data.milestones.map((m) => `<option value="${m.id}"${m.id === item.milestone_id ? ' selected' : ''}>${esc(m.version)}${m.closed_at ? ' (closed)' : ''}</option>`).join('')}</select></label>
            ${item.type === 'epic' ? '' : `<label>Part of project <select name="parent_id"><option value="">None</option>${epics.map((e) => `<option value="${e.id}"${e.id === item.parent_id ? ' selected' : ''}>${esc(e.title)}</option>`).join('')}</select></label>`}
            <label class="check"><input type="checkbox" name="hidden" value="1"${item.hidden ? ' checked' : ''}> Hidden from visitors</label>
            <label class="wide">If you decline it: one line on why, shown to everyone under the title <input name="declined_reason" value="${esc(item.declined_reason)}" maxlength="300" placeholder="For example: This is outside what ChemKova is meant to do."></label>
            <label class="wide">Private notes <textarea name="notes" rows="4" maxlength="20000">${esc(item.notes)}</textarea></label>
          </fieldset>
          <fieldset class="grid">
            <legend>As it was sent</legend>
            <label class="wide">Title <input name="title" value="${esc(item.title)}" maxlength="200" required></label>
            <label class="wide">Description <textarea name="body" rows="10" maxlength="40000">${esc(item.body)}</textarea>
              <small>A line “## #18: Its title” starts the text merged in from #18.</small></label>
            <label>Version and system <input name="version" value="${esc(item.version)}" maxlength="200"></label>
          </fieldset>
          <button class="button" type="submit">Save</button>
        </form>
        <div class="admin-actions">
          <div class="merge-block">
            <form method="post" action="${ctx.url(`/${item.id}/merge`)}" class="merge"><label for="merge-into">Duplicate of</label><select id="merge-into" name="into" required><option value="">Choose the item it repeats…</option>${['feature', 'improvement', 'bug', 'epic', 'task'].map((type) => {
    const group = data.others.filter((o) => o.type === type);
    return group.length ? `<optgroup label="${esc(ctx.t.types[type])}">${group.map((o) => `<option value="${o.id}">${esc(o.title)}</option>`).join('')}</optgroup>` : '';
  }).join('')}</select><button class="button secondary" type="submit">Merge</button></form>
            <p class="merge-note">This item is merged into the one you choose.</p>
          </div>
          <div class="other-actions">
            ${item.suspicious?.length ? `<form method="post" action="${ctx.url(`/${item.id}/clean-votes`)}"><button class="button secondary" type="submit">Remove ${item.freshVoters.length} suspicious votes</button></form>` : ''}
            <a class="button secondary danger delete" href="${ctx.url(`/${item.id}/delete`)}">Delete…</a>
          </div>
        </div>
      </details>`;
}

export function itemPage(ctx, item, data) {
  const { t } = ctx;
  const meta = [
    `<span class="label${item.status === 'new' ? '' : ' muted'}">${t.statuses[item.status]}</span>`,
    `<span>${t.types[item.type]}</span>`,
    item.milestone ? `<span>${t.milestone} ${esc(item.milestone)}</span>` : '',
    item.done_version ? `<span>${t.doneIn(esc(item.done_version))}</span>` : '',
    data.parent ? `<span>${t.partOf} <a href="${ctx.url(`/${data.parent.id}`)}">${esc(data.parent.title)}</a></span>` : '',
    `<span>#${item.id}</span>`,
  ].filter(Boolean).join(' · ');
  const flags = [];
  if (ctx.admin && item.hold_reason) flags.push(`Held automatically: it ${esc(item.hold_reason.split(',').map((r) => t.held[r] || r).join(', and '))}.`);
  if (ctx.admin && item.hidden && !item.hold_reason) flags.push('Hidden: only you see this.');
  if (ctx.admin && item.suspicious?.length) flags.push(`Suspicious votes: ${esc(item.suspicious.map((s) => t.suspicious[s.code](s.count)).join('; '))}.`);
  const children = data.children.length ? `<section class="children">
          <h2>${t.includes}${item.children ? ` <small>${t.progress(item.children_done, item.children)}</small>` : ''}</h2>
          ${itemList(ctx, data.children, { numbered: false, showPlanned: true })}
        </section>` : '';
  // Merges from before merged texts went into the description still show this way.
  const merged = data.merged.filter((m) => m.body.trim() && !item.body.includes(`## #${m.id}:`)).map((m) => `<h3 class="merged-h">${t.mergedFrom(m.id)}: ${esc(m.title)}</h3>
        <div class="text">${esc(m.body)}</div>`).join('');
  const own = (f) => !f.comment_id;
  const comments = data.comments.filter((c) => ctx.admin || !c.hidden);
  const body = `      <p class="crumb"><a href="${ctx.url('')}"><span aria-hidden="true">←</span> <span>${t.back}</span></a></p>
      <article class="item" data-item="${item.id}" data-you="${esc(t.you)}">
        <div class="item-head">
          ${voteButton(ctx, item, true)}
          <div>
            <h1>${esc(item.title)}</h1>
            <p class="meta">${meta}</p>
          </div>
        </div>
        ${flags.length ? `<div class="flags">${flags.map((f) => `<p>${f}</p>`).join('')}</div>` : ''}
        ${item.status === 'declined' && item.declined_reason ? `<p class="declined"><strong>${t.declinedBecause}</strong> ${esc(item.declined_reason)}</p>` : ''}
        ${bodyHtml(ctx, item.body, item.source === 'own', data.files.filter(own))}
        ${merged}
        ${item.type === 'bug' && item.version ? `<p class="meta">${t.platformVersion}: ${esc(item.version)}</p>` : ''}
        ${attachmentList(ctx, data.files.filter(own), item.body)}
        ${children}
        ${ctx.admin && item.notes.trim() ? `<div class="notes"><h3>Private notes</h3><div class="text">${esc(item.notes)}</div></div>` : ''}
        ${ctx.admin ? adminItemForm(ctx, item, data) : ''}
        <section class="discussion" aria-labelledby="comments-h">
          <h2 id="comments-h">${t.comments}</h2>
          ${data.notice ? `<p class="notice" role="status">${esc(data.notice)}</p>` : ''}
          ${comments.length ? `<ol class="comments">${comments.map((c) => `<li id="c${c.id}"${c.by_owner ? ' class="owner"' : ''}>
            <p class="meta"><strong class="who">${c.who.owner ? t.owner : c.who.author ? t.author : t.person(c.who.letter)}</strong> · <time datetime="${esc(c.created_at)}">${esc(c.created_at.slice(0, 10))}</time>${ctx.admin && c.hidden ? ` · <span class="label warn">${t.hiddenLabel}</span>${c.hold_reason ? ` held: ${esc(c.hold_reason.split(',').map((r) => t.held[r] || r).join(', '))}` : ''}` : ''}</p>
            <div class="text">${textHtml(ctx, c.body, c.by_owner, data.files.filter((f) => f.comment_id === c.id))}</div>
            ${attachmentList(ctx, data.files.filter((f) => f.comment_id === c.id), c.body)}
            ${ctx.admin ? `<div class="comment-actions">
              <form method="post" action="${ctx.url(`/comments/${c.id}/${c.hidden ? 'unhide' : 'hide'}`)}"><button class="link" type="submit">${c.hidden ? 'Show publicly' : 'Hide'}</button></form>
              <form method="post" action="${ctx.url(`/comments/${c.id}/delete`)}" data-confirm="Delete this comment? This can't be undone." data-yes="Delete" data-no="Cancel"><button class="link danger" type="submit">Delete</button></form>
            </div>` : ''}
          </li>`).join('')}</ol>` : `<p class="empty">${t.noComments}</p>`}
          ${commentForm(ctx, item)}
        </section>
      </article>`;
  return layout(ctx, { title: item.title, body });
}

export function deleteItemPage(ctx, item, { merged, comments, files, children }) {
  const lines = [
    comments ? `its ${comments} ${comments === 1 ? 'comment' : 'comments'}` : '',
    files ? `its ${files} attached ${files === 1 ? 'file' : 'files'}` : '',
    merged ? `the ${merged} ${merged === 1 ? 'item' : 'items'} merged into it` : '',
    'its votes',
  ].filter(Boolean);
  const body = `      <p class="crumb"><a href="${ctx.url(`/${item.id}`)}"><span aria-hidden="true">←</span> <span>${esc(item.title)}</span></a></p>
      <div class="form-page wide">
        <h1>Delete “${esc(item.title)}”?</h1>
        <p>This deletes it with ${lines.join(', ').replace(/, ([^,]*)$/, ' and $1')}.${children ? ` Its ${children} ${children === 1 ? 'item stays' : 'items stay'}, no longer part of a project.` : ''}</p>
        <p><strong>This can't be undone.</strong> To keep it out of sight but on record, tick “Hidden from visitors” instead.</p>
        <div class="actions">
          <form method="post" action="${ctx.url(`/${item.id}/delete`)}"><button class="button danger" type="submit">Delete</button></form>
          <a class="button secondary" href="${ctx.url(`/${item.id}`)}">Cancel</a>
        </div>
      </div>`;
  return layout(ctx, { title: `Delete ${item.title}`, body });
}

export function newPage(ctx, { type, values = {}, error = '' }) {
  const { t } = ctx;
  const bug = type === 'bug';
  const adminTypes = ctx.admin
    ? `<label for="type">Type</label>
          <select id="type" name="type">${TYPES.map((v) => `<option value="${v}"${v === (values.type || (bug ? 'bug' : 'feature')) ? ' selected' : ''}>${t.types[v]}</option>`).join('')}</select>
          <p class="hint">A task stays hidden, as your own work; everything else shows at once.</p>`
    : `<input type="hidden" name="type" value="${bug ? 'bug' : 'feature'}">`;
  const body = `      <p class="crumb"><a href="${ctx.url('')}"><span aria-hidden="true">←</span> <span>${t.back}</span></a></p>
      <div class="form-page">
        <h1>${ctx.admin ? 'New item' : bug ? t.newBugTitle : t.newIdeaTitle}</h1>
        ${ctx.admin ? '' : `<p>${bug ? t.newBugIntro : t.newIdeaIntro}</p>`}
        ${error ? `<p class="error" role="alert">${esc(error)}</p>` : ''}
        <form method="post" action="${ctx.url('/new')}" enctype="multipart/form-data">
          ${adminTypes}
          <label for="title">${t.titleLabel}</label>
          <input id="title" name="title" maxlength="200" required value="${esc(values.title || '')}" placeholder="${esc(bug ? t.titleBugHint : t.titleIdeaHint)}">
          <label for="body">${t.bodyLabel}</label>
          <textarea id="body" name="body" rows="10" maxlength="20000">${esc(values.body ?? (bug ? t.bugTemplate : t.ideaTemplate))}</textarea>
          <label for="files">${t.filesLabel}</label>
          <input id="files" name="files" type="file" multiple accept=".png,.jpg,.jpeg,.chemkova,image/png,image/jpeg">
          <p class="hint">${t.filesHint}</p>
          ${bug ? `<label for="version">${t.versionLabel}</label>
          <input id="version" name="version" maxlength="200" value="${esc(values.version || '')}" placeholder="${esc(t.versionHint)}">` : ''}
          ${ctx.admin ? '' : spamFields(ctx)}
          ${ctx.admin ? '' : `<p class="hint">${t.publicNote}</p>`}
          <button class="button" type="submit">${t.submit}</button>
        </form>
      </div>`;
  return layout(ctx, { title: bug ? t.newBugTitle : t.newIdeaTitle, body, status: error ? 400 : 200 });
}

export function thanksPage(ctx) {
  const { t } = ctx;
  return layout(ctx, {
    title: t.thanksTitle,
    body: `      <div class="form-page"><h1>${t.thanksTitle}</h1><p>${t.thanksHeld}</p><p><a href="${ctx.url('')}">← ${t.back}</a></p></div>`,
  });
}

export function notFoundPage(ctx) {
  const { t } = ctx;
  return layout(ctx, {
    title: t.notFoundTitle,
    status: 404,
    body: `      <div class="form-page"><h1>${t.notFoundTitle}</h1><p>${t.notFound}</p><p><a href="${ctx.url('')}">← ${t.back}</a></p></div>`,
  });
}

export function milestonesPage(ctx, milestones, counts) {
  const body = `      <p class="crumb"><a href="${ctx.url('')}"><span aria-hidden="true">←</span> <span>Roadmap</span></a></p>
      <div class="form-page wide">
        <h1>Milestones</h1>
        <p>One per release, named by its version. The first open one is “Next” on the roadmap. Closing one marks its tickets Done and drafts the changelog from their titles.</p>
        <form method="post" action="${ctx.url('/milestones')}" class="inline">
          <label for="version">New milestone</label>
          <input id="version" name="version" pattern="[0-9]+\\.[0-9]+\\.[0-9]+" placeholder="1.2.0" required size="10">
          <button class="button secondary" type="submit">Add</button>
        </form>
        <ul class="milestones">
${milestones.map((m) => `          <li>
            <h2>${esc(m.version)} <small>${counts.get(m.id) || 0} ${(counts.get(m.id) || 0) === 1 ? 'item' : 'items'}${m.closed_at ? ` · closed ${esc(m.closed_at.slice(0, 10))}` : ''}</small></h2>
            ${m.closed_at
    ? `<label for="changelog-${m.id}">Changelog draft</label>
          ${copyable(`changelog-${m.id}`, m.changelog || '', Math.min(16, (m.changelog || '').split('\n').length + 1))}`
    : `<a class="button secondary" href="${ctx.url(`/milestones/${m.id}/close`)}">Close ${esc(m.version)}…</a>`}
          </li>`).join('\n')}
        </ul>
        <h2>Email</h2>
        <form method="post" action="${ctx.url('/admin/test-mail')}"><button class="button secondary" type="submit">Send test email</button></form>
      </div>`;
  return layout(ctx, { title: 'Milestones', body });
}

export function closeMilestonePage(ctx, milestone, items) {
  const body = `      <p class="crumb"><a href="${ctx.url('/milestones')}"><span aria-hidden="true">←</span> <span>Milestones</span></a></p>
      <div class="form-page wide">
        <h1>Close ${esc(milestone.version)}?</h1>
        <p>${items.length ? `These ${items.length} items will be marked Done in ${esc(milestone.version)}, and the changelog will be drafted from their titles:` : 'No items are planned for it.'}</p>
        ${items.length ? `<ul>${items.map((i) => `<li>${esc(i.title)} <span class="note">· ${esc(ctx.t.types[i.type])}</span></li>`).join('')}</ul>` : ''}
        <p><strong>This can't be undone.</strong> Items that aren't finished yet can be moved to another milestone first.</p>
        <div class="actions">
          <form method="post" action="${ctx.url(`/milestones/${milestone.id}/close`)}"><button class="button" type="submit">Close ${esc(milestone.version)}</button></form>
          <a class="button secondary" href="${ctx.url('/milestones')}">Cancel</a>
        </div>
      </div>`;
  return layout(ctx, { title: `Close ${milestone.version}`, body });
}

export function declinedList(ctx, items) {
  if (!items.length) return '';
  return `<details class="declined-list">
          <summary>${ctx.t.declinedSection(items.length)}</summary>
          ${itemList(ctx, items, { numbered: false })}
        </details>`;
}

export function waitingPictures(ctx, pictures) {
  if (!pictures.length) return '';
  return `<h2 class="check-h">Screenshots to check</h2>
        <ul class="pictures">${pictures.map((f) => `<li>
            <a href="${ctx.url(`/${f.item_id}`)}${f.comment_id ? `#c${f.comment_id}` : ''}"><img src="${ctx.url(`/files/${f.id}`)}" alt="${esc(ctx.t.pictureAlt(f.name))}" loading="lazy"></a>
            <a class="note" href="${ctx.url(`/${f.item_id}`)}">${esc(f.title)}</a>
            <span class="file-actions">
              <form method="post" action="${ctx.url(`/files/${f.id}/show`)}"><button class="link" type="submit">Show publicly</button></form>
              <form method="post" action="${ctx.url(`/files/${f.id}/delete`)}" data-confirm="Delete ${esc(f.name)}? This can't be undone." data-yes="Delete" data-no="Cancel"><button class="link danger" type="submit">Delete</button></form>
            </span>
          </li>`).join('')}</ul>`;
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { TYPES, EDIT_STATUSES, semverCompare } from './db.js';
import { markdown } from '../public/markdown.js';

export { CHECKBOX } from '../public/markdown.js';

export function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[c]);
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
  const de = ctx.lang === 'de';
  const home = de ? '/de/' : '/';
  const T = (en, german) => (de ? german : en);
  const gh = 'https://github.com/emXXina/ChemKova';
  const impLang = de ? '' : ' lang="de"';
  return `<footer>
    <div class="wrap">
      <div class="cols">
        <div class="about">
          <a class="brand" href="${home}index.html"><img src="/assets/icon.svg" alt="" width="22" height="22">ChemKova</a>
          <p>${T('A free, open-source editor for chemical structures in ACS style.', 'Ein kostenloser Open-Source-Editor für chemische Strukturen im ACS-Stil.')}</p>
          <p>${T('Thanks to W. Finn P. Peters (B.Sc. in Chemistry, TU Berlin) for advice on the chemistry.', 'Danke an W. Finn P. Peters (B.Sc. Chemie, TU Berlin) für die Beratung in Chemie.')}</p>
        </div>
        <nav aria-labelledby="f-chemkova">
          <h2 id="f-chemkova">ChemKova</h2>
          <ul>
            <li><a href="${home}index.html#start">${T('Download', 'Herunterladen')}</a></li>
            <li><a href="${home}roadmap">${T('Roadmap &amp; Ideas', 'Roadmap &amp; Ideen')}</a></li>
            <li><a href="https://www.youtube.com/@chemkova">Videos${EXT}<span class="visually-hidden"> (YouTube)</span></a></li>
            <li><a href="${gh}">GitHub${EXT}</a></li>
          </ul>
        </nav>
        <nav aria-labelledby="f-help">
          <h2 id="f-help">${T('Help', 'Hilfe')}</h2>
          <ul>
            <li><a href="${home}roadmap/new?type=bug">${T('Report a problem', 'Problem melden')}</a></li>
            <li><a href="${gh}/releases">${T('What\'s new', 'Was ist neu')}${EXT}</a></li>
            <li><a href="${home}pictures.html">${T('Use the pictures', 'Bilder verwenden')}</a></li>
          </ul>
        </nav>
        <nav aria-labelledby="f-legal">
          <h2 id="f-legal">${T('Legal', 'Rechtliches')}</h2>
          <ul>
            <li><a href="/impressum.html"${impLang}>Impressum</a></li>
            <li><a href="/datenschutz.html"${impLang}>Datenschutz</a></li>
            <li><a href="${gh}/blob/main/LICENSE">${T('Licence', 'Lizenz')} (GPL-3.0-or-later)${EXT}</a></li>
            <li><a href="/assets/fonts/LICENSE.txt">${T('Font licence', 'Schriftlizenz')}</a></li>
          </ul>
        </nav>
      </div>
      <p class="fine"><span>© 2026 M. Pauline Peters</span><span>${T('Screenshots and videos', 'Screenshots und Videos')}: <a href="${home}pictures.html">CC BY 4.0</a></span></p>
    </div>
  </footer>`;
}

function adminBar(ctx) {
  if (!ctx.signedIn) return '';
  const status = ctx.status;
  return `<div class="adminbar">
    <div class="wrap">
      <p class="status ${status.level}" role="status">${status.messages.map(esc).join(' ')}${status.toCheck && ctx.admin ? ` <a href="${ctx.url('', { tab: 'hidden' })}">Check them</a>` : ''}</p>
      <form method="post" action="/roadmap/admin/view" data-stay><button class="link" type="submit">${ctx.admin ? 'Show public view' : 'Show admin view'}</button></form>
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
<body data-base="/roadmap"${ctx.embed ? ' class="embed"' : ''} data-markdown="${ctx.assets?.['markdown.js'] ?? ''}"${ctx.admin ? ' data-owner' : ''} data-words="${esc(JSON.stringify({ write: ctx.t.write, preview: ctx.t.preview, empty: ctx.t.nothingToPreview, hint: ctx.t.markdownHint, edit: ctx.t.editOwn, save: ctx.t.saveOwn, cancel: ctx.t.cancelOwn, del: ctx.t.deleteOwn, confirm: ctx.t.deleteOwnConfirm, left: [ctx.t.editOwnHint(1), ctx.t.editOwnHint(99)] }))}">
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

function voteButton(ctx, item) {
  const { t } = ctx;
  const open = ['new', 'considering', 'planned', 'progress'].includes(item.status);
  // A project has no votes; the empty box keeps the titles of the list in one line.
  if (item.type === 'epic') return '<span class="vote none" aria-hidden="true"></span>';
  if (!open) {
    return `<span class="vote static" title="${esc(t.votes(item.votes))}">${item.votes}</span>`;
  }
  const label = `${t.vote}, ${t.votes(item.votes)}`;
  return `<button class="vote" type="button" data-item="${item.id}" aria-pressed="false" aria-label="${esc(label)}">▲ <span class="count">${item.votes}</span></button>`;
}

// The vote on an item's page: a square beside the title, with the word under the number.
// A project has no votes.
function bigVote(ctx, item) {
  const { t } = ctx;
  const open = ['new', 'considering', 'planned', 'progress'].includes(item.status);
  if (item.type === 'epic') return '';
  const unit = `<span class="unit">${t.votesWord(item.votes)}</span>`;
  if (!open) {
    return `<div class="vote big static" title="${esc(t.votes(item.votes))}"><span class="count">${item.votes}</span>${unit}</div>`;
  }
  return `<button class="vote big" type="button" data-item="${item.id}" data-one="${esc(t.votesWord(1))}" data-many="${esc(t.votesWord(2))}" aria-pressed="false" aria-label="${esc(`${t.vote}, ${t.votes(item.votes)}`)}"><span aria-hidden="true">▲</span><span class="count">${item.votes}</span>${unit}</button>`;
}

// The status as a mark at the end of the line, beside the version it's for: a big green check for
// what's finished, a loading circle for what's being worked on, a calendar for what's planned (where
// the tab doesn't already say so) and a struck circle for what's declined. Its name is there for
// screen readers and as a tooltip.
const STATE_ICONS = {
  done: '<path d="M3 8.5l3.25 3.25L13 4.75" stroke-width="2.25"/>',
  progress: '<path d="M8 5L8 1.75" opacity="1"/><path d="M10.12 5.88L12.42 3.58" opacity="0.89"/><path d="M11 8L14.25 8" opacity="0.78"/><path d="M10.12 10.12L12.42 12.42" opacity="0.67"/><path d="M8 11L8 14.25" opacity="0.56"/><path d="M5.88 10.12L3.58 12.42" opacity="0.45"/><path d="M5 8L1.75 8" opacity="0.34"/><path d="M5.88 5.88L3.58 3.58" opacity="0.23"/>',
  planned: '<rect x="2.5" y="3.5" width="11" height="10" rx="1.5"/><path d="M2.5 6.75h11M5.5 2v3M10.5 2v3"/>',
  declined: '<circle cx="8" cy="8" r="5.5"/><path d="M4.25 11.75l7.5-7.5"/>',
  // Only in a project's list of items, where every status shows.
  new: '<circle cx="8" cy="8" r="2.25" fill="currentColor" stroke="none"/>',
  considering: '<circle cx="8" cy="8" r="5.5" stroke-dasharray="2.2 2.1"/>',
};

function stateSvg(s) {
  return STATE_ICONS[s] ? `<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">${STATE_ICONS[s]}</svg>` : '';
}

// A project has no status of its own; its items have one each.
function stateOf(item, { showPlanned = false, inDone = false } = {}) {
  if (item.type === 'epic') return '';
  if (item.status === 'done') return inDone ? '' : 'done';
  if (item.status === 'progress') return 'progress';
  if (item.status === 'declined' && showPlanned) return 'declined';
  if (item.status === 'planned' && showPlanned) return 'planned';
  return '';
}

// On the roadmap the milestone stands above, so the version is left out there (showPlanned off).
function stateMark(ctx, item, o) {
  const s = stateOf(item, o);
  if (!s) return '';
  const name = ctx.t.statuses[s];
  const version = !o.showPlanned ? '' : s === 'done' ? item.done_version || '' : s === 'declined' ? '' : item.milestone || (s === 'planned' ? ctx.t.later : '');
  return `<span class="state s-${s}" title="${esc(version ? `${name} · ${version}` : name)}">${stateSvg(s)}<span class="visually-hidden">${esc(name)}</span>${version ? `<span class="ver">${esc(version)}</span>` : ''}</span>`;
}

// The menu a status opens for the owner: every status it can have, sent to the item's /edit, which
// comes back to the page the menu stands on.
function statusMenu(ctx, item, back) {
  return `<form class="menu" method="post" action="${ctx.url(`/${item.id}/edit`)}" data-stay><input type="hidden" name="back" value="${esc(back)}">
                  ${EDIT_STATUSES.map((s) => `<button type="submit" name="status" value="${s}"${s === item.status ? ' aria-current="true"' : ''}><span class="icon s-${s}">${stateSvg(s)}</span><span>${ctx.t.statuses[s]}</span></button>`).join('')}
                </form>`;
}

// For the owner, the mark opens that menu, and so does the empty place of an item without one.
function statePick(ctx, item, o) {
  const mark = stateMark(ctx, item, o) || '<span class="state none"></span>';
  return `<details class="pick state-pick">
                <summary title="Change the status" aria-label="Change the status of ${esc(item.title)}, now ${esc(ctx.t.statuses[item.status])}">${mark}</summary>
                ${statusMenu(ctx, item, ctx.path)}
              </details>`;
}

// For the owner, in a column of their own before the status: what's new, hidden or suspicious.
function ownerLabels(ctx, item) {
  if (!ctx.admin) return '';
  const { t } = ctx;
  const out = [];
  if (item.status === 'new' && item.type !== 'epic') out.push(`<span class="label pill new">${t.labelNew}</span>`);
  if (item.hidden) out.push(`<span class="label warn">${t.hiddenLabel}</span>`);
  if (item.suspicious?.length) out.push('<span class="label warn">Suspicious votes</span>');
  return out.join('');
}

// Comments have a speech bubble on the timeline; what happened has a plain dot.
const EVENT_ICONS = {
  comment: '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"><path d="M2.25 3.75c0-.83.67-1.5 1.5-1.5h8.5c.83 0 1.5.67 1.5 1.5v6c0 .83-.67 1.5-1.5 1.5H7l-3 2.5v-2.5h-.25c-.83 0-1.5-.67-1.5-1.5Z"/></svg>',
};

function eventIcon(kind) {
  return `<span class="ev-icon">${EVENT_ICONS[kind]}</span>`;
}

const PENCIL = '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"><path d="M10.75 2.75 13.25 5.25 5.5 13H3v-2.5Z M9.25 4.25l2.5 2.5"/></svg>';

// A text the owner edits where it stands: the pencil or Edit button (data-edit) turns it into
// a field in its own place (roadmap.js), and Save sends it in the background.
function inlineEdit(ctx, action, name, value, label, max, required = true, before = '') {
  return `<form class="inline-edit" method="post" action="${action}" data-stay hidden>${before}
              <textarea name="${name}" maxlength="${max}"${required ? ' required' : ''} aria-label="${label}" data-emoji="${esc(ctx.t.addSmiley)}" data-md>${esc(value)}</textarea>
              <div class="edit-actions"><button class="link" type="submit">Save</button><button class="link muted" type="button" data-cancel>Cancel</button></div>
            </form>`;
}

const EPIC_ICON = '<svg class="epic-icon" viewBox="0 0 16 16" width="16" height="16" aria-hidden="true"><path d="M8 1.75 14.25 5 8 8.25 1.75 5Z M1.75 8 8 11.25 14.25 8 M1.75 11 8 14.25 14.25 11" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linejoin="round"/></svg>';

const GRIP = '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="currentColor"><circle cx="6" cy="3.5" r="1.25"/><circle cx="10" cy="3.5" r="1.25"/><circle cx="6" cy="8" r="1.25"/><circle cx="10" cy="8" r="1.25"/><circle cx="6" cy="12.5" r="1.25"/><circle cx="10" cy="12.5" r="1.25"/></svg>';

const CROSS = '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"><path d="M4.5 4.5l7 7M11.5 4.5l-7 7"/></svg>';
const TRASH = '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"><path d="M2.75 4.25h10.5M6.25 4.25V2.75h3.5v1.5M4.25 4.25l.6 8.6c.05.7.6 1.15 1.25 1.15h3.8c.65 0 1.2-.45 1.25-1.15l.6-8.6M6.75 7v4.5M9.25 7v4.5"/></svg>';

// The owner sorts a list by dragging these handles, or with the arrow keys on one (roadmap.js);
// the new order of the list it stands in is sent to /move.
function dragHandle(ctx, id) {
  return `<button class="drag" type="button" data-move="${ctx.url(`/${id}/move`)}" data-id="${id}" aria-label="Drag to reorder, or press ↑ or ↓" title="Drag to reorder">${GRIP}</button>`;
}

// What a row shows depends on its list (o): its rank where the order means something (numbered),
// votes where they still count, the type where types mix and matter, columns for the owner's
// labels and for the status only when a row of the list has any, and the owner's drag handle at its end
// where she sorts it (movable).
function itemRow(ctx, item, o, n = '') {
  return `<li${item.type === 'epic' ? ' class="epic"' : ''}>${rowContent(ctx, item, o, n)}</li>`;
}

function rowContent(ctx, item, o, n = '', fold = '') {
  const move = ctx.admin && o.movable ? dragHandle(ctx, item.id) : '';
  const isEpic = item.type === 'epic';
  const parent = item.parent
    ? `<a class="parent" href="${ctx.url(`/${item.parent.id}`)}">${EPIC_ICON}<span class="visually-hidden">${esc(ctx.t.partOf)} </span>${esc(item.parent.title)}</a>`
    : '';
  const title = `<a class="title" href="${ctx.url(`/${item.id}`)}">${isEpic ? EPIC_ICON : ''}${esc(item.title)}</a>`;
  return [
    o.numbered ? `<span class="n">${n}</span>` : '',
    o.votes === false || o.voteAtEnd ? '' : voteButton(ctx, item),
    parent ? `<span class="what">${title}${parent}</span>` : title,
    fold,
    o.owned ? `<span class="owner-labels">${ownerLabels(ctx, item)}</span>` : '',
    o.labelled ? `<span class="labels">${ctx.admin && !isEpic ? statePick(ctx, item, o) : stateMark(ctx, item, o)}</span>` : '',
    o.type ? `<span class="type">${ctx.t.types[item.type]}</span>` : '',
    o.voteAtEnd ? voteButton(ctx, item) : '',
    move,
  ].join('');
}

function forList(ctx, items, o) {
  return { ...o, owned: items.some((i) => ownerLabels(ctx, i)), labelled: ctx.admin || items.some((i) => stateMark(ctx, i, o)) };
}

// On the roadmap, items are listed under their project, which folds them away, so a project
// spread over several milestones heads its items in each of them, whatever milestone it has
// itself. The project takes its own place in the order, and its items keep theirs among
// themselves. Under Ideas, items stand alone in the order of their votes, each naming its
// project. How many of its items are done shows only on its own page, as a milestone lists only
// some of them.
function groupedList(ctx, items, { order, ...opts }) {
  if (!items.length) return `<p class="empty">${ctx.t.emptyList}</p>`;
  const entries = [];
  const groups = new Map();
  for (const it of items) {
    const project = it.type === 'epic' ? it : it.parent;
    if (!project) {
      entries.push({ item: it, children: [] });
      continue;
    }
    if (!groups.has(project.id)) {
      groups.set(project.id, { item: project, children: [] });
      entries.push(groups.get(project.id));
    }
    if (it !== project) groups.get(project.id).children.push(it);
  }
  entries.sort((a, b) => order(a.item, b.item));
  const o = forList(ctx, [...entries.map((e) => e.item), ...items], opts);
  // A project's items keep the columns of the rows around them; only their titles are indented,
  // to start under the project's name.
  const sub = o;
  // A project lists only its items of this milestone; a last line says where its others are and
  // leads to its page.
  const rows = entries.map(({ item, children }, i) => {
    const bits = elsewhere(ctx, item, children);
    if (!children.length && !bits.length) return itemRow(ctx, item, o, i + 1);
    const fold = '<span class="fold" aria-hidden="true"></span>';
    const moreRow = bits.length ? `<li class="more"><span class="n"></span><a href="${ctx.url(`/${item.id}`)}">${esc(ctx.t.alsoInProject(bits))}</a></li>` : '';
    return `<li class="epic group"><details open><summary>${rowContent(ctx, item, o, i + 1, fold)}</summary>
<ol class="items sub">${children.map((c) => itemRow(ctx, { ...c, parent: null }, sub)).join('')}${moreRow}</ol></details></li>`;
  });
  return `<ol class="items">\n${rows.join('\n')}\n</ol>`;
}

// A project's items that a milestone of the roadmap doesn't list, counted by where they are: in
// another version (planned, in progress, or finished for a release not out yet), planned for
// later, done (shipped), new, under consideration, or (for visitors) not public yet.
function elsewhere(ctx, project, shownHere) {
  if (project.type !== 'epic' || !project.parts) return [];
  const here = new Set(shownHere.map((c) => c.id));
  const count = new Map();
  const add = (key, bit) => { const b = count.get(key) ?? { ...bit, n: 0 }; b.n += 1; count.set(key, b); };
  for (const c of project.parts) {
    if (here.has(c.id)) continue;
    if (c.hidden && !ctx.admin) add('private', { kind: 'private' });
    // Finished for a release that isn't out yet counts with that release; done is only what has
    // shipped, as under Done.
    else if (c.upcoming) add(`v${c.upcoming}`, { kind: 'version', version: c.upcoming });
    else if (c.status === 'done') add('done', { kind: 'done' });
    else if (['planned', 'progress'].includes(c.status)) add(c.milestone ? `v${c.milestone}` : 'later', c.milestone ? { kind: 'version', version: c.milestone } : { kind: 'later' });
    else add(c.status, { kind: c.status });
  }
  const rank = { version: 0, later: 1, done: 2, new: 3, considering: 4, private: 5 };
  return [...count.values()].sort((a, b) => rank[a.kind] - rank[b.kind] || semverCompare(a.version, b.version));
}

// A release under Done, sorted like the changelog its milestone drafted: what's new, improved,
// fixed, and other work.
const RELEASE_KINDS = [['new', ['feature']], ['improved', ['improvement']], ['fixed', ['bug']], ['other', ['task']]];

function releaseList(ctx, items) {
  if (!items.length) return `<p class="empty">${ctx.t.emptyList}</p>`;
  return RELEASE_KINDS.map(([kind, types]) => {
    const group = items.filter((i) => types.includes(i.type));
    return group.length ? `<h3 class="kind-h">${ctx.t.releaseKinds[kind]}</h3>
            ${itemList(ctx, group, { votes: false, inDone: true })}` : '';
  }).join('\n            ');
}

function itemList(ctx, items, opts = {}) {
  if (!items.length) return `<p class="empty">${ctx.t.emptyList}</p>`;
  const o = forList(ctx, items, opts);
  return `<ol class="items">\n${items.map((it, i) => itemRow(ctx, it, o, i + 1)).join('\n')}\n</ol>`;
}

function tabs(ctx, active, counts) {
  const { t } = ctx;
  const q = ctx.query.q ? { q: ctx.query.q } : {};
  const tab = (key, label) => `<a href="${esc(ctx.url('', key === 'roadmap' ? q : { tab: key, ...q }))}"${active === key ? ' aria-current="page"' : ''}>${label} <span class="count">${counts[key]}</span></a>`;
  return `<nav class="tabs" aria-label="${ctx.lang === 'de' ? 'Ansicht' : 'View'}">
        ${tab('roadmap', t.tabRoadmap)}
        ${tab('ideas', t.tabIdeas)}
        ${tab('bugs', t.tabBugs)}
        ${tab('tasks', t.tabTasks)}
        ${tab('done', t.tabDone)}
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
          ${ctx.admin ? `<a class="button secondary" href="${ctx.url('/new')}">New item</a>` : `<a class="button secondary" href="${ctx.url('/new', { type: 'bug' })}">${t.reportBug}</a>
          <a class="button secondary" href="${ctx.url('/new')}">${t.suggestIdea}</a>`}
        </div>
      </div>`;
}

export function overview(ctx, { tab, sections, counts }) {
  const { t } = ctx;
  let content;
  if (tab === 'roadmap' || tab === 'done') {
    const roadmap = tab === 'roadmap';
    content = `<div class="groups">
${roadmap ? '' : `          <p class="note">${t.doneNote}</p>\n`}${sections.length ? sections.map((s) => `          <section class="milestone${roadmap ? '' : ' release'}" id="${s.id}" aria-labelledby="${s.id}-h">
            ${roadmap ? `<h2 id="${s.id}-h">${esc(s.title)}${s.note ? ` <small>${esc(s.note)}</small>` : ''}</h2>
            ${groupedList(ctx, s.items, { order: (a, b) => a.sort_order - b.sort_order, movable: true, numbered: true, voteAtEnd: true })}` : `<details open>
            <summary><h2 id="${s.id}-h">${esc(s.title)}${s.note ? ` <small>${esc(s.note)}</small>` : ''}<span class="fold" aria-hidden="true"></span></h2></summary>
            ${releaseList(ctx, s.items)}
            </details>`}
          </section>`).join('\n') : `<p class="empty">${roadmap ? t.emptyRoadmap : t.emptyList}</p>`}
${roadmap && sections.length ? `          <p class="note vote-note">${t.voteNote}</p>\n` : ''}        </div>`;
  } else {
    content = sections.map((s) => `<section class="milestone">
        ${s.note ? `<p class="note">${esc(s.note)}</p>` : ''}
        ${s.title ? `<h2>${esc(s.title)}</h2>` : ''}
        ${itemList(ctx, s.items, { showPlanned: true, type: tab === 'hidden' })}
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
  return `<form class="comment-form" method="post" action="${ctx.url(`/${item.id}/comment`)}" enctype="multipart/form-data" data-stay>
          <h3><label for="comment">${ctx.admin ? 'Reply' : t.addComment}</label></h3>
          <textarea id="comment" name="body" rows="4" maxlength="5000" required autocomplete="off" data-emoji="${esc(t.addSmiley)}" data-md></textarea>
          <div class="row">
            <label class="attach">+ ${t.attach}<input name="files" type="file" multiple accept=".png,.jpg,.jpeg,.chemkova,image/png,image/jpeg"><span class="chosen" aria-live="polite"></span></label>            <button class="button" type="submit">${t.send}</button>
          </div>
          ${ctx.admin ? '' : spamFields(ctx)}
          <p class="hint">${ctx.admin ? '' : `${t.publicNote} `}${t.filesHint}</p>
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

// A pasted picture stands in the text as "[image: its name]", and is shown right there.
const PICTURE_TOKEN = /\[image: ([^\]\n]+)\]/g;

export function picturesIn(text) {
  return new Set([...text.matchAll(PICTURE_TOKEN)].map((m) => m[1]));
}

// A picture pasted into a text stands where its [image: name] is, once it may be shown.
function pictureHtml(ctx, name, files) {
  const f = files.find((x) => x.kind === 'image' && x.name === name);
  if (!f) return null;
  if (!f.shown && !ctx.admin) return `<span class="note">(${ctx.t.pictureWaiting})</span>`;
  const pic = `<a class="inline-pic${f.shown ? '' : ' unshown'}" href="${ctx.url(`/files/${f.id}`)}"><img src="${ctx.url(`/files/${f.id}`)}" alt="${esc(ctx.t.pictureAlt(f.name))}" loading="lazy"></a>`;
  if (!ctx.admin) return pic;
  return `${pic}<span class="file-actions in-text">${f.shown ? '' : `<span class="label warn">${ctx.t.hiddenLabel}</span>`}${fileButtons(ctx, f, true)}</span>`;
}

// The owner's Show publicly or Hide, and Delete. A picture in the text stands in a paragraph,
// where a form can't, so its buttons send forms that follow the text (fileForms).
function fileButtons(ctx, f, inText = false) {
  const actions = [
    ...(f.kind === 'image' ? [[f.shown ? 'hide' : 'show', 'link', f.shown ? 'Hide' : 'Show publicly', '']] : []),
    ['delete', 'link danger', 'Delete', ` data-confirm="Delete ${esc(f.name)}? This can't be undone." data-yes="Delete" data-no="Cancel"`],
  ];
  return actions.map(([action, cls, label, confirm]) => (inText
    ? `<button class="${cls}" type="submit" form="file-${f.id}-${action}">${label}</button>`
    : `<form method="post" action="${ctx.url(`/files/${f.id}/${action}`)}" data-stay${confirm}><button class="${cls}" type="submit">${label}</button></form>`)).join('');
}

function fileForms(ctx, f) {
  return [f.shown ? 'hide' : 'show', 'delete'].map((action) => `<form id="file-${f.id}-${action}" method="post" action="${ctx.url(`/files/${f.id}/${action}`)}" data-stay${action === 'delete' ? ` data-confirm="Delete ${esc(f.name)}? This can't be undone." data-yes="Delete" data-no="Cancel"` : ''} hidden></form>`).join('');
}

// Texts are Markdown (public/markdown.js); links work in the owner's own, and she ticks their
// checkboxes.
function textHtml(ctx, text, owner, files) {
  return markdown(text, { owner, checks: owner && ctx.admin, picture: (name) => pictureHtml(ctx, name, files), preview: ctx.preview });
}

// checkUrl is where ticking one of its checkboxes is saved, for the owner.
function textDiv(ctx, text, owner, files, checkUrl) {
  return `<div class="text md"${owner && ctx.admin && checkUrl ? ` data-check="${checkUrl}"` : ''}>${textHtml(ctx, text, owner, files)}</div>`;
}

function bodyHtml(ctx, text, owner, files = [], checkUrl = '') {
  const trimmed = text.trim();
  return trimmed ? textDiv(ctx, trimmed, owner, files, checkUrl) : '';
}

function attachmentList(ctx, all, text = '') {
  const { t } = ctx;
  const inText = picturesIn(text);
  const files = all.filter((f) => !(f.kind === 'image' && inText.has(f.name)));
  const pictures = files.filter((f) => f.kind === 'image' && (f.shown || ctx.admin));
  const others = files.filter((f) => f.kind === 'chemkova');
  const waiting = files.filter((f) => f.kind === 'image' && !f.shown).length;
  const forms = ctx.admin ? all.filter((f) => f.kind === 'image' && inText.has(f.name)).map((f) => fileForms(ctx, f)).join('') : '';
  if (!pictures.length && !others.length && !waiting) return forms;
  const adminButtons = (f) => (ctx.admin ? `<span class="file-actions">${fileButtons(ctx, f)}</span>` : '');
  return `${forms}<div class="files">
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

// The owner edits an item where it stands: a pencil beside the title, the details under it and
// the text it was sent with turns each into fields in place (roadmap.js). What's left of the old
// Edit panel, merging and deleting, is folded away under the details.
function editPencil(label, extra = '') {
  return `<button class="edit-pencil${extra}" type="button" data-edit aria-label="${label}" title="${label}">${PENCIL}</button>`;
}

function editActions() {
  return '<div class="edit-actions"><button class="link" type="submit">Save</button><button class="link muted" type="button" data-cancel>Cancel</button></div>';
}

function titleEdit(ctx, item) {
  return `<form class="inline-edit title-edit" method="post" action="${ctx.url(`/${item.id}/edit`)}" data-stay hidden>
              <input name="title" value="${esc(item.title)}" maxlength="200" required aria-label="Title">
              ${editActions()}
            </form>`;
}

// The details under the title, for the owner: each opens a menu of what it can be, and a + at
// the end adds what isn't there yet. Each menu is one form whose buttons send their value
// (data-stay), and a <details> opens it, so it works without the script too.
function pick(ctx, item, { label, cls = '', name, options, title = label }) {
  return `<details class="pick">
                <summary class="chip${cls}" title="${esc(title)}" aria-label="${esc(title)}">${label}<span class="chev" aria-hidden="true"></span></summary>
                <form class="menu" method="post" action="${ctx.url(`/${item.id}/edit`)}" data-stay>
                  ${options.map((o) => o.heading
    ? `<p class="menu-heading">${esc(o.heading)}</p>`
    : `<button type="submit" name="${o.name || name}" value="${esc(o.value)}"${o.current ? ' aria-current="true"' : ''}>${o.icon ? `<span class="icon s-${o.icon}">${stateSvg(o.icon)}</span>` : ''}<span>${esc(o.label)}</span></button>`).join('\n                  ')}
                </form>
              </details>`;
}

function ownerMeta(ctx, item, data) {
  const { t } = ctx;
  const badge = BADGE[item.status] ?? 'grey';
  const isProjectWithItems = item.type === 'epic' && data.hasChildren;
  const types = item.parent_id ? TYPES.filter((v) => v !== 'epic') : TYPES;
  const epics = data.epics.filter((e) => e.id !== item.id);
  const open = data.milestones.filter((m) => !m.closed_at || m.id === item.milestone_id);
  const isEpic = item.type === 'epic';
  const out = [];
  if (!isEpic) out.push(pick(ctx, item, {
    label: `${stateSvg(item.status)}${t.statuses[item.status]}`, cls: ` badge${badge ? ` ${badge}` : ''}`, name: 'status', title: 'Change the status',
    options: EDIT_STATUSES.map((s) => ({ value: s, label: t.statuses[s], current: s === item.status, icon: s })),
  }));
  out.push(isProjectWithItems
    ? `<span class="chip still" title="A project with items stays a project. Move its items out first.">${t.types[item.type]}</span>`
    : pick(ctx, item, { label: t.types[item.type], name: 'type', title: 'Change the type', options: types.map((v) => ({ value: v, label: t.types[v], current: v === item.type })) }));
  if (item.milestone && item.status !== 'done' && !isEpic) {
    out.push(pick(ctx, item, {
      label: `${t.milestone} <b>${esc(item.milestone)}</b>`, name: 'milestone_id', title: 'Change the milestone',
      options: [...open.map((m) => ({ value: m.id, label: m.version, current: m.id === item.milestone_id })), { value: '', label: 'No milestone' }],
    }));
  }
  if (item.done_version && !isEpic) out.push(`<span class="chip still">${t.doneIn(`<b>${esc(item.done_version)}</b>`)}</span>`);
  if (data.parent) {
    out.push(`<span class="chip-pair">${pick(ctx, item, {
      label: `${EPIC_ICON}${t.partOf} <b>${esc(data.parent.title)}</b>`, name: 'parent_id', title: 'Change the project',
      options: [...epics.map((e) => ({ value: e.id, label: e.title, current: e.id === item.parent_id })), { value: '', label: 'Not part of a project' }],
    })}<a class="go" href="${ctx.url(`/${data.parent.id}`)}" aria-label="Open the project" title="Open the project">→</a></span>`);
  }
  if (item.hidden) out.push(pick(ctx, item, { label: 'Hidden', cls: ' warn', name: 'hidden', title: 'Hidden from visitors', options: [{ value: '0', label: 'Show to visitors' }] }));
  const add = [];
  if (!isEpic && !item.milestone && !['done', 'declined', 'duplicate'].includes(item.status) && open.length) {
    add.push({ heading: 'Milestone' }, ...open.map((m) => ({ name: 'milestone_id', value: m.id, label: m.version })));
  }
  if (!item.parent_id && item.type !== 'epic' && epics.length) add.push({ heading: 'Project' }, ...epics.map((e) => ({ name: 'parent_id', value: e.id, label: e.title })));
  if (!item.hidden) add.push({ heading: 'Visitors' }, { name: 'hidden', value: '1', label: 'Hide from visitors' });
  if (add.length) out.push(pick(ctx, item, { label: '+', cls: ' add', title: 'Add a milestone, a project, or hide it', options: add }));
  return [...out.map((x) => `<li>${x}</li>`), issueLink(ctx, item)].filter(Boolean).join('\n              ');
}

function sentEdit(ctx, item) {
  return `<form class="inline-edit sent-edit" method="post" action="${ctx.url(`/${item.id}/edit`)}" data-stay hidden>
              <textarea name="body" maxlength="40000" aria-label="Description" data-emoji="${esc(ctx.t.addSmiley)}" data-md>${esc(item.body)}</textarea>
              ${editActions()}
            </form>`;
}

function moreActions(ctx, item, data) {
  return `<details class="admin-more">
          <summary>More actions</summary>
          <div class="admin-actions">
            <div class="merge-block">
              <form method="post" action="${ctx.url(`/${item.id}/merge`)}" class="merge"><label for="merge-into">Duplicate of</label><select id="merge-into" name="into" required><option value="">Choose the item it repeats…</option>${['feature', 'improvement', 'bug', 'epic', 'task'].map((type) => {
    const group = data.others.filter((o) => o.type === type);
    return group.length ? `<optgroup label="${esc(ctx.t.types[type])}">${group.map((o) => `<option value="${o.id}">${esc(o.title)}</option>`).join('')}</optgroup>` : '';
  }).join('')}</select><button class="button secondary" type="submit">Merge</button></form>
              <p class="merge-note">This item is merged into the one you choose.</p>
            </div>
            <div class="other-actions">
              ${item.source !== 'own' ? `<form method="post" action="${ctx.url(`/${item.id}/claim`)}" data-stay><button class="button secondary" type="submit" title="Sent by you as a visitor: show it as yours, without the vote your browser gave it">Mark as mine</button></form>` : ''}
              ${item.suspicious?.length ? `<form method="post" action="${ctx.url(`/${item.id}/clean-votes`)}" data-stay><button class="button secondary" type="submit">Remove ${item.freshVoters.length} suspicious votes</button></form>` : ''}
              <a class="button secondary danger delete" href="${ctx.url(`/${item.id}/delete`)}">Delete #${item.id}…</a>
            </div>
          </div>
        </details>`;
}

// The icon on the timeline beside an item's first entry, one per type
const KIND_ICONS = {
  feature: '<path d="M8 1.75a4.25 4.25 0 0 0-2.5 7.7V11h5V9.45A4.25 4.25 0 0 0 8 1.75ZM6 13h4M6.75 14.75h2.5"/>',
  improvement: '<path d="M2 11.5 6 7.5l3 3 5-5M10 5.5h4v4"/>',
  bug: '<path d="M8 5.25a3 3 0 0 0-3 3V10a3 3 0 0 0 6 0V8.25a3 3 0 0 0-3-3ZM6.5 4 5.25 2.75M9.5 4l1.25-1.25M5 8.25H2.5M11 8.25h2.5M5 11.25l-2 1M11 11.25l2 1M8 8v5"/>',
  task: '<path d="M3 3h10v10H3ZM5.5 8l2 2 3-4"/>',
  epic: '<path d="M8 1.75 14.25 5 8 8.25 1.75 5Z M1.75 8 8 11.25 14.25 8 M1.75 11 8 14.25 14.25 11"/>',
};

function kindIcon(type) {
  return `<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round">${KIND_ICONS[type] || KIND_ICONS.feature}</svg>`;
}

export function dateText(ctx, iso) {
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/Berlin', day: 'numeric', month: 'numeric', year: 'numeric' })
    .formatToParts(new Date(iso)).map((p) => [p.type, p.value]));
  return ctx.t.date(parts.day, ctx.t.months[Number(parts.month) - 1], parts.year);
}

function time(ctx, iso) {
  return `<time datetime="${esc(iso)}">${esc(dateText(ctx, iso))}</time>`;
}

function whoHtml(ctx, who) {
  const { t } = ctx;
  if (who.owner) return `<strong>${t.owner}</strong><span class="tag dev">${t.developer}</span>`;
  return `<strong>${t.person(who.letter)}</strong>${who.author ? `<span class="tag">${t.author}</span>` : ''}`;
}

const BADGE = { new: 'grey', considering: 'outline', planned: 'outline', progress: '', done: '', duplicate: 'grey', declined: 'grey' };

function itemMeta(ctx, item, data) {
  const { t } = ctx;
  const badge = BADGE[item.status] ?? 'grey';
  if (item.type === 'epic') return `<li>${t.types[item.type]}</li>`;
  return [
    `<li class="badge${badge ? ` ${badge}` : ''}">${stateSvg(item.status)}${t.statuses[item.status]}</li>`,
    `<li>${t.types[item.type]}</li>`,
    item.milestone && item.status !== 'done' ? `<li>${t.milestone} <b>${esc(item.milestone)}</b></li>` : '',
    item.done_version ? `<li>${t.doneIn(`<b>${esc(item.done_version)}</b>`)}</li>` : '',
    data.parent ? `<li>${EPIC_ICON}${t.partOf} <a href="${ctx.url(`/${data.parent.id}`)}">${esc(data.parent.title)}</a></li>` : '',
    issueLink(ctx, item),
  ].filter(Boolean).join('\n            ');
}

// An item brought in from GitHub links its issue.
function issueLink(ctx, item) {
  return item.github_issue ? `<li><a href="https://github.com/emXXina/ChemKova/issues/${Number(item.github_issue)}">${esc(ctx.t.githubIssue(Number(item.github_issue)))}${EXT}</a></li>` : '';
}

// A project's items in the owner's order, with how many are done as a bar. Visitors see the
// hidden ones too, by their status alone, as the count includes them; declined ones are left
// out of the count.
function partsList(ctx, item, data) {
  const { t } = ctx;
  const children = data.children;
  const adding = ctx.admin && item.type === 'epic';
  if (!children.length && !adding) return '';
  const done = item.children_done ?? 0;
  const all = item.children ?? 0;
  const progress = all ? `<span class="parts-progress"><progress value="${done}" max="${all}">${esc(t.progress(done, all))}</progress><span>${esc(t.progress(done, all))}</span></span>` : '';
  const here = ctx.url(`/${item.id}`);
  const back = `<input type="hidden" name="back" value="${here}">`;
  const row = (c) => {
    const st = `<span class="st">${stateSvg(c.status)}${t.statuses[c.status]}</span>`;
    // For the owner, the status opens a menu of the others, and a cross and a trash can at the
    // end take the item out of the project or delete it; each comes back to the project.
    const status = ctx.admin ? `<details class="pick st-pick">
                <summary class="st" title="Change the status" aria-label="Change the status of ${esc(c.title)}">${stateSvg(c.status)}${t.statuses[c.status]}<span class="chev" aria-hidden="true"></span></summary>
                ${statusMenu(ctx, c, here)}
              </details>` : st;
    const actions = ctx.admin ? `<span class="row-actions">
                <form method="post" action="${ctx.url(`/${c.id}/edit`)}" data-stay>${back}<input type="hidden" name="parent_id" value=""><button class="icon" type="submit" aria-label="Take ${esc(c.title)} out of this project" title="Take out of this project">${CROSS}</button></form>
                <form method="post" action="${ctx.url(`/${c.id}/delete`)}" data-stay data-confirm="Delete “${esc(c.title)}” with its comments, files and votes? This can't be undone." data-yes="Delete" data-no="Cancel">${back}<button class="icon danger" type="submit" aria-label="Delete ${esc(c.title)}" title="Delete">${TRASH}</button></form>
              </span>` : '';
    if (!ctx.admin && c.hidden) return `<li class="s-${c.status} unlisted">${st}<span class="what">${t.notPublic}</span><span class="v"></span></li>`;
    const flag = ctx.admin && c.hidden ? `<span class="label warn">${t.hiddenLabel}</span>` : '';
    return `<li class="s-${c.status}">${status}<span class="what"><a href="${ctx.url(`/${c.id}`)}">${esc(c.title)}</a>${flag}</span><span class="v">${t.votes(c.votes)}${actions}${ctx.admin ? dragHandle(ctx, c.id) : ''}</span></li>`;
  };
  return `<div class="parts-head"><h2 class="parts-h">${t.includes}</h2>${progress}</div>
            ${children.length ? `<ul class="parts${ctx.admin ? ' movable' : ''}">${children.map(row).join('')}</ul>` : ''}
            ${adding ? addParts(ctx, item, data) : ''}
`;
}

// Under a project's items, for the owner: a new item made in it, or one that's already there
// and in no project yet.
function addParts(ctx, item, data) {
  const free = data.others.filter((o) => o.type !== 'epic' && !o.parent_id);
  const groups = ['feature', 'improvement', 'bug', 'task'].map((type) => {
    const group = free.filter((o) => o.type === type);
    return group.length ? `<optgroup label="${esc(ctx.t.types[type])}">${group.map((o) => `<option value="${o.id}">${esc(o.title)}</option>`).join('')}</optgroup>` : '';
  }).join('');
  return `<div class="parts-add">
              <a class="button secondary" href="${ctx.url('/new', { parent: item.id })}">+ New item in this project</a>
              ${groups ? `<form class="add-existing" method="post" action="${ctx.url(`/${item.id}/add-part`)}" data-stay>
                <select name="part" required aria-label="Add an existing item to this project"><option value="">Add an existing item…</option>${groups}</select>
                <button class="button secondary" type="submit">Add</button>
              </form>` : ''}
            </div>`;
}

// An item merged into this one, as it was sent, from the time of the merge on.
function mergedHtml(ctx, e, data) {
  const { t } = ctx;
  const m = data.merged.find((x) => x.id === e.merged);
  if (!m) return '';
  const files = data.files.filter((f) => f.item_id === m.id && !f.comment_id);
  return `<li class="merge" id="m${m.id}"><p class="who"><strong>${t.owner}</strong> <span>${t.mergedIn}</span><span aria-hidden="true">·</span>${time(ctx, e.created_at)}</p>
            <div class="merged">
              <p class="merged-title">${esc(m.title)}</p>
              <p class="who">${whoHtml(ctx, m.who)}<span aria-hidden="true">·</span>${time(ctx, m.created_at)}</p>
              ${m.body.trim() ? bodyHtml(ctx, m.body, m.source === 'own', files) : ''}
              ${attachmentList(ctx, files, m.body)}
            </div>
          </li>`;
}

function eventHtml(ctx, e, data) {
  if (e.merged) return mergedHtml(ctx, e, data);
  const { t } = ctx;
  if (e.part_change) {
    const other = data.related(e.part);
    const link = other?.shown ? `<a href="${ctx.url(`/${other.id}`)}">${esc(other.title)}</a>` : '';
    // A project visitors can't see, or one deleted since, leaves nothing to tell.
    if (!link && (['joined', 'left'].includes(e.part_change) || !other)) return '';
    return `<li class="event"><p class="who"><strong>${t.owner}</strong> <span>${t.partEvent(e.part_change, link)}</span><span aria-hidden="true">·</span>${time(ctx, e.created_at)}</p></li>`;
  }
  const text = t.event({
    s: e.status ? `<b>${t.statuses[e.status] ?? esc(e.status)}</b>` : '',
    m: e.milestone ? `<b>${esc(e.milestone)}</b>` : '',
    done: e.status === 'done',
    removed: e.milestone === '',
  });
  return `<li class="event"><p class="who"><strong>${t.owner}</strong> <span>${text}</span><span aria-hidden="true">·</span>${time(ctx, e.created_at)}</p></li>`;
}

function commentHtml(ctx, c, data) {
  const { t } = ctx;
  const files = data.files.filter((f) => f.comment_id === c.id);
  return `<li id="c${c.id}" class="has-icon"${ctx.admin && c.by_owner ? ' data-editable' : ''}>${eventIcon('comment')}
            <p class="who">${whoHtml(ctx, c.who)}<span aria-hidden="true">·</span>${time(ctx, c.created_at)}${ctx.admin && c.hidden ? `<span class="label warn">${t.hiddenLabel}</span>${c.hold_reason ? `<span>held: ${esc(c.hold_reason.split(',').map((r) => t.held[r] || r).join(', '))}</span>` : ''}` : ''}</p>
            ${textDiv(ctx, c.body, c.by_owner, files, ctx.url(`/comments/${c.id}/check`)).replace('<div class="text md"', '<div class="text md" data-view')}
            ${ctx.admin && c.by_owner ? inlineEdit(ctx, ctx.url(`/comments/${c.id}/edit`), 'body', c.body, 'Comment', 5000) : ''}
            ${attachmentList(ctx, files, c.body)}
            ${ctx.admin ? `<div class="comment-actions" data-hide-on-edit>
              <form method="post" action="${ctx.url(`/comments/${c.id}/${c.hidden ? 'unhide' : 'hide'}`)}" data-stay><button class="link" type="submit">${c.hidden ? 'Show publicly' : 'Hide'}</button></form>
              <form method="post" action="${ctx.url(`/comments/${c.id}/delete`)}" data-stay data-confirm="Delete this comment? This can't be undone." data-yes="Delete" data-no="Cancel"><button class="link danger" type="submit">Delete</button></form>
              ${c.by_owner ? '<button class="link" type="button" data-edit>Edit</button>' : `<form method="post" action="${ctx.url(`/comments/${c.id}/claim`)}" data-stay><button class="link" type="submit" title="Sent by you as a visitor: show it as yours">Mark as mine</button></form>`}
            </div>` : ''}
          </li>`;
}

// Why an item was declined, after a fixed "Declined:", in Markdown like the owner's other texts.
function declinedHtml(ctx, item, editable) {
  const text = item.declined_reason
    ? `<div class="text md">${markdown(item.declined_reason, { owner: true, preview: ctx.preview })}</div>`
    : '<p class="empty">No reason given yet. Visitors see this line once there is one.</p>';
  return `<div class="declined"${editable ? ' data-view' : ''}><strong class="prefix">${ctx.t.declinedBecause}</strong> ${text}</div>`;
}

// One column, the same on a phone: the title with its vote and details, then a timeline that
// starts with the text the item was sent with and goes on with the comments and the owner's
// changes of its status, in the order they happened.
export function itemPage(ctx, item, data) {
  const { t } = ctx;
  const flags = [];
  if (ctx.admin && item.hold_reason) flags.push(`Held automatically: it ${esc(item.hold_reason.split(',').map((r) => t.held[r] || r).join(', and '))}.`);
  if (ctx.admin && item.hidden && !item.hold_reason) flags.push('Hidden: only you see this.');
  if (ctx.admin && item.suspicious?.length) flags.push(`Suspicious votes: ${esc(item.suspicious.map((s) => t.suspicious[s.code](s.count)).join('; '))}.`);
  const own = (f) => !f.comment_id && f.item_id === item.id;
  const by = item.source === 'own' ? { owner: true } : { letter: 'A', author: true };
  const comments = data.comments.filter((c) => ctx.admin || !c.hidden);
  const entries = [
    ...comments.map((c) => ({ at: c.created_at, html: commentHtml(ctx, c, data) })),
    ...data.events.map((e) => ({ at: e.created_at, html: eventHtml(ctx, e, data) })),
  ].sort((a, b) => (a.at < b.at ? -1 : a.at > b.at ? 1 : 0));
  const vote = bigVote(ctx, item);
  // What the item was sent with, outlined like an item merged into it.
  const sentParts = [
    bodyHtml(ctx, item.body, item.source === 'own', data.files.filter(own), ctx.url(`/${item.id}/check`)),
    attachmentList(ctx, data.files.filter(own), item.body),
  ].filter(Boolean);
  // Without a description, the owner gets a quiet link to add one instead of an empty box.
  const sent = ctx.admin
    ? sentParts.length
      ? `<div class="sent" data-editable>${editPencil('Edit the description')}<div class="shown" data-view>${sentParts.join('\n            ')}</div>${sentEdit(ctx, item)}</div>`
      : `<div class="sent unsent" data-editable><button class="link add-text" type="button" data-edit>+ Add a description</button>${sentEdit(ctx, item)}</div>`
    : sentParts.length ? `<div class="sent">${sentParts.join('\n            ')}</div>` : '';
  const body = `      <article class="item" data-item="${item.id}" data-you="${esc(t.you)}">
        <p class="crumb"><a href="${esc(data.back || ctx.url(''))}"><span aria-hidden="true">←</span> <span>${t.back}</span></a></p>
        <div class="item-head${vote ? '' : ' novote'}">
          ${vote}
          <div>
            ${ctx.admin ? `<div class="title-box" data-editable>
              <h1 data-view data-edit-on-click title="Click to edit the title">${esc(item.title)}${editPencil('Edit the title', ' inline')}</h1>
              ${titleEdit(ctx, item)}
            </div>
            <ul class="meta owner">
              ${ownerMeta(ctx, item, data)}
            </ul>` : `<h1>${esc(item.title)}</h1>
            <ul class="meta">
            ${itemMeta(ctx, item, data)}
            </ul>`}
          </div>
        </div>
        ${flags.length ? `<div class="flags">${flags.map((f) => `<p>${f}</p>`).join('')}</div>` : ''}
        ${item.status === 'declined' && item.type !== 'epic' && ctx.admin ? `<div class="declined-box" data-editable>
          ${editPencil('Edit why it was declined')}
          ${declinedHtml(ctx, item, true)}
          ${inlineEdit(ctx, ctx.url(`/${item.id}/edit`), 'declined_reason', item.declined_reason, 'Why it was declined', 2000, false, `<p class="edit-prefix"><strong>${t.declinedBecause}</strong></p>`)}
        </div>` : item.status === 'declined' && item.type !== 'epic' && item.declined_reason ? declinedHtml(ctx, item, false) : ''}
        ${ctx.admin ? `<div class="notes" data-editable>
          ${editPencil('Edit the private notes')}
          <h3>Private notes</h3>
          ${item.notes.trim() ? `<div class="text md" data-view data-check="${ctx.url(`/${item.id}/check-notes`)}">${markdown(item.notes, { owner: true, checks: true, preview: ctx.preview })}</div>` : '<p class="empty" data-view>None yet. Only you see them.</p>'}
          ${inlineEdit(ctx, ctx.url(`/${item.id}/notes`), 'notes', item.notes, 'Private notes', 20000, false)}
        </div>
        ${moreActions(ctx, item, data)}` : ''}
        <ol class="timeline">
          <li class="op">
            <span class="mark">${kindIcon(item.type)}</span>
            <p class="kind">${t.kinds[item.type]}</p>
            <p class="who">${whoHtml(ctx, by)}<span aria-hidden="true">·</span>${time(ctx, item.created_at)}</p>
            ${sent}
            ${partsList(ctx, item, data)}
          </li>
          ${entries.map((e) => e.html).join('\n          ')}
        </ol>
        ${data.notice ? `<p class="notice" role="status">${esc(data.notice)}</p>` : ''}
        ${commentForm(ctx, item)}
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

// A bug report's template asks for the version and system last; ChemKova's Report a Problem
// fills it in through ?version=.
function template(t, bug, version) {
  if (!bug) return t.ideaTemplate;
  return version ? t.bugTemplate.replace(`${t.versionHeading}\n`, `${t.versionHeading}\n${version}\n`) : t.bugTemplate;
}

// The owner's New item in a project (?parent=) makes it one of the project's items.
export function newPage(ctx, { type, values = {}, error = '', parent = null }) {
  const { t } = ctx;
  const bug = type === 'bug';
  const adminTypes = ctx.admin
    ? `${parent ? `<input type="hidden" name="parent_id" value="${parent.id}">` : ''}<label for="type">Type</label>
          <select id="type" name="type">${(parent ? TYPES.filter((v) => v !== 'epic') : TYPES).map((v) => `<option value="${v}"${v === (values.type || (bug ? 'bug' : 'feature')) ? ' selected' : ''}>${t.types[v]}</option>`).join('')}</select>
          <div class="new-status" data-not-for="epic"><label for="status">Status</label>
          <select id="status" name="status">${EDIT_STATUSES.map((s) => `<option value="${s}"${s === (values.status || 'considering') ? ' selected' : ''}>${t.statuses[s]}</option>`).join('')}</select></div>`
    : `<input type="hidden" name="type" value="${bug ? 'bug' : 'feature'}">`;
  const body = `      <p class="crumb"><a href="${ctx.url(parent ? `/${parent.id}` : '')}"><span aria-hidden="true">←</span> <span>${parent ? esc(parent.title) : t.back}</span></a></p>
      <div class="form-page">
        <h1>${ctx.admin ? parent ? `New item in “${esc(parent.title)}”` : 'New item' : bug ? t.newBugTitle : t.newIdeaTitle}</h1>
        ${ctx.admin ? '' : `<p>${bug ? t.newBugIntro : t.newIdeaIntro}</p>`}
        ${error ? `<p class="error" role="alert">${esc(error)}</p>` : ''}
        <form method="post" action="${ctx.url('/new')}" enctype="multipart/form-data">
          ${adminTypes}
          <label for="title">${t.titleLabel}</label>
          <input id="title" name="title" maxlength="200" required value="${esc(values.title || '')}" placeholder="${esc(bug ? t.titleBugHint : t.titleIdeaHint)}">
          <div class="label-row"><label for="body">${t.bodyLabel}</label><button class="link clear-template" type="button" data-for="body" hidden>${t.clearTemplate}</button></div>
          <textarea id="body" name="body" rows="${bug ? 14 : 10}" maxlength="20000" data-emoji="${esc(t.addSmiley)}" data-md data-template="${esc(bug ? t.bugTemplate : t.ideaTemplate)}">${esc(values.body ?? template(t, bug, values.version))}</textarea>
          ${bug ? `<p class="hint version-hint">${t.versionHint}</p>` : ''}
          <label for="files">${t.filesLabel}</label>
          <input id="files" name="files" type="file" multiple accept=".png,.jpg,.jpeg,.chemkova,image/png,image/jpeg">
          <p class="hint">${t.filesHint}</p>
          ${ctx.admin ? '<label class="check hide-now"><input type="checkbox" name="hidden" value="1"> Hide it right away, so only you see it</label>' : spamFields(ctx)}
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
${[...milestones].reverse().map((m) => `          <li>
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
          ${itemList(ctx, items)}
        </details>`;
}

export function waitingPictures(ctx, pictures) {
  if (!pictures.length) return '';
  return `<h2 class="check-h">Screenshots to check</h2>
        <ul class="pictures">${pictures.map((f) => `<li>
            <a href="${ctx.url(`/${f.item_id}`)}${f.comment_id ? `#c${f.comment_id}` : ''}"><img src="${ctx.url(`/files/${f.id}`)}" alt="${esc(ctx.t.pictureAlt(f.name))}" loading="lazy"></a>
            <a class="note" href="${ctx.url(`/${f.item_id}`)}">${esc(f.title)}</a>
            <span class="file-actions">
              <form method="post" action="${ctx.url(`/files/${f.id}/show`)}" data-stay><button class="link" type="submit">Show publicly</button></form>
              <form method="post" action="${ctx.url(`/files/${f.id}/delete`)}" data-stay data-confirm="Delete ${esc(f.name)}? This can't be undone." data-yes="Delete" data-no="Cancel"><button class="link danger" type="submit">Delete</button></form>
            </span>
          </li>`).join('')}</ul>`;
}

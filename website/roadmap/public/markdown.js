// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// The Markdown of Roadmap & Ideas: a small part of it, made safe by building only what's allowed.
// The server renders texts with it and the browser shows the preview with it, so both agree.
// Headings, **bold**, *italic*, ~~struck~~, `code`, code blocks, quotes, lists and "- [ ]"
// checkboxes for everyone; links only in the owner's texts, as links from visitors are what
// spam needs. No HTML gets through, and no picture from another server.

export function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[c]);
}

// The same lines the server counts when one is ticked, so the nth box is the nth such line,
// wherever it stands.
export const CHECKBOX = /^([ \t]*)[-*] \[( |x|X)\](?=[ \t]|$)/gm;
const CHECKBOX_LINE = /^[ \t]*[-*] \[( |x|X)\](?=[ \t]|$)/;
const OWNER_LINKS = /https?:\/\/[^\s<]+[^\s<.,;:!?)]|\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b/g;
const PICTURE_TOKEN = /\[image: ([^\]\n]+)\]/g;
const FENCE = /^ {0,3}(`{3,}|~{3,})/;
const HEADING = /^ {0,3}(#{1,6})[ \t]+(.*?)(?:[ \t]+#+)?[ \t]*$/;
const RULE = /^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$/;
const QUOTE = /^ {0,3}> ?/;
const ITEM = /^([ \t]*)([-*+]|\d{1,9}[.)])(?:[ \t]+(.*))?$/;
const KEPT = /\x00(\d+)\x00/g;

const width = (indent) => indent.replace(/\t/g, '    ').length;

// Bounded, so a line of a thousand asterisks can't keep the server busy.
const STYLES = [
  [/\*\*\*(?=\S)([^\n]{0,1000}?\S)\*\*\*/g, 'strong><em'],
  [/~~(?=\S)([^\n]{0,1000}?\S)~~/g, 's'],
  [/\*\*(?=\S)([^\n]{0,1000}?\S)\*\*/g, 'strong'],
  [/(?<!\w)__(?=\S)([^\n]{0,1000}?\S)__(?!\w)/g, 'strong'],
  [/(?<!\*)\*(?=[^\s*])([^*\n]{0,1000}?[^\s*])\*(?!\*)/g, 'em'],
  [/(?<![\w_])_(?=[^\s_])([^_\n]{0,1000}?[^\s_])_(?![\w_])/g, 'em'],
];

// What opts.preview(target) gives for a commit hash or a link, shown while pointing at it.
function previewHtml(opts, target) {
  const p = opts.preview?.(target);
  if (!p) return '';
  return `<span class="link-preview" role="tooltip"><span class="lp-title">${esc(p.title)}</span>${p.meta ? `<span class="lp-meta">${esc(p.meta)}</span>` : ''}</span>`;
}

function link(opts, href, label, cls = '') {
  const tip = previewHtml(opts, cls === 'commit' ? label.full : href);
  const classes = [cls, tip ? 'previewed' : ''].filter(Boolean).join(' ');
  return `<a${classes ? ` class="${classes}"` : ''} href="${esc(href)}">${esc(label.text ?? label)}${tip}</a>`;
}

function inline(text, opts) {
  const kept = [];
  const keep = (html) => `\x00${kept.push(html) - 1}\x00`;
  let s = text.replace(/`([^`\n]{1,2000})`/g, (m, code) => keep(`<code>${esc(code)}</code>`));
  s = s.replace(PICTURE_TOKEN, (m, name) => keep(opts.picture?.(name) ?? esc(m)));
  if (opts.owner) {
    s = s.replace(/\[([^\]\n]{1,300})\]\((https?:\/\/[^\s()<>]{1,2000})\)/g, (m, label, url) => keep(link(opts, url, label)));
    s = s.replace(OWNER_LINKS, (m) => keep(m.startsWith('http')
      ? link(opts, m, m)
      : link(opts, `https://github.com/emXXina/ChemKova/commit/${m}`, { text: m.slice(0, 7), full: m }, 'commit')));
  }
  s = esc(s);
  for (const [pattern, tag] of STYLES) {
    const close = tag.split('><').reverse().join('></');
    s = s.replace(pattern, (m, inner) => `<${tag}>${inner}</${close}>`);
  }
  return s.replace(KEPT, (m, i) => kept[Number(i)]);
}

// opts: owner (her links), checks (her ticks can be changed), picture(name) → HTML or null,
// preview(commit hash or URL) → { title, meta } or null, shown while pointing at the link,
// quoted (inside a quote, where the server finds no checkboxes).
export function markdown(text, opts = {}) {
  const state = { n: 0 };
  return blocks(String(text ?? '').replace(/\r\n?/g, '\n').replace(/\x00/g, '').split('\n'), opts, state);
}

function blocks(lines, opts, state) {
  const out = [];
  let para = [];
  const flush = () => {
    if (para.length) out.push(`<p>${para.map((l) => inline(l.trim(), opts)).join('<br>')}</p>`);
    para = [];
  };
  const counts = (line) => { if (!opts.quoted && CHECKBOX_LINE.test(line)) state.n += 1; };
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (!line.trim()) { flush(); continue; }
    const fence = FENCE.exec(line);
    if (fence) {
      flush();
      const code = [];
      for (i++; i < lines.length && !lines[i].trim().startsWith(fence[1]); i++) {
        counts(lines[i]);
        code.push(lines[i]);
      }
      out.push(`<pre><code>${esc(code.join('\n'))}</code></pre>`);
      continue;
    }
    const heading = HEADING.exec(line);
    if (heading) {
      flush();
      const level = Math.min(heading[1].length + 2, 5);
      out.push(`<h${level}>${inline(heading[2], opts)}</h${level}>`);
      continue;
    }
    if (RULE.test(line)) {
      flush();
      out.push('<hr>');
      continue;
    }
    if (QUOTE.test(line)) {
      flush();
      const quoted = [];
      for (; i < lines.length && QUOTE.test(lines[i]); i++) quoted.push(lines[i].replace(QUOTE, ''));
      i--;
      out.push(`<blockquote>${blocks(quoted, { ...opts, quoted: true }, state)}</blockquote>`);
      continue;
    }
    if (ITEM.test(line)) {
      flush();
      const items = [];
      for (; i < lines.length; i++) {
        const l = lines[i];
        const m = ITEM.exec(l);
        if (m && !RULE.test(l)) { items.push({ indent: width(m[1]), marker: m[2], text: m[3] ?? '', more: [] }); continue; }
        if (!l.trim()) {
          const next = lines.slice(i + 1).find((x) => x.trim());
          if (next && ITEM.test(next) && !RULE.test(next)) continue;
          break;
        }
        // A line indented under an item goes on in it.
        if (items.length && /^[ \t]{2,}/.test(l) && !FENCE.test(l)) { counts(l); items.at(-1).more.push(l.trim()); continue; }
        break;
      }
      i--;
      out.push(list(items, opts, state));
      continue;
    }
    counts(line);
    para.push(line);
  }
  flush();
  return out.join('');
}

function list(items, opts, state) {
  let html = '';
  const open = [];
  const tag = (marker) => (/\d/.test(marker) ? 'ol' : 'ul');
  for (const item of items) {
    while (open.length > 1 && item.indent < open.at(-1).indent) html += `</li></${open.pop().tag}>`;
    // A numbered list right after a bulleted one, or the other way round, is a list of its own.
    if (open.length && item.indent === open.at(-1).indent && tag(item.marker) !== open.at(-1).tag) html += `</li></${open.pop().tag}>`;
    const top = open.at(-1);
    if (!top || item.indent > top.indent) {
      const t = tag(item.marker);
      const number = parseInt(item.marker, 10);
      html += `<${t}${t === 'ol' && number !== 1 ? ` start="${number}"` : ''}>`;
      open.push({ indent: item.indent, tag: t });
    } else {
      html += '</li>';
    }
    const box = /^[-*]$/.test(item.marker) && !opts.quoted && /^\[( |x|X)\](?=[ \t]|$)[ \t]?(.*)$/.exec(item.text);
    let body = box
      ? `<input type="checkbox" class="tick" data-n="${state.n++}"${box[1] === ' ' ? '' : ' checked'}${opts.checks ? '' : ' disabled'}> ${inline(box[2], opts)}`
      : inline(item.text, opts);
    if (item.more.length) body += `<br>${item.more.map((l) => inline(l, opts)).join('<br>')}`;
    html += `<li${box ? ' class="task"' : ''}>${body}`;
  }
  while (open.length) html += `</li></${open.pop().tag}>`;
  return html;
}

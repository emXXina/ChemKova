// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// Kept in the browser: a random voter ID, made on the first vote, and, for this tab only, the
// overview's tab and search last shown (below).
const KEY = 'chemkova-voter';
const base = document.body.dataset.base;

// An item's back link returns to the overview's tab and search it was opened from, also once a
// comment or a change has loaded the item's page again. The server sees the tab only in the
// referrer, which then names the item's page.
const BACK = 'chemkova-back';
const OVERVIEW = /^(\/de)?\/roadmap\/?$/;

function rememberOverview() {
  if (!OVERVIEW.test(window.location.pathname)) return;
  try { sessionStorage.setItem(BACK, window.location.pathname + window.location.search); } catch { /* storage blocked */ }
}

function backToOverview(root) {
  const link = root.querySelector('article.item > .crumb a');
  if (!link) return;
  let to = null;
  try { to = sessionStorage.getItem(BACK); } catch { /* storage blocked */ }
  const lang = (path) => path.match(/^(\/de)?/)[0];
  if (to && OVERVIEW.test(to.split('?')[0]) && lang(to) === lang(window.location.pathname)) link.href = to;
}

function voterId(create) {
  let id = null;
  try { id = localStorage.getItem(KEY); } catch { /* storage blocked */ }
  if (!id && create) {
    id = crypto.randomUUID().replaceAll('-', '');
    try { localStorage.setItem(KEY, id); } catch { /* the vote still counts once */ }
  }
  return id;
}

// Where in an element's own text a click landed, counted in characters, leaving out the text of
// buttons in it; undefined if the browser can't tell or the click missed the text.
function caretIn(el, event) {
  const pos = document.caretPositionFromPoint?.(event.clientX, event.clientY);
  const range = pos ? null : document.caretRangeFromPoint?.(event.clientX, event.clientY);
  const node = pos ? pos.offsetNode : range?.startContainer;
  const offset = pos ? pos.offset : range?.startOffset;
  if (!node || node.nodeType !== Node.TEXT_NODE || !el.contains(node) || node.parentElement.closest('button')) return undefined;
  let n = 0;
  const walk = document.createTreeWalker(el, NodeFilter.SHOW_TEXT, {
    acceptNode: (t) => (t.parentElement.closest('button') ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT),
  });
  for (let t = walk.nextNode(); t; t = walk.nextNode()) {
    if (t === node) return n + offset;
    n += t.data.length;
  }
  return undefined;
}

function show(button, voted, votes) {
  button.setAttribute('aria-pressed', String(voted));
  if (votes !== undefined) {
    button.querySelector('.count').textContent = votes;
    button.setAttribute('aria-label', button.getAttribute('aria-label').replace(/\d+/, votes));
    const unit = button.querySelector('.unit');
    if (unit) unit.textContent = votes === 1 ? button.dataset.one : button.dataset.many;
  }
}

function setUp(root) {
  backToOverview(root);
  const buttons = [...root.querySelectorAll('button.vote[data-item]')];
  const existing = voterId(false);
  if (existing && buttons.length) {
    fetch(`${base}/api/voted?voter=${encodeURIComponent(existing)}`)
      .then((r) => r.json())
      .then(({ items }) => {
        const voted = new Set(items);
        for (const b of buttons) show(b, voted.has(Number(b.dataset.item)));
      })
      .catch(() => {});
  }

  for (const button of buttons) {
    button.addEventListener('click', async () => {
      const on = button.getAttribute('aria-pressed') !== 'true';
      button.disabled = true;
      try {
        const r = await fetch(`${base}/api/vote`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ item: Number(button.dataset.item), voter: voterId(true), on }),
        });
        if (r.ok) {
          const { votes, voted } = await r.json();
          for (const b of buttons.filter((x) => x.dataset.item === button.dataset.item)) show(b, voted, votes);
        }
      } finally {
        button.disabled = false;
      }
    });
  }

  // Sending an idea or a comment makes the ID too: it tells comments by the same person apart.
  for (const input of root.querySelectorAll('input[name="voter"]')) {
    input.form.addEventListener('submit', () => { input.value = voterId(true) || ''; });
  }

  for (const button of root.querySelectorAll('button[data-copy]')) {
    button.hidden = !navigator.clipboard;
    button.addEventListener('click', async () => {
      await navigator.clipboard.writeText(document.getElementById(button.dataset.copy).value);
      button.classList.add('done');
      setTimeout(() => button.classList.remove('done'), 1500);
    });
  }

  // Deleting can't be undone, so it asks first, in a dialog in the page's own style.
  for (const form of root.querySelectorAll('form[data-confirm]')) {
    form.addEventListener('submit', async (event) => {
      if (form.dataset.confirmed) return;
      event.preventDefault();
      if (await ask(form.dataset.confirm, form.dataset.yes, form.dataset.no)) {
        form.dataset.confirmed = '1';
        form.requestSubmit();
      }
    });
  }

  // A picture copied in ChemKova and pasted into the text is attached like a chosen file.
  for (const input of root.querySelectorAll('input[type="file"][name="files"]')) {
    const text = input.form.querySelector('textarea');
    text?.addEventListener('paste', (event) => {
      const pictures = [...(event.clipboardData?.files || [])].filter((f) => ['image/png', 'image/jpeg'].includes(f.type));
      if (!pictures.length) return;
      event.preventDefault();
      const all = new DataTransfer();
      for (const f of input.files) all.items.add(f);
      const names = pictures.map((f, i) => {
        const name = `pasted-${Date.now()}-${i + 1}.${f.type === 'image/png' ? 'png' : 'jpg'}`;
        all.items.add(new File([f], name, { type: f.type }));
        return name;
      });
      input.files = all.files;
      input.dispatchEvent(new Event('change'));
      // It stands in the text where it was pasted, and is shown there.
      const { selectionStart: from, selectionEnd: to, value } = text;
      const before = value.slice(0, from);
      const after = value.slice(to);
      const inserted = `${before && !before.endsWith('\n') ? '\n' : ''}${names.map((n) => `[image: ${n}]`).join('\n')}${after.startsWith('\n') ? '' : '\n'}`;
      text.value = before + inserted + after;
      text.selectionStart = text.selectionEnd = before.length + inserted.length;
    });
  }

  // The files chosen for a comment are named beside the link that chose them.
  for (const input of root.querySelectorAll('.attach input[type="file"]')) {
    input.addEventListener('change', () => {
      input.parentElement.querySelector('.chosen').textContent = [...input.files].map((f) => f.name).join(', ');
    });
  }

  // Giving a new item a milestone plans it.
  for (const milestone of root.querySelectorAll('select[name="milestone_id"]')) {
    milestone.addEventListener('change', () => {
      const status = milestone.form.querySelector('select[name="status"]');
      if (milestone.value && status && ['new', 'considering'].includes(status.value)) status.value = 'planned';
    });
  }

  const item = root.querySelector('article.item[data-item]');
  if (item && existing && item.querySelector('.timeline li[id]')) {
    fetch(`${base}/api/mine?item=${item.dataset.item}&voter=${encodeURIComponent(existing)}`)
      .then((r) => r.json())
      .then(({ comments, editable = [] }) => {
        for (const id of comments) {
          const name = item.querySelector(`#c${id} .who strong`);
          if (name) name.insertAdjacentHTML('afterend', `<span class="tag">${item.dataset.you}</span>`);
        }
        for (const c of editable) ownEdit(item.querySelector(`#c${c.id}`), c);
      })
      .catch(() => {});
  }

  // Forms that change something and come back to the same page (sending a comment, and the
  // owner's moving items, hiding and showing) are sent in the background and the new page is put
  // in place, so it stays where it was scrolled to, with the same parts folded and open. One that
  // leads elsewhere, as after deleting an item, loads that page as usual.
  for (const form of root.querySelectorAll('form[data-stay]')) {
    form.addEventListener('submit', async (event) => {
      if (event.defaultPrevented) return;
      event.preventDefault();
      const button = event.submitter;
      form.closest('details.pick')?.removeAttribute('open');
      let r;
      try {
        r = await fetch(form.action, {
          method: 'POST',
          body: form.enctype === 'multipart/form-data' ? new FormData(form, button) : new URLSearchParams(new FormData(form, button)),
          headers: { Accept: 'text/html' },
        });
      } catch {
        form.submit();
        return;
      }
      const to = new URL(r.url);
      if (!r.ok || to.pathname !== window.location.pathname) {
        window.location.href = r.url;
        return;
      }
      // Such as ?held=1, which says a comment waits for a check.
      if (to.search !== window.location.search) {
        history.replaceState(history.state, '', to.pathname + to.search);
        shown = to.pathname + to.search;
      }
      const label = button?.getAttribute('aria-label');
      put(new DOMParser().parseFromString(await r.text(), 'text/html'), { keep: true });
      const again = [...document.querySelectorAll('form[data-stay]')].find((f) => f.action === form.action
        && (!label || f.querySelector(`button[aria-label="${label}"]`)));
      (label ? again?.querySelector(`button[aria-label="${label}"]`) : again?.querySelector('button'))?.focus({ preventScroll: true });
    });
  }

  // The owner sorts a list by dragging the handle before an item, with a mouse, a pen or a
  // finger, or with ↑ and ↓ on a focused handle. The row follows the pointer, the others make
  // room for it, and the new order is saved in the background, one save after the other, without
  // loading the page again.
  for (const grip of root.querySelectorAll('button.drag[data-move]')) {
    const li = grip.closest('li');
    const rows = () => [...li.parentElement.children].filter((x) => gripOf(x));
    const order = () => rows().map((x) => gripOf(x).dataset.id).join(',');
    const done = (before) => {
      const now = order();
      if (now === before) return;
      renumber(rows());
      saveOrder(grip.dataset.move, now);
    };
    // Inside a project's summary, the click mustn't fold it.
    grip.addEventListener('click', (event) => event.preventDefault());
    grip.addEventListener('keydown', (event) => {
      if (!['ArrowUp', 'ArrowDown'].includes(event.key)) return;
      event.preventDefault();
      const before = order();
      const all = rows();
      const other = all[all.indexOf(li) + (event.key === 'ArrowUp' ? -1 : 1)];
      if (!other) return;
      // The neighbour moves, not this row, so it keeps the focus.
      slide(all, () => (event.key === 'ArrowUp' ? li.after(other) : li.before(other)));
      grip.focus({ preventScroll: true });
      done(before);
    });
    grip.addEventListener('pointerdown', (event) => {
      if (event.button !== 0 || li.classList.contains('dragging')) return;
      event.preventDefault();
      grip.setPointerCapture(event.pointerId);
      const before = order();
      // A project is dragged folded, so it's no taller than the rows it passes.
      const details = li.querySelector(':scope > details');
      const wasOpen = details?.open;
      if (details) details.open = false;
      li.classList.add('dragging');
      li.style.transition = 'none';
      const startY = event.pageY;
      const startTop = li.offsetTop;
      let lastY = startY;
      const place = () => {
        const top = startTop + (lastY - startY);
        const bottom = top + li.offsetHeight;
        const mid = (x) => x.offsetTop + x.offsetHeight / 2;
        const sibling = (dir) => { let x = li[dir]; while (x && !gripOf(x)) x = x[dir]; return x; };
        // The rows it passes move, not the dragged one: taking it out of the page, even for a
        // moment, would make the browser let go of the pointer, and the drag would stop.
        for (let next = sibling('nextElementSibling'); next && bottom > mid(next); next = sibling('nextElementSibling')) slide(rows(), () => li.before(next));
        for (let prev = sibling('previousElementSibling'); prev && top < mid(prev); prev = sibling('previousElementSibling')) slide(rows(), () => li.after(prev));
        li.style.transform = `translateY(${top - li.offsetTop}px)`;
      };
      const pointer = event.pointerId;
      const move = (e) => {
        if (e.pointerId !== pointer) return;
        lastY = e.pageY;
        place();
        if (e.clientY < 48) window.scrollBy(0, -12);
        else if (e.clientY > window.innerHeight - 48) window.scrollBy(0, 12);
      };
      const end = (e) => {
        if (e.pointerId !== pointer) return;
        document.removeEventListener('pointermove', move);
        document.removeEventListener('pointerup', end);
        document.removeEventListener('pointercancel', end);
        li.style.transition = 'transform 0.15s ease';
        li.style.transform = '';
        setTimeout(() => {
          li.classList.remove('dragging');
          li.style.transition = '';
          if (details) details.open = wasOpen;
        }, 150);
        done(before);
      };
      // On the whole page, so the drag goes on even if the pointer gets away from the handle.
      document.addEventListener('pointermove', move);
      document.addEventListener('pointerup', end);
      document.addEventListener('pointercancel', end);
    });
  }

  // The template in a new item's text can be removed in one go, keeping what was written in it.
  for (const button of root.querySelectorAll('.clear-template')) {
    const text = document.getElementById(button.dataset.for);
    const headings = text.dataset.template.split('\n').map((l) => l.trim()).filter(Boolean);
    const update = () => { button.hidden = !text.value.split('\n').some((l) => headings.includes(l.trim())); };
    button.addEventListener('click', () => {
      text.value = text.value.split('\n').filter((l) => !headings.includes(l.trim())).join('\n').replace(/\n{3,}/g, '\n\n').trim();
      update();
      text.focus();
    });
    text.addEventListener('input', update);
    update();
  }

  // The owner ticks the checkboxes in her own texts, and each tick is saved at once.
  for (const box of root.querySelectorAll('[data-check] input.tick')) {
    box.addEventListener('change', async () => {
      box.disabled = true;
      try {
        const r = await fetch(box.closest('[data-check]').dataset.check, {
          method: 'POST',
          body: new URLSearchParams({ n: box.dataset.n, on: box.checked ? '1' : '0' }),
        });
        if (!r.ok) throw new Error(r.status);
      } catch {
        box.checked = !box.checked;
        box.disabled = false;
        return;
      }
      // The Edit panel holds the same text, and saving it mustn't undo the tick.
      try {
        const page = await fetch(window.location.href, { headers: { Accept: 'text/html' } });
        put(new DOMParser().parseFromString(await page.text(), 'text/html'), { keep: true });
      } catch {
        box.disabled = false;
      }
    });
  }

  // A project has no status, so the owner's New item asks for one only for the other types.
  for (const part of root.querySelectorAll('[data-not-for]')) {
    const type = part.closest('form').querySelector('select[name="type"]');
    const update = () => {
      part.hidden = type.value === part.dataset.notFor;
      for (const field of part.querySelectorAll('select')) field.disabled = part.hidden;
    };
    type.addEventListener('change', update);
    update();
  }

  // The owner edits her comments, private notes and an item's title, details and text where they
  // stand: the pencil or Edit button hides what's shown (data-view) and shows the form in its
  // place, its text as tall as what it holds, with Save and Cancel under it.
  for (const button of root.querySelectorAll('button[data-edit]')) {
    const box = button.closest('[data-editable]');
    const form = box.querySelector(':scope > .inline-edit');
    const others = [button, ...box.querySelectorAll(':scope > [data-view], :scope > [data-hide-on-edit]')];
    const fields = [...form.querySelectorAll('input:not([type="hidden"]), select, textarea')];
    const area = form.querySelector('textarea');
    const fit = () => { if (area) { area.style.height = 'auto'; area.style.height = `${area.scrollHeight + 2}px`; } };
    const editing = (on, caret) => {
      for (const el of others) el.hidden = on;
      form.hidden = !on;
      if (on) {
        fit();
        const first = area || fields[0];
        first?.focus();
        const at = caret ?? first?.value.length;
        if (first?.setSelectionRange && first.type !== 'checkbox') first.setSelectionRange(at, at);
      } else {
        form.reset();
      }
    };
    button.addEventListener('click', () => editing(true));
    // A click on the title edits it too, with the cursor where it was clicked, unless it ended a
    // selection of its text.
    const clickable = box.querySelector(':scope > [data-edit-on-click]');
    clickable?.addEventListener('click', (event) => {
      if (window.getSelection()?.toString()) return;
      editing(true, caretIn(clickable, event));
    });
    form.querySelector('[data-cancel]').addEventListener('click', () => editing(false));
    area?.addEventListener('input', fit);
    form.addEventListener('keydown', (event) => { if (event.key === 'Escape') editing(false); });
  }

  // The menus of the details under an item's title: one open at a time, closed by a click
  // elsewhere or Escape.
  for (const menu of root.querySelectorAll('details.pick')) {
    // A status menu in a project's line on the roadmap stands inside the summary that folds the
    // project: its clicks open it and send its form, and never reach that summary.
    if (menu.parentElement.closest('summary')) {
      menu.addEventListener('click', (event) => {
        event.preventDefault();
        const button = event.target.closest('button');
        if (button) button.form.requestSubmit(button);
        else if (event.target.closest('summary') === menu.querySelector(':scope > summary')) menu.open = !menu.open;
      });
    }
    menu.addEventListener('toggle', () => {
      if (!menu.open) return;
      for (const other of document.querySelectorAll('details.pick[open]')) if (other !== menu) other.open = false;
      // Near the right edge, as the + often is on a phone, it opens to the left instead.
      const panel = menu.querySelector('.menu');
      panel.classList.remove('end');
      if (panel.getBoundingClientRect().right > document.documentElement.clientWidth - 8) panel.classList.add('end');
      menu.querySelector('button[aria-current]')?.focus({ preventScroll: true });
    });
    menu.addEventListener('keydown', (event) => {
      if (event.key !== 'Escape' || !menu.open) return;
      menu.open = false;
      menu.querySelector('summary').focus();
    });
  }

  // Write and Preview above the text fields: the preview is made here, with the same Markdown
  // as the page (markdown.js), so it shows what will be sent.
  for (const area of root.querySelectorAll('textarea[data-md]')) {
    const words = JSON.parse(document.body.dataset.words || '{}');
    const tabs = document.createElement('div');
    tabs.className = 'md-tabs';
    tabs.setAttribute('role', 'tablist');
    const tab = (label, on) => {
      const b = document.createElement('button');
      b.type = 'button';
      b.textContent = label;
      b.setAttribute('role', 'tab');
      b.setAttribute('aria-selected', String(on));
      tabs.append(b);
      return b;
    };
    const write = tab(words.write || 'Write', true);
    const preview = tab(words.preview || 'Preview', false);
    const hint = document.createElement('p');
    hint.className = 'md-hint';
    hint.textContent = words.hint || '';
    const shown = document.createElement('div');
    shown.className = 'text md md-preview';
    shown.hidden = true;
    area.before(tabs);
    area.after(shown);
    shown.after(hint);
    const show = async (on) => {
      write.setAttribute('aria-selected', String(!on));
      preview.setAttribute('aria-selected', String(on));
      if (on) {
        const { markdown } = await import(document.body.dataset.markdown);
        shown.style.minHeight = `${area.offsetHeight}px`;
        shown.innerHTML = area.value.trim()
          ? markdown(area.value, { owner: 'owner' in document.body.dataset, picture: (name) => `<span class="pic-token">${name.replace(/[&<>"']/g, '')}</span>` })
          : `<p class="empty">${words.empty || ''}</p>`;
      }
      (area.closest('.emoji-wrap') || area).hidden = on;
      shown.hidden = !on;
      if (!on) area.focus();
    };
    write.addEventListener('click', () => show(false));
    preview.addEventListener('click', () => show(true));
    area.form?.addEventListener('reset', () => show(false));
  }

  // A smiley button in the corner of the text fields, which opens a small set to pick from and
  // puts the one picked where the cursor is.
  for (const area of root.querySelectorAll('textarea[data-emoji]')) {
    const wrap = document.createElement('div');
    wrap.className = 'emoji-wrap';
    area.replaceWith(wrap);
    wrap.append(area);
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'emoji-button';
    button.title = area.dataset.emoji;
    button.setAttribute('aria-label', area.dataset.emoji);
    button.setAttribute('aria-expanded', 'false');
    button.innerHTML = '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"><circle cx="8" cy="8" r="6.25"/><path d="M5.5 9.5c.6 1 1.5 1.5 2.5 1.5s1.9-.5 2.5-1.5"/><path d="M6 6.25v.5M10 6.25v.5"/></svg>';
    const panel = document.createElement('div');
    panel.className = 'emoji-panel';
    panel.hidden = true;
    for (const emoji of EMOJI) {
      const pick = document.createElement('button');
      pick.type = 'button';
      pick.textContent = emoji;
      pick.addEventListener('click', () => {
        const { selectionStart: from, selectionEnd: to, value } = area;
        area.value = value.slice(0, from) + emoji + value.slice(to);
        area.selectionStart = area.selectionEnd = from + emoji.length;
        area.dispatchEvent(new Event('input'));
        open(false);
        area.focus();
      });
      panel.append(pick);
    }
    wrap.append(button, panel);
    const open = (on) => { panel.hidden = !on; button.setAttribute('aria-expanded', String(on)); };
    button.addEventListener('click', () => open(panel.hidden));
    document.addEventListener('click', (event) => { if (!wrap.contains(event.target)) open(false); });
    panel.addEventListener('keydown', (event) => { if (event.key === 'Escape') { event.stopPropagation(); open(false); button.focus(); } });
  }

  for (const link of root.querySelectorAll('.tabs a')) {
    link.addEventListener('click', (event) => {
      if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      swapTo(link.href, true);
    });
  }
}

// Moves rows by change() and lets the ones that weren't dragged glide to their new places.
function slide(all, change) {
  const moving = all.filter((x) => !x.classList.contains('dragging'));
  const was = moving.map((x) => x.offsetTop);
  change();
  moving.forEach((x, i) => {
    const by = was[i] - x.offsetTop;
    if (!by) return;
    x.style.transition = 'none';
    x.style.transform = `translateY(${by}px)`;
    x.getBoundingClientRect();
    x.style.transition = 'transform 0.15s ease';
    x.style.transform = '';
  });
}

// The numbers before the rows of a list follow its new order.
function renumber(all) {
  all.forEach((x, i) => {
    const n = [...x.querySelectorAll('.n')].find((s) => s.closest('li') === x);
    if (n && n.textContent) n.textContent = String(i + 1);
  });
}

// Orders are saved one after the other, so a quick second drag can't overtake the first.
let saving = Promise.resolve();

function saveOrder(url, order) {
  saving = saving.then(async () => {
    const r = await fetch(url, { method: 'POST', body: new URLSearchParams({ order }) });
    if (!r.ok) throw new Error(r.status);
  }).catch(() => window.location.reload());
}

// An item's own handle, not one of the items in a project it heads.
function gripOf(li) {
  return [...li.querySelectorAll('button.drag')].find((g) => g.closest('li') === li);
}

// A visitor's own comment, for a few minutes after sending it: an Edit link that turns it into
// a field where it stands, as the owner's comments do, sent with the browser's ID.
function ownEdit(li, c) {
  if (!li || li.querySelector('.own-actions')) return;
  const words = JSON.parse(document.body.dataset.words || '{}');
  const left = c.minutes === 1 ? words.left?.[0] : words.left?.[1]?.replace('99', c.minutes);
  li.dataset.editable = '';
  const text = li.querySelector(':scope > .text');
  if (text) text.dataset.view = '';
  const actions = document.createElement('div');
  actions.className = 'comment-actions own-actions';
  actions.dataset.hideOnEdit = '';
  actions.innerHTML = `<button class="link" type="button" data-edit></button><form method="post" data-stay><input type="hidden" name="voter"><button class="link danger" type="submit"></button></form><p class="hint own-left"></p>`;
  actions.querySelector('[data-edit]').textContent = words.edit || 'Edit';
  const remove = actions.querySelector('form');
  remove.action = `${base}/comments/${c.id}/withdraw`;
  remove.dataset.confirm = words.confirm || '';
  remove.dataset.yes = words.del || 'Delete';
  remove.dataset.no = words.cancel || 'Cancel';
  remove.querySelector('button').textContent = words.del || 'Delete';
  actions.querySelector('.own-left').textContent = left || '';
  const form = document.createElement('form');
  form.className = 'inline-edit';
  form.method = 'post';
  form.action = `${base}/comments/${c.id}/revise`;
  form.dataset.stay = '';
  form.hidden = true;
  form.innerHTML = '<input type="hidden" name="voter"><textarea name="body" maxlength="5000" required data-md></textarea><div class="edit-actions"><button class="link" type="submit"></button><button class="link muted" type="button" data-cancel></button></div><p class="hint"></p>';
  const area = form.querySelector('textarea');
  area.value = c.body;
  area.defaultValue = c.body;
  area.dataset.emoji = document.querySelector('#comment')?.dataset.emoji || '';
  form.querySelector('[type="submit"]').textContent = words.save || 'Save';
  form.querySelector('[data-cancel]').textContent = words.cancel || 'Cancel';
  form.querySelector('.hint').textContent = left || '';
  (text || li.lastElementChild).after(form);
  form.after(actions);
  setUp(li);
}

const EMOJI = ['🙂', '😀', '😄', '😅', '😂', '😉', '😊', '😍', '🤔', '😮', '😕', '😢', '😭', '😬', '🙃', '😎',
  '👍', '👎', '👏', '🙏', '🙌', '💪', '👀', '🤝', '🎉', '✨', '🔥', '❤️', '💚', '⭐', '✅', '❌',
  '⚠️', '💡', '🐛', '🧪', '⚗️', '🔬', '🚀', '⏳'];

function ask(message, yes, no) {
  return new Promise((resolve) => {
    const dialog = document.createElement('dialog');
    dialog.className = 'confirm';
    const text = document.createElement('p');
    text.textContent = message;
    const actions = document.createElement('div');
    actions.className = 'actions';
    const cancel = document.createElement('button');
    cancel.type = 'button';
    cancel.className = 'button quiet';
    cancel.textContent = no || 'Cancel';
    const confirm = document.createElement('button');
    confirm.type = 'button';
    confirm.className = 'button danger';
    confirm.textContent = yes || 'OK';
    actions.append(confirm, cancel);
    dialog.append(text, actions);
    document.body.append(dialog);
    const close = (answer) => { dialog.close(); dialog.remove(); resolve(answer); };
    cancel.addEventListener('click', () => close(false));
    confirm.addEventListener('click', () => close(true));
    dialog.addEventListener('cancel', (e) => { e.preventDefault(); close(false); });
    dialog.showModal();
    cancel.focus();
  });
}

// Switches tabs without loading the whole page again; the address still changes,
// so links and the back button keep working.
const SWAPPED = ['header.top', '.adminbar', 'main.roadmap'];
let shown = window.location.pathname + window.location.search;

async function swapTo(url, push) {
  let page;
  try {
    const r = await fetch(url, { headers: { Accept: 'text/html' } });
    if (!r.ok) throw new Error(r.status);
    page = new DOMParser().parseFromString(await r.text(), 'text/html');
  } catch {
    window.location.href = url;
    return;
  }
  put(page, { keep: false });
  if (push) history.pushState({ swapped: true }, '', url);
  shown = window.location.pathname + window.location.search;
  rememberOverview();
  document.querySelector('.tabs a[aria-current="page"]')?.focus({ preventScroll: true });
}

// Puts a page fetched in the background in place of this one. With keep, it's the same page
// after a change, so the folded and opened parts stay as they were, and so does the scrolling.
function put(page, { keep }) {
  const x = window.scrollX;
  const y = window.scrollY;
  const open = keep ? [...document.querySelectorAll('main.roadmap details')].map((d) => d.open) : null;
  for (const selector of SWAPPED) {
    const now = document.querySelector(selector);
    const next = page.querySelector(selector);
    if (now && next) {
      const node = document.adoptNode(next);
      now.replaceWith(node);
      setUp(node);
    }
  }
  document.title = page.title;
  if (keep) {
    const details = [...document.querySelectorAll('main.roadmap details')];
    if (details.length === open.length) details.forEach((d, i) => { d.open = open[i]; });
  }
  // Also on a tab switch: the browser's scroll anchoring would otherwise move the page down.
  window.scrollTo(x, y);
}

// Going back to a jump link on the same tab changes only the #part: nothing to swap then.
window.addEventListener('popstate', () => {
  if (window.location.pathname + window.location.search !== shown) swapTo(window.location.href, false);
});

document.addEventListener('click', (event) => {
  for (const menu of document.querySelectorAll('details.pick[open]')) if (!menu.contains(event.target)) menu.open = false;
});

rememberOverview();
setUp(document);

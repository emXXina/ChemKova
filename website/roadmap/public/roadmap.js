// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// The only thing kept in the browser: a random voter ID, made on the first vote.
const KEY = 'chemkova-voter';
const base = document.body.dataset.base;

function voterId(create) {
  let id = null;
  try { id = localStorage.getItem(KEY); } catch { /* storage blocked */ }
  if (!id && create) {
    id = crypto.randomUUID().replaceAll('-', '');
    try { localStorage.setItem(KEY, id); } catch { /* the vote still counts once */ }
  }
  return id;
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
      .then(({ comments }) => {
        for (const id of comments) {
          const name = item.querySelector(`#c${id} .who strong`);
          if (name) name.insertAdjacentHTML('afterend', `<span class="tag">${item.dataset.you}</span>`);
        }
      })
      .catch(() => {});
  }

  for (const link of root.querySelectorAll('.tabs a')) {
    link.addEventListener('click', (event) => {
      if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      swapTo(link.href, true);
    });
  }
}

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
    cancel.className = 'button secondary';
    cancel.textContent = no || 'Cancel';
    const confirm = document.createElement('button');
    confirm.type = 'button';
    confirm.className = 'button danger';
    confirm.textContent = yes || 'OK';
    actions.append(cancel, confirm);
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
  for (const selector of SWAPPED) {
    const now = document.querySelector(selector);
    const next = page.querySelector(selector);
    if (now && next) now.replaceWith(document.adoptNode(next));
  }
  document.title = page.title;
  if (push) history.pushState({ swapped: true }, '', url);
  shown = window.location.pathname + window.location.search;
  setUp(document.querySelector('main.roadmap'));
  document.querySelector('.tabs a[aria-current="page"]')?.focus({ preventScroll: true });
}

// Going back to a jump link on the same tab changes only the #part: nothing to swap then.
window.addEventListener('popstate', () => {
  if (window.location.pathname + window.location.search !== shown) swapTo(window.location.href, false);
});

setUp(document);

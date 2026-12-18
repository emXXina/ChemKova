// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// The hero's Download button downloads the file for the visitor's system, taken from that
// system's card under Get started. Without this script, or on a phone or tablet, it leads to
// the cards instead.

function system() {
  const agent = navigator.userAgent.toLowerCase();
  if (/android|iphone|ipad|ipod/.test(agent)) return null;
  const platform = (navigator.userAgentData?.platform || navigator.platform || '').toLowerCase();
  if (platform.includes('win')) return 'windows';
  // An iPad asks for the desktop site as a Mac, but has a touch screen.
  if (platform.includes('mac')) return navigator.maxTouchPoints > 1 ? null : 'macos';
  if (platform.includes('linux') || agent.includes('x11')) return 'linux';
  return null;
}

const button = document.getElementById('download');
const found = system();
const card = found && document.querySelector(`a[data-system="${found}"]`);
if (button && card) {
  button.href = card.href;
  button.textContent = button.dataset[found];
}

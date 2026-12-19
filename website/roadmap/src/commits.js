// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// Commits named in the owner's texts, for the preview shown when pointing at their links.

// As markdown.js links them: 7 to 40 lowercase hex characters, at least one digit and one letter.
export const COMMIT_HASH = /\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b/g;

// What `git log --format=%H%x09%cs%x09%s` prints, keyed by the first seven characters, as
// texts name commits by any prefix from seven on. dev.js reads its clone's commits this way.
export function parseCommits(text) {
  const commits = new Map();
  for (const line of String(text).split('\n')) {
    const [hash, date, ...subject] = line.replace(/\r$/, '').split('\t');
    if (!/^[0-9a-f]{40}$/.test(hash)) continue;
    const key = hash.slice(0, 7);
    commits.set(key, [...(commits.get(key) ?? []), { hash, date, subject: subject.join('\t') }]);
  }
  return commits;
}

export function findCommit(commits, prefix) {
  const found = (commits.get(prefix.slice(0, 7)) ?? []).filter((c) => c.hash.startsWith(prefix));
  return found.length === 1 ? found[0] : null;
}

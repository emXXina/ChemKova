// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import http from 'node:http';
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { openDatabase } from './src/db.js';
import { createApp } from './src/app.js';
import { flushOutbox } from './src/mail.js';
import { flushClosings, pollIssues } from './src/github.js';

const env = process.env;
if (!env.ROADMAP_SECRET || env.ROADMAP_SECRET.length < 32) {
  console.error('ROADMAP_SECRET must be set to a random string of at least 32 characters.');
  process.exit(1);
}

const dbPath = env.ROADMAP_DB || fileURLToPath(new URL('./data/roadmap.sqlite', import.meta.url));
mkdirSync(dirname(dbPath), { recursive: true });
const store = openDatabase(dbPath);

const config = {
  secret: env.ROADMAP_SECRET,
  publicUrl: (env.PUBLIC_URL || 'https://chemkova.com').replace(/\/$/, ''),
  secureCookies: env.INSECURE_COOKIES !== '1',
  githubClientId: env.GITHUB_CLIENT_ID,
  githubClientSecret: env.GITHUB_CLIENT_SECRET,
  adminGithubId: env.ADMIN_GITHUB_ID,
  smtpHost: env.SMTP_HOST || 'smtp.gmail.com',
  smtpPort: Number(env.SMTP_PORT || 465),
  smtpSecure: env.SMTP_PLAIN !== '1',
  smtpUser: env.SMTP_USER,
  smtpPass: env.SMTP_PASS,
  ownerEmail: env.OWNER_EMAIL || env.SMTP_USER,
  // A fine-grained token with Issues read and write on this repository alone.
  githubIssuesToken: env.GITHUB_ISSUES_TOKEN,
  githubRepo: env.GITHUB_REPO || 'emXXina/ChemKova',
  // Uploaded screenshots and .chemkova files, beside the database unless named.
  filesDir: env.ROADMAP_FILES || join(dirname(dbPath), 'files'),
};



let flushing = null;
function kickMail() {
  if (!flushing) {
    flushing = flushOutbox(store, config).catch((err) => console.error(err)).finally(() => { flushing = null; });
  }
}
setInterval(kickMail, 5 * 60 * 1000).unref();
kickMail();

// One run at a time: the closings that wait, then the issues opened since the last poll.
let syncing = null;
function kickGithub() {
  if (!syncing) {
    syncing = flushClosings(store, config).then(() => pollIssues(store, config))
      .catch((err) => console.error(err)).finally(() => { syncing = null; });
  }
}
setInterval(kickGithub, 5 * 60 * 1000).unref();
kickGithub();

const port = Number(env.PORT || 8710);
const host = env.HOST || '127.0.0.1';
http.createServer(createApp({ store, config, kickMail, kickGithub })).listen(port, host, () => {
  console.log(`ChemKova roadmap on http://${host}:${port}/roadmap`);
});

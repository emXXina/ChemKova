// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import http from 'node:http';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { openDatabase } from '../src/db.js';
import { createApp } from '../src/app.js';
import { sign, formToken } from '../src/guard.js';

export const SECRET = 'test-secret-test-secret-test-secret-1234';

export async function start({ fetchImpl, config = {}, commits } = {}) {
  const store = openDatabase(':memory:');
  const clock = { ms: Date.parse('2026-12-15T12:00:00Z') };
  const now = () => new Date(clock.ms);
  const filesDir = config.filesDir || mkdtempSync(join(tmpdir(), 'roadmap-files-'));
  const app = createApp({
    store, now, fetchImpl, commits,
    config: {
      secret: SECRET, publicUrl: 'https://chemkova.com', secureCookies: false,
      githubClientId: 'cid', githubClientSecret: 'csecret', adminGithubId: '42',
      ownerEmail: 'owner@example.com', githubIssuesToken: 'test-token', githubRepo: 'emXXina/ChemKova', ...config, filesDir,
    },
  });
  const server = http.createServer(app);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  // A failed assertion skips close(): the open server must not keep the tests from ending.
  server.unref();
  const base = `http://127.0.0.1:${server.address().port}`;
  const exp = clock.ms + 86400e3 * 30;
  const adminCookie = `ck_admin=${exp}.${sign(SECRET, `admin:${exp}`)}`;
  const req = (path, { method = 'GET', form, json, body, cookie, headers = {} } = {}) => fetch(base + path, {
    method,
    redirect: 'manual',
    headers: {
      ...(form ? { 'Content-Type': 'application/x-www-form-urlencoded' } : {}),
      ...(json ? { 'Content-Type': 'application/json' } : {}),
      ...(cookie ? { Cookie: cookie } : {}),
      ...headers,
    },
    body: form ? new URLSearchParams(form).toString() : json ? JSON.stringify(json) : body,
  });
  // A form token from a few seconds ago, as a person filling the form would send.
  const token = () => formToken(SECRET, clock.ms - 10000);
  return { store, clock, req, adminCookie, token, filesDir, close: () => new Promise((r) => { server.closeAllConnections(); server.close(r); }) };
}

export const VOTER_A = 'a'.repeat(32);
export const VOTER_B = 'b'.repeat(32);

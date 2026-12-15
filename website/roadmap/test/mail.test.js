// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { test } from 'node:test';
import assert from 'node:assert/strict';
import net from 'node:net';
import { openDatabase } from '../src/db.js';
import { flushOutbox } from '../src/mail.js';

// A tiny SMTP server that records what it's told and can refuse the login.
function fakeSmtp({ refuseAuth = false } = {}) {
  const received = [];
  const server = net.createServer((socket) => {
    let data = false;
    let message = '';
    socket.write('220 fake ESMTP\r\n');
    socket.on('data', (chunk) => {
      for (const line of chunk.toString().split('\r\n').filter((l, i, all) => i < all.length - 1 || l)) {
        if (data) {
          if (line === '.') { data = false; received.push(message); socket.write('250 queued\r\n'); } else message += `${line}\n`;
        } else if (line.startsWith('EHLO')) socket.write('250-fake\r\n250 AUTH PLAIN\r\n');
        else if (line.startsWith('AUTH')) socket.write(refuseAuth ? '535 5.7.8 Username and Password not accepted\r\n' : '235 ok\r\n');
        else if (line.startsWith('MAIL') || line.startsWith('RCPT')) socket.write('250 ok\r\n');
        else if (line === 'DATA') { data = true; message = ''; socket.write('354 go\r\n'); }
        else if (line === 'QUIT') socket.end('221 bye\r\n');
      }
    });
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve({ server, received, port: server.address().port })));
}

const config = (port) => ({ smtpHost: '127.0.0.1', smtpPort: port, smtpSecure: false, smtpUser: 'me@example.com', smtpPass: 'pw' });

test('queued mail is sent and marked', async () => {
  const smtp = await fakeSmtp();
  const store = openDatabase(':memory:');
  store.queueMail('owner@example.com', 'Neue Idee: Ä', 'Hallo\nWelt', '2026-12-15T12:00:00Z');
  await flushOutbox(store, config(smtp.port));
  assert.equal(store.unsentMail().length, 0);
  assert.equal(smtp.received.length, 1);
  assert.match(smtp.received[0], /Subject: =\?UTF-8\?B\?/);
  const body = smtp.received[0].split('\n\n')[1].replace(/\n/g, '');
  assert.equal(Buffer.from(body, 'base64').toString(), 'Hallo\r\nWelt');
  smtp.server.close();
});

test('a refused login keeps the mail queued and is reported', async () => {
  const smtp = await fakeSmtp({ refuseAuth: true });
  const store = openDatabase(':memory:');
  store.queueMail('owner@example.com', 'Hi', 'Text', '2026-12-15T12:00:00Z');
  await flushOutbox(store, config(smtp.port));
  assert.equal(store.unsentMail().length, 1);
  assert.match(store.getMeta('mail_error'), /Username and Password not accepted/);
  assert.doesNotMatch(store.getMeta('mail_error'), /AUTH PLAIN [A-Za-z0-9]/);
  smtp.server.close();
});

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import net from 'node:net';
import tls from 'node:tls';
import { randomUUID } from 'node:crypto';

function encodeHeader(text) {
  return /^[\x20-\x7e]*$/.test(text) ? text : `=?UTF-8?B?${Buffer.from(text).toString('base64')}?=`;
}

export function buildMessage({ from, to, subject, text, date = new Date() }) {
  const body = Buffer.from(text.replace(/\r?\n/g, '\r\n')).toString('base64').replace(/.{76}/g, '$&\r\n');
  const domain = from.split('@')[1] || 'localhost';
  return [
    `From: ChemKova <${from}>`,
    `To: ${to}`,
    `Subject: ${encodeHeader(subject)}`,
    `Date: ${date.toUTCString().replace('GMT', '+0000')}`,
    `Message-ID: <${randomUUID()}@${domain}>`,
    'MIME-Version: 1.0',
    'Content-Type: text/plain; charset=utf-8',
    'Content-Transfer-Encoding: base64',
    '',
    body,
  ].join('\r\n');
}

// A minimal SMTP client: implicit TLS (port 465) or plain for tests, AUTH PLAIN, one recipient.
export function sendMail({ host, port, secure = true, user, pass, from, to, subject, text, timeoutMs = 20000 }) {
  return new Promise((resolve, reject) => {
    const socket = secure ? tls.connect({ host, port, servername: host }) : net.connect({ host, port });
    let buffer = '';
    let waiting = null;
    const lines = [];
    const fail = (err) => { socket.destroy(); reject(err); };
    socket.setTimeout(timeoutMs, () => fail(new Error(`SMTP timeout talking to ${host}`)));
    socket.on('error', fail);
    socket.on('data', (chunk) => {
      buffer += chunk.toString('utf8');
      let at;
      while ((at = buffer.indexOf('\n')) >= 0) {
        const line = buffer.slice(0, at).replace(/\r$/, '');
        buffer = buffer.slice(at + 1);
        lines.push(line);
        if (/^\d{3} /.test(line) && waiting) {
          const reply = lines.splice(0);
          const w = waiting;
          waiting = null;
          w(reply);
        }
      }
    });
    const reply = () => new Promise((r) => { waiting = r; });
    const step = async (command, expect) => {
      if (command !== null) socket.write(`${command}\r\n`);
      const got = await reply();
      const code = got[got.length - 1].slice(0, 3);
      if (!expect.includes(code)) {
        const shown = command && command.startsWith('AUTH') ? 'AUTH' : command;
        throw new Error(`SMTP ${shown ?? 'greeting'}: ${got.join(' ')}`);
      }
      return got;
    };
    (async () => {
      await step(null, ['220']);
      await step(`EHLO ${from.split('@')[1] || 'localhost'}`, ['250']);
      await step(`AUTH PLAIN ${Buffer.from(`\0${user}\0${pass}`).toString('base64')}`, ['235']);
      await step(`MAIL FROM:<${from}>`, ['250']);
      await step(`RCPT TO:<${to}>`, ['250', '251']);
      await step('DATA', ['354']);
      const message = buildMessage({ from, to, subject, text }).replace(/^\./gm, '..');
      await step(`${message}\r\n.`, ['250']);
      socket.write('QUIT\r\n');
      socket.end();
      resolve();
    })().catch(fail);
  });
}

// Sends what's queued; a failure leaves the mail queued and is shown on the status line.
export async function flushOutbox(store, config, now = () => new Date().toISOString()) {
  if (!config.smtpUser || !config.smtpPass) return;
  for (const mail of store.unsentMail()) {
    try {
      await sendMail({
        host: config.smtpHost, port: config.smtpPort, secure: config.smtpSecure,
        user: config.smtpUser, pass: config.smtpPass, from: config.smtpUser,
        to: mail.to_addr, subject: mail.subject, text: mail.body,
      });
      store.markMail(mail.id, null, now());
      store.setMeta('mail_ok', now());
      store.setMeta('mail_error', '');
    } catch (err) {
      store.markMail(mail.id, err.message, now());
      store.setMeta('mail_error', `${now()} ${err.message}`);
      return;
    }
  }
}

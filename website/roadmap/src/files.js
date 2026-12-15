// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { randomBytes } from 'node:crypto';
import { mkdirSync, unlinkSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

export const MAX_FILE_BYTES = 2 * 1024 * 1024;
export const MAX_FILES = 3;
// Enough for three files and the form around them.
export const MAX_UPLOAD_BYTES = MAX_FILES * MAX_FILE_BYTES + 256 * 1024;

const PNG = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

// What a file is, judged by its content and not only its name. Anything else is refused.
export function classify(file) {
  const d = file.data;
  if (d.length > MAX_FILE_BYTES) return null;
  if (d.subarray(0, 8).equals(PNG)) return { kind: 'image', mime: 'image/png', ext: 'png' };
  if (d[0] === 0xff && d[1] === 0xd8 && d[2] === 0xff) return { kind: 'image', mime: 'image/jpeg', ext: 'jpg' };
  if (/\.chemkova$/i.test(file.filename)) {
    try {
      const json = JSON.parse(d.toString('utf8'));
      if (json && typeof json === 'object' && !Array.isArray(json)) {
        return { kind: 'chemkova', mime: 'application/json', ext: 'chemkova' };
      }
    } catch { /* not a drawing */ }
  }
  return null;
}

// The files of a form, checked: null when one of them isn't allowed.
export function checkFiles(files) {
  if (files.length > MAX_FILES) return null;
  const checked = files.map((f) => ({ ...f, type: classify(f) }));
  return checked.every((f) => f.type) ? checked : null;
}

export function safeName(name) {
  const base = String(name).split(/[\\/]/).pop().replace(/[^\p{L}\p{N} ._()-]/gu, '_').slice(0, 100);
  return base || 'file';
}

export function storeFile(dir, data, ext) {
  mkdirSync(dir, { recursive: true });
  const file = `${randomBytes(16).toString('hex')}.${ext}`;
  writeFileSync(join(dir, file), data);
  return file;
}

export function removeFiles(dir, files) {
  for (const f of files) {
    try { unlinkSync(join(dir, f)); } catch { /* already gone */ }
  }
}

// A multipart/form-data body, as forms with a file field send it.
export function parseMultipart(buffer, boundary) {
  const fields = {};
  const files = [];
  const delimiter = Buffer.from(`--${boundary}`);
  let at = buffer.indexOf(delimiter);
  while (at !== -1) {
    at += delimiter.length;
    if (buffer.subarray(at, at + 2).toString() === '--') break;
    at += 2;
    const headEnd = buffer.indexOf('\r\n\r\n', at);
    if (headEnd === -1) break;
    const head = buffer.subarray(at, headEnd).toString('utf8');
    const next = buffer.indexOf(delimiter, headEnd + 4);
    if (next === -1) break;
    const data = buffer.subarray(headEnd + 4, next - 2);
    const name = /name="([^"]*)"/i.exec(head)?.[1];
    const filename = /filename="([^"]*)"/i.exec(head)?.[1];
    if (filename !== undefined) {
      if (filename && data.length) files.push({ field: name, filename, data });
    } else if (name) {
      fields[name] = data.toString('utf8');
    }
    at = next;
  }
  return { fields, files };
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import { createHmac, timingSafeEqual } from 'node:crypto';

// Spam rarely comes without a link, and real reports seldom need one.
export const LINK = /(https?:\/\/|www\.)|\b[a-z0-9-]+\.(com|net|org|info|biz|xyz|top|io|ru|cn|shop|online|site)\b/i;

export const MIN_FORM_MS = 3000;
export const RATE_WINDOW_MS = 10 * 60 * 1000;
export const RATE_LIMIT = 3;

export function sign(secret, value) {
  return createHmac('sha256', secret).update(value).digest('base64url');
}

export function verify(secret, value, signature) {
  const expected = Buffer.from(sign(secret, value));
  const given = Buffer.from(String(signature || ''));
  return expected.length === given.length && timingSafeEqual(expected, given);
}

export function formToken(secret, nowMs) {
  return `${nowMs}.${sign(secret, `form:${nowMs}`)}`;
}

function formAge(secret, token, nowMs) {
  const [ms, sig] = String(token || '').split('.');
  if (!ms || !verify(secret, `form:${ms}`, sig)) return null;
  return nowMs - Number(ms);
}

// Why a submission or comment is held back, as reason codes; none means it shows at once.
export function holdReasons({ secret, text, honeypot, token, nowMs, recent }) {
  const reasons = [];
  if (LINK.test(text)) reasons.push('link');
  if (honeypot) reasons.push('honeypot');
  const age = formAge(secret, token, nowMs);
  if (age === null) reasons.push('token');
  else if (age < MIN_FORM_MS) reasons.push('fast');
  if (recent >= RATE_LIMIT) reasons.push('rate');
  return reasons;
}

const BURST_WINDOW_MS = 10 * 60 * 1000;
const BURST_LIMIT = 8;
const FRESH_MS = 60 * 1000;
const FRESH_LIMIT = 5;

function isFresh(v) {
  return Date.parse(v.created_at) - Date.parse(v.first_seen) < FRESH_MS;
}

// What makes an item's votes look suspicious, for the admin view.
export function suspicion(votes) {
  let burst = 0;
  for (let i = 0, j = 0; j < votes.length; j++) {
    while (Date.parse(votes[j].created_at) - Date.parse(votes[i].created_at) > BURST_WINDOW_MS) i++;
    burst = Math.max(burst, j - i + 1);
  }
  const fresh = votes.filter(isFresh);
  const reasons = [];
  if (burst >= BURST_LIMIT) reasons.push({ code: 'burst', count: burst });
  if (fresh.length >= FRESH_LIMIT && fresh.length * 2 >= votes.length) {
    reasons.push({ code: 'fresh', count: fresh.length });
  }
  return { reasons, fresh: fresh.map((v) => v.voter) };
}

export const VOTER = /^[A-Za-z0-9_-]{16,64}$/;

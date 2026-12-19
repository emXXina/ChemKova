// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// Runs the roadmap on this computer with example items, beside the website's
// own pages, for trying it out: node dev.js, then http://localhost:8710/roadmap
// (PORT sets another port).
// /dev-admin signs in as the owner without GitHub. Never run this on the server.
// npm run dev restarts it whenever a file changes; what you enter is kept in
// data/dev.sqlite, so delete that file to start again from the examples.

import http from 'node:http';
import { mkdirSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { dirname, extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { openDatabase } from './src/db.js';
import { createApp } from './src/app.js';
import { storeFile } from './src/files.js';
import { sign } from './src/guard.js';
import { parseCommits } from './src/commits.js';
import { execFileSync } from 'node:child_process';

const secret = 'development-only-secret-development-only';
const port = Number(process.env.PORT) || 8710;
const site = fileURLToPath(new URL('../public/', import.meta.url));
const dbFile = process.env.ROADMAP_DB || fileURLToPath(new URL('./data/dev.sqlite', import.meta.url));
mkdirSync(dirname(dbFile), { recursive: true });
const store = openDatabase(dbFile);
const filesDir = join(dirname(dbFile), 'files');
const t = (minutesAgo) => new Date(Date.now() - minutesAgo * 60e3).toISOString();

if (!store.allItems().items.length) {
  store.addMilestone('1.1.0');
  store.addMilestone('1.2.0');
  const [m11, m12] = store.milestones().map((m) => m.id);
  const office = store.createItem({ title: 'Office add-in', type: 'epic', source: 'own', body: 'Edit structures in Word, PowerPoint and LibreOffice by double-clicking them.' }, t(9000));
  const add = (fields, votes = 0, ago = 5000) => {
    const id = store.createItem(fields, t(ago));
    for (let i = 0; i < votes; i++) store.vote(id, `example${String(id).padStart(4, '0')}${String(i).padStart(8, '0')}`, true, t(ago - i));
    return id;
  };
  const word = add({ title: 'Edit structures in Word', status: 'progress', milestone_id: m11, parent_id: office, submitter: 'exampleauthor000000000000000001',
    body: 'hi, I write all my lab reports in Word and this is driving me crazy...\n\nwould be great if I could double-click a structure in Word and change it in ChemKova, like with ChemDraw. right now I paste a picture and when I find a mistake I have to draw the whole thing again!!\n\nWhat I do now:\n- keep the .chemkova file next to the report\n- change it, export again\n- delete the old picture in Word and paste the new one, then fix the size\n\nwe\'re 12 people in our group and everyone has this problem' }, 37, 8000);
  store.addComment({ item_id: word, body: 'Same here. Our lab writes every protocol in Word, so this would save us a lot of time.', voter: 'exampleother0000000000000000001' }, t(7000));
  store.addComment({ item_id: word, body: 'It would also be fine if it only worked for drawings that were copied from ChemKova in the first place.', voter: 'exampleauthor000000000000000001' }, t(6000));
  store.addEvent(word, { status: 'progress', milestone: '1.1.0' }, t(5000));
  store.addComment({ item_id: word, body: 'I\'ve started on it. It will work as an add-in for Word, and later PowerPoint and LibreOffice. Structures you paste from ChemKova will be editable with a double-click.', by_owner: 1 }, t(4990));
  store.addComment({ item_id: word, body: 'Will it keep the size of the structure the same when I edit it?', voter: 'exampleother0000000000000000002' }, t(3000));
  const dup = add({ title: 'ChemDraw-like OLE objects', submitter: 'exampleother0000000000000000003',
    body: 'Please make structures in Word documents editable, like ChemDraw objects. Our theses are full of them.' }, 6, 2500);
  store.merge(dup, word, t(2000));
  add({ title: 'Edit structures in PowerPoint', status: 'planned', milestone_id: m11, parent_id: office }, 31);
  add({ title: 'Pasting from another editor loses charges', type: 'bug', status: 'planned', milestone_id: m11, body: '## What I did\nPasted a structure copied from another editor.\n\n## What happened instead\nThe charges were gone.\n\n## ChemKova version and system\n1.0.0 on Windows 11' }, 3);
  add({ title: 'Name to structure lookup', status: 'planned', milestone_id: m12, body: 'What I want to do:\nType “aspirin” and get the structure.' }, 42);
  add({ title: 'LibreOffice add-in', status: 'planned', parent_id: office }, 12);
  add({ title: 'Dark canvas option', type: 'improvement', status: 'considering' }, 5);
  add({ title: 'Export and import settings and library', status: 'new' }, 1, 30);
  add({ title: 'Arrows snap to the wrong atom when zoomed out', type: 'bug', status: 'new', body: '## ChemKova version and system\n1.0.0 on Linux' }, 2, 60);
  store.addMilestone('1.0.0');
  store.addMilestone('1.0.1');
  const m100 = store.milestones().find((m) => m.version === '1.0.0').id;
  const m101 = store.milestones().find((m) => m.version === '1.0.1').id;
  add({ title: 'Fishhook arrows', status: 'planned', milestone_id: m100 }, 8);
  add({ title: 'Frames to lay out pages', status: 'planned', milestone_id: m100 }, 4);
  add({ title: 'Isotopes in labels', type: 'improvement', status: 'planned', milestone_id: m101 }, 2);
  add({ title: 'Crash when undoing a merge', type: 'bug', status: 'planned', milestone_id: m101 }, 1);
  store.closeMilestone(m100, t(8000));
  store.closeMilestone(m101, t(10));
  add({ title: 'Built-in chat with other chemists', status: 'declined', declined_reason: 'ChemKova is meant for drawing; there are good chat tools already.' }, 2);
  add({ title: 'Release 1.1.0', type: 'task', status: 'planned', milestone_id: m11, hidden: 1, source: 'own' });
  add({ title: 'Buy cheap pills', status: 'new', hidden: 1, hold_reason: 'link,fast' }, 0, 10);
  // As an issue's picture comes in from GitHub: in the text, hidden until the owner shows it.
  const issue = add({ title: 'Ring templates are missing cyclobutane', type: 'bug', source: 'github', github_issue: 7,
    body: 'The Templates panel has rings from three to eight atoms, but no four-membered one:\n[image: templates.png]\nCould you add it?' }, 1, 120);
  const shot = await readFile(join(site, 'assets', 'hero.png'));
  store.addAttachment({ item_id: issue, kind: 'image', name: 'templates.png', mime: 'image/png', size: shot.length, file: storeFile(filesDir, shot, 'png') }, t(120));
}

// The commits for link previews come straight from this clone.
let commits = new Map();
try {
  commits = parseCommits(execFileSync('git', ['log', '--format=%H%x09%cs%x09%s'], { cwd: fileURLToPath(new URL('.', import.meta.url)), encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 }));
} catch {
  console.log('No git here, so commit links have no previews.');
}

const app = createApp({
  store,
  commits,
  config: {
    secret, publicUrl: `http://localhost:${port}`, secureCookies: false, ownerEmail: 'owner@example.com', lookUpCommits: false,
    filesDir,
  },
});

const types = { '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.mp4': 'video/mp4', '.json': 'application/json' };

// On both localhost addresses: Windows tries IPv6 (::1) first and waits about 0.2 s for each
// connection before it falls back to 127.0.0.1, which made every page feel slow.
const handler = async (req, res) => {
  const path = new URL(req.url, 'http://localhost').pathname;
  if (/^\/(de\/)?roadmap(\/|$)/.test(path)) return app(req, res);
  if (/^\/dev-admin\W*$/.test(path)) {
    const exp = Date.now() + 86400e3;
    res.writeHead(303, { Location: '/roadmap', 'Set-Cookie': `ck_admin=${exp}.${sign(secret, `admin:${exp}`)}; Path=/; HttpOnly` });
    return res.end();
  }
  const file = normalize(join(site, path.endsWith('/') ? `${path}index.html` : path));
  if (!file.startsWith(site)) { res.writeHead(404); return res.end(); }
  try {
    const body = await readFile(file);
    res.writeHead(200, { 'Content-Type': types[extname(file)] || 'application/octet-stream' });
    res.end(body);
  } catch {
    res.writeHead(404);
    res.end('Not found');
  }
};
http.createServer(handler).listen(port, '127.0.0.1', () => console.log(`http://localhost:${port}/roadmap (sign in: http://localhost:${port}/dev-admin)`));
http.createServer(handler).listen(port, '::1').on('error', () => {});

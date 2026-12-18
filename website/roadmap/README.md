<!-- SPDX-FileCopyrightText: 2026 M. Pauline Peters -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Roadmap & Ideas

The server behind chemkova.com/roadmap and chemkova.com/de/roadmap: ideas and bug reports without an account, anonymous voting, comments, and the owner's planning by milestone. The decisions behind it are in the project's "ChemKova ticketing system" doc.

It needs Node.js 22.13 or newer and nothing else: the database is Node's built-in SQLite, and there are no packages to install.

## On this computer

- `npm run dev` starts it at <http://localhost:8710/roadmap> with example items, beside the website's own pages. <http://localhost:8710/dev-admin> signs in as the owner without GitHub. It restarts by itself whenever a file in `src/`, `public/` or `dev.js` changes, so reloading the page shows the change. What you enter is kept in `data/dev.sqlite`; delete that file to start again from the examples.
- `npm test` runs the tests.

## On the server

1. Install Node.js 22.13 or newer for it alone in `/opt/node-24`, the official build unpacked there, so other sites on the server keep the Node.js they have; the service file starts `/opt/node-24/bin/node`.
2. Copy this folder to `/opt/chemkova-roadmap`, without `data/` and `node_modules/`.
3. Create a GitHub OAuth App at github.com/settings/developers, with the homepage `https://chemkova.com/roadmap` and the callback URL `https://chemkova.com/roadmap/admin/callback`.
4. In the ChemKova Gmail account, make an app password (myaccount.google.com/apppasswords).
5. Copy `deploy/chemkova-roadmap.env.example` to `/etc/chemkova-roadmap.env`, fill it in, and `chmod 600` it.
6. Copy `deploy/chemkova-roadmap.service` to `/etc/systemd/system/`, then `systemctl daemon-reload` and `systemctl enable --now chemkova-roadmap`. `journalctl -u chemkova-roadmap` shows its log.
7. Add `deploy/apache-roadmap.conf` to chemkova.com's `<VirtualHost *:443>`, run `a2enmod proxy proxy_http`, and reload Apache.
8. Open chemkova.com/roadmap/admin and sign in with GitHub. The bar at the top says whether everything works; Milestones → Send test email checks the alerts.

The database is `/var/lib/chemkova-roadmap/roadmap.sqlite`, and uploaded files are in `/var/lib/chemkova-roadmap/files/` (`ROADMAP_FILES` can name another folder). To back up both while it runs: `sqlite3 /var/lib/chemkova-roadmap/roadmap.sqlite ".backup /root/roadmap-backup.sqlite"` and copy the `files` folder.

To update, run `~/ChemKova/website/update_server.sh` on the server: it pulls the repository, copies this folder to `/opt/chemkova-roadmap` (leaving out `data/` and `node_modules/`), installs a changed service file, restarts the service and checks that it answers. The database and uploads in `/var/lib/chemkova-roadmap` stay as they are.

## What it does so far

- Roadmap by milestone (the first open one is Next, then later versions, then Later), Ideas (every open feature and improvement, planned or not) and Bugs by votes, Done by version with its release month, and search.
- Ideas and bug reports with a pre-filled template. A submission or comment is held back, and hidden until the owner shows it, when it holds a link, fills the hidden field, is sent within 3 seconds or without a valid form, or comes from a browser that sent 3 or more in 10 minutes.
- Votes need no account: a random ID kept in the browser's localStorage, made on the first vote. Features, improvements and bugs can be voted for. A project (a bigger goal that groups items, `epic` in the code) shows the sum of its items' votes, with a progress bar for how many of them are done, and isn't voted for itself. Tasks have no votes.
- The owner signs in with GitHub (only `ADMIN_GITHUB_ID` gets in) and sees the same pages with controls: New item (any type; a task stays hidden, as your own work), edit every field, private notes, hide and show, merge duplicates picked by title (votes counted once, both texts kept), move items up and down, replies marked as hers, held and hidden items under Hidden, suspicious votes flagged with a reason and removable, and milestones that, when closed after a confirmation, mark their items Done and draft the changelog, with a Copy button. "Show public view" shows the page as everyone sees it.
- Screenshots (PNG, JPG) and `.chemkova` files can be attached to ideas, bug reports and comments: up to 3 files of 2 MB, checked by their content, not their name. A picture pasted into the text (copied in ChemKova, for example) stands there as `[image: its name]` and is shown in that place. Pictures stay hidden until the owner shows them, and the Hidden tab lists those waiting; `.chemkova` files only ever reach her, as a download. PDFs aren't taken, on purpose.
- The owner can delete items (with their comments, files and merged items, after a confirmation page), comments and files, and a merged item keeps its own text, which shows in the timeline of the item it was merged into.
- Email alerts to the owner for new ideas, bugs and comments, queued when sending fails and sent once it works again. The status line at the top says what's wrong.
- An item's page is one column, the same on a phone: the vote beside the title, the status as a badge and the other details under it, then a timeline. Its first entry is the text the item was sent with, as typed, marked by an icon for its type (Idea, Improvement, Bug report, Task, Project), then come the comments, the owner's changes of status and milestone ("Pauline planned it for 1.1.0 and set it to In progress") and the items merged into it, each with its title, its author and its own text and pictures, in the order they happened. The person who sent it is Person A with an Author tag, the others B, C, …, and the owner's replies carry a Developer tag. The item's number shows only in the address and the owner's Edit panel.
- `?embed=1` leaves out the site's header and footer, for a panel in the app.

Not yet: the GitHub import and sync, watching an item by email, the in-app panel, the alerts GitHub App, and moving ROADMAP.md in.

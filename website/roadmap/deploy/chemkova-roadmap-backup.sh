#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

# Backs up the roadmap's database and uploads into /var/backups/chemkova-roadmap/<date>/ and
# keeps 14 days of them. update_server.sh installs it as /usr/local/sbin/chemkova-roadmap-backup,
# which chemkova-roadmap-backup.timer runs every night as root.

set -euo pipefail

src=/var/lib/chemkova-roadmap
dest=/var/backups/chemkova-roadmap
day=$(date +%F)

# They hold hidden submissions, voter IDs and uploads only the owner may see, so only root reads them.
install -d -m 700 "$dest"
mkdir -p "$dest/$day"
# .backup takes a consistent copy while the server keeps running; a plain cp could catch it mid-write.
sqlite3 "$src/roadmap.sqlite" ".backup '$dest/$day/roadmap.sqlite'"
sqlite3 "$dest/$day/roadmap.sqlite" "PRAGMA integrity_check" | grep -qx ok
if [ -d "$src/files" ]; then
  rsync -a --delete "$src/files/" "$dest/$day/files/"
fi

find "$dest" -mindepth 1 -maxdepth 1 -type d -mtime +13 -exec rm -rf {} +

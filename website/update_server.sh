#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

# Brings chemkova.com up to date, on the server: pulls the repository, whose website/public
# Apache serves as it is, copies the roadmap server to /opt/chemkova-roadmap and restarts it,
# and installs the roadmap's nightly backup. Its database and uploads stay in
# /var/lib/chemkova-roadmap, untouched.
#
#   ~/ChemKova/website/update_server.sh
#
# Says what it does, then asks for the sudo password, which the copy and the restart need.

set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
target=/opt/chemkova-roadmap
service=chemkova-roadmap
unit=/etc/systemd/system/$service.service
backup=$service-backup
units=/etc/systemd/system

cat <<INFO
This brings chemkova.com up to date:
  1. pulls $repo, which updates the website itself,
  2. copies the roadmap server to $target,
  3. installs its service file again if it changed,
  4. installs the nightly backup's script and timer again if they changed,
  5. restarts the roadmap and checks that it answers.
Its database and uploads in /var/lib/$service stay as they are.
Copying into $target and restarting need your sudo password.

INFO
sudo -v

echo "Pulling $repo"
git -C "$repo" pull --ff-only

echo "Copying the roadmap to $target"
sudo mkdir -p "$target"
sudo rsync -a --delete --exclude data/ --exclude node_modules/ "$repo/website/roadmap/" "$target/"

# A changed unit file only counts once systemd has read it again.
reload=
if ! sudo cmp -s "$target/deploy/$service.service" "$unit"; then
  echo "Installing the changed service file"
  sudo cp "$target/deploy/$service.service" "$unit"
  reload=1
fi

if ! sudo cmp -s "$target/deploy/$backup.sh" "/usr/local/sbin/$backup"; then
  echo "Installing the changed backup script"
  sudo install -m 700 "$target/deploy/$backup.sh" "/usr/local/sbin/$backup"
fi
for kind in service timer; do
  if ! sudo cmp -s "$target/deploy/$backup.$kind" "$units/$backup.$kind"; then
    echo "Installing the changed $backup.$kind"
    sudo cp "$target/deploy/$backup.$kind" "$units/$backup.$kind"
    reload=1
  fi
done

if [ -n "$reload" ]; then
  sudo systemctl daemon-reload
fi
sudo systemctl enable --quiet --now "$backup.timer"

echo "Restarting $service"
sudo systemctl restart "$service"

# The server takes a moment to open its port.
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if title=$(curl -fs http://127.0.0.1:8710/roadmap | grep -o '<title>[^<]*'); then
    echo "Running: ${title#<title>}"
    # The download buttons need Apache to forward them.
    file=$(grep -o 'https://chemkova.com/download/[^"]*' "$repo/website/public/index.html" | head -n 1)
    if ! curl -s -o /dev/null -w '%{redirect_url}' "$file" | grep -q '^https://github.com/'; then
      echo "The download buttons lead nowhere: put website/apache-downloads.conf into" >&2
      echo "chemkova.com's <VirtualHost *:443> and run sudo systemctl reload apache2." >&2
      exit 1
    fi
    exit 0
  fi
  sleep 1
done
echo "The roadmap doesn't answer. Its log: journalctl -u $service -n 50" >&2
exit 1

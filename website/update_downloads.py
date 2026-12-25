# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

"""Points the download buttons and the version line of the home pages and of update.html, where
the bell in ChemKova leads, at the latest release.

The home pages' buttons lead to chemkova.com/download/ and update.html's to chemkova.com/update/,
which the server forwards to the release's files on GitHub (apache-downloads.conf), so the stats
page can count the clicks, new downloads and updates apart.

The version comes from public/notices.json, where tool/release.dart puts it. Run this after a
release, before the website goes to the server:

    python website/update_downloads.py
"""

import json
import re
import sys
from pathlib import Path

PUBLIC = Path(__file__).resolve().parent / 'public'
PAGES = [
    PUBLIC / 'index.html', PUBLIC / 'de' / 'index.html',
    PUBLIC / 'update.html', PUBLIC / 'de' / 'update.html',
]

DOWNLOAD = re.compile(
    r'https://chemkova\.com/(download|update)/chemkova-[0-9][^"]*?-'
    r'(windows-x64\.zip|macos-universal\.zip|linux-x64\.tar\.gz)')
VERSION = re.compile(r'<span class="version">[^<]*</span>')


def update(html, version):
    """Gives back the page with every download link and the version line set to version."""
    html, links = DOWNLOAD.subn(
        lambda m: f'https://chemkova.com/{m[1]}/chemkova-{version}-{m[2]}',
        html)
    html, lines = VERSION.subn(f'<span class="version">Version {version}</span>', html)
    if links != 3 or lines != 1:
        raise ValueError(f'expected 3 download links and 1 version line, found {links} and {lines}')
    return html


def main():
    version = json.loads((PUBLIC / 'notices.json').read_text(encoding='utf-8'))['latestVersion']
    for page in PAGES:
        page.write_text(update(page.read_text(encoding='utf-8'), version), encoding='utf-8')
        print(f'{page.relative_to(PUBLIC.parent)}: {version}')


if __name__ == '__main__':
    sys.exit(main())

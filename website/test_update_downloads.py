# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

import re
import unittest
from pathlib import Path

from update_downloads import DOWNLOAD, PAGES, update


class UpdateDownloadsTest(unittest.TestCase):
    def test_every_link_and_the_version_line_follow_the_release(self):
        for page in PAGES:
            html = update(page.read_text(encoding='utf-8'), '1.1.0')
            kind = 'update' if page.name == 'update.html' else 'download'
            self.assertIn(f'chemkova.com/{kind}/chemkova-1.1.0-windows-x64.zip', html)
            self.assertIn(f'chemkova.com/{kind}/chemkova-1.1.0-macos-universal.zip', html)
            self.assertIn(f'chemkova.com/{kind}/chemkova-1.1.0-linux-x64.tar.gz', html)
            other = 'download' if kind == 'update' else 'update'
            self.assertNotIn(f'chemkova.com/{other}/', html)
            self.assertIn('<span class="version">Version 1.1.0</span>', html)
            self.assertNotIn('1.0.2', html.split('<footer>')[0].split('<main>')[1])

    def test_the_server_forwards_every_link_to_its_file_on_github(self):
        conf = (Path(__file__).parent / 'apache-downloads.conf').read_text(encoding='utf-8')
        pattern, target = re.search(r'^RedirectMatch 302 "(.+)" "(.+)"$', conf, re.M).groups()
        for page in PAGES:
            links = [m[0] for m in DOWNLOAD.finditer(page.read_text(encoding='utf-8'))]
            self.assertEqual(len(links), 3)
            for link in links:
                path = link[len('https://chemkova.com'):]
                name = path.rsplit('/', 1)[1]
                version = name.split('-')[1]
                self.assertEqual(
                    re.sub(pattern, re.sub(r'\$(\d)', r'\\\1', target), path),
                    f'https://github.com/emXXina/ChemKova/releases/download/v{version}/{name}')

    def test_a_page_without_its_links_is_refused(self):
        with self.assertRaises(ValueError):
            update('<p>No links</p>', '1.1.0')


if __name__ == '__main__':
    unittest.main()

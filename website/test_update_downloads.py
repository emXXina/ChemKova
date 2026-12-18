# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

import unittest

from update_downloads import PAGES, update


class UpdateDownloadsTest(unittest.TestCase):
    def test_every_link_and_the_version_line_follow_the_release(self):
        for page in PAGES:
            html = update(page.read_text(encoding='utf-8'), '1.1.0')
            self.assertIn('releases/download/v1.1.0/chemkova-1.1.0-windows-x64.zip', html)
            self.assertIn('releases/download/v1.1.0/chemkova-1.1.0-macos-universal.zip', html)
            self.assertIn('releases/download/v1.1.0/chemkova-1.1.0-linux-x64.tar.gz', html)
            self.assertIn('<span class="version">Version 1.1.0</span>', html)
            self.assertNotIn('1.0.2', html.split('<footer>')[0].split('<main>')[1])

    def test_a_page_without_its_links_is_refused(self):
        with self.assertRaises(ValueError):
            update('<p>No links</p>', '1.1.0')


if __name__ == '__main__':
    unittest.main()

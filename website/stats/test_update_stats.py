# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

# Run with: python -m unittest discover website/stats

import datetime
import unittest

import update_stats

_FIREFOX = 'Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0'


def _line(address, day, target, agent, referrer='-', status=200, host=''):
    return (
        f'{host}{address} - - [{day}/Dec/2026:10:00:00 +0100] '
        f'"GET {target} HTTP/1.1" {status} 512 "{referrer}" "{agent}"\n'
    )


class CountLogs(unittest.TestCase):
    def test_counts_every_request_of_a_copy_by_version_and_platform(self):
        days = update_stats.count_logs([
            _line('1.1.1.1', 12, '/notices.json', 'ChemKova/1.1.0 (Windows)'),
            _line('1.1.1.1', 12, '/notices.json', 'ChemKova/1.1.0 (Windows)'),
            _line('1.1.1.1', 12, '/notices.json', 'ChemKova/1.1.0 (Linux)'),
            _line('2.2.2.2', 12, '/notices.json', 'Dart/3.12 (dart:io)'),
            # The developer's own build, counted apart.
            _line('1.1.1.1', 12, '/notices.json',
                  'ChemKova/1.1.0-dev (Windows)'),
            _line('3.3.3.3', 12, '/notices.json', 'curl/8.5.0'),
            _line('4.4.4.4', 12, '/notices.json', 'ChemKova/1.1.0 (Windows)',
                  status=404),
            _line('5.5.5.5', 13, '/notices.json', 'ChemKova/1.1.0 (<b>)'),
        ])
        self.assertEqual(days['2026-12-12'], {
            'desktop': 4,
            'dev': 1,
            'versions': {'1.0.0/1.0.1': 1, '1.1.0': 3, '1.1.0-dev': 1},
            'platforms': {'Linux': 1, 'Windows': 2, 'unknown': 1},
            'visits': 0,
            'clicks': {},
            'updates': {},
        })
        self.assertEqual(days['2026-12-13']['platforms'], {'other': 1})

    def test_counts_browsers_that_load_the_style_sheet(self):
        days = update_stats.count_logs([
            _line('1.1.1.1', 12, '/', _FIREFOX),
            _line('1.1.1.1', 12, '/style.css', _FIREFOX,
                  referrer='https://chemkova.com/'),
            _line('1.1.1.1', 12, '/style.css?v=2', _FIREFOX, status=304),
            _line('2.2.2.2', 12, '/style.css',
                  'Mozilla/5.0 (compatible; Googlebot/2.1; '
                  '+http://www.google.com/bot.html)'),
            _line('3.3.3.3', 12, '/style.css', _FIREFOX,
                  referrer='https://chemkova.com/stats/'),
            _line('4.4.4.4', 12, '/style.css', _FIREFOX,
                  host='chemkova.com:443 '),
        ])
        self.assertEqual(days['2026-12-12']['visits'], 2)

    def test_counts_a_phone_changing_its_ipv6_address_once(self):
        days = update_stats.count_logs([
            _line('2a02:8109:1:2:aaaa:bbbb:cccc:dddd', 12, '/style.css',
                  _FIREFOX),
            _line('2a02:8109:1:2:1111:2222:3333:4444', 12, '/style.css',
                  _FIREFOX),
            _line('2a02:8109:1:3:1111:2222:3333:4444', 12, '/style.css',
                  _FIREFOX),
        ])
        self.assertEqual(days['2026-12-12']['visits'], 2)

    def test_counts_clicks_on_the_download_buttons_without_crawlers(self):
        windows = '/download/chemkova-1.0.3-windows-x64.zip'
        linux = '/download/chemkova-1.0.3-linux-x64.tar.gz'
        page = 'https://chemkova.com/de/index.html'
        days = update_stats.count_logs([
            _line('1.1.1.1', 12, windows, _FIREFOX, page, status=302),
            # Cancelled and tried again.
            _line('1.1.1.1', 12, windows, _FIREFOX, page, status=302),
            _line('1.1.1.1', 12, linux, _FIREFOX, page, status=302),
            _line('2.2.2.2', 12, windows, _FIREFOX, page, status=302),
            # A crawler, one passing for a browser, and a missing rule.
            _line('3.3.3.3', 12, windows, 'Googlebot/2.1', page, status=302),
            _line('4.4.4.4', 12, windows, _FIREFOX, status=302),
            _line('5.5.5.5', 12, windows, _FIREFOX, page, status=404),
            _line('6.6.6.6', 12, '/style.css', _FIREFOX, status=302),
            # From update.html, where the bell leads: an update, not a new
            # download.
            _line('7.7.7.7', 12, '/update/chemkova-1.0.3-windows-x64.zip',
                  _FIREFOX, 'https://chemkova.com/update.html', status=302),
        ])
        self.assertEqual(days['2026-12-12']['clicks'],
                         {'Linux': 1, 'Windows': 2})
        self.assertEqual(days['2026-12-12']['updates'], {'Windows': 1})
        self.assertEqual(update_stats._clicks(days, 'updates'),
                         {'2026-12-12': 1})
        self.assertEqual(days['2026-12-12']['visits'], 0)

    def test_charts_clicks_from_the_first_on(self):
        days = {'2026-12-20': {'desktop': 1}, '2026-12-21': {'clicks': {}},
                '2026-12-22': {'clicks': {'Linux': 2}},
                '2026-12-23': {'clicks': {}}}
        self.assertEqual(update_stats._clicks(days),
                         {'2026-12-22': 2, '2026-12-23': 0})

    def test_skips_lines_it_cannot_read(self):
        self.assertEqual(update_stats.count_logs(['\n', 'nonsense']), {})


class TimeZone(unittest.TestCase):
    def test_german_time_has_summer_time_between_the_last_sundays(self):
        offsets = update_stats.german_offsets
        self.assertEqual(offsets(datetime.date(2026, 12, 25)), ('+0100',))
        self.assertEqual(offsets(datetime.date(2027, 7, 1)), ('+0200',))
        self.assertEqual(offsets(datetime.date(2027, 3, 27)), ('+0100',))
        self.assertEqual(offsets(datetime.date(2027, 3, 28)),
                         ('+0100', '+0200'))
        self.assertEqual(offsets(datetime.date(2027, 10, 31)),
                         ('+0100', '+0200'))
        self.assertEqual(offsets(datetime.date(2027, 11, 1)), ('+0100',))

    def test_finds_lines_that_are_not_in_german_time(self):
        german = _line('1.1.1.1', 12, '/style.css', _FIREFOX)
        other = {}
        update_stats.count_logs([german], other)
        self.assertEqual(other, {})
        self.assertIsNone(update_stats.time_zone_warning(other))

        update_stats.count_logs([
            german,
            _line('1.1.1.1', 14, '/style.css', _FIREFOX).replace(
                '+0100', '+0000'),
            _line('1.1.1.1', 13, '/style.css', _FIREFOX).replace(
                '+0100', '+0000'),
        ], other)
        self.assertEqual(other, {'+0000': '2026-12-13'})
        self.assertIn('+0000 (first on 13 Dec 2026)',
                      update_stats.time_zone_warning(other))

    def test_warns_on_the_page_until_a_run_finds_german_time(self):
        utc = _line('1.1.1.1', 12, '/style.css', _FIREFOX).replace(
            '+0100', '+0000')
        stats = update_stats.update({}, [utc], '2026-12-25', zone='+0000')
        self.assertIn('isn\'t on German time', stats['warning'])
        self.assertIn('isn&#x27;t on German time',
                      update_stats.render_page(stats))

        kept = update_stats.update(stats, None, '2026-12-25')
        self.assertEqual(kept['warning'], stats['warning'])

        right = update_stats.update(
            stats, [_line('1.1.1.1', 12, '/style.css', _FIREFOX)],
            '2026-12-25', zone='+0100',
        )
        self.assertNotIn('warning', right)
        self.assertNotIn('German time', update_stats.render_page(right))

    def test_warns_when_only_the_server_changed_its_time_zone(self):
        stats = update_stats.update({}, [], '2026-12-25', zone='+0000')
        self.assertIn('+0000 (first on 25 Dec 2026)', stats['warning'])


class MergeDays(unittest.TestCase):
    def _day(self, desktop, visits=0):
        return {'desktop': desktop, 'versions': {}, 'platforms': {},
                'visits': visits}

    def test_fills_in_missed_days_and_leaves_today_out(self):
        merged = update_stats.merge_days(
            {'2026-12-09': self._day(4)},
            {'2026-12-10': self._day(5), '2026-12-11': self._day(6),
             '2026-12-12': self._day(1)},
            '2026-12-12',
        )
        self.assertEqual(list(merged), ['2026-12-09', '2026-12-10',
                                        '2026-12-11'])

    def test_a_day_cut_short_by_rotation_keeps_its_earlier_count(self):
        merged = update_stats.merge_days(
            {'2026-11-28': self._day(9, 20)},
            {'2026-11-28': self._day(2, 3)},
            '2026-12-12',
        )
        self.assertEqual(merged['2026-11-28']['desktop'], 9)

    def test_the_chart_by_version_is_as_tall_as_its_striped_builds(self):
        day = {'desktop': 0, 'dev': 2, 'versions': {'1.0.4-dev': 2},
               'platforms': {}, 'visits': 0}
        page = update_stats._copies_charts({'2026-12-24': day})
        versions = page.split('class="by-versions"')[1]
        versions = versions.split('class="by-platforms"')[0]
        self.assertIn('24 Dec 2026: 2</text>', versions)

    def test_takes_builds_between_releases_out_of_days_stored_before(self):
        stored = {'desktop': 5, 'versions': {'1.0.3': 3, '1.0.3-dev': 2},
                  'platforms': {'Windows': 5}, 'visits': 1}
        merged = update_stats.merge_days(
            {'2026-12-20': stored}, {}, '2026-12-25'
        )
        self.assertEqual(merged['2026-12-20']['desktop'], 3)
        self.assertEqual(merged['2026-12-20']['dev'], 2)
        again = update_stats.merge_days(merged, {}, '2026-12-25')
        self.assertEqual(again['2026-12-20']['desktop'], 3)


class Downloads(unittest.TestCase):
    def test_sums_the_files_by_platform(self):
        counts = update_stats.count_downloads([
            {'tag_name': 'v1.0.0', 'assets': [
                {'name': 'chemkova-1.0.0-windows-x64.zip',
                 'download_count': 7},
                {'name': 'chemkova-1.0.0-linux-x64.tar.gz',
                 'download_count': 3},
            ]},
            {'tag_name': 'v1.1.0', 'assets': [
                {'name': 'chemkova-1.1.0-macos-universal.zip',
                 'download_count': 2},
                {'name': 'chemkova-1.1.0-windows-x64.zip',
                 'download_count': 1},
            ]},
        ])
        self.assertEqual(counts, {
            'total': 13, 'Windows': 8, 'Linux': 3, 'macOS': 2,
            'versions': {
                '1.0.0': {'Windows': 7, 'Linux': 3},
                '1.1.0': {'macOS': 2, 'Windows': 1},
            },
        })


_CHANNEL = {'statistics': {'viewCount': '1500', 'subscriberCount': '12',
                           'hiddenSubscriberCount': False,
                           'videoCount': '2'}}


def _video(id_, title, published, views, likes=None):
    numbers = {'viewCount': str(views)}
    if likes is not None:
        numbers['likeCount'] = str(likes)
    return {'id': id_, 'snippet': {'title': title,
                                   'publishedAt': f'{published}T15:00:00Z'},
            'statistics': numbers}


class YouTube(unittest.TestCase):
    def test_counts_the_channel_and_its_videos_newest_first(self):
        counts = update_stats.count_youtube(_CHANNEL, [
            _video('a', 'The aspirin scheme 1', '2026-12-13', 900, likes=40),
            _video('b', 'The aspirin scheme 2', '2026-12-14', 600),
        ])
        self.assertEqual(counts['views'], 1500)
        self.assertEqual(counts['subscribers'], 12)
        self.assertEqual([video['id'] for video in counts['videos']],
                         ['b', 'a'])
        self.assertEqual(counts['videos'][1], {
            'id': 'a', 'title': 'The aspirin scheme 1',
            'published': '2026-12-13', 'views': 900, 'likes': 40,
        })

    def test_leaves_hidden_subscribers_out(self):
        counts = update_stats.count_youtube(
            {'statistics': {'viewCount': '3', 'hiddenSubscriberCount': True,
                            'subscriberCount': '0'}}, [])
        self.assertNotIn('subscribers', counts)

    def test_charts_new_views_from_the_second_reading(self):
        stats = update_stats.update({}, [], '2026-12-14',
                                    youtube=(_CHANNEL, []))
        stats = update_stats.update(
            stats, [], '2026-12-15',
            youtube=({'statistics': {'viewCount': '1700'}},
                     [_video('a', 'Draw <b>', '2026-12-13', 1700)]),
        )
        page = update_stats.render_page(stats)
        self.assertIn(f'{update_stats._number(1700)}</b> views so far', page)
        self.assertIn('<b>1</b> video<', page)
        # Read just after midnight on the 15th, so they came on the 14th.
        self.assertIn('14 Dec 2026: 200', page)
        self.assertNotIn('15 Dec 2026: ', page)
        self.assertIn('Draw &lt;b&gt;', page)
        self.assertIn('watch?v=a', page)
        self.assertIn('<b>12</b> subscribers', update_stats.render_page(
            update_stats.update({}, [], '2026-12-14',
                                youtube=(_CHANNEL, []))))


    def test_a_run_during_the_day_shows_its_total_and_keeps_the_nights(self):
        def channel(views):
            return ({'statistics': {'viewCount': str(views)}}, [])

        stats = update_stats.update({}, [], '2026-12-14',
                                    youtube=channel(100))
        stats = update_stats.update(stats, [], '2026-12-15',
                                    youtube=channel(300))
        stats = update_stats.update(stats, [], '2026-12-15',
                                    youtube=channel(350))
        self.assertEqual(stats['youtube']['2026-12-15']['views'], 300)
        page = update_stats.render_page(stats)
        self.assertIn('350</b> views so far', page)
        self.assertIn('14 Dec 2026: 200', page)
        stats = update_stats.update(stats, [], '2026-12-16',
                                    youtube=channel(400))
        self.assertIn('15 Dec 2026: 100', update_stats.render_page(stats))

    def test_sums_the_videos_while_the_channels_count_lags(self):
        stats = update_stats.update(
            {}, [], '2026-12-15',
            youtube=({'statistics': {'viewCount': '0'}},
                     [_video('a', 'One', '2026-12-14', 32),
                      _video('b', 'Two', '2026-12-14', 122)]),
        )
        self.assertIn('154</b> views so far',
                      update_stats.render_page(stats))


class Charts(unittest.TestCase):
    def _values(self, count):
        first = datetime.date(2026, 12, 1)
        return {
            (first + datetime.timedelta(days=index)).isoformat(): index
            for index in range(count)
        }

    def test_shows_four_weeks_by_day_with_the_last_seven_highlighted(self):
        bars = update_stats._day_bars(self._values(60))
        self.assertEqual(len(bars), 28)
        self.assertEqual([bar.value for bar in bars if bar.strong],
                         [53, 54, 55, 56, 57, 58, 59])

    def test_weeks_run_from_monday_to_sunday(self):
        # From Tuesday, 1 December, to Wednesday, 16 December.
        values = self._values(16)
        for combine, expected in (
            ('mean', [2.5, 9, 14]), ('sum', [15, 63, 42]), ('last', [5, 12, 15]),
        ):
            bars = update_stats._week_bars(values, combine)
            self.assertEqual([bar.value for bar in bars[-3:]], expected)
            self.assertEqual([bar.strong for bar in bars[-3:]],
                             [False, True, False])
        self.assertEqual(bars[-1].start, datetime.date(2026, 12, 14))
        self.assertEqual(bars[-1].tip, ('14 Dec to 16 Dec 2026, so far: 15',))
        self.assertEqual(bars[-2].tip, ('7 Dec to 13 Dec 2026: 12',))

    def test_dates_stand_under_mondays(self):
        chart = update_stats._draw_bars(
            update_stats._day_bars(self._values(16)), 'Days', 400, False)
        self.assertIn('>7 Dec</text>', chart)
        self.assertIn('>14 Dec</text>', chart)
        self.assertNotIn('>8 Dec</text>', chart)

    def test_splits_copies_by_version_and_platform(self):
        def day(**versions):
            named = {name[1:].replace('_', '.').replace('.dev', '-dev'): n
                     for name, n in versions.items()}
            return {'versions': named, 'platforms': {'Linux': 1, 'Windows': 2}}

        days = {
            '2026-12-01': day(v1_0_9=1, v1_0_10=2),
            '2026-12-02': day(v1_0_4=1, v1_0_5=1, v1_0_6=1),
            '2026-12-03': day(v1_0_7=1, v1_0_8=1, v1_0_8_dev=1),
        }
        split = update_stats._by_version(days)
        self.assertEqual(list(split.colours), [
            'Older', '1.0.6', '1.0.7', '1.0.8', '1.0.8-dev', '1.0.9',
            '1.0.10'])
        self.assertEqual(split.colours['1.0.8-dev'],
                         split.colours['1.0.8'] + '-dev')
        self.assertEqual(split.days['2026-12-02'], {'Older': 2, '1.0.6': 1})
        bar = update_stats._day_bars({'2026-12-01': 3}, split)[-1]
        self.assertEqual(bar.tip, (
            'Tue, 1 Dec 2026: 3', '1.0.9: 1', '1.0.10: 2'))
        self.assertEqual(sum(number for _, number in bar.parts), 3)
        self.assertEqual(list(update_stats._by_platform(days).colours),
                         ['Windows', 'Linux'])

    def test_every_bar_says_its_number_when_clicked(self):
        chart = update_stats._draw_bars(
            update_stats._day_bars(self._values(28)), 'Many', 400, False)
        self.assertEqual(chart.count('class="bar" tabindex="-1"'), 28)
        self.assertIn('Mon, 28 Dec 2026: 27</text>', chart)

    def test_draws_lines_at_round_values(self):
        for top, lines in (
            (0, [0, 1]), (2.3, [0, 1, 2, 3]), (7, [0, 2, 4, 6, 8]),
            (53, [0, 20, 40, 60]), (449, [0, 100, 200, 300, 400, 500]),
        ):
            self.assertEqual(update_stats._scale(top), lines)

    def test_shows_a_year_by_week_at_most(self):
        self.assertEqual(
            len(update_stats._week_bars(self._values(800), 'sum')), 52)

    def test_says_how_a_total_changed_in_seven_days(self):
        self.assertEqual(update_stats._changed(self._values(20)),
                         '+7 in the last 7 days')
        self.assertEqual(
            update_stats._changed({'2026-12-01': 5, '2026-12-08': 3}),
            '−2 in the last 7 days')
        self.assertEqual(
            update_stats._changed({'2026-12-01': 5, '2026-12-08': 5}),
            'no change in the last 7 days')

    def test_averages_days_of_the_last_seven_only(self):
        self.assertEqual(
            update_stats._recent({'2026-12-01': 9, '2026-12-08': 3}),
            {'2026-12-08': 3})


    def test_totals_start_with_the_second_reading_like_whats_new(self):
        readings = {'2026-12-14': 1, '2026-12-15': 7, '2026-12-16': 12}
        self.assertEqual(
            update_stats._at_day_end(readings, lambda reading: reading),
            {'2026-12-14': 7, '2026-12-15': 12})


class Page(unittest.TestCase):
    def test_renders_without_any_numbers(self):
        page = update_stats.render_page(
            update_stats.update({}, [], '2026-12-13'))
        self.assertIn('No numbers yet.', page)
        self.assertNotIn('<script', page)

    def test_shows_the_totals_and_never_an_address(self):
        stats = update_stats.update(
            {},
            [
                _line('9.8.7.6', 11, '/notices.json',
                      'ChemKova/1.1.0 (Windows)'),
                _line('9.8.7.6', 12, '/notices.json',
                      'ChemKova/1.1.0 (Windows)'),
                _line('9.8.7.6', 12, '/style.css', _FIREFOX),
            ],
            '2026-12-13',
            releases=[{'assets': [{'name': 'chemkova-1.1.0-linux-x64.tar.gz',
                                   'download_count': 1234}]}],
        )
        page = update_stats.render_page(stats)
        self.assertIn('12 Dec 2026: 1', page)
        self.assertIn('1 234', page)
        self.assertIn('<th scope="row">1.1.0</th>', page)
        self.assertIn('100 %', page)
        self.assertNotIn('9.8.7.6', page)
        self.assertNotIn('9.8.7.6', str(stats))


if __name__ == '__main__':
    unittest.main()

# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

# Run with: python -m unittest discover website/stats

import datetime
import json
import os
import tempfile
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

    def test_counts_every_click_on_the_download_buttons_without_crawlers(self):
        windows = '/download/chemkova-1.0.3-windows-x64.zip'
        linux = '/download/chemkova-1.0.3-linux-x64.tar.gz'
        page = 'https://chemkova.com/de/index.html'
        days = update_stats.count_logs([
            _line('1.1.1.1', 12, windows, _FIREFOX, page, status=302),
            # Cancelled and tried again, or the next person behind the same
            # connection: every click counts.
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
                         {'Linux': 1, 'Windows': 3})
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
        self.assertNotIn('on German time', update_stats.render_page(right))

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


class GitHub(unittest.TestCase):
    def _readings(self):
        return {
            '2026-12-13': {'total': 3, 'Linux': 1, 'Windows': 2,
                           'versions': {}},
            '2026-12-14': {'total': 7, 'Linux': 1, 'macOS': 1, 'Windows': 4,
                           'other': 1, 'versions': {}},
        }

    def test_counts_what_came_each_day_by_platform(self):
        self.assertEqual(update_stats._github(self._readings()), {
            '2026-12-13': {'Linux': 0, 'macOS': 1, 'Windows': 2, 'other': 1},
        })

    def test_is_a_view_of_the_downloads(self):
        page = update_stats.render_page({'downloads': self._readings()})
        self.assertIn('<label for="downloads-1">GitHub</label>', page)
        self.assertIn('aria-label="Sun, 13 Dec: Downloads 4"', page)
        self.assertIn('<li><i class="other"></i>Other</li>', page)
        clicked = update_stats.render_page({
            'days': {'2026-12-13': {'desktop': 0, 'versions': {},
                                    'platforms': {}, 'visits': 0,
                                    'clicks': {'Linux': 1}}},
            'downloads': self._readings(),
        })
        for number, name in enumerate(
            ('Website or bell', 'Platform', 'GitHub'), start=1
        ):
            self.assertIn(f'<label for="downloads-{number}">{name}</label>',
                          clicked)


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
        self.assertNotIn('class="chart"', update_stats.render_page(stats))
        stats = update_stats.update(
            stats, [], '2026-12-15',
            youtube=({'statistics': {'viewCount': '1700'}},
                     [_video('a', 'Draw <b>', '2026-12-13', 1700)]),
        )
        page = update_stats.render_page(stats)
        # Read just after midnight on the 15th, so they came on the 14th.
        self.assertIn('aria-label="Mon, 14 Dec: Views 200"', page)
        self.assertNotIn('aria-label="Tue, 15 Dec', page)
        self.assertIn('Counted up to <b>Mon, 14 Dec 2026</b>', page)
        self.assertIn('Draw &lt;b&gt;', page)
        self.assertIn('watch?v=a', page)
        # The second reading hides the subscribers, so there's no chart of
        # them to switch to.
        self.assertNotIn('New subscribers</label>', page)

    def test_charts_new_subscribers_beside_the_views(self):
        def channel(views, subscribers):
            return ({'statistics': {'viewCount': str(views),
                                    'subscriberCount': str(subscribers)}}, [])

        stats = update_stats.update({}, [], '2026-12-14',
                                    youtube=channel(100, 1))
        stats = update_stats.update(stats, [], '2026-12-15',
                                    youtube=channel(300, 7))
        page = update_stats.render_page(stats)
        self.assertIn('<label for="youtube-2">New subscribers</label>', page)
        self.assertIn('aria-label="Mon, 14 Dec: New subscribers 6"', page)

    def test_a_run_during_the_day_keeps_the_nights_reading(self):
        def channel(views):
            return ({'statistics': {'viewCount': str(views)}}, [])

        stats = update_stats.update({}, [], '2026-12-14',
                                    youtube=channel(100))
        stats = update_stats.update(stats, [], '2026-12-15',
                                    youtube=channel(300))
        stats = update_stats.update(stats, [], '2026-12-15',
                                    youtube=channel(350))
        self.assertEqual(stats['youtube']['2026-12-15']['views'], 300)
        self.assertEqual(stats['latest']['youtube']['views'], 350)
        self.assertIn('Mon, 14 Dec: Views 200',
                      update_stats.render_page(stats))
        stats = update_stats.update(stats, [], '2026-12-16',
                                    youtube=channel(400))
        self.assertIn('Tue, 15 Dec: Views 100',
                      update_stats.render_page(stats))

    def test_sums_the_videos_while_the_channels_count_lags(self):
        def reading(one, two):
            return ({'statistics': {'viewCount': '0'}},
                    [_video('a', 'One', '2026-12-14', one),
                     _video('b', 'Two', '2026-12-14', two)])

        stats = update_stats.update({}, [], '2026-12-15',
                                    youtube=reading(32, 122))
        stats = update_stats.update(stats, [], '2026-12-16',
                                    youtube=reading(73, 418))
        self.assertIn('Tue, 15 Dec: Views 337',
                      update_stats.render_page(stats))


class Shorts(unittest.TestCase):
    def _readings(self):
        def reading(*videos):
            return {'videos': [
                {'id': name, 'title': f'Short {name}', 'published': published,
                 'views': views, 'likes': likes, 'comments': 2}
                for name, published, views, likes in videos
            ]}

        return {
            '2026-12-15': reading(('a', '2026-12-14', 30, 1),
                                  ('b', '2026-12-14', 120, 1)),
            '2026-12-17': reading(('a', '2026-12-14', 95, 3),
                                  ('b', '2026-12-14', 437, 3)),
            '2026-12-19': reading(('c', '2026-12-18', 83, 2),
                                  ('a', '2026-12-14', 110, 5),
                                  ('b', '2026-12-14', 455, 4)),
        }

    def test_compares_every_short_at_the_same_age(self):
        readings = self._readings()
        table = update_stats._shorts(readings, readings['2026-12-19'])
        rows = table.split('<tbody>')[1].split('</tbody>')[0].split('</tr>')
        # The newest went up yesterday: its third day isn't over.
        self.assertIn('<td>Fri, 18 Dec</td><td>83</td><td>–</td>', rows[0])
        self.assertIn('<td>Mon, 14 Dec</td><td>30</td><td>95</td>'
                      '<td>110</td>', rows[1])

    def test_highlights_the_highest_of_a_column_and_all_that_tie(self):
        readings = self._readings()
        table = update_stats._shorts(readings, readings['2026-12-19'])
        self.assertIn('<span class="fill">120</span>', table)
        self.assertIn('<span class="fill">437</span>', table)
        self.assertIn('<span class="fill">455</span>', table)
        self.assertIn('<span class="fill">5</span>', table)
        self.assertEqual(table.count('<span class="fill">2</span>'), 3)
        self.assertEqual(table.count('class="fill"'), 7)

    def test_says_what_a_typical_short_gets(self):
        readings = self._readings()
        foot = update_stats._shorts(
            readings, readings['2026-12-19']).split('<tfoot>')[1]
        self.assertIn('The middle value of the 3 Shorts', foot)
        # Upload days of 30, 83 and 120; third days of 95 and 437, between
        # which 266 lies.
        self.assertIn('<td>83</td><td>266</td><td>110</td><td>4</td>'
                      '<td>2</td>', foot)


class Charts(unittest.TestCase):
    def _values(self, count):
        first = datetime.date(2026, 12, 1)
        return {
            (first + datetime.timedelta(days=index)).isoformat(): index
            for index in range(count)
        }

    def _chart(self, values, **more):
        dates = update_stats._chart_dates(
            update_stats._date(max(values)), update_stats._date(min(values)))
        return update_stats._chart(
            values, 'Days', dates, more.pop('marks', {}),
            update_stats._date(min(values)), **more)

    def test_shows_the_newest_day_first_and_half_a_year_at_most(self):
        last = datetime.date(2028, 2, 8)
        dates = update_stats._chart_dates(last, datetime.date(2026, 12, 1))
        self.assertEqual(dates[0], last)
        self.assertEqual(dates[-1], datetime.date(2027, 8, 16))
        self.assertEqual(dates[-1].weekday(), 0)
        self.assertEqual(len({date.isocalendar()[:2] for date in dates}), 26)
        chart = self._chart(self._values(16))
        self.assertLess(chart.index('Wed, 16 Dec'), chart.index('Tue, 1 Dec'))

    def test_heads_each_week_with_its_sum_from_monday_to_sunday(self):
        # From Tuesday, 1 December, to Wednesday, 16 December.
        chart = self._chart(self._values(16))
        self.assertIn('<small>Week 51, so far</small><b>42 ', chart)
        self.assertIn('<small>Week 50</small><b>63</b>', chart)
        self.assertIn('<small>Week 49</small><b>15</b>', chart)
        # A week that's over isn't "so far".
        whole = self._chart(self._values(13))
        self.assertIn('<small>Week 50</small><b>63 ', whole)

    def test_compares_the_running_week_with_the_same_days_before(self):
        # Monday to Wednesday: 13 + 14 + 15 against 6 + 7 + 8.
        self.assertIn('<i class="up">▲ +21</i>',
                      self._chart(self._values(16)))
        week = [datetime.date(2026, 12, 14), datetime.date(2026, 12, 15)]
        since = datetime.date(2026, 12, 1)
        self.assertEqual(
            update_stats._change(
                {'2026-12-07': 5, '2026-12-08': 1, '2026-12-09': 9,
                 '2026-12-14': 2, '2026-12-15': 1}, week, since),
            ('▼ −3', 'down'))
        self.assertEqual(
            update_stats._change({'2026-12-07': 2, '2026-12-14': 2},
                                 week, since),
            ('±0', 'same'))
        # A day not counted then is none, as for downloads' first week.
        self.assertEqual(
            update_stats._change({'2026-12-15': {'Linux': 1}}, week, since),
            ('▲ +1', 'up'))
        # The page's first week has nothing before it.
        self.assertIsNone(
            update_stats._change({'2026-12-14': 2}, week,
                                 datetime.date(2026, 12, 14)))

    def test_a_week_of_few_days_is_as_wide_as_its_heading(self):
        chart = self._chart(self._values(8))
        monday = chart.split('aria-label="Tue, 8 Dec')[0].split('<div')[-1]
        self.assertNotIn('style=', monday)
        # Week 50 has two days so far, and week 49 six.
        self.assertIn('aria-label="Mon, 7 Dec: Days 6" '
                      'style="margin-right:4.75rem"', chart)
        self.assertEqual(chart.count('margin-right'), 1)

    def test_splits_copies_by_version_and_platform(self):
        def day(**versions):
            named = {name[1:].replace('_', '.').replace('.dev', '-dev'): n
                     for name, n in versions.items()}
            return {'versions': named, 'platforms': {'Linux': 1, 'unknown': 2}}

        days = {
            '2026-12-01': day(v1_0_9=1, v1_0_10=2),
            '2026-12-02': day(v1_0_4=1, v1_0_5=1, v1_0_6=1),
            '2026-12-03': day(v1_0_7=1, v1_0_8=1, v1_0_8_dev=1),
        }
        parts, values = update_stats._by_version(days)
        # The three newest, the newest the darkest; never the developer's.
        self.assertEqual([(part.key, part.colour) for part in parts], [
            ('1.0.10', 'p1'), ('1.0.9', 'p2'), ('1.0.8', 'p3'),
            ('Older', 'rest')])
        self.assertEqual(values['2026-12-02'], {'Older': 3})
        self.assertEqual(values['2026-12-03'], {'Older': 1, '1.0.8': 1})
        parts, values = update_stats._by_platform(days)
        self.assertEqual([part.key for part in parts],
                         ['Windows', 'macOS', 'Linux', 'unknown'])
        self.assertEqual(update_stats._legend(parts).count('<li>'), 4)
        self.assertIn('Not stated (1.0.1 and 1.0.0)',
                      update_stats._legend(parts))

    def test_the_first_two_versions_are_one(self):
        parts, _ = update_stats._by_version(
            {'2026-12-14': {'versions': {'1.0.0/1.0.1': 2, '1.0.2': 1}}})
        self.assertEqual([part.name for part in parts],
                         ['1.0.2', '1.0.1 and 1.0.0'])

    def test_every_bar_says_its_numbers_when_pointed_at(self):
        parts = [update_stats._Part('new', '1.1.0', 'p1'),
                 update_stats._Part('old', '1.0.9', 'p2')]
        chart = self._chart(
            {'2026-12-01': {'new': 2, 'old': 1}, '2026-12-02': {'old': 4},
             '2026-12-03': {}},
            parts=parts)
        self.assertEqual(chart.count('class="day'), 3)
        self.assertEqual(chart.count('tabindex="0"'), 3)
        # The first part stands on the baseline, so it's drawn last.
        self.assertIn(
            '<span class="tip left"><b>Tue, 1 Dec</b>'
            '<span><span><i class="p2"></i>1.0.9</span><b>1</b></span>'
            '<span><span><i class="p1"></i>1.1.0</span><b>2</b></span>'
            '<span><span>All</span><b>3</b></span></span>', chart)
        # A bar shows its parts' shares and leaves their numbers to the tip,
        # and a day of none has no bar at all.
        self.assertIn('<b>3</b><i class="p2" style="height:24px"></i>'
                      '<i class="p1" style="height:48px"></i></span>', chart)
        self.assertIn('aria-label="Thu, 3 Dec: Days 0"', chart)
        self.assertIn('<b>0</b></span>', chart)
        whole = self._chart({'2026-12-01': 3})
        self.assertIn('<span><span>Days</span><b>3</b></span>', whole)

    def test_days_not_counted_yet_have_no_bar(self):
        values = {'2026-12-03': 2}
        dates = update_stats._chart_dates(
            datetime.date(2026, 12, 3), datetime.date(2026, 12, 2))
        chart = update_stats._chart(
            values, 'Downloads', dates, {}, datetime.date(2026, 12, 2))
        self.assertIn('aria-label="Wed, 2 Dec: not counted yet"', chart)
        self.assertIn('<b>–</b></span>', chart)
        self.assertIn('<span>Not counted yet</span>', chart)

    def test_marks_the_days_versions_and_shorts_came_out(self):
        chart = self._chart(
            self._values(2),
            marks={'2026-12-01': (['1.1.0'], 2), '2026-12-02': ((), 5)})
        self.assertIn('<span class="marks"><b>1.1.0</b><br><i>●●</i></span>',
                      chart)
        self.assertIn('<span class="marks"><br><i>● 5</i></span>', chart)

    def test_switches_between_views_without_a_script(self):
        pick = update_stats._pick('copies', 'Split by',
                                  [('Nothing', 'A'), ('Version', 'B')])
        self.assertIn('<input type="radio" name="copies" id="copies-1" '
                      'checked><label for="copies-1">Nothing</label>', pick)
        self.assertIn('<div class="views"><div>A</div><div>B</div></div>',
                      pick)


class EveryDay(unittest.TestCase):
    def test_lists_the_days_under_their_weeks_sums(self):
        table = update_stats._every_day(
            (('Copies running', {'2026-11-30': 1, '2026-12-01': 2,
                                 '2026-12-07': 4, '2026-12-08': 8}),
             ('Views', {'2026-12-08': 16})),
            datetime.date(2026, 12, 8),
            {'2026-12-08': ['1.1.0']}, {'2026-12-08': ['Draw <b>']},
        )
        december, november = table.split('</details>')[:2]
        self.assertIn('<details><summary>December 2026</summary>', december)
        self.assertNotIn('<details open', table)
        self.assertIn('<tr class="week now"><th scope="row">Week 50, so far'
                      '</th><td>12</td><td>16</td><td></td></tr>', december)
        self.assertIn('<tr><th scope="row">Tue, 8 Dec</th><td>8</td>'
                      '<td>16</td><td><b>1.1.0</b> came out<br>'
                      '<i>●</i> Draw &lt;b&gt;</td></tr>', december)
        # A week across two months has its whole sum in both.
        week = ('<tr class="week"><th scope="row">Week 49</th><td>3</td>'
                '<td>–</td><td></td></tr>')
        self.assertIn(week, december)
        self.assertIn(week, november)
        self.assertIn('<summary>November 2026</summary>', november)


class Released(unittest.TestCase):
    def test_reads_when_each_version_came_out_from_the_notices(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, 'notices.json')
            with open(path, 'w', encoding='utf-8') as file:
                json.dump({'notices': [
                    {'id': '1.0.3', 'date': '2026-12-21'},
                    {'id': 'a-survey', 'date': '2026-12-22'},
                    {'id': '1.0.4'},
                ]}, file)
            self.assertEqual(update_stats.read_released(path), {
                '1.0.0': '2026-12-08', '1.0.3': '2026-12-21'})
            self.assertIsNone(
                update_stats.read_released(os.path.join(folder, 'none')))

    def test_keeps_them_while_a_run_has_none(self):
        stats = update_stats.update(
            {}, [_line('1.1.1.1', 12, '/style.css', _FIREFOX)], '2026-12-13',
            released={'1.1.0': '2026-12-12'})
        stats = update_stats.update(stats, None, '2026-12-13')
        self.assertEqual(stats['released'], {'1.1.0': '2026-12-12'})
        page = update_stats.render_page(stats)
        self.assertIn('<span class="marks"><b>1.1.0</b></span>', page)
        self.assertIn('<b>1.1.0</b> came out', page)


class Page(unittest.TestCase):
    def test_renders_without_any_numbers(self):
        page = update_stats.render_page(
            update_stats.update({}, [], '2026-12-13'))
        self.assertEqual(page.count('No numbers yet.'), 5)
        self.assertNotIn('Counted up to', page)
        self.assertNotIn('<script', page)

    def test_shows_the_totals_and_never_an_address(self):
        windows = '/download/chemkova-1.1.0-windows-x64.zip'
        home = 'https://chemkova.com/index.html'
        stats = update_stats.update(
            {},
            [
                _line('9.8.7.6', 11, '/notices.json',
                      'ChemKova/1.1.0 (Windows)'),
                _line('9.8.7.6', 12, '/notices.json',
                      'ChemKova/1.1.0 (Windows)'),
                _line('9.8.7.6', 12, '/notices.json',
                      'ChemKova/1.1.0-dev (Linux)'),
                _line('9.8.7.6', 12, '/style.css', _FIREFOX),
                _line('9.8.7.6', 12, windows, _FIREFOX, home, status=302),
                _line('9.8.7.6', 12, windows, _FIREFOX, home, status=302),
            ],
            '2026-12-13',
            releases=[{'assets': [{'name': 'chemkova-1.1.0-linux-x64.tar.gz',
                                   'download_count': 1234}]}],
        )
        page = update_stats.render_page(stats)
        self.assertIn('Counted up to <b>Sat, 12 Dec 2026</b>', page)
        for label in ('Fri, 11 Dec: Copies running 1',
                      'Sat, 12 Dec: Copies running 1',
                      'Sat, 12 Dec: Visitors 1', 'Sat, 12 Dec: Downloads 2',
                      'Fri, 11 Dec: not counted yet'):
            self.assertIn(f'aria-label="{label}"', page)
        self.assertIn('<small>Week 50, so far</small><b>2</b>', page)
        self.assertIn('<li><i class="p1"></i>1.1.0</li>', page)
        self.assertNotIn('1.1.0-dev', page)
        self.assertIn('<li><i class="p1"></i>Through website</li>', page)
        # GitHub's count has nothing to compare with after one reading.
        self.assertEqual(stats['latest']['downloads']['total'], 1234)
        self.assertNotIn('GitHub</label>', page)
        # The header is the website's own.
        self.assertIn('<a href="../index.html#start">Get started</a>', page)
        self.assertIn('<nav class="top" aria-label="More links">', page)
        self.assertNotIn('<script', page)
        self.assertNotIn('9.8.7.6', page)
        self.assertNotIn('9.8.7.6', str(stats))


if __name__ == '__main__':
    unittest.main()

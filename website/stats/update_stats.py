# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

"""Writes chemkova.com/stats: how many copies of ChemKova ran each day, how
many people visited the website, how often releases were downloaded, and
how often the videos on YouTube were watched.

It reads Apache's access logs, keeps nothing but totals per day, and writes
them to stats.json and a page showing them, index.html, both in
website/public/stats/, which git ignores. IP addresses are only compared in
memory to tell one of the website's visitors from the next, and are never
written anywhere.

Run it on the server once a night, as a user who may read the logs (on
Debian and Ubuntu, a member of the group adm) and write into the clone:

    15 0 * * * python3 ~/ChemKova/website/stats/update_stats.py

The logs go back two weeks, and every run counts all the whole days in
them, so nights it didn't run are filled in by the next one that does.

Every run checks that the server and its logs are on German time, by which
ChemKova asks once a day; if not, it says so on the page and in its output,
which cron mails.

It can be run by hand at any time as well, to try a change: GitHub's and
YouTube's totals on the page are then the newest, while each day's first
reading, the night's, stays the one the charts of new downloads and views
are counted from.

  --logs GLOB   the access logs, rotated and gzipped ones too
                (default /var/log/apache2/chemkova-access.log*)
  --out DIR     where stats.json and index.html go
                (default ../public/stats beside this script)
  --no-github   don't ask GitHub for the releases' download counts
  --youtube-key FILE
                a file holding a YouTube Data API key, for the channel's
                and its videos' public counts (default
                ~/.config/chemkova-stats/youtube-api-key); while there's
                no such file, YouTube is left out
  --no-logs     write the page again from stats.json as it is, to try a
                change to the page (with --no-github and no key, nothing
                is counted)

YouTube's numbers need a key, free from the Google Cloud console: make a
project, enable YouTube Data API v3 in it, create an API key under
Credentials, restrict it to that API, and write it alone into the file,
readable only by the user running this (chmod 600). Never commit it. A
night's run asks for 3 units of the 10 000 a day the key may use.

Needs Python 3.8 or newer and nothing else.
"""

import argparse
import datetime
import glob
import gzip
import html
import ipaddress
import json
import os
import re
import sys
import time
import typing
import urllib.parse
import urllib.request

RELEASES_URL = 'https://api.github.com/repos/emXXina/ChemKova/releases?per_page=100'
YOUTUBE_HANDLE = '@chemkova'
YOUTUBE_API = 'https://www.googleapis.com/youtube/v3/'
PLATFORMS = ('Windows', 'Linux', 'macOS')

# Apache's combined format, with the host in front in vhost_combined.
_LINE = re.compile(
    r'^(?:\S+:\d+ )?(\S+) \S+ \S+ '
    r'\[(\d{2})/(\w{3})/(\d{4}):[^\] ]*(?: ([+-]\d{4}))?[^\]]*\] '
    r'"(\S+) (\S+)[^"]*" (\d{3}) \S+(?: "([^"]*)" "([^"]*)")?'
)
_MONTH_NAMES = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split()
_MONTHS = {name: number for number, name in enumerate(_MONTH_NAMES, start=1)}
_DOWNLOAD = re.compile(
    r'^/(download|update)/chemkova-[0-9.]{1,24}-(windows|macos|linux)-[a-z0-9.]+$'
)
_OWN_PAGE = re.compile(r'^https://(?:www\.)?chemkova\.com/')
_APP = re.compile(r'^ChemKova/([0-9A-Za-z.+-]{1,24}) \(([^)]*)\)')
# Browsers never name an address in their user agent; crawlers usually do.
_BOT = re.compile(
    r'bot|crawl|spider|slurp|preview|monitor|scan|headless|http|curl|wget|'
    r'python|java|go-http|libwww|okhttp|^$|^-$',
    re.IGNORECASE,
)


def read_app(user_agent):
    """The version and platform a copy of ChemKova names in its user agent,
    or None if this isn't ChemKova. 1.0.0 and 1.0.1 sent Dart's own, which
    names neither, so they can't be told apart, nor their platforms."""
    if user_agent.startswith('Dart/'):
        return ('1.0.0/1.0.1', 'unknown')
    match = _APP.match(user_agent)
    if not match:
        return None
    platform = match.group(2)
    return (match.group(1), platform if platform in PLATFORMS else 'other')


def _who(address):
    """What stands for one visitor: an IPv4 address, or an IPv6 address's
    first half, which a home or phone keeps while its devices change the
    second half as often as every few hours."""
    if ':' not in address:
        return address
    try:
        return str(ipaddress.ip_network(f'{address}/64', strict=False))
    except ValueError:
        return address


def _last_sunday(year, month):
    """Of March or October, which both have 31 days."""
    end = datetime.date(year, month, 31)
    return end - datetime.timedelta(days=(end.weekday() + 1) % 7)


def german_offsets(date):
    """What a log in German time says after the time on [date]: summer time
    runs from March's last Sunday to October's, and those two days have
    both."""
    start, end = _last_sunday(date.year, 3), _last_sunday(date.year, 10)
    if date in (start, end):
        return ('+0100', '+0200')
    return ('+0200',) if start < date < end else ('+0100',)


def time_zone_warning(other_zones):
    """What's wrong when [other_zones], from count_logs, isn't empty, or
    None. ChemKova asks once a day by German time, and a log in another
    time zone would put what happens around midnight on the wrong day."""
    if not other_zones:
        return None
    found = ', '.join(
        f'{zone} (first on {_long_date(date)})'
        for zone, date in sorted(other_zones.items(), key=lambda item: item[1])
    )
    return (
        f'The server isn\'t on German time: {found}. Copies of ChemKova ask '
        'once a day by German time, so the days here are off around '
        'midnight until the server\'s time zone is Europe/Berlin again '
        '(timedatectl set-timezone Europe/Berlin, then restart Apache).'
    )


def count_logs(lines, other_zones=None):
    """Per day, as 'YYYY-MM-DD': how often ChemKova asked for notices.json,
    who loaded the pages' style sheet, which crawlers leave alone, and how
    often a download button was clicked, which apache-downloads.conf
    forwards. A browser names the page a click came from, while a crawler
    that passes for one mostly doesn't.

    Addresses are compared for the website's visitors only. A copy asks once
    a day, so every request is a copy, whatever address it comes from:
    comparing addresses made a whole university one copy. Every click on a
    download button counts for the same reason, a second try after
    cancelling too. Builds between releases are the developer's own, counted
    apart as 'dev'.

    Into [other_zones], if given, goes every time zone the lines name that
    isn't German time on their day, with the first such day."""
    copies = {}
    german = {}
    visitors = {}
    clicks = {}
    for line in lines:
        match = _LINE.match(line)
        if not match:
            continue
        (
            address, day, month, year, zone, method, target, status, referrer,
            agent,
        ) = match.groups()
        if method != 'GET' or status not in ('200', '302', '304'):
            continue
        if month not in _MONTHS:
            continue
        address = _who(address)
        date = f'{year}-{_MONTHS[month]:02d}-{day}'
        if zone and other_zones is not None:
            if date not in german:
                try:
                    german[date] = german_offsets(_date(date))
                except ValueError:
                    german[date] = (zone,)
            if zone not in german[date]:
                other_zones[zone] = min(date, other_zones.get(zone, date))
        path = target.split('?', 1)[0]
        agent = agent or ''
        file = _DOWNLOAD.match(path)
        if file:
            if (
                status == '302'
                and not _BOT.search(agent)
                and _OWN_PAGE.match(referrer or '')
            ):
                clicks.setdefault(date, []).append(file.groups())
        elif status == '302':
            continue
        elif path == '/notices.json':
            app = read_app(agent)
            if app:
                copies.setdefault(date, []).append(app)
        elif path == '/style.css':
            # Looking at the stats isn't a visit worth counting.
            if not _BOT.search(agent) and '/stats' not in (referrer or ''):
                visitors.setdefault(date, set()).add(address)

    days = {}
    for date in sorted(set(copies) | set(visitors) | set(clicks)):
        versions = {}
        platforms = {}
        clicked = {'download': {}, 'update': {}}
        for kind, system in clicks.get(date, ()):
            name = next(p for p in PLATFORMS if p.lower() == system)
            clicked[kind][name] = clicked[kind].get(name, 0) + 1
        for version, platform in copies.get(date, ()):
            versions[version] = versions.get(version, 0) + 1
            if not _is_dev(version):
                platforms[platform] = platforms.get(platform, 0) + 1
        dev = _dev_builds(versions)
        days[date] = {
            'desktop': len(copies.get(date, ())) - dev,
            'dev': dev,
            'versions': dict(sorted(versions.items())),
            'platforms': dict(sorted(platforms.items())),
            'visits': len(visitors.get(date, ())),
            'clicks': dict(sorted(clicked['download'].items())),
            'updates': dict(sorted(clicked['update'].items())),
        }
    return days


def _is_dev(version):
    return version.endswith('-dev')


def _dev_builds(versions):
    return sum(count for name, count in versions.items() if _is_dev(name))


def _dev_apart(day):
    """A day stored before builds between releases were counted apart, with
    them taken out of its copies. Its platforms still include them, as
    nothing kept says which they ran on."""
    if 'dev' in day or 'desktop' not in day:
        return day
    dev = min(_dev_builds(day.get('versions', {})), day['desktop'])
    return {**day, 'desktop': day['desktop'] - dev, 'dev': dev}


def merge_days(known, counted, today):
    """Adds the whole days in [counted] to [known]. Today isn't over yet,
    and the oldest day in the logs has lost its start to rotation, so a day
    already known only changes when more was counted for it."""
    def size(day):
        return day.get('desktop', 0) + day.get('dev', 0) + day.get('visits', 0)

    merged = {date: _dev_apart(day) for date, day in known.items()}
    for date, day in counted.items():
        if date >= today:
            continue
        old = merged.get(date)
        if old is None or size(day) >= size(old):
            merged[date] = day
    return dict(sorted(merged.items()))


def count_downloads(releases):
    """How often the releases' files were downloaded so far, by platform,
    and under 'versions' the same for each release, newest first as GitHub
    lists them."""
    counts = {'total': 0}
    versions = {}
    for release in releases:
        tag = str(release.get('tag_name', '?'))[:24]
        version = versions.setdefault(tag[1:] if tag[:1] == 'v' else tag, {})
        for asset in release.get('assets', ()):
            number = int(asset.get('download_count', 0))
            name = str(asset.get('name', '')).lower()
            platform = next(
                (p for p in PLATFORMS if p.lower() in name), 'other'
            )
            counts['total'] += number
            counts[platform] = counts.get(platform, 0) + number
            version[platform] = version.get(platform, 0) + number
    counts['versions'] = versions
    return counts


def fetch_releases():
    request = urllib.request.Request(
        RELEASES_URL,
        headers={
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'chemkova-stats',
        },
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def count_youtube(channel, videos):
    """The channel's public counts and each video's, newest first, from
    the API's channel and video resources. YouTube may hide the number of
    subscribers, and a video's likes or comments, which leaves them out."""
    statistics = channel.get('statistics', {})
    counts = {
        'views': int(statistics.get('viewCount', 0)),
        'videos': [],
    }
    if not statistics.get('hiddenSubscriberCount') and (
        'subscriberCount' in statistics
    ):
        counts['subscribers'] = int(statistics['subscriberCount'])
    for video in videos:
        snippet = video.get('snippet', {})
        numbers = video.get('statistics', {})
        entry = {
            'id': str(video.get('id', ''))[:16],
            'title': str(snippet.get('title', ''))[:200],
            'published': str(snippet.get('publishedAt', ''))[:10],
            'views': int(numbers.get('viewCount', 0)),
        }
        for key, name in (('likeCount', 'likes'), ('commentCount', 'comments')):
            if key in numbers:
                entry[name] = int(numbers[key])
        counts['videos'].append(entry)
    counts['videos'].sort(key=lambda entry: entry['published'], reverse=True)
    return counts


def _youtube(method, key, **parameters):
    query = urllib.parse.urlencode({**parameters, 'key': key})
    request = urllib.request.Request(
        f'{YOUTUBE_API}{method}?{query}',
        headers={'User-Agent': 'chemkova-stats'},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def fetch_youtube(key):
    """The channel and its uploads, at most 50, which is plenty for now."""
    channels = _youtube(
        'channels', key, part='statistics,contentDetails',
        forHandle=YOUTUBE_HANDLE,
    ).get('items', [])
    if not channels:
        raise ValueError(f'no channel {YOUTUBE_HANDLE}')
    channel = channels[0]
    uploads = channel['contentDetails']['relatedPlaylists']['uploads']
    items = _youtube(
        'playlistItems', key, part='contentDetails', playlistId=uploads,
        maxResults=50,
    ).get('items', [])
    ids = [item['contentDetails']['videoId'] for item in items]
    videos = (
        _youtube('videos', key, part='snippet,statistics', id=','.join(ids))
        .get('items', [])
        if ids
        else []
    )
    return channel, videos


def read_key(path):
    try:
        with open(os.path.expanduser(path), encoding='utf-8') as file:
            return file.read().strip() or None
    except FileNotFoundError:
        return None


def read_logs(pattern):
    for path in sorted(glob.glob(pattern)):
        opener = gzip.open if path.endswith('.gz') else open
        try:
            with opener(path, 'rt', encoding='utf-8', errors='replace') as log:
                yield from log
        except OSError as error:
            print(f'{path}: {error}', file=sys.stderr)


def _date(text):
    return datetime.date.fromisoformat(text)


def _long_date(text):
    date = _date(text)
    return f'{date.day} {_MONTH_NAMES[date.month - 1]} {date.year}'


def _weekday(date):
    return ('Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun')[date.weekday()]


def _number(value):
    return f'{value:,}'.replace(',', ' ')


def _day_name(date):
    return f'{_weekday(date)}, {date.day} {_MONTH_NAMES[date.month - 1]}'


def _monday(date):
    return date - datetime.timedelta(days=date.weekday())


def _new_since(readings, total):
    """How far [total] of a reading grew since the reading before, for each
    reading after the first. A reading is taken just after midnight, so
    what's new since the last one came on the day before it."""
    new = {}
    before = None
    for date, counts in sorted(readings.items()):
        if before is not None:
            day = _date(date) - datetime.timedelta(days=1)
            new[day.isoformat()] = max(total(counts) - before, 0)
        before = total(counts)
    return new


def _views(reading):
    """The channel's views. YouTube's own count for the channel lags its
    videos' by days, so the videos' sum stands in while it's higher."""
    return max(
        reading.get('views', 0),
        sum(video.get('views', 0) for video in reading.get('videos', ())),
    )


def _clicks(days, key='clicks'):
    """Clicks on the download buttons each day, from the first there was, as
    before that the buttons led straight to GitHub. With 'updates' as [key],
    those on update.html, where the bell in ChemKova leads."""
    counts = {
        date: sum(day.get(key, {}).values()) for date, day in days.items()
    }
    first = min((date for date, count in counts.items() if count), default=None)
    if first is None:
        return {}
    return {date: count for date, count in counts.items() if date >= first}


# The charts go back this many weeks; the table of every day keeps the rest.
_CHART_WEEKS = 26
_OLDER = 'Older'
_FIRST = '1.0.0/1.0.1'
_FIRST_NAME = '1.0.1 and 1.0.0'
# It came out before notices.json listed versions.
_BEFORE_NOTICES = {'1.0.0': '2026-12-08'}
_PLATFORM_ORDER = ('Windows', 'macOS', 'Linux')
_LONG_MONTHS = (
    'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
    'September', 'October', 'November', 'December',
)


class _Part(typing.NamedTuple):
    """One of the parts a chart's bars are split into: its key in a day's
    numbers, its name, its colour's class, and what the legend adds to the
    name."""
    key: str
    name: str
    colour: str
    note: str = ''


def read_released(path):
    """The day each version came out, from the notices copies of ChemKova
    read, or None if the file can't be read."""
    try:
        with open(path, encoding='utf-8') as file:
            notices = json.load(file).get('notices', ())
    except (OSError, ValueError, AttributeError):
        return None
    released = dict(_BEFORE_NOTICES)
    for notice in notices:
        version = str(notice.get('id', ''))
        date = str(notice.get('date', ''))
        if re.fullmatch(r'[0-9.]{1,24}', version) and re.fullmatch(
            r'\d{4}-\d{2}-\d{2}', date
        ):
            released[version] = date
    return released


def _by_version(days):
    """Each day's copies by release, without the developer's own builds: the
    three newest releases, the newest darkest, and older ones together.
    1.0.0 and 1.0.1 can't be told apart, so they're one."""
    def number(version):
        return [int(digits) for digits in re.findall(r'\d+', version)[:3]]

    seen = sorted(
        {
            version
            for day in days.values()
            for version in day.get('versions', {})
            if not _is_dev(version)
        },
        key=number, reverse=True,
    )
    shown = seen[:3]
    parts = [
        _Part(version, _FIRST_NAME if version == _FIRST else version,
              f'p{place}')
        for place, version in enumerate(shown, start=1)
    ]
    if len(seen) > len(shown):
        parts.append(_Part(_OLDER, _OLDER, 'rest'))
    values = {}
    for date, day in days.items():
        split = values[date] = {}
        for version, count in day.get('versions', {}).items():
            if _is_dev(version):
                continue
            key = version if version in shown else _OLDER
            split[key] = split.get(key, 0) + count
    return parts, values


def _by_platform(days):
    parts = [
        _Part(name, name, f'p{place}')
        for place, name in enumerate(_PLATFORM_ORDER, start=1)
    ]
    values = {
        date: dict(day.get('platforms', {})) for date, day in days.items()
    }
    seen = {name for split in values.values() for name in split}
    if 'unknown' in seen:
        parts.append(
            _Part('unknown', 'Not stated', 'rest', f' ({_FIRST_NAME})')
        )
    if 'other' in seen:
        parts.append(_Part('other', 'Other', 'other'))
    return parts, values


_SOURCES = [
    _Part('website', 'Through website', 'p1'),
    _Part('bell', 'Through bell', 'p3'),
]


def _downloads(days):
    """Each day's clicks on the download buttons, from the first day there
    was one: by where they were clicked, and by platform."""
    counted = {**_clicks(days), **_clicks(days, 'updates')}
    by_source = {}
    by_platform = {}
    for date in counted:
        day = days[date]
        by_source[date] = {
            'website': sum(day.get('clicks', {}).values()),
            'bell': sum(day.get('updates', {}).values()),
        }
        split = by_platform[date] = {}
        for key in ('clicks', 'updates'):
            for name, count in day.get(key, {}).items():
                split[name] = split.get(name, 0) + count
    return by_source, by_platform


def _github(readings):
    """How often the releases' files were downloaded each day as GitHub
    counts them, by platform: how far each reading's counts grew since the
    one before, which came on the day before it, as for _new_since."""
    new = {}
    before = None
    for date, counts in sorted(readings.items()):
        platforms = {
            name: count
            for name, count in counts.items()
            if name not in ('total', 'versions')
        }
        if before is not None:
            day = _date(date) - datetime.timedelta(days=1)
            new[day.isoformat()] = {
                name: max(count - before.get(name, 0), 0)
                for name, count in platforms.items()
            }
        before = platforms
    return new


def _chart_dates(last, first):
    """The days the charts show, the newest first, as the tables list them:
    back to [first], or to the Monday _CHART_WEEKS weeks ago."""
    start = max(
        first, _monday(last) - datetime.timedelta(weeks=_CHART_WEEKS - 1)
    )
    return [
        last - datetime.timedelta(days=back)
        for back in range((last - start).days + 1)
    ]


def _change(values, week, since):
    """How a week's days differ from the same weekdays of the week before,
    as text and a class, or None if nothing was counted then or the page
    doesn't reach back that far. A day not counted yet is none."""
    def total(date):
        value = values.get(date.isoformat(), 0)
        return sum(value.values()) if isinstance(value, dict) else value

    before = [date - datetime.timedelta(days=7) for date in week]
    if max(before) < since:
        return None
    change = sum(map(total, week)) - sum(map(total, before))
    if change > 0:
        return f'▲ +{_number(change)}', 'up'
    if change < 0:
        return f'▼ −{_number(-change)}', 'down'
    return '±0', 'same'


def _chart(values, noun, dates, marks, since, parts=None, plot=150):
    """A bar for each of [dates], the newest on the left, with its number
    above it and, above a week's first bar shown, the week's sum. [values]
    has a number for each day counted, or with [parts] a number for each
    part, drawn from the baseline up in their order: the bar shows their
    shares, and pointing at it or clicking it shows its day and their
    numbers, through CSS alone. [marks] has the releases and how many
    Shorts came out on a day."""
    def total(date):
        value = values.get(date.isoformat())
        if value is None:
            return None
        return value if parts is None else sum(value.values())

    totals = {date: total(date) for date in dates}
    peak = max((count for count in totals.values() if count), default=0)
    unit = min(24, (plot - 24) / peak) if peak else 0
    weeks = {}
    for date in dates:
        weeks.setdefault(_monday(date), []).append(date)
    newest = _monday(dates[0])

    out = []
    for index, date in enumerate(dates):
        week = weeks[_monday(date)]
        count = totals[date]
        heading = ''
        if date == week[0]:
            counted = [totals[day] for day in week if totals[day] is not None]
            name = f'Week {date.isocalendar()[1]}'
            change = ''
            if _monday(date) == newest:
                if date.weekday() != 6:
                    name += ', so far'
                changed = _change(values, week, since) if counted else None
                if changed:
                    change = f' <i class="{changed[1]}">{changed[0]}</i>'
            heading = (
                f'<span><small>{name}</small>'
                f'<b>{_number(sum(counted)) if counted else "–"}{change}</b>'
                '</span>'
            )

        pieces = []
        if parts and count:
            split = values[date.isoformat()]
            pieces = [
                (part, split[part.key])
                for part in parts
                if split.get(part.key)
            ]
        if not count:
            bars = ''
        elif parts is not None:
            bars = ''.join(
                f'<i class="{part.colour}" '
                f'style="height:{max(round(number * unit), 2)}px"></i>'
                for part, number in reversed(pieces)
            )
        else:
            colour = 'this' if _monday(date) == newest else 'then'
            height = max(round(count * unit), 2)
            bars = f'<i class="{colour}" style="height:{height}px"></i>'

        tip = ''.join(
            f'<span><span><i class="{part.colour}"></i>'
            f'{html.escape(part.name)}</span><b>{_number(number)}</b></span>'
            for part, number in reversed(pieces)
        )
        if count is None:
            tip += '<span>Not counted yet</span>'
            label = 'not counted yet'
        else:
            tip += (
                f'<span><span>{noun if parts is None else "All"}</span>'
                f'<b>{_number(count)}</b></span>'
            )
            label = f'{noun} {_number(count)}'

        releases, shorts = marks.get(date.isoformat(), ((), 0))
        marked = (
            f'<b>{html.escape(", ".join(releases))}</b>' if releases else ''
        )
        if shorts:
            dots = '●' * shorts if shorts <= 4 else f'● {shorts}'
            marked += f'<br><i>{dots}</i>'
        classes = 'day first' if date == week[0] and index else 'day'
        # A week with few days is still as wide as its heading, so the
        # next week's heading never runs into it.
        style = (
            f' style="margin-right:{9.5 - 2.375 * len(week):g}rem"'
            if date == week[-1] and len(week) < 4
            else ''
        )
        side = ' left' if index and index >= len(dates) - 4 else ''
        out.append(
            f'<div class="{classes}" tabindex="0" role="img" '
            f'aria-label="{_day_name(date)}: {label}"{style}>'
            f'<span class="week">{heading}</span>'
            f'<span class="plot" style="height:{plot}px">'
            f'<b>{"–" if count is None else _number(count)}</b>{bars}</span>'
            f'<span class="date">{_weekday(date)[0]}<br>{date.day}</span>'
            f'<span class="marks">{marked}</span>'
            f'<span class="tip{side}"><b>{_day_name(date)}</b>{tip}</span>'
            '</div>'
        )
    return f'<div class="scroll"><div class="chart">{"".join(out)}</div></div>'


def _legend(parts=None):
    """What a chart's colours stand for: its parts, or this week and the
    weeks before it."""
    entries = (
        [('this', 'This week'), ('then', 'Earlier weeks')]
        if parts is None
        else [(part.colour, part.name + part.note) for part in parts]
    )
    return '<ul class="legend">' + ''.join(
        f'<li><i class="{colour}"></i>{html.escape(name)}</li>'
        for colour, name in entries
    ) + '</ul>'


def _pick(name, label, views):
    """A switch between [views], each a name and what it shows, which works
    without a script: the first is shown until another is chosen."""
    radios = ''.join(
        f'<input type="radio" name="{name}" id="{name}-{number}"'
        f'{" checked" if number == 1 else ""}>'
        f'<label for="{name}-{number}">{text}</label>'
        for number, (text, _) in enumerate(views, start=1)
    )
    shown = ''.join(f'<div>{view}</div>' for _, view in views)
    return (
        f'<div class="pick"><span class="by">{label}</span>{radios}'
        f'<div class="views">{shown}</div></div>'
    )


def _shorts(youtube, reading):
    """Every Short at the same age: its views by the end of the day it went
    up, by the end of the two days after, and now, with its likes and
    comments. The highest of a column is highlighted, and the middle value
    stands below as what's typical."""
    videos = reading.get('videos', ())
    if not videos:
        return ''

    def after(video, days):
        if not video.get('published'):
            return None
        night = _date(video['published']) + datetime.timedelta(days=days)
        for other in youtube.get(night.isoformat(), {}).get('videos', ()):
            if other.get('id') == video.get('id'):
                return other.get('views')
        return None

    rows = [
        (video, [after(video, 1), after(video, 3), video.get('views'),
                 video.get('likes'), video.get('comments')])
        for video in videos
    ]
    columns = [
        [numbers[column] for _, numbers in rows if numbers[column] is not None]
        for column in range(5)
    ]
    year = max(video.get('published', '') for video in videos)[:4]

    def cell(number, column):
        if number is None:
            return '<td>–</td>'
        if number and number == max(columns[column]):
            return f'<td><span class="fill">{_number(number)}</span></td>'
        return f'<td>{_number(number)}</td>'

    def published(video):
        if not video.get('published'):
            return ''
        date = _date(video['published'])
        other_year = '' if str(date.year) == year else f' {date.year}'
        return _day_name(date) + other_year

    def middle(numbers):
        if not numbers:
            return '–'
        ordered = sorted(numbers)
        half = len(ordered) // 2
        if len(ordered) % 2:
            return _number(ordered[half])
        return _number((ordered[half - 1] + ordered[half] + 1) // 2)

    body = ''.join(
        '<tr><th scope="row"><a href="https://www.youtube.com/watch?v='
        f'{html.escape(video.get("id", ""))}">'
        f'{html.escape(video.get("title", ""))}</a></th>'
        f'<td>{published(video)}</td>'
        + ''.join(
            cell(number, column) for column, number in enumerate(numbers)
        )
        + '</tr>'
        for video, numbers in rows
    )
    typical = (
        '<tfoot><tr><th scope="row">A typical Short<small>The middle value '
        f'of the {len(videos)} Shorts</small></th><td></td>'
        + ''.join(f'<td>{middle(numbers)}</td>' for numbers in columns)
        + '</tr></tfoot>'
        if len(videos) > 1
        else ''
    )
    return (
        '<h3>Every Short at the same age</h3>'
        '<div class="scroll"><table class="shorts"><thead><tr>'
        '<th scope="col">Short</th><th scope="col">Published</th>'
        '<th scope="col">Upload day</th><th scope="col">First 3 days</th>'
        '<th scope="col">Now</th><th scope="col">Likes</th>'
        '<th scope="col">Comments</th></tr></thead>'
        f'<tbody>{body}</tbody>{typical}</table></div>'
    )


def _every_day(columns, last, released, shorts):
    """A table a month, closed until opened, with what each day counted and,
    above a week's days, the week's sums. [released] and [shorts] say which
    versions and Shorts came out on a day."""
    dates = sorted(
        set().union(*(values for _, values in columns)), reverse=True
    )

    def sums(monday):
        week = [
            (monday + datetime.timedelta(days=offset)).isoformat()
            for offset in range(7)
        ]
        cells = ''
        for _, values in columns:
            counted = [values[date] for date in week if date in values]
            cells += f'<td>{_number(sum(counted)) if counted else "–"}</td>'
        return cells

    def that_day(date):
        lines = [
            f'<b>{html.escape(version)}</b> came out'
            for version in released.get(date, ())
        ]
        lines += [
            f'<i>●</i> {html.escape(title)}' for title in shorts.get(date, ())
        ]
        return '<br>'.join(lines)

    months = {}
    for date in dates:
        months.setdefault(date[:7], []).append(date)
    head = ''.join(f'<th scope="col">{name}</th>' for name, _ in columns)
    parts = []
    for month, days in months.items():
        rows = ''
        week = None
        for date in days:
            day = _date(date)
            if _monday(day) != week:
                week = _monday(day)
                now = week == _monday(last)
                so_far = ', so far' if now and last.weekday() != 6 else ''
                rows += (
                    f'<tr class="week{" now" if now else ""}"><th scope="row">'
                    f'Week {day.isocalendar()[1]}{so_far}</th>{sums(week)}'
                    '<td></td></tr>'
                )
            rows += (
                f'<tr><th scope="row">{_day_name(day)}</th>'
                + ''.join(
                    '<td>'
                    f'{_number(values[date]) if date in values else "–"}</td>'
                    for _, values in columns
                )
                + f'<td>{that_day(date)}</td></tr>'
            )
        parts.append(
            f'<details><summary>{_LONG_MONTHS[int(month[5:]) - 1]} '
            f'{month[:4]}</summary><div class="scroll"><table class="days">'
            f'<thead><tr><th scope="col">Day</th>{head}'
            '<th scope="col">That day</th></tr></thead>'
            f'<tbody>{rows}</tbody></table></div></details>'
        )
    return ''.join(parts)


_NONE = '<p class="none">No numbers yet.</p>'
# The outgoing-link icon after a link that opens another website.
_EXT = (
    '<svg class="ext" viewBox="0 0 16 16" width="16" height="16" '
    'aria-hidden="true"><path d="M9 2.5h4.5V7M13.5 2.5 7.5 8.5M11.5 9.5v3a1 1 '
    '0 0 1-1 1h-7a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1h3" fill="none" '
    'stroke="currentColor" stroke-width="1.5" stroke-linecap="round" '
    'stroke-linejoin="round"/></svg>'
)


def render_page(stats):
    days = stats.get('days', {})
    youtube = stats.get('youtube', {})
    reading = stats.get('latest', {}).get('youtube') or (
        youtube[max(youtube)] if youtube else {}
    )
    views = _new_since(youtube, _views)
    subscribers = _new_since(
        {date: counts for date, counts in youtube.items()
         if 'subscribers' in counts},
        lambda counts: counts['subscribers'],
    )
    copies = {date: day['desktop'] for date, day in days.items()}
    visitors = {date: day['visits'] for date, day in days.items()}
    by_source, by_platform = _downloads(days)
    github = _github(stats.get('downloads', {}))

    released = {}
    for version, date in sorted(stats.get('released', {}).items()):
        released.setdefault(date, []).append(version)
    shorts = {}
    for video in reversed(reading.get('videos', ())):
        if video.get('published'):
            shorts.setdefault(video['published'], []).append(
                video.get('title', '')
            )
    marks = {
        date: (released.get(date, ()), len(shorts.get(date, ())))
        for date in set(released) | set(shorts)
    }

    counted = set(days) | set(views) | set(subscribers) | set(github)
    warning = (
        f'<p class="lead"><strong>{html.escape(stats["warning"])}</strong></p>'
        if stats.get('warning')
        else ''
    )
    up_to = ''
    copies_section = downloads_section = visitors_section = _NONE
    every_day = _NONE
    shown = []
    if counted:
        last = _date(max(counted))
        since = _date(min(counted))
        dates = _chart_dates(last, since)
        up_to = (
            f'<p class="upto">Counted up to <b>{_day_name(last)} '
            f'{last.year}</b>.</p>'
        )

        def chart(values, noun, parts=None, plot=150):
            return _chart(values, noun, dates, marks, since, parts, plot) + (
                _legend(parts)
            )

        if days:
            versions, by_version = _by_version(days)
            platforms, by_system = _by_platform(days)
            copies_section = _pick('copies', 'Split by', [
                ('Nothing', chart(copies, 'Copies running')),
                ('Version', chart(by_version, 'Copies running', versions)),
                ('Platform', chart(by_system, 'Copies running', platforms)),
            ])
            visitors_section = chart(visitors, 'Visitors')
        systems = [
            _Part(name, name, f'p{place}')
            for place, name in enumerate(_PLATFORM_ORDER, start=1)
        ]
        downloads = []
        if by_source:
            downloads += [
                ('Website or bell',
                 chart(by_source, 'Downloads', _SOURCES, plot=80)),
                ('Platform',
                 chart(by_platform, 'Downloads', systems, plot=80)),
            ]
        if github:
            if any('other' in split for split in github.values()):
                systems = [*systems, _Part('other', 'Other', 'other')]
            downloads.append(
                ('GitHub', chart(github, 'Downloads', systems, plot=80))
            )
        if downloads:
            downloads_section = _pick('downloads', 'Split by', downloads)
        if views:
            shown.append(('Views', chart(views, 'Views')))
        if subscribers:
            shown.append(
                ('New subscribers', chart(subscribers, 'New subscribers'))
            )
        every_day = _every_day(
            (
                ('Copies running', copies),
                ('Downloads through website', _clicks(days)),
                ('Downloads through bell', _clicks(days, 'updates')),
                ('Website visitors', visitors),
                ('Views', views),
                ('New subscribers', subscribers),
            ),
            last, released, shorts,
        )

    youtube_section = (
        _pick('youtube', 'Show', shown) if shown else ''
    ) + _shorts(youtube, reading) or _NONE

    return f'''<!-- SPDX-FileCopyrightText: 2026 M. Pauline Peters -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="robots" content="noindex">
  <title>Stats · ChemKova</title>
  <link rel="icon" href="../assets/icon.svg" type="image/svg+xml">
  <link rel="icon" href="../assets/icon-32.png" type="image/png" sizes="32x32">
  <link rel="apple-touch-icon" href="../assets/apple-touch-icon.png">
  <link rel="stylesheet" href="../style.css">
</head>
<body>
  <header class="top">
    <div class="wrap">
      <a class="brand" href="../index.html"><img src="../assets/icon.svg" alt="" width="28" height="28">ChemKova</a>
      <nav class="main" aria-label="Main">
        <a href="../index.html#start">Get started</a>
        <a href="../roadmap">Roadmap</a>
        <a href="https://www.youtube.com/@chemkova">Videos{_EXT}<span class="visually-hidden"> (YouTube)</span></a>
      </nav>
      <nav class="top" aria-label="More links">
        <a href="https://github.com/emXXina/ChemKova">GitHub{_EXT}</a>
      </nav>
    </div>
  </header>

  <main class="wrap stats">
    <h1>ChemKova in numbers</h1>
    <p class="lead">Totals per day and per week, counted each night from the web server's logs, from GitHub and from YouTube. No cookies, no scripts, and nobody is tracked; the <a href="../datenschutz.html">privacy notice</a> (in German) says how it's counted.</p>{warning}
    {up_to}

    <section id="copies">
      <h2>Copies running</h2>
      {copies_section}
    </section>

    <section id="downloads">
      <h2>Downloads</h2>
      {downloads_section}
    </section>

    <section id="visitors">
      <h2>Website visitors</h2>
      {visitors_section}
    </section>

    <section id="youtube">
      <h2>YouTube</h2>
      {youtube_section}
    </section>

    <section id="every-day">
      <h2>Every day</h2>
      <p class="note">All of the above, a line per day, with each week's sum above its days</p>
      {every_day}
    </section>

    <details class="how">
      <summary>How this is counted</summary>
      <p><b>Weeks</b> run from Monday to Sunday, German time. A finished week never changes; only the running week grows, and ▲ and ▼ compare it with the same weekdays of the week before.</p>
      <p><b>Copies running.</b> Each copy asks this server for news of new versions once a day, and every request counts. From 1.0.4 on a copy asks once every calendar day; older copies can skip a day, so the numbers rise as people update. Copies with the check turned off, or offline, aren't in it, and neither are the developer's own builds between releases.</p>
      <p><b>Downloads.</b> Every click on the website's download buttons, and on those of the update page that the bell in ChemKova leads to, without crawlers. A download cancelled when choosing where to save it counts too. GitHub shows what GitHub itself counts for the releases' files, crawlers and repeated downloads included, so it only shows a rough trend; the clicks above are in it too.</p>
      <p><b>Visitors.</b> Browsers that loaded a page's style sheet that day, each address once, which leaves out most crawlers.</p>
      <p><b>YouTube.</b> As YouTube shows it publicly, read each night. A view counts whenever a Short starts, replays too. The upload day ends at midnight; the first 3 days are the upload day and the two after it. What was already there at the first reading belongs to no day.</p>
    </details>
  </main>

  <footer>
    <div class="wrap">
      <span>© 2026 M. Pauline Peters</span>
      <nav aria-label="Legal">
        <a href="../impressum.html">Impressum</a>
        <a href="../datenschutz.html">Datenschutz</a>
      </nav>
    </div>
  </footer>
</body>
</html>
'''


def _write(path, text):
    temporary = f'{path}.tmp'
    with open(temporary, 'w', encoding='utf-8', newline='\n') as file:
        file.write(text)
    os.replace(temporary, path)


def update(
    stats, lines, today, releases=None, youtube=None, zone=None, released=None
):
    """[stats] with the days in [lines] before [today] added, and today's
    reading of GitHub's download counts if [releases] were fetched, and of
    YouTube's if [youtube], the channel and its videos, was. [zone] is the
    server's own time zone now, as in '+0100'; a 'warning' says when it or
    the lines' isn't German time, until a run that finds them right.
    [released] is the day each version came out, kept from the run before
    when it isn't given."""
    other_zones = {}
    days = merge_days(
        stats.get('days', {}), count_logs(lines or (), other_zones), today
    )
    if zone and zone not in german_offsets(_date(today)):
        other_zones.setdefault(zone, today)
    warning = (
        stats.get('warning') if lines is None
        else time_zone_warning(other_zones)
    )
    # A day keeps its first reading, the night's, so a run during the day
    # doesn't move what's charted as new each day; 'latest' holds the
    # newest for the totals.
    latest = dict(stats.get('latest', {}))
    downloads = dict(stats.get('downloads', {}))
    if releases is not None:
        latest['downloads'] = count_downloads(releases)
        downloads.setdefault(today, latest['downloads'])
    readings = dict(stats.get('youtube', {}))
    if youtube is not None:
        latest['youtube'] = count_youtube(*youtube)
        readings.setdefault(today, latest['youtube'])
    return {
        'latest': latest,
        'format': 'chemkova-stats',
        'version': 1,
        'updated': stats.get('updated', today) if lines is None else today,
        **({'warning': warning} if warning else {}),
        'released': dict(
            sorted((released or stats.get('released', {})).items())
        ),
        'days': days,
        'downloads': dict(sorted(downloads.items())),
        'youtube': dict(sorted(readings.items())),
    }


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument(
        '--logs', default='/var/log/apache2/chemkova-access.log*'
    )
    parser.add_argument(
        '--out', default=os.path.join(here, '..', 'public', 'stats')
    )
    parser.add_argument('--no-github', action='store_true')
    parser.add_argument(
        '--youtube-key', default='~/.config/chemkova-stats/youtube-api-key'
    )
    parser.add_argument('--no-logs', action='store_true')
    arguments = parser.parse_args()

    os.makedirs(arguments.out, exist_ok=True)
    stats_path = os.path.join(arguments.out, 'stats.json')
    try:
        with open(stats_path, encoding='utf-8') as file:
            stats = json.load(file)
    except FileNotFoundError:
        stats = {}

    releases = None
    if not arguments.no_github:
        try:
            releases = fetch_releases()
        except (OSError, ValueError) as error:
            print(f'GitHub: {error}', file=sys.stderr)

    youtube = None
    key = read_key(arguments.youtube_key)
    if key:
        try:
            youtube = fetch_youtube(key)
        except (OSError, ValueError, KeyError) as error:
            # Errors name neither the address nor the key.
            print(f'YouTube: {error}', file=sys.stderr)

    stats = update(
        stats,
        None if arguments.no_logs else read_logs(arguments.logs),
        datetime.date.today().isoformat(),
        releases,
        youtube,
        time.strftime('%z'),
        read_released(os.path.join(here, '..', 'public', 'notices.json')),
    )
    if stats.get('warning'):
        print(stats['warning'], file=sys.stderr)
    _write(stats_path, json.dumps(stats, indent=1) + '\n')
    _write(os.path.join(arguments.out, 'index.html'), render_page(stats))


if __name__ == '__main__':
    main()

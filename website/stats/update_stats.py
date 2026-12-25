# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

"""Writes chemkova.com/stats: how many copies of ChemKova ran each day, how
many people visited the website, how often releases were downloaded, and
how often the videos on YouTube were watched.

It reads Apache's access logs, keeps nothing but totals per day, and writes
them to stats.json and a page showing them, index.html, both in
website/public/stats/, which git ignores. IP addresses are only compared in
memory to tell one visitor from the next, and are never written anywhere.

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
import math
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
    who loaded the pages' style sheet, which crawlers leave alone, and who
    clicked a download button, which apache-downloads.conf forwards. A
    browser names the page a click came from, while a crawler that passes
    for one mostly doesn't.

    A copy asks once a day, so every request is a copy, whatever address it
    comes from: comparing addresses made a whole university one copy. Builds
    between releases are the developer's own, counted apart as 'dev'.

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
                # By its address, so trying again after cancelling is one.
                clicks.setdefault(date, set()).add((address, path, *file.groups()))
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
        for _, _, kind, system in clicks.get(date, ()):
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


def _average(values):
    """The mean as text, with a decimal while it's small enough to matter."""
    mean = sum(values) / len(values)
    if mean >= 10 or mean == int(mean):
        return _number(round(mean))
    return f'{mean:.1f}'


def _short_date(date):
    return f'{date.day} {_MONTH_NAMES[date.month - 1]}'


def _recent(values):
    """[values] of the last seven days up to the newest, which the page's
    averages and shares are of and its charts highlight."""
    if not values:
        return {}
    first = (_date(max(values)) - datetime.timedelta(days=6)).isoformat()
    return {date: value for date, value in values.items() if date >= first}


class _Bar(typing.NamedTuple):
    """One bar of a chart: the first day it's for, its number, None for none,
    the lines it shows when clicked, and whether it's drawn strongly. One
    that's split has [parts], from the bottom up, each with its colour's
    name and its number."""

    start: datetime.date
    value: typing.Optional[float]
    tip: typing.Tuple[str, ...] = ()
    strong: bool = True
    parts: typing.Tuple[typing.Tuple[str, float], ...] = ()


class _Split(typing.NamedTuple):
    """How a chart's bars are split: each group's name and colour from the
    bottom up, and each day's numbers by group."""

    colours: typing.Dict[str, str]
    days: typing.Dict[str, typing.Dict[str, int]]


def _day_bars(values, split=None):
    """A bar a day for the last four weeks, or fewer while there are fewer,
    the last seven drawn strongly."""
    last = _date(max(values))
    span = (last - _date(min(values))).days + 1
    count = max(7, min(28, span))
    bars = []
    for back in range(count - 1, -1, -1):
        day = last - datetime.timedelta(days=back)
        date = day.isoformat()
        value = values.get(date)
        if value is None:
            bars.append(_Bar(day, None))
            continue
        parts = _parts(split, [date])
        bars.append(_Bar(
            day, value,
            (f'{_weekday(day)}, {_long_date(date)}: {_number(value)}',
             *(f'{name}: {_average([number])}' for name, number in parts)),
            back < 7 or split is not None,
            tuple((split.colours[name], number) for name, number in parts),
        ))
    return bars


def _parts(split, dates):
    """The mean of [dates] for each of [split]'s groups that has any."""
    if split is None:
        return []
    means = (
        (name, sum(split.days.get(d, {}).get(name, 0) for d in dates)
         / len(dates))
        for name in split.colours
    )
    return [(name, mean) for name, mean in means if mean]


def _week_bars(values, combine, split=None):
    """A bar a calendar week, from Monday to Sunday, for up to a year. One
    that isn't whole, as the running week mostly is, is drawn faintly.
    [combine] is 'mean' for numbers a day, 'sum' for what's new, 'last' for
    totals."""
    first, last = _date(min(values)), _date(max(values))
    monday = last - datetime.timedelta(days=last.weekday())
    first_monday = first - datetime.timedelta(days=first.weekday())
    count = max(7, min(52, (monday - first_monday).days // 7 + 1))
    bars = []
    for back in range(count - 1, -1, -1):
        start = monday - datetime.timedelta(days=7 * back)
        end = start + datetime.timedelta(days=6)
        dates = [
            date for date in sorted(values)
            if start.isoformat() <= date <= end.isoformat()
        ]
        if not dates:
            bars.append(_Bar(start, None))
            continue
        week = [values[date] for date in dates]
        a_day = ''
        if combine == 'mean':
            value = sum(week) / len(week)
            a_day = ' a day'
        elif combine == 'sum':
            value = sum(week)
        else:
            value = week[-1]
        since, until = max(start, first), min(end, last)
        days = _long_date(until.isoformat())
        if since < until:
            days = f'{_short_date(since)} to {days}'
        so_far = ', so far' if until < end else ''
        parts = _parts(split, dates)
        bars.append(_Bar(
            start, value,
            (f'{days}{so_far}: {_average([value])}{a_day}',
             *(f'{name}: {_average([mean])}' for name, mean in parts)),
            since == start and until == end or split is not None,
            tuple((split.colours[name], mean) for name, mean in parts),
        ))
    return bars


def _scale(top):
    """The values of a chart's horizontal lines: at most five even steps of
    1, 2 or 5 times a power of ten, from 0 to the first at or above [top]."""
    unit = 1
    while True:
        for step in (unit, 2 * unit, 5 * unit):
            if 5 * step >= top:
                steps = max(1, math.ceil(top / step))
                return [index * step for index in range(steps + 1)]
        unit *= 10


def _paint(colour):
    """The attribute that fills a bar in [colour]. A pattern is named in the
    page itself, as a style sheet's url() may be looked up in its own file."""
    if colour.endswith('-dev'):
        return f'style="fill:url(#{colour})"'
    return f'class="{colour}"'


def _patterns():
    """The stripes for builds between releases, in each version's colour.
    Hidden by its size, as patterns in an SVG that isn't displayed don't
    show."""
    return (
        '<svg class="patterns" width="0" height="0" aria-hidden="true"><defs>'
        + ''.join(
            f'<pattern id="part{index}-dev" width="5" height="5" '
            f'patternUnits="userSpaceOnUse" patternTransform="rotate(45)">'
            f'<rect class="part{index}" width="5" height="5"/>'
            f'<rect class="stripe" width="2" height="5"/></pattern>'
            for index in range(1, 7)
        )
        + '</defs></svg>'
    )


def _draw_bars(bars, label, width, by_week):
    """An SVG of [bars]. A bar's dates and number show above it while it's
    pointed at, and stay after a click or tap, which focuses it, so that
    works without a script."""
    lines = _scale(max(bar.value for bar in bars if bar.value is not None))
    # As wide as its panel is on a desktop, so the text keeps its size.
    left = 42
    above = 26
    plot = 110
    base = above + plot
    height = base + 20
    slot = (width - left) / len(bars)
    thick = max(min(slot - 2, 22), 1)
    parts = [
        f'<svg class="chart" viewBox="0 0 {width} {height}" role="img" '
        f'aria-label="{html.escape(label)}">',
    ]
    if not by_week:
        recent = 7 * slot
        parts.append(
            f'<rect class="recent" x="{width - recent:.1f}" y="0" '
            f'width="{recent:.1f}" height="{base}"/>'
            f'<text x="{width - recent / 2:.1f}" y="14" '
            f'text-anchor="middle">last 7 days</text>'
        )
    for line in lines:
        y = base - plot * line / lines[-1]
        parts.append(
            f'<line class="{"grid" if line else "axis"}" x1="{left}" '
            f'x2="{width}" y1="{y:.1f}" y2="{y:.1f}"/>'
            f'<text x="{left - 8}" y="{y + 4:.1f}" text-anchor="end">'
            f'{_number(line)}</text>'
        )
    # Dates stand under Mondays, or under every few weeks' bar, counted back
    # from the last so the newest always has one.
    every = max(1, math.ceil(52 / slot))
    tips = []
    for index, (start, value, tip, strong, split) in enumerate(bars):
        middle = left + (index + 0.5) * slot
        back = len(bars) - 1 - index
        if back % every == 0 if by_week else start.weekday() == 0:
            parts.append(
                f'<text x="{min(middle, width - 20):.1f}" y="{height - 4}" '
                f'text-anchor="middle">{_short_date(start)}</text>'
            )
        if value is None:
            continue
        tall = plot * value / lines[-1]
        x = middle - thick / 2
        colours = split or (('now' if strong else 'earlier', value),)
        foot = float(base)
        for place, (colour, number) in enumerate(colours, start=1):
            piece = plot * number / lines[-1]
            on_top = place == len(colours)
            round_ = min(3, thick / 2, piece) if on_top else 0
            # A gap to the next piece, where there's room for one.
            drawn = piece if on_top or piece < 3 else piece - 1
            parts.append(
                f'<path {_paint(colour)} '
                f'd="M{x:.1f} {foot:.1f}v{-(drawn - round_):.1f}'
                f'q0 {-round_:.1f} {round_:.1f} {-round_:.1f}'
                f'h{thick - 2 * round_:.1f}'
                f'q{round_:.1f} 0 {round_:.1f} {round_:.1f}'
                f'v{drawn - round_:.1f}z"/>'
            )
            foot -= piece
        # A slot's full height takes the pointer, as a short bar is hard to
        # hit. Focused by clicks only: the table below serves the keyboard.
        wide = 6.6 * max(map(len, tip)) + 14
        high = 16 * len(tip) + 5
        centre = min(max(middle, wide / 2 + 1), width - wide / 2 - 1)
        y = max(base - tall - high - 5, 1)
        says = ''.join(
            f'<text x="{centre:.1f}" y="{y + 15 + 16 * line:.1f}" '
            f'text-anchor="middle">{html.escape(text)}</text>'
            for line, text in enumerate(tip)
        )
        tips.append(
            f'<g class="bar" tabindex="-1"><rect class="hit" '
            f'x="{middle - slot / 2:.1f}" y="{above}" '
            f'width="{slot:.1f}" height="{plot}"/>'
            f'<g class="tip"><rect x="{centre - wide / 2:.1f}" y="{y:.1f}" '
            f'width="{wide:.1f}" height="{high}" rx="4"/>{says}</g></g>'
        )
    # After all the bars, so none covers another's number.
    return ''.join([*parts, *tips, '</svg>'])


def bar_chart(values, label, combine, width=400, split=None):
    """[values] (date to number) as two charts, by day and by week, of which
    the page's switch shows one."""
    if not values:
        return ''
    days = _draw_bars(_day_bars(values, split), f'{label}, by day', width, False)
    weeks = _draw_bars(
        _week_bars(values, combine, split), f'{label}, by week', width, True
    )
    legend = ''
    if split:
        legend = '<ul class="legend">' + ''.join(
            f'<li><svg class="chart" viewBox="0 0 12 12" aria-hidden="true">'
            f'<path {_paint(colour)} d="M0 0h12v12h-12z"/></svg>'
            f'{html.escape(name)}</li>'
            for name, colour in split.colours.items()
        ) + '</ul>'
    return (
        f'<div class="charts"><div class="by-day">{days}</div>'
        f'<div class="by-week">{weeks}</div>{legend}</div>'
    )


_OLDER = 'Older'
_FIRST = '1.0.0/1.0.1'


def _by_version(days):
    """The copies of each day by version, for the five newest, and older ones
    together. A version's builds between releases, as in 1.0.2-dev, have its
    colour, striped."""
    def release(version):
        base = version[:-4] if version.endswith('-dev') else version
        # These two can't be told apart once released, so they're one here.
        return _FIRST if base in _FIRST.split('/') else base

    def number(version):
        return [int(digits) for digits in re.findall(r'\d+', version)[:3]]

    seen = {version for day in days.values() for version in day['versions']}
    releases = sorted({release(version) for version in seen}, key=number)
    shown = releases[-5:]
    # By its place among all releases, so a version keeps its colour when
    # newer ones come; five neighbours never share one.
    colours = {_OLDER: 'rest'}
    for index, version in enumerate(releases):
        if version not in shown:
            continue
        colour = f'part{index % 6 + 1}'
        if version in seen:
            colours[version] = colour
        for build in sorted(seen):
            if build.endswith('-dev') and release(build) == version:
                colours[build] = f'{colour}-dev'
    split = {}
    for date, day in days.items():
        groups = split[date] = {}
        for version, count in day['versions'].items():
            name = version if version in colours else _OLDER
            groups[name] = groups.get(name, 0) + count
    if len(shown) == len(releases):
        del colours[_OLDER]
    return _Split(colours, split)


def _by_platform(days):
    order = {
        'Unknown': 'rest', 'Windows': 'part1', 'Linux': 'part2',
        'macOS': 'part3', 'Other': 'other',
    }
    names = {'unknown': 'Unknown', 'other': 'Other'}
    split = {
        date: {names.get(n, n): c for n, c in day['platforms'].items()}
        for date, day in days.items()
    }
    named = {name for groups in split.values() for name in groups}
    return _Split({n: c for n, c in order.items() if n in named}, split)


def _copies_charts(days):
    """The copies running, whole, by version and by platform, with the
    switch that shows one of the three."""
    if not days:
        return ''
    values = {date: day['desktop'] for date, day in days.items()}
    # The chart by version shows the developer's builds too, striped, so
    # its bars are as tall as all of them.
    with_dev = {
        date: day['desktop'] + day.get('dev', 0) for date, day in days.items()
    }
    kinds = (
        ('total', 'Total', None, values),
        ('versions', 'Versions', _by_version(days), with_dev),
        ('platforms', 'Platforms', _by_platform(days), values),
    )
    choices = ''.join(
        f'<label><input type="radio" name="split" id="by-{kind}"'
        f'{"" if split else " checked"}> {name}</label>'
        for kind, name, split, _ in kinds
    )
    charts = ''.join(
        f'<div class="by-{kind}">'
        + bar_chart(
            numbers, f'Copies of ChemKova running a day, {name.lower()}',
            'mean', width=600, split=split,
        )
        + '</div>'
        for kind, name, split, numbers in kinds
    )
    return (
        '<div class="copies"><fieldset class="span"><legend>Show</legend>'
        f'{choices}</fieldset>{_patterns()}{charts}</div>'
    )


def _rows(counts, percent):
    """A table of names with a bar each for their share of the whole, and
    the share in percent or the number itself."""
    total = sum(counts.values())
    rows = []
    for name, count in sorted(counts.items(), key=lambda item: -item[1]):
        share = 100 * count / total if total else 0
        shown = f'{share:.0f} %' if percent else _number(count)
        rows.append(
            f'<tr><th scope="row">{html.escape(name)}</th>'
            f'<td class="track"><span style="width:{share:.1f}%"></span></td>'
            f'<td>{shown}</td></tr>'
        )
    return f'<table class="rows"><tbody>{"".join(rows)}</tbody></table>'


def _sum_of(days, key):
    total = {}
    for day in days:
        for name, count in day.get(key, {}).items():
            total[name] = total.get(name, 0) + count
    return total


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


def _at_day_end(readings, count):
    """What [count] says of each reading, under the day before it, which
    had just ended when it was taken. The first reading is left out, as
    for what's new each day: it was taken when counting was set up, at any
    time of day. So are readings [count] has no number for."""
    totals = {}
    for date, reading in sorted(readings.items())[1:]:
        number = count(reading)
        if number is not None:
            day = _date(date) - datetime.timedelta(days=1)
            totals[day.isoformat()] = number
    return totals


def _gained(new):
    """How much came in the last seven days, from what's new each day."""
    if not new:
        return ''
    return f'+{_number(sum(_recent(new).values()))} in the last 7 days'


def _changed(totals):
    """How much a total changed over the last seven days."""
    if len(totals) < 2:
        return ''
    last = max(totals)
    week_ago = (_date(last) - datetime.timedelta(days=7)).isoformat()
    before = totals[max(
        (date for date in totals if date <= week_ago), default=min(totals)
    )]
    change = totals[last] - before
    if change == 0:
        return 'no change in the last 7 days'
    sign = '+' if change > 0 else '−'
    return f'{sign}{_number(abs(change))} in the last 7 days'


def _youtube_panel(youtube, latest=None):
    heading = (
        '<h2>Videos on <a href="https://www.youtube.com/@chemkova">YouTube</a>'
        '</h2>'
    )
    if not youtube:
        return f'<div>{heading}<p class="none">No numbers yet.</p></div>'
    reading = latest or youtube[max(youtube)]

    totals = ''
    for noun, count in (
        ('subscriber', lambda reading: reading.get('subscribers')),
        ('video', lambda reading: len(reading.get('videos', ()))),
    ):
        number = count(reading)
        if number is None:
            continue
        history = _at_day_end(youtube, count)
        name = f'{noun.capitalize()}s'
        totals += (
            f'<div><h3>{name}</h3>'
            + _headline(
                _number(number), noun if number == 1 else f'{noun}s',
                _changed(history),
            )
            + bar_chart(history, f'{name} on YouTube', 'last')
            + '</div>'
        )
    rows = ''.join(
        f'<tr><td><a href="https://www.youtube.com/watch?v='
        f'{html.escape(video["id"])}">{html.escape(video["title"])}</a></td>'
        f'<td>{_long_date(video["published"]) if video["published"] else ""}'
        f'</td><td>{_number(video["views"])}</td>'
        f'<td>{_number(video["likes"]) if "likes" in video else "–"}</td>'
        f'<td>{_number(video["comments"]) if "comments" in video else "–"}'
        '</td></tr>'
        for video in reading['videos']
    )
    table = (
        '<div class="videos"><table class="days"><thead><tr><th>Video</th>'
        '<th>Published</th><th>Views</th><th>Likes</th><th>Comments</th></tr>'
        f'</thead><tbody>{rows}</tbody></table></div>'
        if rows
        else ''
    )
    new = _new_since(youtube, _views)
    return (
        f'<div>{heading}'
        + _headline(_number(_views(reading)), 'views so far', _gained(new))
        + '</div>'
        + bar_chart(new, 'New views on YouTube', 'sum', width=600)
        + f'<div class="splits">{totals}</div>'
        + table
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


def _clicks_section(days):
    clicks = _clicks(days)
    if not clicks:
        return '<p class="none">No numbers yet.</p>'
    recent = _recent(clicks)
    systems = _sum_of([days[date] for date in recent], 'clicks')
    return (
        _headline(
            _number(sum(recent.values())), 'in the last 7 days',
            ', '.join(
                f'{_number(systems[name])} {name}'
                for name in PLATFORMS if name in systems
            ),
        )
        + bar_chart(clicks, 'Downloads from the website', 'sum')
        + _updates(days)
    )


def _updates(days):
    updates = _recent(_clicks(days, 'updates'))
    if not updates:
        return ''
    systems = _sum_of([days[date] for date in updates], 'updates')
    return _headline(
        _number(sum(updates.values())), 'updates in the last 7 days',
        ', '.join(
            f'{_number(systems[name])} {name}'
            for name in PLATFORMS if name in systems
        ),
    )


def _every_day(days, downloads, youtube):
    """A table a month, the newest open, with what each day counted."""
    columns = (
        ('Copies running', {d: day['desktop'] for d, day in days.items()}),
        ('Website visitors', {d: day['visits'] for d, day in days.items()}),
        ('Website downloads', _clicks(days)),
        ('Updates', _clicks(days, 'updates')),
        ('GitHub downloads', _new_since(
            downloads, lambda reading: reading.get('total', 0))),
        ('New video views', _new_since(youtube, _views)),
        ('Subscribers', _at_day_end(
            youtube, lambda reading: reading.get('subscribers'))),
    )
    months = {}
    for date in sorted(set().union(*(c for _, c in columns)), reverse=True):
        months.setdefault(date[:7], []).append(date)
    head = ''.join(f'<th>{name}</th>' for name, _ in columns)
    parts = []
    for month, dates in months.items():
        rows = ''.join(
            f'<tr><td>{_weekday(_date(date))}, {_long_date(date)}</td>'
            + ''.join(
                f'<td>{_number(c[date]) if date in c else "–"}</td>'
                for _, c in columns
            )
            + '</tr>'
            for date in dates
        )
        parts.append(
            f'<details{"" if parts else " open"}>'
            f'<summary>{_MONTH_NAMES[int(month[5:]) - 1]} {month[:4]}</summary>'
            f'<div class="scroll"><table class="days"><thead><tr><th>Day</th>'
            f'{head}</tr></thead><tbody>{rows}</tbody></table></div></details>'
        )
    return ''.join(parts)


def _headline(number, unit, below):
    return (
        f'<p class="headline"><b>{number}</b> {html.escape(unit)}</p>'
        f'<p class="sub">{html.escape(below)}</p>'
    )


def render_page(stats):
    days = stats.get('days', {})
    downloads = stats.get('downloads', {})
    week = list(_recent(days).values())
    latest = stats.get('latest', {})
    warning = (
        f'<p class="lead"><strong>{html.escape(stats["warning"])}</strong></p>'
        if stats.get('warning')
        else ''
    )
    reading = latest.get('downloads') or (
        downloads[max(downloads)] if downloads else None
    )
    over = (
        'on average over the '
        + ('last 7 days' if len(week) == 7 else 'days counted so far')
    )

    if week:
        copies = _headline(
            _average([day['desktop'] for day in week]), 'a day', over
        )
        visitors = _headline(
            _average([day['visits'] for day in week]), 'a day', over
        )
    else:
        copies = visitors = '<p class="none">No numbers yet.</p>'

    splits = ''
    if any(day['desktop'] for day in week):
        old = any('1.0.0/1.0.1' in day['versions'] for day in days.values())
        splits = (
            '<div class="splits"><div><h3>Versions, last 7 days</h3>'
            + _rows(
                {
                    name: count
                    for name, count in _sum_of(week, 'versions').items()
                    if not _is_dev(name)
                },
                percent=True,
            )
            + '</div><div><h3>Platforms, last 7 days</h3>'
            + _rows(_sum_of(week, 'platforms'), percent=True)
            + '</div></div>'
        )
        note = (
            ' Versions 1.0.0 and 1.0.1 don\'t say which of the two they '
            'are, nor their platform.'
            if old
            else ''
        )
    else:
        note = ''

    if reading:
        by_platform = {
            name: count
            for name, count in reading.items()
            if name not in ('total', 'versions')
        }
        columns = [
            name for name in (*PLATFORMS, 'other') if name in by_platform
        ]
        by_version = ''
        if reading.get('versions'):
            by_version = (
                '<table class="days"><thead><tr><th>Version</th>'
                + ''.join(f'<th>{name}</th>' for name in columns)
                + '<th>All</th></tr></thead><tbody>'
                + ''.join(
                    f'<tr><td>{html.escape(version)}</td>'
                    + ''.join(
                        f'<td>{_number(counts.get(name, 0))}</td>'
                        for name in columns
                    )
                    + f'<td>{_number(sum(counts.values()))}</td></tr>'
                    for version, counts in reading['versions'].items()
                )
                + '</tbody></table>'
            )
        new = _new_since(
            downloads, lambda reading: reading.get('total', 0)
        )
        github = (
            _headline(
                _number(reading['total']), 'so far',
                _gained(new) or 'all releases together',
            )
            + bar_chart(new, 'New downloads from GitHub', 'sum')
            + _rows(by_platform, percent=False)
            + by_version
        )
    else:
        github = '<p class="none">No numbers yet.</p>'

    every_day = _every_day(days, downloads, stats.get('youtube', {}))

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
    </div>
  </header>

  <main class="wrap stats">
    <h1>ChemKova in numbers</h1>
    <p class="lead">Daily totals and nothing else, counted each night from the web server's logs, from GitHub and from YouTube. No cookies, no scripts, and nobody is tracked; the <a href="../datenschutz.html">privacy notice</a> (in German) says how it's counted. Updated on {_long_date(stats['updated'])}.</p>{warning}

    <fieldset class="span">
      <legend>Charts</legend>
      <label><input type="radio" name="span" id="by-day" checked> By day, last 4 weeks</label>
      <label><input type="radio" name="span" id="by-week"> By week, last year</label>
    </fieldset>

    <div class="panels">
      <section class="panel wide">
        <div>
          <h2>Copies of ChemKova running</h2>
          {copies}
        </div>
        {_copies_charts(days)}
        {splits}
        <p class="how">Each copy asks this server for news of new versions once a day, and every request counts, so a day's number is how many did. From version 1.0.4 on, that's once every calendar day instead of every 24 hours, which skipped days, so the numbers rise as people update. Copies with the check turned off, or offline, aren't in it. Builds between releases are the developer's own: the chart by version shows them striped, and nothing else counts them.{note}</p>
      </section>

      <section class="panel">
        <h2>Website visitors</h2>
        {visitors}
        {bar_chart({date: day['visits'] for date, day in days.items()}, 'Website visitors a day', 'mean')}
        <p class="how">Browsers that loaded a page's style sheet that day, which leaves out most crawlers.</p>
        <h2 class="second">Downloads from the website</h2>
        {_clicks_section(days)}
        <p class="how">Clicks on the website's download buttons without crawlers, each visitor once a day for each file. A download cancelled when choosing where to save it counts too.</p>
      </section>

      <section class="panel">
        <h2>Downloads from GitHub</h2>
        {github}
        <p class="how">As GitHub counts them, crawlers and repeated downloads included, so they only show a rough trend.</p>
      </section>

      <section class="panel wide">
        {_youtube_panel(stats.get('youtube', {}), latest.get('youtube'))}
        <p class="how">As YouTube counts them and shows them publicly, read each night, so they lag YouTube Studio by a day or so.</p>
      </section>
    </div>

    <details>
      <summary>Every day as a table</summary>
      {every_day}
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


def update(stats, lines, today, releases=None, youtube=None, zone=None):
    """[stats] with the days in [lines] before [today] added, and today's
    reading of GitHub's download counts if [releases] were fetched, and of
    YouTube's if [youtube], the channel and its videos, was. [zone] is the
    server's own time zone now, as in '+0100'; a 'warning' says when it or
    the lines' isn't German time, until a run that finds them right."""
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
    )
    if stats.get('warning'):
        print(stats['warning'], file=sys.stderr)
    _write(stats_path, json.dumps(stats, indent=1) + '\n')
    _write(os.path.join(arguments.out, 'index.html'), render_page(stats))


if __name__ == '__main__':
    main()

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
import urllib.parse
import urllib.request

RELEASES_URL = 'https://api.github.com/repos/emXXina/ChemKova/releases?per_page=100'
YOUTUBE_HANDLE = '@chemkova'
YOUTUBE_API = 'https://www.googleapis.com/youtube/v3/'
PLATFORMS = ('Windows', 'Linux', 'macOS')

# Apache's combined format, with the host in front in vhost_combined.
_LINE = re.compile(
    r'^(?:\S+:\d+ )?(\S+) \S+ \S+ \[(\d{2})/(\w{3})/(\d{4}):[^\]]*\] '
    r'"(\S+) (\S+)[^"]*" (\d{3}) \S+(?: "([^"]*)" "([^"]*)")?'
)
_MONTH_NAMES = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split()
_MONTHS = {name: number for number, name in enumerate(_MONTH_NAMES, start=1)}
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


def count_logs(lines):
    """Per day, as 'YYYY-MM-DD': who asked for notices.json from ChemKova,
    and who loaded the pages' style sheet, which crawlers leave alone."""
    copies = {}
    visitors = {}
    for line in lines:
        match = _LINE.match(line)
        if not match:
            continue
        address, day, month, year, method, target, status, referrer, agent = (
            match.groups()
        )
        if method != 'GET' or status not in ('200', '304'):
            continue
        if month not in _MONTHS:
            continue
        address = _who(address)
        date = f'{year}-{_MONTHS[month]:02d}-{day}'
        path = target.split('?', 1)[0]
        agent = agent or ''
        if path == '/notices.json':
            app = read_app(agent)
            if app:
                copies.setdefault(date, set()).add((address, *app))
        elif path == '/style.css':
            # Looking at the stats isn't a visit worth counting.
            if not _BOT.search(agent) and '/stats' not in (referrer or ''):
                visitors.setdefault(date, set()).add(address)

    days = {}
    for date in sorted(set(copies) | set(visitors)):
        versions = {}
        platforms = {}
        for _, version, platform in copies.get(date, ()):
            versions[version] = versions.get(version, 0) + 1
            platforms[platform] = platforms.get(platform, 0) + 1
        days[date] = {
            'desktop': len(copies.get(date, ())),
            'versions': dict(sorted(versions.items())),
            'platforms': dict(sorted(platforms.items())),
            'visits': len(visitors.get(date, ())),
        }
    return days


def merge_days(known, counted, today):
    """Adds the whole days in [counted] to [known]. Today isn't over yet,
    and the oldest day in the logs has lost its start to rotation, so a day
    already known only changes when more was counted for it."""
    merged = dict(known)
    for date, day in counted.items():
        if date >= today:
            continue
        old = merged.get(date)
        if old is None or (
            day['desktop'] + day['visits']
            >= old.get('desktop', 0) + old.get('visits', 0)
        ):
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


def bar_chart(values, label, width=400):
    """An SVG of bars, one per day from the first to the last day in
    [values] (date to number), at most 90. Up to two weeks, every bar has its
    number above and its day below, so nothing depends on hovering; beyond
    that the scale's top is named and each bar says its own in a tooltip.
    Days without a number leave a gap."""
    if not values:
        return ''
    last = _date(max(values))
    span = (last - _date(min(values))).days + 1
    count = max(7, min(90, span))
    first = last - datetime.timedelta(days=count - 1)
    top = max(max(values.values()), 1)
    labelled = count <= 14

    # As wide as its panel is on a desktop, so the text keeps its size.
    height = 150
    left = 0 if labelled else 30
    above = 20
    below = 50 if labelled else 20
    slot = (width - left) / count
    bar = max(min(slot - 2, 22), 1)
    plot = height - above - below
    base = above + plot
    parts = [
        f'<svg class="chart" viewBox="0 0 {width} {height}" role="img" '
        f'aria-label="{html.escape(label)}">',
        f'<line class="axis" x1="{left}" x2="{width}" '
        f'y1="{base}" y2="{base}"/>',
    ]
    if not labelled:
        parts += [
            f'<line class="grid" x1="{left}" x2="{width}" '
            f'y1="{above}" y2="{above}"/>',
            f'<text x="{left - 6}" y="{above + 4}" text-anchor="end">'
            f'{_number(top)}</text>',
            f'<text x="{left - 6}" y="{base + 4}" text-anchor="end">0</text>',
            f'<text x="{left}" y="{height - 4}">'
            f'{_long_date(first.isoformat())}</text>',
            f'<text x="{width}" y="{height - 4}" text-anchor="end">'
            f'{_long_date(last.isoformat())}</text>',
        ]
    for index in range(count):
        day = first + datetime.timedelta(days=index)
        date = day.isoformat()
        value = values.get(date)
        middle = left + (index + 0.5) * slot
        if labelled:
            parts.append(
                f'<text x="{middle:.1f}" y="{base + 15}" '
                f'text-anchor="middle">{_weekday(day)[:2]}</text>'
                f'<text x="{middle:.1f}" y="{base + 30}" '
                f'text-anchor="middle">{day.day}</text>'
            )
            if index == 0 or day.day == 1:
                parts.append(
                    f'<text x="{middle:.1f}" y="{base + 45}" '
                    f'text-anchor="middle">{_MONTH_NAMES[day.month - 1]}'
                    '</text>'
                )
        if value is None:
            continue
        tall = plot * value / top
        x = middle - bar / 2
        round_ = min(3, bar / 2, tall)
        number = (
            f'<text class="value" x="{middle:.1f}" y="{base - tall - 5:.1f}" '
            f'text-anchor="middle">{_number(value)}</text>'
            if labelled
            else ''
        )
        # A slot's full height takes the pointer, as a short bar is hard to hit.
        parts.append(
            f'<g><rect class="hit" x="{middle - slot / 2:.1f}" y="{above}" '
            f'width="{slot:.1f}" height="{plot}"/>'
            f'<path d="M{x:.1f} {base}v{-(tall - round_):.1f}'
            f'q0 {-round_:.1f} {round_:.1f} {-round_:.1f}'
            f'h{bar - 2 * round_:.1f}'
            f'q{round_:.1f} 0 {round_:.1f} {round_:.1f}'
            f'v{tall - round_:.1f}z"/>{number}'
            f'<title>{_weekday(day)}, {_long_date(date)}: {_number(value)}'
            '</title></g>'
        )
    parts.append('</svg>')
    return ''.join(parts)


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


def _youtube_panel(youtube, latest=None):
    heading = (
        '<h2>Videos on <a href="https://www.youtube.com/@chemkova">YouTube</a>'
        '</h2>'
    )
    if not youtube:
        return f'<div>{heading}<p class="none">No numbers yet.</p></div>'
    reading = latest or youtube[max(youtube)]

    def counted(number, noun):
        return f'{_number(number)} {noun}{"" if number == 1 else "s"}'

    below = counted(len(reading['videos']), 'video')
    if 'subscribers' in reading:
        below += ', ' + counted(reading['subscribers'], 'subscriber')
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
        '<table class="days videos"><thead><tr><th>Video</th><th>Published</th>'
        '<th>Views</th><th>Likes</th><th>Comments</th></tr></thead>'
        f'<tbody>{rows}</tbody></table>'
        if rows
        else ''
    )
    return (
        f'<div>{heading}'
        + _headline(_number(_views(reading)), 'views so far', below)
        + '</div>'
        + bar_chart(
            _new_since(youtube, _views), 'New views on YouTube each day',
            width=600,
        )
        + table
    )


def _headline(number, unit, below):
    return (
        f'<p class="headline"><b>{number}</b> {html.escape(unit)}</p>'
        f'<p class="sub">{html.escape(below)}</p>'
    )


def render_page(stats):
    days = stats.get('days', {})
    downloads = stats.get('downloads', {})
    dates = sorted(days)
    week = [days[date] for date in dates[-7:]]
    latest = stats.get('latest', {})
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
        old = any('1.0.0/1.0.1' in day['versions'] for day in week)
        splits = (
            '<div class="splits"><div><h3>Versions</h3>'
            + _rows(_sum_of(week, 'versions'), percent=True)
            + '</div><div><h3>Platforms</h3>'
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
        github = (
            _headline(_number(reading['total']), 'so far', 'all releases together')
            + _rows(by_platform, percent=False)
            + by_version
            + bar_chart(
                _new_since(downloads, lambda reading: reading.get('total', 0)),
                'New downloads from GitHub each day',
            )
        )
    else:
        github = '<p class="none">No numbers yet.</p>'

    every_day = ''.join(
        f'<tr><td>{_weekday(_date(date))}, {_long_date(date)}</td><td>{_number(days[date]["desktop"])}'
        f'</td><td>{_number(days[date]["visits"])}</td></tr>'
        for date in reversed(dates)
    )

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
    <p class="lead">Daily totals and nothing else, counted each night from the web server's logs, from GitHub and from YouTube. No cookies, no scripts, and nobody is tracked; the <a href="../datenschutz.html">privacy notice</a> (in German) says how it's counted. Updated on {_long_date(stats['updated'])}.</p>

    <div class="panels">
      <section class="panel wide">
        <div>
          <h2>Copies of ChemKova running</h2>
          {copies}
        </div>
        {bar_chart({date: day['desktop'] for date, day in days.items()}, 'Copies of ChemKova running each day', width=600)}
        {splits}
        <p class="how">Each copy asks this server for news of new versions at most once a day, so a day's number is how many did. Copies with the check turned off, or offline, aren't in it. Versions and platforms are shares of the last 7 days.{note}</p>
      </section>

      <section class="panel">
        <h2>Website visitors</h2>
        {visitors}
        {bar_chart({date: day['visits'] for date, day in days.items()}, 'Website visitors each day')}
        <p class="how">Browsers that loaded a page's style sheet that day, which leaves out most crawlers.</p>
      </section>

      <section class="panel">
        <h2>Downloads from GitHub</h2>
        {github}
        <p class="how">As GitHub counts them, crawlers and repeated downloads included, so they only show a rough trend. New downloads a day are charted from the second night on.</p>
      </section>

      <section class="panel wide">
        {_youtube_panel(stats.get('youtube', {}), latest.get('youtube'))}
        <p class="how">As YouTube counts them and shows them publicly, read each night, so they lag YouTube Studio by a day or so. New views a day are charted from the second night on.</p>
      </section>
    </div>

    <details>
      <summary>Every day as a table</summary>
      <table class="days">
        <thead><tr><th>Day</th><th>Copies running</th><th>Website visitors</th></tr></thead>
        <tbody>{every_day}</tbody>
      </table>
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


def update(stats, lines, today, releases=None, youtube=None):
    """[stats] with the days in [lines] before [today] added, and today's
    reading of GitHub's download counts if [releases] were fetched, and of
    YouTube's if [youtube], the channel and its videos, was."""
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
        'days': merge_days(
            stats.get('days', {}), count_logs(lines or ()), today
        ),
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
    )
    _write(stats_path, json.dumps(stats, indent=1) + '\n')
    _write(os.path.join(arguments.out, 'index.html'), render_page(stats))


if __name__ == '__main__':
    main()

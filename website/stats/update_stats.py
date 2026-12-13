# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

"""Writes chemkova.com/stats: how many copies of ChemKova ran each day, how
many people visited the website, and how often releases were downloaded.

It reads Apache's access logs, keeps nothing but totals per day, and writes
them to stats.json and a page showing them, index.html, both in
website/public/stats/, which git ignores. IP addresses are only compared in
memory to tell one visitor from the next, and are never written anywhere.

Run it on the server once a night, as a user who may read the logs (on
Debian and Ubuntu, a member of the group adm) and write into the clone:

    15 0 * * * python3 ~/ChemKova/website/stats/update_stats.py

The logs go back two weeks, and every run counts all the whole days in
them, so nights it didn't run are filled in by the next one that does.

  --logs GLOB   the access logs, rotated and gzipped ones too
                (default /var/log/apache2/access.log*)
  --out DIR     where stats.json and index.html go
                (default ../public/stats beside this script)
  --no-github   don't ask GitHub for the releases' download counts

Needs Python 3.8 or newer and nothing else.
"""

import argparse
import datetime
import glob
import gzip
import html
import json
import os
import re
import sys
import urllib.request

RELEASES_URL = 'https://api.github.com/repos/emXXina/ChemKova/releases?per_page=100'
PLATFORMS = ('Windows', 'Linux', 'macOS')

# Apache's combined format, with the host in front in vhost_combined.
_LINE = re.compile(
    r'^(?:\S+:\d+ )?(\S+) \S+ \S+ \[(\d{2})/(\w{3})/(\d{4}):[^\]]*\] '
    r'"(\S+) (\S+)[^"]*" (\d{3}) \S+(?: "([^"]*)" "([^"]*)")?'
)
_MONTHS = {
    name: number
    for number, name in enumerate(
        'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(), start=1
    )
}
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
    """How often the releases' files were downloaded so far, by platform."""
    counts = {'total': 0}
    for release in releases:
        for asset in release.get('assets', ()):
            number = int(asset.get('download_count', 0))
            name = str(asset.get('name', '')).lower()
            platform = next(
                (p for p in PLATFORMS if p.lower() in name), 'other'
            )
            counts['total'] += number
            counts[platform] = counts.get(platform, 0) + number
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
    return f'{date.day} {date.strftime("%b %Y")}'


def _number(value):
    return f'{value:,}'.replace(',', ' ')


def bar_chart(values, label):
    """An SVG of bars, one per day up to the last day in [values] (date to
    number), each naming its day and number in a tooltip. Days without a
    number leave a gap."""
    if not values:
        return '<p class="none">No numbers yet.</p>'
    last = _date(max(values))
    span = (last - _date(min(values))).days + 1
    count = max(30, min(90, span))
    first = last - datetime.timedelta(days=count - 1)
    top = max(max(values.values()), 1)

    width, height = 720, 180
    left, right, above, below = 36, 8, 10, 24
    slot = (width - left - right) / count
    bar = max(slot - 2, 1)
    plot = height - above - below
    base = above + plot
    parts = [
        f'<svg class="chart" viewBox="0 0 {width} {height}" role="img" '
        f'aria-label="{html.escape(label)}">',
        f'<line class="grid" x1="{left}" x2="{width - right}" '
        f'y1="{above}" y2="{above}"/>',
        f'<line class="axis" x1="{left}" x2="{width - right}" '
        f'y1="{base}" y2="{base}"/>',
        f'<text x="{left - 6}" y="{above + 4}" text-anchor="end">'
        f'{_number(top)}</text>',
        f'<text x="{left - 6}" y="{base + 4}" text-anchor="end">0</text>',
        f'<text x="{left}" y="{height - 4}">'
        f'{_long_date(first.isoformat())}</text>',
        f'<text x="{width - right}" y="{height - 4}" text-anchor="end">'
        f'{_long_date(last.isoformat())}</text>',
    ]
    for index in range(count):
        date = (first + datetime.timedelta(days=index)).isoformat()
        value = values.get(date)
        if value is None:
            continue
        tall = plot * value / top
        x = left + index * slot + 1
        round_ = min(3, bar / 2, tall)
        title = f'<title>{_long_date(date)}: {_number(value)}</title>'
        # A slot's full height takes the pointer, as a short bar is hard to hit.
        parts.append(
            f'<g><rect class="hit" x="{x - 1:.1f}" y="{above}" '
            f'width="{slot:.1f}" height="{plot}"/>'
            f'<path d="M{x:.1f} {base}v{-(tall - round_):.1f}'
            f'q0 {-round_:.1f} {round_:.1f} {-round_:.1f}'
            f'h{bar - 2 * round_:.1f}'
            f'q{round_:.1f} 0 {round_:.1f} {round_:.1f}'
            f'v{tall - round_:.1f}z"/>{title}</g>'
        )
    parts.append('</svg>')
    return ''.join(parts)


def _tile(number, label):
    return (
        f'<div class="tile"><span class="number">{number}</span>'
        f'<span class="label">{html.escape(label)}</span></div>'
    )


def _table(heads, rows):
    head = ''.join(f'<th>{html.escape(h)}</th>' for h in heads)
    body = ''.join(
        '<tr>'
        + ''.join(
            f'<td>{html.escape(cell) if isinstance(cell, str) else _number(cell)}</td>'
            for cell in row
        )
        + '</tr>'
        for row in rows
    )
    return f'<table><thead><tr>{head}</tr></thead><tbody>{body}</tbody></table>'


def _new_downloads(downloads):
    """Downloads since the reading before, for each day with a reading."""
    new = {}
    before = None
    for date, counts in sorted(downloads.items()):
        if before is not None:
            new[date] = max(counts.get('total', 0) - before, 0)
        before = counts.get('total', 0)
    return new


def render_page(stats):
    days = stats.get('days', {})
    downloads = stats.get('downloads', {})
    dates = sorted(days)
    latest = days[dates[-1]] if dates else None
    week = [days[date]['desktop'] for date in dates[-7:]]
    reading = downloads[max(downloads)] if downloads else None

    tiles = [
        _tile(
            _number(latest['desktop']) if latest else '–',
            'copies of ChemKova ran on ' + _long_date(dates[-1])
            if latest
            else 'copies of ChemKova ran',
        ),
        _tile(
            _number(round(sum(week) / len(week))) if week else '–',
            'copies a day, over the last 7 days counted',
        ),
        _tile(
            _number(latest['visits']) if latest else '–',
            'website visitors that day',
        ),
        _tile(
            _number(reading['total']) if reading else '–',
            'downloads from GitHub so far',
        ),
    ]

    splits = ''
    if latest and latest['desktop']:
        splits = (
            '<div class="tables">'
            + _table(
                ['Version', 'Copies'],
                sorted(latest['versions'].items(), key=lambda item: -item[1]),
            )
            + _table(
                ['Platform', 'Copies'],
                sorted(latest['platforms'].items(), key=lambda item: -item[1]),
            )
            + '</div>'
            '<p class="how">On ' + _long_date(dates[-1]) + '. Versions 1.0.0 '
            'and 1.0.1 don\'t say which of the two they are, nor their '
            'platform, so they count together, with the platform unknown.</p>'
        )

    by_platform = ''
    if reading:
        by_platform = _table(
            ['Platform', 'Downloads'],
            [
                (name, number)
                for name, number in reading.items()
                if name != 'total'
            ],
        )

    every_day = _table(
        ['Day', 'Copies of ChemKova', 'Website visitors'],
        [
            (date, days[date]['desktop'], days[date]['visits'])
            for date in reversed(dates)
        ],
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
    <p>Totals only, counted once a night from the web server's logs and from GitHub. Nobody is tracked: this page and the website use no cookies and no scripts, and the <a href="../datenschutz.html">privacy notice</a> (in German) says how the counting works. Last counted on {_long_date(stats['updated'])}.</p>

    <div class="tiles">{''.join(tiles)}</div>

    <section>
      <h2>Copies of ChemKova running</h2>
      <p class="how">Each copy asks this server for news of new versions at most once a day. A day's number is how many did, less those that have the check turned off or were offline.</p>
      {bar_chart({date: day['desktop'] for date, day in days.items()}, 'Copies of ChemKova running each day')}
      {splits}
    </section>

    <section>
      <h2>Website visitors</h2>
      <p class="how">Browsers that loaded a page's style sheet in a day, which leaves out most crawlers.</p>
      {bar_chart({date: day['visits'] for date, day in days.items()}, 'Website visitors each day')}
    </section>

    <section>
      <h2>Downloads from GitHub</h2>
      <p class="how">New downloads of the releases' files each day, as GitHub counts them. That includes crawlers and repeated downloads, so it only shows a rough trend.</p>
      {bar_chart(_new_downloads(downloads), 'New downloads from GitHub each day')}
      {by_platform}
    </section>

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


def update(stats, lines, today, releases=None):
    """[stats] with the days in [lines] before [today] added, and today's
    reading of GitHub's download counts if [releases] were fetched."""
    downloads = dict(stats.get('downloads', {}))
    if releases is not None:
        downloads[today] = count_downloads(releases)
    return {
        'format': 'chemkova-stats',
        'version': 1,
        'updated': today,
        'days': merge_days(stats.get('days', {}), count_logs(lines), today),
        'downloads': dict(sorted(downloads.items())),
    }


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('--logs', default='/var/log/apache2/access.log*')
    parser.add_argument(
        '--out', default=os.path.join(here, '..', 'public', 'stats')
    )
    parser.add_argument('--no-github', action='store_true')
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

    stats = update(
        stats,
        read_logs(arguments.logs),
        datetime.date.today().isoformat(),
        releases,
    )
    _write(stats_path, json.dumps(stats, indent=1) + '\n')
    _write(os.path.join(arguments.out, 'index.html'), render_page(stats))


if __name__ == '__main__':
    main()

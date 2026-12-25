// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova/src/editor/notices.dart';
import 'package:chemkova/src/ui/notice_check.dart';
import 'package:flutter_test/flutter_test.dart';

const _notices = '''
{
  "format": "chemkova-notices",
  "version": 1,
  "latestVersion": "0.2.0",
  "notices": [
    {"id": "0.2.0", "date": "2027-01-15", "before": "0.2.0",
     "title": {"en": "ChemKova 0.2.0 is out"}, "text": {"en": "..."}}
  ]
}
''';

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('notices_test'));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> fetchedAt(DateTime time) =>
      NoticeChecker(folder, fetch: () async => _notices).check(now: time);

  test('asks the server at most once a day', () async {
    var fetches = 0;
    final checker = NoticeChecker(
      folder,
      fetch: () async {
        fetches++;
        return _notices;
      },
    );
    final morning = DateTime.utc(2027, 1, 15, 7);

    final first = await checker.check(now: morning);
    final later = await checker.check(
      now: morning.add(const Duration(hours: 5)),
    );

    expect(fetches, 1);
    expect(first.failure, isNull);
    expect(later.notices?.notices.single.id, '0.2.0');

    await checker.check(now: morning.add(const Duration(hours: 25)));
    expect(fetches, 2);
  });

  test('asks again the next day, even if started earlier', () async {
    await fetchedAt(DateTime.utc(2027, 1, 15, 8));
    var fetches = 0;
    final checker = NoticeChecker(
      folder,
      fetch: () async {
        fetches++;
        return _notices;
      },
    );

    await checker.check(now: DateTime.utc(2027, 1, 15, 22, 59));
    expect(fetches, 0);
    await checker.check(now: DateTime.utc(2027, 1, 16, 7, 30));
    expect(fetches, 1);
  });

  test('every window reads what another fetched', () async {
    final morning = DateTime.utc(2027, 1, 15, 7);
    await fetchedAt(morning);

    final other = NoticeChecker(folder, fetch: () => fail('fetched again'));
    final check = await other.check(
      now: morning.add(const Duration(hours: 1)),
    );

    expect(check.notices?.latestVersion.toString(), '0.2.0');
  });

  test('a failure keeps the notices from before, and tries again', () async {
    final morning = DateTime.utc(2027, 1, 15, 7);
    await fetchedAt(morning);
    var fetches = 0;
    final offline = NoticeChecker(
      folder,
      fetch: () async {
        fetches++;
        throw const SocketException('No route to host');
      },
    );
    final nextDay = morning.add(const Duration(days: 2));

    final check = await offline.check(now: nextDay);
    await offline.check(now: nextDay.add(const Duration(hours: 1)));

    expect(check.failure, contains('couldn\'t be reached'));
    expect(check.notices?.notices, hasLength(1));
    expect(fetches, 2);
  });

  test('checks at the same time send one request', () async {
    var fetches = 0;
    final checker = NoticeChecker(
      folder,
      fetch: () async {
        fetches++;
        throw const SocketException('No route to host');
      },
    );

    final checks = await Future.wait([checker.check(), checker.check()]);
    expect(fetches, 1);
    expect(checks.last.failure, contains('couldn\'t be reached'));

    await checker.check();
    expect(fetches, 2);
  });

  test('windows checking at the same time send one request', () async {
    var fetches = 0;
    Future<String> fetch() async {
      fetches++;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return _notices;
    }

    final windows = [
      for (var i = 0; i < 3; i++) NoticeChecker(folder, fetch: fetch),
    ];
    final now = DateTime.utc(2027, 1, 15, 7);

    final checks = await Future.wait([
      for (final window in windows) window.check(now: now),
    ]);

    expect(fetches, 1);
    for (final check in checks) {
      expect(check.failure, isNull);
      expect(check.notices?.latestVersion.toString(), '0.2.0');
    }
    expect(windows.first.claim.existsSync(), isFalse);
  });

  test('a failed request gives the claim back', () async {
    final offline = NoticeChecker(
      folder,
      fetch: () async => throw const SocketException('No route to host'),
    );

    await offline.check();

    expect(offline.claim.existsSync(), isFalse);
  });

  test('a claim left by a window that crashed is taken over', () async {
    var fetches = 0;
    final checker = NoticeChecker(
      folder,
      fetch: () async {
        fetches++;
        return _notices;
      },
    );
    checker.claim.createSync();
    checker.claim.setLastModifiedSync(
      DateTime.now().subtract(const Duration(minutes: 1)),
    );

    final check = await checker.check();

    expect(fetches, 1);
    expect(check.failure, isNull);
    expect(checker.claim.existsSync(), isFalse);
  });

  test('asks once a day even when nothing can be kept', () async {
    var fetches = 0;
    final checker = NoticeChecker(
      folder,
      fetch: () async {
        fetches++;
        return _notices;
      },
    );
    // A folder where the cache belongs, so it can't be read or written.
    Directory(checker.cache.path).createSync();
    final morning = DateTime.utc(2027, 1, 15, 7);

    await checker.check(now: morning);
    final later = await checker.check(
      now: morning.add(const Duration(hours: 2)),
    );

    expect(fetches, 1);
    expect(later.notices?.latestVersion.toString(), '0.2.0');

    await checker.check(now: morning.add(const Duration(days: 1)));
    expect(fetches, 2);
  });

  test('a day is Germany\'s, whatever the computer\'s time zone', () {
    DateTime day(int month, int day, int hour, [int minute = 0]) =>
        germanDay(DateTime.utc(2027, month, day, hour, minute));

    expect(day(1, 15, 22, 59), DateTime.utc(2027, 1, 15));
    expect(day(1, 15, 23), DateTime.utc(2027, 1, 16));
    expect(day(7, 1, 21, 59), DateTime.utc(2027, 7, 1));
    expect(day(7, 1, 22), DateTime.utc(2027, 7, 2));
    // Summer time starts on 28 March 2027 and ends on 31 October, both at
    // 1:00 UTC.
    expect(day(3, 28, 0, 59), DateTime.utc(2027, 3, 28));
    expect(day(3, 28, 22), DateTime.utc(2027, 3, 29));
    expect(day(10, 30, 22), DateTime.utc(2027, 10, 31));
    expect(day(10, 31, 22, 59), DateTime.utc(2027, 10, 31));
    expect(day(10, 31, 23), DateTime.utc(2027, 11, 1));
    // The same moment from a computer in another time zone.
    expect(
      germanDay(DateTime.utc(2027, 1, 15, 23).toLocal()),
      DateTime.utc(2027, 1, 16),
    );
  });

  test('names its version and platform, and nothing else', () {
    expect(
      noticeUserAgent(official: true, operatingSystem: 'windows'),
      'ChemKova/$appVersion (Windows)',
    );
    expect(
      noticeUserAgent(official: true, operatingSystem: 'macos'),
      'ChemKova/$appVersion (macOS)',
    );
    expect(
      noticeUserAgent(operatingSystem: 'linux'),
      'ChemKova/$appVersion-dev (Linux)',
    );
  });

  test('says when the file can\'t be read', () async {
    final check = await NoticeChecker(
      folder,
      fetch: () async => '<html>Not found</html>',
    ).check();

    expect(check.notices, isNull);
    expect(check.failure, contains('couldn\'t be read'));
  });
}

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
    final morning = DateTime(2027, 1, 15, 8);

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
    await fetchedAt(DateTime(2027, 1, 15, 9));
    var fetches = 0;
    final checker = NoticeChecker(
      folder,
      fetch: () async {
        fetches++;
        return _notices;
      },
    );

    await checker.check(now: DateTime(2027, 1, 15, 23, 59));
    expect(fetches, 0);
    await checker.check(now: DateTime(2027, 1, 16, 8, 30));
    expect(fetches, 1);
  });

  test('every window reads what another fetched', () async {
    final morning = DateTime(2027, 1, 15, 8);
    await fetchedAt(morning);

    final other = NoticeChecker(folder, fetch: () => fail('fetched again'));
    final check = await other.check(
      now: morning.add(const Duration(hours: 1)),
    );

    expect(check.notices?.latestVersion.toString(), '0.2.0');
  });

  test('a failure keeps the notices from before, and tries again', () async {
    final morning = DateTime(2027, 1, 15, 8);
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

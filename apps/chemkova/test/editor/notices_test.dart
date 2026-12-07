// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:chemkova/src/editor/notices.dart';
import 'package:flutter_test/flutter_test.dart';

String _file(List<Map<String, Object?>> notices, {String? latest}) =>
    jsonEncode({
      'format': 'chemkova-notices',
      'version': 1,
      'latestVersion': ?latest,
      'notices': notices,
    });

Map<String, Object?> _notice(
  String id, {
  String date = '2027-01-15',
  String? from,
  String? before,
  String? link,
}) => {
  'id': id,
  'date': date,
  'title': {'en': 'Title $id', 'de': 'Titel $id'},
  'text': {'en': 'Text $id', 'de': 'Text $id'},
  'from': ?from,
  'before': ?before,
  'link': ?link,
};

void main() {
  test('the app version is the one in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([0-9.]+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(appVersion, version);
  });

  test('the website tells older copies of this version', () {
    final notices = Notices.decode(
      File('../../website/public/notices.json').readAsStringSync(),
    );
    final version = Version.parse(appVersion);

    expect(
      notices.latestVersion,
      version,
      reason: 'latestVersion in website/public/notices.json',
    );
    // The first release has no older copies to tell.
    if (version > Version.parse('1.0.0')) {
      final notice = notices.notices.where((n) => n.id == appVersion);
      expect(
        notice,
        hasLength(1),
        reason:
            'website/public/notices.json needs a notice with the id '
            '$appVersion; tool\\release.ps1 writes it',
      );
      expect(notice.single.before, version);
    }
  });

  test('versions compare number by number', () {
    expect(Version.parse('0.9') < Version.parse('0.10'), isTrue);
    expect(Version.parse('1.2'), Version.parse('1.2.0'));
    expect(Version.parse('1.2').hashCode, Version.parse('1.2.0').hashCode);
    expect(Version.parse('1.2.1') >= Version.parse('1.2'), isTrue);
    for (final bad in ['', '1.x', '1..2', '-1', 'v1.0']) {
      expect(() => Version.parse(bad), throwsFormatException, reason: bad);
    }
  });

  test('a notice applies from its first version to below its last', () {
    final notices = Notices.decode(
      _file([_notice('out', from: '0.1', before: '0.2')]),
    );

    expect(notices.forVersion(Version.parse('0.0.9')), isEmpty);
    expect(notices.forVersion(Version.parse('0.1.0')), hasLength(1));
    expect(notices.forVersion(Version.parse('0.1.5')), hasLength(1));
    expect(notices.forVersion(Version.parse('0.2.0')), isEmpty);
  });

  test('notices come newest first, and damaged ones are left out', () {
    final notices = Notices.decode(
      _file(latest: '0.2.0', [
        _notice('old', date: '2027-01-01'),
        {
          'id': 'no date',
          'title': {'en': 'x'},
        },
        {
          'id': '',
          'date': '2027-03-01',
          'title': {'en': 'x'},
        },
        _notice('new', date: '2027-02-01'),
        {'id': 'not a notice'},
      ]),
    );

    expect([for (final notice in notices.notices) notice.id], ['new', 'old']);
    expect(notices.latestVersion, Version.parse('0.2'));
    expect(notices.notices.first.titleIn('en'), 'Title new');
    expect(notices.notices.first.titleIn('de'), 'Titel new');
    expect(notices.notices.first.titleIn('fr'), 'Title new');
  });

  test('links lead only to chemkova.com or the GitHub repository', () {
    for (final (link, safe) in [
      ('https://chemkova.com/download/index.html', true),
      ('https://www.chemkova.com/', true),
      ('https://github.com/emXXina/ChemKova/releases/tag/v0.2.0', true),
      ('https://github.com/emXXina/ChemKova', true),
      ('http://chemkova.com/', false),
      ('https://chemkova.com.example.org/', false),
      ('https://github.com/emXXina/ChemKovaFake', false),
      ('https://github.com/someone/ChemKova', false),
      ('https://chemkova.com@example.org/', false),
      ('https://user@chemkova.com/', false),
      ('https://chemkova.com:8443/', false),
      ('file:///C:/Windows/System32/calc.exe', false),
      ('javascript:alert(1)', false),
    ]) {
      expect(isSafeLink(Uri.parse(link)), safe, reason: link);
      final notices = Notices.decode(_file([_notice('n', link: link)]));
      expect(notices.notices.single.link != null, safe, reason: link);
    }
  });

  test('unread notices are those for this version not yet read', () {
    final notices = Notices.decode(
      _file([
        _notice('read'),
        _notice('unread'),
        _notice('elsewhere', before: '0.1'),
      ]),
    );

    expect(
      [
        for (final notice in unreadNotices(
          notices,
          {'read'},
          version: Version.parse('0.1.0'),
        ))
          notice.id,
      ],
      ['unread'],
    );
    expect(unreadNotices(null, const {}), isEmpty);
  });

  test('refuses what isn\'t notices or is too new', () {
    for (final text in [
      'not json',
      '[]',
      '{"format": "chemkova-settings", "version": 1}',
      '{"format": "chemkova-notices"}',
      '{"format": "chemkova-notices", "version": 2}',
    ]) {
      expect(() => Notices.decode(text), throwsFormatException, reason: text);
    }
    expect(
      Notices.decode('{"format": "chemkova-notices", "version": 1}').notices,
      isEmpty,
    );
  });
}

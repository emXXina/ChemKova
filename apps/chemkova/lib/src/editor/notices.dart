// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

/// This copy's version, kept in step with `pubspec.yaml` by a test, as
/// Flutter can't read the pubspec's version without a plugin.
const appVersion = '0.1.0';

/// Fetched with a plain GET that sends neither the version nor any ID, so
/// every copy asks the same, and the app compares versions itself.
final noticesUrl = Uri.parse('https://chemkova.com/notices.json');

/// The version [Notices.decode] reads. Newer files are refused rather than
/// half read, so a notice never shows without what a later format adds.
const noticesFormatVersion = 1;

/// A version such as 1.2 or 0.1.0, compared number by number, missing
/// numbers counting as 0, so 1.2 and 1.2.0 are the same.
final class Version implements Comparable<Version> {
  const Version(this.numbers);

  final List<int> numbers;

  /// Throws a [FormatException] for anything but dot-separated whole
  /// numbers.
  static Version parse(String text) {
    final parts = text.trim().split('.');
    final numbers = [for (final part in parts) int.tryParse(part)];
    if (numbers.any((n) => n == null || n < 0)) {
      throw FormatException('Not a version: $text');
    }
    return Version([for (final n in numbers) n!]);
  }

  @override
  int compareTo(Version other) {
    final length = numbers.length > other.numbers.length
        ? numbers.length
        : other.numbers.length;
    for (var i = 0; i < length; i++) {
      final a = i < numbers.length ? numbers[i] : 0;
      final b = i < other.numbers.length ? other.numbers[i] : 0;
      if (a != b) return a.compareTo(b);
    }
    return 0;
  }

  bool operator <(Version other) => compareTo(other) < 0;
  bool operator >(Version other) => compareTo(other) > 0;
  bool operator >=(Version other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) => other is Version && compareTo(other) == 0;

  @override
  int get hashCode => Object.hashAll(_trimmed(numbers));

  static List<int> _trimmed(List<int> numbers) {
    var end = numbers.length;
    while (end > 0 && numbers[end - 1] == 0) {
      end--;
    }
    return numbers.sublist(0, end);
  }

  @override
  String toString() => numbers.join('.');
}

/// One message from `notices.json`, such as a new version being out.
final class Notice {
  const Notice({
    required this.id,
    required this.date,
    required this.title,
    required this.text,
    this.from,
    this.before,
    this.link,
  });

  /// Stays the same for the notice, so the settings can remember it was
  /// read.
  final String id;
  final DateTime date;

  /// By language code, such as `en` and `de`.
  final Map<String, String> title;
  final Map<String, String> text;

  /// The versions it's for: from [from] on, and below [before], so a
  /// notice that 1.2 is out has 1.2 as [before], and copies that have it
  /// never show it. Null for no limit.
  final Version? from;
  final Version? before;

  /// Left out when it leads anywhere but [isSafeLink] allows, so a notice
  /// can't send anyone to a stranger's site.
  final Uri? link;

  bool appliesTo(Version version) =>
      (from == null || version >= from!) &&
      (before == null || version < before!);

  String titleIn(String language) => _in(title, language);
  String textIn(String language) => _in(text, language);

  /// English if there's nothing in [language], or anything there is.
  static String _in(Map<String, String> texts, String language) =>
      texts[language] ?? texts['en'] ?? texts.values.firstOrNull ?? '';
}

/// What `notices.json` holds.
final class Notices {
  const Notices({this.latestVersion, this.notices = const []});

  final Version? latestVersion;

  /// Newest first.
  final List<Notice> notices;

  /// The notices for [version], newest first.
  List<Notice> forVersion(Version version) => [
    for (final notice in notices)
      if (notice.appliesTo(version)) notice,
  ];

  /// Throws a [FormatException] if [text] isn't ChemKova's notices or was
  /// written for a newer ChemKova. A notice that's damaged is left out, so
  /// one mistake in the file doesn't hide the others.
  static Notices decode(String text) {
    final Object? document;
    try {
      document = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Not ChemKova notices');
    }
    if (document is! Map<String, Object?> ||
        document['format'] != 'chemkova-notices') {
      throw const FormatException('Not ChemKova notices');
    }
    final version = document['version'];
    if (version is! int || version < 1) {
      throw FormatException('Unknown notices version $version');
    }
    if (version > noticesFormatVersion) {
      throw FormatException('Notices version $version needs a newer ChemKova');
    }
    final notices = [
      if (document['notices'] case final List<Object?> entries)
        for (final entry in entries) ?_notice(entry),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return Notices(
      latestVersion: _version(document['latestVersion']),
      notices: notices,
    );
  }

  static Notice? _notice(Object? entry) {
    if (entry is! Map<String, Object?>) return null;
    final id = entry['id'];
    final date = switch (entry['date']) {
      final String date => DateTime.tryParse(date),
      _ => null,
    };
    final title = _texts(entry['title']);
    final text = _texts(entry['text']);
    if (id is! String || id.isEmpty || date == null || title.isEmpty) {
      return null;
    }
    return Notice(
      id: id,
      date: date,
      title: title,
      text: text,
      from: _version(entry['from']),
      before: _version(entry['before']),
      link: switch (entry['link']) {
        final String link => switch (Uri.tryParse(link)) {
          final uri? when isSafeLink(uri) => uri,
          _ => null,
        },
        _ => null,
      },
    );
  }

  static Map<String, String> _texts(Object? value) => {
    if (value case final Map<String, Object?> texts)
      for (final MapEntry(:key, :value) in texts.entries)
        if (value case final String text when text.trim().isNotEmpty)
          key: text.trim(),
  };

  static Version? _version(Object? value) {
    if (value is! String) return null;
    try {
      return Version.parse(value);
    } on FormatException {
      return null;
    }
  }
}

/// Only the project's own site and its GitHub repository, over HTTPS.
bool isSafeLink(Uri uri) {
  if (uri.scheme != 'https' || uri.userInfo.isNotEmpty || uri.hasPort) {
    return false;
  }
  final host = uri.host.toLowerCase();
  if (host == 'chemkova.com' || host == 'www.chemkova.com') return true;
  final path = uri.path.toLowerCase();
  return host == 'github.com' &&
      (path == '/emxxina/chemkova' || path.startsWith('/emxxina/chemkova/'));
}

/// The notices for [version] whose ids aren't in [read], newest first.
List<Notice> unreadNotices(
  Notices? notices,
  Set<String> read, {
  Version? version,
}) => [
  for (final notice
      in notices?.forVersion(version ?? Version.parse(appVersion)) ??
          const <Notice>[])
    if (!read.contains(notice.id)) notice,
];

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../editor/build_info.dart';
import '../editor/notices.dart';

/// What a check found: the notices, or why there are none. A failed check
/// still has the notices fetched last time, if any.
typedef NoticeCheck = ({Notices? notices, String? failure});

/// What the check calls itself, as in "ChemKova/1.1.0 (Windows)", so the
/// server can count running copies by version and platform. Builds between
/// releases say "-dev" after the version, to be told from released ones.
String noticeUserAgent({
  bool official = officialBuild && !kDebugMode,
  String? operatingSystem,
}) {
  final platform = switch (operatingSystem ?? Platform.operatingSystem) {
    'windows' => 'Windows',
    'linux' => 'Linux',
    'macos' => 'macOS',
    _ => 'other',
  };
  return 'ChemKova/$appVersion${official ? '' : '-dev'} ($platform)';
}

/// The calendar day in Germany at [time], whatever the computer's own time
/// zone: the server's logs go by German time, so a copy that went by its
/// own midnight would, far from Germany, ask twice on one of the server's
/// days and not at all on the next.
DateTime germanDay(DateTime time) {
  final utc = time.toUtc();
  final german = utc.add(Duration(hours: _summerTime(utc) ? 2 : 1));
  return DateTime.utc(german.year, german.month, german.day);
}

/// Central European Summer Time runs from 1:00 UTC on March's last Sunday
/// to 1:00 UTC on October's.
bool _summerTime(DateTime utc) {
  DateTime lastSunday(int month) {
    final monthEnd = DateTime.utc(utc.year, month + 1, 0, 1);
    return monthEnd.subtract(Duration(days: monthEnd.weekday % 7));
  }

  return !utc.isBefore(lastSunday(3)) && utc.isBefore(lastSunday(10));
}

/// Fetches `notices.json` once a calendar day, by [germanDay], keeping what it got beside
/// the settings, so every window and every start that day reads that
/// instead of asking the server again. Waiting 24 hours instead would skip
/// a day whenever ChemKova is started a little earlier than the day before,
/// and the stats page counts the copies running each day by this.
///
/// The window checks on start, whenever it gets the focus, and by timer
/// after [recheckDelay], or after [retryDelay] while the last check failed.
///
/// The server counts every request as a copy running that day, so one copy
/// must ask once: its windows, which are programs of their own, agree on
/// who asks through [claim].
///
/// Not final, so tests of the window can put a checker of their own in its
/// place.
base class NoticeChecker {
  NoticeChecker(Directory appFolder, {Future<String> Function()? fetch})
    : cache = File('${appFolder.path}${Platform.pathSeparator}notices.json'),
      claim = File(
        '${appFolder.path}${Platform.pathSeparator}notices.json.asking',
      ),
      _fetch = fetch ?? _fetchFromServer;

  final File cache;

  /// There while a window asks the server. Only the window that created it
  /// asks, and the others wait for what it gets.
  final File claim;
  final Future<String> Function() _fetch;

  static const _timeout = Duration(seconds: 20);

  /// So a window left open and in front for days still hears of a new
  /// version.
  static const recheckDelay = Duration(hours: 1);

  /// Short, so a laptop that was offline when it woke up counts for that
  /// day, and shows its notices, soon after it's back online.
  static const retryDelay = Duration(minutes: 5);

  /// Longer than a request can take: a claim this old is left from a
  /// window that crashed or was closed while asking.
  static const _abandoned = Duration(seconds: 30);
  static const _claimPoll = Duration(milliseconds: 200);

  Future<NoticeCheck>? _running;

  /// What this window got last, for when the cache can't be written: a
  /// read-only folder or a full disk would otherwise have it ask again with
  /// every check, each counting as one more copy.
  ({DateTime fetched, Notices notices})? _answer;

  /// Notices from the cache if it was fetched today, or else from the
  /// server. A failure isn't kept, so the next check tries again. Checks
  /// asked for while one is under way get that one's result, so the focus
  /// and the timer together never send two requests from one window.
  Future<NoticeCheck> check({DateTime? now}) => _running ??= _check(
    now ?? DateTime.now(),
  ).whenComplete(() => _running = null);

  Future<NoticeCheck> _check(DateTime now) async {
    if (_answer case final answer? when _isFrom(answer.fetched, now)) {
      return (notices: answer.notices, failure: null);
    }
    var cached = await _readCache();
    var claimed = false;
    for (var attempt = 0; attempt < 3 && !claimed; attempt++) {
      if (cached != null && _isFrom(cached.fetched, now)) break;
      try {
        await claim.parent.create(recursive: true);
        await claim.create(exclusive: true);
        claimed = true;
      } on FileSystemException {
        // Gone already when the other window has just finished. Where
        // nothing can be written, every attempt ends here, and the window
        // asks and goes by [_answer] after.
        if (await claim.exists()) await _waitForClaim();
      }
      // Again after claiming too, as another window may have finished
      // between this one's reading and its claim.
      cached = await _readCache();
    }
    try {
      if (cached != null && _isFrom(cached.fetched, now)) {
        return (notices: cached.notices, failure: null);
      }
      return await _ask(now, cached?.notices);
    } finally {
      if (claimed) await _release();
    }
  }

  /// Until the window that holds the claim is done, or has left it behind.
  Future<void> _waitForClaim() async {
    while (true) {
      final Duration age;
      try {
        age = DateTime.now().difference(await claim.lastModified());
      } on FileSystemException {
        return;
      }
      if (age.isNegative || age > _abandoned) return _release();
      await Future<void>.delayed(_claimPoll);
    }
  }

  Future<void> _release() async {
    try {
      await claim.delete();
    } on FileSystemException {
      return;
    }
  }

  Future<NoticeCheck> _ask(DateTime now, Notices? before) async {
    final String text;
    try {
      text = await _fetch().timeout(_timeout);
    } on TimeoutException {
      return (
        notices: before,
        failure: 'chemkova.com didn\'t answer in time',
      );
    } on _ServerError catch (error) {
      return (
        notices: before,
        failure: 'chemkova.com answered with error ${error.status}',
      );
    } on Exception {
      // SocketException, HandshakeException, http.ClientException and the
      // like: offline, a firewall, or a proxy in the way.
      return (
        notices: before,
        failure:
            'chemkova.com couldn\'t be reached. The computer may be offline',
      );
    }
    final Notices notices;
    try {
      notices = Notices.decode(text);
    } on FormatException catch (error) {
      return (
        notices: before,
        failure:
            'The notices from chemkova.com couldn\'t be read: '
            '${error.message}',
      );
    }
    _answer = (fetched: now, notices: notices);
    await _writeCache(now, text);
    return (notices: notices, failure: null);
  }

  /// Whether [fetched] is from [now]'s day in Germany, and not from later,
  /// as after the clock was set back.
  static bool _isFrom(DateTime fetched, DateTime now) =>
      germanDay(fetched) == germanDay(now) && !fetched.isAfter(now);

  static Future<String> _fetchFromServer() async {
    final response = await http.get(
      noticesUrl,
      headers: {'User-Agent': noticeUserAgent()},
    );
    if (response.statusCode != 200) throw _ServerError(response.statusCode);
    return utf8.decode(response.bodyBytes);
  }

  Future<({DateTime fetched, Notices notices})?> _readCache() async {
    try {
      final document = jsonDecode(await cache.readAsString());
      if (document case {
        'fetched': final String fetched,
        'notices': final String text,
      }) {
        if (DateTime.tryParse(fetched) case final time?) {
          return (fetched: time, notices: Notices.decode(text));
        }
      }
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
    return null;
  }

  /// Like the settings, through a temporary file of this window's own, so
  /// windows writing at once don't mix their files. Failing only means the
  /// next start asks the server again.
  Future<void> _writeCache(DateTime fetched, String text) async {
    try {
      await cache.parent.create(recursive: true);
      final temporary = File('${cache.path}.$pid.tmp');
      await temporary.writeAsString(
        jsonEncode({
          'fetched': fetched.toUtc().toIso8601String(),
          'notices': text,
        }),
        flush: true,
      );
      await temporary.rename(cache.path);
    } on FileSystemException {
      return;
    }
  }
}

final class _ServerError implements Exception {
  const _ServerError(this.status);

  final int status;
}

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

/// Fetches `notices.json` once a calendar day, keeping what it got beside
/// the settings, so every window and every start that day reads that
/// instead of asking the server again. Waiting 24 hours instead would skip
/// a day whenever ChemKova is started a little earlier than the day before,
/// and the stats page counts the copies running each day by this.
final class NoticeChecker {
  NoticeChecker(Directory appFolder, {Future<String> Function()? fetch})
    : cache = File('${appFolder.path}${Platform.pathSeparator}notices.json'),
      _fetch = fetch ?? _fetchFromServer;

  final File cache;
  final Future<String> Function() _fetch;

  static const _timeout = Duration(seconds: 20);

  /// Notices from the cache if it was fetched today, or else from the
  /// server. A failure isn't kept, so the next check tries again.
  Future<NoticeCheck> check({DateTime? now}) async {
    now ??= DateTime.now();
    final cached = await _readCache();
    if (cached != null &&
        _sameDay(cached.fetched, now) &&
        !cached.fetched.isAfter(now)) {
      return (notices: cached.notices, failure: null);
    }
    final String text;
    try {
      text = await _fetch().timeout(_timeout);
    } on TimeoutException {
      return (
        notices: cached?.notices,
        failure: 'chemkova.com didn\'t answer in time',
      );
    } on _ServerError catch (error) {
      return (
        notices: cached?.notices,
        failure: 'chemkova.com answered with error ${error.status}',
      );
    } on Exception {
      // SocketException, HandshakeException, http.ClientException and the
      // like: offline, a firewall, or a proxy in the way.
      return (
        notices: cached?.notices,
        failure:
            'chemkova.com couldn\'t be reached. The computer may be offline',
      );
    }
    final Notices notices;
    try {
      notices = Notices.decode(text);
    } on FormatException catch (error) {
      return (
        notices: cached?.notices,
        failure:
            'The notices from chemkova.com couldn\'t be read: '
            '${error.message}',
      );
    }
    await _writeCache(now, text);
    return (notices: notices, failure: null);
  }

  static bool _sameDay(DateTime a, DateTime b) {
    final (first, second) = (a.toLocal(), b.toLocal());
    return first.year == second.year &&
        first.month == second.month &&
        first.day == second.day;
  }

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

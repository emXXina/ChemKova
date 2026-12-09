// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'notices.dart';

// Passed with --dart-define. Only the release scripts set CHEMKOVA_OFFICIAL,
// and only for the commit tagged with the version, so any other build counts
// as one between releases, even one whose script forgot to say.
const officialBuild = bool.fromEnvironment('CHEMKOVA_OFFICIAL');
const buildCommit = String.fromEnvironment('CHEMKOVA_COMMIT');
const buildHasChanges = bool.fromEnvironment('CHEMKOVA_CHANGED');

/// What sets this copy apart from the official release of [appVersion],
/// such as "debug build of d56f4b1, not an official release", or "on top
/// of d56f4b1" when built with uncommitted changes, or null for
/// the release itself. [debug] is Flutter's `kDebugMode`, which a debug
/// build has whatever was defined.
String? buildNote({
  required bool debug,
  bool official = officialBuild,
  String commit = buildCommit,
  bool changed = buildHasChanges,
}) {
  if (official && !debug) return null;
  final kind = debug ? 'debug build' : 'development build';
  final of = switch (commit) {
    '' => '',
    _ when changed => ' on top of $commit',
    _ => ' of $commit',
  };
  return '$kind$of, not an official release';
}

/// The version with [buildNote] in brackets, for problem reports and the
/// Licenses page, as in "1.0.0 (debug build of d56f4b1, not an official
/// release)".
String versionWithNote({required bool debug}) {
  final note = buildNote(debug: debug);
  return note == null ? appVersion : '$appVersion ($note)';
}

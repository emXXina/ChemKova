// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/build_info.dart';
import 'package:chemkova/src/editor/notices.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an official release has no note', () {
    expect(buildNote(debug: false, official: true, commit: 'd56f4b1'), isNull);
  });

  test('a debug build is never official', () {
    expect(
      buildNote(debug: true, official: true, commit: 'd56f4b1'),
      'debug build of d56f4b1, not an official release',
    );
  });

  test('a build between releases names its commit and any changes', () {
    expect(
      buildNote(debug: false, official: false, commit: 'd56f4b1'),
      'development build of d56f4b1, not an official release',
    );
    expect(
      buildNote(
        debug: false,
        official: false,
        commit: 'd56f4b1',
        changed: true,
      ),
      'development build on top of d56f4b1, not an official release',
    );
    expect(
      buildNote(debug: false, official: false, commit: ''),
      'development build, not an official release',
    );
  });

  test('tests run as a debug build, which the version says', () {
    expect(
      versionWithNote(debug: true),
      startsWith('$appVersion (debug build'),
    );
  });
}

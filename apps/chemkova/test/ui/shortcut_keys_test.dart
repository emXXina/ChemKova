// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/ui/shortcut_keys.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('shortcuts take Ctrl, named so', () {
    final copy = primaryShortcut(LogicalKeyboardKey.keyC);
    expect(copy.control, isTrue);
    expect(copy.meta, isFalse);
    expect(keyNames('Copy (Ctrl+C)'), 'Copy (Ctrl+C)');
  });

  test('on a Mac they take Command, named Cmd', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final saveAs = primaryShortcut(LogicalKeyboardKey.keyS, shift: true);
    expect(saveAs.meta, isTrue);
    expect(saveAs.control, isFalse);
    expect(saveAs.shift, isTrue);
    expect(
      keyNames('Zoom In (Ctrl+Plus or Ctrl+Wheel Up)'),
      'Zoom In (Cmd+Plus or Cmd+Wheel Up)',
    );
  });
}

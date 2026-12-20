// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/settings.dart';
import 'package:chemkova/src/ui/recording/recording_panel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show DropdownButton;

/// The red dot before a take, which opens the Presenting and Recording
/// panel.
final recordingDot = find.byTooltip(
  'Presenting and Recording (Ctrl+Shift+R records)',
);
final recordingPanel = find.byKey(recordingPanelKey);

Future<void> openRecordingPanel(WidgetTester tester) async {
  if (recordingPanel.evaluate().isNotEmpty) return;
  // The dot shows once the menu bar's slot for it was painted.
  if (recordingDot.evaluate().isEmpty) await tester.pump();
  await tester.tap(recordingDot);
  await tester.pumpAndSettle();
}

Future<void> closeRecordingPanel(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Close (Esc)'));
  await tester.pumpAndSettle();
}

/// Taps [finder] in the panel, scrolled into view, as a low window
/// scrolls it.
Future<void> tapInRecordingPanel(WidgetTester tester, Finder finder) async {
  await openRecordingPanel(tester);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Turns Apply Without Recording on or off, and closes the panel.
Future<void> toggleApplying(WidgetTester tester) async {
  await tapInRecordingPanel(tester, find.text('Apply Without Recording'));
  await closeRecordingPanel(tester);
}

Future<void> chooseKeys(WidgetTester tester, String name) async {
  await tapInRecordingPanel(
    tester,
    find.byType(DropdownButton<PresentationKeysPlace>),
  );
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

Future<void> pressCtrlShiftR(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/main.dart';
import 'package:chemkova/src/ui/recording/recording_scope.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Text;

void main() {
  final record = find.byTooltip('Record (Ctrl+Shift+R)');
  final cancel = find.byTooltip('Cancel Recording (Ctrl+Shift+R)');
  final stop = find.byTooltip('Stop Recording (Ctrl+Shift+R)');
  final countdown = find.byKey(recordingCountdownKey);
  String? shown(WidgetTester tester) => tester.widget<Text>(countdown).data;

  testWidgets('the record button counts down, and a second click cancels', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    expect(record, findsOneWidget);

    await tester.tap(record);
    await tester.pump();
    expect(shown(tester), '3');
    await tester.pump(const Duration(seconds: 1));
    expect(shown(tester), '2');

    await tester.tap(cancel);
    await tester.pump();
    expect(countdown, findsNothing);
    expect(record, findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(stop, findsNothing);
  });

  testWidgets('recording starts after the countdown and shows its time', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(shown(tester), '3');

    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
    expect(countdown, findsNothing);
    expect(stop, findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);
  });
}

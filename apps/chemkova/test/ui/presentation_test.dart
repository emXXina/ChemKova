// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/main.dart';
import 'package:chemkova/src/editor/notices.dart';
import 'package:chemkova/src/ui/presentation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

void main() {
  Future<void> togglePresentationMode(WidgetTester tester) async {
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Presentation Mode'));
    await tester.pumpAndSettle();
  }

  const version = 'ChemKova $appVersion';

  testWidgets('Presentation Mode shows the version and the keys pressed', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    expect(find.text(version), findsNothing);

    await togglePresentationMode(tester);
    expect(find.text(version), findsOneWidget);
    // Tests run as a debug build.
    expect(find.text('Debug build, not an official release'), findsOneWidget);
    expect(find.byType(PointerHighlights), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(find.text('br'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(find.text('Ctrl'), findsOneWidget);
    expect(find.text('Z'), findsOneWidget);
    expect(find.text('×2'), findsOneWidget);

    await togglePresentationMode(tester);
    expect(find.text(version), findsNothing);
    expect(find.text('Ctrl'), findsNothing);
    expect(find.byType(PointerHighlights), findsNothing);
  });

  testWidgets('the version closes with its ×, and comes back with the mode', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text(version), findsNothing);

    // The keys still show.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('Enter'), findsOneWidget);

    await togglePresentationMode(tester);
    await togglePresentationMode(tester);
    expect(find.text(version), findsOneWidget);
    await togglePresentationMode(tester);
  });

  testWidgets('the version can be dragged out of the way', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);
    final before = tester.getTopLeft(find.text(version));

    await tester.drag(find.text(version), const Offset(200, -150));
    await tester.pumpAndSettle();
    final moved = tester.getTopLeft(find.text(version)) - before;
    expect(moved.dx, greaterThan(150));
    expect(moved.dy, lessThan(-100));

    // It stays there while the window is open.
    await togglePresentationMode(tester);
    await togglePresentationMode(tester);
    expect(tester.getTopLeft(find.text(version)) - before, moved);
    await togglePresentationMode(tester);
  });
}

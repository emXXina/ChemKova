// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/main.dart';
import 'package:chemkova/src/ui/drawing_canvas.dart';
import 'package:chemkova/src/ui/presentation.dart';
import 'package:chemkova/src/ui/recording/recording_scope.dart';
import 'package:chemkova/src/ui/recording/window_capture.dart';
import 'package:chemkova/src/ui/template_panel.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ClipRect, Text, TextField;

import 'recording_panel_helpers.dart';

void main() {
  // Apply Without Recording shows what a take shows, keys and halo
  // included, without recording.
  Future<void> togglePresentationMode(WidgetTester tester) =>
      toggleApplying(tester);

  Future<void> placeKeys(WidgetTester tester, String place) async {
    await chooseKeys(tester, place);
    await closeRecordingPanel(tester);
  }

  final lineField = find.widgetWithText(TextField, 'Above the Title');
  final titleField = find.widgetWithText(TextField, 'Title');
  final strip = find.byType(PresentationCaptionStrip);
  // The halo in what's recorded; another is drawn over the record button.
  final halo = find.descendant(
    of: find.byType(WindowCapture),
    matching: find.byType(PointerHighlights),
  );

  Future<void> setCaption(
    WidgetTester tester, {
    String line = '',
    required String title,
  }) async {
    await openRecordingPanel(tester);
    await tester.enterText(lineField, line);
    await tester.enterText(titleField, title);
    await tester.pumpAndSettle();
    await closeRecordingPanel(tester);
  }

  testWidgets('Apply Without Recording shows the keys pressed and the halo', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    expect(find.byType(PresentationPanel), findsNothing);

    await togglePresentationMode(tester);
    expect(find.byType(PresentationPanel), findsOneWidget);
    expect(halo, findsOneWidget);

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
    expect(find.byType(PresentationPanel), findsNothing);
    expect(find.text('Ctrl'), findsNothing);
    expect(find.byType(PointerHighlights), findsNothing);
  });

  testWidgets('the halo shows over the record button too, outside what '
      'recordings capture', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    final outside = find.byWidgetPredicate(
      (widget) => widget is PointerHighlights,
      skipOffstage: false,
    );
    final captured = find.descendant(
      of: find.byType(WindowCapture),
      matching: find.byType(PointerHighlights),
    );
    await togglePresentationMode(tester);
    expect(outside, findsNWidgets(2));
    expect(captured, findsOneWidget);
    final slot = RecordingScope.maybeOf(
      tester.element(find.byType(WindowCapture)),
    )!.slot.value;
    expect(
      tester.getRect(
        find.ancestor(of: outside.last, matching: find.byType(ClipRect)).first,
      ),
      slot,
    );

    await togglePresentationMode(tester);
    expect(outside, findsNothing);
  });

  testWidgets('a drag shows even without keys', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PresentationPanel)),
    );
    await gesture.moveBy(const Offset(30, 0));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(find.text('Drag'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    await togglePresentationMode(tester);
  });

  testWidgets('a drag after holding what it moves shows as a long drag', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);
    final at = tester.getCenter(find.byType(DrawingCanvas));
    await tester.tapAt(at);
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(at);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(30, 0));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(find.text('Long drag'), findsOneWidget);
    expect(find.text('Drag'), findsNothing);
    await gesture.up();
    await tester.pumpAndSettle();
    await togglePresentationMode(tester);
  });

  testWidgets('letters typed into a text field don\'t show', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);
    await openRecordingPanel(tester);
    await tester.tap(lineField);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(find.text('br'), findsNothing);
    expect(find.text('⌫'), findsNothing);

    await closeRecordingPanel(tester);
    await togglePresentationMode(tester);
  });

  testWidgets('the keys show where Keys puts them', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);

    await placeKeys(tester, 'Top Right');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    final canvas = tester.getRect(find.byType(PresentationPanel));
    final key = tester.getCenter(find.text('Enter'));
    expect(key.dx, greaterThan(canvas.center.dx));
    expect(key.dy, lessThan(canvas.center.dy));

    await placeKeys(tester, 'Bottom Left');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    final back = tester.getCenter(find.text('Esc'));
    expect(back.dx, lessThan(canvas.center.dx));
    expect(back.dy, greaterThan(canvas.center.dy));
    await togglePresentationMode(tester);
  });

  testWidgets('Keys Off keeps the halo without key caps', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);

    await placeKeys(tester, 'Off');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.byType(PresentationPanel), findsNothing);
    expect(find.text('Enter'), findsNothing);
    expect(halo, findsOneWidget);

    await placeKeys(tester, 'Bottom Left');
    await togglePresentationMode(tester);
  });

  testWidgets('Pointer Halo off keeps the key caps without the halo', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);
    await tapInRecordingPanel(tester, find.text('Pointer Halo'));
    await closeRecordingPanel(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('Enter'), findsOneWidget);
    expect(find.byType(PointerHighlights), findsNothing);

    await tapInRecordingPanel(tester, find.text('Pointer Halo'));
    await closeRecordingPanel(tester);
    expect(halo, findsOneWidget);
    await togglePresentationMode(tester);
  });

  testWidgets('keys, halo and caption show only while the setup applies', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await setCaption(tester, title: 'Three molecules.');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(strip, findsNothing);
    expect(find.byType(PresentationPanel), findsNothing);
    expect(find.byType(PointerHighlights), findsNothing);

    await togglePresentationMode(tester);
    expect(find.text('Three molecules.'), findsOneWidget);
    expect(find.byType(PresentationPanel), findsOneWidget);
    expect(halo, findsOneWidget);
    await togglePresentationMode(tester);
  });

  testWidgets('the caption shows above the canvas, stays with the window '
      'and clears', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);
    expect(strip, findsNothing);

    await setCaption(
      tester,
      line: 'Aspirin scheme · 4/10',
      title: 'Three molecules.',
    );
    expect(find.text('Aspirin scheme · 4/10'), findsOneWidget);
    expect(find.text('Three molecules.'), findsOneWidget);

    await togglePresentationMode(tester);
    expect(strip, findsNothing);
    await togglePresentationMode(tester);
    expect(find.text('Three molecules.'), findsOneWidget);

    // A click on it opens the panel, filled in.
    await tester.tap(find.text('Three molecules.'));
    await tester.pumpAndSettle();
    expect(recordingPanel, findsOneWidget);
    expect(
      tester.widget<TextField>(titleField).controller!.text,
      'Three molecules.',
    );
    await tester.enterText(titleField, '');
    await tester.pumpAndSettle();
    expect(strip, findsNothing);
    await closeRecordingPanel(tester);
    await togglePresentationMode(tester);
  });

  testWidgets('Shift+Enter breaks the title, Enter leaves it, Esc closes '
      'the panel', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);
    await openRecordingPanel(tester);

    await tester.enterText(titleField, 'Three molecules.');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(
      tester.widget<TextField>(titleField).controller!.text,
      'Three molecules.\n',
    );

    await tester.enterText(titleField, 'Three molecules.\nMake it a reaction.');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(titleField).controller!.text,
      'Three molecules.\nMake it a reaction.',
    );
    expect(
      find.descendant(
        of: strip,
        matching: find.text('Three molecules.\nMake it a reaction.'),
      ),
      findsOneWidget,
    );

    await tester.tap(titleField);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(recordingPanel, findsNothing);
    await togglePresentationMode(tester);
  });

  testWidgets('the caption keeps its height and text size for two lines', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);

    await setCaption(tester, title: 'One line.');
    final height = tester.getSize(strip).height;
    final size = tester.widget<Text>(find.text('One line.')).style!.fontSize;
    expect(height, PresentationCaptionStrip.height);

    await setCaption(tester, title: 'Two\nlines.');
    expect(tester.getSize(strip).height, height);
    expect(tester.widget<Text>(find.text('Two\nlines.')).style!.fontSize, size);
    await togglePresentationMode(tester);
  });

  testWidgets('menus open over the caption', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);
    await setCaption(tester, title: 'Put any molecule\non a number key.');

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    // An item where the menu lies over the caption can still be clicked.
    final item = find.text('Show Drawing Warnings').hitTestable();
    expect(item, findsOneWidget);
    expect(tester.getRect(strip).contains(tester.getCenter(item)), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await togglePresentationMode(tester);
  });

  testWidgets('the caption spans the canvas and leaves the view controls '
      'and the Templates panel where they were', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await togglePresentationMode(tester);
    final fit = find.text('Fit');
    final panel = find.byType(TemplatePanel);
    final fitAt = tester.getTopLeft(fit);
    final panelRect = tester.getRect(panel);

    await setCaption(tester, title: 'A caption.');
    expect(fit, findsOneWidget);
    expect(tester.getTopLeft(fit), fitAt);
    expect(tester.getRect(panel), panelRect);
    expect(tester.getRect(strip).right, lessThanOrEqualTo(panelRect.left));

    // Still the canvas's own controls, which zoom it.
    String? percent() => tester
        .widget<Text>(
          find.descendant(
            of: find.byTooltip('Click to Type a Zoom'),
            matching: find.byType(Text),
          ),
        )
        .data;
    final before = percent();
    await tester.tap(find.byTooltip('Zoom In (Ctrl+Plus or Ctrl+Wheel Up)'));
    await tester.pump();
    expect(percent(), isNot(before));
    await togglePresentationMode(tester);
  });
}

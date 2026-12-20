// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:chemkova/main.dart';
import 'package:chemkova/src/editor/settings.dart';
import 'package:chemkova/src/ui/drawing_canvas.dart';
import 'package:chemkova/src/ui/presentation.dart';
import 'package:chemkova/src/ui/recording/recorder.dart';
import 'package:chemkova/src/ui/recording/recording_scope.dart';
import 'package:chemkova/src/ui/recording/window_capture.dart';
import 'package:chemkova/src/ui/template_panel.dart';
import 'package:chemkova/src/ui/window_title.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show EditableText, Rect, SizedBox, TextField;

import '../widget_test.dart' show MemorySessionStore, MemorySettingsStore;
import 'recording_panel_helpers.dart';

void main() {
  final countdown = find.byKey(recordingCountdownKey);
  final canvas = find.byType(DrawingCanvas);

  /// What the runner was asked, as the window channel's calls other than
  /// the title. A recording's shape makes the window 540 × 960, as on a 1080p screen, and giving
  /// it back 800 × 600, as runners resize at once and say to what size.
  List<(String, Object?)> mockWindow(WidgetTester tester) {
    final calls = <(String, Object?)>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    void resize(double width, double height) => tester.view.physicalSize =
        Size(width, height) * tester.view.devicePixelRatio;
    messenger.setMockMethodCallHandler(windowChannel, (call) async {
      if (call.method == 'setTitle') return null;
      calls.add((call.method, call.arguments));
      switch (call.method) {
        case 'fitRecordingArea':
          resize(540, 960);
          return [540.0, 960.0];
        case 'restoreRecordingArea':
          resize(800, 600);
          return [800.0, 600.0];
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(windowChannel, null));
    addTearDown(tester.view.reset);
    return calls;
  }

  RecordingController recorder(WidgetTester tester) =>
      RecordingScope.maybeOf(tester.element(find.byType(WindowCapture)))!;

  double fileLeft(WidgetTester tester) =>
      tester.getTopLeft(find.text('File')).dx;

  testWidgets('Hide the Templates Panel hides it while the setup applies, '
      'without the setting', (tester) async {
    final store = MemorySettingsStore();
    await tester.pumpWidget(ChemKovaApp(settingsStore: store));
    await tapInRecordingPanel(tester, find.text('Hide the Templates Panel'));
    await closeRecordingPanel(tester);
    expect(find.byType(TemplatePanel), findsOneWidget);

    await toggleApplying(tester);
    expect(find.byType(TemplatePanel), findsNothing);
    expect(store.settings.templatesHidden, isFalse);

    await toggleApplying(tester);
    expect(find.byType(TemplatePanel), findsOneWidget);
    expect(store.settings.templatesHidden, isFalse);
  });

  testWidgets('the settings read again never touch the window\'s setup', (
    tester,
  ) async {
    final store = MemorySettingsStore();
    await tester.pumpWidget(ChemKovaApp(settingsStore: store));
    await tapInRecordingPanel(tester, find.text('9:16'));
    await closeRecordingPanel(tester);
    // Another window, before the panel, writing the old setting.
    store.settings = const Settings(recordingArea: RecordingArea.wide);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(recorder(tester).aspect, 9 / 16);
  });

  testWidgets('the look stays while the take is saved, and goes once it\'s '
      'saved or discarded', (tester) async {
    final calls = mockWindow(tester);
    // Saving asks for a file at once: a dialog left open.
    const files = MethodChannel('plugins.flutter.io/file_selector');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      files,
      (call) => Completer<Object?>().future,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(files, null));
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    final plain = fileLeft(tester);
    await tapInRecordingPanel(tester, find.text('9:16'));
    await closeRecordingPanel(tester);
    expect(fileLeft(tester), plain);

    await pressCtrlShiftR(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    final shaped = fileLeft(tester);
    expect(shaped, greaterThan(plain));
    final controller = recorder(tester);
    controller.stop();
    await tester.pump();
    await tester.pump();
    expect(fileLeft(tester), shaped);
    expect(calls, [('fitRecordingArea', 9 / 16)]);

    controller.clear();
    await tester.pump();
    await tester.pump();
    expect(calls.last, ('restoreRecordingArea', null));
    expect(fileLeft(tester), plain);
  });

  testWidgets('the panel stays open while the drawing is edited, and Esc '
      'ends a drag before it closes the panel', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await openRecordingPanel(tester);
    final panel = tester.getRect(recordingPanel);
    final area = tester.getRect(canvas);
    final at = Offset((area.left + panel.left) / 2, area.center.dy);
    final editor = tester.widget<DrawingCanvas>(canvas).editor;

    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(editor.document.isEmpty, isFalse);
    expect(recordingPanel, findsOneWidget);

    final drag = await tester.startGesture(at + const Offset(0, 60));
    await drag.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(editor.hasPress, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(editor.hasPress, isFalse);
    expect(recordingPanel, findsOneWidget);
    await drag.up();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(recordingPanel, findsNothing);
  });

  testWidgets('Ctrl+Shift+R closes the Settings panel and the recording '
      'panel before the countdown', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Show Drawing Warnings'), findsOneWidget);
    await pressCtrlShiftR(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(countdown, findsOneWidget);
    expect(find.text('Show Drawing Warnings'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    await openRecordingPanel(tester);
    await pressCtrlShiftR(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(countdown, findsOneWidget);
    expect(recordingPanel, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
  });

  testWidgets('Ctrl+Shift+R records with the window\'s setup without '
      'opening the panel', (tester) async {
    final calls = mockWindow(tester);
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    await tapInRecordingPanel(tester, find.text('1:1'));
    await closeRecordingPanel(tester);
    await pressCtrlShiftR(tester);
    expect(calls, [('fitRecordingArea', 1.0)]);
    expect(recordingPanel, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
  });

  testWidgets('a resize by hand makes the shape As It Is, and turning the '
      'switch off then leaves the window as it is', (tester) async {
    final calls = mockWindow(tester);
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    final plain = fileLeft(tester);
    await tapInRecordingPanel(tester, find.text('9:16'));
    await closeRecordingPanel(tester);
    await toggleApplying(tester);
    await tester.pump();
    expect(calls, [('fitRecordingArea', 9 / 16)]);
    expect(fileLeft(tester), greaterThan(plain));

    tester.view.physicalSize = const Size(700, 700) * tester.view.devicePixelRatio;
    await tester.pump();
    await tester.pump();
    expect(calls.last, ('forgetRecordingArea', null));
    expect(recorder(tester).aspect, isNull);
    // The Short's margins went with the shape.
    expect(fileLeft(tester), plain);

    await toggleApplying(tester);
    expect(calls.where((call) => call.$1 == 'restoreRecordingArea'), isEmpty);
  });

  testWidgets('a size ChemKova gave the window and a change of the screen\'s '
      'scale keep the shape', (tester) async {
    final calls = mockWindow(tester);
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    await tapInRecordingPanel(tester, find.text('9:16'));
    await closeRecordingPanel(tester);
    await toggleApplying(tester);
    await tester.pump();
    tester.view.devicePixelRatio = 2;
    await tester.pump();
    await tester.pump();
    expect(calls.map((call) => call.$1), isNot(contains('forgetRecordingArea')));
    expect(recorder(tester).aspect, 9 / 16);
    await toggleApplying(tester);
  });

  testWidgets('the zoom and the middle stay as the window takes the shape '
      'and gets its own back, and a resize by hand still fits', (
    tester,
  ) async {
    mockWindow(tester);
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    final state = tester.state<DrawingCanvasState>(canvas);
    final editor = tester.widget<DrawingCanvas>(canvas).editor;
    await tester.tapAt(tester.getCenter(canvas) + const Offset(100, 60));
    await tester.pumpAndSettle();
    Offset fromMiddle() {
      final Rect drawn = state.windowRectOf(editor.drawingBounds!)!;
      return drawn.center - tester.getRect(canvas).center;
    }

    final before = fromMiddle();
    final zoom = editor.view.zoom;
    await tapInRecordingPanel(tester, find.text('9:16'));
    await closeRecordingPanel(tester);
    await toggleApplying(tester);
    await tester.pump();
    expect(editor.view.zoom, zoom);
    expect(fromMiddle().dx, closeTo(before.dx, 1.5));
    expect(fromMiddle().dy, closeTo(before.dy, 1.5));

    await toggleApplying(tester);
    await tester.pump();
    expect(editor.view.zoom, zoom);
    expect(fromMiddle().dx, closeTo(before.dx, 1.5));
    expect(fromMiddle().dy, closeTo(before.dy, 1.5));

    tester.view.physicalSize = const Size(700, 500) * tester.view.devicePixelRatio;
    await tester.pump();
    await tester.pump();
    expect(fromMiddle().dx.abs(), lessThan(3));
  });

  testWidgets('the title keeps its focus as the caption comes and goes in '
      'a 9:16 window', (tester) async {
    mockWindow(tester);
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    await tapInRecordingPanel(tester, find.text('9:16'));
    await tapInRecordingPanel(tester, find.text('Apply Without Recording'));
    final title = find.widgetWithText(TextField, 'Title');
    await tester.ensureVisible(title);
    await tester.pumpAndSettle();
    await tester.tap(title);
    await tester.pump();
    bool focused() => tester
        .widget<EditableText>(
          find.descendant(of: title, matching: find.byType(EditableText)),
        )
        .focusNode
        .hasFocus;
    expect(focused(), isTrue);

    tester.testTextInput.enterText('Three molecules.');
    await tester.pumpAndSettle();
    expect(find.byType(PresentationCaptionStrip), findsOneWidget);
    expect(focused(), isTrue);

    tester.testTextInput.enterText('');
    await tester.pumpAndSettle();
    expect(find.byType(PresentationCaptionStrip), findsNothing);
    expect(focused(), isTrue);
    await closeRecordingPanel(tester);
    await toggleApplying(tester);
  });

  testWidgets('the panel stays below the red dot as the setup applies', (
    tester,
  ) async {
    mockWindow(tester);
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    await tapInRecordingPanel(tester, find.text('9:16'));
    await tapInRecordingPanel(tester, find.text('Hide the Templates Panel'));
    double fromRight() =>
        tester.view.physicalSize.width / tester.view.devicePixelRatio -
        tester.getTopRight(recordingPanel).dx;
    final top = tester.getTopRight(recordingPanel).dy;
    final right = fromRight();
    await tapInRecordingPanel(tester, find.text('Apply Without Recording'));
    expect(tester.getTopRight(recordingPanel).dy, top);
    expect(fromRight(), right);
    await tapInRecordingPanel(tester, find.text('Apply Without Recording'));
    expect(fromRight(), right);
    await closeRecordingPanel(tester);
  });

  testWidgets('End Card says why it is greyed out', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await openRecordingPanel(tester);
    expect(find.text('Only 9:16 recordings end on a card'), findsOneWidget);
    await tapInRecordingPanel(tester, find.text('9:16'));
    expect(find.text('Only 9:16 recordings end on a card'), findsNothing);
    await closeRecordingPanel(tester);
  });

  testWidgets('the setup survives a restart in the window\'s session, with '
      'the switch off', (tester) async {
    final sessions = MemorySessionStore();
    await tester.pumpWidget(ChemKovaApp(sessionStore: sessions));
    await tester.tapAt(tester.getCenter(canvas));
    await tester.pumpAndSettle();
    await openRecordingPanel(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Title'),
      'Three molecules.',
    );
    await tapInRecordingPanel(tester, find.text('16:9'));
    await tapInRecordingPanel(tester, find.text('Apply Without Recording'));
    await closeRecordingPanel(tester);
    await tester.pump(const Duration(seconds: 1));
    final session = sessions.saved.last;
    expect(session.recording?.title, 'Three molecules.');
    expect(session.recording?.area, RecordingArea.wide);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(ChemKovaApp(session: session));
    await tester.pump();
    expect(find.byType(PresentationCaptionStrip), findsNothing);
    expect(recorder(tester).aspect, 16 / 9);
    await toggleApplying(tester);
    expect(find.text('Three molecules.'), findsOneWidget);
    await toggleApplying(tester);
  });
}

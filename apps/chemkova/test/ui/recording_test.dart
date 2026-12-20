// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:ui' as ui;

import 'package:chemkova/main.dart';
import 'package:chemkova/src/editor/drawing.dart'
    show AtomHighlightOp, DrawOp, FrameOp;
import 'package:chemkova/src/editor/frames.dart';
import 'package:chemkova/src/ui/drawing_canvas.dart';
import 'package:chemkova/src/ui/drawing_painter.dart';
import 'package:chemkova/src/ui/recording/mp4_sink.dart';
import 'package:chemkova/src/ui/recording/recorder.dart';
import 'package:chemkova/src/ui/recording/recording_scope.dart';
import 'package:chemkova/src/ui/recording/window_capture.dart';
import 'package:chemkova/src/ui/template_panel.dart';
import 'package:chemkova/src/ui/window_title.dart';
import 'package:chemkova_core/chemkova_core.dart' show Point2;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kDoubleTapTimeout;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show
        Align,
        Alignment,
        Color,
        ColoredBox,
        CustomPaint,
        Icons,
        Rect,
        MaterialApp,
        Positioned,
        InkWell,
        Scaffold,
        Stack,
        Text,
        ValueListenableBuilder,
        ValueNotifier;

import 'recording_panel_helpers.dart';

void main() {
  final record = find.byTooltip('Record (Ctrl+Shift+R)');
  final cancel = find.byTooltip('Cancel Recording (Ctrl+Shift+R)');
  final stop = find.byTooltip('Stop Recording (Ctrl+Shift+R)');
  final countdown = find.byKey(recordingCountdownKey);
  String? shown(WidgetTester tester) => tester.widget<Text>(countdown).data;

  testWidgets('the red dot opens the panel and closes it, its Record counts '
      'down, and a second click cancels', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    expect(recordingDot, findsOneWidget);

    await tester.tap(recordingDot);
    await tester.pumpAndSettle();
    expect(recordingPanel, findsOneWidget);
    expect(countdown, findsNothing);
    await tester.tap(recordingDot);
    await tester.pumpAndSettle();
    expect(recordingPanel, findsNothing);

    await tapInRecordingPanel(tester, find.text('Record'));
    expect(recordingPanel, findsNothing);
    expect(shown(tester), '3');
    await tester.pump(const Duration(seconds: 1));
    expect(shown(tester), '2');

    await tester.tap(cancel);
    await tester.pump();
    expect(countdown, findsNothing);
    expect(recordingDot, findsOneWidget);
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

  testWidgets('Esc cancels the countdown and stops the recording', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();

    await pressCtrlShiftR(tester);
    await tester.pump();
    expect(shown(tester), '3');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(countdown, findsNothing);
    expect(recordingDot, findsOneWidget);

    await pressCtrlShiftR(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(stop, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(stop, findsNothing);
  });

  testWidgets('videos show the red dot after the bell, not a gap', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    final recordedDot = find.descendant(
      of: find.byType(WindowCapture),
      matching: find.byIcon(Icons.fiber_manual_record),
    );
    expect(recordedDot, findsOneWidget);
    final slot = tester.getRect(recordedDot);

    await pressCtrlShiftR(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(stop, findsOneWidget);
    expect(tester.getRect(recordedDot), slot);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
  });

  testWidgets('while a take is saved, only the darkened slot shows the dot', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    final controller = RecordingScope.maybeOf(
      tester.element(find.byType(WindowCapture)),
    )!;
    await pressCtrlShiftR(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    controller.stop();
    await tester.pump();
    final dots = find.byIcon(Icons.fiber_manual_record);
    expect(dots, findsOneWidget);
    expect(
      find.descendant(of: find.byType(WindowCapture), matching: dots),
      findsOneWidget,
    );
  });

  testWidgets('the stop button\'s clock adds no frames, so pauses shorten', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    final controller = RecordingScope.maybeOf(
      tester.element(find.byType(WindowCapture)),
    )!;
    await pressCtrlShiftR(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(stop, findsOneWidget);
    final changes = WindowCapture.boundary!.changes;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(WindowCapture.boundary!.changes, changes);
    controller.stop();
    expect(controller.take!.frames, hasLength(1));
    await tester.pump();
  });

  testWidgets('the panel\'s Resolution sets the video\'s size', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    await tapInRecordingPanel(tester, find.text('2160p (4K)'));
    await closeRecordingPanel(tester);

    final controller = RecordingScope.maybeOf(
      tester.element(find.byType(WindowCapture)),
    )!;
    await pressCtrlShiftR(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    controller.stop();
    final take = controller.take!;
    final size = tester.getSize(find.byType(WindowCapture));
    expect(size.width < size.height ? take.width : take.height, 2160);
    expect(take.width / take.height, closeTo(size.width / size.height, 0.01));
    await tester.pump();
  });

  group('areas', () {
    test('a window fitted to an area gives its exact shape', () {
      expect(videoSize(const Size(607.5, 1080), 1080, 9 / 16), (
        1080,
        1920,
        1920 / 1080,
      ));
      // A pixel off: filled, cut by as little.
      final (width, height, ratio) = videoSize(
        const Size(608, 1080),
        1080,
        9 / 16,
      );
      expect((width, height), (1080, 1920));
      expect(ratio, closeTo(1920 / 1080, 0.001));
      expect(videoSize(const Size(900, 900), 2160, 1).$1, 2160);
      expect(videoSize(const Size(1600, 900), 1080, 16 / 9).$1, 1920);
    });

    test('a window that couldn\'t be fitted keeps its own shape', () {
      expect(videoSize(const Size(1600, 1000), 1080, 9 / 16), (
        1728,
        1080,
        1080 / 1000,
      ));
      expect(videoSize(const Size(1600, 1000), 1080, null), (
        1728,
        1080,
        1080 / 1000,
      ));
    });

    testWidgets('the window takes the shape from the countdown until the '
        'take is over, or while Apply Without Recording is on', (tester) async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(windowChannel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(windowChannel, null),
      );
      List<Object?> windowCalls() => [
        for (final call in calls)
          if (call.method != 'setTitle') (call.method, call.arguments),
      ];

      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      // Choosing the shape alone leaves the window as it is.
      await tapInRecordingPanel(tester, find.text('9:16'));
      await closeRecordingPanel(tester);
      expect(windowCalls(), isEmpty);

      await pressCtrlShiftR(tester);
      expect(windowCalls(), [('fitRecordingArea', 9 / 16)]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(windowCalls().last, ('restoreRecordingArea', null));

      calls.clear();
      await toggleApplying(tester);
      expect(windowCalls(), [('fitRecordingArea', 9 / 16)]);
      // Again for the countdown, in case the window was moved meanwhile,
      // and given back neither after the take nor before the switch is off.
      await pressCtrlShiftR(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(windowCalls(), [
        ('fitRecordingArea', 9 / 16),
        ('fitRecordingArea', 9 / 16),
      ]);
      await toggleApplying(tester);
      expect(windowCalls().last, ('restoreRecordingArea', null));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a Short keeps the menus and the Templates panel clear of '
        'its sides, which phones cut off, while it applies', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      final width = tester.getSize(find.byType(WindowCapture)).width;
      double fileLeft() => tester.getTopLeft(find.text('File')).dx;
      double groupsRight() => tester.getTopRight(find.text('Groups')).dx;
      final file = fileLeft();
      final groups = groupsRight();
      final panel = tester.getSize(find.byType(TemplatePanel)).width;

      await tapInRecordingPanel(tester, find.text('9:16'));
      await closeRecordingPanel(tester);
      expect(fileLeft(), file);

      await toggleApplying(tester);
      final margin = (width * 0.05).roundToDouble();
      expect(fileLeft(), closeTo(file + margin, 0.5));
      expect(groupsRight(), closeTo(groups - margin, 0.5));
      // The panel's contents keep their room.
      expect(tester.getSize(find.byType(TemplatePanel)).width, panel);

      await toggleApplying(tester);
      expect(fileLeft(), file);
    });
  });

  group('a frame on the canvas', () {
    Future<void> addFrame(WidgetTester tester) async {
      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Frame'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A4 in Word'));
      await tester.pumpAndSettle();
    }

    Future<void> chooseFrameArea(WidgetTester tester) async {
      await tapInRecordingPanel(tester, find.text('Frame'));
      await tapInRecordingPanel(tester, find.text('Frame: A4 in Word'));
      await closeRecordingPanel(tester);
    }

    Future<RecordingController> startRecording(WidgetTester tester) async {
      final controller = RecordingScope.maybeOf(
        tester.element(find.byType(WindowCapture)),
      )!;
      await pressCtrlShiftR(tester);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(stop, findsOneWidget);
      return controller;
    }

    testWidgets('is greyed out while the drawing has no frame', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      await openRecordingPanel(tester);
      InkWell frame() => tester.widget<InkWell>(
        find.ancestor(of: find.text('Frame'), matching: find.byType(InkWell)),
      );
      expect(frame().onTap, isNull);
      await closeRecordingPanel(tester);
      await addFrame(tester);
      await openRecordingPanel(tester);
      expect(frame().onTap, isNotNull);
      await closeRecordingPanel(tester);
    });

    testWidgets('leaves what lies outside the canvas white', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => RecordingScope(child: child!),
          home: const ColoredBox(color: Color(0xFFFF0000)),
        ),
      );
      await tester.pump();
      Future<List<int> Function(int, int)> render(ui.Scene scene) async {
        final image = scene.toImageSync(20, 20);
        final bytes = (await tester.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        image.dispose();
        scene.dispose();
        return (x, y) => [
          for (var i = 0; i < 4; i++) bytes.getUint8((y * 20 + x) * 4 + i),
        ];
      }

      const red = [255, 0, 0, 255];
      const white = [255, 255, 255, 255];
      const blue = [0, 0, 255, 255];
      final boundary = WindowCapture.boundary!;
      var pixel = await render(
        boundary.buildScene(
          1,
          const Offset(10, 10),
          shown: const Rect.fromLTWH(10, 10, 10, 10),
        ),
      );
      expect(pixel(5, 5), red);
      expect(pixel(15, 15), white);
      expect(pixel(15, 5), white);

      // The drawing below shows outside, and where the view controls are.
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        ui.Paint()..color = const Color(0xFF0000FF),
      );
      pixel = await render(
        boundary.buildScene(
          1,
          const Offset(10, 10),
          shown: const Rect.fromLTWH(10, 10, 10, 10),
          hidden: const Rect.fromLTWH(10, 10, 4, 4),
          below: recorder.endRecording(),
        ),
      );
      expect(pixel(1, 1), blue);
      expect(pixel(5, 5), red);
      expect(pixel(15, 15), blue);
    });

    testWidgets('lists the drawing\'s frames by name, numbered where two '
        'read alike', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      await addFrame(tester);
      await addFrame(tester);
      await tapInRecordingPanel(tester, find.text('Frame'));
      expect(find.text('Frame: A4 in Word'), findsOneWidget);
      expect(find.text('Frame: A4 in Word (2)'), findsOneWidget);
      await closeRecordingPanel(tester);
    });

    testWidgets('a red border shows around it from the countdown on, and '
        'around the window for other areas', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      final border = find.byKey(recordingBorderKey);
      Rect? borderFrame() =>
          // ignore: avoid_dynamic_calls
          (tester.widget<CustomPaint>(border).painter as dynamic).frame
              as Rect?;

      await pressCtrlShiftR(tester);
      await tester.pump();
      expect(border, findsOneWidget);
      expect(borderFrame(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(border, findsNothing);

      await addFrame(tester);
      await chooseFrameArea(tester);
      final controller = await startRecording(tester);
      final frame = controller.region!.place()!.area;
      expect(borderFrame(), frame);
      tester
          .state<DrawingCanvasState>(find.byType(DrawingCanvas))
          .panView(const Point2(0, 1));
      await tester.pump();
      await tester.pump();
      expect(borderFrame(), controller.region!.place()!.area);
      expect(borderFrame(), isNot(frame));
      controller.stop();
      await tester.pump();
      expect(border, findsNothing);
    });

    testWidgets('gives the video the frame\'s shape, leaves the window as it '
        'is, and follows the view', (tester) async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(windowChannel, (call) async {
        if (call.method != 'setTitle') calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(windowChannel, null),
      );
      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      final canvas = find.byType(DrawingCanvas);
      await addFrame(tester);
      await chooseFrameArea(tester);
      expect(calls, isEmpty);

      final controller = await startRecording(tester);
      final region = controller.region!;
      final before = region.place()!.area;
      expect(region.place()!.shown, tester.getRect(canvas).deflate(1));
      expect(
        tester.state<DrawingCanvasState>(canvas).viewControlsWindowRect,
        isNotNull,
      );
      expect(
        region.place()!.hidden,
        tester.state<DrawingCanvasState>(canvas).viewControlsWindowRect,
      );
      // Its lines aren't drawn while it's recorded.
      expect(tester.widget<DrawingCanvas>(canvas).recordedFrame, isNotNull);
      List<DrawOp> painted() => tester
          .widgetList<CustomPaint>(
            find.descendant(of: canvas, matching: find.byType(CustomPaint)),
          )
          .map((paint) => paint.painter)
          .whereType<DrawingPainter>()
          .single
          .ops;
      expect(painted().whereType<FrameOp>(), isEmpty);
      // Frames within one thirtieth of a second of the take's stopwatch
      // replace each other.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      tester.state<DrawingCanvasState>(canvas).panView(const Point2(1, 0));
      await tester.pump();
      final after = region.place()!.area;
      expect(
        after.left,
        closeTo(before.left - DrawingCanvasState.panStep, 1e-9),
      );
      controller.stop();
      await tester.pump();
      expect(painted().whereType<FrameOp>(), hasLength(1));

      final take = controller.take!;
      final textArea = PageSizes.wordMargin * 2;
      const a4 = FramePresets.a4InWord;
      expect(take.width, 1080);
      expect(
        take.height / take.width,
        closeTo((a4.height - textArea) / (a4.width - textArea), 0.01),
      );
      expect(take.frames, hasLength(greaterThanOrEqualTo(2)));
      expect(take.scale, 1);
      expect(calls, isEmpty);
      await tester.pump();
    });

    testWidgets('shows the pointer only over the frame, placed in it', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      final canvas = find.byType(DrawingCanvas);
      await addFrame(tester);
      await chooseFrameArea(tester);

      // On the menu bar, outside the frame.
      const outside = Offset(2, 2);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: outside);
      await tester.pump();
      final controller = await startRecording(tester);
      final frame = controller.region!.place()!.area;
      expect(frame.contains(outside), isFalse);
      // The take's clock is a stopwatch, and frames within one thirtieth
      // of a second replace each other.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      final shown = frame.intersect(tester.getRect(canvas));
      await mouse.moveTo(shown.center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      controller.stop();

      final take = controller.take!;
      expect(take.frames.first.pointer, isNull);
      final pointer = take.frames.last.pointer!;
      final expected =
          (shown.center - frame.topLeft) * (take.width / frame.width);
      expect(pointer.position.dx * take.scale, closeTo(expected.dx, 1));
      expect(pointer.position.dy * take.scale, closeTo(expected.dy, 1));
      await mouse.removePointer();
      await tester.pump();
    });
  });

  group('stopping cuts before what stopped it', () {
    test('a shortcut began when its modifiers went down', () {
      // Ctrl at 100, Shift at 105, R at 110.
      expect(chordStart([100, 105], 110, 30), 100);
      expect(chordStart([105, 100], 110, 30), 100);
      // Shift held since a drag long before stays in the video.
      expect(chordStart([20, 105], 110, 30), 105);
      expect(chordStart([], 110, 30), 110);
    });

    test('a cut take ends where it was cut', () {
      ui.Scene scene() => (ui.SceneBuilder()..pushOffset(0, 0)).build();
      final take = Recording(
        frames: [
          for (final tick in [0, 10, 20, 30]) RecordedFrame(tick, scene()),
        ],
        width: 4,
        height: 2,
        endTick: 40,
      );
      final cut = take.cutAt(20);
      expect(cut.frames.map((frame) => frame.tick), [0, 10]);
      expect(cut.endTick, 20);
      expect(take.frames, isEmpty);
      cut.dispose();
    });

    testWidgets('Ctrl+Shift+R stops the recording', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      await pressCtrlShiftR(tester);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(stop, findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(stop, findsNothing);
    });

    testWidgets('clicking stop ends the take before the button was pressed', (
      tester,
    ) async {
      // Without the editor, which would save the take and drop it at once.
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => RecordingScope(child: child!),
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: RecordButtonSlot(),
            ),
          ),
        ),
      );
      await tester.pump();
      final controller = RecordingScope.maybeOf(
        tester.element(find.byType(WindowCapture)),
      )!;
      await tester.tap(record);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      final press = await tester.startGesture(tester.getCenter(stop));
      final downTick =
          controller.elapsed.inMicroseconds *
          RecordingController.fps ~/
          1000000;
      // Held a while in real time, as the take's clock is a stopwatch.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pump();
      await press.up();
      await tester.pump();
      expect(stop, findsNothing);
      // The halo pressed on the button and its ripple are cut off.
      expect(
        controller.take!.endTick,
        inInclusiveRange(downTick, downTick + 1),
      );
      controller.clear();
    });
  });

  testWidgets('the clean ending leaves out what presentation mode lays over '
      'the window, and the screen keeps it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => RecordingScope(child: child!),
        home: const Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: Color(0xFFFFFFFF))),
            Positioned(
              left: 0,
              top: 0,
              width: 20,
              height: 20,
              child: LeftOutOfEnding(
                child: ColoredBox(color: Color(0xFF00FF00)),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    Future<int> corner({required bool clean}) async =>
        (await tester.runAsync(() async {
          final scene = WindowCapture.boundary!.buildScene(
            1,
            Offset.zero,
            clean: clean,
          );
          final image = scene.toImageSync(4, 4);
          scene.dispose();
          final bytes = await image.toByteData();
          image.dispose();
          return bytes!.getUint32(0);
        }))!;

    expect(await corner(clean: false), 0x00FF00FF);
    expect(await corner(clean: true), 0xFFFFFFFF);
    await tester.pump();
    expect(await corner(clean: false), 0x00FF00FF);
  });

  testWidgets('the clean ending leaves out the highlight of what the pointer '
      'is over, which the canvas shows again', (tester) async {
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
    final canvas = find.byType(DrawingCanvas);
    final atom = tester.getCenter(canvas);
    await tester.tapAt(atom);
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(atom);
    await tester.pump();
    bool highlighted() => tester
        .widgetList<CustomPaint>(
          find.descendant(of: canvas, matching: find.byType(CustomPaint)),
        )
        .map((paint) => paint.painter)
        .whereType<DrawingPainter>()
        .single
        .ops
        .any((op) => op is AtomHighlightOp);
    expect(highlighted(), isTrue);

    final controller = RecordingScope.maybeOf(
      tester.element(find.byType(WindowCapture)),
    )!;
    controller.toggle();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    controller.stop();
    final take = controller.take!;
    Future<List<int>> pixels(ui.Scene scene) async =>
        (await tester.runAsync(() async {
          final image = scene.toImageSync(take.width, take.height);
          final bytes = await image.toByteData();
          image.dispose();
          return bytes!.buffer.asUint8List().toList();
        }))!;
    final last = await pixels(take.frames.last.scene);
    final clean = await pixels(take.clean!);
    var differing = 0;
    for (var i = 0; i < last.length; i++) {
      if (last[i] != clean[i]) differing++;
    }
    expect(differing, greaterThan(0));
    await tester.pump();
    expect(highlighted(), isTrue);
    controller.clear();
    await mouse.removePointer();
    await tester.pump();
  });

  testWidgets('a native dialog\'s time is left out of the take', (
    tester,
  ) async {
    final colour = ValueNotifier(const Color(0xFFFFFFFF));
    addTearDown(colour.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => RecordingScope(child: child!),
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: ValueListenableBuilder(
                  valueListenable: colour,
                  builder: (context, value, _) => ColoredBox(color: value),
                ),
              ),
              const Align(
                alignment: Alignment.topRight,
                child: RecordButtonSlot(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final controller = RecordingScope.maybeOf(
      tester.element(find.byType(WindowCapture)),
    )!;
    await tester.tap(record);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(stop, findsOneWidget);

    Future<void> wait(int milliseconds) => tester.runAsync(
      () => Future<void>.delayed(Duration(milliseconds: milliseconds)),
    );

    // The take's clock stands still while a dialog is open, and goes on
    // after it.
    final first = Completer<String>();
    final answer = controller.pauseFor(() => first.future);
    await tester.pump();
    expect(controller.isPaused, isTrue);
    final before = controller.elapsed;
    await wait(200);
    expect(controller.elapsed, before);
    first.complete('aspirin.chemkova');
    expect(await answer, 'aspirin.chemkova');
    expect(controller.isPaused, isFalse);
    await wait(100);
    expect(controller.elapsed, greaterThan(before));

    // As a menu closes before its dialog opens: kept.
    colour.value = const Color(0xFF00FF00);
    final second = Completer<void>();
    final closed = controller.pauseFor(() => second.future);
    await tester.pump();
    expect(controller.isPaused, isTrue);
    // Drawn behind the dialog: not in the video.
    colour.value = const Color(0xFF0000FF);
    await tester.pump();
    controller.stop();
    final colours = [
      for (final frame in controller.take!.frames)
        await tester.runAsync(() async {
          final image = frame.scene.toImageSync(4, 4);
          final bytes = await image.toByteData();
          image.dispose();
          return bytes!.getUint32(0);
        }),
    ];
    expect(colours.last, 0x00FF00FF);
    expect(colours, isNot(contains(0x0000FFFF)));
    second.complete();
    await closed;
    expect(controller.isPaused, isFalse);
    controller.clear();
  });

  group('MP4', () {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    Recording take(int frames) {
      ui.Scene scene() {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder)
            .drawColor(const ui.Color(0xFFFF0000), ui.BlendMode.src);
        final builder = ui.SceneBuilder()
          ..addPicture(ui.Offset.zero, recorder.endRecording());
        return builder.build();
      }

      return Recording(
        frames: [
          for (var i = 0; i < frames; i++) RecordedFrame(i * 2, scene()),
        ],
        width: 4,
        height: 2,
        endTick: frames * 2,
      );
    }

    setUp(calls.clear);
    tearDown(() => messenger.setMockMethodCallHandler(videoChannel, null));

    test('the bitrate is 14 Mbps at 1080p and grows with the pixels', () {
      expect(Mp4Sink.bitrateFor(1080, 1920), 14000000);
      expect(Mp4Sink.bitrateFor(2160, 3840), 56000000);
    });

    testWidgets('frames go to the runner as RGBA with their repeats', (
      tester,
    ) async {
      messenger.setMockMethodCallHandler(videoChannel, (call) async {
        calls.add(call);
        return null;
      });
      final recording = take(2);
      // Each picture as it starts, so a take of one never says 0 of 1.
      final progress = <String>[];
      await tester.runAsync(() async {
        final sink = await Mp4Sink.start('C:/clip.mp4', 4, 2);
        await renderRecording(
          recording,
          sink,
          onProgress: (count) => progress.add('$count, ${calls.length}'),
          onFinishing: () => progress.add('finishing, ${calls.length}'),
        );
      });
      expect(progress, ['1, 1', '2, 2', 'finishing, 3']);
      expect(calls.map((call) => call.method), [
        'start',
        'add',
        'add',
        'finish',
      ]);
      expect(calls.first.arguments, {
        'path': 'C:/clip.mp4',
        'width': 4,
        'height': 2,
        'fps': 30,
        'bitrate': Mp4Sink.bitrateFor(4, 2),
      });
      final first = calls[1].arguments as Map;
      expect(first['repeats'], 2);
      expect((first['rgba'] as Uint8List).sublist(0, 4), [255, 0, 0, 255]);
      expect((first['rgba'] as Uint8List).length, 4 * 2 * 4);
      expect((calls[2].arguments as Map)['repeats'], 2 + 30);
      recording.dispose();
    });

    testWidgets('a failed frame cancels the video', (tester) async {
      messenger.setMockMethodCallHandler(videoChannel, (call) async {
        calls.add(call);
        if (call.method == 'add') {
          throw PlatformException(code: 'video', message: 'Disk full.');
        }
        return null;
      });
      final recording = take(2);
      Object? error;
      await tester.runAsync(() async {
        final sink = await Mp4Sink.start('C:/clip.mp4', 4, 2);
        try {
          await renderRecording(recording, sink, onProgress: (_) {});
        } on PlatformException catch (caught) {
          error = caught;
        }
      });
      expect(error, isA<PlatformException>());
      expect(calls.map((call) => call.method), ['start', 'add', 'cancel']);
      recording.dispose();
    });
  });
}

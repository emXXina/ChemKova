// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui' as ui;

import 'package:chemkova/main.dart';
import 'package:chemkova/src/ui/recording/mp4_sink.dart';
import 'package:chemkova/src/ui/recording/recorder.dart';
import 'package:chemkova/src/ui/recording/recording_scope.dart';
import 'package:chemkova/src/ui/recording/window_capture.dart';
import 'package:chemkova/src/ui/window_title.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show Align, Alignment, Icons, MaterialApp, Scaffold, Text;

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

  testWidgets('Esc cancels the countdown and stops the recording', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();

    await tester.tap(record);
    await tester.pump();
    expect(shown(tester), '3');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(countdown, findsNothing);
    expect(record, findsOneWidget);

    await tester.tap(record);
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

    await tester.tap(record);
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
    await tester.tap(record);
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
    await tester.tap(record);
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

  testWidgets('Settings → Recording Resolution sets the video\'s size', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recording Resolution'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2160p (4K)'));
    await tester.pumpAndSettle();

    final controller = RecordingScope.maybeOf(
      tester.element(find.byType(WindowCapture)),
    )!;
    await tester.tap(record);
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

    testWidgets('the window takes the area\'s shape when it\'s chosen and '
        'keeps it after recording', (tester) async {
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
      Future<void> chooseArea(String name) async {
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Recording Area'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
      }

      List<Object?> windowCalls() => [
        for (final call in calls)
          if (call.method != 'setTitle') (call.method, call.arguments),
      ];

      await tester.pumpWidget(const ChemKovaApp());
      await tester.pump();
      await chooseArea('Short (9:16)');
      expect(windowCalls(), [('fitRecordingArea', 9 / 16)]);

      // Again for the countdown, in case the window was resized meanwhile.
      await tester.tap(record);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(windowCalls(), [
        ('fitRecordingArea', 9 / 16),
        ('fitRecordingArea', 9 / 16),
      ]);

      await chooseArea('Window as It Is');
      expect(windowCalls().last, ('restoreRecordingArea', null));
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
      await tester.tap(record);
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
      await tester.runAsync(() async {
        final sink = await Mp4Sink.start('C:/clip.mp4', 4, 2);
        await renderRecording(recording, sink, onProgress: (_) {});
      });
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

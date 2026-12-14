// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chemkova/src/ui/recording/recorded_pointer.dart';
import 'package:chemkova/src/ui/recording/recorder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps each frame's pixels, as RGBA.
class _Pixels implements FrameSink {
  final frames = <(Uint8List, int)>[];

  @override
  Future<void> add(ui.Image image, int repeats) async {
    final data = await image.toByteData();
    frames.add((data!.buffer.asUint8List(), repeats));
  }

  @override
  Future<void> finish() async {}

  @override
  Future<void> cancel() async {}
}

void main() {
  test('system pointers map to the shapes videos draw', () {
    expect(RecordedCursor.ofKind('basic'), RecordedCursor.arrow);
    expect(RecordedCursor.ofKind('click'), RecordedCursor.hand);
    expect(RecordedCursor.ofKind('text'), RecordedCursor.text);
    expect(RecordedCursor.ofKind('move'), RecordedCursor.move);
    expect(RecordedCursor.ofKind('precise'), RecordedCursor.crosshair);
    expect(
      RecordedCursor.ofKind('resizeLeftRight'),
      RecordedCursor.resizeLeftRight,
    );
    expect(RecordedCursor.ofKind('resizeUpDown'), RecordedCursor.resizeUpDown);
    expect(RecordedCursor.ofKind('none'), isNull);
    expect(RecordedCursor.ofKind('somethingNew'), RecordedCursor.arrow);
  });

  testWidgets('the pointer\'s shape is what the widget below it asks for', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: SizedBox(key: Key('link'), width: 100, height: 100),
              ),
              SizedBox(width: 300, child: TextField()),
            ],
          ),
        ),
      ),
    );
    final view = tester.binding.renderViews.first;
    expect(
      cursorAt(view, tester.getCenter(find.byKey(const Key('link')))),
      RecordedCursor.hand,
    );
    expect(
      cursorAt(view, tester.getCenter(find.byType(TextField))),
      RecordedCursor.text,
    );
    expect(cursorAt(view, const Offset(700, 500)), RecordedCursor.arrow);
  });

  testWidgets('rendering draws the pointer at the video\'s scale', (
    tester,
  ) async {
    ui.Scene red() {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const Color(0xFFFF0000), BlendMode.src);
      return (ui.SceneBuilder()
            ..addPicture(Offset.zero, recorder.endRecording()))
          .build();
    }

    const width = 80;
    final take = Recording(
      frames: [
        RecordedFrame(0, red()),
        RecordedFrame(
          1,
          red(),
          const RecordedPointer(Offset(5, 5), RecordedCursor.arrow),
        ),
      ],
      width: width,
      height: 80,
      endTick: 2,
      scale: 2,
    );
    final sink = _Pixels();
    await tester.runAsync(
      () => renderRecording(take, sink, onProgress: (_) {}),
    );
    List<int> pixel(Uint8List rgba, int x, int y) {
      final at = (y * width + x) * 4;
      return rgba.sublist(at, at + 4);
    }

    // Inside the arrow, 2 and 8 of its units right of and below its tip at
    // (5, 5), each 1.5 logical pixels and so 3 of the video's.
    expect(pixel(sink.frames[0].$1, 16, 34), [255, 0, 0, 255]);
    expect(pixel(sink.frames[1].$1, 16, 34), [0x2A, 0x6B, 0x3F, 255]);
    // Beside it, still red.
    expect(pixel(sink.frames[1].$1, 70, 26), [255, 0, 0, 255]);
    take.dispose();
  });

  testWidgets('a Short holds its drawing, then fades the end card in over '
      'the lower third for 2 seconds', (tester) async {
    ui.Scene red() {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const Color(0xFFFF0000), BlendMode.src);
      return (ui.SceneBuilder()
            ..addPicture(Offset.zero, recorder.endRecording()))
          .build();
    }

    Recording take({required bool endCard}) => Recording(
      frames: [RecordedFrame(0, red())],
      width: 90,
      height: 160,
      endTick: 1,
      endCard: endCard,
    );
    final short = take(endCard: true);
    final sink = _Pixels();
    await tester.runAsync(
      () => renderRecording(short, sink, onProgress: (_) {}),
    );
    // The drawing held 1 s on its own, 12 frames fading the card in, and
    // the rest of the 2 s with it.
    expect(sink.frames.map((frame) => frame.$2), [
      1 + 30,
      for (var i = 0; i < 12; i++) 1,
      60 - 12,
    ]);
    List<int> pixel(Uint8List rgba, int x, int y) {
      final at = (y * 90 + x) * 4;
      return rgba.sublist(at, at + 4);
    }

    final card = sink.frames.last.$1;
    // The drawing clear above the band and below it, white beside the
    // icon in it, and half faded partway in.
    expect(pixel(card, 45, 20), [255, 0, 0, 255]);
    expect(pixel(card, 45, 60), [255, 0, 0, 255]);
    expect(pixel(card, 45, 158), [255, 0, 0, 255]);
    expect(pixel(card, 3, 95), [255, 255, 255, 255]);
    final fading = pixel(sink.frames[6].$1, 3, 95);
    expect(fading[1], inInclusiveRange(60, 200));
    short.dispose();

    final other = take(endCard: false);
    final plain = _Pixels();
    await tester.runAsync(
      () => renderRecording(other, plain, onProgress: (_) {}),
    );
    expect(plain.frames, hasLength(1));
    other.dispose();
  });

  testWidgets('a take ends fading into its clean picture, without the '
      'pointer', (tester) async {
    ui.Scene filled(Color colour) {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(colour, BlendMode.src);
      return (ui.SceneBuilder()
            ..addPicture(Offset.zero, recorder.endRecording()))
          .build();
    }

    const width = 80;
    final take = Recording(
      frames: [
        RecordedFrame(
          0,
          filled(const Color(0xFFFF0000)),
          const RecordedPointer(Offset(5, 5), RecordedCursor.arrow),
        ),
      ],
      width: width,
      height: 80,
      endTick: 1,
      scale: 2,
      clean: filled(const Color(0xFF0000FF)),
    );
    final sink = _Pixels();
    await tester.runAsync(
      () => renderRecording(take, sink, onProgress: (_) {}),
    );
    // The last frame only starting 9 frames of fading, and the clean
    // picture for the rest of its time and the second it's held.
    expect(sink.frames.map((frame) => frame.$2), [
      for (var i = 0; i < 9; i++) 1,
      1 + 30 - 9,
    ]);
    List<int> pixel(Uint8List rgba, int x, int y) {
      final at = (y * width + x) * 4;
      return rgba.sublist(at, at + 4);
    }

    // The pointer still nearly whole as the fade starts.
    expect(pixel(sink.frames.first.$1, 16, 34)[1], greaterThan(90));
    final halfway = pixel(sink.frames[4].$1, 70, 26);
    expect(halfway[0], inInclusiveRange(60, 200));
    expect(halfway[2], inInclusiveRange(60, 200));
    // The pointer gone with the rest.
    expect(pixel(sink.frames.last.$1, 16, 34), [0, 0, 255, 255]);
    take.dispose();
  });
}

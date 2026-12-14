// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chemkova/src/ui/recording/ffmpeg_sink.dart';
import 'package:chemkova/src/ui/recording/mp4_sink.dart';
import 'package:chemkova/src/ui/recording/save_recording.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show Builder, MaterialApp, Text, TextButton;

/// Stands in for ffmpeg: keeps what it's sent, says [error], and exits
/// with [code] once its input closes, or at once with [exitsAtOnce].
class _FakeFfmpeg implements Process {
  _FakeFfmpeg({this.error = '', this.code = 0}) : output = '' {
    stdin = IOSink(_Collector(received, () => _exit.complete(code)));
  }

  _FakeFfmpeg.exitsAtOnce({required this.output, this.code = 0}) : error = '' {
    stdin = IOSink(_Collector(received, () {}));
    _exit.complete(code);
  }

  final String output;
  final String error;
  final int code;
  final received = BytesBuilder();
  final _exit = Completer<int>();
  var killed = false;

  @override
  late final IOSink stdin;

  @override
  Stream<List<int>> get stdout => Stream.value(utf8.encode(output));

  @override
  Stream<List<int>> get stderr => Stream.value(utf8.encode(error));

  @override
  Future<int> get exitCode => _exit.future;

  @override
  int get pid => 1;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    if (!_exit.isCompleted) _exit.complete(-15);
    return true;
  }
}

class _Collector implements StreamConsumer<List<int>> {
  _Collector(this.into, this.onClose);

  final BytesBuilder into;
  final void Function() onClose;

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.forEach(into.add);

  @override
  Future<void> close() async => onClose();
}

/// A picture [width] by [height] pixels of one [colour].
ui.Image _image(int width, int height, ui.Color colour) {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(colour, ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(width, height);
  picture.dispose();
  return image;
}

void main() {
  const listing = '''
Encoders:
 V..... = Video
 ------
 V....D libopenh264          OpenH264 H.264 / AVC / MPEG-4 AVC (codec h264)
 V....D libx264              libx264 H.264 / AVC / MPEG-4 AVC (codec h264)
 A....D aac                  AAC (Advanced Audio Coding)
''';

  test('x264 is chosen first, then OpenH264, and nothing else', () {
    expect(FfmpegSink.encoderIn(listing), 'libx264');
    expect(
      FfmpegSink.encoderIn(listing.replaceAll('libx264', 'libx265')),
      'libopenh264',
    );
    expect(FfmpegSink.encoderIn(' V....D mpeg4   MPEG-4 part 2\n'), isNull);
  });

  test('the installed ffmpeg is asked for its encoders', () async {
    final calls = <List<String>>[];
    expect(
      await FfmpegSink.findEncoder(
        start: (executable, arguments) async {
          calls.add([executable, ...arguments]);
          return _FakeFfmpeg.exitsAtOnce(output: listing);
        },
      ),
      'libx264',
    );
    expect(calls, [
      ['ffmpeg', '-hide_banner', '-encoders'],
    ]);
  });

  test('without ffmpeg there\'s no encoder, so PNGs are saved', () async {
    expect(
      await FfmpegSink.findEncoder(
        start: (executable, arguments) =>
            throw const ProcessException('ffmpeg', [], 'No such file'),
      ),
      isNull,
    );
    expect(
      await FfmpegSink.findEncoder(
        start: (executable, arguments) async =>
            _FakeFfmpeg.exitsAtOnce(output: listing, code: 1),
      ),
      isNull,
    );
  });

  test('ffmpeg gets raw RGBA in and writes H.264 as on Windows', () {
    final arguments = FfmpegSink.argumentsFor(
      'libx264',
      '/home/me/clip.mp4',
      1080,
      1920,
    );
    String after(String option) => arguments[arguments.indexOf(option) + 1];
    expect(after('-f'), 'rawvideo');
    expect(after('-pix_fmt'), 'rgba');
    expect(after('-video_size'), '1080x1920');
    expect(after('-framerate'), '30');
    expect(after('-i'), 'pipe:0');
    expect(after('-c:v'), 'libx264');
    expect(after('-profile:v'), 'high');
    expect(after('-b:v'), '${Mp4Sink.bitrateFor(1080, 1920)}');
    expect(after('-g'), '60');
    expect(after('-colorspace'), 'bt709');
    // ffmpeg 8 marks primaries and transfer only from the frames.
    expect(after('-vf'), contains('color_primaries=bt709:color_trc=bt709'));
    expect(after('-color_range'), 'tv');
    expect(arguments.last, '/home/me/clip.mp4');

    final openh264 = FfmpegSink.argumentsFor('libopenh264', 'a.mp4', 4, 2);
    expect(openh264, isNot(contains('-preset')));
    expect(openh264[openh264.indexOf('-c:v') + 1], 'libopenh264');
  });

  testWidgets('each frame goes to ffmpeg as often as it repeats', (
    tester,
  ) async {
    // Made in real time, as its input's futures would otherwise wait for
    // the test's fake clock.
    final ffmpeg = await tester.runAsync(() async {
      final ffmpeg = _FakeFfmpeg();
      final sink = await FfmpegSink.start(
        'libx264',
        'clip.mp4',
        2,
        1,
        start: (executable, arguments) async => ffmpeg,
      );
      final red = _image(2, 1, const ui.Color(0xFFFF0000));
      final blue = _image(2, 1, const ui.Color(0xFF0000FF));
      await sink.add(red, 2);
      await sink.add(blue, 1);
      red.dispose();
      blue.dispose();
      await sink.finish();
      return ffmpeg;
    });
    expect(ffmpeg!.received.takeBytes(), [
      for (var i = 0; i < 4; i++) ...[255, 0, 0, 255],
      for (var i = 0; i < 2; i++) ...[0, 0, 255, 255],
    ]);
  });

  testWidgets('ffmpeg failing says why', (tester) async {
    Object? error;
    await tester.runAsync(() async {
      final sink = await FfmpegSink.start(
        'libx264',
        'clip.mp4',
        2,
        1,
        start: (executable, arguments) async => _FakeFfmpeg(
          error: 'Something first\nclip.mp4: Permission denied\n',
          code: 1,
        ),
      );
      try {
        await sink.finish();
      } on FileSystemException catch (caught) {
        error = caught;
      }
    });
    expect(
      (error! as FileSystemException).message,
      'ffmpeg: clip.mp4: Permission denied',
    );
  });

  group('without ffmpeg', () {
    Future<List<(bool, String?)>> open(
      WidgetTester tester,
      Future<String?> Function() lookFor,
    ) async {
      final answers = <(bool, String?)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  answers.add(await ffmpegForRecording(context, find: lookFor)),
              child: const Text('Save'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      return answers;
    }

    testWidgets('a dialog says so, and Save as PNGs saves PNGs', (
      tester,
    ) async {
      final answers = await open(tester, () async => null);
      expect(find.text('Saving as MP4 needs ffmpeg'), findsOneWidget);
      expect(find.textContaining('sudo apt install ffmpeg'), findsOneWidget);
      await tester.tap(find.text('Save as PNGs'));
      await tester.pumpAndSettle();
      expect(answers, [(true, null)]);
    });

    testWidgets('Check Again finds ffmpeg installed meanwhile', (tester) async {
      var installed = false;
      var asked = 0;
      final answers = await open(tester, () async {
        asked++;
        return installed ? 'libx264' : null;
      });
      await tester.tap(find.text('Check Again'));
      await tester.pumpAndSettle();
      expect(asked, 2);
      expect(find.text('Saving as MP4 needs ffmpeg'), findsOneWidget);

      installed = true;
      await tester.tap(find.text('Check Again'));
      await tester.pumpAndSettle();
      expect(answers, [(true, 'libx264')]);
      expect(find.text('Saving as MP4 needs ffmpeg'), findsNothing);
    });

    testWidgets('closing it asks before discarding the take', (tester) async {
      final answers = await open(tester, () async => null);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Discard this recording?'), findsOneWidget);
      await tester.tap(find.text('Choose Where to Save'));
      await tester.pumpAndSettle();
      expect(find.text('Saving as MP4 needs ffmpeg'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(answers, [(false, null)]);
    });
  });

  testWidgets('cancelling stops ffmpeg and deletes the half-written file', (
    tester,
  ) async {
    final folder = await tester.runAsync(
      () => Directory.systemTemp.createTemp('chemkova-ffmpeg'),
    );
    addTearDown(() => folder!.deleteSync(recursive: true));
    final file = File('${folder!.path}${Platform.pathSeparator}clip.mp4');
    final ffmpeg = await tester.runAsync(() async {
      final ffmpeg = _FakeFfmpeg();
      await file.writeAsBytes([0, 0, 0]);
      final sink = await FfmpegSink.start(
        'libx264',
        file.path,
        2,
        1,
        start: (executable, arguments) async => ffmpeg,
      );
      await sink.cancel();
      return ffmpeg;
    });
    expect(ffmpeg!.killed, isTrue);
    expect(file.existsSync(), isFalse);
  });
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'window_capture.dart';

enum RecordingPhase { idle, countdown, recording, stopped }

/// What the window showed from [tick] on, counted in frames of the video.
final class RecordedFrame {
  RecordedFrame(this.tick, this.scene);

  final int tick;
  final ui.Scene scene;
}

/// A finished take: the window's scenes, still to be rendered into
/// pictures [width] by [height] pixels.
final class Recording {
  Recording({
    required this.frames,
    required this.width,
    required this.height,
    required this.endTick,
  });

  final List<RecordedFrame> frames;
  final int width;
  final int height;

  /// When the take was stopped.
  final int endTick;

  /// How many frames of the video [frames] at [index] shows: until the
  /// next, but a pause no longer than [RecordingController.longestPause],
  /// and the last a moment longer, so the video doesn't end abruptly.
  int repeatsOf(int index) {
    const fps = RecordingController.fps;
    final last = index == frames.length - 1;
    final until = last ? endTick : frames[index + 1].tick;
    final longest =
        RecordingController.longestPause.inMilliseconds * fps ~/ 1000;
    final shown = (until - frames[index].tick).clamp(1, longest);
    if (!last) return shown;
    return shown + RecordingController.heldAtEnd.inMilliseconds * fps ~/ 1000;
  }

  void dispose() {
    for (final frame in frames) {
      frame.scene.dispose();
    }
    frames.clear();
  }
}

/// Records what the window shows. While recording it only keeps each
/// frame's scene, its drawing instructions, which costs next to nothing;
/// the pictures are rendered after stopping (`renderRecording`), as reading
/// them back from the graphics card as they're drawn took 60 ms each when
/// tried, and slowed the app to a third. So the video's size doesn't depend
/// on the screen's.
class RecordingController extends ChangeNotifier {
  static const fps = 30;
  static const countdownSeconds = 3;

  /// The video's shorter side, in pixels.
  static const shorterSide = 1080;
  static const longestPause = Duration(milliseconds: 1500);
  static const heldAtEnd = Duration(seconds: 1);

  /// Where in the window the editor's menu bar keeps room for the record
  /// button, which is drawn above the window's boundary, so recordings
  /// don't show it.
  final slot = ValueNotifier<ui.Rect?>(null);

  RecordingPhase get phase => _phase;
  var _phase = RecordingPhase.idle;

  /// Seconds until recording starts, during the countdown.
  int get countdown => _countdown;
  var _countdown = 0;

  Duration get elapsed => _watch.elapsed;
  final _watch = Stopwatch();

  /// The take just stopped, until it's saved or discarded.
  Recording? get take => _take;
  Recording? _take;

  Timer? _timer;
  var _frames = <RecordedFrame>[];
  RenderWindowCapture? _boundary;
  var _ratio = 1.0;
  var _width = 0;
  var _height = 0;

  /// Raised for each recording, so a frame callback left from an earlier
  /// one stops.
  var _generation = 0;

  /// Counting down or recording.
  bool get isUnderWay =>
      _phase == RecordingPhase.countdown || _phase == RecordingPhase.recording;

  /// Starts the countdown, cancels it, or stops the recording.
  void toggle() {
    switch (_phase) {
      case RecordingPhase.idle:
        _startCountdown();
      case RecordingPhase.countdown:
        _timer?.cancel();
        _phase = RecordingPhase.idle;
        notifyListeners();
      case RecordingPhase.recording:
        stop();
      case RecordingPhase.stopped:
        break;
    }
  }

  void _startCountdown() {
    _phase = RecordingPhase.countdown;
    _countdown = countdownSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _countdown--;
      if (_countdown > 0) {
        notifyListeners();
        return;
      }
      timer.cancel();
      _begin();
    });
    notifyListeners();
  }

  static int _even(double length) => (length / 2).round() * 2;

  void _begin() {
    final boundary = WindowCapture.boundary;
    if (boundary == null || boundary.size.isEmpty) {
      _phase = RecordingPhase.idle;
      notifyListeners();
      return;
    }
    final size = boundary.size;
    _boundary = boundary;
    _ratio = shorterSide / math.min(size.width, size.height);
    // Even, as H.264 needs.
    _width = _even(size.width * _ratio);
    _height = _even(size.height * _ratio);
    _frames = [];
    _phase = RecordingPhase.recording;
    _watch
      ..reset()
      ..start();
    final generation = ++_generation;
    void onFrame(Duration _) {
      if (generation != _generation || _phase != RecordingPhase.recording) {
        return;
      }
      _keepFrame();
      SchedulerBinding.instance.addPostFrameCallback(onFrame);
    }

    SchedulerBinding.instance.addPostFrameCallback(onFrame);
    // Shows the time on the stop button.
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => notifyListeners(),
    );
    notifyListeners();
  }

  void _keepFrame() {
    final boundary = _boundary;
    if (boundary == null || !boundary.attached) return;
    final tick = _watch.elapsedMicroseconds * fps ~/ 1000000;
    final scene = boundary.buildScene(_ratio);
    // The screen draws more often than the video shows.
    if (_frames.isNotEmpty && _frames.last.tick == tick) {
      _frames.removeLast().scene.dispose();
    }
    _frames.add(RecordedFrame(tick, scene));
  }

  void stop() {
    if (_phase != RecordingPhase.recording) return;
    _watch.stop();
    _timer?.cancel();
    _generation++;
    _take = Recording(
      frames: _frames,
      width: _width,
      height: _height,
      endTick: _watch.elapsedMicroseconds * fps ~/ 1000000,
    );
    _frames = [];
    _phase = RecordingPhase.stopped;
    notifyListeners();
  }

  /// Drops the stopped take, saved or not.
  void clear() {
    _take?.dispose();
    _take = null;
    if (_phase == RecordingPhase.stopped) {
      _phase = RecordingPhase.idle;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _generation++;
    for (final frame in _frames) {
      frame.scene.dispose();
    }
    _take?.dispose();
    slot.dispose();
    super.dispose();
  }
}

/// Takes a video's pictures in order, such as an encoder.
abstract interface class FrameSink {
  /// [image] shown for [repeats] frames of the video.
  Future<void> add(ui.Image image, int repeats);

  Future<void> finish();

  /// Stops after a failure, dropping what can't be used.
  Future<void> cancel();
}

/// Renders [take]'s scenes into pictures for [sink], one after the other,
/// so only one picture is held at a time.
Future<void> renderRecording(
  Recording take,
  FrameSink sink, {
  required ValueChanged<int> onProgress,
}) async {
  try {
    for (final (index, frame) in take.frames.indexed) {
      final image = frame.scene.toImageSync(take.width, take.height);
      try {
        await sink.add(image, take.repeatsOf(index));
      } finally {
        image.dispose();
      }
      onProgress(index + 1);
    }
  } catch (_) {
    await sink.cancel().catchError((_) {});
    rethrow;
  }
  await sink.finish();
}

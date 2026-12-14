// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderObject, RenderView;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Widget, WidgetsBinding;

import '../window_title.dart' show windowChannel;
import 'end_card.dart';
import 'recorded_pointer.dart';
import 'window_capture.dart';

enum RecordingPhase { idle, countdown, recording, stopped }

/// What the window showed from [tick] on, counted in frames of the video.
final class RecordedFrame {
  RecordedFrame(this.tick, this.scene, [this.pointer]);

  final int tick;
  final ui.Scene scene;

  /// The mouse pointer, drawn in when rendering, or null while it's
  /// outside the window or hidden.
  final RecordedPointer? pointer;
}

/// A finished take: the window's scenes, still to be rendered into
/// pictures [width] by [height] pixels.
final class Recording {
  Recording({
    required this.frames,
    required this.width,
    required this.height,
    required this.endTick,
    this.scale = 1,
    this.endCard = false,
    this.clean,
  });

  /// Whether the video ends on the end card, as Shorts do.
  final bool endCard;

  /// What the window showed when the take was stopped, without the pointer
  /// and presentation mode's halo and key caps, which the last frame fades
  /// into, so the video ends on the drawing alone; null to hold the last
  /// frame as it is.
  final ui.Scene? clean;

  final List<RecordedFrame> frames;
  final int width;
  final int height;

  /// How large the pointer is drawn, in the video's pixels per logical
  /// pixel of the window: the window's own scale, or for a frame on the
  /// canvas, whose scale follows the zoom, as for a window 1080 pixels high.
  final double scale;

  /// When the take was stopped.
  final int endTick;

  /// How many frames of the video [frames] at [index] shows: until the
  /// next, but a pause no longer than [RecordingController.longestPause],
  /// and the last a moment longer, so the video doesn't end abruptly, unless
  /// the [clean] ending holds that moment instead.
  int repeatsOf(int index) {
    const fps = RecordingController.fps;
    final last = index == frames.length - 1;
    final until = last ? endTick : frames[index + 1].tick;
    final longest =
        RecordingController.longestPause.inMilliseconds * fps ~/ 1000;
    final shown = (until - frames[index].tick).clamp(1, longest);
    return last && clean == null ? shown + heldFrames : shown;
  }

  /// How many frames the finished drawing is held after the take, before
  /// the end card where there's one, which keeps it in view above its band.
  int get heldFrames =>
      RecordingController.heldAtEnd.inMilliseconds *
      RecordingController.fps ~/
      1000;

  /// Drops what the window showed from [tick] on, and ends there.
  Recording cutAt(int tick) {
    final kept = <RecordedFrame>[];
    for (final frame in frames) {
      if (frame.tick < tick) {
        kept.add(frame);
      } else {
        frame.scene.dispose();
      }
    }
    frames.clear();
    return Recording(
      frames: kept,
      width: width,
      height: height,
      endTick: math.min(tick, endTick),
      scale: scale,
      endCard: endCard,
      clean: clean,
    );
  }

  void dispose() {
    for (final frame in frames) {
      frame.scene.dispose();
    }
    frames.clear();
    clean?.dispose();
  }
}

int _even(double length) => (length / 2).round() * 2;

/// A video's width and height in pixels, even, as H.264 needs, with its
/// pixels per logical pixel of a window [window] large: [shorterSide] on
/// the shorter side, and [aspect]'s shape exactly, such as 1080 × 1920 for
/// a Short, when the window has nearly that shape, as after the runner
/// fitted it to it. A window a pixel or so off fills the video, cut by as
/// little. Otherwise, as where the runner can't fit it, the window's own.
(int, int, double) videoSize(ui.Size window, int shorterSide, double? aspect) {
  final own = window.width / window.height;
  if (aspect == null || (own / aspect - 1).abs() > 0.02) {
    final ratio = shorterSide / math.min(window.width, window.height);
    return (_even(window.width * ratio), _even(window.height * ratio), ratio);
  }
  final (width, height) = aspect < 1
      ? (shorterSide, _even(shorterSide / aspect))
      : (_even(shorterSide * aspect), shorterSide);
  final ratio = math.max(width / window.width, height / window.height);
  return (width, height, ratio);
}

/// Where a recorded region is in the window, in logical pixels: its [area];
/// the part of the window it may show, such as the canvas, so panels and
/// bars the frame reaches under stay out of the video; and [hidden], a part
/// of that it leaves out, such as the view controls laid over the canvas.
typedef RegionPlace = ({ui.Rect area, ui.Rect shown, ui.Rect? hidden});

/// A part of the window recorded alone, such as a frame on the canvas.
final class RecordedRegion {
  const RecordedRegion(this.place, {this.drawing});

  /// Where it is now, or null while it isn't shown; asked for each frame,
  /// as the view can move.
  final RegionPlace? Function() place;

  /// What the video shows where the window isn't, outside `shown` and in
  /// `hidden`: the drawing as the canvas paints it, beyond its edges, in
  /// window coordinates. Otherwise white.
  final ui.Picture? Function()? drawing;
}

/// When the input that stopped a take at [stopTick] began, given when the
/// keys and buttons that may belong to it went down: going back from
/// [stopTick], each one pressed at most [gap] ticks before the next belongs
/// to it, as Ctrl and Shift before the R of Ctrl+Shift+R. A modifier held
/// longer, such as Shift during a drag, was held for something the video
/// shows.
int chordStart(Iterable<int> downTicks, int stopTick, int gap) {
  var start = stopTick;
  for (final down in downTicks.toList()..sort((a, b) => b.compareTo(a))) {
    if (start - down > gap) break;
    start = math.min(start, down);
  }
  return start;
}

/// Records what the window shows. While recording it only keeps each
/// frame's scene, its drawing instructions, which costs next to nothing;
/// the pictures are rendered after stopping (`renderRecording`), as reading
/// them back from the graphics card as they're drawn took 60 ms each when
/// tried, and slowed the app to a third. So the video's size doesn't depend
/// on the screen's.
class RecordingController extends ChangeNotifier {
  /// Follows the mouse from the start, so a take begins with the pointer
  /// where it is, not only once it moves.
  RecordingController() {
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  static const fps = 30;
  static const countdownSeconds = 3;

  /// Short enough to stop and think during a take without the video
  /// standing still for it.
  static const longestPause = Duration(milliseconds: 700);
  static const heldAtEnd = Duration(seconds: 1);

  /// The longest wait between keys of one shortcut, and between pressing
  /// the stop button and letting go, for [stop]'s cut.
  static const chordGap = Duration(seconds: 1);

  /// Where in the window the editor's menu bar keeps room for the record
  /// button, which is drawn above the window's boundary, so recordings
  /// don't show it.
  final slot = ValueNotifier<ui.Rect?>(null);

  /// The next video's shorter side, in pixels, as Settings → Recording
  /// Resolution chooses; the editor keeps it up to date.
  var shorterSide = 1080;

  /// The shape the window takes while recording, width divided by height,
  /// as Settings → Recording Area chooses, or null for the window as it is;
  /// the editor keeps it up to date.
  double? aspect;

  /// Whether Shorts end on the end card, as Settings → End Card on Shorts
  /// chooses; the editor keeps it up to date. Only a video with a Short's
  /// shape does.
  var endCardOnShorts = true;

  /// The part of the window the next take shows alone, as Settings →
  /// Recording Area chooses: asked when the countdown starts, and null, or
  /// giving null, for the whole window; the editor keeps it up to date.
  RecordedRegion? Function()? chooseRegion;

  /// Asked just before a take's clean picture, to leave out what only marks
  /// where the pointer is, such as the canvas's highlight of the atom under
  /// it; gives back how to show it again, or null if there was nothing.
  /// The editor keeps it up to date.
  VoidCallback? Function()? tidyForEnding;

  /// The part of the window shown alone, from the countdown to the end of
  /// the take, or null while the whole window is.
  RecordedRegion? get region => _region;
  RecordedRegion? _region;

  /// Where the region was in the boundary when last asked, kept while it
  /// isn't shown, as when its frame was deleted.
  RegionPlace? _regionRect;

  /// What's drawn over the record button, clipped to it, as the button lies
  /// above everything recorded and would hide what's drawn there: presentation
  /// mode's halo, which the editor puts here while presenting. Videos show
  /// the halo already, over the slot.
  final overButton = ValueNotifier<Widget?>(null);
  var _endCard = false;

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

  /// When each modifier held went down, in ticks, while recording.
  final _modifiersDown = <LogicalKeyboardKey, int>{};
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
        _region = null;
        _phase = RecordingPhase.idle;
        notifyListeners();
      case RecordingPhase.recording:
        stop();
      case RecordingPhase.stopped:
        break;
    }
  }

  /// Gives the window the shape of [aspect], as soon as it's chosen, and
  /// again when the countdown starts, in case the window was resized or
  /// maximized meanwhile; it keeps the shape after recording. With no
  /// aspect, it gets back the place it had before it was first given one.
  /// The runners that can't, such as macOS for now, keep it as it is.
  Future<void> fitWindow() async {
    final aspect = this.aspect;
    try {
      if (aspect == null) {
        await windowChannel.invokeMethod<void>('restoreRecordingArea');
      } else {
        await windowChannel.invokeMethod<void>('fitRecordingArea', aspect);
      }
    } on MissingPluginException {
      // Recordings keep the window's own shape there.
    }
  }

  void _startCountdown() {
    _phase = RecordingPhase.countdown;
    _countdown = countdownSeconds;
    // Asked now, so the red border shows what will be recorded.
    _region = chooseRegion?.call();
    if (aspect != null) fitWindow();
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

  void _begin() {
    final boundary = WindowCapture.boundary;
    if (boundary == null || boundary.size.isEmpty) {
      _region = null;
      _phase = RecordingPhase.idle;
      notifyListeners();
      return;
    }
    _boundary = boundary;
    final region = _region;
    final regionRect = region == null ? null : _localRect(boundary, region);
    if (region != null && regionRect != null) {
      _region = region;
      _regionRect = regionRect;
      // The frame's own shape, at the zoom of the moment, which [_keepFrame]
      // follows.
      final (width, height, _) = videoSize(
        regionRect.area.size,
        shorterSide,
        null,
      );
      _width = width;
      _height = height;
      _ratio = shorterSide / 1080;
    } else {
      _region = null;
      _regionRect = null;
      final (width, height, ratio) = videoSize(
        boundary.size,
        shorterSide,
        aspect,
      );
      _width = width;
      _height = height;
      _ratio = ratio;
    }
    _endCard = endCardOnShorts && _width * 16 == _height * 9;
    _frames = [];
    _modifiersDown.clear();
    _lastDown = null;
    HardwareKeyboard.instance.addHandler(_onKey);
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

  int get _tick => _watch.elapsedMicroseconds * fps ~/ 1000000;

  /// How many dialogs [pauseFor] waits for now.
  var _pauses = 0;

  /// Whether the take waits for a dialog the window's picture doesn't show.
  bool get isPaused => _pauses > 0;

  /// Leaves out of the take the time [dialog] is open, such as a native
  /// file dialog, which is a window of its own: the video would show the
  /// drawing standing still behind it, so it goes straight on to what was
  /// chosen. The frame drawn first is kept, as a menu closing.
  Future<T> pauseFor<T>(Future<T> Function() dialog) async {
    if (_phase != RecordingPhase.recording) return dialog();
    await SchedulerBinding.instance.endOfFrame;
    if (_phase != RecordingPhase.recording) return dialog();
    final generation = _generation;
    _pauses++;
    _watch.stop();
    try {
      return await dialog();
    } finally {
      _pauses--;
      if (_pauses == 0 &&
          generation == _generation &&
          _phase == RecordingPhase.recording) {
        _watch.start();
        // So the video goes on at once with what the dialog left.
        _keptChanges = -1;
        SchedulerBinding.instance.scheduleFrame();
      }
    }
  }

  static final _modifierKeys = {
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
  };

  /// When the last key or mouse button went down while recording: what
  /// stopped the take, when [stop] comes soon after, as the stop button
  /// does on letting go.
  int? _lastDown;

  bool _onKey(KeyEvent event) {
    final key = event.logicalKey;
    switch (event) {
      case KeyDownEvent():
        _lastDown = _tick;
        if (_modifierKeys.contains(key)) _modifiersDown[key] = _tick;
      case KeyUpEvent():
        _modifiersDown.remove(key);
      case KeyRepeatEvent():
        break;
    }
    return false;
  }

  /// Where the mouse is in the window, in logical pixels, or null outside.
  ui.Offset? _mouse;

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent && _phase == RecordingPhase.recording) {
      _lastDown = _tick;
    }
    if (event.kind != PointerDeviceKind.mouse) return;
    final mouse = switch (event) {
      PointerRemovedEvent() => null,
      PointerHoverEvent() ||
      PointerMoveEvent() ||
      PointerDownEvent() ||
      PointerUpEvent() ||
      PointerAddedEvent() => event.position,
      _ => _mouse,
    };
    if (mouse == _mouse) return;
    _mouse = mouse;
    // Nothing else may change, so nothing would be drawn, but the video
    // shows the pointer move.
    if (_phase == RecordingPhase.recording) {
      SchedulerBinding.instance.scheduleFrame();
    }
  }

  static RegionPlace? _localRect(
    RenderWindowCapture boundary,
    RecordedRegion region,
  ) {
    final place = region.place();
    if (place == null) return null;
    final (:area, :shown, :hidden) = place;
    if (area.isEmpty || !area.isFinite) return null;
    ui.Rect local(ui.Rect rect) =>
        boundary.globalToLocal(rect.topLeft) & rect.size;
    return (
      area: local(area),
      shown: local(shown),
      hidden: hidden == null ? null : local(hidden),
    );
  }

  /// The pointer in the video, which shows [area] of the boundary at
  /// [ratio] of its pixels per logical pixel, or null outside [area], or
  /// where the window isn't shown in it, outside [place]'s `shown` or in
  /// its `hidden`.
  RecordedPointer? _pointerIn(
    RenderWindowCapture boundary,
    ui.Rect area,
    double ratio, [
    RegionPlace? place,
  ]) {
    final mouse = _mouse;
    if (mouse == null) return null;
    final local = boundary.globalToLocal(mouse);
    if (!area.contains(local) ||
        !(place?.shown.contains(local) ?? true) ||
        (place?.hidden?.contains(local) ?? false)) {
      return null;
    }
    RenderObject root = boundary;
    for (var parent = root.parent; parent != null; parent = parent.parent) {
      root = parent;
    }
    if (root is! RenderView) return null;
    final cursor = cursorAt(root, mouse);
    if (cursor == null) return null;
    return RecordedPointer((local - area.topLeft) * (ratio / _ratio), cursor);
  }

  /// What the last frame kept showed, to keep only frames that differ.
  var _keptChanges = -1;
  RecordedPointer? _keptPointer;
  RegionPlace? _keptRegion;

  void _keepFrame() {
    final boundary = _boundary;
    if (boundary == null || !boundary.attached || isPaused) return;
    final region = _region;
    if (region != null) {
      _regionRect = _localRect(boundary, region) ?? _regionRect;
    }
    final regionRect = _regionRect;
    final (area, ratio) = _areaOf(boundary, regionRect);
    final changes = boundary.changes;
    final pointer = _pointerIn(boundary, area, ratio, regionRect);
    // Frames that change nothing, such as the stop button's clock ticking,
    // would cut every pause into pieces shorter than [longestPause].
    if (_frames.isNotEmpty &&
        changes == _keptChanges &&
        pointer == _keptPointer &&
        regionRect == _keptRegion) {
      return;
    }
    _keptChanges = changes;
    _keptPointer = pointer;
    _keptRegion = regionRect;
    final tick = _tick;
    final scene = _sceneOf(boundary, regionRect);
    // The screen draws more often than the video shows.
    if (_frames.isNotEmpty && _frames.last.tick == tick) {
      _frames.removeLast().scene.dispose();
    }
    _frames.add(RecordedFrame(tick, scene, pointer));
  }

  /// The part of the boundary the video shows, and the video's pixels per
  /// logical pixel there.
  (ui.Rect, double) _areaOf(
    RenderWindowCapture boundary,
    RegionPlace? regionRect,
  ) {
    final area = regionRect?.area ?? ui.Offset.zero & boundary.size;
    // A frame resized while recording fills the video, cut by as little.
    final ratio = regionRect == null
        ? _ratio
        : math.max(_width / area.width, _height / area.height);
    return (area, ratio);
  }

  /// What the video shows of the window now; [clean] leaves out
  /// presentation mode's halo and key caps.
  ui.Scene _sceneOf(
    RenderWindowCapture boundary,
    RegionPlace? regionRect, {
    bool clean = false,
  }) {
    final (area, ratio) = _areaOf(boundary, regionRect);
    // The drawing below, only where the window doesn't cover the frame, as
    // painting it takes a moment.
    final drawing =
        regionRect != null &&
            (regionRect.shown.expandToInclude(area) != regionRect.shown ||
                (regionRect.hidden?.overlaps(area) ?? false))
        ? _region?.drawing?.call()
        : null;
    return boundary.buildScene(
      ratio,
      area.topLeft,
      shown: regionRect?.shown,
      hidden: regionRect?.hidden,
      below: drawing,
      clean: clean,
    );
  }

  /// Ends the take before the input that stopped it began, however it was
  /// stopped, so the video doesn't close on what presentation mode shows of
  /// it, held through the end card: Ctrl + Shift key caps, Esc's, or the
  /// halo pressed on the stop button with its ripple cut short.
  void stop() {
    if (_phase != RecordingPhase.recording) return;
    _watch.stop();
    _timer?.cancel();
    _generation++;
    HardwareKeyboard.instance.removeHandler(_onKey);
    final endTick = _tick;
    final boundary = _boundary;
    // As the window shows it now, which differs from the last frame only by
    // what presentation mode shows of the input that stopped it, left out
    // with the rest of the halo and key caps, and what marks the pointer.
    ui.Scene? clean;
    if (_frames.isNotEmpty && boundary != null && boundary.attached) {
      final showAgain = tidyForEnding?.call();
      if (showAgain != null) _paintNow();
      clean = _sceneOf(boundary, _regionRect, clean: true);
      showAgain?.call();
    }
    var take = Recording(
      frames: _frames,
      width: _width,
      height: _height,
      endTick: endTick,
      scale: _ratio,
      endCard: _endCard,
      clean: clean,
    );
    final start = chordStart(
      [..._modifiersDown.values, ?_lastDown],
      endTick,
      chordGap.inMilliseconds * fps ~/ 1000,
    );
    if (start < endTick) take = take.cutAt(start);
    _lastDown = null;
    _region = null;
    _regionRect = null;
    _take = take;
    _frames = [];
    _modifiersDown.clear();
    _phase = RecordingPhase.stopped;
    notifyListeners();
  }

  /// Builds, lays out and paints what changed, as a frame does, without
  /// showing it, so the clean picture can be taken at once: a frame later,
  /// the dialog saving the take could already lie over the window.
  static void _paintNow() {
    final binding = WidgetsBinding.instance;
    if (binding.rootElement case final root?) {
      binding.buildOwner?.buildScope(root);
    }
    binding.rootPipelineOwner
      ..flushLayout()
      ..flushCompositingBits()
      ..flushPaint();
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
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    overButton.dispose();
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
/// so only one picture is held at a time. [onProgress] gets the number of
/// the picture being worked on, counted from 1, as each starts, rather
/// than of those done: a take of one picture held long, encoded all at
/// once, said "Frame 0 of 1" until it was saved. [onFinishing] comes
/// before the end card and the encoder finishing the file, which can take
/// a moment.
Future<void> renderRecording(
  Recording take,
  FrameSink sink, {
  required ValueChanged<int> onProgress,
  VoidCallback? onFinishing,
}) async {
  ui.Image? last;
  try {
    for (final (index, frame) in take.frames.indexed) {
      onProgress(index + 1);
      last?.dispose();
      last = _withPointer(
        frame.scene.toImageSync(take.width, take.height),
        frame.pointer,
        take.scale,
      );
      // With a clean ending, the last frame only starts its fade, and the
      // clean picture takes its time.
      if (index < take.frames.length - 1 || take.clean == null) {
        await sink.add(last, take.repeatsOf(index));
      }
    }
    onFinishing?.call();
    if (last != null) {
      if (take.clean case final clean?) {
        final cleanImage = clean.toImageSync(take.width, take.height);
        try {
          await _fadeToClean(
            sink,
            last,
            cleanImage,
            take.repeatsOf(take.frames.length - 1) + take.heldFrames,
          );
        } catch (_) {
          cleanImage.dispose();
          rethrow;
        }
        last.dispose();
        last = cleanImage;
      }
      if (take.endCard) await _addEndCard(sink, last);
    }
  } catch (_) {
    last?.dispose();
    await sink.cancel().catchError((_) {});
    rethrow;
  }
  last?.dispose();
  await sink.finish();
}

/// [last] fading into [clean] over [cleanFade], which then holds for the
/// rest of [held] frames: the time the last frame was shown and the hold
/// after it.
Future<void> _fadeToClean(
  FrameSink sink,
  ui.Image last,
  ui.Image clean,
  int held,
) async {
  final fading = math.min(
    cleanFade.inMilliseconds * RecordingController.fps ~/ 1000,
    held - 1,
  );
  for (var step = 1; step <= fading; step++) {
    final t = step / (fading + 1);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawImage(last, ui.Offset.zero, ui.Paint())
      ..drawImage(
        clean,
        ui.Offset.zero,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, t * t * (3 - 2 * t)),
      );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(clean.width, clean.height);
    picture.dispose();
    try {
      await sink.add(image, 1);
    } finally {
      image.dispose();
    }
  }
  await sink.add(clean, held - fading);
}

/// How long the pointer, the halo and the key caps take to fade out at the
/// end of a take.
const cleanFade = Duration(milliseconds: 300);

/// The end card over [last], the video's last picture, fading in a frame
/// at a time.
Future<void> _addEndCard(FrameSink sink, ui.Image last) async {
  const fps = RecordingController.fps;
  final fading = endCardFade.inMilliseconds * fps ~/ 1000;
  for (var step = 1; step <= fading; step++) {
    final t = step / (fading + 1);
    final card = endCardOver(last, opacity: t * t * (3 - 2 * t));
    try {
      await sink.add(card, 1);
    } finally {
      card.dispose();
    }
  }
  final card = endCardOver(last);
  try {
    await sink.add(card, endCardDuration.inMilliseconds * fps ~/ 1000 - fading);
  } finally {
    card.dispose();
  }
}

/// [image] with [pointer] drawn over it, as the system's pointer isn't in
/// the window's picture. Disposes [image] when it makes a new one.
ui.Image _withPointer(ui.Image image, RecordedPointer? pointer, double scale) {
  if (pointer == null) return image;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawImage(image, ui.Offset.zero, ui.Paint());
  paintRecordedPointer(canvas, pointer, scale);
  final picture = recorder.endRecording();
  final withPointer = picture.toImageSync(image.width, image.height);
  picture.dispose();
  image.dispose();
  return withPointer;
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../shortcut_keys.dart';
import 'recorder.dart';
import 'window_capture.dart';

/// Finds the countdown's number, for tests.
const recordingCountdownKey = _Countdown._numberKey;

/// Wraps what `MaterialApp.builder` gets: puts the window inside the
/// boundary recordings capture, and above it, where recordings don't see
/// them, the record button and the countdown.
class RecordingScope extends StatefulWidget {
  const RecordingScope({super.key, required this.child});

  final Widget child;

  /// The window's recorder, or null where there's no scope, as in tests of
  /// single widgets. Doesn't rebuild [context] when the recorder changes.
  static RecordingController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_RecordingInherited>()?.controller;

  @override
  State<RecordingScope> createState() => _RecordingScopeState();
}

class _RecordingScopeState extends State<RecordingScope> {
  final _controller = RecordingController();

  // An overlay of its own, as the button's tooltip needs one and the
  // navigator's lies inside the boundary.
  late final _entry = OverlayEntry(builder: _build);

  @override
  void didUpdateWidget(RecordingScope old) {
    super.didUpdateWidget(old);
    _entry.markNeedsBuild();
  }

  @override
  void dispose() {
    _entry
      ..remove()
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: WindowCapture(child: widget.child)),
      // Not while a take is saved: the slot's own dot shows then, darkened
      // with the rest of the window by the dialog's barrier, which the
      // button above it would escape.
      ListenableBuilder(
        listenable: Listenable.merge([_controller.slot, _controller]),
        builder: (context, _) {
          final slot = _controller.slot.value;
          return slot == null || _controller.phase == RecordingPhase.stopped
              ? const SizedBox.shrink()
              : Positioned.fromRect(
                  rect: slot,
                  child: _RecordButton(_controller),
                );
        },
      ),
      // Presentation mode's halo, again over the button, which would hide it.
      ListenableBuilder(
        listenable: Listenable.merge([
          _controller.slot,
          _controller.overButton,
        ]),
        builder: (context, _) {
          final slot = _controller.slot.value;
          final over = _controller.overButton.value;
          return slot == null || over == null
              ? const SizedBox.shrink()
              : Positioned.fromRect(
                  rect: slot,
                  child: IgnorePointer(child: ClipRect(child: over)),
                );
        },
      ),
      // Above the record button, which would cut it off.
      Positioned.fill(child: _RecordingBorder(_controller)),
      Positioned.fill(child: _Countdown(_controller)),
    ],
  );

  @override
  Widget build(BuildContext context) => _RecordingInherited(
    controller: _controller,
    child: Overlay(initialEntries: [_entry]),
  );
}

class _RecordingInherited extends InheritedWidget {
  const _RecordingInherited({required this.controller, required super.child});

  final RecordingController controller;

  @override
  bool updateShouldNotify(_RecordingInherited old) =>
      old.controller != controller;
}

/// The room the editor's menu bar keeps for the record button, after the
/// bell, one size whatever the button shows. The button is drawn above it,
/// outside what recordings capture, and covers it; the slot itself shows
/// the red dot as it is before recording, so videos show the menu bar as
/// it looks then, rather than a gap after the bell.
class RecordButtonSlot extends StatelessWidget {
  const RecordButtonSlot({super.key});

  /// One size whatever the button shows, so the menu bar's other buttons
  /// never move: the slot is empty in videos, and a wider one while
  /// recording put them elsewhere than where they were before and after.
  static const _size = 40.0;

  @override
  Widget build(BuildContext context) {
    final controller = RecordingScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    // Not rebuilt as the recorder changes, as the stop button's clock
    // ticking would repaint the window every second, which recordings
    // would take for a change, so no pause would be shortened.
    return _SlotReporter(
      slot: controller.slot,
      child: const SizedBox.square(
        dimension: _size,
        child: Center(
          child: Icon(Icons.fiber_manual_record, color: _RecordButton._red),
        ),
      ),
    );
  }
}

/// Tells [slot] where in the window its child is, whenever it's painted
/// somewhere else, as when the window is resized. A `LayerLink` with a
/// follower was tried, but tooltips can't be placed below a follower.
class _SlotReporter extends SingleChildRenderObjectWidget {
  const _SlotReporter({required this.slot, super.child});

  final ValueNotifier<Rect?> slot;

  @override
  _RenderSlotReporter createRenderObject(BuildContext context) =>
      _RenderSlotReporter(slot);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSlotReporter renderObject,
  ) => renderObject.slot = slot;
}

class _RenderSlotReporter extends RenderProxyBox {
  _RenderSlotReporter(this.slot);

  ValueNotifier<Rect?> slot;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final rect = localToGlobal(Offset.zero) & size;
    if (rect == slot.value) return;
    // Not while painting, as it rebuilds the button.
    final reported = slot;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached && reported == slot) reported.value = rect;
    });
    SchedulerBinding.instance.scheduleFrame();
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton(this.controller);

  final RecordingController controller;

  static const _red = Color(0xFFD32F2F);

  static String _time(Duration elapsed) {
    final seconds = elapsed.inSeconds;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  // Opaque in the menu bar's colour, so the slot's dot below never shows
  // through the stop button or the greyed dot.
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: Center(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => switch (controller.phase) {
          RecordingPhase.idle => IconButton(
            onPressed: controller.onRecordButton ?? controller.toggle,
            tooltip: controller.onRecordButton == null
                ? keyNames('Record (Ctrl+Shift+R)')
                : keyNames('Presenting and Recording (Ctrl+Shift+R records)'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.fiber_manual_record, color: _red),
          ),
          RecordingPhase.countdown => IconButton(
            onPressed: controller.toggle,
            tooltip: keyNames('Cancel Recording (Ctrl+Shift+R)'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.fiber_manual_record, color: _red),
          ),
          // The time below the square, small, to fit the dot's slot.
          RecordingPhase.recording => Tooltip(
            message: keyNames('Stop Recording (Ctrl+Shift+R)'),
            child: InkResponse(
              onTap: controller.toggle,
              radius: 20,
              child: SizedBox.square(
                dimension: 40,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.stop, size: 20, color: _red),
                    Text(
                      _time(controller.elapsed),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: const TextStyle(
                        fontSize: 10,
                        height: 1.1,
                        color: _red,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          RecordingPhase.stopped => const IconButton(
            onPressed: null,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.fiber_manual_record),
          ),
        },
      ),
    ),
  );
}

/// Finds the red border, for tests.
const recordingBorderKey = ValueKey('recording border');

/// A red border around what's recorded, during the countdown and while
/// recording, as screen recorders show: around the frame on the canvas,
/// outside it and following it as the view moves, or else around the
/// whole window. Drawn above what's recorded, so videos don't show it.
class _RecordingBorder extends StatefulWidget {
  const _RecordingBorder(this.controller);

  final RecordingController controller;

  static const width = 3.0;

  @override
  State<_RecordingBorder> createState() => _RecordingBorderState();
}

class _RecordingBorderState extends State<_RecordingBorder> {
  /// Where the frame was in the window when last looked at, kept while it
  /// isn't shown.
  Rect? _frame;
  var _following = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    setState(() => _frame = widget.controller.region?.place()?.area ?? _frame);
    if (!_following) _follow(Duration.zero);
  }

  /// Looks after each frame drawn for where the frame went, as panning
  /// and zooming draw one, without asking for frames itself.
  void _follow(Duration _) {
    final controller = widget.controller;
    final region = controller.region;
    _following = mounted && controller.isUnderWay && region != null;
    if (!_following) return;
    final frame = region!.place()?.area;
    if (frame != null && frame != _frame) setState(() => _frame = frame);
    SchedulerBinding.instance.addPostFrameCallback(_follow);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (!controller.isUnderWay) return const SizedBox.shrink();
    final frame = controller.region == null ? null : _frame;
    if (controller.region != null && frame == null) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: CustomPaint(
        key: recordingBorderKey,
        painter: _BorderPainter(frame),
      ),
    );
  }
}

class _BorderPainter extends CustomPainter {
  const _BorderPainter(this.frame);

  /// The frame recorded, in the window, or null for the whole window.
  final Rect? frame;

  @override
  void paint(Canvas canvas, Size size) {
    const half = _RecordingBorder.width / 2;
    canvas.drawRect(
      frame?.inflate(half) ?? (Offset.zero & size).deflate(half),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _RecordingBorder.width
        ..color = _RecordButton._red,
    );
  }

  @override
  bool shouldRepaint(_BorderPainter old) => old.frame != frame;
}

/// The seconds until recording starts, large in the middle of the window.
class _Countdown extends StatelessWidget {
  const _Countdown(this.controller);

  static const _numberKey = ValueKey('recording countdown');
  static const _size = 72.0;

  final RecordingController controller;

  static const _style = TextStyle(
    fontSize: _size,
    height: 1,
    fontWeight: FontWeight.w600,
    color: Colors.white,
    decoration: TextDecoration.none,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const _heightBehavior = TextHeightBehavior(
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// How far [text] is lifted so the digit itself, rather than its line,
  /// is in the middle: a line keeps more room above its digits than below,
  /// for accents, by as much as the font says. Digits stand on the
  /// baseline and are about 0.71 of the font size high in Segoe UI, Arial,
  /// DejaVu Sans and Ubuntu alike, so only the baseline is measured. A
  /// lift measured in Segoe UI alone left the digit high on Linux.
  static double liftOf(String text, TextStyle style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textHeightBehavior: _heightBehavior,
      textScaler: scaler,
    )..layout();
    final baseline = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final digit = scaler.scale(style.fontSize!) * 0.71;
    final lift = baseline - digit / 2 - painter.height / 2;
    painter.dispose();
    return lift;
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.phase != RecordingPhase.countdown) {
          return const SizedBox.shrink();
        }
        final text = '${controller.countdown}';
        final style = DefaultTextStyle.of(context).style.merge(_style);
        final lift = liftOf(text, style, MediaQuery.textScalerOf(context));
        return Center(
          child: Container(
            width: 140,
            height: 140,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xB3000000),
              shape: BoxShape.circle,
            ),
            child: Transform.translate(
              offset: Offset(0, -lift),
              child: Text(
                text,
                key: _numberKey,
                textAlign: TextAlign.center,
                textHeightBehavior: _heightBehavior,
                style: _style,
              ),
            ),
          ),
        );
      },
    ),
  );
}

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
  static RecordingController? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<_RecordingInherited>()
      ?.controller;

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
      ValueListenableBuilder(
        valueListenable: _controller.slot,
        builder: (context, slot, _) => slot == null
            ? const SizedBox.shrink()
            : Positioned.fromRect(
                rect: slot,
                child: _RecordButton(_controller),
              ),
      ),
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
/// bell: as wide as the dot, and wider for the stop button with its time
/// while recording. Empty itself: the button is drawn above it, outside what
/// recordings capture.
class RecordButtonSlot extends StatelessWidget {
  const RecordButtonSlot({super.key});

  static const _dotWidth = 40.0;
  static const _stopWidth = 100.0;
  static const _height = 40.0;

  @override
  Widget build(BuildContext context) {
    final controller = RecordingScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _SlotReporter(
        slot: controller.slot,
        child: SizedBox(
          width: controller.phase == RecordingPhase.recording
              ? _stopWidth
              : _dotWidth,
          height: _height,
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
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Center(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => switch (controller.phase) {
          RecordingPhase.idle => IconButton(
            onPressed: controller.toggle,
            tooltip: keyNames('Record (Ctrl+Shift+R)'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.fiber_manual_record, color: _red),
          ),
          RecordingPhase.countdown => IconButton(
            onPressed: controller.toggle,
            tooltip: keyNames('Cancel Recording (Ctrl+Shift+R)'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.fiber_manual_record, color: _red),
          ),
          RecordingPhase.recording => Tooltip(
            message: keyNames('Stop Recording (Ctrl+Shift+R)'),
            child: TextButton.icon(
              onPressed: controller.toggle,
              style: TextButton.styleFrom(
                foregroundColor: _red,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              icon: const Icon(Icons.stop, size: 20),
              label: Text(_time(controller.elapsed)),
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

/// The seconds until recording starts, large in the middle of the window.
class _Countdown extends StatelessWidget {
  const _Countdown(this.controller);

  static const _numberKey = ValueKey('recording countdown');
  static const _size = 72.0;

  final RecordingController controller;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.phase != RecordingPhase.countdown) {
          return const SizedBox.shrink();
        }
        return Center(
          child: Container(
            width: 140,
            height: 140,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xB3000000),
              shape: BoxShape.circle,
            ),
            // A digit sits below the middle of its line, which keeps room
            // above it for accents; measured in Segoe UI, this much lifts
            // the digit itself into the middle.
            child: Padding(
              padding: const EdgeInsets.only(bottom: _size * 0.12),
              child: Text(
                '${controller.countdown}',
                key: _numberKey,
                textAlign: TextAlign.center,
                textHeightBehavior: const TextHeightBehavior(
                  leadingDistribution: TextLeadingDistribution.even,
                ),
                style: const TextStyle(
                  fontSize: _size,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  decoration: TextDecoration.none,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

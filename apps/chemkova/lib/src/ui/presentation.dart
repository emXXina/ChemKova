// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/key_log.dart';
import '../editor/settings.dart' show PresentationKeysPlace;
import 'recording/window_capture.dart' show LeftOutOfEnding;
import 'theme.dart';

/// Listens to every key and pointer event of the window, without taking
/// any, for what presentation mode shows: keys as they're pressed, and a
/// halo around the pointer with a ripple at each click.
class PresentationController extends ChangeNotifier {
  PresentationController() {
    HardwareKeyboard.instance.addHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _ticker = Ticker(_tick);
  }

  final log = KeyLog();

  /// Ticks for every change to the halo and the ripples, which repaint on
  /// their own, so the panel isn't rebuilt each time the pointer moves.
  final pointerChanges = ValueNotifier<int>(0);

  /// Where the mouse pointer is in the window, or null when it's outside.
  Offset? pointerPosition;

  /// Whether a mouse button is down.
  bool pressing = false;

  final ripples = <Ripple>[];

  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;
  Timer? _expiry;

  Offset? _downAt;
  bool _dragging = false;
  String _downWord = 'click';

  static const _dragSlop = 4.0;

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _ticker
      ..stop()
      ..dispose();
    _expiry?.cancel();
    pointerChanges.dispose();
    super.dispose();
  }

  static final _modifierKeys = {
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.altGraph,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
  };

  static final _keyNames = {
    LogicalKeyboardKey.arrowLeft: '←',
    LogicalKeyboardKey.arrowRight: '→',
    LogicalKeyboardKey.arrowUp: '↑',
    LogicalKeyboardKey.arrowDown: '↓',
    LogicalKeyboardKey.enter: 'Enter',
    LogicalKeyboardKey.numpadEnter: 'Enter',
    LogicalKeyboardKey.escape: 'Esc',
    LogicalKeyboardKey.space: 'Space',
    LogicalKeyboardKey.numpadAdd: '+',
    LogicalKeyboardKey.numpadSubtract: '−',
    LogicalKeyboardKey.minus: '−',
    LogicalKeyboardKey.numpadMultiply: '*',
    LogicalKeyboardKey.numpadDivide: '/',
  };

  static List<String> get _held {
    final keyboard = HardwareKeyboard.instance;
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    return [
      if (keyboard.isControlPressed) 'Ctrl',
      if (keyboard.isShiftPressed) 'Shift',
      if (keyboard.isAltPressed) mac ? 'Option' : 'Alt',
      if (keyboard.isMetaPressed)
        switch (defaultTargetPlatform) {
          TargetPlatform.macOS => 'Cmd',
          TargetPlatform.windows => 'Win',
          _ => 'Super',
        },
    ];
  }

  static String _keyName(LogicalKeyboardKey key) {
    if (_keyNames[key] case final name?) return name;
    final label = key.keyLabel;
    if (label.isNotEmpty) return label;
    return key.debugName ?? 'Key';
  }

  /// The names of the keys down now, as strokes name them.
  static Set<String> get _down => {
    ..._held,
    for (final key in HardwareKeyboard.instance.logicalKeysPressed)
      if (!_modifierKeys.contains(key)) _keyName(key),
  };

  /// Whether a text field has the keys, such as a label being typed or a
  /// dialog's field, whose letters viewers read in the field itself.
  static bool get _typingInField =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  static bool _isPrintable(String? character) =>
      character != null &&
      character.isNotEmpty &&
      character.runes.every((rune) => rune >= 0x20 && rune != 0x7F);

  bool _onKey(KeyEvent event) {
    final now = DateTime.now();
    final key = event.logicalKey;
    if (_modifierKeys.contains(key)) {
      switch (event) {
        case KeyDownEvent():
          log.modifierDown(_held, now);
        case KeyUpEvent():
          log.modifierUp(_held, now);
        case KeyRepeatEvent():
          return false;
      }
      _strokesChanged();
      return false;
    }
    if (event is KeyUpEvent) {
      _strokesChanged();
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    // AltGr arrives as Ctrl and Alt together on Windows, and types
    // characters such as @ or { on many layouts.
    final command =
        keyboard.isMetaPressed ||
        keyboard.isControlPressed != keyboard.isAltPressed;
    final held = _held;
    final printable = _isPrintable(event.character) && !command;
    if (_typingInField &&
        (printable ||
            (held.isEmpty &&
                (key == LogicalKeyboardKey.backspace ||
                    key == LogicalKeyboardKey.delete)))) {
      return false;
    }
    if (printable) {
      log.typed(event.character!, now);
    } else if (key == LogicalKeyboardKey.backspace && held.isEmpty) {
      log.backspace(now);
    } else {
      log.pressed([...held, _keyName(key)], now);
    }
    _strokesChanged();
    return false;
  }

  /// Shows what a native dialog did, such as "Opened" [chosen], as the
  /// dialog is a window of its own, which recordings leave out.
  void dialogDone(String done, String chosen) {
    log.dialogDone(done, chosen, DateTime.now());
    _strokesChanged();
  }

  void _onPointer(PointerEvent event) {
    final now = DateTime.now();
    final mouse = event.kind == PointerDeviceKind.mouse;
    switch (event) {
      case PointerHoverEvent():
        pointerPosition = mouse ? event.position : null;
      case PointerDownEvent():
        pointerPosition = mouse ? event.position : null;
        pressing = true;
        _pressed(event, now);
      case PointerMoveEvent():
        pointerPosition = mouse ? event.position : null;
        _moved(event, now);
      case PointerUpEvent() || PointerCancelEvent():
        pressing = false;
        _downAt = null;
        if (!mouse) pointerPosition = null;
        _strokesChanged();
      case PointerRemovedEvent():
        pointerPosition = null;
        pressing = false;
        _strokesChanged();
      case PointerScrollEvent():
        final held = _held;
        if (held.isNotEmpty) {
          log.pointer('scroll', held, now);
          _strokesChanged();
        }
        return;
      default:
        return;
    }
    pointerChanges.value++;
  }

  void _pressed(PointerDownEvent event, DateTime now) {
    final secondary = event.buttons & kSecondaryButton != 0;
    final middle = event.buttons & kMiddleMouseButton != 0;
    _downAt = event.position;
    _dragging = false;
    _downWord = secondary
        ? 'right-click'
        : middle
        ? 'middle-click'
        : 'click';
    ripples.add(Ripple(event.position, _elapsed, secondary: secondary));
    if (!_ticker.isActive) {
      _elapsed = Duration.zero;
      ripples.last.start = Duration.zero;
      _ticker.start();
    }
    final held = _held;
    // A plain click shows only its ripple; one with keys, or with another
    // button, also says so, as viewers can't see either.
    if (held.isNotEmpty || _downWord != 'click') {
      log.pointer(_downWord, held, now);
      _strokesChanged();
    }
  }

  /// The press going on was held long enough to pick up what's under it,
  /// so its drag moves that, and shows as Long drag, as a plain drag from
  /// there would do something else, such as draw a bond.
  void pickedUp() {
    if (_downAt == null || _dragging) return;
    _downWord = 'long-press';
  }

  void _moved(PointerMoveEvent event, DateTime now) {
    final downAt = _downAt;
    if (downAt == null) return;
    if (!_dragging) {
      if ((event.position - downAt).distance <= _dragSlop) return;
      _dragging = true;
    }
    final word = switch (_downWord) {
      'right-click' => 'right-drag',
      'middle-click' => 'middle-drag',
      'long-press' => 'long drag',
      _ => 'drag',
    };
    log.pointer(word, _held, now);
    _strokesChanged();
  }

  void _tick(Duration elapsed) {
    _elapsed = elapsed;
    ripples.removeWhere((ripple) => elapsed - ripple.start > Ripple.duration);
    if (ripples.isEmpty) _ticker.stop();
    pointerChanges.value++;
  }

  void _strokesChanged() {
    log.settle(_down, pressing: pressing, now: DateTime.now());
    notifyListeners();
    _scheduleExpiry();
  }

  /// Greys out letters no longer being typed, and takes out strokes shown
  /// long enough, each when it's due.
  void _scheduleExpiry() {
    _expiry?.cancel();
    final settle = log.nextSettle;
    final expiry = log.nextExpiry;
    final next = settle == null || expiry != null && expiry.isBefore(settle)
        ? expiry
        : settle;
    if (next == null) return;
    final wait = next.difference(DateTime.now());
    _expiry = Timer(
      wait.isNegative ? Duration.zero : wait + const Duration(milliseconds: 1),
      () {
        final now = DateTime.now();
        final expired = log.expire(now);
        final settled = log.settle(_down, pressing: pressing, now: now);
        if (expired || settled) notifyListeners();
        _scheduleExpiry();
      },
    );
  }

  /// How far each ripple has spread, from 0 to 1.
  double progress(Ripple ripple) =>
      ((_elapsed - ripple.start).inMicroseconds /
              Ripple.duration.inMicroseconds)
          .clamp(0.0, 1.0);
}

/// A ring spreading from where a mouse button went down.
final class Ripple {
  Ripple(this.position, this.start, {required this.secondary});

  static const duration = Duration(milliseconds: 450);

  final Offset position;
  Duration start;

  /// The right button, shown as a dashed ring.
  final bool secondary;
}

/// The halo around the mouse pointer and the ripples of clicks, over the
/// whole window. It takes no clicks, so everything below works as before.
class PointerHighlights extends StatelessWidget {
  const PointerHighlights({super.key, required this.controller});

  final PresentationController controller;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LeftOutOfEnding(
      child: CustomPaint(
        painter: _HighlightPainter(controller, (global) {
          final box = context.findRenderObject() as RenderBox?;
          return box == null ? global : box.globalToLocal(global);
        }),
        size: Size.infinite,
      ),
    ),
  );
}

class _HighlightPainter extends CustomPainter {
  _HighlightPainter(this.controller, this.toLocal)
    : super(repaint: controller.pointerChanges);

  final PresentationController controller;
  final Offset Function(Offset global) toLocal;

  static const _haloRadius = 22.0;
  static const _pressedRadius = 15.0;

  @override
  void paint(Canvas canvas, Size size) {
    for (final ripple in controller.ripples) {
      final t = controller.progress(ripple);
      final center = toLocal(ripple.position);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = chemKovaGreen.withValues(alpha: 0.8 * (1 - t));
      final radius = 10 + 26 * Curves.easeOut.transform(t);
      if (ripple.secondary) {
        _dashedCircle(canvas, center, radius, paint);
      } else {
        canvas.drawCircle(center, radius, paint);
      }
    }
    final position = controller.pointerPosition;
    if (position == null) return;
    final center = toLocal(position);
    final pressing = controller.pressing;
    canvas
      ..drawCircle(
        center,
        pressing ? _pressedRadius : _haloRadius,
        Paint()..color = chemKovaGreen.withValues(alpha: pressing ? 0.3 : 0.16),
      )
      ..drawCircle(
        center,
        pressing ? _pressedRadius : _haloRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = chemKovaGreen.withValues(alpha: 0.75),
      );
  }

  static void _dashedCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint,
  ) {
    const dashes = 12;
    const sweep = 2 * math.pi / dashes;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(rect, i * sweep, sweep * 0.6, false, paint);
    }
  }

  @override
  bool shouldRepaint(_HighlightPainter old) => old.controller != controller;
}

/// The keys pressed, as key caps at [place] on the canvas, the newest
/// nearest its edge. It takes no clicks, so the drawing goes on below it.
class PresentationPanel extends StatelessWidget {
  const PresentationPanel({
    super.key,
    required this.controller,
    required this.place,
  });

  final PresentationController controller;
  final PresentationKeysPlace place;

  static const _margin = 16.0;

  @override
  Widget build(BuildContext context) {
    if (place == PresentationKeysPlace.none) return const SizedBox.shrink();
    final (alignment, right, top) = switch (place) {
      PresentationKeysPlace.topLeft => (Alignment.topLeft, false, true),
      PresentationKeysPlace.middleLeft => (Alignment.centerLeft, false, false),
      PresentationKeysPlace.bottomLeft => (Alignment.bottomLeft, false, false),
      PresentationKeysPlace.topRight => (Alignment.topRight, true, true),
      PresentationKeysPlace.middleRight => (Alignment.centerRight, true, false),
      PresentationKeysPlace.bottomRight => (Alignment.bottomRight, true, false),
      PresentationKeysPlace.none => (Alignment.bottomLeft, false, false),
    };
    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.all(_margin),
        child: Align(
          alignment: alignment,
          child: LeftOutOfEnding(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final strokes = [
                  for (final stroke in controller.log.strokes)
                    _StrokeChip(stroke, key: ValueKey(stroke.id)),
                ];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: right
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    for (final chip in top ? strokes.reversed : strokes)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: chip,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// One stroke, with each key as a key cap, as in [Ctrl] + [Z] ×2,
/// [Shift] + drag, or [Br] for letters typed together.
class _StrokeChip extends StatelessWidget {
  const _StrokeChip(this.stroke, {super.key});

  final KeyStroke stroke;

  static const _textColor = Color(0xFF222222);

  /// Faint enough to tell from keys held, clear enough to still read.
  static const _releasedOpacity = 0.45;

  @override
  Widget build(BuildContext context) {
    const plus = Padding(
      padding: EdgeInsets.symmetric(horizontal: 5),
      child: Text('+', style: TextStyle(fontSize: 18, color: _textColor)),
    );
    final pointer = stroke.pointer;
    final parts = <Widget>[
      if (stroke.done case final done?) ...[
        Text(
          done,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: chemKovaGreen,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          stroke.chosen ?? '',
          style: const TextStyle(fontSize: 18, color: _textColor),
        ),
      ],
      if (stroke.typed case final typed?)
        _KeyCap(typed.trim().isEmpty ? 'Space' : typed),
      for (final (i, key) in stroke.keys.indexed) ...[
        if (i > 0) plus,
        _KeyCap(key),
      ],
      if (pointer != null) ...[
        if (stroke.keys.isNotEmpty) plus,
        Text(
          stroke.keys.isEmpty
              ? pointer[0].toUpperCase() + pointer.substring(1)
              : pointer,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: chemKovaGreen,
          ),
        ),
      ],
      if (stroke.count > 1)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Text(
            '×${stroke.count}',
            style: const TextStyle(fontSize: 16, color: Color(0xFF666666)),
          ),
        ),
    ];
    return AnimatedOpacity(
      opacity: stroke.held ? 1 : _releasedOpacity,
      duration: const Duration(milliseconds: 150),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: floatingShadows,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: parts),
      ),
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 32),
    padding: const EdgeInsets.fromLTRB(8, 2, 8, 3),
    decoration: BoxDecoration(
      color: const Color(0xFFF7F7F7),
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: const Color(0xFFC8C8C8)),
      // The key's front, below its top.
      boxShadow: const [
        BoxShadow(color: Color(0xFFA8A8A8), offset: Offset(0, 2)),
      ],
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: Color(0xFF222222),
      ),
    ),
  );
}

/// What presentation mode's caption strip shows: a title, with an optional
/// line above it, such as a series and its part.
@immutable
class PresentationCaption {
  const PresentationCaption({this.line = '', this.title = ''});

  final String line;
  final String title;

  bool get isEmpty => title.trim().isEmpty;

  @override
  bool operator ==(Object other) =>
      other is PresentationCaption &&
      other.line == line &&
      other.title == title;

  @override
  int get hashCode => Object.hash(line, title);
}

/// The strip between the menu bar and the canvas in presentation mode, for
/// clips. It keeps one height and one text size whatever it holds, so every
/// clip shows it alike; at 150% scaling its sizes match the hook pictures
/// made for the 1080-pixel-wide Shorts. Menus and dialogs draw above it.
class PresentationCaptionStrip extends StatelessWidget {
  const PresentationCaptionStrip({
    super.key,
    required this.caption,
    required this.onPressed,
  });

  final PresentationCaption caption;
  final VoidCallback onPressed;

  /// Room for the line above and two lines of title; a third line grows it
  /// rather than being cut off.
  static const height = 200.0;
  static const titleSize = 40.0;
  static const titleLineHeight = 48.0;
  static const lineSize = 21.0;
  static const lineGap = 14.0;
  static const sideMargin = 48.0;
  static const titleColor = Color(0xFF16222C);
  static const lineColor = Color(0xFF6B7680);

  @override
  Widget build(BuildContext context) {
    final line = caption.line.trim();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: height),
          color: Colors.white,
          padding: const EdgeInsets.symmetric(
            horizontal: sideMargin,
            vertical: 12,
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (line.isNotEmpty) ...[
                Text(
                  line,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AcsStyle.fontFamily,
                    fontFamilyFallback: AcsStyle.fontFamilyFallback,
                    fontSize: lineSize,
                    color: lineColor,
                  ),
                ),
                const SizedBox(height: lineGap),
              ],
              Text(
                caption.title.trim(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AcsStyle.fontFamily,
                  fontFamilyFallback: AcsStyle.fontFamilyFallback,
                  fontSize: titleSize,
                  fontWeight: FontWeight.bold,
                  height: titleLineHeight / titleSize,
                  color: titleColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

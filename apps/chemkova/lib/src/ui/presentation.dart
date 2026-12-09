// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/build_info.dart';
import '../editor/key_log.dart';
import '../editor/notices.dart';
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
    if (_isPrintable(event.character) && !command) {
      log.typed(event.character!, now);
    } else if (key == LogicalKeyboardKey.backspace && held.isEmpty) {
      log.backspace(now);
    } else {
      log.pressed([...held, _keyName(key)], now);
    }
    _strokesChanged();
    return false;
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
      _ => 'drag',
    };
    final held = _held;
    if (held.isNotEmpty || word != 'drag') {
      log.pointer(word, held, now);
      _strokesChanged();
    }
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
    child: RepaintBoundary(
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

/// The version, which the presenter can drag anywhere on the canvas, with
/// the keys pressed shown beside it: above it in the canvas's lower half,
/// below it in the upper half, so they stay in view.
class PresentationPanel extends StatefulWidget {
  const PresentationPanel({
    super.key,
    required this.controller,
    required this.offset,
    required this.onMoved,
    required this.versionShown,
    required this.onVersionClosed,
  });

  final PresentationController controller;

  /// Where the version sits on the canvas, or null for the bottom left.
  final Offset? offset;
  final ValueChanged<Offset> onMoved;

  /// False once the version's × closed it, which leaves the keys showing
  /// where it was, until presentation mode is turned off and on.
  final bool versionShown;
  final VoidCallback onVersionClosed;

  @override
  State<PresentationPanel> createState() => _PresentationPanelState();
}

class _PresentationPanelState extends State<PresentationPanel> {
  static const _badgeHeight = 44.0;
  static const _margin = 16.0;
  static const _gap = 8.0;

  /// How much of the version stays on the canvas, to grab it again.
  static const _keptInView = 120.0;

  /// Where a drag of the version started, and how far it has gone, as
  /// several moves can come before the panel is built again.
  Offset _dragStart = Offset.zero;
  Offset _dragged = Offset.zero;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final wanted =
          widget.offset ??
          Offset(_margin, size.height - _badgeHeight - _margin);
      final at = Offset(
        wanted.dx.clamp(0.0, math.max(0.0, size.width - _keptInView)),
        wanted.dy.clamp(0.0, math.max(0.0, size.height - _badgeHeight)),
      );
      final above = at.dy + _badgeHeight / 2 > size.height / 2;
      return Stack(
        children: [
          ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final strokes = [
                for (final stroke in widget.controller.log.strokes)
                  _StrokeChip(stroke, key: ValueKey(stroke.id)),
              ];
              final column = IgnorePointer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final chip in above ? strokes : strokes.reversed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: chip,
                      ),
                  ],
                ),
              );
              return above
                  ? Positioned(
                      left: at.dx,
                      bottom: size.height - at.dy + _gap,
                      child: column,
                    )
                  : Positioned(
                      left: at.dx,
                      top: at.dy + _badgeHeight + _gap,
                      child: column,
                    );
            },
          ),
          if (widget.versionShown)
            Positioned(
              left: at.dx,
              top: at.dy,
              height: _badgeHeight,
              child: MouseRegion(
                cursor: SystemMouseCursors.move,
                child: GestureDetector(
                  onPanStart: (_) {
                    _dragStart = at;
                    _dragged = Offset.zero;
                  },
                  onPanUpdate: (details) {
                    _dragged += details.delta;
                    widget.onMoved(_dragStart + _dragged);
                  },
                  child: _VersionBadge(onClosed: widget.onVersionClosed),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _VersionBadge extends StatelessWidget {
  const _VersionBadge({required this.onClosed});

  static const closeTooltip =
      'Close (Presentation Mode off and on shows it again)';

  final VoidCallback onClosed;

  @override
  Widget build(BuildContext context) {
    final note = buildNote(debug: kDebugMode);
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: floatingShadows,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: chemKovaGreen,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ChemKova $appVersion',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF222222),
                ),
              ),
              if (note != null)
                Text(
                  note[0].toUpperCase() + note.substring(1),
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF666666),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 6),
          // Its own ink layer, as the canvas's lies below the card.
          Material(
            type: MaterialType.transparency,
            child: Tooltip(
              message: closeTooltip,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onClosed,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 14, color: Color(0xFF666666)),
                ),
              ),
            ),
          ),
        ],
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

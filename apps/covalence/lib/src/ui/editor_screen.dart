import 'package:covalence_core/covalence_core.dart' show Point2;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryMouseButton;
import 'package:flutter/material.dart';

import '../editor/editor.dart';
import 'drawing_painter.dart';

/// Points are 1/72 inch and logical pixels about 1/96 inch. Structures show at
/// twice print size, because bonds at their real 14.4 pt are fiddly to hit.
const double _pixelsPerPoint = 2 * 96 / 72;

class EditorScreen extends StatelessWidget {
  const EditorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: DrawingCanvas());
  }
}

/// Stays white in dark mode too, because structures are drawn for print.
class DrawingCanvas extends StatefulWidget {
  const DrawingCanvas({super.key});

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  final _editor = Editor();

  /// Further touches are ignored while one is drawing.
  int? _activePointer;

  Point2 _toPage(Offset position) =>
      Point2(position.dx / _pixelsPerPoint, position.dy / _pixelsPerPoint);

  void _onDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    _activePointer = event.pointer;
    setState(() => _editor.press(_toPage(event.localPosition)));
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    setState(() => _editor.move(_toPage(event.localPosition)));
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    setState(() => _editor.release(_toPage(event.localPosition)));
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    setState(_editor.cancel);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onCancel,
      child: ColoredBox(
        color: Colors.white,
        child: CustomPaint(
          painter: DrawingPainter(_editor.drawing, _pixelsPerPoint),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

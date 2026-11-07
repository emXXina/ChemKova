import 'package:covalence_core/covalence_core.dart' show Point2;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryMouseButton;
import 'package:flutter/material.dart';

import '../editor/editor.dart';
import 'drawing_painter.dart';

/// Points are 1/72 inch and logical pixels about 1/96 inch. Structures show at
/// twice print size, because bonds at their real 14.4 pt are fiddly to hit.
const double _pixelsPerPoint = 2 * 96 / 72;

/// Stays white in dark mode too, because structures are drawn for print.
class DrawingCanvas extends StatefulWidget {
  const DrawingCanvas({
    super.key,
    required this.editor,
    required this.onChanged,
  });

  final Editor editor;

  /// Called after every pointer event, so the parent can repaint the canvas
  /// and notice changes to the drawing.
  final VoidCallback onChanged;

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  /// Touches from other fingers are ignored while one is drawing.
  int? _activePointer;
  int? _activeDevice;

  Point2 _toPage(Offset position) =>
      Point2(position.dx / _pixelsPerPoint, position.dy / _pixelsPerPoint);

  void _onDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    if (_activePointer != null) {
      if (event.device != _activeDevice) return;
      // A device can't press twice without releasing, so the release was
      // lost, for example to a file dialog that closed on a double-click.
      widget.editor.cancel();
    }
    _activePointer = event.pointer;
    _activeDevice = event.device;
    widget.editor.press(_toPage(event.localPosition));
    widget.onChanged();
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    widget.editor.move(_toPage(event.localPosition));
    widget.onChanged();
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    widget.editor.release(_toPage(event.localPosition));
    widget.onChanged();
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    widget.editor.cancel();
    widget.onChanged();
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
          painter: DrawingPainter(widget.editor.drawing, _pixelsPerPoint),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

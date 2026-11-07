import 'package:flutter/material.dart';

import '../editor/acs_style.dart';
import '../editor/drawing.dart';

class DrawingPainter extends CustomPainter {
  DrawingPainter(this.ops, this.pixelsPerPoint);

  final List<DrawOp> ops;
  final double pixelsPerPoint;

  static const _warningRadius = 5.0;
  static final _warningStroke = Paint()
    ..color = Colors.red
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(pixelsPerPoint);
    final stroke = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final op in ops) {
      switch (op) {
        case LineOp(:final from, :final to, :final width):
          canvas.drawLine(
            Offset(from.x, from.y),
            Offset(to.x, to.y),
            stroke..strokeWidth = width,
          );
        case LabelOp():
          _paintLabel(canvas, op);
        case ValenceWarningOp(:final centre):
          canvas.drawCircle(
            Offset(centre.x, centre.y),
            _warningRadius,
            _warningStroke,
          );
      }
    }
    canvas.restore();
  }

  void _paintLabel(Canvas canvas, LabelOp label) {
    final baseline =
        label.anchor.y + AcsStyle.fontSize * LabelLayout.capHeight / 2;
    double? x;
    for (final span in label.spans) {
      final painter = TextPainter(
        text: TextSpan(
          text: span.text,
          style: TextStyle(
            color: Colors.black,
            fontFamily: AcsStyle.fontFamily,
            fontSize: span.subscript
                ? AcsStyle.fontSize * LabelLayout.subscriptScale
                : AcsStyle.fontSize,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      x ??= label.anchor.x - painter.width / 2;
      final spanBaseline =
          baseline +
          (span.subscript ? AcsStyle.fontSize * LabelLayout.subscriptDrop : 0);
      painter.paint(
        canvas,
        Offset(
          x,
          spanBaseline -
              painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ),
      );
      x += painter.width;
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(DrawingPainter oldDelegate) =>
      oldDelegate.ops != ops || oldDelegate.pixelsPerPoint != pixelsPerPoint;
}

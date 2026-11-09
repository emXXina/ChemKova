import 'package:covalence_core/covalence_core.dart' show Point2;
import 'package:flutter/material.dart';

import '../editor/acs_style.dart';
import '../editor/drawing.dart';
import 'theme.dart';

class DrawingPainter extends CustomPainter {
  DrawingPainter(this.ops, this.pixelsPerPoint);

  final List<DrawOp> ops;
  final double pixelsPerPoint;

  static const _warningCornerRadius = Radius.circular(1.5);
  static final _warningFill = Paint()..color = warningBackground;
  static const _previewColor = covalenceGreen;
  static final _highlightFill = Paint()..color = hoverHighlight;
  static final _bondHighlight = Paint()
    ..color = hoverHighlight
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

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
          _paintLabel(canvas, op, Colors.black);
        case HoverLabelOp(:final label):
          final (topLeft, bottomRight) = estimateLabelBounds(label);
          canvas.drawRect(
            Rect.fromPoints(_offset(topLeft), _offset(bottomRight)).inflate(1),
            _highlightFill,
          );
          _paintLabel(canvas, label, _previewColor);
        case ValenceWarningOp(:final topLeft, :final bottomRight):
          _paintFrame(canvas, topLeft, bottomRight, _warningFill);
        case AtomHighlightOp(:final topLeft, :final bottomRight):
          _paintFrame(canvas, topLeft, bottomRight, _highlightFill);
        case BondHighlightOp(:final from, :final to, :final width):
          canvas.drawLine(
            _offset(from),
            _offset(to),
            _bondHighlight..strokeWidth = width,
          );
      }
    }
    canvas.restore();
  }

  static Offset _offset(Point2 point) => Offset(point.x, point.y);

  static void _paintFrame(
    Canvas canvas,
    Point2 topLeft,
    Point2 bottomRight,
    Paint fill,
  ) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromPoints(_offset(topLeft), _offset(bottomRight)),
      _warningCornerRadius,
    ),
    fill,
  );

  void _paintLabel(Canvas canvas, LabelOp label, Color color) {
    final baseline =
        label.anchor.y + AcsStyle.fontSize * LabelLayout.capHeight / 2;
    double? x;
    for (final span in label.spans) {
      final painter = TextPainter(
        text: TextSpan(
          text: span.text,
          style: TextStyle(
            color: color,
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

import 'package:covalence_core/covalence_core.dart' show Point2;
import 'package:flutter/material.dart';

import '../editor/acs_style.dart';
import '../editor/drawing.dart';
import 'theme.dart';

class DrawingPainter extends CustomPainter {
  DrawingPainter(this.ops, this.pixelsPerPoint);

  final List<DrawOp> ops;
  final double pixelsPerPoint;

  static const _cornerRadius = Radius.circular(HighlightLayout.cornerRadius);
  static final _warningFill = Paint()..color = warningBackground;
  static const _previewColor = covalenceGreen;
  static final _highlightFill = Paint()..color = hoverHighlight;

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
          _paintFrame(canvas, AtomFrame(label.anchor, label), _highlightFill);
          _paintLabel(canvas, label, _previewColor);
        case ValenceWarningOp(:final frame):
          _paintFrame(canvas, frame, _warningFill);
        case AtomHighlightOp(:final frame):
          _paintFrame(canvas, frame, _highlightFill);
        case BondHighlightOp(:final from, :final to, :final width):
          _paintBondHighlight(canvas, from, to, width);
      }
    }
    canvas.restore();
  }

  static Offset _offset(Point2 point) => Offset(point.x, point.y);

  static void _paintFrame(Canvas canvas, AtomFrame frame, Paint fill) {
    final position = _offset(frame.position);
    final rect = switch (frame.label) {
      null => Rect.fromCircle(
        center: position,
        radius: HighlightLayout.unlabelledHalfSize,
      ),
      final label => _labelBox(label).inflate(HighlightLayout.padding),
    };
    canvas.drawRRect(RRect.fromRectAndRadius(rect, _cornerRadius), fill);
  }

  /// One line high and centred on the atom, as wide as the text, like the
  /// field for typing a label.
  static Rect _labelBox(LabelOp label) {
    final painters = _spanPainters(label, Colors.black);
    final width = painters.fold(0.0, (sum, painter) => sum + painter.width);
    final left = _leftEdge(label, painters);
    for (final painter in painters) {
      painter.dispose();
    }
    return Rect.fromLTRB(
      left,
      label.anchor.y - AcsStyle.fontSize / 2,
      left + width,
      label.anchor.y + AcsStyle.fontSize / 2,
    );
  }

  /// A band along the bond with the same corners as an atom's frame. It
  /// reaches [width] / 2 past both ends, as far as a round cap would, which
  /// the renderer's clearance from labels allows for.
  static void _paintBondHighlight(
    Canvas canvas,
    Point2 from,
    Point2 to,
    double width,
  ) {
    final start = _offset(from);
    final along = _offset(to) - start;
    canvas.save();
    canvas.translate(start.dx, start.dy);
    canvas.rotate(along.direction);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          -width / 2,
          -width / 2,
          along.distance + width / 2,
          width / 2,
        ),
        _cornerRadius,
      ),
      _highlightFill,
    );
    canvas.restore();
  }

  static List<TextPainter> _spanPainters(LabelOp label, Color color) => [
    for (final span in label.spans)
      TextPainter(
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
      )..layout(),
  ];

  /// Where the label starts so that its lead span is centred on the atom.
  static double _leftEdge(LabelOp label, List<TextPainter> painters) =>
      label.anchor.x -
      painters
          .take(label.leadIndex)
          .fold(0.0, (sum, painter) => sum + painter.width) -
      painters[label.leadIndex].width / 2;

  static void _paintLabel(Canvas canvas, LabelOp label, Color color) {
    final baseline =
        label.anchor.y + AcsStyle.fontSize * LabelLayout.capHeight / 2;
    final painters = _spanPainters(label, color);
    var x = _leftEdge(label, painters);
    for (final (i, painter) in painters.indexed) {
      final spanBaseline =
          baseline +
          (label.spans[i].subscript
              ? AcsStyle.fontSize * LabelLayout.subscriptDrop
              : 0);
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

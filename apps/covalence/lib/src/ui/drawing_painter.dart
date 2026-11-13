import 'package:covalence_core/covalence_core.dart' show Point2;
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/charge_layout.dart';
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
    _paintOps(canvas, ops);
    canvas.restore();
  }

  static void _paintOps(Canvas canvas, List<DrawOp> ops) {
    final stroke = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = Colors.black;
    for (final op in ops) {
      switch (op) {
        case CircleOp(:final centre, :final radius, :final width):
          canvas.drawCircle(
            _offset(centre),
            radius,
            stroke..strokeWidth = width,
          );
        case ChargeOp():
          _paintOps(canvas, chargeShape(op, spanWidth).ops);
        case ChargeHighlightOp(:final charge):
          final shape = chargeShape(charge, spanWidth);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromPoints(
                _offset(shape.topLeft),
                _offset(shape.bottomRight),
              ).inflate(HighlightLayout.padding),
              _cornerRadius,
            ),
            _highlightFill,
          );
        case PolygonOp(:final points):
          canvas.drawPath(
            Path()..addPolygon([for (final p in points) _offset(p)], true),
            fill,
          );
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
          _paintBand(canvas, from, to, width, _highlightFill);
        case RingHighlightOp(:final points):
          canvas.drawPath(
            Path()..addPolygon([for (final p in points) _offset(p)], true),
            _highlightFill,
          );
        case BondWarningOp(:final from, :final to, :final width):
          _paintBand(canvas, from, to, width, _warningFill);
      }
    }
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
    final widths = [for (final span in label.spans) spanWidth(span)];
    final width = widths.fold(0.0, (sum, width) => sum + width);
    final left = spanLefts(label, widths).first;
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
  static void _paintBand(
    Canvas canvas,
    Point2 from,
    Point2 to,
    double width,
    Paint fill,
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
      fill,
    );
    canvas.restore();
  }

  static TextPainter _spanPainter(LabelSpan span, Color color) => TextPainter(
    text: TextSpan(
      text: span.text,
      style: TextStyle(
        color: color,
        fontFamily: AcsStyle.fontFamily,
        fontSize: spanFontSize(span),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  /// In points, with the font the screen draws in, so SVG exports place
  /// labels where the screen does.
  static double spanWidth(LabelSpan span) {
    final painter = _spanPainter(span, Colors.black);
    final width = painter.width;
    painter.dispose();
    return width;
  }

  static void _paintLabel(Canvas canvas, LabelOp label, Color color) {
    final painters = [
      for (final span in label.spans) _spanPainter(span, color),
    ];
    final lefts = spanLefts(label, [
      for (final painter in painters) painter.width,
    ]);
    for (final (i, painter) in painters.indexed) {
      painter.paint(
        canvas,
        Offset(
          lefts[i],
          spanBaseline(label, label.spans[i]) -
              painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ),
      );
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(DrawingPainter oldDelegate) =>
      oldDelegate.ops != ops || oldDelegate.pixelsPerPoint != pixelsPerPoint;
}

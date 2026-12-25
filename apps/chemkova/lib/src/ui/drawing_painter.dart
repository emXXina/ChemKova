// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart' show Point2;
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/charge_layout.dart';
import '../editor/drawing.dart';
import '../editor/electron_layout.dart';
import '../editor/frames.dart';
import 'theme.dart';

class DrawingPainter extends CustomPainter {
  DrawingPainter(
    this.ops,
    this.pixelsPerPoint, {
    this.origin = const Point2(0, 0),
    this.handleScale = 1,
  });

  final List<DrawOp> ops;
  final double pixelsPerPoint;

  /// How large handles are drawn, as a fraction of their size in points
  /// ([CanvasView.handleScale]).
  final double handleScale;

  /// The page point drawn at the top left corner, where the view is moved.
  final Point2 origin;

  static const _cornerRadius = Radius.circular(HighlightLayout.cornerRadius);
  static final _warningFill = Paint()..color = warningBackground;
  static const _previewColor = chemKovaGreen;
  static final _highlightFill = Paint()..color = hoverHighlight;
  static final _selectionFill = Paint()..color = selectionHighlight;
  static final _selectionBand = Paint()
    ..color = selectionHighlight
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final _selectionBoxFill = Paint()
    ..color = selectionHighlight.withValues(alpha: 0.35);
  static final _selectionEdge = Paint()
    ..color = selectionEdge
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.5;
  static final _handleArrow = Paint()
    ..color = selectionEdge
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9;
  static final _handleArrowHead = Paint()..color = selectionEdge;
  static final _handleFill = Paint()..color = Colors.white;
  static final _shapeHandleLine = Paint()
    ..color = selectionEdge
    ..strokeWidth = 0.4;
  static final _frameLine = Paint()
    ..color = frameEdge
    ..style = PaintingStyle.stroke
    ..strokeWidth = FrameLayout.lineWidth;
  static final _readoutEdge = Paint()
    ..color = const Color(0xFFBDBDBD)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(pixelsPerPoint);
    canvas.translate(-origin.x, -origin.y);
    _paintOps(
      canvas,
      ops,
      pixelsPerPoint: pixelsPerPoint,
      handleScale: handleScale,
    );
    canvas.restore();
  }

  /// The highlight of a charge, electron pair or radical electron under the
  /// pointer: a rounded box around it.
  static void _paintMarkHighlight(
    Canvas canvas,
    Point2 topLeft,
    Point2 bottomRight,
  ) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromPoints(
          _offset(topLeft),
          _offset(bottomRight),
        ).inflate(HighlightLayout.padding),
        _cornerRadius,
      ),
      _highlightFill,
    );
  }

  static void _paintOps(
    Canvas canvas,
    List<DrawOp> ops, {
    double pixelsPerPoint = 1,
    double handleScale = 1,
  }) {
    // Each handle drawn around its centre, at its size in points times
    // handleScale.
    void handle(Point2 centre, void Function() paint) {
      canvas
        ..save()
        ..translate(centre.x, centre.y)
        ..scale(handleScale);
      paint();
      canvas.restore();
    }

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
          _paintMarkHighlight(canvas, shape.topLeft, shape.bottomRight);
        case ElectronMarksOp():
          for (final shape in electronMarkShapes(op, spanWidth)) {
            _paintOps(canvas, shape.ops);
          }
        case ElectronMarkHighlightOp(:final marks, :final index):
          final shape = electronMarkShapes(marks, spanWidth)[index];
          _paintMarkHighlight(canvas, shape.topLeft, shape.bottomRight);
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
        case TextOp():
          _paintOps(canvas, textOps(op, spanWidth));
        case TextHighlightOp(:final text):
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              _textBox(text).inflate(HighlightLayout.padding),
              _cornerRadius,
            ),
            _highlightFill,
          );
        case SelectedTextOp(:final text):
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              _textBox(text).inflate(HighlightLayout.padding),
              const Radius.circular(HighlightLayout.bandWidth / 2),
            ),
            _selectionFill,
          );
        case HoverLabelOp(:final label, :final hydrogens):
          _paintFrame(
            canvas,
            AtomFrame(label.anchor, label, hydrogens: hydrogens),
            _highlightFill,
          );
          _paintLabel(canvas, label, _previewColor);
          if (hydrogens != null) {
            _paintLabel(canvas, hydrogens, _previewColor);
          }
        case ValenceWarningOp(:final frame):
          _paintFrame(canvas, frame, _warningFill);
        case TextWarningOp(:final text):
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              _textBox(text).inflate(HighlightLayout.padding),
              _cornerRadius,
            ),
            _warningFill,
          );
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
        case SelectedAtomOp(:final frame) when frame.label == null:
          canvas.drawCircle(
            _offset(frame.position),
            HighlightLayout.bandWidth / 2,
            _selectionFill,
          );
        case SelectedAtomOp(:final frame):
          // The hover highlight's frame, with corners as round as the bands'
          // ends, which run into it from the atom's centre.
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              _frameBox(frame).inflate(HighlightLayout.padding),
              const Radius.circular(HighlightLayout.bandWidth / 2),
            ),
            _selectionFill,
          );
        case FrameOp(:final page, :final textArea, :final cutAtTextArea):
          _paintFrameOp(canvas, op, page, textArea, cutAtTextArea);
        case SelectedBondOp(:final from, :final to, :final width):
          canvas.drawLine(
            _offset(from),
            _offset(to),
            _selectionBand..strokeWidth = width,
          );
        case SelectionBoxOp(:final topLeft, :final bottomRight):
          final rect = Rect.fromPoints(_offset(topLeft), _offset(bottomRight));
          canvas
            ..drawRect(rect, _selectionBoxFill)
            ..drawRect(rect, _selectionEdge);
        case RotationHandleOp(:final centre, :final angle):
          handle(
            centre,
            () => _paintRotationHandle(
              canvas,
              Offset.zero,
              angle,
              pixelsPerPoint * handleScale,
            ),
          );
        case ArrowHandleOp(:final centre):
          handle(
            centre,
            () => canvas
              ..drawCircle(Offset.zero, ArrowHandleOp.radius, _handleFill)
              ..drawCircle(Offset.zero, ArrowHandleOp.radius, _handleArrow),
          );
        case FrameHandleOp(:final centre):
          handle(
            centre,
            () => canvas
              ..drawCircle(Offset.zero, FrameLayout.handleRadius, _handleFill)
              ..drawCircle(Offset.zero, FrameLayout.handleRadius, _handleArrow),
          );
        case ReadoutOp(:final at, :final text, :final side):
          canvas
            ..save()
            ..translate(at.x, at.y)
            ..scale(1 / pixelsPerPoint);
          _paintReadout(canvas, text, side);
          canvas.restore();
        case ArrowPointHandleOp(:final centre):
          final square = Rect.fromCenter(
            center: Offset.zero,
            width: 2 * ArrowHandleOp.radius,
            height: 2 * ArrowHandleOp.radius,
          );
          handle(
            centre,
            () => canvas
              ..drawRect(square, _handleFill)
              ..drawRect(square, _handleArrow),
          );
        case ArrowJunctionHandleOp(:final centre):
          // A diamond, set apart from a point's square, as it slides along
          // the curve rather than shaping it.
          const r = ArrowHandleOp.radius * 1.3;
          final diamond = Path()
            ..moveTo(0, -r)
            ..lineTo(r, 0)
            ..lineTo(0, r)
            ..lineTo(-r, 0)
            ..close();
          handle(
            centre,
            () => canvas
              ..drawPath(diamond, _handleFill)
              ..drawPath(diamond, _handleArrow),
          );
        case ArrowJoinHandleOp(:final centre):
          const r = ArrowHandleOp.radius;
          const arm = r * 0.6;
          handle(
            centre,
            () => canvas
              ..drawCircle(Offset.zero, r, _handleFill)
              ..drawCircle(Offset.zero, r, _handleArrow)
              ..drawLine(
                const Offset(-arm, 0),
                const Offset(arm, 0),
                _handleArrow,
              )
              ..drawLine(
                const Offset(0, -arm),
                const Offset(0, arm),
                _handleArrow,
              ),
          );
        case ArrowMemberHandleOp(:final centre):
          const r = ArrowHandleOp.radius * 0.8;
          handle(
            centre,
            () => canvas
              ..drawCircle(Offset.zero, r, _handleFill)
              ..drawCircle(Offset.zero, r, _handleArrow),
          );
        case ArrowShapeHandleOp(:final end, :final centre):
          canvas.drawLine(
            _offset(end),
            _offset(centre),
            Paint()
              ..color = _shapeHandleLine.color
              ..strokeWidth = _shapeHandleLine.strokeWidth * handleScale,
          );
          handle(
            centre,
            () => canvas.drawCircle(
              Offset.zero,
              ArrowHandleOp.radius,
              _handleArrowHead,
            ),
          );
      }
    }
  }

  static Offset _offset(Point2 point) => Offset(point.x, point.y);

  /// A curved arrow, a third of a circle with a head at both ends, as it
  /// turns either way, on a white disc that sets it apart from what's
  /// under it. Its edge has the close part of the popups' shadow, as wide
  /// on screen as theirs at any zoom; the wider glow would make it stand out
  /// more than the drawing. The arc's circle sits lower, so the arrow with
  /// its heads is centred on [centre].
  static void _paintRotationHandle(
    Canvas canvas,
    Offset centre,
    double angle,
    double pixelsPerPoint,
  ) {
    const radius = RotationHandleOp.radius;
    final sigma = Shadow.convertRadiusToSigma(floatingEdgeBlur);
    canvas
      ..drawCircle(
        centre,
        RotationHandleOp.discRadius,
        Paint()
          ..color = floatingEdgeShadow
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            sigma / pixelsPerPoint,
          ),
      )
      ..drawCircle(centre, RotationHandleOp.discRadius, _handleFill);
    final down = Offset(-math.sin(angle), math.cos(angle));
    final middle = centre + down * (0.56 * radius);
    final start = angle - math.pi / 2 - math.pi / 3;
    final end = start + 2 * math.pi / 3;
    canvas.drawArc(
      Rect.fromCircle(center: middle, radius: radius),
      start,
      end - start,
      false,
      _handleArrow,
    );
    // Clockwise along the arc at its end, and back at its start.
    for (final (at, direction) in [(end, 1.0), (start, -1.0)]) {
      final along = Offset(-math.sin(at), math.cos(at)) * direction;
      final outwards = Offset(math.cos(at), math.sin(at));
      final base = middle + outwards * radius;
      canvas.drawPath(
        Path()..addPolygon([
          base + along * 2.2,
          base + outwards * 1.5,
          base - outwards * 1.5,
        ], true),
        _handleArrowHead,
      );
    }
  }

  /// The box on the page around the highlights drawn: of atoms, bonds,
  /// texts, arrows and rings, not selections or warnings. With a popup
  /// open, they're what it acts on and what belongs to it, such as the
  /// structures an arrow joins, so the popup goes below them all.
  Rect? get highlightBounds {
    Rect? bounds;
    void take(Rect rect) => bounds = bounds?.expandToInclude(rect) ?? rect;
    for (final op in ops) {
      switch (op) {
        case AtomHighlightOp(:final frame):
          take(_frameRect(frame));
        case BondHighlightOp(:final from, :final to, :final width):
          take(
            Rect.fromPoints(_offset(from), _offset(to)).inflate(width / 2),
          );
        case TextHighlightOp(:final text):
          take(_textBox(text).inflate(HighlightLayout.padding));
        case RingHighlightOp(:final points):
          for (final point in points) {
            take(Rect.fromPoints(_offset(point), _offset(point)));
          }
        default:
      }
    }
    return bounds;
  }

  static void _paintFrame(Canvas canvas, AtomFrame frame, Paint fill) =>
      canvas.drawRRect(
        RRect.fromRectAndRadius(_frameRect(frame), _cornerRadius),
        fill,
      );

  static Rect _frameRect(AtomFrame frame) => switch (frame.label) {
    null => Rect.fromCircle(
      center: _offset(frame.position),
      radius: HighlightLayout.unlabelledHalfSize,
    ),
    _ => _frameBox(frame).inflate(HighlightLayout.padding),
  };

  /// The label's box, with the hydrogens above or below it taken in.
  static Rect _frameBox(AtomFrame frame) {
    final box = _labelBox(frame.label!);
    return switch (frame.hydrogens) {
      null => box,
      final hydrogens => box.expandToInclude(_labelBox(hydrogens)),
    };
  }

  /// One line high and centred on the atom, as wide as the text, like the
  /// field for typing a label.
  static Rect _labelBox(LabelOp label) {
    final widths = [for (final span in label.spans) spanWidth(span)];
    final lefts = spanLefts(label, widths, widthOf: spanWidth);
    return Rect.fromLTRB(
      lefts.first,
      label.anchor.y - AcsStyle.fontSize / 2,
      spansRight(lefts, widths),
      label.anchor.y + AcsStyle.fontSize / 2,
    );
  }

  static Rect _textBox(TextOp text) {
    final (topLeft, bottomRight) = textBounds(text, spanWidth);
    return Rect.fromPoints(_offset(topLeft), _offset(bottomRight));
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

  /// The edge exports cut at solid, the other dashed, so it's clear which
  /// counts, and the name small at the page's top left corner, inside it.
  static void _paintFrameOp(
    Canvas canvas,
    FrameOp op,
    ({Point2 topLeft, Point2 bottomRight}) page,
    ({Point2 topLeft, Point2 bottomRight}) textArea,
    bool cutAtTextArea,
  ) {
    final pageRect = Rect.fromPoints(
      _offset(page.topLeft),
      _offset(page.bottomRight),
    );
    final textRect = Rect.fromPoints(
      _offset(textArea.topLeft),
      _offset(textArea.bottomRight),
    );
    if (pageRect != textRect) {
      canvas.drawPath(
        dashedRect(cutAtTextArea ? pageRect : textRect, FrameLayout.dash),
        _frameLine,
      );
    }
    canvas.drawRect(cutAtTextArea ? textRect : pageRect, _frameLine);
    if (op.name case final name?) {
      final painter = TextPainter(
        text: TextSpan(
          text: name,
          style: const TextStyle(
            color: frameEdge,
            fontFamily: AcsStyle.fontFamily,
            fontFamilyFallback: AcsStyle.fontFamilyFallback,
            fontSize: FrameLayout.nameSize,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        pageRect.topLeft +
            const Offset(FrameLayout.nameInset, FrameLayout.nameInset),
      );
      painter.dispose();
    }
  }

  /// A small white card with [text] in grey, a little off the origin on
  /// [side], centred along the edge. In screen pixels: the caller has
  /// undone the zoom.
  static void _paintReadout(Canvas canvas, String text, ReadoutSide side) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Color(0xFF444444), fontSize: 12),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    const inset = 5.0;
    const gap = 10.0;
    final width = painter.width + 2 * inset;
    final height = painter.height + 2 * inset;
    final topLeft = switch (side) {
      ReadoutSide.left => Offset(-gap - width, -height / 2),
      ReadoutSide.right => Offset(gap, -height / 2),
      ReadoutSide.top => Offset(-width / 2, -gap - height),
      ReadoutSide.bottom => Offset(-width / 2, gap),
    };
    final rect = RRect.fromRectAndRadius(
      topLeft & Size(width, height),
      const Radius.circular(4),
    );
    canvas
      ..drawRRect(rect, _handleFill)
      ..drawRRect(rect, _readoutEdge);
    painter.paint(canvas, topLeft + const Offset(inset, inset));
    painter.dispose();
  }

  /// [rect]'s outline in dashes [dash] long with gaps as long, from its
  /// top left corner round.
  static Path dashedRect(Rect rect, double dash) {
    final path = Path();
    void side(Offset from, Offset to) {
      final length = (to - from).distance;
      if (length == 0) return;
      final step = (to - from) / length;
      for (var at = 0.0; at < length; at += 2 * dash) {
        final end = (at + dash).clamp(0.0, length);
        path
          ..moveTo(from.dx + step.dx * at, from.dy + step.dy * at)
          ..lineTo(from.dx + step.dx * end, from.dy + step.dy * end);
      }
    }

    side(rect.topLeft, rect.topRight);
    side(rect.topRight, rect.bottomRight);
    side(rect.bottomRight, rect.bottomLeft);
    side(rect.bottomLeft, rect.topLeft);
    return path;
  }

  /// [span] laid out in [color]. Remembered, and so never disposed by
  /// those who ask, because laying text out is what painting a drawing
  /// costs most, and every frame paints the same labels again.
  static TextPainter _spanPainter(LabelSpan span, Color color) {
    final key = (
      span.text,
      spanFontSize(span),
      span.bold,
      span.italic,
      color.toARGB32(),
    );
    if (_spanPainters[key] case final painter?) return painter;
    // Forgotten without being disposed, as a label being painted may
    // still hold some of them.
    if (_spanPainters.length >= _maxRememberedWidths) _spanPainters.clear();
    return _spanPainters[key] = TextPainter(
      text: TextSpan(
        text: span.text,
        style: TextStyle(
          color: color,
          fontFamily: AcsStyle.fontFamily,
          fontFamilyFallback: AcsStyle.fontFamilyFallback,
          fontSize: spanFontSize(span),
          fontWeight: span.bold ? FontWeight.bold : FontWeight.normal,
          fontStyle: span.italic ? FontStyle.italic : FontStyle.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  static final _spanPainters =
      <(String, double, bool, bool, int), TextPainter>{};

  /// In points, with the font the screen draws in, so SVG exports place
  /// labels where the screen does. Remembered, because the editor measures
  /// every text's box as the pointer moves.
  ///
  /// It's where the caret would go after the span, as [TextPainter.width]
  /// rounds up to a whole point, which adds up over a text's runs and puts
  /// them apart from the text field's caret.
  static double spanWidth(LabelSpan span) {
    final key = (span.text, spanFontSize(span), span.bold, span.italic);
    if (_widths[key] case final width?) return width;
    if (_widths.length >= _maxRememberedWidths) _widths.clear();
    final width = _spanPainter(span, Colors.black)
        .getOffsetForCaret(TextPosition(offset: span.text.length), Rect.zero)
        .dx;
    return _widths[key] = width;
  }

  static final _widths = <(String, double, bool, bool), double>{};
  static const _maxRememberedWidths = 4096;

  static void _paintLabel(Canvas canvas, LabelOp label, Color color) {
    final painters = [
      for (final span in label.spans) _spanPainter(span, color),
    ];
    final lefts = spanLefts(label, [
      for (final span in label.spans) spanWidth(span),
    ], widthOf: spanWidth);
    for (final (i, painter) in painters.indexed) {
      painter.paint(
        canvas,
        Offset(
          lefts[i],
          spanBaseline(label, label.spans[i]) -
              painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ),
      );
    }
  }

  /// The editor gives the same ops again for what hasn't changed, in a
  /// new list, so the lists are compared op by op: a rebuild for something
  /// else, such as a menu opening, then paints nothing.
  static bool _sameOps(List<DrawOp> a, List<DrawOp> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(DrawingPainter oldDelegate) =>
      !_sameOps(oldDelegate.ops, ops) ||
      oldDelegate.pixelsPerPoint != pixelsPerPoint ||
      oldDelegate.handleScale != handleScale ||
      oldDelegate.origin.x != origin.x ||
      oldDelegate.origin.y != origin.y;
}

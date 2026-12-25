// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart' show Point2;

import 'acs_style.dart';
import 'charge_layout.dart';
import 'drawing.dart';
import 'electron_layout.dart';
import 'view.dart';

/// What exports show of a drawing, and the box around it in points.
/// Highlights and warnings are left out.
///
/// Cut at [cut], a frame's cutting edge, the box is that edge exactly,
/// without [margin], and only what reaches into it is kept; what crosses
/// the edge is kept whole, for the writers to clip.
final class ExportLayout {
  ExportLayout._(
    this.ops,
    this.left,
    this.top,
    this.right,
    this.bottom, {
    this.cut,
  });

  factory ExportLayout(
    List<DrawOp> drawing,
    SpanWidth widthOf, {
    PageBox? cutAt,
  }) {
    final ops = [
      for (final op in drawing)
        if (op is ChargeOp)
          ...chargeShape(op, widthOf).ops
        else if (op is ElectronMarksOp)
          ...[for (final shape in electronMarkShapes(op, widthOf)) ...shape.ops]
        else if (op is TextOp)
          ...textOps(op, widthOf)
        else if (_isExported(op))
          op,
    ];
    if (cutAt != null) {
      return ExportLayout._(
        [
          for (final op in ops)
            if (_boundsOf(op, widthOf) case final box?
                when _overlap(box, cutAt))
              op,
        ],
        cutAt.topLeft.x,
        cutAt.topLeft.y,
        cutAt.bottomRight.x,
        cutAt.bottomRight.y,
        cut: cutAt,
      );
    }
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final op in ops) {
      if (_boundsOf(op, widthOf) case final box?) {
        left = math.min(left, box.topLeft.x);
        top = math.min(top, box.topLeft.y);
        right = math.max(right, box.bottomRight.x);
        bottom = math.max(bottom, box.bottomRight.y);
      }
    }
    if (left > right) left = top = right = bottom = 0;
    return ExportLayout._(
      ops,
      left - margin,
      top - margin,
      right + margin,
      bottom + margin,
    );
  }

  /// The box [op] reaches, out to its line width, or null for an op that
  /// draws nothing.
  static PageBox? _boundsOf(DrawOp op, SpanWidth widthOf) {
    PageBox box(double x1, double y1, double x2, double y2) =>
        (topLeft: Point2(x1, y1), bottomRight: Point2(x2, y2));
    switch (op) {
      case LineOp(:final from, :final to, :final width):
        return box(
          math.min(from.x, to.x) - width / 2,
          math.min(from.y, to.y) - width / 2,
          math.max(from.x, to.x) + width / 2,
          math.max(from.y, to.y) + width / 2,
        );
      case CircleOp(:final centre, :final radius, :final width):
        final reach = radius + width / 2;
        return box(
          centre.x - reach,
          centre.y - reach,
          centre.x + reach,
          centre.y + reach,
        );
      case PolygonOp(:final points):
        return box(
          points.map((p) => p.x).reduce(math.min),
          points.map((p) => p.y).reduce(math.min),
          points.map((p) => p.x).reduce(math.max),
          points.map((p) => p.y).reduce(math.max),
        );
      case LabelOp(:final anchor, :final spans) && final label:
        final widths = [for (final span in spans) widthOf(span)];
        final lefts = spanLefts(label, widths, widthOf: widthOf);
        final drop = spans.any((span) => span.subscript)
            ? AcsStyle.fontSize * LabelLayout.subscriptDrop
            : 0.0;
        return box(
          lefts.first,
          anchor.y - AcsStyle.fontSize / 2,
          spansRight(lefts, widths),
          anchor.y + AcsStyle.fontSize / 2 + drop,
        );
      default:
        return null;
    }
  }

  static bool _overlap(PageBox a, PageBox b) =>
      a.topLeft.x < b.bottomRight.x &&
      b.topLeft.x < a.bottomRight.x &&
      a.topLeft.y < b.bottomRight.y &&
      b.topLeft.y < a.bottomRight.y;

  /// Room around the drawing, so viewers that clip to the image don't cut off
  /// round line caps or the edges of letters.
  static const margin = 2.0;

  /// Only [LineOp]s, [CircleOp]s, [PolygonOp]s and [LabelOp]s, in drawing
  /// order, with charges, electron pairs and texts turned into these.
  final List<DrawOp> ops;

  final double left;
  final double top;
  final double right;
  final double bottom;

  /// The frame edge the layout is cut at, for the writers to clip to, or
  /// null for the whole drawing, which fits the box anyway.
  final PageBox? cut;

  double get width => right - left;

  double get height => bottom - top;

  static bool _isExported(DrawOp op) => switch (op) {
    LineOp() ||
    CircleOp() ||
    PolygonOp() ||
    LabelOp() ||
    ChargeOp() ||
    ElectronMarksOp() ||
    TextOp() => true,
    FrameOp() ||
    WarningOp() ||
    ChargeHighlightOp() ||
    ElectronMarkHighlightOp() ||
    TextHighlightOp() ||
    AtomHighlightOp() ||
    BondHighlightOp() ||
    RingHighlightOp() ||
    SelectionOp() ||
    HoverLabelOp() => false,
  };
}

/// Rounded to a hundredth of a point, far below what anyone can see, to keep
/// files short and repeatable.
String formatPoints(double value) {
  final text = value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return text == '-0' ? '0' : text;
}

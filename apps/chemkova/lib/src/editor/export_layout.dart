// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'acs_style.dart';
import 'charge_layout.dart';
import 'drawing.dart';
import 'electron_layout.dart';

/// What exports show of a drawing, and the box around it in points.
/// Highlights and warnings are left out.
final class ExportLayout {
  ExportLayout._(this.ops, this.left, this.top, this.right, this.bottom);

  factory ExportLayout(List<DrawOp> drawing, SpanWidth widthOf) {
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
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    void include(double x1, double y1, double x2, double y2) {
      left = math.min(left, x1);
      top = math.min(top, y1);
      right = math.max(right, x2);
      bottom = math.max(bottom, y2);
    }

    for (final op in ops) {
      if (op case LineOp(:final from, :final to, :final width)) {
        include(
          math.min(from.x, to.x) - width / 2,
          math.min(from.y, to.y) - width / 2,
          math.max(from.x, to.x) + width / 2,
          math.max(from.y, to.y) + width / 2,
        );
      } else if (op case CircleOp(:final centre, :final radius, :final width)) {
        final reach = radius + width / 2;
        include(
          centre.x - reach,
          centre.y - reach,
          centre.x + reach,
          centre.y + reach,
        );
      } else if (op case PolygonOp(:final points)) {
        for (final point in points) {
          include(point.x, point.y, point.x, point.y);
        }
      } else if (op case LabelOp(:final anchor, :final spans) && final label) {
        final widths = [for (final span in spans) widthOf(span)];
        final lefts = spanLefts(label, widths);
        final drop = spans.any((span) => span.subscript)
            ? AcsStyle.fontSize * LabelLayout.subscriptDrop
            : 0.0;
        include(
          lefts.first,
          anchor.y - AcsStyle.fontSize / 2,
          spansRight(lefts, widths),
          anchor.y + AcsStyle.fontSize / 2 + drop,
        );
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

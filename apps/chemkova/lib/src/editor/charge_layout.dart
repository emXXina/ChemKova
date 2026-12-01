// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'drawing.dart';
import 'geometry.dart';

/// Sizes of charge signs in points. ACS settings leave them to the drawing
/// program, so these follow ChemDraw's look: a sign as wide as a superscript
/// plus, drawn with bond lines.
abstract final class ChargeLayout {
  /// Half the width of a + or −.
  static const signHalfSize = 2.0;

  /// Smaller inside a circle, to leave room between sign and ring.
  static const circledSignHalfSize = 1.6;
  static const circleRadius = 3.0;

  /// Between the count and the sign, as in 2+.
  static const countGap = 0.4;

  /// Between a charge and its atom's label.
  static const labelGap = 1.0;

  /// The room a superscript sign in a text, as in Cu²⁺, takes instead of its
  /// character, drawn as an atom's charge is: a circled sign with
  /// [labelGap] either side, as an atom's charge keeps from its label,
  /// circled or not, so the setting doesn't move texts and what's laid out
  /// around them.
  static const textSignWidth = 2 * (circleRadius + labelGap);

  /// The room a superscript sign takes after a count, as in Cu²⁺: [countGap]
  /// from the count, as an atom's charge keeps, then a circled sign and
  /// [labelGap].
  static const textSignAfterCountWidth =
      countGap + 2 * circleRadius + labelGap;

  /// How far the centre of a sign [extent] in from its edge sits above a
  /// label's capitals when the sign sits at their upper right corner, as an
  /// atom's charge does, [labelGap] from the corner.
  static double aboveCaps(double extent) => (extent + labelGap) * math.sqrt1_2;

  /// Between a charge and an atom drawn without a label, where only bonds
  /// meet. Puts a lone sign [unlabelledRadius] from the atom, wherever it's
  /// turned.
  static const vertexGap = 3.5;

  static const unlabelledRadius = signHalfSize + vertexGap;

  /// Between a charge and the bonds that an automatically placed charge
  /// avoids.
  static const bondGap = 1.0;

  /// Upper right, where ACS style puts charges.
  static const preferredDirection = -math.pi / 4;
}

/// What a [ChargeOp] draws, and where.
final class ChargeShape {
  ChargeShape._(this.centre, this.ops, this.topLeft, this.bottomRight);

  /// The centre of the sign.
  final Point2 centre;

  /// Lines for the sign, a circle around it if circled, and a label for the
  /// count.
  final List<DrawOp> ops;

  final Point2 topLeft;
  final Point2 bottomRight;
}

/// Lays out [op] with label widths from [widthOf]: the UI's font metrics for
/// the screen and exports, or estimates for hit testing.
ChargeShape chargeShape(ChargeOp op, SpanWidth widthOf) {
  final extent = op.circled
      ? ChargeLayout.circleRadius
      : ChargeLayout.signHalfSize;
  final count = op.charge.abs() > 1
      ? LabelSpan('${op.charge.abs()}', superscript: true)
      : null;
  final countWidth = count == null ? 0.0 : widthOf(count);
  // How far the count reaches left of the sign's edge.
  final countReach = count == null ? 0.0 : ChargeLayout.countGap + countWidth;
  final box = _labelBox(op, widthOf);
  final clearance = op.label == null
      ? ChargeLayout.vertexGap
      : ChargeLayout.labelGap;

  Point2 centreAt(double direction) {
    final towards = unitAt(direction);
    bool clear(double distance) =>
        _distanceToBox(box, op.anchor + towards * distance, countReach) -
            extent >=
        clearance;
    var low = 0.0;
    var high = AcsStyle.bondLength;
    while (!clear(high)) {
      high *= 2;
    }
    for (var i = 0; i < 30; i++) {
      final middle = (low + high) / 2;
      if (clear(middle)) {
        high = middle;
      } else {
        low = middle;
      }
    }
    return op.anchor + towards * high;
  }

  final centre =
      op.at ??
      centreAt(
        op.direction ??
            _clearDirection(op, box, extent, countReach, centreAt),
      );
  final ops = <DrawOp>[
    ...signOps(centre, positive: op.charge > 0, circled: op.circled),
    if (count != null)
      LabelOp(
        Point2(
          centre.x - extent - ChargeLayout.countGap - countWidth / 2,
          centre.y,
        ),
        [count],
      ),
  ];
  final countHalfHeight = count == null
      ? 0.0
      : spanFontSize(count) * LabelLayout.capHeight / 2;
  final halfHeight = math.max(extent, countHalfHeight);
  return ChargeShape._(
    centre,
    ops,
    Point2(centre.x - extent - countReach, centre.y - halfHeight),
    Point2(centre.x + extent, centre.y + halfHeight),
  );
}

/// A + or − centred on [centre], drawn with lines, in a circle if
/// [circled].
List<DrawOp> signOps(
  Point2 centre, {
  required bool positive,
  bool circled = false,
}) {
  final half = circled
      ? ChargeLayout.circledSignHalfSize
      : ChargeLayout.signHalfSize;
  return [
    LineOp(centre - Point2(half, 0), centre + Point2(half, 0)),
    if (positive) LineOp(centre - Point2(0, half), centre + Point2(0, half)),
    if (circled) CircleOp(centre, ChargeLayout.circleRadius),
  ];
}

typedef _Box = ({double left, double top, double right, double bottom});

/// The label's capitals, or just the atom without one.
_Box _labelBox(ChargeOp op, SpanWidth widthOf) {
  final label = op.label;
  if (label == null || label.spans.isEmpty) {
    return (
      left: op.anchor.x,
      top: op.anchor.y,
      right: op.anchor.x,
      bottom: op.anchor.y,
    );
  }
  final widths = [for (final span in label.spans) widthOf(span)];
  final lefts = spanLefts(label, widths);
  final halfCap = AcsStyle.fontSize * LabelLayout.capHeight / 2;
  final drop = label.spans.any((span) => span.subscript)
      ? AcsStyle.fontSize * LabelLayout.subscriptDrop
      : 0.0;
  return (
    left: lefts.first,
    top: label.anchor.y - halfCap,
    right: lefts.last + widths.last,
    bottom: label.anchor.y + halfCap + drop,
  );
}

/// The distance between [box] and a charge whose sign is centred on
/// [centre], with its count reaching [countReach] further left, before
/// allowing for the sign's size.
double _distanceToBox(_Box box, Point2 centre, double countReach) {
  final dx = math.max(
    0.0,
    math.max(box.left - centre.x, centre.x - countReach - box.right),
  );
  final dy = math.max(0.0, math.max(box.top - centre.y, centre.y - box.bottom));
  return math.sqrt(dx * dx + dy * dy);
}

/// The direction closest to the upper right, after the whole label as in
/// NH₄⁺, where the charge keeps clear of the atom's bonds. If there's no
/// such direction, the one with the most room.
double _clearDirection(
  ChargeOp op,
  _Box box,
  double extent,
  double countReach,
  Point2 Function(double direction) centreAt,
) {
  final preferred = op.label == null
      ? ChargeLayout.preferredDirection
      : (Point2(box.right + extent, box.top - extent) - op.anchor).angle;
  const steps = 72;
  double? best;
  var bestTurn = double.infinity;
  var roomiest = preferred;
  var mostRoom = double.negativeInfinity;
  for (var i = 0; i < steps; i++) {
    final direction = preferred + 2 * math.pi * i / steps;
    final room = _roomFromBonds(op, centreAt(direction), extent, countReach);
    if (room >= ChargeLayout.bondGap) {
      final turn = math.min(i, steps - i);
      if (turn < bestTurn) {
        bestTurn = turn.toDouble();
        best = direction;
      }
    }
    if (room > mostRoom) {
      mostRoom = room;
      roomiest = direction;
    }
  }
  return best ?? roomiest;
}

/// How far the charge centred on [centre] stays from the nearest bond line.
double _roomFromBonds(
  ChargeOp op,
  Point2 centre,
  double extent,
  double countReach,
) {
  var room = double.infinity;
  // Along the sign and its count, which sit side by side.
  final points = [
    centre,
    if (countReach > 0) ...[
      centre - Point2(extent + countReach / 2, 0),
      centre - Point2(extent + countReach, 0),
    ],
  ];
  for (final bond in op.bonds) {
    final end = op.anchor + unitAt(bond.direction) * AcsStyle.bondLength;
    for (final point in points) {
      room = math.min(
        room,
        distanceToSegment(point, op.anchor, end) - bond.halfWidth - extent,
      );
    }
  }
  return room;
}

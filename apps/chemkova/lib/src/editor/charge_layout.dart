// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'drawing.dart';
import 'electron_layout.dart';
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

  /// The room a superscript sign in a text, as in Na⁺, takes instead of its
  /// character, drawn as an atom's charge is: [aboveCaps] in from the
  /// corner of the letter before it, as far right as up, then a circled sign
  /// and [labelGap], circled or not, so the setting doesn't move texts and
  /// what's laid out around them.
  static final textSignWidth =
      aboveCaps(circleRadius) + circleRadius + labelGap;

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
  final boxes = labelBoxes(op.label, op.anchor, widthOf);
  final clearance = op.label == null
      ? ChargeLayout.vertexGap
      : ChargeLayout.labelGap;

  Point2 centreAt(double direction) => clearCentreAt(
    op.anchor,
    direction,
    (centre) =>
        _distanceToBoxes(boxes, centre, countReach) - extent >= clearance,
  );

  final centre =
      op.at ??
      centreAt(
        op.direction ??
            _clearDirection(
              op,
              boxes.first,
              _markBoxes(op, widthOf),
              extent,
              countReach,
              centreAt,
            ),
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

/// Where on the page [op]'s charge dragged by hand goes for the pointer at
/// [pointer], with label widths from [widthOf]: along the outline of a
/// label of several parts, as electron marks go ([labelOutlineAim]), with
/// [snaps] above or below the middle of a letter, the sign and its count
/// together. Null where it turns round its atom instead.
Point2? chargeAim(
  ChargeOp op,
  SpanWidth widthOf,
  Point2 pointer, {
  required bool snaps,
}) {
  final count = op.charge.abs() > 1
      ? LabelSpan('${op.charge.abs()}', superscript: true)
      : null;
  return labelOutlineAim(
    op.label,
    op.anchor,
    widthOf,
    pointer,
    reach:
        ChargeLayout.labelGap +
        (op.circled ? ChargeLayout.circleRadius : ChargeLayout.signHalfSize),
    snaps: snaps,
    beside: count == null ? 0 : (ChargeLayout.countGap + widthOf(count)) / 2,
  );
}

/// Where a mark heading in [direction] from [anchor] first sits [clear] of
/// the label or the bare atom: the nearest distance out, found by doubling
/// until it's clear and then halving in. Charges, electron pairs and
/// radical dots are placed with it.
Point2 clearCentreAt(
  Point2 anchor,
  double direction,
  bool Function(Point2 centre) clear,
) {
  final towards = unitAt(direction);
  var low = 0.0;
  var high = AcsStyle.bondLength;
  // Nothing is clear in a direction that isn't a number, so the doubling
  // has to end by itself.
  for (var i = 0; i < 40 && !clear(anchor + towards * high); i++) {
    high *= 2;
  }
  for (var i = 0; i < 30; i++) {
    final middle = (low + high) / 2;
    if (clear(anchor + towards * middle)) {
      high = middle;
    } else {
      low = middle;
    }
  }
  return anchor + towards * high;
}

/// How far [points], standing for a mark [extent] across, stay from the
/// lines of [bonds] leaving [anchor]: the least distance from any point to
/// any bond's edge, less the extent.
double roomFromBonds(
  Point2 anchor,
  List<ChargeObstacle> bonds,
  List<Point2> points,
  double extent,
) {
  var room = double.infinity;
  for (final bond in bonds) {
    final end = anchor + unitAt(bond.direction) * AcsStyle.bondLength;
    for (final point in points) {
      room = math.min(
        room,
        distanceToSegment(point, anchor, end) - bond.halfWidth - extent,
      );
    }
  }
  return room;
}

/// How far [points], standing for a mark [extent] across, stay from
/// [boxes], such as a label's parts or the other marks beside the atom;
/// unbounded with no boxes.
double roomFromBoxes(List<LabelBox> boxes, List<Point2> points, double extent) {
  var room = double.infinity;
  for (final box in boxes) {
    for (final point in points) {
      room = math.min(room, _distanceToBox(box, point, 0) - extent);
    }
  }
  return room;
}

LabelBox boxBetween(Point2 topLeft, Point2 bottomRight) => (
  left: topLeft.x,
  top: topLeft.y,
  right: bottomRight.x,
  bottom: bottomRight.y,
);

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

/// A box on the page, as the parts of a label and the marks beside an atom
/// take up.
typedef LabelBox = ({double left, double top, double right, double bottom});

/// The boxes a charge or electron mark keeps clear of: [label]'s capitals
/// first, then each subscript, or just the atom at [anchor] without a
/// label. Kept apart, so a charge after hydrogens, as in CH₂⁺, sits over
/// the low subscript as close as after a capital.
List<LabelBox> labelBoxes(LabelOp? label, Point2 anchor, SpanWidth widthOf) {
  if (label == null || label.spans.isEmpty) {
    return [(left: anchor.x, top: anchor.y, right: anchor.x, bottom: anchor.y)];
  }
  final widths = [for (final span in label.spans) widthOf(span)];
  final lefts = spanLefts(label, widths, widthOf: widthOf);
  final halfCap = AcsStyle.fontSize * LabelLayout.capHeight / 2;
  final full = [
    for (final (i, span) in label.spans.indexed)
      if (!span.subscript) (left: lefts[i], right: lefts[i] + widths[i]),
  ];
  return [
    (
      left: full.isEmpty ? lefts.first : full.first.left,
      top: label.anchor.y - halfCap,
      right: full.isEmpty
          ? spansRight(lefts, widths)
          : full.map((box) => box.right).reduce(math.max),
      bottom: label.anchor.y + halfCap,
    ),
    for (final (i, span) in label.spans.indexed)
      if (span.subscript)
        (
          left: lefts[i],
          top:
              spanBaseline(label, span) -
              spanFontSize(span) * LabelLayout.capHeight,
          right: lefts[i] + widths[i],
          bottom: spanBaseline(label, span),
        ),
  ];
}

double _distanceToBoxes(
  List<LabelBox> boxes,
  Point2 centre,
  double countReach,
) => boxes
    .map((box) => _distanceToBox(box, centre, countReach))
    .reduce(math.min);

/// The distance between [box] and a charge whose sign is centred on
/// [centre], with its count reaching [countReach] further left, before
/// allowing for the sign's size.
double _distanceToBox(LabelBox box, Point2 centre, double countReach) {
  final dx = math.max(
    0.0,
    math.max(box.left - centre.x, centre.x - countReach - box.right),
  );
  final dy = math.max(0.0, math.max(box.top - centre.y, centre.y - box.bottom));
  return math.sqrt(dx * dx + dy * dy);
}

/// Straight out between the two bonds of an unlabelled atom, on their open
/// side, as above a chain's upper vertex or below its lower one. Otherwise
/// the direction closest to the upper right, after the label's capitals,
/// over the subscript as in NH₄⁺, where the charge keeps clear of the atom's
/// bonds. If there's no such direction, the one with the most room.
double _clearDirection(
  ChargeOp op,
  LabelBox box,
  List<LabelBox> marks,
  double extent,
  double countReach,
  Point2 Function(double direction) centreAt,
) {
  if (op.label == null && op.bonds.length == 2) {
    final between =
        unitAt(op.bonds.first.direction) + unitAt(op.bonds.last.direction);
    // A straight chain has no open side, so the charge goes above it.
    final outward = between.length < 1e-6
        ? -math.pi / 2
        : math.atan2(-between.y, -between.x);
    if (_room(op, marks, centreAt(outward), extent, countReach) >=
        ChargeLayout.bondGap) {
      return outward;
    }
  }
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
    final room = _room(op, marks, centreAt(direction), extent, countReach);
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

/// The boxes of the atom's electron pairs and radical electrons, which an
/// automatically placed charge keeps clear of. They're laid out without the
/// charge ([ChargeOp.marks]), so this can't come round to the charge again.
List<LabelBox> _markBoxes(ChargeOp op, SpanWidth widthOf) => [
  if (op.marks case final marks?)
    for (final shape in electronMarkShapes(marks, widthOf))
      boxBetween(shape.topLeft, shape.bottomRight),
];

/// How far the charge centred on [centre] stays from the nearest bond line
/// and from [marks], the electron pairs and radical electrons beside the
/// atom.
double _room(
  ChargeOp op,
  List<LabelBox> marks,
  Point2 centre,
  double extent,
  double countReach,
) {
  // Along the sign and its count, which sit side by side.
  final points = [
    centre,
    if (countReach > 0) ...[
      centre - Point2(extent + countReach / 2, 0),
      centre - Point2(extent + countReach, 0),
    ],
  ];
  return math.min(
    roomFromBonds(op.anchor, op.bonds, points, extent),
    roomFromBoxes(marks, points, extent),
  );
}

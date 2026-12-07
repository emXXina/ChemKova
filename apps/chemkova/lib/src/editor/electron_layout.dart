// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'charge_layout.dart';
import 'drawing.dart';
import 'geometry.dart';

/// Sizes of electron pairs in points. ACS settings leave them to the drawing
/// program, so the dots follow ChemDraw's look and the line the German
/// textbooks', about as long as the two dots span.
abstract final class ElectronLayout {
  static const dotRadius = 0.75;

  /// Between the centres of a pair's two dots.
  static const dotSpacing = 2.4;

  /// Half the length of a pair drawn as a line.
  static const lineHalfLength = 2.5;

  /// Between a pair and its atom's label.
  static const labelGap = 1.0;

  /// Between a pair and an atom drawn without a label, where only bonds
  /// meet.
  static const vertexGap = 3.0;

  /// Between an automatically placed pair and the bonds, the charge and the
  /// other pairs it keeps clear of.
  static const bondGap = 1.0;

  /// How far an automatically placed pair turns aside, in steps of
  /// [turnStep], to get clear of a charge placed by hand or another pair:
  /// all the way round, as a charge dragged onto its spot at a bare atom
  /// leaves no room nearer than the other side.
  static const maxTurn = math.pi;
  static const turnStep = 5 * math.pi / 180;
}

/// What one pair of an [ElectronPairsOp] draws, and where.
final class ElectronPairShape {
  ElectronPairShape._(
    this.centre,
    this.direction,
    this.ops,
    this.topLeft,
    this.bottomRight,
  );

  /// Between the two dots, or the middle of the line.
  final Point2 centre;

  /// From the atom towards the pair, in radians on the page.
  final double direction;

  /// Two dots, or one line, across [direction].
  final List<DrawOp> ops;

  final Point2 topLeft;
  final Point2 bottomRight;
}

/// Lays out [op]'s pairs, in their order, with label widths from [widthOf]:
/// the UI's font metrics for the screen and exports, or estimates for hit
/// testing.
///
/// Pairs placed by hand sit where their direction says, as far out as the
/// label or the bare atom needs. The others share out the open angles
/// between the bonds, the label's hydrogens and the pairs placed by hand,
/// as valence shell electron pairs do: one bond leaves one pair opposite
/// it and two at 120° on either side, as on a carbonyl oxygen, and the two
/// bonds of an ether's oxygen leave its pairs on the far side. A pair that
/// would then touch a charge placed by hand, or another pair, turns aside
/// until it's clear; a charge placed automatically keeps clear of the pairs
/// instead (`chargeShape`).
List<ElectronPairShape> electronPairShapes(
  ElectronPairsOp op,
  SpanWidth widthOf,
) {
  final boxes = labelBoxes(op.label, op.anchor, widthOf);
  final clearance = op.label == null
      ? ElectronLayout.vertexGap
      : ElectronLayout.labelGap;
  final half = op.lines
      ? ElectronLayout.lineHalfLength
      : ElectronLayout.dotSpacing / 2;
  final thickness = op.lines
      ? AcsStyle.lineWidth / 2
      : ElectronLayout.dotRadius;

  // Points along the pair, across its direction, which stand for it when
  // measuring how close it comes to anything.
  List<Point2> samples(Point2 centre, double direction) {
    final along = unitAt(direction).perpendicular;
    return [
      for (final at in const [-1.0, -0.5, 0.0, 0.5, 1.0])
        centre + along * (half * at),
    ];
  }

  Point2 centreAt(double direction) => clearCentreAt(
    op.anchor,
    direction,
    (centre) =>
        roomFromBoxes(boxes, samples(centre, direction), thickness) >=
        clearance,
  );

  final charge = op.charge == null ? null : chargeShape(op.charge!, widthOf);
  // The charge, where it's fixed, and then each pair as it's placed.
  final marks = <LabelBox>[
    if (charge != null) boxBetween(charge.topLeft, charge.bottomRight),
  ];

  ElectronPairShape shapeAt(double direction) {
    final centre = centreAt(direction);
    final points = samples(centre, direction);
    final along = unitAt(direction).perpendicular;
    final List<DrawOp> ops = op.lines
        ? [LineOp(centre - along * half, centre + along * half)]
        : [
            _dot(centre - along * (ElectronLayout.dotSpacing / 2)),
            _dot(centre + along * (ElectronLayout.dotSpacing / 2)),
          ];
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final point in points) {
      left = math.min(left, point.x - thickness);
      top = math.min(top, point.y - thickness);
      right = math.max(right, point.x + thickness);
      bottom = math.max(bottom, point.y + thickness);
    }
    return ElectronPairShape._(
      centre,
      direction,
      ops,
      Point2(left, top),
      Point2(right, bottom),
    );
  }

  bool clearAt(double direction) {
    final points = samples(centreAt(direction), direction);
    return roomFromBonds(op.anchor, op.bonds, points, thickness) >=
            ElectronLayout.bondGap &&
        roomFromBoxes(marks, points, thickness) >= ElectronLayout.bondGap;
  }

  /// [direction], or the nearest direction turned aside from it where the
  /// pair is clear of the bonds, the charge and the pairs placed so far.
  double clearDirection(double direction) {
    if (clearAt(direction)) return direction;
    for (
      var turn = ElectronLayout.turnStep;
      turn <= ElectronLayout.maxTurn + 1e-9;
      turn += ElectronLayout.turnStep
    ) {
      for (final side in const [1, -1]) {
        final turned = direction + side * turn;
        if (clearAt(turned)) return turned;
      }
    }
    return direction;
  }

  final shapes = List<ElectronPairShape?>.filled(op.directions.length, null);
  // Pairs placed by hand go first, so the others keep clear of them.
  for (final (i, direction) in op.directions.indexed) {
    if (direction == null) continue;
    final shape = shapeAt(direction);
    shapes[i] = shape;
    marks.add(boxBetween(shape.topLeft, shape.bottomRight));
  }
  final automatic = spreadDirections(
    [
      for (final bond in op.bonds) bond.direction,
      ...op.blocked,
      for (final direction in op.directions) ?direction,
    ],
    op.directions.where((direction) => direction == null).length,
  );
  var next = 0;
  for (final (i, direction) in op.directions.indexed) {
    if (direction != null) continue;
    final shape = shapeAt(clearDirection(automatic[next++]));
    shapes[i] = shape;
    marks.add(boxBetween(shape.topLeft, shape.bottomRight));
  }
  return [for (final shape in shapes) shape!];
}

/// A filled dot: a polygon, which every export draws alike.
PolygonOp _dot(Point2 centre) => PolygonOp([
  for (var i = 0; i < 16; i++)
    centre + unitAt(2 * math.pi * i / 16) * ElectronLayout.dotRadius,
]);

/// [count] directions in radians on the page, shared out over the angles
/// between the [taken] directions, as valence shell electron pairs are:
/// each gap gets its share of them by its size, the largest remainders
/// rounding up, spread evenly inside it. With nothing taken, they go
/// evenly round from straight up.
List<double> spreadDirections(List<double> taken, int count) {
  const up = -math.pi / 2;
  const turn = 2 * math.pi;
  if (count == 0) return const [];
  if (taken.isEmpty) {
    return [for (var i = 0; i < count; i++) up + turn * i / count];
  }
  final sorted = [for (final direction in taken) direction % turn]..sort();
  final gaps = <({double start, double size})>[];
  for (final (i, start) in sorted.indexed) {
    final next = i + 1 < sorted.length ? sorted[i + 1] : sorted.first + turn;
    if (next - start > 1e-9) gaps.add((start: start, size: next - start));
  }
  if (gaps.isEmpty) gaps.add((start: sorted.first, size: turn));
  final shares = [for (final gap in gaps) count * gap.size / turn];
  final counts = [for (final share in shares) share.floor()];
  var left = count - counts.reduce((a, b) => a + b);
  // How far a gap's middle is from straight up, to break ties towards it.
  double fromUp(int i) {
    final middle = (gaps[i].start + gaps[i].size / 2 - up) % turn;
    return math.min(middle, turn - middle);
  }

  final byRemainder = [for (var i = 0; i < gaps.length; i++) i]
    ..sort((a, b) {
      final remainder = (shares[b] - counts[b]).compareTo(
        shares[a] - counts[a],
      );
      if (remainder != 0) return remainder;
      final size = gaps[b].size.compareTo(gaps[a].size);
      if (size != 0) return size;
      return fromUp(a).compareTo(fromUp(b));
    });
  for (final i in byRemainder) {
    if (left == 0) break;
    counts[i]++;
    left--;
  }
  return [
    for (final (i, gap) in gaps.indexed)
      for (var j = 0; j < counts[i]; j++)
        gap.start + gap.size * (j + 1) / (counts[i] + 1),
  ];
}

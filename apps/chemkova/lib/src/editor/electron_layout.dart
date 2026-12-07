// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'charge_layout.dart';
import 'drawing.dart';
import 'geometry.dart';

/// Sizes of electron pairs and radical dots in points. ACS settings leave
/// them to the drawing program, so the dots follow ChemDraw's look and the
/// line the German textbooks', about as long as the two dots span.
abstract final class ElectronLayout {
  static const dotRadius = 0.75;

  /// Between the centres of a pair's two dots.
  static const dotSpacing = 2.4;

  /// Half the length of a pair drawn as a line.
  static const lineHalfLength = 2.5;

  /// Between a mark and its atom's label.
  static const labelGap = 1.0;

  /// Between a mark and an atom drawn without a label, where only bonds
  /// meet.
  static const vertexGap = 3.0;

  /// Between an automatically placed mark and the bonds, the charge and the
  /// other marks it keeps clear of.
  static const bondGap = 1.0;

  /// How far an automatically placed mark turns aside, in steps of
  /// [turnStep], to get clear of a charge placed by hand or another mark:
  /// all the way round, as a charge dragged onto its spot at a bare atom
  /// leaves no room nearer than the other side.
  static const maxTurn = math.pi;
  static const turnStep = 5 * math.pi / 180;
}

/// What one mark of an [ElectronMarksOp] draws, and where.
final class ElectronMarkShape {
  ElectronMarkShape._(
    this.centre,
    this.direction,
    this.ops,
    this.topLeft,
    this.bottomRight,
  );

  /// Between a pair's two dots, the middle of its line, or the radical's
  /// dot.
  final Point2 centre;

  /// From the atom towards the mark, in radians on the page.
  final double direction;

  /// Two dots or one line across [direction] for a pair, or one dot for a
  /// radical electron.
  final List<DrawOp> ops;

  final Point2 topLeft;
  final Point2 bottomRight;
}

/// Lays out [op]'s marks, in their order, with label widths from [widthOf]:
/// the UI's font metrics for the screen and exports, or estimates for hit
/// testing.
///
/// Marks placed by hand sit where their direction says, as far out as the
/// label or the bare atom needs. The others share out the open angles
/// between the bonds and the label's hydrogens, as valence shell electron
/// pairs do: one bond leaves one pair opposite it and two at 120° on either
/// side, as on a carbonyl oxygen, and the two bonds of an ether's oxygen
/// leave its pairs on the far side. The angles are shared out among all the
/// marks, each keeping its own, so one dragged away leaves the others where
/// they were and they never make way for it; a mark that would touch the
/// charge inside a delocalised system, or another automatically placed
/// mark, turns aside until it's clear. The charge keeps clear of the marks
/// (`chargeShape`).
List<ElectronMarkShape> electronMarkShapes(
  ElectronMarksOp op,
  SpanWidth widthOf,
) {
  final boxes = labelBoxes(op.label, op.anchor, widthOf);
  final clearance = op.label == null
      ? ElectronLayout.vertexGap
      : ElectronLayout.labelGap;
  final pairHalf = op.lines
      ? ElectronLayout.lineHalfLength
      : ElectronLayout.dotSpacing / 2;
  final pairThickness = op.lines
      ? AcsStyle.lineWidth / 2
      : ElectronLayout.dotRadius;

  double thickness(bool single) =>
      single ? ElectronLayout.dotRadius : pairThickness;

  // Points along the mark, across its direction, which stand for it when
  // measuring how close it comes to anything: a single dot is its centre.
  List<Point2> samples(Point2 centre, double direction, bool single) {
    if (single) return [centre];
    final along = unitAt(direction).perpendicular;
    return [
      for (final at in const [-1.0, -0.5, 0.0, 0.5, 1.0])
        centre + along * (pairHalf * at),
    ];
  }

  Point2 centreAt(double direction, bool single) => clearCentreAt(
    op.anchor,
    direction,
    (centre) =>
        roomFromBoxes(
          boxes,
          samples(centre, direction, single),
          thickness(single),
        ) >=
        clearance,
  );

  final charge = op.charge == null ? null : chargeShape(op.charge!, widthOf);
  // The charge, where it's fixed, and then each automatically placed mark.
  final placed = <LabelBox>[
    if (charge != null) boxBetween(charge.topLeft, charge.bottomRight),
  ];

  ElectronMarkShape shapeAt(double direction, bool single) {
    final centre = centreAt(direction, single);
    final points = samples(centre, direction, single);
    final along = unitAt(direction).perpendicular;
    final extent = thickness(single);
    final List<DrawOp> ops = single
        ? [_dot(centre)]
        : op.lines
        ? [LineOp(centre - along * pairHalf, centre + along * pairHalf)]
        : [
            _dot(centre - along * (ElectronLayout.dotSpacing / 2)),
            _dot(centre + along * (ElectronLayout.dotSpacing / 2)),
          ];
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final point in points) {
      left = math.min(left, point.x - extent);
      top = math.min(top, point.y - extent);
      right = math.max(right, point.x + extent);
      bottom = math.max(bottom, point.y + extent);
    }
    return ElectronMarkShape._(
      centre,
      direction,
      ops,
      Point2(left, top),
      Point2(right, bottom),
    );
  }

  bool clearAt(double direction, bool single) {
    final points = samples(centreAt(direction, single), direction, single);
    final extent = thickness(single);
    return roomFromBonds(op.anchor, op.bonds, points, extent) >=
            ElectronLayout.bondGap &&
        roomFromBoxes(placed, points, extent) >= ElectronLayout.bondGap;
  }

  /// [direction], or the nearest direction turned aside from it where the
  /// mark is clear of the bonds, the charge and the automatically placed
  /// marks so far.
  double clearDirection(double direction, bool single) {
    if (clearAt(direction, single)) return direction;
    for (
      var turn = ElectronLayout.turnStep;
      turn <= ElectronLayout.maxTurn + 1e-9;
      turn += ElectronLayout.turnStep
    ) {
      for (final side in const [1, -1]) {
        final turned = direction + side * turn;
        if (clearAt(turned, single)) return turned;
      }
    }
    return direction;
  }

  final automatic = spreadDirections(
    [for (final bond in op.bonds) bond.direction, ...op.blocked],
    op.marks.length,
  );
  final shapes = <ElectronMarkShape>[];
  for (final (i, mark) in op.marks.indexed) {
    final direction = mark.direction;
    if (direction != null) {
      shapes.add(shapeAt(direction, mark.single));
      continue;
    }
    final shape = shapeAt(
      clearDirection(automatic[i], mark.single),
      mark.single,
    );
    shapes.add(shape);
    placed.add(boxBetween(shape.topLeft, shape.bottomRight));
  }
  return shapes;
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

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

  /// How near the middle of a letter, along the label, a mark dragged above
  /// or below it snaps there.
  static const letterSnap = 2.0;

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
/// label or the bare atom needs. Beside a label of several parts, such as
/// NH₂ or PPh₃, they go round its outline instead, lying along it: level
/// above and below, upright at its ends, turning round its corners. The
/// others share out the open angles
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

  // Only marks placed by hand need it, which few atoms have.
  late final outline = _outlineOf(op.label, boxes, widthOf);

  // The letter the atom is written with, along the label, for a mark
  // placed by itself above or below it at [x]: the lead part's first
  // letter, or its last where the label reads towards its atom, as the P
  // of PPh₃ and of Ph₃P, and otherwise the letter nearest.
  double atomLetter(double x) {
    final after = op.blocked.contains(0.0);
    final before = op.blocked.contains(math.pi);
    final lead = outline!.leadLetters;
    if (lead.isNotEmpty && after != before) {
      return after ? lead.first : lead.last;
    }
    var nearest = x;
    var least = double.infinity;
    for (final letter in outline.letters) {
      if ((letter - x).abs() < least) {
        least = (letter - x).abs();
        nearest = letter;
      }
    }
    return nearest;
  }

  // Where a mark in [direction] goes beside a label's outline, and which
  // way it faces there: straight out from the outline, moved out further
  // where a subscript hangs lower, and with [atAtom] above or below the
  // atom's letter rather than wherever the direction meets the label's
  // top or bottom. Null without an outline.
  (Point2, double)? alongOutline(
    double direction,
    bool single, {
    bool atAtom = false,
  }) {
    final box = outline?.box;
    if (box == null) return null;
    final reach = clearance + thickness(single);
    var onOutline = clearCentreAt(
      op.anchor,
      direction,
      (centre) => roomFromBoxes([box], [centre], 0) >= reach,
    );
    if (atAtom && onOutline.x >= box.left && onOutline.x <= box.right) {
      onOutline = Point2(atomLetter(onOutline.x), onOutline.y);
    }
    final out = onOutline - _nearestIn(box, onOutline);
    if (!(out.length > 1e-9)) return null;
    final facing = out.angle;
    return (
      clearCentreAt(
        onOutline,
        facing,
        (centre) =>
            roomFromBoxes(
              boxes,
              samples(centre, facing, single),
              thickness(single),
            ) >=
            clearance,
      ),
      facing,
    );
  }

  // A mark placed by hand goes out along its direction, or along a label's
  // outline.
  (Point2, double) byHand(double direction, bool single) =>
      alongOutline(direction, single) ??
      (centreAt(direction, single), direction);

  // A mark placed by itself goes out along its direction too. Only a label
  // without bonds has it along its outline, at the atom's letter, as its
  // atom may sit between two letters, as in the middle of the PPh of PPh₃,
  // where marks across their directions stood slanted between the P's.
  (Point2, double) byItself(double direction, bool single) =>
      (op.bonds.isEmpty
          ? alongOutline(direction, single, atAtom: true)
          : null) ??
      (centreAt(direction, single), direction);

  final charge = op.charge == null ? null : chargeShape(op.charge!, widthOf);
  // The charge, where it's fixed, and then each automatically placed mark.
  final placed = <LabelBox>[
    if (charge != null) boxBetween(charge.topLeft, charge.bottomRight),
  ];

  ElectronMarkShape shapeAt(Point2 centre, double direction, bool single) {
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
    final (centre, facing) = byItself(direction, single);
    final points = samples(centre, facing, single);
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
      final (centre, facing) = byHand(direction, mark.single);
      shapes.add(shapeAt(centre, facing, mark.single));
      continue;
    }
    final (centre, facing) = byItself(
      clearDirection(automatic[i], mark.single),
      mark.single,
    );
    final shape = shapeAt(centre, facing, mark.single);
    shapes.add(shape);
    placed.add(boxBetween(shape.topLeft, shape.bottomRight));
  }
  return shapes;
}

/// Where on the page a mark of [op] dragged by hand goes for the pointer at
/// [pointer], with label widths from [widthOf] ([labelOutlineAim]). A
/// [single] dot keeps another distance than a pair.
Point2? electronMarkAim(
  ElectronMarksOp op,
  SpanWidth widthOf,
  Point2 pointer, {
  required bool single,
  required bool snaps,
}) => labelOutlineAim(
  op.label,
  op.anchor,
  widthOf,
  pointer,
  reach:
      ElectronLayout.labelGap +
      (single || !op.lines ? ElectronLayout.dotRadius : AcsStyle.lineWidth / 2),
  snaps: snaps,
);

/// Where on the page a charge, electron pair or radical dot dragged by hand
/// beside [label], whose atom is at [anchor], goes for the pointer at
/// [pointer], its middle [reach] from the label: the place on the label's
/// outline nearest the pointer, so it follows the pointer along a long
/// label, and with [snaps] the middle of a letter it's above or below
/// within [ElectronLayout.letterSnap], [beside] to its right, as a charge
/// with a count before its sign is. Null where it turns round its atom
/// instead, beside a bare atom or a label of one part.
Point2? labelOutlineAim(
  LabelOp? label,
  Point2 anchor,
  SpanWidth widthOf,
  Point2 pointer, {
  required double reach,
  required bool snaps,
  double beside = 0,
}) {
  final outline = _outlineOf(
    label,
    labelBoxes(label, anchor, widthOf),
    widthOf,
  );
  if (outline == null) return null;
  final box = outline.box;
  final nearest = _nearestIn(box, pointer);
  final out = pointer - nearest;
  final Point2 aim;
  if (out.length > 1e-9) {
    aim = nearest + out.unit * reach;
  } else {
    // Inside the label, it's out from the atom past the pointer.
    final towards = pointer - anchor;
    if (towards.length < 1e-9) return null;
    aim = clearCentreAt(
      anchor,
      towards.angle,
      (centre) => roomFromBoxes([box], [centre], 0) >= reach,
    );
  }
  if (!snaps || aim.x < box.left || aim.x > box.right) return aim;
  for (final letter in outline.letters) {
    if ((aim.x - beside - letter).abs() <= ElectronLayout.letterSnap) {
      return Point2(letter + beside, aim.y);
    }
  }
  return aim;
}

/// What marks placed by hand go round beside [label], whose [boxes] are
/// [labelBoxes]: its capitals' box, and the middle of each of its letters,
/// a capital with its small letters, along it, with those of its lead part
/// apart. Null without a label or for
/// one of a single part, which they turn round as round a bare atom.
({LabelBox box, List<double> letters, List<double> leadLetters})? _outlineOf(
  LabelOp? label,
  List<LabelBox> boxes,
  SpanWidth widthOf,
) {
  if (label == null || label.spans.isEmpty) return null;
  final lefts = spanLefts(label, [
    for (final span in label.spans) widthOf(span),
  ], widthOf: widthOf);
  final letters = <double>[];
  final leadLetters = <double>[];
  for (final (i, span) in label.spans.indexed) {
    if (span.small) continue;
    for (final part in RegExp('[A-Z][a-z]*').allMatches(span.text)) {
      final before = part.start == 0
          ? 0.0
          : widthOf(span.withText(span.text.substring(0, part.start)));
      final middle = lefts[i] + before + widthOf(span.withText(part[0]!)) / 2;
      letters.add(middle);
      if (i == label.leadIndex && !label.centred) leadLetters.add(middle);
    }
  }
  if (label.spans.length < 2 && letters.length < 2) return null;
  return (box: boxes.first, letters: letters, leadLetters: leadLetters);
}

/// The point of [box] nearest to [point], which is [point] inside it.
Point2 _nearestIn(LabelBox box, Point2 point) => Point2(
  point.x.clamp(box.left, box.right).toDouble(),
  point.y.clamp(box.top, box.bottom).toDouble(),
);

/// A filled dot: a polygon, which every export draws alike.
PolygonOp _dot(Point2 centre) => dotOp(centre, ElectronLayout.dotRadius);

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

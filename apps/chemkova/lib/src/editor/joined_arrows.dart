// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'attached_texts.dart';
import 'coordinates.dart';
import 'geometry.dart';

abstract final class JoinedArrowLayout {
  /// From the box of a structure, with its labels, to the end of an arrow
  /// joining it, along the arrow.
  static const gap = AcsStyle.bondLength;

  /// How far from a structure's box an arrow's end still joins it.
  static const reach = 2 * AcsStyle.bondLength;
}

/// The middle of [box] and how far a line from there in direction [d], a
/// unit vector, runs before it leaves the box.
(Point2, double) _middleAndExit(Box box, Point2 d) {
  final middle = (box.topLeft + box.bottomRight) * 0.5;
  final half = (box.bottomRight - box.topLeft) * 0.5;
  final exits = [
    if (d.x.abs() > 1e-9) half.x / d.x.abs(),
    if (d.y.abs() > 1e-9) half.y / d.y.abs(),
  ];
  return (middle, exits.reduce(math.min));
}

/// The atoms and box of the structure of [atomId], or null when it's gone.
({Set<int> atoms, Box box})? _structure(Molecule molecule, int? atomId) {
  if (atomId == null || !molecule.atoms.containsKey(atomId)) return null;
  final atoms = structureOf(molecule, atomId);
  return (atoms: atoms, box: structureBox(molecule, atoms));
}

/// The middle of the structure of [atomId] on the page, its box with
/// labels, or null when it's gone.
Point2? structureMiddle(Molecule molecule, int atomId) {
  final box = _structure(molecule, atomId)?.box;
  return box == null ? null : (box.topLeft + box.bottomRight) * 0.5;
}

/// [document] with every arrow that joins structures between them: on the
/// line through the middles of their boxes, with labels but without
/// captions, so it sits at their middle height when they stand side by
/// side, with its ends [JoinedArrowLayout.gap] from them. An arrow joining
/// a structure at one end only keeps its direction and length, its line
/// through that structure's middle. The document itself when everything
/// is in place already.
Document laidOutJoinedArrows(Document document) {
  final molecule = document.molecule;
  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    final from = _structure(molecule, arrow.fromAtom);
    var to = _structure(molecule, arrow.toAtom);
    if (to != null && from != null && from.atoms.contains(arrow.toAtom)) {
      to = null;
    }
    if (from == null && to == null) continue;
    final tail = modelToPage(arrow.tail);
    final head = modelToPage(arrow.head);
    final length = tail.distanceTo(head);
    if (length == 0) continue;
    var d = (head - tail) * (1 / length);
    final Point2 placedTail;
    final Point2 placedHead;
    if (from != null && to != null) {
      final between =
          (to.box.topLeft + to.box.bottomRight) * 0.5 -
          (from.box.topLeft + from.box.bottomRight) * 0.5;
      if (between.length > 1e-9) d = between * (1 / between.length);
      final (fromMiddle, fromExit) = _middleAndExit(from.box, d);
      final (toMiddle, toExit) = _middleAndExit(to.box, d * -1);
      final start = fromMiddle + d * (fromExit + JoinedArrowLayout.gap);
      final end = toMiddle - d * (toExit + JoinedArrowLayout.gap);
      // Structures too close for the gaps still get an arrow that can be
      // seen, centred between them.
      final room = (end - start).dot(d);
      if (room >= ArrowLayout.minLength) {
        (placedTail, placedHead) = (start, end);
      } else {
        final centre = (start + end) * 0.5;
        final half = d * (ArrowLayout.minLength / 2);
        (placedTail, placedHead) = (centre - half, centre + half);
      }
    } else if (from != null) {
      final (middle, exit) = _middleAndExit(from.box, d);
      placedTail = middle + d * (exit + JoinedArrowLayout.gap);
      placedHead = placedTail + d * length;
    } else {
      final (middle, exit) = _middleAndExit(to!.box, d * -1);
      placedHead = middle - d * (exit + JoinedArrowLayout.gap);
      placedTail = placedHead - d * length;
    }
    if (placedTail.distanceTo(tail) < 1e-6 &&
        placedHead.distanceTo(head) < 1e-6) {
      continue;
    }
    result = result.replaceArrow(
      id,
      arrow.copyWith(
        tail: pageToModel(placedTail),
        head: pageToModel(placedHead),
      ),
    );
  }
  return result;
}

/// The atom of the structure that the end of [arrow] at [end], pointing
/// on in direction [d], joins, or null: the structure lies beyond that end
/// (behind the tail or ahead of the head), the arrow's line passes through
/// its box, and the end is no further than [JoinedArrowLayout.reach] from
/// it. The nearest wins. [excluded] atoms, such as the legend's fragments,
/// join none.
int? _joinedAt(
  Molecule molecule,
  Point2 end,
  Point2 d,
  Set<int> excluded, {
  int? not,
}) {
  final n = Point2(d.y, -d.x);
  final seen = <int>{};
  int? nearest;
  var nearestDistance = double.infinity;
  for (final atomId in molecule.atoms.keys) {
    if (seen.contains(atomId) || excluded.contains(atomId)) continue;
    final atoms = structureOf(molecule, atomId);
    seen.addAll(atoms);
    if (not != null && atoms.contains(not)) continue;
    final box = structureBox(molecule, atoms);
    final middle = (box.topLeft + box.bottomRight) * 0.5;
    final half = (box.bottomRight - box.topLeft) * 0.5;
    final along = (middle - end).dot(d);
    if (along <= 0) continue;
    final across = (middle - end).dot(n);
    if (across.abs() > n.x.abs() * half.x + n.y.abs() * half.y) continue;
    final distance = along - (d.x.abs() * half.x + d.y.abs() * half.y);
    if (distance > JoinedArrowLayout.reach) continue;
    if (distance < nearestDistance) {
      nearestDistance = distance;
      nearest = atoms.reduce(math.min);
    }
  }
  return nearest;
}

/// [document] with arrows [arrowIds] joining the structures where they
/// are, as [_joinedAt] finds them at either end, or joining none when
/// [joins] is false, as with Shift. Arrows that still join the same
/// structures keep their atoms.
Document withArrowsJoinedWhereDropped(
  Document document,
  Iterable<int> arrowIds, {
  bool joins = true,
  Set<int> excluded = const {},
}) {
  final molecule = document.molecule;
  var result = document;
  for (final id in arrowIds) {
    final arrow = result.arrows[id];
    if (arrow == null) continue;
    int? from;
    int? to;
    final tail = modelToPage(arrow.tail);
    final head = modelToPage(arrow.head);
    final length = tail.distanceTo(head);
    if (joins && length > 0) {
      final d = (head - tail) * (1 / length);
      from = _joinedAt(molecule, tail, d * -1, excluded);
      to = _joinedAt(molecule, head, d, excluded, not: from);
    }
    int? kept(int? found, int? current) =>
        found != null &&
            current != null &&
            molecule.atoms.containsKey(current) &&
            structureOf(molecule, found).contains(current)
        ? current
        : found;
    from = kept(from, arrow.fromAtom);
    to = kept(to, arrow.toAtom);
    if (from == arrow.fromAtom && to == arrow.toAtom) continue;
    result = result.replaceArrow(id, arrow.joining(from, to));
  }
  return result;
}

/// [document] after a change from [before], with arrows whose joined atom
/// is gone given another atom of its structure in [before], or joining
/// none there once none of it is left, and joining one structure at both
/// ends, as when the two are bonded, no longer joining it at the head.
Document withLiveJoinedArrows(Document before, Document document) {
  final molecule = document.molecule;
  int? live(int? atomId) {
    if (atomId == null || molecule.atoms.containsKey(atomId)) return atomId;
    if (!before.molecule.atoms.containsKey(atomId)) return null;
    final left = structureOf(
      before.molecule,
      atomId,
    ).where(molecule.atoms.containsKey);
    return left.isEmpty ? null : left.reduce(math.min);
  }

  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    final from = live(arrow.fromAtom);
    var to = live(arrow.toAtom);
    if (from != null &&
        to != null &&
        structureOf(molecule, from).contains(to)) {
      to = null;
    }
    if (from == arrow.fromAtom && to == arrow.toAtom) continue;
    result = result.replaceArrow(id, arrow.joining(from, to));
  }
  return result;
}

/// How far to shift the atoms [moving], once [placed], in molfile
/// coordinates, so that a structure among them lines up with the structure
/// at the other end of an arrow joining both, which stays: the line
/// between their middles in a 15° step, such as level, so the arrow is
/// too. Only whole structures moved count, as a structure partly moved
/// changes shape. The nearest such shift within [distance], or null.
Point2? joinedArrowShift(
  Document document,
  Point2 Function(Point2) placed,
  Set<int> moving,
  double distance,
) {
  final molecule = document.molecule;
  Point2? middleOf(int atomId) => switch (structureMiddle(molecule, atomId)) {
    final middle? => pageToModel(middle),
    null => null,
  };
  Point2? best;
  var nearest = distance;
  for (final arrow in document.arrows.values) {
    final from = arrow.fromAtom;
    final to = arrow.toAtom;
    if (from == null || to == null) continue;
    for (final (moved, fixed) in [(from, to), (to, from)]) {
      if (!molecule.atoms.containsKey(moved) ||
          !molecule.atoms.containsKey(fixed) ||
          !structureOf(molecule, moved).every(moving.contains) ||
          structureOf(molecule, fixed).any(moving.contains)) {
        continue;
      }
      final anchor = middleOf(fixed)!;
      final middle = placed(middleOf(moved)!);
      final pointing = middle - anchor;
      if (pointing.length == 0) continue;
      const step = math.pi / 12;
      final angle = (pointing.angle / step).round() * step;
      final shift =
          anchor + unitAt(angle) * pointing.dot(unitAt(angle)) - middle;
      if (shift.length < nearest) {
        nearest = shift.length;
        best = shift;
      }
    }
  }
  return best;
}

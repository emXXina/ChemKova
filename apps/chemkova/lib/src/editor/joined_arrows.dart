// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'attached_texts.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'renderer.dart';

abstract final class JoinedArrowLayout {
  /// From the atoms, labels and bonds of a structure to the end of an
  /// arrow joining it.
  static const gap = AcsStyle.bondLength;

  /// How far beside an arrow's line parts of a structure count for [gap],
  /// so a slanted arrow isn't kept off by a corner of the structure's box
  /// that nothing is drawn in.
  static const corridor = AcsStyle.bondLength;

  /// From a caption whose line the arrow crosses to the arrow's end, less
  /// than [gap] as a text's box already has room around its letters.
  static const captionGap = 0.5 * AcsStyle.bondLength;

  /// How far from a structure's box an arrow's end still joins it.
  static const reach = 2 * AcsStyle.bondLength;
}

typedef _Structure = ({Set<int> atoms, Box box, List<Box> captions});

/// The structure of [atomId] in [document], with its box with labels and
/// its captions' boxes, or null when it's gone.
_Structure? _structure(Document document, int? atomId, SpanWidth widthOf) {
  final molecule = document.molecule;
  if (atomId == null || !molecule.atoms.containsKey(atomId)) return null;
  final atoms = structureOf(molecule, atomId);
  return (
    atoms: atoms,
    box: structureBox(molecule, atoms),
    captions: [
      for (final MapEntry(key: id, value: text) in document.texts.entries)
        if (atoms.contains(text.captionOf))
          _boxOf(textBounds(renderText(id, text), widthOf)),
    ],
  );
}

Box _boxOf((Point2, Point2) bounds) =>
    (topLeft: bounds.$1, bottomRight: bounds.$2);

/// The middle of [structure]'s box and how far from there in direction
/// [d], a unit vector, an arrow's end goes: [JoinedArrowLayout.gap] clear
/// of its atoms, labels and bonds, or [JoinedArrowLayout.captionGap] past
/// every caption its line crosses if that's further, so an arrow down from
/// a structure starts below its captions, while one beside it isn't kept
/// off by captions underneath.
(Point2, double) _middleAndEnd(
  Molecule molecule,
  _Structure structure,
  Point2 d,
) {
  final box = structure.box;
  final middle = (box.topLeft + box.bottomRight) * 0.5;
  var end =
      _clearOf(molecule, structure.atoms, middle, d) ??
      _farExit(box, middle, d)! + JoinedArrowLayout.gap;
  for (final caption in structure.captions) {
    if (_farExit(caption, middle, d) case final far?) {
      end = math.max(end, far + JoinedArrowLayout.captionGap);
    }
  }
  return (middle, end);
}

/// How far a line from [from] in direction [d], a unit vector, runs until
/// it's [JoinedArrowLayout.gap] past the furthest part of [atoms]' boxes,
/// with labels, and their bonds within [JoinedArrowLayout.corridor] of it,
/// or null when nothing ahead is that near. Measured from the drawing
/// rather than its box, as a slanted line leaves a large structure's box
/// at a corner far from any of it.
double? _clearOf(Molecule molecule, Set<int> atoms, Point2 from, Point2 d) {
  var last = double.negativeInfinity;
  void take(List<Point2> shape) {
    final t = _furthestNear(shape, from, d, JoinedArrowLayout.corridor);
    if (t != null) last = math.max(last, t);
  }

  for (final id in atoms) {
    final (:topLeft, :bottomRight) = atomBox(molecule, id);
    take([
      topLeft,
      Point2(bottomRight.x, topLeft.y),
      bottomRight,
      Point2(topLeft.x, bottomRight.y),
    ]);
    for (final bondId in molecule.bondIdsOf(id)) {
      final bond = molecule.bonds[bondId]!;
      if (bond.begin != id) continue;
      take([
        modelToPage(molecule.atoms[bond.begin]!.position),
        modelToPage(molecule.atoms[bond.end]!.position),
      ]);
    }
  }
  return last > 0 ? last + JoinedArrowLayout.gap : null;
}

/// How far along a line from [from] in direction [d], a unit vector, the
/// furthest point of [shape], a convex polygon or a segment, within
/// [width] of the line lies, or null when none is. That's one of its
/// corners within [width], or where a side crosses the edge of that band.
double? _furthestNear(
  List<Point2> shape,
  Point2 from,
  Point2 d,
  double width,
) {
  final n = d.perpendicular;
  var furthest = double.negativeInfinity;
  for (var i = 0; i < shape.length; i++) {
    final (a, b) = (shape[i] - from, shape[(i + 1) % shape.length] - from);
    final (acrossA, acrossB) = (a.dot(n), b.dot(n));
    if (acrossA.abs() <= width) furthest = math.max(furthest, a.dot(d));
    for (final edge in [width, -width]) {
      if ((acrossA - edge) * (acrossB - edge) >= 0) continue;
      final t = (edge - acrossA) / (acrossB - acrossA);
      furthest = math.max(furthest, (a + (b - a) * t).dot(d));
    }
  }
  return furthest.isFinite ? furthest : null;
}

/// How far a line from [from] in direction [d] runs until it leaves [box],
/// or null when it misses it.
double? _farExit(Box box, Point2 from, Point2 d) {
  var near = 0.0;
  var far = double.infinity;
  for (final (start, low, high, step) in [
    (from.x, box.topLeft.x, box.bottomRight.x, d.x),
    (from.y, box.topLeft.y, box.bottomRight.y, d.y),
  ]) {
    if (step.abs() < 1e-9) {
      if (start < low || start > high) return null;
      continue;
    }
    final (a, b) = ((low - start) / step, (high - start) / step);
    near = math.max(near, math.min(a, b));
    far = math.min(far, math.max(a, b));
  }
  return far >= near ? far : null;
}

/// The middle of the structure of [atomId] on the page, its box with
/// labels, or null when it's gone.
Point2? structureMiddle(Molecule molecule, int atomId) {
  if (!molecule.atoms.containsKey(atomId)) return null;
  final box = structureBox(molecule, structureOf(molecule, atomId));
  return (box.topLeft + box.bottomRight) * 0.5;
}

/// [document] with every arrow that joins structures between them: on the
/// line through the middles of their boxes, with labels but without
/// captions, so it sits at their middle height when they stand side by
/// side, with its ends [JoinedArrowLayout.gap] clear of them. An arrow
/// joining a structure at one end only keeps its direction and length,
/// its line through that structure's middle. Ends clear the captions
/// their line crosses. The document itself when everything is in place
/// already.
Document laidOutJoinedArrows(Document document, SpanWidth widthOf) {
  final molecule = document.molecule;
  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    final from = _structure(document, arrow.fromAtom, widthOf);
    var to = _structure(document, arrow.toAtom, widthOf);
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
      final (fromMiddle, fromEnd) = _middleAndEnd(molecule, from, d);
      final (toMiddle, toEnd) = _middleAndEnd(molecule, to, d * -1);
      final start = fromMiddle + d * fromEnd;
      final end = toMiddle - d * toEnd;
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
      final (middle, end) = _middleAndEnd(molecule, from, d);
      placedTail = middle + d * end;
      placedHead = placedTail + d * length;
    } else {
      final (middle, end) = _middleAndEnd(molecule, to!, d * -1);
      placedHead = middle - d * end;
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

/// [document] with arrows [arrowIds] that join two structures but were
/// turned or reflected to point back from the second to the first joining
/// them the other way round, so the layout flips them rather than turning
/// them back.
Document withJoinedArrowsFacing(Document document, Iterable<int> arrowIds) {
  final molecule = document.molecule;
  var result = document;
  for (final id in arrowIds) {
    final arrow = document.arrows[id];
    final (from, to) = (arrow?.fromAtom, arrow?.toAtom);
    if (arrow == null || from == null || to == null) continue;
    final (fromMiddle, toMiddle) = (
      structureMiddle(molecule, from),
      structureMiddle(molecule, to),
    );
    if (fromMiddle == null || toMiddle == null) continue;
    if (structureOf(molecule, from).contains(to)) continue;
    final pointing = modelToPage(arrow.head) - modelToPage(arrow.tail);
    if (pointing.dot(toMiddle - fromMiddle) >= 0) continue;
    result = result.replaceArrow(id, arrow.joining(to, from));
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
/// [joins] is false, as with Shift, or when they're bent. Arrows that
/// still join the same structures keep their atoms.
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
    // A bent arrow, such as one pushing electrons in a mechanism, joins
    // nothing.
    if (joins && length > 0 && arrow.bend == 0) {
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

/// How far to shift [middle] so the line to it from [anchor] is in a 15°
/// step, such as level, keeping its distance along that step, with that
/// step's direction, or null when they're the same point.
LineSnap? angleStepShift(Point2 anchor, Point2 middle) {
  final pointing = middle - anchor;
  if (pointing.length == 0) return null;
  const step = math.pi / 12;
  final along = unitAt((pointing.angle / step).round() * step);
  return (
    shift: anchor + along * pointing.dot(along) - middle,
    along: along,
  );
}

/// How far to shift the atoms [moving], once [placed], in molfile
/// coordinates, so that a structure among them lines up with the structure
/// at the other end of an arrow joining both, which stays: the line
/// between their middles in a 15° step, such as level, so the arrow is
/// too. Only whole structures moved count, as a structure partly moved
/// changes shape. Every such shift within [distance].
List<LineSnap> joinedArrowShift(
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
  final snaps = <LineSnap>[];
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
      final snap = angleStepShift(middleOf(fixed)!, placed(middleOf(moved)!));
      if (snap != null && snap.shift.length < distance) snaps.add(snap);
    }
  }
  return snaps;
}

/// The free ends of [arrow], if it's straight: where each is on the page,
/// the direction it points on, away from the arrow, whether it's the head,
/// and the atom joined at the other end, if any.
List<({Point2 end, Point2 d, bool isHead, int? other})> _freeEnds(
  Arrow arrow,
) {
  final tail = modelToPage(arrow.tail);
  final head = modelToPage(arrow.head);
  final length = tail.distanceTo(head);
  if (arrow.bend != 0 || length == 0) return const [];
  final d = (head - tail) * (1 / length);
  return [
    if (arrow.fromAtom == null)
      (end: tail, d: d * -1, isHead: false, other: arrow.toAtom),
    if (arrow.toAtom == null)
      (end: head, d: d, isHead: true, other: arrow.fromAtom),
  ];
}

/// [document] with the free ends of its straight arrows, other than
/// [movedArrows], joining a structure among [movedAtoms], moved whole,
/// where [_joinedAt] finds it, so a structure dragged up to an arrow joins
/// it as an arrow dragged up to a structure does. [excluded] atoms, such
/// as the legend's fragments, join none.
Document withArrowsJoiningMoved(
  Document document,
  Set<int> movedAtoms, {
  Set<int> movedArrows = const {},
  Set<int> excluded = const {},
}) {
  if (movedAtoms.isEmpty) return document;
  final molecule = document.molecule;
  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    if (movedArrows.contains(id)) continue;
    var (from, to) = (arrow.fromAtom, arrow.toAtom);
    for (final (:end, :d, :isHead, :other) in _freeEnds(arrow)) {
      final found = _joinedAt(
        molecule,
        end,
        d,
        excluded,
        not: other ?? (isHead ? from : to),
      );
      if (found == null ||
          !structureOf(molecule, found).every(movedAtoms.contains)) {
        continue;
      }
      if (isHead) {
        to = found;
      } else {
        from = found;
      }
    }
    if (from == arrow.fromAtom && to == arrow.toAtom) continue;
    result = result.replaceArrow(id, arrow.joining(from, to));
  }
  return result;
}

/// How far to shift the atoms [moving], once [placed], in molfile
/// coordinates, so that a structure among them, moved whole, that would
/// join a free end of a straight arrow other than [movedArrows] lies on
/// the arrow's line, which then points at its middle. Every such shift
/// within [distance]. [excluded] atoms, such as the legend's fragments,
/// join none, so they don't snap.
List<LineSnap> freeArrowEndShift(
  Document document,
  Point2 Function(Point2) placed,
  Set<int> moving,
  double distance, {
  Set<int> movedArrows = const {},
  Set<int> excluded = const {},
}) {
  final ends = [
    for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
      if (!movedArrows.contains(id)) ..._freeEnds(arrow),
  ];
  if (ends.isEmpty) return const [];
  final molecule = document.molecule;
  final seen = <int>{...excluded};
  final origin = pageToModel(const Point2(0, 0));
  final snaps = <LineSnap>[];
  for (final atomId in moving) {
    if (seen.contains(atomId)) continue;
    final atoms = structureOf(molecule, atomId);
    seen.addAll(atoms);
    if (!atoms.every(moving.contains)) continue;
    final box = structureBox(molecule, atoms);
    final half = (box.bottomRight - box.topLeft) * 0.5;
    final middle = modelToPage(
      placed(pageToModel((box.topLeft + box.bottomRight) * 0.5)),
    );
    for (final (:end, :d, isHead: _, :other) in ends) {
      if (other != null && atoms.contains(other)) continue;
      final along = (middle - end).dot(d);
      if (along <= 0) continue;
      final beyond = along - (d.x.abs() * half.x + d.y.abs() * half.y);
      if (beyond > JoinedArrowLayout.reach) continue;
      final n = Point2(d.y, -d.x);
      final shift = pageToModel(n * -(middle - end).dot(n)) - origin;
      if (shift.length < distance) {
        snaps.add((shift: shift, along: (pageToModel(d) - origin).unit));
      }
    }
  }
  return snaps;
}

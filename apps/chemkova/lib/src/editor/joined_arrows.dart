// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'attached_texts.dart';
import 'brackets.dart';
import 'coefficients.dart';
import 'coordinates.dart';
import 'geometry.dart';
import 'joined_items.dart';
import 'label_metrics.dart';
import 'reaction_plus.dart';
import 'reagents.dart';

abstract final class JoinedArrowLayout {
  /// From the atoms, labels and bonds of a structure, or a text's box, to
  /// the end of an arrow joining it, in a reaction without a plus between
  /// two items: as far as a plus beside one item stands from it. With one,
  /// the reaction's pluses set it ([reactionGap]).
  static const gap = ReactionPlusLayout.gap;

  /// How far beside an arrow's line parts of a structure count for [gap],
  /// so a slanted arrow isn't kept off by a corner of the structure's box
  /// that nothing is drawn in.
  static const corridor = AcsStyle.bondLength;

  /// How far from what's drawn of a structure or text an arrow's end
  /// still joins it.
  static const reach = joinReach;

}

/// Everything [arrow] joins: the items its tail and head join, then what
/// its branches' free ends join.
List<ItemRef> arrowItems(Arrow arrow) => [
  ...arrow.fromItems,
  ...arrow.toItems,
  ?arrow.branchOut?.joins,
  ?arrow.branchIn?.joins,
];

/// The free end of [arrow]'s branch going [out], or coming in, on the page,
/// with the way on from it as seen from its junction, a unit vector, and
/// its junction, or null when it has none. The way on is the line from the
/// junction rather than the way the branch runs at its end, as that swings
/// round with the end when it's dragged, an arc staying an arc, so it
/// seldom points at what the end is dropped beside.
({ArrowBranch branch, Point2 end, Point2 ahead, Point2 junction})? branchEnd(
  Arrow arrow, {
  required bool out,
}) {
  final branch = out ? arrow.branchOut : arrow.branchIn;
  if (branch == null || arrow.kind != ArrowKind.reaction) return null;
  final frame = branchFrame(ArrowPath(arrow), branch);
  final chord = frame.end - frame.junction;
  return (
    branch: branch,
    end: frame.end,
    ahead: chord.length < 1e-9
        ? (out ? frame.endDirection : frame.endDirection * -1)
        : chord.unit,
    junction: frame.junction,
  );
}

/// How far either side of the way on from a branch's free end, as seen
/// from its junction ([branchEnd]), what it joins may lie: wider than an
/// arrow's end's [betweenTolerance], as the end is dropped beside an item
/// rather than pointed at it.
const branchJoinTolerance = math.pi / 3;

/// The item the free end of [arrow]'s branch going [out], or coming in,
/// joins among [items], as an arrow's end does ([_joinedAt]), but ahead of
/// the end as seen from the junction, within [branchJoinTolerance], or
/// null. Nothing the arrow's tail or head or its other branch joins.
ItemRef? _branchJoinedAt(
  Document document,
  List<JoinedItem> items,
  Arrow arrow,
  LabelMetrics metrics, {
  required bool out,
}) {
  final free = branchEnd(arrow, out: out);
  if (free == null) return null;
  final taken = [
    ...arrow.fromItems,
    ...arrow.toItems,
    ?(out ? arrow.branchIn : arrow.branchOut)?.joins,
  ];
  return _joinedAt(
    document,
    [
      for (final item in items)
        if (!taken.any((ref) => sameItem(document, ref, item.ref))) item,
    ],
    free.end,
    free.ahead,
    free.junction,
    metrics,
    tolerance: branchJoinTolerance,
  );
}

/// [arrow] with its branch going [out], or coming in, joining [item] at
/// its free end, or nothing for null.
Arrow branchJoining(Arrow arrow, ItemRef? item, {required bool out}) => out
    ? arrow.copyWith(branchOut: () => arrow.branchOut?.joining(item))
    : arrow.copyWith(branchIn: () => arrow.branchIn?.joining(item));

typedef _End = ({
  JoinedItem item,
  Set<int> atoms,
  Set<int> texts,
  List<Box> captions,
  List<Box> around,
  Set<int> apartAtoms,
  Set<int> apartTexts,
});

/// What an end joining [refs] stands at in [document]: the items as one
/// ([joinedItems]), with their structures' atoms, their texts, the boxes of
/// their captions and their texts' numbers, and the boxes drawn around
/// their structures ([boxesAround]), or null when they're all gone. What
/// the other end joins ([_apartFrom]) is unknown yet.
_End? _end(Document document, List<ItemRef> refs, LabelMetrics metrics) {
  final item = joinedItems(document, refs, metrics);
  if (item == null) return null;
  final molecule = document.molecule;
  final atoms = <int>{};
  final texts = <int>{};
  for (final ref in refs) {
    if (ref.atomId case final atomId?) {
      if (molecule.atoms.containsKey(atomId) && !isReagent(document, atomId)) {
        atoms.addAll(structureOf(molecule, atomId));
      }
    } else if (document.texts.containsKey(ref.textId)) {
      texts.add(ref.textId!);
    }
  }
  return (
    item: item,
    atoms: atoms,
    texts: texts,
    captions: captionBoxes(document, atoms, texts, metrics),
    around: boxesAround(document, atoms, metrics),
    apartAtoms: const {},
    apartTexts: const {},
  );
}

/// The boxes of the captions of the structures of [atoms] and of the
/// numbers of [texts], which belong to them.
List<Box> captionBoxes(
  Document document,
  Set<int> atoms,
  Set<int> texts,
  LabelMetrics metrics,
) => [
  for (final MapEntry(key: id, value: text) in document.texts.entries)
    if (atoms.contains(text.captionOf) || texts.contains(text.numberOf))
      _boxOf(metrics.textBox(id, text)),
];

Box _boxOf((Point2, Point2) bounds) =>
    (topLeft: bounds.$1, bottomRight: bounds.$2);

/// [end] knowing what [other], the arrow's other end, joins, so brackets
/// around both count for neither ([bracketBoxesApart]).
_End _apartFrom(_End end, _End other) => (
  item: end.item,
  atoms: end.atoms,
  texts: end.texts,
  captions: end.captions,
  around: end.around,
  apartAtoms: other.atoms,
  apartTexts: other.texts,
);

Box _around(Box a, Box b) => (
  topLeft: Point2(
    math.min(a.topLeft.x, b.topLeft.x),
    math.min(a.topLeft.y, b.topLeft.y),
  ),
  bottomRight: Point2(
    math.max(a.bottomRight.x, b.bottomRight.x),
    math.max(a.bottomRight.y, b.bottomRight.y),
  ),
);

/// The middle of [end]'s item, and how far from there in direction
/// [d], a unit vector, an arrow's end goes: [gap] clear of a structure's
/// atoms, labels, charges and bonds, the brackets around it with their
/// corner texts, or of a text's box, and of brackets around it and more
/// that the way leaves ([bracketBoxesApart]), or past every caption or
/// number its line crosses if that's further, so an arrow down from a
/// structure starts below its captions, while one beside it isn't kept off
/// by captions underneath.
(Point2, double) _middleAndEnd(
  Document document,
  _End end,
  Point2 d,
  LabelMetrics metrics,
  double gap,
) {
  final from = end.item.middle;
  final frames = bracketBoxesApart(
    document,
    end.atoms,
    end.texts,
    from,
    d,
    metrics,
    apartAtoms: end.apartAtoms,
    apartTexts: end.apartTexts,
  );
  final box = frames.fold(end.item.box, _around);
  var distance =
      clearDistance(
        document.molecule,
        end.atoms,
        from,
        d,
        metrics,
        gap,
        around: [...end.around, ...frames],
      ) ??
      (boxExit(box, from, d) ?? 0) + gap;
  for (final caption in end.captions) {
    if (boxExit(caption, from, d) case final far?) {
      distance = math.max(distance, far + gap);
    }
  }
  return (from, distance);
}

/// Where the end of an arrow that joins [refs] there sits: [gap] clear of
/// them along [away], a unit vector out from their middle, as
/// [laidOutJoinedArrows] places an arrow joining an item at one end only,
/// with [apart] what its other end joins, if anything. Null when they're
/// gone.
Point2? joinedEndAt(
  Document document,
  List<ItemRef> refs,
  Point2 away,
  LabelMetrics metrics,
  double gap, {
  List<ItemRef> apart = const [],
}) {
  var end = _end(document, refs, metrics);
  if (end == null) return null;
  if (_end(document, apart, metrics) case final other?) {
    end = _apartFrom(end, other);
  }
  return _endBeside(document, end, away, metrics, gap);
}

/// [joinedEndAt] for [end], the items an end joins as one.
Point2 _endBeside(
  Document document,
  _End end,
  Point2 away,
  LabelMetrics metrics,
  double gap,
) {
  final (middle, distance) = _middleAndEnd(document, end, away, metrics, gap);
  return middle + away * distance;
}

/// The structure [part] belongs to, as an item, which the arrow's other end
/// doesn't join, as an arrow never joins one item at both ends.
ItemRef? _structureOfPart(Molecule molecule, ArrowPart? part) {
  final atomId = switch (part) {
    null => null,
    ArrowPart(kind: ArrowPartKind.bond, :final bondId) =>
      molecule.bonds[bondId]?.begin,
    ArrowPart(:final atomId) => atomId,
  };
  return atomId != null && molecule.atoms.containsKey(atomId)
      ? ItemRef.atom(atomId)
      : null;
}

/// How far a line from [from] in direction [d], a unit vector, runs until
/// it's [gap] past the furthest part of [atoms]' boxes, with labels, their
/// bonds, and the boxes [around] them, such as their brackets', within
/// [JoinedArrowLayout.corridor] of it, or null when nothing ahead is that
/// near. Measured from the drawing rather than its box, as a slanted line
/// leaves a large structure's box at a corner far from any of it.
double? clearDistance(
  Molecule molecule,
  Set<int> atoms,
  Point2 from,
  Point2 d,
  LabelMetrics metrics,
  double gap, {
  List<Box> around = const [],
}) {
  var last = double.negativeInfinity;
  void take(List<Point2> shape) {
    final t = _furthestNear(shape, from, d, JoinedArrowLayout.corridor);
    if (t != null) last = math.max(last, t);
  }

  for (final id in atoms) {
    final (:topLeft, :bottomRight) = atomBox(molecule, id, metrics);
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
  for (final box in around) {
    final (a, c) = (box.topLeft, box.bottomRight);
    take([a, Point2(c.x, a.y), c, Point2(a.x, c.y)]);
  }
  return last > 0 ? last + gap : null;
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


/// The gap of the reaction each item belongs to in [document], by the
/// item's [JoinedItem.ref]: everything joined by reaction pluses and
/// arrows is one reaction, and its gap is the smallest [plusGap] of its
/// pluses between two items, so arrows match the tightest plus, or
/// [JoinedArrowLayout.gap] in a reaction without one. Pluses
/// [skippedPluses] join but set no gap, as one being spaced doesn't set
/// its own.
double Function(ItemRef) reactionGap(
  Document document,
  LabelMetrics metrics, {
  Set<int> skippedPluses = const {},
}) {
  final molecule = document.molecule;
  ItemRef? key(ItemRef? ref) {
    if (ref == null) return null;
    if (ref.atomId case final atomId?) {
      return molecule.atoms.containsKey(atomId)
          ? ItemRef.atom(structureOf(molecule, atomId).reduce(math.min))
          : null;
    }
    return document.texts.containsKey(ref.textId) ? ref : null;
  }

  final parent = <ItemRef, ItemRef>{};
  ItemRef find(ItemRef ref) {
    final up = parent[ref] ?? ref;
    if (up == ref) return ref;
    return parent[ref] = find(up);
  }

  void join(ItemRef? a, ItemRef? b) {
    final (ka, kb) = (key(a), key(b));
    if (ka == null || kb == null) return;
    final (ra, rb) = (find(ka), find(kb));
    if (ra != rb) parent[ra] = rb;
  }

  for (final arrow in document.arrows.values) {
    final items = arrowItems(arrow);
    for (var i = 1; i < items.length; i++) {
      join(items.first, items[i]);
    }
  }
  final pluses = <(ItemRef, double)>[];
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (!isReactionPlus(text)) continue;
    join(text.plusAfter, text.plusBefore);
    // An arrow may leave the plus itself, which belongs to its reaction.
    if (!isReagentSign(document, text)) {
      join(ItemRef.text(id), text.plusAfter ?? text.plusBefore);
    }
    if (skippedPluses.contains(id)) continue;
    if (plusGap(document, id, text, metrics) case final gap?) {
      pluses.add((key(text.plusAfter)!, gap));
    }
  }
  final gaps = <ItemRef, double>{};
  for (final (ref, gap) in pluses) {
    gaps.update(
      find(ref),
      (least) => math.min(least, gap),
      ifAbsent: () => gap,
    );
  }
  return (ref) => switch (key(ref)) {
    final known? => gaps[find(known)] ?? JoinedArrowLayout.gap,
    null => JoinedArrowLayout.gap,
  };
}

/// Everything in the reactions of [atomIds], [textIds] and [arrowIds] in
/// [document]: the structures, texts, reaction pluses and arrows joined to
/// them by pluses and arrows, as [reactionGap] reads a reaction, with
/// whole structures for their atoms. A plus or an arrow given joins in what
/// it joins. Reagents on the arrows, and their signs, aren't part of it:
/// they follow their arrow by its layout. Without [throughArrows], only
/// what's joined through pluses, as a dragged plus takes along, leaving
/// the arrows joined to it to stretch and turn by their layout.
({Set<int> atoms, Set<int> texts, Set<int> arrows}) reactionParts(
  Document document, {
  Set<int> atomIds = const {},
  Set<int> textIds = const {},
  Set<int> arrowIds = const {},
  bool throughArrows = true,
}) {
  final molecule = document.molecule;
  final atoms = <int>{};
  final texts = <int>{};
  final arrows = <int>{};
  bool has(ItemRef? ref) => switch (ref) {
    ItemRef(:final atomId?) => atoms.contains(atomId),
    ItemRef(:final textId?) => texts.contains(textId),
    _ => false,
  };
  /// Whether it added anything.
  bool add(ItemRef? ref) {
    final atomId = ref?.atomId;
    final textId = ref?.textId;
    if (atomId != null && molecule.atoms.containsKey(atomId)) {
      final before = atoms.length;
      atoms.addAll(structureOf(molecule, atomId));
      return atoms.length > before;
    }
    return textId != null &&
        document.texts.containsKey(textId) &&
        texts.add(textId);
  }

  for (final atomId in atomIds) {
    add(ItemRef.atom(atomId));
  }
  for (final textId in textIds) {
    add(ItemRef.text(textId));
  }
  arrows.addAll(arrowIds.where(document.arrows.containsKey));
  var grew = true;
  while (grew) {
    grew = false;
    for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
      if (!throughArrows) break;
      final items = arrowItems(arrow);
      if (!arrows.contains(id) && !items.any(has)) continue;
      if (arrows.add(id)) grew = true;
      for (final item in items) {
        if (add(item)) grew = true;
      }
    }
    for (final MapEntry(key: id, value: text) in document.texts.entries) {
      if (!isReactionPlus(text) || isReagentSign(document, text)) continue;
      if (!texts.contains(id) &&
          !has(text.plusAfter) &&
          !has(text.plusBefore)) {
        continue;
      }
      if (texts.add(id)) grew = true;
      for (final side in [text.plusAfter, text.plusBefore]) {
        if (add(side)) grew = true;
      }
    }
  }
  return (atoms: atoms, texts: texts, arrows: arrows);
}

/// [document] with every arrow that joins structures or texts between
/// them: on the line through their middles ([JoinedItem]), a structure's
/// by its box with labels but without captions or charges, so it sits at
/// their middle height when they stand side by side, with its ends its
/// reaction's gap ([reactionGap]) clear of them, so they're as far from
/// what they join as the reaction's pluses, a curved one keeping its curve,
/// each end through its item's middle along the way the curve leaves or
/// arrives there ([_curvedBetween]), and an arc staying on its circle. An arrow joining an item at one end only keeps its
/// direction, length and curve, the way it leaves or arrives at that end
/// running through the item's middle as when it joins two, so it's already
/// where it stays once the other end joins too. Ends clear the captions
/// their line crosses. The document itself when everything is in place
/// already.
Document laidOutJoinedArrows(Document document, LabelMetrics metrics) {
  final gapOf = reactionGap(document, metrics);
  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    // Arrows anchored to parts follow them instead.
    if (arrow.isAnchored) continue;
    var from = _end(document, arrow.fromItems, metrics);
    var to = _end(document, arrow.toItems, metrics);
    if (_shareItem(document, arrow)) to = null;
    if (from == null && to == null) continue;
    if (from != null && to != null) {
      (from, to) = (_apartFrom(from, to), _apartFrom(to, from));
    }
    final gap = gapOf((from ?? to)!.item.ref);
    final tail = modelToPage(arrow.tail);
    final head = modelToPage(arrow.head);
    final length = tail.distanceTo(head);
    if (length == 0) continue;
    var d = (head - tail) * (1 / length);
    final Point2 placedTail;
    final Point2 placedHead;
    final arc = from != null && to != null && _isArc(arrow)
        ? _onArcWithBend(document, from, to, _pageBend(arrow), metrics, gap)
        : null;
    if (arc != null) {
      (placedTail, placedHead) = (arc.tail, arc.head);
    } else if (from != null && to != null) {
      final between = to.item.middle - from.item.middle;
      if (between.length > 1e-9) d = between * (1 / between.length);
      final (fromMiddle, fromEnd) = _middleAndEnd(
        document,
        from,
        d,
        metrics,
        gap,
      );
      final (toMiddle, toEnd) = _middleAndEnd(
        document,
        to,
        d * -1,
        metrics,
        gap,
      );
      final start = fromMiddle + d * fromEnd;
      final end = toMiddle - d * toEnd;
      // Structures too close for the gaps still get an arrow that can be
      // seen, centred between them.
      final room = (end - start).dot(d);
      if (room >= ArrowLayout.minLength) {
        (placedTail, placedHead) = _curvedBetween(
          document,
          arrow,
          from,
          to,
          start,
          end,
          metrics,
          gap,
        );
      } else {
        final centre = (start + end) * 0.5;
        final half = d * (ArrowLayout.minLength / 2);
        (placedTail, placedHead) = (centre - half, centre + half);
      }
    } else if (from != null) {
      // Along the way it leaves its tail, which a curve keeps.
      final out = ArrowPath(arrow).directionAt(0);
      final (middle, end) = _middleAndEnd(
        document,
        from,
        out,
        metrics,
        gap,
      );
      placedTail = middle + out * end;
      placedHead = placedTail + (head - tail);
    } else {
      final path = ArrowPath(arrow);
      final into = path.directionAt(path.length);
      final (middle, end) = _middleAndEnd(
        document,
        to!,
        into * -1,
        metrics,
        gap,
      );
      placedHead = middle - into * end;
      placedTail = placedHead - (head - tail);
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

/// Where the ends of curved [arrow], joining [from] and [to], go, from
/// [start] and [end] on the line between their middles: each the gap clear
/// of its item along the way the curve leaves or arrives there, through
/// the item's middle, as for an arrow joining one item, so an S-shaped
/// arrow from a plus leaves straight down from it and arrives straight
/// down at what's below, rather than its chord running between the
/// middles and its ends standing off to the side. That way depends on
/// where the ends are, as the curve is kept relative to the line between
/// them, so it's found again a few times over. A straight arrow, or one
/// whose ends would come closer than [ArrowLayout.minLength], keeps
/// [start] and [end].
(Point2, Point2) _curvedBetween(
  Document document,
  Arrow arrow,
  _End from,
  _End to,
  Point2 start,
  Point2 end,
  LabelMetrics metrics,
  double gap,
) {
  if (arrow.tailAngle == 0 && arrow.headAngle == 0 && arrow.points.isEmpty) {
    return (start, end);
  }
  var (tail, head) = (start, end);
  for (var i = 0; i < 50; i++) {
    final path = ArrowPath(
      arrow.copyWith(tail: pageToModel(tail), head: pageToModel(head)),
    );
    if (path.length == 0) return (start, end);
    final out = path.directionAt(0);
    final into = path.directionAt(path.length);
    final (fromMiddle, fromEnd) = _middleAndEnd(
      document,
      from,
      out,
      metrics,
      gap,
    );
    final (toMiddle, toEnd) = _middleAndEnd(
      document,
      to,
      into * -1,
      metrics,
      gap,
    );
    final nextTail = fromMiddle + out * fromEnd;
    final nextHead = toMiddle - into * toEnd;
    final settled =
        nextTail.distanceTo(tail) < 1e-9 && nextHead.distanceTo(head) < 1e-9;
    (tail, head) = (nextTail, nextHead);
    if (settled) break;
  }
  return tail.distanceTo(head) >= ArrowLayout.minLength
      ? (tail, head)
      : (start, end);
}

/// Whether [arrow] is one arc of a circle, as Make Round and [Arrow.arc]
/// shape them, with any points added on it, rather than straight or shaped
/// by hand.
bool _isArc(Arrow arrow) => arcPointShares(arrow) != null;

/// How far [arrow], an arc, turns from tail to head, clockwise as seen for
/// more than 0. Its angles are anticlockwise in molfile coordinates, which
/// is anticlockwise as seen too, as y only points the other way.
double _pageBend(Arrow arrow) => arrow.tailAngle - arrow.headAngle;

/// The ends and bend of an arc from [from] to [to] on the circle through
/// their middles that turns by [sweep] radians from one middle to the
/// other, clockwise as seen for more than 0: each end [gap] clear of its
/// item along the circle, as [_middleAndEnd] measures it along the
/// circle's tangent there. Null when the circle leaves no room for an
/// arrow [ArrowLayout.minLength] long.
({Point2 tail, Point2 head, double bend})? _onArc(
  Document document,
  _End from,
  _End to,
  double sweep,
  LabelMetrics metrics,
  double gap,
) {
  final a = from.item.middle;
  final b = to.item.middle;
  final circle = _arcCircle(a, b, sweep);
  if (circle == null) return null;
  final (:centre, :radius, :sign, :leaving, :arriving) = circle;
  final (_, fromEnd) = _middleAndEnd(document, from, leaving, metrics, gap);
  final (_, toEnd) = _middleAndEnd(document, to, arriving * -1, metrics, gap);
  final (fromAngle, toAngle) = (
    _chordTurn(fromEnd, radius),
    _chordTurn(toEnd, radius),
  );
  final left = sweep.abs() - fromAngle - toAngle;
  if (left <= 0 || left * radius < ArrowLayout.minLength) return null;
  return (
    tail: centre + _turned(a - centre, sign * fromAngle),
    head: centre + _turned(b - centre, -sign * toAngle),
    bend: sign * left,
  );
}

/// The circle an arc from [a] to [b] turning by [sweep] radians lies on,
/// clockwise as seen for more than 0, with the sign of [sweep] and the
/// unit vectors the arc leaves [a] and arrives at [b] along. Null when
/// they're one point, or for no turn or a full one.
({Point2 centre, double radius, double sign, Point2 leaving, Point2 arriving})?
_arcCircle(Point2 a, Point2 b, double sweep) {
  final chord = b - a;
  final length = chord.length;
  final turn = sweep.abs();
  if (length < 1e-9 || turn < 1e-9 || turn >= 2 * math.pi) return null;
  final sign = sweep.sign;
  return (
    centre:
        (a + b) * 0.5 +
        chord.unit.perpendicular * (sign * length / 2 / math.tan(turn / 2)),
    radius: length / (2 * math.sin(turn / 2)),
    sign: sign,
    leaving: unitAt(chord.angle - sweep / 2),
    arriving: unitAt(chord.angle + sweep / 2),
  );
}

/// How far round a circle of [radius] a chord [length] long reaches, in
/// radians.
double _chordTurn(double length, double radius) =>
    2 * math.asin(math.min(1, length / (2 * radius)));

Point2 _turned(Point2 v, double angle) {
  final (c, s) = (math.cos(angle), math.sin(angle));
  return Point2(v.x * c - v.y * s, v.x * s + v.y * c);
}

/// [_onArc] on the circle through the middles that leaves an arc turning
/// by [bend] between the gaps, so an arc keeps its bend as what it joins
/// moves, and its ends stay on that circle: the circle a cycle made round
/// runs on. Null when none does.
({Point2 tail, Point2 head, double bend})? _onArcWithBend(
  Document document,
  _End from,
  _End to,
  double bend,
  LabelMetrics metrics,
  double gap,
) {
  final want = bend.abs();
  double? left(double turn) =>
      _onArc(document, from, to, bend.sign * turn, metrics, gap)?.bend.abs();
  var (low, high) = (want, 2 * math.pi - 0.05);
  if (high <= low || (left(high) ?? 0) < want) return null;
  // What's left grows with the sweep, as the gaps take less of a larger
  // one, so halving finds the sweep that leaves [bend].
  for (var i = 0; i < 60; i++) {
    final mid = (low + high) / 2;
    if ((left(mid) ?? 0) < want) {
      low = mid;
    } else {
      high = mid;
    }
  }
  final placed = _onArc(document, from, to, bend.sign * high, metrics, gap);
  if (placed == null) return null;
  return (tail: placed.tail, head: placed.head, bend: bend);
}

/// [arrow], joining two items in [document], as an arc on the circle
/// through their middles that turns by [sweep] radians from one to the
/// other, clockwise as seen for more than 0, with its ends a gap clear of
/// them along it, as Make Round lays out a cycle's arrows. Null when it
/// joins less than two items or the circle leaves it no room.
Arrow? arcJoining(
  Document document,
  Arrow arrow,
  double sweep,
  LabelMetrics metrics,
) {
  if (arrow.isAnchored) return null;
  final from = _end(document, arrow.fromItems, metrics);
  final to = _end(document, arrow.toItems, metrics);
  if (from == null || to == null || _shareItem(document, arrow)) return null;
  final gap = reactionGap(document, metrics)(from.item.ref);
  final arc = _onArc(
    document,
    _apartFrom(from, to),
    _apartFrom(to, from),
    sweep,
    metrics,
    gap,
  );
  if (arc == null) return null;
  return arrow.copyWith(
    tail: pageToModel(arc.tail),
    head: pageToModel(arc.head),
    tailAngle: arc.bend / 2,
    headAngle: -arc.bend / 2,
    tailReach: () => null,
    headReach: () => null,
    points: const [],
  );
}

/// [document] with arrows [arrowIds] that join two items but were turned
/// or reflected to point back from the second to the first joining them
/// the other way round, so the layout flips them rather than turning them
/// back.
Document withJoinedArrowsFacing(
  Document document,
  Iterable<int> arrowIds,
  LabelMetrics metrics,
) {
  var result = document;
  for (final id in arrowIds) {
    final arrow = document.arrows[id];
    if (arrow == null) continue;
    final from = joinedItems(document, arrow.fromItems, metrics);
    final to = joinedItems(document, arrow.toItems, metrics);
    if (from == null || to == null) continue;
    if (_shareItem(document, arrow)) continue;
    final pointing = modelToPage(arrow.head) - modelToPage(arrow.tail);
    if (pointing.dot(to.middle - from.middle) >= 0) continue;
    result = result.replaceArrow(
      id,
      arrow.joiningItems(arrow.toItems, arrow.fromItems),
    );
  }
  return result;
}

/// Whether [arrow] joins an item at both ends, as when the two structures
/// are bonded, which it then joins at the tail only.
bool _shareItem(Document document, Arrow arrow) =>
    arrow.toItems.any((ref) => holdsItem(document, arrow.fromItems, ref));

/// The item that the end of an arrow at [end], pointing on in direction
/// [d], joins among [items], by the atom of it nearest that end, or the
/// text itself, or null: the nearest whose drawn parts lie ahead of the
/// end, within [betweenTolerance] of its line ([nearbyAhead]), no further
/// than [JoinedArrowLayout.reach], measured from what's drawn rather than
/// boxes and middles, so a large or bent structure joins where it's near.
/// One drawn across the arrow between the end and its [middle] counts as
/// at the end, so one dropped onto an arrow near its end joins it, and
/// layout puts the end past it, but not a plus, which on the arrow is
/// only in the way, as over a reagent. The items [not], such as those at
/// the other end, join none. Within [tolerance] of the line, rather than
/// [betweenTolerance], when given.
ItemRef? _joinedAt(
  Document document,
  List<JoinedItem> items,
  Point2 end,
  Point2 d,
  Point2 middle,
  LabelMetrics metrics, {
  List<ItemRef> not = const [],
  double tolerance = betweenTolerance,
}) {
  Nearby? nearest;
  for (final item in items) {
    if (holdsItem(document, not, item.ref)) continue;
    if (!_isPlus(document, item.ref) &&
        liesAcross(document, item, end, middle, metrics)) {
      final near = nearbyPart(document, item, end, metrics);
      if (nearest == null || near.distance < nearest.distance) {
        nearest = near;
      }
      continue;
    }
    final ahead = nearbyAhead(
      document,
      item,
      end,
      d,
      metrics,
      reach: JoinedArrowLayout.reach,
      tolerance: tolerance,
    );
    if (ahead != null &&
        (nearest == null || ahead.distance < nearest.distance)) {
      nearest = ahead;
    }
  }
  return nearest?.anchor;
}

bool _isPlus(Document document, ItemRef ref) =>
    switch (document.texts[ref.textId]) {
      final text? => isReactionPlus(text),
      null => false,
    };

/// [document] with arrows [arrowIds] joining the structures and texts
/// where they are, as [_joinedAt] finds them at either end, ahead of the
/// way the arrow points on there, straight or curved, or joining none
/// when [joins] is false, as with Shift. An end dropped beside one of the
/// items [selected], structures by any of their atoms and texts, joins
/// them all as one, such as an ion pair drawn apart, and one dropped
/// beside one of several items it joins as one keeps them all. [excluded]
/// atoms, such as the legend's fragments, join none. With [keepsFrom] or
/// [keepsTo] the tail or head keeps what it joins, or that it joins
/// nothing, as the end that stays while the other is stretched.
Document withArrowsJoinedWhereDropped(
  Document document,
  Iterable<int> arrowIds,
  LabelMetrics metrics, {
  bool joins = true,
  Set<int> excluded = const {},
  ({Set<int> atoms, Set<int> texts}) selected = const (atoms: {}, texts: {}),
  bool keepsFrom = false,
  bool keepsTo = false,
}) {
  List<JoinedItem>? items;
  List<ItemRef>? selectedItems;
  var result = document;
  for (final id in arrowIds) {
    final arrow = result.arrows[id];
    if (arrow == null) continue;
    var from = keepsFrom ? arrow.fromItems : const <ItemRef>[];
    var to = keepsTo ? arrow.toItems : const <ItemRef>[];
    if (_endsOf(arrow) case final ends? when joins) {
      items ??= joinableItems(
        document,
        metrics,
        skippedAtoms: excluded,
        withPluses: true,
      );
      final chosen = selectedItems ??= selectedJoinable(
        document,
        items,
        selected,
      );
      List<ItemRef> joined(
        List<ItemRef> before,
        ItemRef? found,
        List<ItemRef> not,
      ) => found != null && holdsItem(document, chosen, found)
          ? allSelected(document, chosen, not)
          : _keeping(document, before, found);
      // An end anchored to a part joins no whole item, and the other end
      // doesn't join that part's structure.
      final notFrom = [
        ?_structureOfPart(document.molecule, arrow.headPart),
        if (keepsTo) ...to,
      ];
      if (!keepsFrom) {
        from = joined(
          arrow.fromItems,
          arrow.tailPart != null
              ? null
              : _joinedAt(
                  document,
                  items,
                  ends.tail,
                  ends.tailOut,
                  ends.middle,
                  metrics,
                  not: notFrom,
                ),
          notFrom,
        );
      }
      final notTo = [
        ...from,
        ?_structureOfPart(document.molecule, arrow.tailPart),
      ];
      if (!keepsTo) {
        to = joined(
          arrow.toItems,
          arrow.headPart != null
              ? null
              : _joinedAt(
                  document,
                  items,
                  ends.head,
                  ends.headOut,
                  ends.middle,
                  metrics,
                  not: notTo,
                ),
          notTo,
        );
      }
    }
    if (sameItems(document, from, arrow.fromItems) &&
        sameItems(document, to, arrow.toItems)) {
      continue;
    }
    result = result.replaceArrow(id, arrow.joiningItems(from, to));
  }
  return result;
}

/// The refs of [items] that [selected] has a share in: structures by any
/// of their atoms, and texts.
List<ItemRef> selectedJoinable(
  Document document,
  List<JoinedItem> items,
  ({Set<int> atoms, Set<int> texts}) selected,
) => [
  for (final item in items)
    if (item.ref.atomId != null
        ? structureOf(
            document.molecule,
            item.ref.atomId!,
          ).any(selected.atoms.contains)
        : selected.texts.contains(item.ref.textId))
      item.ref,
];

/// [selectedItems] as the items an end joins as one, but for [not], such
/// as what the other end joins.
List<ItemRef> allSelected(
  Document document,
  List<ItemRef> selectedItems,
  List<ItemRef> not,
) => [
  for (final ref in selectedItems)
    if (!holdsItem(document, not, ref)) ref,
];

/// The items an end joins once dropped at [found]: the [joined] it joined
/// before when [found] is among them, so one of several keeps them all,
/// [found] alone otherwise, or none for null.
List<ItemRef> _keeping(
  Document document,
  List<ItemRef> joined,
  ItemRef? found,
) => found == null
    ? const []
    : holdsItem(document, joined, found)
    ? joined
    : [found];

/// [arrow]'s ends on the page, each with the way it points on there, away
/// from the arrow, along its curve, and the middle of its curve, or null
/// when its ends are one point.
({Point2 tail, Point2 tailOut, Point2 head, Point2 headOut, Point2 middle})?
_endsOf(Arrow arrow) {
  final path = ArrowPath(arrow);
  if (path.length == 0) return null;
  return (
    tail: path.tail,
    tailOut: path.directionAt(0) * -1,
    head: path.head,
    headOut: path.directionAt(path.length),
    middle: path.middle,
  );
}

/// [document] after a change from [before], with arrows whose joined atom
/// is gone given another atom of its structure in [before], or joining
/// none there once none of it is left or a joined text is gone or can no
/// longer be joined, and joining one structure at both ends, as when the
/// two are bonded, no longer joining it at the head.
Document withLiveJoinedArrows(Document before, Document document) {
  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    final from = liveItems(before, document, arrow.fromItems);
    final to = [
      for (final ref in liveItems(before, document, arrow.toItems))
        if (!holdsItem(document, from, ref)) ref,
    ];
    var live =
        _equalRefs(from, arrow.fromItems) && _equalRefs(to, arrow.toItems)
        ? arrow
        : arrow.joiningItems(from, to);
    // A branch joins neither what the arrow's ends join nor what its other
    // branch does.
    final taken = [...from, ...to];
    for (final out in [true, false]) {
      final branch = out ? live.branchOut : live.branchIn;
      if (branch?.joins == null) continue;
      var item = liveItem(before, document, branch!.joins);
      if (taken.any((ref) => sameItem(document, ref, item))) item = null;
      if (item != null) taken.add(item);
      if (item != branch.joins) live = branchJoining(live, item, out: out);
    }
    if (!identical(live, arrow)) result = result.replaceArrow(id, live);
  }
  return result;
}

bool _equalRefs(List<ItemRef> a, List<ItemRef> b) =>
    a.length == b.length && a.indexed.every((e) => e.$2 == b[e.$1]);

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

/// How far to shift the items moving, once [placed], in molfile
/// coordinates, so that a structure among [movingAtoms] or a text among
/// [movingTexts] lines up with the item at the other end of an arrow
/// joining both, which stays: the line between their middles in a 15°
/// step, such as level, so the arrow is too. Only whole structures moved
/// count, as a structure partly moved changes shape. Of several items an
/// end joins as one, some may move while the rest stay
/// ([_partlyMovedShift]), and a plus an end joins may stay while one of
/// the items it stands between moves, so it follows by half
/// ([_plusFollowingShift]). Every such shift within [distance], except
/// along [skippedArrows].
List<LineSnap> joinedArrowShift(
  Document document,
  Point2 Function(Point2) placed,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  double distance,
  LabelMetrics metrics, {
  Set<int> skippedArrows = const {},
}) {
  bool? moves(List<ItemRef> refs) =>
      itemsMoveWith(document, refs, movingAtoms, movingTexts);
  final snaps = <LineSnap>[];
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    if (skippedArrows.contains(id)) continue;
    final from = joinedItems(document, arrow.fromItems, metrics);
    final to = joinedItems(document, arrow.toItems, metrics);
    if (from == null || to == null) continue;
    for (final (moved, fixed, movedRefs, fixedRefs) in [
      (from, to, arrow.fromItems, arrow.toItems),
      (to, from, arrow.toItems, arrow.fromItems),
    ]) {
      if (moves(fixedRefs) != false) continue;
      final snap = switch (moves(movedRefs)) {
        true => angleStepShift(
          pageToModel(fixed.middle),
          placed(pageToModel(moved.middle)),
        ),
        false => switch (movedRefs) {
          [ItemRef(:final textId?)] => _plusFollowingShift(
            document,
            placed,
            textId,
            fixed.middle,
            movingAtoms,
            movingTexts,
            metrics,
          ),
          _ => null,
        },
        null => _partlyMovedShift(
          document,
          placed,
          movedRefs,
          fixed.middle,
          movingAtoms,
          movingTexts,
          metrics,
        ),
      };
      if (snap != null && snap.shift.length < distance) snaps.add(snap);
    }
  }
  return snaps;
}

/// [angleStepShift] for the items [refs] an arrow's end joins as one when
/// some of them move whole and the rest stay, such as a nucleophile
/// dragged beside its substrate: how far to shift the movers, once
/// [placed], so the middle of the box around all the items' letters is in
/// a 15° step from [anchor], a point on the page. The middle moves by only
/// a part of the shift, as the box's edges go with it or stay, so the
/// shift is found by secants on how the middle answers. Null when an item
/// moves in part, none moves, or the middle doesn't answer.
LineSnap? _partlyMovedShift(
  Document document,
  Point2 Function(Point2) placed,
  List<ItemRef> refs,
  Point2 anchor,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  LabelMetrics metrics,
) {
  final boxes = <(Box, bool)>[];
  for (final ref in refs) {
    final item = joinedItem(document, ref, metrics);
    if (item == null) continue;
    final moving = movesWith(document, ref, movingAtoms, movingTexts);
    if (moving == null) return null;
    boxes.add((item.letters, moving));
  }
  if (!boxes.any((box) => box.$2)) return null;

  Point2 middleWith(Point2 shift) {
    var (minX, minY) = (double.infinity, double.infinity);
    var (maxX, maxY) = (-double.infinity, -double.infinity);
    for (final (box, moving) in boxes) {
      final corners = [
        box.topLeft,
        Point2(box.bottomRight.x, box.topLeft.y),
        box.bottomRight,
        Point2(box.topLeft.x, box.bottomRight.y),
      ];
      for (final corner in corners) {
        final model = pageToModel(corner);
        final point = moving ? placed(model) + shift : model;
        minX = math.min(minX, point.x);
        minY = math.min(minY, point.y);
        maxX = math.max(maxX, point.x);
        maxY = math.max(maxY, point.y);
      }
    }
    return Point2((minX + maxX) / 2, (minY + maxY) / 2);
  }

  return _followingShift(pageToModel(anchor), middleWith);
}

/// [angleStepShift] for a middle that moves by only a part of the shift
/// given to [middleWith], in molfile coordinates, such as that of several
/// items some of which move, or of a plus between an item that moves and
/// one that stays: how far to shift the movers so the middle is in a 15°
/// step from [from]. Found by secants on how the middle answers; null when
/// it doesn't.
LineSnap? _followingShift(
  Point2 from,
  Point2 Function(Point2 shift) middleWith,
) {
  final step = angleStepShift(from, middleWith(const Point2(0, 0)));
  if (step == null) return null;
  final across = Point2(-step.along.y, step.along.x);
  double off(double t) => (middleWith(across * t) - from).dot(across);
  var (previous, offPrevious) = (0.0, off(0));
  if (offPrevious.abs() < 1e-9) {
    return (shift: const Point2(0, 0), along: step.along);
  }
  // As if the middle moved with the shift, then corrected by the slope.
  var t = -offPrevious;
  for (var i = 0; i < 8; i++) {
    final offAt = off(t);
    if (offAt.abs() < 1e-9) return (shift: across * t, along: step.along);
    final slope = (offAt - offPrevious) / (t - previous);
    if (slope < 1e-6) return null;
    (previous, offPrevious) = (t, offAt);
    t -= offAt / slope;
  }
  return null;
}

/// [angleStepShift] for an arrow's end joining reaction plus [plusId] that
/// stays, between an item that moves whole and one that stays, so the
/// plus follows by half: how far to shift the movers, once [placed], so
/// the plus, where the layout would then put it ([plusFollowing]), is in a
/// 15° step from [anchor], a point on the page, such as straight above the
/// product the arrow goes down to. Null for anything else.
LineSnap? _plusFollowingShift(
  Document document,
  Point2 Function(Point2) placed,
  int plusId,
  Point2 anchor,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  LabelMetrics metrics,
) {
  final plusAt = plusFollowing(
    document,
    plusId,
    movingAtoms,
    movingTexts,
    metrics,
  );
  if (plusAt == null) return null;
  final origin = pageToModel(const Point2(0, 0));
  final moved = placed(origin);
  return _followingShift(
    pageToModel(anchor),
    (shift) => pageToModel(
      plusAt(modelToPage(moved + shift) - modelToPage(origin)),
    ),
  );
}

/// A free end of an arrow or of one of its branches, joined to nothing and
/// anchored to nothing: [which] it is, where it is on the page, the way on
/// from it, a unit vector, how far either side of that way what it joins
/// may be drawn, and where its line comes [from], the middle of the
/// arrow's curve or the branch's junction. For an arrow's own end, [other]
/// is what the arrow joins at its other end, or the structure it's
/// anchored to there.
typedef FreeEnd = ({
  ArrowEnd which,
  Point2 at,
  Point2 d,
  double tolerance,
  Point2 from,
  List<ItemRef> other,
});

/// The free ends of [arrow]: its tail, its head and its branches' ends, in
/// that order. Whatever joins a free end, snaps to one or is placed at one
/// asks here, so they all know the same ends.
List<FreeEnd> freeEndsOf(Molecule molecule, Arrow arrow) {
  final ends = _endsOf(arrow);
  return [
    if (ends != null && arrow.fromItems.isEmpty && arrow.tailPart == null)
      (
        which: ArrowEnd.tail,
        at: ends.tail,
        d: ends.tailOut,
        tolerance: betweenTolerance,
        from: ends.middle,
        other: [
          ...arrow.toItems,
          ?_structureOfPart(molecule, arrow.headPart),
        ],
      ),
    if (ends != null && arrow.toItems.isEmpty && arrow.headPart == null)
      (
        which: ArrowEnd.head,
        at: ends.head,
        d: ends.headOut,
        tolerance: betweenTolerance,
        from: ends.middle,
        other: [
          ...arrow.fromItems,
          ?_structureOfPart(molecule, arrow.tailPart),
        ],
      ),
    for (final out in [true, false])
      if (branchEnd(arrow, out: out) case final free?
          when free.branch.joins == null)
        (
          which: out ? ArrowEnd.branchOut : ArrowEnd.branchIn,
          at: free.end,
          d: free.ahead,
          tolerance: branchJoinTolerance,
          from: free.junction,
          other: const [],
        ),
  ];
}

/// Whether [point] lies ahead of [free], where what's dropped joins it:
/// within its tolerance of the way on from it, no further than
/// [JoinedArrowLayout.reach].
bool isAheadOf(FreeEnd free, Point2 point) {
  final ahead = point - free.at;
  return ahead.length <= JoinedArrowLayout.reach &&
      (ahead.length == 0 ||
          ahead.unit.dot(free.d) >= math.cos(free.tolerance));
}

/// Whether [box] reaches ahead of [free], where an item drawn in it could
/// be joined by it once dropped there ([_joinedAt]).
bool reachesAheadOf(FreeEnd free, Box box) => boxReachesAhead(
  box,
  free.at,
  free.d,
  reach: JoinedArrowLayout.reach,
  tolerance: free.tolerance,
);

/// Where the middle of an item goes to stand ahead of [free], on its line:
/// with the side facing the end, [reach] from its middle, the reaction's gap
/// from the end ([reactionGap], as [gapOf]), so the arrow keeps its length
/// once joined.
Point2 aheadOfFreeEnd(
  FreeEnd free,
  double reach,
  double Function(ItemRef) gapOf,
) {
  final gap = free.other.isEmpty
      ? JoinedArrowLayout.gap
      : gapOf(free.other.first);
  return free.at + free.d * (gap + reach);
}

/// [document] with the free ends of its arrows joining what they
/// come up to, where [_joinedAt] finds it in [laidOut], the document laid
/// out after the move: a structure among [movedAtoms], moved whole, or a
/// text among [movedTexts], for an arrow that stays, so an item dragged up
/// to an arrow joins it as an arrow dragged up to an item does, or an item
/// that stays, for an arrow among [movedArrows] or one following an item
/// it joins that moves. What's nearest a free end joins it only then, so
/// an end left beside an item with Shift stays free. [excluded] atoms,
/// such as the legend's fragments, join none.
Document withArrowsJoiningMoved(
  Document document,
  Document laidOut,
  Set<int> movedAtoms,
  Set<int> movedTexts,
  LabelMetrics metrics, {
  Set<int> movedArrows = const {},
  Set<int> excluded = const {},
}) {
  if (movedAtoms.isEmpty && movedTexts.isEmpty && movedArrows.isEmpty) {
    return document;
  }
  final molecule = laidOut.molecule;
  bool? moves(ItemRef ref) => movesWith(laidOut, ref, movedAtoms, movedTexts);
  List<JoinedItem>? items;
  List<JoinedItem>? forBranches;
  var result = document;
  for (final MapEntry(key: id, value: arrow) in laidOut.arrows.entries) {
    final joined = arrowItems(arrow).map(moves).toSet();
    if (joined.contains(null)) continue;
    final arrowMoves = movedArrows.contains(id) || joined.contains(true);
    var (from, to) = (arrow.fromItems, arrow.toItems);
    final branches = <bool, ItemRef>{};
    for (final free in freeEndsOf(molecule, arrow)) {
      final ItemRef? found;
      if (free.which.isBranch) {
        forBranches ??= joinableItems(laidOut, metrics, skippedAtoms: excluded);
        found = _branchJoinedAt(
          laidOut,
          forBranches,
          arrow,
          metrics,
          out: free.which == ArrowEnd.branchOut,
        );
      } else {
        items ??= joinableItems(
          laidOut,
          metrics,
          skippedAtoms: excluded,
          withPluses: true,
        );
        found = _joinedAt(
          laidOut,
          items,
          free.at,
          free.d,
          free.from,
          metrics,
          not: [...free.other, ...(free.which == ArrowEnd.head ? from : to)],
          tolerance: free.tolerance,
        );
      }
      if (found == null) continue;
      final foundMoves = moves(found);
      if (foundMoves == null || foundMoves == arrowMoves) continue;
      switch (free.which) {
        case ArrowEnd.tail:
          from = [found];
        case ArrowEnd.head:
          to = [found];
        case ArrowEnd.branchOut:
          branches[true] = found;
        case ArrowEnd.branchIn:
          branches[false] = found;
      }
    }
    if (!identical(from, arrow.fromItems) || !identical(to, arrow.toItems)) {
      if (result.arrows[id] case final kept?) {
        result = result.replaceArrow(id, kept.joiningItems(from, to));
      }
    }
    for (final MapEntry(key: out, value: found) in branches.entries) {
      if (result.arrows[id] case final kept?) {
        result = result.replaceArrow(id, branchJoining(kept, found, out: out));
      }
    }
  }
  return result;
}

/// How far to shift the items moving, once [placed], in molfile
/// coordinates, so that a structure among [movingAtoms], moved whole, or a
/// text among [movingTexts] that would join a free end of an arrow other
/// than [movedArrows], beyond it or onto the arrow between it and the
/// arrow's middle, lies on the line out from that end, which then points
/// at its middle. Every such shift within [distance]. [excluded] atoms,
/// such as the legend's fragments, join none, so they don't snap.
List<LineSnap> freeArrowEndShift(
  Document document,
  Point2 Function(Point2) placed,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  double distance,
  LabelMetrics metrics, {
  Set<int> movedArrows = const {},
  Set<int> excluded = const {},
}) {
  final ends = [
    for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
      if (!movedArrows.contains(id))
        for (final free in freeEndsOf(document.molecule, arrow))
          // A branch's end comes to what it joins, so nothing snaps to it.
          if (!free.which.isBranch) free,
  ];
  if (ends.isEmpty) return const [];
  final gapOf = reactionGap(document, metrics);
  final origin = pageToModel(const Point2(0, 0));
  Point2 toModel(Point2 v) => pageToModel(v) - origin;
  final snaps = <LineSnap>[];
  for (final item in movingItems(
    document,
    movingAtoms,
    movingTexts,
    metrics,
    skippedAtoms: excluded,
    withPluses: true,
  )) {
    final box = item.box;
    final half = (box.bottomRight - box.topLeft) * 0.5;
    final middle = modelToPage(placed(pageToModel(item.middle)));
    for (final free in ends) {
      if (holdsItem(document, free.other, item.ref)) continue;
      final (end, d) = (free.at, free.d);
      final along = (middle - end).dot(d);
      // Onto the arrow near its end counts too, as it joins there, but
      // not for a plus, which joins only ahead of the end.
      final behind = _isPlus(document, item.ref)
          ? 0.0
          : -end.distanceTo(free.from);
      if (along <= behind) continue;
      final extent = d.x.abs() * half.x + d.y.abs() * half.y;
      final beyond = along - extent;
      if (beyond > JoinedArrowLayout.reach) continue;
      final n = Point2(d.y, -d.x);
      final ahead = aheadOfFreeEnd(free, extent, gapOf) - middle;
      final shift = toModel(n * ahead.dot(n));
      if (shift.length >= distance) continue;
      snaps.add((shift: shift, along: toModel(d).unit));
      final spaced = toModel(d * ahead.dot(d));
      if (spaced.length < distance) {
        snaps.add((shift: spaced, along: toModel(n).unit));
      }
    }
  }
  return snaps;
}

/// [document] with the free end of each branch of a reaction arrow
/// brought to what it joins ([withBranchEndAt]), as an arrow's ends come
/// to what they join, so the item stays where it is and the branch
/// stretches and turns to reach it. The document itself when every end is
/// in place already.
Document laidOutBranchEnds(Document document, LabelMetrics metrics) {
  final joined = [
    for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
      for (final out in [true, false])
        if ((out ? arrow.branchOut : arrow.branchIn)?.joins != null) (id, out),
  ];
  if (joined.isEmpty) return document;
  final gapOf = reactionGap(document, metrics);
  var result = document;
  for (final (id, out) in joined) {
    result = withBranchEndAt(result, id, metrics, out: out, gapOf: gapOf);
  }
  return result;
}

/// [document] with the free end of arrow [arrowId]'s branch going [out],
/// or coming in, brought to what it joins, which stays where it is, as an
/// arrow's end is brought to what it joins: the reaction's gap
/// ([reactionGap], or [gapOf]) clear of the item, measured as for an
/// arrow's ends, along the way the branch arrives there, through the
/// item's middle ([joinedEndAt]). A branch that's one arc ([isArcBranch]),
/// or made one for [arc], stays one: the arc that leaves the curve at the
/// junction and runs on through the item's middle, its end the gap clear
/// along it ([_branchArcEnd]), as an arc joining two items stays on its
/// circle ([_onArc]), so a cycle made round through both branches of an
/// arrow has them on its circle; one that would turn too far for that
/// ends on the line from the junction to the item's middle instead. Any
/// other branch keeps its shape as a dragged end does ([branchEndingAt]),
/// so turning its tangent takes the end round the item; as the way it
/// arrives depends on where its end is, the angle it arrives at is searched
/// for near the one it has ([_zeroNear]), or, when none will do, its end
/// goes on the line from the junction to the item's middle. Going round
/// and round instead, end to way and way to end, as for a curved arrow
/// joining two items ([_curvedBetween]), was tried first: beside a text's
/// corner the gap changes so fast with the way that it swung further each
/// round and never settled. With
/// [along] given, a unit direction on the page into the end for a branch
/// going out and out of it for one coming in, it arrives that way instead,
/// as a cycle made round has it run along its circle, its tangents' reach
/// and points left out. The document itself when the branch joins nothing
/// or is in place already.
Document withBranchEndAt(
  Document document,
  int arrowId,
  LabelMetrics metrics, {
  required bool out,
  Point2? along,
  bool arc = false,
  double Function(ItemRef)? gapOf,
}) {
  final arrow = document.arrows[arrowId];
  final before = out ? arrow?.branchOut : arrow?.branchIn;
  final ref = before?.joins;
  if (arrow == null || before == null || ref == null) return document;
  if (arrow.kind != ArrowKind.reaction) return document;
  final item = _end(document, [ref], metrics);
  if (item == null) return document;
  final gap = (gapOf ?? reactionGap(document, metrics))(ref);
  final main = ArrowPath(arrow);
  final frame = branchFrame(main, before);
  final d = frame.direction;
  final left = Point2(d.y, -d.x);
  final scale = modelToPage(const Point2(1, 0)).x;
  // Between the way the branch runs, into its end going out and out of it
  // coming in, and the way it runs on the page away from its junction.
  Point2 onward(Point2 v) => out ? v : v * -1;
  ArrowBranch ending(Point2 end, Point2 endDirection) {
    final offset = end - frame.junction;
    final turn = d.angle - endDirection.angle;
    return before.copyWith(
      along: offset.dot(d) / scale,
      across: offset.dot(left) / scale,
      angle: math.atan2(math.sin(turn), math.cos(turn)),
      reach: () => null,
      junctionReach: () => null,
      points: const [],
    );
  }

  var branch = before;
  if (along == null && (arc || isArcBranch(main, before, out: out))) {
    final onArc = _branchArcEnd(
      document,
      item,
      frame.junction,
      onward(d),
      metrics,
      gap,
    );
    final towards = item.item.middle - frame.junction;
    if (onArc != null) {
      branch = ending(onArc.end, onward(onArc.arriving));
    } else if (towards.length > 1e-9) {
      // Turning too far to run on through the middle, it heads straight
      // for it, an arc of the line from the junction.
      branch = branchEndingAt(
        main,
        before,
        _endBeside(document, item, towards.unit * -1, metrics, gap),
        out: out,
      );
    }
  } else if (along != null) {
    branch = ending(
      _endBeside(document, item, onward(along) * -1, metrics, gap),
      along,
    );
  } else {
    // It keeps its angle at the end from the line from the junction
    // ([branchEndingAt]), so it arrives at angle φ once its end, the gap
    // clear of the item along φ, has the line from the junction at φ less
    // that angle.
    final runs = out
        ? frame.end - frame.junction
        : frame.junction - frame.end;
    final atEnd = math.atan2(
      runs.cross(frame.endDirection),
      runs.dot(frame.endDirection),
    );
    Point2 endAt(double angle) =>
        _endBeside(document, item, unitAt(angle) * -1, metrics, gap);
    double off(double angle) {
      final turn = (endAt(angle) - frame.junction).angle + atEnd - angle;
      return math.atan2(math.sin(turn), math.cos(turn));
    }

    final towards = item.item.middle - frame.junction;
    final end = switch (_zeroNear(off, onward(frame.endDirection).angle)) {
      final angle? => endAt(angle),
      null when towards.length > 1e-9 => _endBeside(
        document,
        item,
        towards.unit * -1,
        metrics,
        gap,
      ),
      null => null,
    };
    if (end != null && end.distanceTo(frame.end) >= 1e-9) {
      branch = branchEndingAt(main, before, end, out: out);
    }
  }
  if (identical(branch, before) ||
      (branchFrame(main, branch).end.distanceTo(frame.end) < 1e-6 &&
          (branch.angle - before.angle).abs() < 1e-9 &&
          branch.reach == before.reach &&
          branch.junctionReach == before.junctionReach &&
          branch.points.length == before.points.length)) {
    return document;
  }
  final placed = branch;
  return document.replaceArrow(
    arrowId,
    out
        ? arrow.copyWith(branchOut: () => placed)
        : arrow.copyWith(branchIn: () => placed),
  );
}

/// The angle nearest [start] where [off], an angle in radians that turns
/// smoothly with it, is 0: stepping out from [start] either way, up to a
/// quarter turn, until [off] changes sign, not where it wraps round from a
/// half turn to minus one, then halving the step. Null when none is.
double? _zeroNear(double Function(double) off, double start) {
  const step = math.pi / 32;
  if (off(start).abs() < 1e-12) return start;
  for (var i = 0; i < 16; i++) {
    for (final sign in const [1.0, -1.0]) {
      var (a, b) = (start + sign * i * step, start + sign * (i + 1) * step);
      var offA = off(a);
      final offB = off(b);
      if (offA * offB > 0 || (offA - offB).abs() > math.pi) continue;
      for (var j = 0; j < 60; j++) {
        final m = (a + b) / 2;
        final offM = off(m);
        if (offA * offM <= 0) {
          b = m;
        } else {
          (a, offA) = (m, offM);
        }
      }
      return (a + b) / 2;
    }
  }
  return null;
}

/// Where the free end of a branch that's one arc goes to stand the [gap]
/// clear of [item]: on the arc that leaves [junction] along [leaving], the
/// way the branch runs from there on the page, and runs on through the
/// item's middle, measured along the arc's tangent there, as [_onArc] puts
/// an arrow's end, with the way the arc runs on at the end, away from the
/// junction. Null when the item's middle is at the junction, when the end
/// would come before the junction, or when the arc would turn more than
/// [maxArrowAngle] at either end.
({Point2 end, Point2 arriving})? _branchArcEnd(
  Document document,
  _End item,
  Point2 junction,
  Point2 leaving,
  LabelMetrics metrics,
  double gap,
) {
  final middle = item.item.middle;
  final chord = middle - junction;
  if (chord.length < 1e-9) return null;
  final half = chord.angle - leaving.angle;
  final sweep = 2 * math.atan2(math.sin(half), math.cos(half));
  if (sweep.abs() / 2 > maxArrowAngle) return null;
  final circle = _arcCircle(junction, middle, sweep);
  if (circle == null) {
    final u = chord.unit;
    final end = _endBeside(document, item, u * -1, metrics, gap);
    return (end - junction).dot(u) > 0 ? (end: end, arriving: u) : null;
  }
  final (:centre, :radius, :sign, leaving: _, :arriving) = circle;
  final (_, distance) = _middleAndEnd(
    document,
    item,
    arriving * -1,
    metrics,
    gap,
  );
  final back = _chordTurn(distance, radius);
  final rest = sweep.abs() - back;
  if (rest <= 1e-9) return null;
  final end = centre + _turned(middle - centre, -sign * back);
  return (
    end: end,
    arriving: unitAt((end - junction).angle + sign * rest / 2),
  );
}

/// [document] with what the branches of arrow [arrowId] join moved whole
/// to their mirror images across the line between the arrow's ends, as
/// Other Side mirrors the branches across it ([Arrow.reflectedShape]), so
/// they take what they join to the other side, with what reaction pluses
/// join to it, as CO + H₂ goes as one. What the arrow's tail or head joins
/// stays. Each item keeps its own orientation, moved by where its middle
/// goes.
Document withBranchItemsTurnedOver(
  Document document,
  int arrowId,
  LabelMetrics metrics,
) {
  final arrow = document.arrows[arrowId];
  if (arrow == null) return document;
  final a = modelToPage(arrow.tail);
  final chord = modelToPage(arrow.head) - a;
  if (chord.length < 1e-9) return document;
  final u = chord.unit;
  final ended = [...arrow.fromItems, ...arrow.toItems];
  final moved = <ItemRef>[];
  var result = document;
  for (final ref in [?arrow.branchOut?.joins, ?arrow.branchIn?.joins]) {
    final group = [
      for (final member in _joinedByPluses(result, ref))
        if (!holdsItem(result, ended, member) &&
            !holdsItem(result, moved, member))
          member,
    ];
    final item = joinedItem(result, ref, metrics);
    if (item == null || !holdsItem(result, group, ref)) continue;
    final across = item.middle - a;
    final shift = (u * across.dot(u) - across) * 2;
    for (final member in group) {
      result = _movedItem(result, member, shift);
    }
    moved.addAll(group);
  }
  return result;
}

/// [ref] and everything joined to it through reaction pluses, the pluses
/// included, but not through arrows, each structure once.
List<ItemRef> _joinedByPluses(Document document, ItemRef ref) {
  final molecule = document.molecule;
  final group = [ref];
  bool has(ItemRef? item) =>
      group.any((member) => sameItem(document, member, item));
  for (var grew = true; grew;) {
    grew = false;
    for (final MapEntry(key: id, value: text) in document.texts.entries) {
      if (!isReactionPlus(text) || isReagentSign(document, text)) continue;
      final sides = [?text.plusAfter, ?text.plusBefore];
      if (has(ItemRef.text(id)) || !sides.any(has)) continue;
      group.add(ItemRef.text(id));
      for (final side in sides) {
        final exists = switch (side.atomId) {
          final atomId? => molecule.atoms.containsKey(atomId),
          null => document.texts.containsKey(side.textId),
        };
        if (exists && !has(side)) group.add(side);
      }
      grew = true;
    }
  }
  return group;
}

/// [document] with item [ref] moved whole by [shift] on the page.
Document _movedItem(Document document, ItemRef ref, Point2 shift) {
  final delta = pageShiftToModel(shift);
  if (ref.textId case final textId?) {
    final text = document.texts[textId]!;
    return document.replaceText(textId, text.movedTo(text.position + delta));
  }
  return movedStructure(
    document,
    structureOf(document.molecule, ref.atomId!),
    delta,
  );
}

/// [document] with the free end of arrow [arrowId]'s branch going [out],
/// or coming in, joining the item it's dropped at ([_branchJoinedAt]), or
/// nothing when none is, or when [joins] is false, as with Shift.
/// [excluded] atoms, such as the legend's fragments, join none.
Document withBranchJoinedWhereDropped(
  Document document,
  int arrowId,
  LabelMetrics metrics, {
  required bool out,
  bool joins = true,
  Set<int> excluded = const {},
}) {
  final arrow = document.arrows[arrowId];
  final free = arrow == null ? null : branchEnd(arrow, out: out);
  if (arrow == null || free == null) return document;
  final found = joins
      ? _branchJoinedAt(
          document,
          joinableItems(document, metrics, skippedAtoms: excluded),
          arrow,
          metrics,
          out: out,
        )
      : null;
  if (found == free.branch.joins) return document;
  return document.replaceArrow(
    arrowId,
    branchJoining(arrow, found, out: out),
  );
}

/// [document] with the branches of arrows [arrowIds], moved alone,
/// letting go of what they join and joining what their free ends are
/// dropped at instead ([withBranchJoinedWhereDropped]), or nothing when
/// [joins] is false, as with Shift, as the arrows' own ends do.
Document withBranchesJoinedWhereDropped(
  Document document,
  Iterable<int> arrowIds,
  LabelMetrics metrics, {
  bool joins = true,
  Set<int> excluded = const {},
}) {
  var result = document;
  for (final id in arrowIds) {
    for (final out in [true, false]) {
      final arrow = result.arrows[id];
      if ((out ? arrow?.branchOut : arrow?.branchIn) == null) continue;
      result = withBranchJoinedWhereDropped(
        result.replaceArrow(id, branchJoining(arrow!, null, out: out)),
        id,
        metrics,
        out: out,
        joins: joins,
        excluded: excluded,
      );
    }
  }
  return result;
}

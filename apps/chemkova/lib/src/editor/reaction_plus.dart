// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'attached_texts.dart';
import 'brackets.dart';
import 'coefficients.dart';
import 'coordinates.dart';
import 'geometry.dart';
import 'joined_arrows.dart';
import 'joined_items.dart';
import 'label_metrics.dart';
import 'reagents.dart';

abstract final class ReactionPlusLayout {
  /// How far beside a plus a structure or text still joins it.
  static const reach = joinReach;

  /// From what's drawn of the one item a plus joins to the plus's box, in
  /// a reaction without a plus between two items, which otherwise sets it
  /// ([reactionGap]).
  static const gap = 0.5 * AcsStyle.bondLength;

  /// The least gap [plusGap] gives, so labels never touch what's beside
  /// them.
  static const minGap = 0.25 * AcsStyle.bondLength;
}

/// The runs of a reaction plus.
const plusRuns = [TextRun('+')];

/// Whether [text] is a lone + on the line, as in Na⁺ + e⁻ or A + B → C,
/// whether or not it stands at a bracket.
bool isPlusSign(TextItem text) =>
    text.runs.length == 1 &&
    text.runs.single.text == '+' &&
    text.runs.single.script == TextScript.normal;

/// The runs of a reaction minus, which marks a reagent an arrow removes,
/// as in − H₂O above it.
const minusRuns = [TextRun('−')];

/// Whether [text] is a lone − on the line, the minus that auto-formatting
/// makes of a hyphen typed on its own.
bool isMinusSign(TextItem text) =>
    text.runs.length == 1 &&
    text.runs.single.text == '−' &&
    text.runs.single.script == TextScript.normal;

/// Whether [text] is a lone + or − on the line: a reaction plus, a minus,
/// or the sign of a reagent on an arrow ([isReagentSign]).
bool isSignText(TextItem text) => isPlusSign(text) || isMinusSign(text);

/// Whether [text] is a reaction plus between items. A + at a bracket's
/// corner is the charge of what it encloses instead, one before a reagent
/// on an arrow its sign ([isReagentSign]), which the layout of pluses
/// leaves alone, as it stands beside nothing it can join, and one written
/// on an arrow alone a sign waiting for its reagent ([isLoneArrowSign]).
bool isReactionPlus(TextItem text) =>
    isPlusSign(text) && text.onBracket == null && text.onArrow == null;

/// Whether [text] is a + or − written on an arrow before its reagent is,
/// as when + is typed above an arrow first and H₂O after it, which then
/// takes it as its sign ([withLoneSignsClaimed]).
bool isLoneArrowSign(TextItem text) =>
    isSignText(text) && text.onArrow != null;

/// The items plus [plusId] stands between where it is, as an arrow there
/// would join them: the nearest two drawn on opposite sides of it
/// ([pairAround]), or else the nearest in any direction
/// ([nearestAround]), by the atom of it nearest the plus, which it then
/// stands by. The first is the one that comes before the plus in reading
/// order ([readsBefore]). Fragments of the legend [skippedAtoms] stand
/// beside none.
(ItemRef?, ItemRef?) plusNeighboursAt(
  Document document,
  int plusId,
  LabelMetrics metrics, {
  Set<int> skippedAtoms = const {},
}) {
  final at = modelToPage(document.texts[plusId]!.position);
  final near = itemsNear(
    document,
    at,
    metrics,
    skippedAtoms: skippedAtoms,
    skippedTexts: {plusId},
  );
  if (pairAround(document, near, at, metrics)
      case (final first, final second)?) {
    return (first.item.ref, second.item.ref);
  }
  final beside = nearestAround(near);
  if (beside == null) return (null, null);
  return readsBefore(beside.point, at)
      ? (beside.anchor, null)
      : (null, beside.anchor);
}

/// How far reaction plus [id] stands from each of the two items it joins,
/// between their boxes, once laid out halfway between them, kept between
/// [ReactionPlusLayout.minGap] and [ReactionPlusLayout.reach], or null
/// when it joins fewer than two.
double? plusGap(
  Document document,
  int id,
  TextItem text,
  LabelMetrics metrics,
) {
  final after = joinedItem(document, text.plusAfter, metrics);
  final before = joinedItem(document, text.plusBefore, metrics);
  if (after == null || before == null) return null;
  final (start, end, d) = _between(document, after, before, metrics);
  final (topLeft, bottomRight) = metrics.textBox(id, text);
  final half = (bottomRight - topLeft) * 0.5;
  final extent = d.x.abs() * half.x + d.y.abs() * half.y;
  final gap = (end - start).dot(d) / 2 - extent;
  return math.min(
    math.max(gap, ReactionPlusLayout.minGap),
    ReactionPlusLayout.reach,
  );
}

/// Where the line from [after]'s middle to [before]'s leaves their boxes,
/// and its direction, a unit vector. Each box takes in the brackets around
/// its item and more that the line leaves, but not ones around both, so a
/// plus after a brace around resonance forms stands clear of the brace,
/// and one between forms inside it clear of each form.
///
/// [afterShift] and [beforeShift] are how far, on the page, each item has
/// been moved from where it stands in [document], so its brackets go with
/// it, as when finding where a plus would go while an item is dragged.
(Point2, Point2, Point2) _between(
  Document document,
  JoinedItem after,
  JoinedItem before,
  LabelMetrics metrics, {
  Point2 afterShift = const Point2(0, 0),
  Point2 beforeShift = const Point2(0, 0),
}) {
  final between = before.middle - after.middle;
  final d = between.length < 1e-9 ? const Point2(1, 0) : between.unit;
  Box boxOf(JoinedItem item, JoinedItem other, Point2 way) {
    final shift = identical(item, after) ? afterShift : beforeShift;
    return _bracketsApart(
      document,
      item,
      item.middle - shift,
      way,
      metrics,
      other: other,
    ).map((frame) => shiftedBox(frame, shift)).fold(item.box, _around);
  }
  return (
    after.middle +
        d * exitDistance(boxOf(after, before, d), after.middle, d),
    before.middle -
        d * exitDistance(boxOf(before, after, d * -1), before.middle, d * -1),
    d,
  );
}

/// [box] moved by [shift].
Box shiftedBox(Box box, Point2 shift) =>
    (topLeft: box.topLeft + shift, bottomRight: box.bottomRight + shift);

JoinedItem _shiftedItem(JoinedItem item, Point2 shift) => (
  ref: item.ref,
  box: shiftedBox(item.box, shift),
  letters: shiftedBox(item.letters, shift),
  middle: item.middle + shift,
);

/// Where reaction plus [id], between two items, would stand on the page
/// once the one of them among [movingAtoms], moved whole, or
/// [movingTexts] is moved on the page by the shift given, while the other
/// stays, as the layout ([laidOutPluses]) would put it; null when the plus
/// itself moves, or not exactly one of its two items moves whole. So an
/// arrow from the plus can be lined up while one item is dragged.
Point2 Function(Point2)? plusFollowing(
  Document document,
  int id,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  LabelMetrics metrics,
) {
  final text = document.texts[id];
  if (text == null || !isReactionPlus(text) || movingTexts.contains(id)) {
    return null;
  }
  final after = joinedItem(document, text.plusAfter, metrics);
  final before = joinedItem(document, text.plusBefore, metrics);
  if (after == null || before == null) return null;
  final afterMoves = movesWith(document, after.ref, movingAtoms, movingTexts);
  final beforeMoves = movesWith(
    document,
    before.ref,
    movingAtoms,
    movingTexts,
  );
  if (afterMoves == null ||
      beforeMoves == null ||
      afterMoves == beforeMoves) {
    return null;
  }
  return (shift) {
    final afterShift = afterMoves ? shift : const Point2(0, 0);
    final beforeShift = beforeMoves ? shift : const Point2(0, 0);
    final (start, end, _) = _between(
      document,
      _shiftedItem(after, afterShift),
      _shiftedItem(before, beforeShift),
      metrics,
      afterShift: afterShift,
      beforeShift: beforeShift,
    );
    return (start + end) * 0.5;
  };
}

/// The frames of the brackets around [item] and more that a plus going
/// from [from] along [d], a unit vector, leaves ([bracketBoxesApart]),
/// leaving out ones around [other] too, the item on its other side.
List<Box> _bracketsApart(
  Document document,
  JoinedItem item,
  Point2 from,
  Point2 d,
  LabelMetrics metrics, {
  JoinedItem? other,
}) {
  final (atoms, texts) = _partsOf(document, item.ref);
  final (apartAtoms, apartTexts) = other == null
      ? (const <int>{}, const <int>{})
      : _partsOf(document, other.ref);
  return bracketBoxesApart(
    document,
    atoms,
    texts,
    from,
    d,
    metrics,
    apartAtoms: apartAtoms,
    apartTexts: apartTexts,
  );
}

/// The atoms of the structure [ref] stands for, or the text it is.
(Set<int>, Set<int>) _partsOf(Document document, ItemRef ref) =>
    switch (ref.atomId) {
      final atomId? => (structureOf(document.molecule, atomId), const {}),
      null => (const {}, {ref.textId!}),
    };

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

/// [document] with every reaction plus that stands between two items put
/// on the line between their middles, halfway between where it leaves
/// their boxes, and one beside a single item by the atom it stands by, or
/// a text's middle, on the side the plus is on, at its angle snapped near
/// steps of 45°, or level with the item's middle in the level band
/// through it ([besideLine]), its reaction's gap ([reactionGap]) clear of
/// what's drawn that way, brackets included, so it can be taken round an
/// atom. Pluses beside nothing stay where they are.
Document laidOutPluses(Document document, LabelMetrics metrics) {
  var result = document;
  double Function(ItemRef)? gapOf;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (!isReactionPlus(text)) continue;
    final after = joinedItem(document, text.plusAfter, metrics);
    final before = joinedItem(document, text.plusBefore, metrics);
    final Point2 at;
    if (after != null && before != null) {
      final (start, end, _) = _between(document, after, before, metrics);
      at = (start + end) * 0.5;
    } else if (after ?? before case final beside?) {
      final ref = (text.plusAfter ?? text.plusBefore)!;
      final (topLeft, bottomRight) = metrics.textBox(id, text);
      final half = (bottomRight - topLeft) * 0.5;
      final line = besideLine(
        document,
        ref,
        modelToPage(text.position),
        metrics,
      );
      final anchor = line?.anchor ?? anchorOf(document, ref, metrics)!;
      final d = line?.direction ?? Point2(after != null ? 1 : -1, 0);
      gapOf ??= reactionGap(document, metrics);
      final gap = gapOf(ref);
      final frames = _bracketsApart(document, beside, anchor, d, metrics);
      final double clear;
      if (ref.atomId case final atomId?) {
        final atoms = structureOf(document.molecule, atomId);
        clear =
            clearDistance(
              document.molecule,
              atoms,
              anchor,
              d,
              metrics,
              gap,
              around: [...boxesAround(document, atoms, metrics), ...frames],
            ) ??
            gap;
      } else {
        clear =
            exitDistance(frames.fold(beside.box, _around), anchor, d) + gap;
      }
      at = anchor + d * (clear + d.x.abs() * half.x + d.y.abs() * half.y);
    } else {
      continue;
    }
    if (modelToPage(text.position).distanceTo(at) < 1e-9) continue;
    result = result.replaceText(id, text.movedTo(pageToModel(at)));
  }
  return result;
}

/// [to], a change from [from], with each reaction plus that joins a
/// single item and didn't move itself moved as far as the atom it stands
/// by did ([anchorOf]), as a plus beside one item takes its side from
/// where it is, so it stays on that side when the item moves without it.
Document withPlusesCarried(
  Document from,
  Document to,
  LabelMetrics metrics,
) {
  var result = to;
  final origin = pageToModel(const Point2(0, 0));
  for (final MapEntry(key: id, value: text) in to.texts.entries) {
    if (!isReactionPlus(text)) continue;
    final ref = text.plusAfter ?? text.plusBefore;
    if (ref == null || (text.plusAfter != null && text.plusBefore != null)) {
      continue;
    }
    final old = from.texts[id];
    if (old == null || old.position.distanceTo(text.position) > 1e-9) {
      continue;
    }
    final was = anchorOf(from, ref, metrics);
    final now = anchorOf(to, ref, metrics);
    if (was == null || now == null) continue;
    final shift = now - was;
    if (shift.length < 1e-9) continue;
    result = result.replaceText(
      id,
      text.movedTo(text.position + pageToModel(shift) - origin),
    );
  }
  return result;
}

/// [document] after a change from [before], with pluses beside a
/// structure whose atom is gone given another atom of it in [before], and
/// left beside nothing on that side once none of it is left or a text
/// beside them is gone or can no longer stand there, such as one that
/// became a reagent on an arrow. A reagent's sign goes with its reagent:
/// deleted with it, as a text's number is with its text, and freed once
/// it's no longer on an arrow. A sign is one that stands before a reagent
/// now, such as a + just dragged there, or that stood before its reagent
/// until it went, so one dropped elsewhere joins as a plus.
Document withLivePluses(Document before, Document document) {
  var result = document;
  ItemRef? live(ItemRef? ref) => liveItem(before, document, ref);

  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.plusAfter == null && text.plusBefore == null) continue;
    final was = before.texts[id];
    final stoodBefore =
        was != null &&
        isReagentSign(before, was) &&
        was.plusBefore == text.plusBefore &&
        text.plusAfter == null;
    if (stoodBefore || isReagentSign(document, text)) {
      final (still, gone) = _liveReagent(before, document, text.plusBefore!);
      if (gone) {
        result = result.removeText(id);
      } else if (still != text.plusBefore) {
        result = result.replaceText(id, text.joiningPlus(null, still));
      }
      continue;
    }
    if (!isReactionPlus(text)) {
      result = result.replaceText(id, text.joiningPlus(null, null));
      continue;
    }
    final after = live(text.plusAfter);
    final beforeRef = live(text.plusBefore);
    if (after != text.plusAfter || beforeRef != text.plusBefore) {
      result = result.replaceText(id, text.joiningPlus(after, beforeRef));
    }
  }
  return result;
}

/// The reagent [ref] stands for in [document] after a change from
/// [before], or null once it's no longer on an arrow, and whether it's
/// gone altogether: a structure whose atom is gone by another atom of it
/// in [before], gone once none is left, or a text gone or no longer on an
/// arrow.
(ItemRef?, bool) _liveReagent(
  Document before,
  Document document,
  ItemRef ref,
) {
  if (ref.atomId case final atomId?) {
    final molecule = document.molecule;
    var atom = molecule.atoms.containsKey(atomId) ? atomId : null;
    if (atom == null && before.molecule.atoms.containsKey(atomId)) {
      final left = structureOf(
        before.molecule,
        atomId,
      ).where(molecule.atoms.containsKey);
      if (left.isEmpty) return (null, true);
      atom = left.reduce(math.min);
    }
    if (atom == null || !isReagent(document, atom)) return (null, false);
    return (ItemRef.atom(atom), false);
  }
  final textId = ref.textId!;
  if (!document.texts.containsKey(textId)) {
    return (null, before.texts.containsKey(textId));
  }
  return (arrowOfReagent(document, ref) != null ? ref : null, false);
}

/// How far to shift the items moving, once [placed], in molfile
/// coordinates, so that a structure among [movingAtoms] or a text among
/// [movingTexts] lines up with the item a plus joins it to, which stays:
/// the line between their middles in a 15° step, such as level, as for
/// arrows ([joinedArrowShift]). Only whole structures moved count. Every
/// such shift within [distance].
List<LineSnap> joinedPlusShift(
  Document document,
  Point2 Function(Point2) placed,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  double distance,
  LabelMetrics metrics,
) {
  bool? moves(ItemRef ref) =>
      movesWith(document, ref, movingAtoms, movingTexts);
  final origin = pageToModel(const Point2(0, 0));

  final snaps = <LineSnap>[];
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (!isReactionPlus(text)) continue;
    final after = joinedItem(document, text.plusAfter, metrics);
    final before = joinedItem(document, text.plusBefore, metrics);
    if (after == null || before == null) continue;
    for (final (moved, fixed) in [(after, before), (before, after)]) {
      if (moves(moved.ref) != true || moves(fixed.ref) != false) continue;
      final middle = placed(pageToModel(moved.middle));
      final snap = angleStepShift(pageToModel(fixed.middle), middle);
      if (snap == null || snap.shift.length >= distance) continue;
      snaps.add(snap);
      // Along that line, its gap at the plus the one the reaction already
      // uses, from its other pluses, so uneven pluses rarely arise.
      final u = (modelToPage(pageToModel(fixed.middle) + snap.along) -
              fixed.middle)
          .unit;
      final (topLeft, bottomRight) = metrics.textBox(id, text);
      final half = (bottomRight - topLeft) * 0.5;
      final gap = reactionGap(
        document,
        metrics,
        skippedPluses: {id},
      )(fixed.ref);
      final apart =
          exitDistance(fixed.box, fixed.middle, u) +
          2 * (gap + u.x.abs() * half.x + u.y.abs() * half.y) +
          exitDistance(moved.box, moved.middle, u * -1);
      final along = (modelToPage(middle) - fixed.middle).dot(u);
      final spaced = pageToModel(u * (apart - along)) - origin;
      if (spaced.length < distance) {
        snaps.add((
          shift: spaced,
          along: (pageToModel(u.perpendicular) - origin).unit,
        ));
      }
    }
  }
  return snaps;
}

/// [document] with reaction pluses that stand beside nothing on a side
/// joining what [plusNeighboursAt] finds there in [laidOut], the document
/// laid out after the move: a structure among [movedAtoms], moved whole,
/// or a text among [movedTexts], for a plus that stays, so an item dragged
/// up to a plus joins it as a plus dragged up to an item does, or an item
/// that stays, for a plus among [movedTexts] or one carried by the item
/// it stands beside. Fragments of the legend [skippedAtoms] join none,
/// and a reagent's sign stays as it is.
Document withPlusesJoiningMoved(
  Document document,
  Document laidOut,
  Set<int> movedAtoms,
  Set<int> movedTexts,
  LabelMetrics metrics, {
  Set<int> skippedAtoms = const {},
}) {
  if (movedAtoms.isEmpty && movedTexts.isEmpty) return document;
  bool? moves(ItemRef ref) => movesWith(laidOut, ref, movedAtoms, movedTexts);
  var result = document;
  for (final MapEntry(key: id, value: text) in laidOut.texts.entries) {
    if (!isReactionPlus(text) || isReagentSign(laidOut, text)) continue;
    if (text.plusAfter != null && text.plusBefore != null) continue;
    final joined = [?text.plusAfter, ?text.plusBefore].map(moves).toSet();
    if (joined.contains(null)) continue;
    final plusMoves = movedTexts.contains(id) || joined.contains(true);
    bool joins(ItemRef? found, ItemRef? other) =>
        found != null &&
        moves(found) == !plusMoves &&
        !sameItem(laidOut, found, other);
    final (left, right) = plusNeighboursAt(
      laidOut,
      id,
      metrics,
      skippedAtoms: skippedAtoms,
    );
    var after = text.plusAfter;
    var before = text.plusBefore;
    if (after == null && joins(left, before)) after = left;
    if (before == null && joins(right, after)) before = right;
    if (after == text.plusAfter && before == text.plusBefore) continue;
    if (result.texts[id] case final kept?) {
      result = result.replaceText(id, kept.joiningPlus(after, before));
    }
  }
  return result;
}

/// How far to shift the items moving, once [placed], in molfile
/// coordinates, so that a structure among [movingAtoms], moved whole, or a
/// free text among [movingTexts] that comes up to a plus on a side where it
/// stands beside nothing, no further than [ReactionPlusLayout.reach] from
/// it, lies on the plus's line, as it then joins it: on from the item it
/// stands by on its other side ([besideLine]), or, for a plus beside
/// nothing, across, down or at 45° from it ([sideDirection]). Every such
/// shift within [distance]. Fragments of the legend [skippedAtoms] don't
/// snap, as they join none.
List<LineSnap> freePlusSideShift(
  Document document,
  Point2 Function(Point2) placed,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  double distance,
  LabelMetrics metrics, {
  Set<int> skippedAtoms = const {},
}) {
  final pluses = [
    for (final MapEntry(key: id, value: text) in document.texts.entries)
      if (!movingTexts.contains(id) &&
          isReactionPlus(text) &&
          !isReagentSign(document, text) &&
          (text.plusAfter == null || text.plusBefore == null))
        (
          at: modelToPage(text.position),
          other: text.plusAfter ?? text.plusBefore,
          line: besideLine(
            document,
            text.plusAfter ?? text.plusBefore,
            modelToPage(text.position),
            metrics,
          ),
          plusHalf: switch (metrics.textBox(id, text)) {
            (final topLeft, final bottomRight) =>
              (bottomRight - topLeft) * 0.5,
          },
        ),
  ];
  if (pluses.isEmpty) return const [];
  final gapOf = reactionGap(document, metrics);
  final origin = pageToModel(const Point2(0, 0));
  Point2 toModel(Point2 v) => pageToModel(v) - origin;
  final snaps = <LineSnap>[];
  for (final item in movingItems(
    document,
    movingAtoms,
    movingTexts,
    metrics,
    skippedAtoms: skippedAtoms,
  )) {
    final middle = modelToPage(placed(pageToModel(item.middle)));
    final half = (item.box.bottomRight - item.box.topLeft) * 0.5;
    for (final (:at, :other, :line, :plusHalf) in pluses) {
      if (sameItem(document, item.ref, other)) continue;
      final away = line == null ? middle - at : at - line.anchor;
      if (away.length < 1e-9) continue;
      final u = line != null ? line.direction : sideDirection(away);
      final along = (middle - at).dot(u);
      final beyond = along - (u.x.abs() * half.x + u.y.abs() * half.y);
      if (along <= 0 || beyond < 0 || beyond > ReactionPlusLayout.reach) {
        continue;
      }
      final n = u.perpendicular;
      final shift = toModel(n * -(middle - at).dot(n));
      if (shift.length >= distance) continue;
      snaps.add((shift: shift, along: toModel(u).unit));
      // Its gap from the plus that on the plus's other side, the
      // reaction's, so the plus stays where it is once joined.
      final gap = other == null ? ReactionPlusLayout.gap : gapOf(other);
      final plusExtent = u.x.abs() * plusHalf.x + u.y.abs() * plusHalf.y;
      final spaced = toModel(u * (plusExtent + gap - beyond));
      if (spaced.length < distance) {
        snaps.add((shift: spaced, along: toModel(n).unit));
      }
    }
  }
  return snaps;
}

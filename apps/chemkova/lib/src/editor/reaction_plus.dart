// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'attached_texts.dart';
import 'coordinates.dart';
import 'geometry.dart';
import 'joined_arrows.dart';
import 'joined_items.dart';
import 'label_metrics.dart';

abstract final class ReactionPlusLayout {
  /// How far beside a plus a structure or text still joins it.
  static const reach = 3 * AcsStyle.bondLength;

  /// From the box of the one item a plus joins to the plus's box.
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

/// Whether [text] is a reaction plus between items. A + at a bracket's
/// corner is the charge of what it encloses instead.
bool isReactionPlus(TextItem text) => isPlusSign(text) && text.onBracket == null;

/// The items plus [plusId] stands between where it is: the nearest
/// structure or free text on its left, and on its right, whose height takes
/// in the plus's middle, no further than [ReactionPlusLayout.reach] from
/// it. Fragments of the legend [skippedAtoms] stand beside none.
(ItemRef?, ItemRef?) plusNeighboursAt(
  Document document,
  int plusId,
  LabelMetrics metrics, {
  Set<int> skippedAtoms = const {},
}) {
  final at = modelToPage(document.texts[plusId]!.position);
  final candidates = joinableItems(
    document,
    metrics,
    skippedAtoms: skippedAtoms,
    skippedTexts: {plusId},
  );
  JoinedItem? left;
  JoinedItem? right;
  for (final candidate in candidates) {
    final box = candidate.box;
    if (at.y < box.topLeft.y || at.y > box.bottomRight.y) continue;
    final before = at.x - box.bottomRight.x;
    if (before >= 0 &&
        before <= ReactionPlusLayout.reach &&
        (left == null || box.bottomRight.x > left.box.bottomRight.x)) {
      left = candidate;
    }
    final after = box.topLeft.x - at.x;
    if (after >= 0 &&
        after <= ReactionPlusLayout.reach &&
        (right == null || box.topLeft.x < right.box.topLeft.x)) {
      right = candidate;
    }
  }
  return (left?.ref, right?.ref);
}

/// How far from [from], inside [box], a ray in direction [d], a unit
/// vector, leaves it.
double _exit(Box box, Point2 from, Point2 d) {
  var distance = double.infinity;
  if (d.x.abs() > 1e-9) {
    final edge = d.x > 0 ? box.bottomRight.x : box.topLeft.x;
    distance = math.min(distance, (edge - from.x) / d.x);
  }
  if (d.y.abs() > 1e-9) {
    final edge = d.y > 0 ? box.bottomRight.y : box.topLeft.y;
    distance = math.min(distance, (edge - from.y) / d.y);
  }
  return math.max(0, distance);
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
  final between = before.middle - after.middle;
  final d = between.length < 1e-9 ? const Point2(1, 0) : between.unit;
  final start = after.middle + d * _exit(after.box, after.middle, d);
  final end = before.middle - d * _exit(before.box, before.middle, d * -1);
  final (topLeft, bottomRight) = metrics.textBox(id, text);
  final half = (bottomRight - topLeft) * 0.5;
  final extent = d.x.abs() * half.x + d.y.abs() * half.y;
  final gap = (end - start).dot(d) / 2 - extent;
  return math.min(
    math.max(gap, ReactionPlusLayout.minGap),
    ReactionPlusLayout.reach,
  );
}

/// [document] with every reaction plus that stands between two items put
/// on the line between their middles, halfway between where it leaves
/// their boxes, and one beside a single item level with its middle,
/// [ReactionPlusLayout.gap] after it or before it. Pluses beside nothing
/// stay where they are.
Document laidOutPluses(Document document, LabelMetrics metrics) {
  var result = document;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (!isReactionPlus(text)) continue;
    final after = joinedItem(document, text.plusAfter, metrics);
    final before = joinedItem(document, text.plusBefore, metrics);
    final Point2 at;
    if (after != null && before != null) {
      final between = before.middle - after.middle;
      final d = between.length < 1e-9 ? const Point2(1, 0) : between.unit;
      final start = after.middle + d * _exit(after.box, after.middle, d);
      final end = before.middle - d * _exit(before.box, before.middle, d * -1);
      at = (start + end) * 0.5;
    } else if (after ?? before case final beside?) {
      final (topLeft, bottomRight) = metrics.textBox(id, text);
      final d = Point2(after != null ? 1 : -1, 0);
      at =
          beside.middle +
          d *
              (_exit(beside.box, beside.middle, d) +
                  ReactionPlusLayout.gap +
                  (bottomRight.x - topLeft.x) / 2);
    } else {
      continue;
    }
    if (modelToPage(text.position).distanceTo(at) < 1e-9) continue;
    result = result.replaceText(id, text.movedTo(pageToModel(at)));
  }
  return result;
}

/// [document] after a change from [before], with pluses beside a
/// structure whose atom is gone given another atom of it in [before], and
/// left beside nothing on that side once none of it is left or a text
/// beside them is gone or can no longer stand there.
Document withLivePluses(Document before, Document document) {
  var result = document;
  ItemRef? live(ItemRef? ref) => liveItem(before, document, ref);

  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.plusAfter == null && text.plusBefore == null) continue;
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
      movesWith(document.molecule, ref, movingAtoms, movingTexts);

  final snaps = <LineSnap>[];
  for (final text in document.texts.values) {
    if (!isReactionPlus(text)) continue;
    final after = joinedItem(document, text.plusAfter, metrics);
    final before = joinedItem(document, text.plusBefore, metrics);
    if (after == null || before == null) continue;
    for (final (moved, fixed) in [(after, before), (before, after)]) {
      if (moves(moved.ref) != true || moves(fixed.ref) != false) continue;
      final snap = angleStepShift(
        pageToModel(fixed.middle),
        placed(pageToModel(moved.middle)),
      );
      if (snap != null && snap.shift.length < distance) snaps.add(snap);
    }
  }
  return snaps;
}

/// [document] with reaction pluses other than [movedTexts] that stand
/// beside nothing on a side joining a structure among [movedAtoms], moved
/// whole, or a text among [movedTexts] that [plusNeighboursAt] finds
/// there, so an item dragged up to a plus joins it as a plus dragged up to
/// an item does. Fragments of the legend [skippedAtoms] join none.
Document withPlusesJoiningMoved(
  Document document,
  Set<int> movedAtoms,
  Set<int> movedTexts,
  LabelMetrics metrics, {
  Set<int> skippedAtoms = const {},
}) {
  if (movedAtoms.isEmpty && movedTexts.isEmpty) return document;
  final molecule = document.molecule;
  bool joins(ItemRef? found, ItemRef? other) =>
      found != null &&
      movesWith(molecule, found, movedAtoms, movedTexts) == true &&
      !sameItem(molecule, found, other);
  var result = document;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (movedTexts.contains(id) || !isReactionPlus(text)) continue;
    if (text.plusAfter != null && text.plusBefore != null) continue;
    final (left, right) = plusNeighboursAt(
      document,
      id,
      metrics,
      skippedAtoms: skippedAtoms,
    );
    var after = text.plusAfter;
    var before = text.plusBefore;
    if (after == null && joins(left, before)) after = left;
    if (before == null && joins(right, after)) before = right;
    if (after == text.plusAfter && before == text.plusBefore) continue;
    result = result.replaceText(id, text.joiningPlus(after, before));
  }
  return result;
}

/// How far to shift the items moving, once [placed], in molfile
/// coordinates, so that a structure among [movingAtoms], moved whole, or a
/// free text among [movingTexts] that comes beside a plus on a side where
/// it stands beside nothing, no further than [ReactionPlusLayout.reach]
/// from it, goes level with it, its middle at the plus's height, as it
/// then joins it. Every such shift within [distance]. Fragments of the
/// legend [skippedAtoms] don't snap, as they join none.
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
          (text.plusAfter == null || text.plusBefore == null))
        text,
  ];
  if (pluses.isEmpty) return const [];
  final molecule = document.molecule;
  final moving = movingItems(
    document,
    movingAtoms,
    movingTexts,
    metrics,
    skippedAtoms: skippedAtoms,
  );
  final snaps = <LineSnap>[];
  for (final item in moving) {
    final middle = modelToPage(placed(pageToModel(item.middle)));
    final offset = middle - item.middle;
    final left = item.box.topLeft.x + offset.x;
    final right = item.box.bottomRight.x + offset.x;
    for (final plus in pluses) {
      final at = modelToPage(plus.position);
      final ItemRef? other;
      if (plus.plusBefore == null &&
          left - at.x >= 0 &&
          left - at.x <= ReactionPlusLayout.reach) {
        other = plus.plusAfter;
      } else if (plus.plusAfter == null &&
          at.x - right >= 0 &&
          at.x - right <= ReactionPlusLayout.reach) {
        other = plus.plusBefore;
      } else {
        continue;
      }
      if (sameItem(molecule, item.ref, other)) continue;
      final shift =
          pageToModel(Point2(0, at.y - middle.y)) -
          pageToModel(const Point2(0, 0));
      if (shift.length < distance) {
        snaps.add((shift: shift, along: const Point2(1, 0)));
      }
    }
  }
  return snaps;
}

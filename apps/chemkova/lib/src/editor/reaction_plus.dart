// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'attached_texts.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'joined_arrows.dart';
import 'renderer.dart';

abstract final class ReactionPlusLayout {
  /// How far beside a plus a structure or text still joins it.
  static const reach = 3 * AcsStyle.bondLength;

  /// From the box of the one item a plus joins to the plus's box.
  static const gap = 0.5 * AcsStyle.bondLength;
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

/// Whether text [id] can stand beside a plus: free text, not a caption,
/// a text on an arrow or a number, which belong to something else, nor
/// another plus.
bool _canNeighbour(int id, TextItem text) =>
    !isReactionPlus(text) &&
    text.captionOf == null &&
    text.onArrow == null &&
    text.onBracket == null &&
    text.numberOf == null;

/// An item a plus may stand beside, with its box on the page and its
/// middle: a structure's box's, by its box with labels as an arrow joins
/// it, or a text's first line's, as an atom label's.
typedef _Neighbour = ({PlusNeighbour ref, Box box, Point2 middle});

_Neighbour _structure(Molecule molecule, int atomId) {
  final atoms = structureOf(molecule, atomId);
  final box = structureBox(molecule, atoms);
  return (
    ref: PlusNeighbour.atom(atoms.reduce(math.min)),
    box: box,
    middle: (box.topLeft + box.bottomRight) * 0.5,
  );
}

_Neighbour _text(int id, TextItem text, SpanWidth widthOf) {
  final (topLeft, bottomRight) = textBounds(renderText(id, text), widthOf);
  return (
    ref: PlusNeighbour.text(id),
    box: (topLeft: topLeft, bottomRight: bottomRight),
    middle: Point2(
      (topLeft.x + bottomRight.x) / 2,
      modelToPage(text.position).y,
    ),
  );
}

_Neighbour? _neighbour(
  Document document,
  PlusNeighbour? ref,
  SpanWidth widthOf,
) {
  if (ref == null) return null;
  if (ref.atomId case final atomId?) {
    return document.molecule.atoms.containsKey(atomId)
        ? _structure(document.molecule, atomId)
        : null;
  }
  final id = ref.textId!;
  return switch (document.texts[id]) {
    final text? when _canNeighbour(id, text) => _text(id, text, widthOf),
    _ => null,
  };
}

/// The items plus [plusId] stands between where it is: the nearest
/// structure or free text on its left, and on its right, whose height takes
/// in the plus's middle, no further than [ReactionPlusLayout.reach] from
/// it. Fragments of the legend [skippedAtoms] stand beside none.
(PlusNeighbour?, PlusNeighbour?) plusNeighboursAt(
  Document document,
  int plusId,
  SpanWidth widthOf, {
  Set<int> skippedAtoms = const {},
}) {
  final at = modelToPage(document.texts[plusId]!.position);
  final candidates = <_Neighbour>[];
  final seen = <int>{...skippedAtoms};
  final molecule = document.molecule;
  for (final atomId in molecule.atoms.keys) {
    if (seen.contains(atomId)) continue;
    final neighbour = _structure(molecule, atomId);
    seen.addAll(structureOf(molecule, atomId));
    candidates.add(neighbour);
  }
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (id != plusId && _canNeighbour(id, text)) {
      candidates.add(_text(id, text, widthOf));
    }
  }
  _Neighbour? left;
  _Neighbour? right;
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

/// [document] with every reaction plus that stands between two items put
/// on the line between their middles, halfway between where it leaves
/// their boxes, and one beside a single item level with its middle,
/// [ReactionPlusLayout.gap] after it or before it. Pluses beside nothing
/// stay where they are.
Document laidOutPluses(Document document, SpanWidth widthOf) {
  var result = document;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (!isReactionPlus(text)) continue;
    final after = _neighbour(document, text.plusAfter, widthOf);
    final before = _neighbour(document, text.plusBefore, widthOf);
    final Point2 at;
    if (after != null && before != null) {
      final between = before.middle - after.middle;
      final d = between.length < 1e-9 ? const Point2(1, 0) : between.unit;
      final start = after.middle + d * _exit(after.box, after.middle, d);
      final end = before.middle - d * _exit(before.box, before.middle, d * -1);
      at = (start + end) * 0.5;
    } else if (after ?? before case final beside?) {
      final (topLeft, bottomRight) = textBounds(renderText(id, text), widthOf);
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
  final molecule = document.molecule;
  PlusNeighbour? live(PlusNeighbour? ref) {
    if (ref == null) return null;
    if (ref.textId case final textId?) {
      return switch (document.texts[textId]) {
        final text? when _canNeighbour(textId, text) => ref,
        _ => null,
      };
    }
    final atomId = ref.atomId!;
    if (molecule.atoms.containsKey(atomId)) return ref;
    if (!before.molecule.atoms.containsKey(atomId)) return null;
    final left = structureOf(
      before.molecule,
      atomId,
    ).where(molecule.atoms.containsKey);
    return left.isEmpty ? null : PlusNeighbour.atom(left.reduce(math.min));
  }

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
/// arrows ([joinedArrowShift]). Only whole structures moved count. The
/// nearest such shift within [distance], or null.
Point2? joinedPlusShift(
  Document document,
  Point2 Function(Point2) placed,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  double distance,
  SpanWidth widthOf,
) {
  final molecule = document.molecule;
  bool? moves(PlusNeighbour ref) {
    if (ref.textId case final textId?) return movingTexts.contains(textId);
    final atoms = structureOf(molecule, ref.atomId!);
    if (atoms.every(movingAtoms.contains)) return true;
    return atoms.any(movingAtoms.contains) ? null : false;
  }

  Point2? best;
  var nearest = distance;
  for (final text in document.texts.values) {
    if (!isReactionPlus(text)) continue;
    final after = _neighbour(document, text.plusAfter, widthOf);
    final before = _neighbour(document, text.plusBefore, widthOf);
    if (after == null || before == null) continue;
    for (final (moved, fixed) in [(after, before), (before, after)]) {
      if (moves(moved.ref) != true || moves(fixed.ref) != false) continue;
      final shift = angleStepShift(
        pageToModel(fixed.middle),
        placed(pageToModel(moved.middle)),
      );
      if (shift != null && shift.length < nearest) {
        nearest = shift.length;
        best = shift;
      }
    }
  }
  return best;
}

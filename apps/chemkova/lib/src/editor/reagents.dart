// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'attached_texts.dart';
import 'brackets.dart';
import 'coordinates.dart';
import 'geometry.dart';
import 'joined_items.dart';
import 'label_metrics.dart';
import 'reaction_plus.dart';

/// Structures written on an arrow as reagents, such as H₂O drawn above it
/// rather than written, stand beside the arrow with its texts
/// (`Arrow.reagents`), and a + or − text dropped before one of them, or
/// before a text on the arrow, is its sign (`TextItem.plusBefore`): + for
/// what's added along the arrow, − for what's removed, as in − H₂O.
abstract final class ReagentLayout {
  /// From a + or − to the box of the reagent it stands before.
  static const signGap = 0.25 * AcsStyle.bondLength;

  /// How far from a reagent's box a + or − dropped still becomes its sign.
  static const signReach = AcsStyle.bondLength;
}

/// The atoms of every structure written on an arrow.
Set<int> reagentAtoms(Document document) {
  final molecule = document.molecule;
  final atoms = <int>{};
  for (final arrow in document.arrows.values) {
    for (final id in arrow.reagents) {
      if (molecule.atoms.containsKey(id) && !atoms.contains(id)) {
        atoms.addAll(structureOf(molecule, id));
      }
    }
  }
  return atoms;
}

/// The arrow the structure of [atomId] is written on, or null.
int? reagentArrowOf(Document document, int atomId) {
  final molecule = document.molecule;
  if (!molecule.atoms.containsKey(atomId)) return null;
  if (document.arrows.values.every((arrow) => arrow.reagents.isEmpty)) {
    return null;
  }
  final atoms = structureOf(molecule, atomId);
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    if (arrow.reagents.any(atoms.contains)) return id;
  }
  return null;
}

/// Whether the structure of [atomId] is written on an arrow.
bool isReagent(Document document, int atomId) =>
    reagentArrowOf(document, atomId) != null;

/// The arrow the reagent [ref] stands on: a structure written on it, by
/// any of its atoms, or a text on it, but not a sign. Null for anything
/// else.
int? arrowOfReagent(Document document, ItemRef? ref) {
  if (ref == null) return null;
  if (ref.atomId case final atomId?) return reagentArrowOf(document, atomId);
  final text = document.texts[ref.textId];
  if (text == null || isSignText(text)) return null;
  final arrowId = text.onArrow;
  return arrowId != null && document.arrows.containsKey(arrowId)
      ? arrowId
      : null;
}

/// Whether [text] is the sign of a reagent: a + or − standing before a
/// structure or text on an arrow, as − H₂O says water leaves along it. A
/// + before a free item is a reaction plus instead ([isReactionPlus]).
bool isReagentSign(Document document, TextItem text) =>
    isSignText(text) &&
    text.onBracket == null &&
    text.plusAfter == null &&
    arrowOfReagent(document, text.plusBefore) != null;

/// The sign standing before reagent [ref], or null.
int? signOf(Document document, ItemRef ref) {
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (isSignText(text) &&
        text.onBracket == null &&
        text.plusAfter == null &&
        sameItem(document, text.plusBefore, ref)) {
      return id;
    }
  }
  return null;
}

/// The reagent that sign [signId], dropped where it is, would stand
/// before, or null: the nearest structure or text on an arrow without a
/// sign of its own whose box is within [ReagentLayout.signReach] of the
/// sign's, with the sign left of its middle, as a sign reads before what
/// it marks.
ItemRef? reagentSignTarget(
  Document document,
  int signId,
  LabelMetrics metrics,
) {
  final sign = _signBox(document, signId, metrics);
  ItemRef? nearest;
  var nearestDistance = double.infinity;
  void consider(ItemRef ref, Box box) {
    final distance = _signDistance(sign, box);
    if (distance == null || distance >= nearestDistance) return;
    final taken = signOf(document, ref);
    if (taken != null && taken != signId) return;
    nearest = ref;
    nearestDistance = distance;
  }

  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (id == signId || arrowOfReagent(document, ItemRef.text(id)) == null) {
      continue;
    }
    final (topLeft, bottomRight) = metrics.textBox(id, text);
    consider(ItemRef.text(id), (topLeft: topLeft, bottomRight: bottomRight));
  }
  final molecule = document.molecule;
  final seen = <int>{};
  for (final arrow in document.arrows.values) {
    for (final atomId in arrow.reagents) {
      if (seen.contains(atomId) || !molecule.atoms.containsKey(atomId)) {
        continue;
      }
      final atoms = structureOf(molecule, atomId);
      seen.addAll(atoms);
      consider(
        ItemRef.atom(atoms.reduce(math.min)),
        structureBounds(document, atoms, metrics),
      );
    }
  }
  return nearest;
}

Box _signBox(Document document, int signId, LabelMetrics metrics) {
  final (topLeft, bottomRight) = metrics.textBox(
    signId,
    document.texts[signId]!,
  );
  return (topLeft: topLeft, bottomRight: bottomRight);
}

/// How far the box of a sign, [sign], is from the box of a reagent, [box],
/// or null when it's further than [ReagentLayout.signReach] or not left of
/// the reagent's middle, so it can't stand before it.
double? _signDistance(Box sign, Box box) {
  final centre = (sign.topLeft + sign.bottomRight) * 0.5;
  final half = (sign.bottomRight - sign.topLeft) * 0.5;
  final boxCentre = (box.topLeft + box.bottomRight) * 0.5;
  if (centre.x >= boxCentre.x) return null;
  final boxHalf = (box.bottomRight - box.topLeft) * 0.5;
  final dx = math.max(
    0.0,
    (centre.x - boxCentre.x).abs() - half.x - boxHalf.x,
  );
  final dy = math.max(
    0.0,
    (centre.y - boxCentre.y).abs() - half.y - boxHalf.y,
  );
  final distance = math.sqrt(dx * dx + dy * dy);
  return distance > ReagentLayout.signReach ? null : distance;
}

/// [document] with reagent [reagent], a structure or text just written on
/// an arrow, taking as its sign the nearest + or − written on that arrow
/// alone ([isLoneArrowSign]) that stands before it as a sign dropped there
/// would ([reagentSignTarget]), so a sign can be placed on an arrow first
/// and what it adds or removes after it. The document itself when there's
/// none, or the reagent has a sign already.
Document withLoneSignsClaimed(
  Document document,
  ItemRef reagent,
  LabelMetrics metrics,
) {
  final arrowId = arrowOfReagent(document, reagent);
  if (arrowId == null || signOf(document, reagent) != null) return document;
  final Box box;
  if (reagent.atomId case final atomId?) {
    box = structureBounds(
      document,
      structureOf(document.molecule, atomId),
      metrics,
    );
  } else {
    final textId = reagent.textId!;
    final (topLeft, bottomRight) = metrics.textBox(
      textId,
      document.texts[textId]!,
    );
    box = (topLeft: topLeft, bottomRight: bottomRight);
  }
  int? nearest;
  var nearestDistance = double.infinity;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.onArrow != arrowId || !isLoneArrowSign(text)) continue;
    final distance = _signDistance(_signBox(document, id, metrics), box);
    if (distance == null || distance >= nearestDistance) continue;
    nearest = id;
    nearestDistance = distance;
  }
  if (nearest == null) return document;
  return document.replaceText(
    nearest,
    document.texts[nearest]!.joiningPlus(null, reagent),
  );
}

/// [document] with the structures among [atoms] moved whole written on
/// the arrow they're beside, as a text dropped there is
/// ([arrowSideTarget]), by the middle of their box, or on none where
/// they're beside none or [attaches] is false, as with Shift. One dropped
/// across a straight arrow's line with a free end isn't written on it, as
/// it joins that end instead ([liesAcross]). Structures of [excluded]
/// atoms, such as the legend's fragments, are written on none.
Document withStructuresAttachedWhereDropped(
  Document document,
  Set<int> atoms,
  LabelMetrics metrics, {
  bool attaches = true,
  Set<int> excluded = const {},
}) {
  if (atoms.isEmpty || document.arrows.isEmpty) return document;
  final molecule = document.molecule;
  var result = document;
  final seen = <int>{};
  for (final atomId in atoms) {
    if (seen.contains(atomId) || !molecule.atoms.containsKey(atomId)) {
      continue;
    }
    final structure = structureOf(molecule, atomId);
    seen.addAll(structure);
    if (!structure.every(atoms.contains) || structure.any(excluded.contains)) {
      continue;
    }
    int? arrowId;
    if (attaches) {
      final box = structureBounds(result, structure, metrics);
      arrowId = arrowSideTarget(
        result,
        (box.topLeft + box.bottomRight) * 0.5,
        metrics,
        half: (box.bottomRight - box.topLeft) * 0.5,
        exceptAtoms: structure,
      )?.$1;
      if (result.arrows[arrowId] case final arrow?
          when _joinsAcross(result, arrow, atomId, metrics)) {
        arrowId = null;
      }
    }
    result = _writtenOn(result, structure, arrowId);
    if (arrowId != null) {
      result = withLoneSignsClaimed(
        result,
        ItemRef.atom(structure.reduce(math.min)),
        metrics,
      );
    }
  }
  return result;
}

/// [document] with the structure of [atoms] written on arrow [arrowId],
/// taking a lone sign there as one dropped there does.
Document withStructureWrittenOn(
  Document document,
  Set<int> atoms,
  int arrowId,
  LabelMetrics metrics,
) => withLoneSignsClaimed(
  _writtenOn(document, atoms, arrowId),
  ItemRef.atom(atoms.reduce(math.min)),
  metrics,
);

/// Whether the structure of [atomId] lies across the line of [arrow],
/// straight with a free end, so it joins an end rather than standing on
/// it: the line runs through the middle half of its box, across the
/// arrow, as one only touching the line with an edge is dropped beside
/// the arrow to stand on it.
bool _joinsAcross(
  Document document,
  Arrow arrow,
  int atomId,
  LabelMetrics metrics,
) {
  if (!arrow.isStraight ||
      (arrow.fromItems.isNotEmpty && arrow.toItems.isNotEmpty)) {
    return false;
  }
  final item = structureItem(document, atomId, metrics);
  final tail = modelToPage(arrow.tail);
  final head = modelToPage(arrow.head);
  final along = head - tail;
  if (along.length < 1e-9) return false;
  final n = along.unit.perpendicular;
  final half = (item.box.bottomRight - item.box.topLeft) * 0.5;
  final extent = n.x.abs() * half.x + n.y.abs() * half.y;
  final middle = (item.box.topLeft + item.box.bottomRight) * 0.5;
  if ((middle - tail).dot(n).abs() > extent / 2) return false;
  return liesAcross(document, item, tail, head, metrics);
}

/// [document] with the structure of [atoms] written on arrow [arrowId]
/// alone, by its lowest atom id, or on none for null. The document itself
/// when it is already.
Document _writtenOn(Document document, Set<int> atoms, int? arrowId) {
  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    final holds = arrow.reagents.any(atoms.contains);
    if (id == arrowId) {
      if (!holds) {
        result = result.replaceArrow(
          id,
          arrow.withReagents({...arrow.reagents, atoms.reduce(math.min)}),
        );
      }
    } else if (holds) {
      result = result.replaceArrow(
        id,
        arrow.withReagents({
          for (final atom in arrow.reagents)
            if (!atoms.contains(atom)) atom,
        }),
      );
    }
  }
  return result;
}

/// [document] after a change from [before], with the reagents of arrows
/// that are gone deleted with them, as texts on them are, and the rest
/// kept as far as they're left: a reagent whose atom is gone by another
/// atom of its structure in [before], dropped once none is left, and a
/// structure written on two arrows, as a damaged file might have it, kept
/// on the first.
Document withLiveReagents(Document before, Document document) {
  var result = document;
  for (final MapEntry(key: id, value: arrow) in before.arrows.entries) {
    if (document.arrows.containsKey(id)) continue;
    for (final atomId in arrow.reagents) {
      if (!before.molecule.atoms.containsKey(atomId)) continue;
      for (final atom in structureOf(before.molecule, atomId)) {
        if (result.molecule.atoms.containsKey(atom)) {
          result = result.withMolecule(result.molecule.removeAtom(atom));
        }
      }
    }
  }
  final molecule = result.molecule;
  final claimed = <int>{};
  for (final MapEntry(key: id, value: arrow) in result.arrows.entries) {
    if (arrow.reagents.isEmpty) continue;
    final live = <int>{};
    for (final atomId in arrow.reagents) {
      int? atom;
      if (molecule.atoms.containsKey(atomId)) {
        atom = atomId;
      } else if (before.molecule.atoms.containsKey(atomId)) {
        final left = structureOf(
          before.molecule,
          atomId,
        ).where(molecule.atoms.containsKey);
        if (left.isNotEmpty) atom = left.reduce(math.min);
      }
      if (atom == null) continue;
      final structure = structureOf(molecule, atom);
      if (structure.any(claimed.contains)) continue;
      claimed.addAll(structure);
      live.add(atom);
    }
    if (live.length != arrow.reagents.length ||
        !live.containsAll(arrow.reagents)) {
      result = result.replaceArrow(id, arrow.withReagents(live));
    }
  }
  return result;
}

/// [to], a change of [from], with the reagents on each arrow it moved,
/// turned or stretched carried along, keeping where they are beside the
/// arrow, as its texts are ([withArrowTextsCarried]), so they stay on
/// their side however far it goes, without turning, as texts stay
/// upright. Structures the change moved themselves stay where it put
/// them.
Document withReagentsCarried(
  Document from,
  Document to,
  LabelMetrics metrics,
) {
  var result = to;
  for (final MapEntry(key: id, value: now) in to.arrows.entries) {
    if (now.reagents.isEmpty) continue;
    final old = from.arrows[id];
    if (old == null || identical(old, now)) continue;
    final (oldFrame, newFrame) = (arrowFrame(old), arrowFrame(now));
    if (oldFrame == null || newFrame == null) continue;
    final seen = <int>{};
    for (final atomId in now.reagents) {
      if (seen.contains(atomId) || !to.molecule.atoms.containsKey(atomId)) {
        continue;
      }
      final atoms = structureOf(to.molecule, atomId);
      seen.addAll(atoms);
      if (atoms.any(
        (atom) =>
            !identical(from.molecule.atoms[atom], to.molecule.atoms[atom]),
      )) {
        continue;
      }
      final box = structureBounds(to, atoms, metrics);
      final centre = (box.topLeft + box.bottomRight) * 0.5;
      final offset = centre - oldFrame.middle;
      final carried =
          newFrame.middle +
          newFrame.d * offset.dot(oldFrame.d) +
          newFrame.n * offset.dot(oldFrame.n);
      if (carried.distanceTo(centre) < 1e-9) continue;
      result = movedStructure(
        result,
        atoms,
        pageToModel(carried) - pageToModel(centre),
      );
    }
  }
  return result;
}

/// [document] with [atoms] moved by [delta], in molfile coordinates, their
/// charges keeping their places around them.
Document movedStructure(Document document, Iterable<int> atoms, Point2 delta) {
  var molecule = document.molecule;
  for (final id in atoms) {
    final atom = molecule.atoms[id]!;
    molecule = molecule.replaceAtom(id, atom.movedTo(atom.position + delta));
  }
  return document.withMolecule(molecule);
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'attached_texts.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'reaction_plus.dart';
import 'renderer.dart';

/// Whether text [id] can be joined by a reaction plus or an arrow: free
/// text, not a caption, a text on an arrow or a number, which belong to
/// something else, nor a plus.
bool canJoin(int id, TextItem text) =>
    !isReactionPlus(text) &&
    text.captionOf == null &&
    text.onArrow == null &&
    text.onBracket == null &&
    text.numberOf == null;

/// An item a plus may stand beside or an arrow join, with its box on the
/// page and its middle: a structure's box's, by its box with labels, or a
/// text's first line's, as an atom label's, so Na⁺ and e⁻ with solv. below
/// it stand level.
typedef JoinedItem = ({ItemRef ref, Box box, Point2 middle});

JoinedItem structureItem(Molecule molecule, int atomId) {
  final atoms = structureOf(molecule, atomId);
  final box = structureBox(molecule, atoms);
  return (
    ref: ItemRef.atom(atoms.reduce(math.min)),
    box: box,
    middle: (box.topLeft + box.bottomRight) * 0.5,
  );
}

JoinedItem textItem(int id, TextItem text, SpanWidth widthOf) {
  final (topLeft, bottomRight) = textBounds(renderText(id, text), widthOf);
  return (
    ref: ItemRef.text(id),
    box: (topLeft: topLeft, bottomRight: bottomRight),
    middle: Point2(
      (topLeft.x + bottomRight.x) / 2,
      modelToPage(text.position).y,
    ),
  );
}

/// The item [ref] stands for in [document], or null when it's gone or is
/// a text that can't be joined.
JoinedItem? joinedItem(Document document, ItemRef? ref, SpanWidth widthOf) {
  if (ref == null) return null;
  if (ref.atomId case final atomId?) {
    return document.molecule.atoms.containsKey(atomId)
        ? structureItem(document.molecule, atomId)
        : null;
  }
  final id = ref.textId!;
  return switch (document.texts[id]) {
    final text? when canJoin(id, text) => textItem(id, text, widthOf),
    _ => null,
  };
}

/// Every structure and every text that can be joined in [document], but
/// for structures of [skippedAtoms] and texts [skippedTexts].
List<JoinedItem> joinableItems(
  Document document,
  SpanWidth widthOf, {
  Set<int> skippedAtoms = const {},
  Set<int> skippedTexts = const {},
}) {
  final molecule = document.molecule;
  final items = <JoinedItem>[];
  final seen = <int>{...skippedAtoms};
  for (final atomId in molecule.atoms.keys) {
    if (seen.contains(atomId)) continue;
    seen.addAll(structureOf(molecule, atomId));
    items.add(structureItem(molecule, atomId));
  }
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (!skippedTexts.contains(id) && canJoin(id, text)) {
      items.add(textItem(id, text, widthOf));
    }
  }
  return items;
}

/// The items among [movingAtoms], structures moved whole, and texts that
/// can be joined among [movingTexts]. Structures of [skippedAtoms] are
/// left out.
List<JoinedItem> movingItems(
  Document document,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  SpanWidth widthOf, {
  Set<int> skippedAtoms = const {},
}) {
  final molecule = document.molecule;
  final items = <JoinedItem>[];
  final seen = <int>{...skippedAtoms};
  for (final atomId in movingAtoms) {
    if (seen.contains(atomId)) continue;
    final atoms = structureOf(molecule, atomId);
    seen.addAll(atoms);
    if (atoms.every(movingAtoms.contains)) {
      items.add(structureItem(molecule, atomId));
    }
  }
  for (final id in movingTexts) {
    if (document.texts[id] case final text? when canJoin(id, text)) {
      items.add(textItem(id, text, widthOf));
    }
  }
  return items;
}

/// Whether [ref] moves along with [movingAtoms] and [movingTexts]: true for
/// a structure moved whole or a text among them, false for one not moved
/// at all, and null for a structure moved in part, which changes shape.
bool? movesWith(
  Molecule molecule,
  ItemRef ref,
  Set<int> movingAtoms,
  Set<int> movingTexts,
) {
  if (ref.textId case final textId?) return movingTexts.contains(textId);
  final atoms = structureOf(molecule, ref.atomId!);
  if (atoms.every(movingAtoms.contains)) return true;
  return atoms.any(movingAtoms.contains) ? null : false;
}

/// Whether [a] and [b] are the same item: the same text, or atoms of the
/// same structure.
bool sameItem(Molecule molecule, ItemRef? a, ItemRef? b) {
  if (a == null || b == null) return false;
  if (a.atomId == null || b.atomId == null) return a == b;
  return molecule.atoms.containsKey(a.atomId) &&
      structureOf(molecule, a.atomId!).contains(b.atomId);
}

/// [ref] in [document] after a change from [before]: a structure whose
/// atom is gone by another atom of it in [before], and null once none of
/// it is left or a text is gone or can no longer be joined.
ItemRef? liveItem(Document before, Document document, ItemRef? ref) {
  if (ref == null) return null;
  if (ref.textId case final textId?) {
    return switch (document.texts[textId]) {
      final text? when canJoin(textId, text) => ref,
      _ => null,
    };
  }
  final molecule = document.molecule;
  final atomId = ref.atomId!;
  if (molecule.atoms.containsKey(atomId)) return ref;
  if (!before.molecule.atoms.containsKey(atomId)) return null;
  final left = structureOf(
    before.molecule,
    atomId,
  ).where(molecule.atoms.containsKey);
  return left.isEmpty ? null : ItemRef.atom(left.reduce(math.min));
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'attached_texts.dart';

final _wholeNumber = RegExp(r'^[1-9][0-9]*$');

/// Whether [text] reads as a whole number, such as 12.
bool isWholeNumber(TextItem text) => _wholeNumber.hasMatch(text.text.trim());

/// The compound number [text] shows, or null when it isn't one: a caption
/// or a text's number that is a whole number, so numbers such as 3a, typed
/// for a compound related to 3, are left as they are.
int? compoundNumber(TextItem text) {
  final numbers = text.numberOf != null || text.captionOf != null;
  if (!numbers || text.showsFormula || !isWholeNumber(text)) return null;
  return int.parse(text.text.trim());
}

final _sign = RegExp(r'^[+\-−–\s]+');
final _spaces = RegExp(r'\s+');

/// The compound [text] names, such as NADH for + NADH: its lines without
/// the + or − in front, which say whether it goes in or comes out, so the
/// same name gets the same number on either side of an arrow.
String compoundName(TextItem text) => [
  for (final line in text.text.split('\n'))
    if (line.replaceFirst(_sign, '').trim().replaceAll(_spaces, ' ')
        case final name when name.isNotEmpty)
      name,
].join('\n');

/// The id of text [textId]'s compound number, or null when it has none.
int? numberOfText(Document document, int textId) {
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.numberOf == textId && id != textId) return id;
  }
  return null;
}

/// Whether text [textId] can take a compound number, as the name of a
/// reagent or by-product does: one that's free or on an arrow, without a
/// number yet, isn't a number or formula itself and names something.
/// Captions and texts at brackets belong to what they stand at, which is
/// numbered itself.
bool canTakeNumber(Document document, int textId) {
  final text = document.texts[textId];
  return text != null &&
      text.captionOf == null &&
      text.onBracket == null &&
      text.numberOf == null &&
      !isWholeNumber(text) &&
      compoundName(text).isNotEmpty &&
      numberOfText(document, textId) == null;
}

/// A structure, by its [atoms], or a text, by [textId], with its compound
/// [number].
typedef _Numbered = ({Set<int> atoms, int? textId, int number});

/// Whether the structure of [atomsA] or text [textA] is the same compound
/// as that of [atomsB] or [textB]: structures drawn alike or texts with
/// the same name. A structure is never a text's compound, as telling what
/// a name stands for would need a dictionary.
bool _sameCompound(
  Document document,
  (Set<int>, int?) a,
  (Set<int>, int?) b,
) {
  final (atomsA, textA) = a;
  final (atomsB, textB) = b;
  if (textA != null || textB != null) {
    return textA != null &&
        textB != null &&
        compoundName(document.texts[textA]!) ==
            compoundName(document.texts[textB]!);
  }
  final molecule = document.molecule;
  return sameStructure(molecule, atomsA, molecule, atomsB);
}

/// Each structure and text with a compound number, once for each of its
/// numbers.
List<_Numbered> _numberedItems(Document document) {
  final molecule = document.molecule;
  final found = <_Numbered>[];
  for (final text in document.texts.values) {
    final number = compoundNumber(text);
    if (number == null) continue;
    if (text.numberOf case final textId?) {
      if (document.texts.containsKey(textId)) {
        found.add((atoms: const <int>{}, textId: textId, number: number));
      }
    } else if (text.captionOf case final atomId?
        when molecule.atoms.containsKey(atomId)) {
      found.add((
        atoms: structureOf(molecule, atomId),
        textId: null,
        number: number,
      ));
    }
  }
  return found;
}

/// Whether the structure of [atomId] has a compound number.
bool hasCompoundNumber(Document document, int atomId) {
  for (final text in document.texts.values) {
    if (compoundNumber(text) == null) continue;
    final captioned = text.captionOf;
    if (captioned == null || !document.molecule.atoms.containsKey(captioned)) {
      continue;
    }
    if (structureOf(document.molecule, captioned).contains(atomId)) {
      return true;
    }
  }
  return false;
}

/// [document] with a bold compound number caption above the other captions
/// of the structure of each of [atomIds], and under each of texts
/// [textIds]: the number of the same compound drawn or written elsewhere,
/// or else the next after the highest in the drawing.
Document withCompoundNumbers(
  Document document,
  Iterable<int> atomIds, {
  Iterable<int> textIds = const [],
}) {
  final molecule = document.molecule;
  final known = _numberedItems(document);
  var next =
      known.fold(0, (highest, other) => math.max(highest, other.number)) + 1;
  int numberFor(Set<int> atoms, int? textId) {
    for (final other in known) {
      if (_sameCompound(document, (atoms, textId), (
        other.atoms,
        other.textId,
      ))) {
        return other.number;
      }
    }
    known.add((atoms: atoms, textId: textId, number: next));
    return next++;
  }

  var result = document;
  for (final atomId in atomIds) {
    final atoms = structureOf(molecule, atomId);
    final number = numberFor(atoms, null);
    // Above the other captions, so it's stacked first; the layout centres
    // it.
    final captionHeights = [
      for (final text in result.texts.values)
        if (atoms.contains(text.captionOf)) text.position.y,
    ];
    final y = captionHeights.isEmpty
        ? atoms.map((id) => molecule.atoms[id]!.position.y).reduce(math.min) -
              1
        : captionHeights.reduce(math.max) + 1;
    (result, _) = result.addText(
      TextItem(
        [TextRun('$number', bold: true)],
        position: Point2(molecule.atoms[atomId]!.position.x, y),
        captionOf: atomId,
      ),
    );
  }
  for (final textId in textIds) {
    final number = numberFor(const <int>{}, textId);
    (result, _) = result.addText(
      TextItem(
        [TextRun('$number', bold: true)],
        position: document.texts[textId]!.position,
        numberOf: textId,
      ),
    );
  }
  return result;
}

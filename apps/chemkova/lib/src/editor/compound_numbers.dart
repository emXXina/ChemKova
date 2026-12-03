// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'attached_texts.dart';
import 'drawing.dart';
import 'renderer.dart';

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
/// number in caption [captionId].
typedef _Numbered = ({
  Set<int> atoms,
  int? textId,
  int captionId,
  int number,
});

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

/// Each structure and text with a compound number: its atoms or text, the
/// caption with its number, its topmost if it has several, as that's the
/// one read first.
List<_Numbered> _numberedItems(Document document) {
  final molecule = document.molecule;
  final byAtom = <int, int>{};
  final byText = <int, int>{};
  final found = <_Numbered>[];
  void keepTopmost(int index, int id, int number) {
    final kept = found[index];
    if (document.texts[id]!.position.y >
        document.texts[kept.captionId]!.position.y) {
      found[index] = (
        atoms: kept.atoms,
        textId: kept.textId,
        captionId: id,
        number: number,
      );
    }
  }

  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final number = compoundNumber(text);
    if (number == null) continue;
    if (text.numberOf case final textId?) {
      if (!document.texts.containsKey(textId)) continue;
      if (byText[textId] case final index?) {
        keepTopmost(index, id, number);
        continue;
      }
      byText[textId] = found.length;
      found.add((
        atoms: const <int>{},
        textId: textId,
        captionId: id,
        number: number,
      ));
      continue;
    }
    final atomId = text.captionOf;
    if (!molecule.atoms.containsKey(atomId)) continue;
    if (byAtom[atomId] case final index?) {
      keepTopmost(index, id, number);
      continue;
    }
    final atoms = structureOf(molecule, atomId!);
    for (final atom in atoms) {
      byAtom[atom] = found.length;
    }
    found.add((atoms: atoms, textId: null, captionId: id, number: number));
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
  final known = [
    for (final item in _numberedItems(document))
      (atoms: item.atoms, textId: item.textId, number: item.number),
  ];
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

/// [document] with the compound numbers of the structures that have one
/// of [atomIds], and of texts [textIds], or whose number is one of
/// [textIds], counted again in reading order, row by row from the top and
/// left to right in each row, from the lowest of their numbers, so numbers
/// that count on across a thesis keep their start. Other numbers stay as
/// they are: a compound that is the same as one of them takes its number,
/// and new numbers skip theirs. The same compound drawn twice keeps one
/// number. The document itself when nothing changes.
Document renumbered(
  Document document, {
  required Set<int> atomIds,
  required Set<int> textIds,
  required SpanWidth widthOf,
}) {
  final items = <_Numbered>[];
  final fixed = <_Numbered>[];
  for (final item in _numberedItems(document)) {
    final chosen =
        textIds.contains(item.captionId) ||
        textIds.contains(item.textId) ||
        item.atoms.any(atomIds.contains);
    (chosen ? items : fixed).add(item);
  }
  if (items.isEmpty) return document;
  final molecule = document.molecule;
  final boxes = <Box>[
    for (final item in items)
      if (item.textId case final textId?)
        _textBox(textId, document.texts[textId]!, widthOf)
      else
        structureBox(molecule, item.atoms),
  ];

  final row = List.generate(items.length, (i) => i);
  int rowOf(int i) => row[i] == i ? i : row[i] = rowOf(row[i]);
  for (var i = 0; i < items.length; i++) {
    for (var j = i + 1; j < items.length; j++) {
      if (inOneRow(boxes[i], boxes[j])) row[rowOf(j)] = rowOf(i);
    }
  }
  final rowTop = <int, double>{};
  for (var i = 0; i < items.length; i++) {
    rowTop.update(
      rowOf(i),
      (top) => math.min(top, boxes[i].topLeft.y),
      ifAbsent: () => boxes[i].topLeft.y,
    );
  }
  final order = List.generate(items.length, (i) => i)
    ..sort((a, b) {
      final byRow = rowTop[rowOf(a)]!.compareTo(rowTop[rowOf(b)]!);
      if (byRow != 0) return byRow;
      final byRowId = rowOf(a).compareTo(rowOf(b));
      if (byRowId != 0) return byRowId;
      final byX = boxes[a].topLeft.x.compareTo(boxes[b].topLeft.x);
      if (byX != 0) return byX;
      return boxes[a].topLeft.y.compareTo(boxes[b].topLeft.y);
    });

  final taken = {for (final item in fixed) item.number};
  var next = items.map((item) => item.number).reduce(math.min);
  final given = <({Set<int> atoms, int? textId, int number})>[];
  var result = document;
  for (final i in order) {
    final item = items[i];
    int? number;
    for (final other in [
      ...given,
      for (final kept in fixed)
        (atoms: kept.atoms, textId: kept.textId, number: kept.number),
    ]) {
      if (_sameCompound(document, (item.atoms, item.textId), (
        other.atoms,
        other.textId,
      ))) {
        number = other.number;
        break;
      }
    }
    if (number == null) {
      while (taken.contains(next)) {
        next++;
      }
      number = next++;
      given.add((atoms: item.atoms, textId: item.textId, number: number));
    }
    if (number == item.number) continue;
    final text = result.texts[item.captionId]!;
    final first = text.runs.firstOrNull;
    result = result.replaceText(
      item.captionId,
      text.withRuns([
        TextRun(
          '$number',
          bold: first?.bold ?? false,
          italic: first?.italic ?? false,
          smallCaps: first?.smallCaps ?? false,
        ),
      ]),
    );
  }
  return result;
}

Box _textBox(int id, TextItem text, SpanWidth widthOf) {
  final (topLeft, bottomRight) = textBounds(renderText(id, text), widthOf);
  return (topLeft: topLeft, bottomRight: bottomRight);
}

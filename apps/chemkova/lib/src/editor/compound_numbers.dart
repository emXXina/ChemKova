// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'attached_texts.dart';

final _wholeNumber = RegExp(r'^[1-9][0-9]*$');

/// The compound number caption [text] shows, or null when it isn't one.
/// Only captions that are a whole number count, so numbers such as 3a,
/// typed for a compound related to 3, are left as they are.
int? compoundNumber(TextItem text) {
  if (text.captionOf == null || text.showsFormula) return null;
  final written = text.text.trim();
  return _wholeNumber.hasMatch(written) ? int.parse(written) : null;
}

typedef _Numbered = ({Set<int> atoms, int captionId, int number});

/// Each structure with a compound number: its atoms, the caption with its
/// number, its topmost if it has several, as that's the one read first.
List<_Numbered> _numberedStructures(Document document) {
  final molecule = document.molecule;
  final byAtom = <int, int>{};
  final found = <_Numbered>[];
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final number = compoundNumber(text);
    final atomId = text.captionOf;
    if (number == null || !molecule.atoms.containsKey(atomId)) continue;
    final index = byAtom[atomId];
    if (index == null) {
      final atoms = structureOf(molecule, atomId!);
      for (final atom in atoms) {
        byAtom[atom] = found.length;
      }
      found.add((atoms: atoms, captionId: id, number: number));
      continue;
    }
    final kept = found[index];
    if (text.position.y > document.texts[kept.captionId]!.position.y) {
      found[index] = (atoms: kept.atoms, captionId: id, number: number);
    }
  }
  return found;
}

/// Whether the structure of [atomId] has a compound number.
bool hasCompoundNumber(Document document, int atomId) {
  for (final text in document.texts.values) {
    if (compoundNumber(text) == null) continue;
    final captioned = text.captionOf!;
    if (!document.molecule.atoms.containsKey(captioned)) continue;
    if (structureOf(document.molecule, captioned).contains(atomId)) {
      return true;
    }
  }
  return false;
}

/// [document] with a bold compound number caption above the other captions
/// of the structure of each of [atomIds]: the number of the same compound
/// drawn elsewhere, or else the next after the highest in the drawing.
Document withCompoundNumbers(Document document, Iterable<int> atomIds) {
  final molecule = document.molecule;
  final known = [
    for (final structure in _numberedStructures(document))
      (atoms: structure.atoms, number: structure.number),
  ];
  var next =
      known.fold(0, (highest, other) => math.max(highest, other.number)) + 1;
  var result = document;
  for (final atomId in atomIds) {
    final atoms = structureOf(molecule, atomId);
    int? number;
    for (final other in known) {
      if (sameStructure(molecule, atoms, molecule, other.atoms)) {
        number = other.number;
        break;
      }
    }
    if (number == null) {
      number = next++;
      known.add((atoms: atoms, number: number));
    }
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
  return result;
}

/// [document] with the compound numbers of the structures that have one
/// of [atomIds], or whose number is one of [textIds], counted again in
/// reading order, row by row from the top and left to right in each row,
/// from the lowest of their numbers, so numbers that count on across a
/// thesis keep their start. Other numbers stay as they are: a structure
/// that is the same compound as one of them takes its number, and new
/// numbers skip theirs. The same compound drawn twice keeps one number.
/// The document itself when nothing changes.
Document renumbered(
  Document document, {
  required Set<int> atomIds,
  required Set<int> textIds,
}) {
  final structures = <_Numbered>[];
  final fixed = <_Numbered>[];
  for (final structure in _numberedStructures(document)) {
    final chosen =
        textIds.contains(structure.captionId) ||
        structure.atoms.any(atomIds.contains);
    (chosen ? structures : fixed).add(structure);
  }
  if (structures.isEmpty) return document;
  final molecule = document.molecule;
  final boxes = [
    for (final structure in structures)
      structureBox(molecule, structure.atoms),
  ];

  final row = List.generate(structures.length, (i) => i);
  int rowOf(int i) => row[i] == i ? i : row[i] = rowOf(row[i]);
  for (var i = 0; i < structures.length; i++) {
    for (var j = i + 1; j < structures.length; j++) {
      if (inOneRow(boxes[i], boxes[j])) row[rowOf(j)] = rowOf(i);
    }
  }
  final rowTop = <int, double>{};
  for (var i = 0; i < structures.length; i++) {
    rowTop.update(
      rowOf(i),
      (top) => math.min(top, boxes[i].topLeft.y),
      ifAbsent: () => boxes[i].topLeft.y,
    );
  }
  final order = List.generate(structures.length, (i) => i)
    ..sort((a, b) {
      final byRow = rowTop[rowOf(a)]!.compareTo(rowTop[rowOf(b)]!);
      if (byRow != 0) return byRow;
      final byRowId = rowOf(a).compareTo(rowOf(b));
      if (byRowId != 0) return byRowId;
      return boxes[a].topLeft.x.compareTo(boxes[b].topLeft.x);
    });

  final taken = {for (final structure in fixed) structure.number};
  var next = structures.map((structure) => structure.number).reduce(math.min);
  final given = <({Set<int> atoms, int number})>[];
  var result = document;
  for (final i in order) {
    final structure = structures[i];
    int? number;
    for (final other in [
      ...given,
      for (final kept in fixed) (atoms: kept.atoms, number: kept.number),
    ]) {
      if (sameStructure(molecule, structure.atoms, molecule, other.atoms)) {
        number = other.number;
        break;
      }
    }
    if (number == null) {
      while (taken.contains(next)) {
        next++;
      }
      number = next++;
      given.add((atoms: structure.atoms, number: number));
    }
    if (number == structure.number) continue;
    final text = result.texts[structure.captionId]!;
    final bold = text.runs.isNotEmpty && text.runs.first.bold;
    result = result.replaceText(
      structure.captionId,
      text.withRuns([TextRun('$number', bold: bold)]),
    );
  }
  return result;
}

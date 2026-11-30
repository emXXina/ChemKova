// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'legend.dart';
import 'renderer.dart';

abstract final class CaptionLayout {
  /// From the bottom of a structure's box, with its labels, to the top of
  /// its first caption.
  static const gap = 0.75 * AcsStyle.bondLength;

  /// Between captions stacked under one structure.
  static const spacing = 0.4 * AcsStyle.fontSize;

  /// How far below a structure's last caption a text still attaches.
  static const reach = 2 * AcsStyle.bondLength;

  /// How far a structure narrower than this reaches to either side of its
  /// middle for texts to attach, so a small one such as H₂O can still get
  /// a caption.
  static const minHalfWidth = AcsStyle.bondLength;
}

typedef Box = ({Point2 topLeft, Point2 bottomRight});

/// The atoms connected to [atomId] by bonds, partial ones included, as a
/// transition state or hydrogen-bonded pair is drawn as one structure.
Set<int> structureOf(Molecule molecule, int atomId) {
  final found = {atomId};
  final pending = [atomId];
  while (pending.isNotEmpty) {
    final current = pending.removeLast();
    for (final bondId in molecule.bondIdsOf(current)) {
      final neighbour = molecule.bonds[bondId]!.otherAtom(current);
      if (found.add(neighbour)) pending.add(neighbour);
    }
  }
  return found;
}

/// The box around [atoms] on the page, with their labels, without the
/// highlight's padding.
Box structureBox(Molecule molecule, Iterable<int> atoms) {
  var left = double.infinity;
  var top = double.infinity;
  var right = double.negativeInfinity;
  var bottom = double.negativeInfinity;
  const half = Point2(
    HighlightLayout.unlabelledHalfSize,
    HighlightLayout.unlabelledHalfSize,
  );
  for (final id in atoms) {
    final position = modelToPage(molecule.atoms[id]!.position);
    final (topLeft, bottomRight) = switch (atomLabel(molecule, id)) {
      null => (position - half, position + half),
      final label => estimateLabelBounds(label),
    };
    left = math.min(left, topLeft.x);
    top = math.min(top, topLeft.y);
    right = math.max(right, bottomRight.x);
    bottom = math.max(bottom, bottomRight.y);
  }
  return (topLeft: Point2(left, top), bottomRight: Point2(right, bottom));
}

/// The structures with captions, each with its atoms, its box and its
/// captions' ids.
List<({Set<int> atoms, Box box, List<int> captions})> _captioned(
  Document document,
) {
  final molecule = document.molecule;
  final byAtom = <int, int>{};
  final found = <({Set<int> atoms, Box box, List<int> captions})>[];
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final atomId = text.captionOf;
    if (atomId == null || !molecule.atoms.containsKey(atomId)) continue;
    var index = byAtom[atomId];
    if (index == null) {
      final atoms = structureOf(molecule, atomId);
      index = found.length;
      found.add((
        atoms: atoms,
        box: structureBox(molecule, atoms),
        captions: [],
      ));
      for (final atom in atoms) {
        byAtom[atom] = index;
      }
    }
    found[index].captions.add(id);
  }
  return found;
}

/// Whether [a] and [b] stand side by side, as in a row of a scheme: their
/// heights overlap by at least half the smaller one's.
bool _inOneRow(Box a, Box b) {
  final overlap =
      math.min(a.bottomRight.y, b.bottomRight.y) -
      math.max(a.topLeft.y, b.topLeft.y);
  final smaller = math.min(
    a.bottomRight.y - a.topLeft.y,
    b.bottomRight.y - b.topLeft.y,
  );
  return overlap >= smaller / 2;
}

/// [document] with every caption centred under its structure, stacked in
/// the order they're in from top to bottom. The first captions of
/// structures side by side share a line below the lowest of them, so
/// compound numbers line up under structures of different heights. The
/// document itself when every caption is in place already.
Document laidOutCaptions(Document document, SpanWidth widthOf) {
  final structures = _captioned(document);
  if (structures.isEmpty) return document;

  final row = List.generate(structures.length, (i) => i);
  int rowOf(int i) => row[i] == i ? i : row[i] = rowOf(row[i]);
  for (var i = 0; i < structures.length; i++) {
    for (var j = i + 1; j < structures.length; j++) {
      if (_inOneRow(structures[i].box, structures[j].box)) {
        row[rowOf(j)] = rowOf(i);
      }
    }
  }
  final rowBottom = <int, double>{};
  for (final (i, structure) in structures.indexed) {
    rowBottom.update(
      rowOf(i),
      (bottom) => math.max(bottom, structure.box.bottomRight.y),
      ifAbsent: () => structure.box.bottomRight.y,
    );
  }

  var result = document;
  for (final (i, structure) in structures.indexed) {
    final captions = [...structure.captions]
      ..sort((a, b) {
        final byHeight = document.texts[a]!.position.y.compareTo(
          document.texts[b]!.position.y,
        );
        return byHeight != 0 ? -byHeight : a.compareTo(b);
      });
    final middle = (structure.box.topLeft.x + structure.box.bottomRight.x) / 2;
    var top = rowBottom[rowOf(i)]! + CaptionLayout.gap;
    for (final id in captions) {
      final text = document.texts[id]!;
      final anchor = Point2(middle, top + AcsStyle.fontSize / 2);
      final placed = text.movedTo(pageToModel(anchor));
      final (_, bottomRight) = textBounds(renderText(id, placed), widthOf);
      top = bottomRight.y + CaptionLayout.spacing;
      if (modelToPage(text.position).distanceTo(anchor) > 1e-6) {
        result = result.replaceText(id, placed);
      }
    }
  }
  return result;
}

/// An atom of the structure that text [textId] would be a caption of where
/// it is, or null when it's under none: its anchor lies within the
/// structure's width and below it, no further than [CaptionLayout.reach]
/// below its last other caption. The nearest structure above wins.
/// Definitions such as R¹ = Me stay free, as their fragments are placed
/// after them, and so do the fragments themselves.
int? captionTarget(Document document, int textId, SpanWidth widthOf) {
  final text = document.texts[textId];
  if (text == null) return null;
  final legend = readLegend(document, widthOf);
  if (legend.definitions.any((definition) => definition.textId == textId)) {
    return null;
  }
  final excluded = legend.fragmentAtomIds;
  final at = modelToPage(text.position);
  final molecule = document.molecule;

  final lowestCaption = <int, double>{};
  for (final MapEntry(key: id, value: other) in document.texts.entries) {
    final atomId = other.captionOf;
    if (id == textId || atomId == null) continue;
    if (!molecule.atoms.containsKey(atomId)) continue;
    final (_, bottomRight) = textBounds(renderText(id, other), widthOf);
    lowestCaption.update(
      atomId,
      (bottom) => math.max(bottom, bottomRight.y),
      ifAbsent: () => bottomRight.y,
    );
  }

  final seen = <int>{};
  (int, double)? nearest;
  for (final atomId in molecule.atoms.keys) {
    if (seen.contains(atomId) || excluded.contains(atomId)) continue;
    final atoms = structureOf(molecule, atomId);
    seen.addAll(atoms);
    final box = structureBox(molecule, atoms);
    final middle = (box.topLeft.x + box.bottomRight.x) / 2;
    final halfWidth = math.max(
      (box.bottomRight.x - box.topLeft.x) / 2,
      CaptionLayout.minHalfWidth,
    );
    final below = at.y - box.bottomRight.y;
    if ((at.x - middle).abs() > halfWidth || below <= 0) continue;
    var stackBottom = box.bottomRight.y;
    for (final atom in atoms) {
      if (lowestCaption[atom] case final bottom?) {
        stackBottom = math.max(stackBottom, bottom);
      }
    }
    if (at.y > stackBottom + CaptionLayout.reach) continue;
    if (nearest == null || below < nearest.$2) nearest = (atomId, below);
  }
  return nearest?.$1;
}

/// [document] with texts [textIds] made captions of the structures they're
/// under, or free where they're under none or [attaches] is false.
Document withCaptionsWhereDropped(
  Document document,
  Iterable<int> textIds,
  SpanWidth widthOf, {
  bool attaches = true,
}) {
  var result = document;
  for (final id in textIds) {
    final text = result.texts[id];
    if (text == null) continue;
    final target = attaches ? captionTarget(result, id, widthOf) : null;
    if (target == null && text.captionOf == null) continue;
    if (target != null &&
        text.captionOf != null &&
        structureOf(result.molecule, target).contains(text.captionOf)) {
      continue;
    }
    result = result.replaceText(id, text.captioning(target));
  }
  return result;
}

/// [document] after a change from [before], with captions whose atom is
/// gone given another atom of their structure in [before], and deleted
/// along with their structure when none of it is left. Captions naming an
/// atom [before] didn't have either, as a damaged file might, are freed.
Document withLiveCaptions(Document before, Document document) {
  var result = document;
  final molecule = document.molecule;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final atomId = text.captionOf;
    if (atomId == null || molecule.atoms.containsKey(atomId)) continue;
    if (!before.molecule.atoms.containsKey(atomId)) {
      result = result.replaceText(id, text.captioning(null));
      continue;
    }
    final left = structureOf(
      before.molecule,
      atomId,
    ).where(molecule.atoms.containsKey);
    result = left.isEmpty
        ? result.removeText(id)
        : result.replaceText(id, text.captioning(left.reduce(math.min)));
  }
  return result;
}

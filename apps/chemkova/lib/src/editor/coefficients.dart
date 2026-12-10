// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'attached_texts.dart';
import 'brackets.dart';
import 'compound_numbers.dart';
import 'coordinates.dart';
import 'geometry.dart';
import 'label_metrics.dart';
import 'reaction_plus.dart';

abstract final class CoefficientLayout {
  /// Between a coefficient and what it stands before: Arial's word space,
  /// as the IUPAC Green Book writes 2 H₂O.
  static const gap = 0.278 * AcsStyle.fontSize;

  /// How far left of a structure or text a number still becomes its
  /// coefficient, from the number's right edge.
  static const reach = AcsStyle.bondLength;
}

final _coefficient = RegExp(
  r'^(\d+([.,]\d+)?([/⁄]\d+)?|\d*[½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞])$',
);

/// Whether [text] reads as a stoichiometric coefficient: one line holding a
/// whole number, a decimal or a fraction, such as 2, 0.5, 3/2, ³⁄₂ or ½.
bool isCoefficientText(TextItem text) =>
    _coefficient.hasMatch(text.text.trim());

/// Whether [text] can take a coefficient: one that names something, free,
/// joined by pluses or arrows, or on an arrow; not a caption, a number, a
/// sign, a text at a bracket or a coefficient itself.
bool takesCoefficient(TextItem text) =>
    text.captionOf == null &&
    text.coefficientOf == null &&
    text.onBracket == null &&
    text.numberOf == null &&
    !isSignText(text) &&
    !isNumeral(text) &&
    !isCoefficientText(text);

/// The ids of the coefficients of the structure of [atoms].
Iterable<int> coefficientsOf(Document document, Set<int> atoms) => [
  for (final MapEntry(key: id, value: text) in document.texts.entries)
    if (atoms.contains(text.coefficientOf?.atomId)) id,
];

/// The boxes drawn around the structure of [atoms] besides its atoms and
/// bonds: its brackets with their corner texts ([bracketBoxesAround]) and
/// its coefficients, so arrows and pluses keep clear of the 2 of 2 H₂O.
List<Box> boxesAround(
  Document document,
  Set<int> atoms,
  LabelMetrics metrics,
) => [
  ...bracketBoxesAround(document, atoms, metrics),
  for (final id in coefficientsOf(document, atoms))
    switch (metrics.textBox(id, document.texts[id]!)) {
      (final topLeft, final bottomRight) => (
        topLeft: topLeft,
        bottomRight: bottomRight,
      ),
    },
];

/// The ids of the coefficients of text [textId].
Iterable<int> textCoefficientsOf(Document document, int textId) => [
  for (final MapEntry(key: id, value: text) in document.texts.entries)
    if (text.coefficientOf?.textId == textId && id != textId) id,
];

/// The box of text [id] on the page with its coefficients, so pluses,
/// arrows and its sign on an arrow measure from the 2 of 2 NADH.
Box textBoundsWithCoefficients(
  Document document,
  int id,
  TextItem text,
  LabelMetrics metrics,
) {
  var (topLeft, bottomRight) = metrics.textBox(id, text);
  for (final other in textCoefficientsOf(document, id)) {
    final (otherTopLeft, otherBottomRight) = metrics.textBox(
      other,
      document.texts[other]!,
    );
    topLeft = Point2(
      math.min(topLeft.x, otherTopLeft.x),
      math.min(topLeft.y, otherTopLeft.y),
    );
    bottomRight = Point2(
      math.max(bottomRight.x, otherBottomRight.x),
      math.max(bottomRight.y, otherBottomRight.y),
    );
  }
  return (topLeft: topLeft, bottomRight: bottomRight);
}

/// The middle of the letters of the structure of [atoms], without charges
/// or subscripts' drop, which a coefficient stands level with, as pluses
/// and arrows do.
double _level(Molecule molecule, Set<int> atoms, LabelMetrics metrics) {
  final (:topLeft, :bottomRight) = structureBox(
    molecule,
    atoms,
    metrics,
    withCharges: false,
    withSubscripts: false,
  );
  return (topLeft.y + bottomRight.y) / 2;
}

/// What text [textId] would be the coefficient of, or null when it stands
/// before nothing: a structure whose height its first line lies within,
/// give or take half the font size, or a text ([takesCoefficient]) whose
/// first line is as far from its own at most, with its middle left of
/// their box and its right edge no further than [CoefficientLayout.reach]
/// from it. The nearest wins. [excluded] atoms, such as the legend's
/// fragments, [excludedTexts], such as definitions, and what has another
/// coefficient take none.
ItemRef? coefficientTarget(
  Document document,
  int textId,
  Set<int> excluded,
  LabelMetrics metrics, {
  Set<int> excludedTexts = const {},
}) {
  final text = document.texts[textId]!;
  final (topLeft, bottomRight) = metrics.textBox(textId, text);
  final anchor = modelToPage(text.position);
  final centre = (topLeft.x + bottomRight.x) / 2;
  final molecule = document.molecule;
  final taken = <ItemRef>{
    for (final MapEntry(key: id, value: other) in document.texts.entries)
      if (id != textId) ?other.coefficientOf,
  };
  const slack = AcsStyle.fontSize / 2;
  ItemRef? nearest;
  var nearestAway = double.infinity;
  void consider(ItemRef ref, double left) {
    if (centre >= left) return;
    final away = math.max(0.0, left - bottomRight.x);
    if (away > CoefficientLayout.reach || away >= nearestAway) return;
    nearest = ref;
    nearestAway = away;
  }

  final seen = <int>{};
  for (final atomId in molecule.atoms.keys) {
    if (seen.contains(atomId) || excluded.contains(atomId)) continue;
    final atoms = structureOf(molecule, atomId);
    seen.addAll(atoms);
    if (atoms.any((atom) => taken.contains(ItemRef.atom(atom)))) continue;
    final letters = structureBox(molecule, atoms, metrics, withCharges: false);
    if (anchor.y < letters.topLeft.y - slack ||
        anchor.y > letters.bottomRight.y + slack) {
      continue;
    }
    final box = structureBounds(
      document,
      atoms,
      metrics,
      withCoefficients: false,
    );
    consider(ItemRef.atom(atomId), box.topLeft.x);
  }
  for (final MapEntry(key: id, value: other) in document.texts.entries) {
    if (id == textId || excludedTexts.contains(id)) continue;
    if (!takesCoefficient(other) || taken.contains(ItemRef.text(id))) {
      continue;
    }
    if ((modelToPage(other.position).y - anchor.y).abs() > slack) continue;
    consider(ItemRef.text(id), metrics.textBox(id, other).$1.x);
  }
  return nearest;
}

/// [document] with every coefficient before what it belongs to,
/// [CoefficientLayout.gap] left of its box, a structure's with the
/// brackets around it, its first line level with a structure's letters or
/// a text's first line.
Document laidOutCoefficients(Document document, LabelMetrics metrics) {
  var result = document;
  final molecule = document.molecule;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final double left;
    final double level;
    switch (text.coefficientOf) {
      case ItemRef(atomId: final atomId?)
          when molecule.atoms.containsKey(atomId):
        final atoms = structureOf(molecule, atomId);
        left = structureBounds(
          document,
          atoms,
          metrics,
          withCoefficients: false,
        ).topLeft.x;
        level = _level(molecule, atoms, metrics);
      case ItemRef(textId: final textId?)
          when textId != id && document.texts.containsKey(textId):
        final named = document.texts[textId]!;
        left = metrics.textBox(textId, named).$1.x;
        level = modelToPage(named.position).y;
      default:
        continue;
    }
    final (_, bottomRight) = metrics.textBox(id, text);
    final anchor = modelToPage(text.position);
    final placed = Point2(
      anchor.x + left - CoefficientLayout.gap - bottomRight.x,
      level,
    );
    if (placed.distanceTo(anchor) > 1e-6) {
      result = result.replaceText(id, text.movedTo(pageToModel(placed)));
    }
  }
  return result;
}

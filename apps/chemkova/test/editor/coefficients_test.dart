// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/brackets.dart';
import 'package:chemkova/src/editor/coefficients.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/joined_arrows.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

const two = [TextRun('2')];

final carbon = ChemicalElement.parse('C');

/// Unlabelled atoms at [points] in page coordinates, bonded in a chain.
Molecule chain(List<Point2> points) {
  var molecule = Molecule();
  int? previous;
  for (final point in points) {
    final int id;
    (molecule, id) = molecule.addAtom(
      Atom(carbon, position: pageToModel(point)),
    );
    if (previous != null) (molecule, _) = molecule.addBond(Bond(previous, id));
    previous = id;
  }
  return molecule;
}

/// Ethane at the top left, its box [bareAtomHalfSize] around its atoms.
final ethane = chain(const [Point2(0, 0), Point2(14.4, 0)]);

Editor editorWith(Molecule molecule) =>
    Editor()..load(Document(molecule: molecule));

/// The right edge of text [id]'s box on the page.
double rightOf(Editor editor, int id) =>
    editor.metrics.textBox(id, editor.document.texts[id]!).$2.x;

/// Expects text [id] to stand a word space before a structure whose box
/// starts at [left].
void expectBefore(
  Editor editor,
  int id, {
  double left = -bareAtomHalfSize,
}) {
  expect(rightOf(editor, id), closeTo(left - CoefficientLayout.gap, 1e-9));
}

void main() {
  test('a number typed before a structure stands a word space before it', () {
    final editor = editorWith(ethane);

    final id = editor.setText(null, const Point2(-9, 3), two)!;

    expect(editor.document.texts[id]!.coefficientOf, isNotNull);
    expectBefore(editor, id);
    expect(editor.pageAnchorOf(id).y, closeTo(0, 1e-9));
    editor.undo();
    expect(editor.document.texts, isEmpty);
  });

  test('fractions and decimals are coefficients too, other texts not', () {
    for (final (written, coefficient) in const [
      ('½', true),
      ('3/2', true),
      ('3⁄2', true),
      ('0.5', true),
      ('12', true),
      ('2a', false),
      ('IV', false),
      ('H₂', false),
    ]) {
      final text = TextItem([TextRun(written)], position: const Point2(0, 0));
      expect(isCoefficientText(text), coefficient, reason: written);
    }
  });

  test('far from a structure, with Shift or under it, a number is no '
      'coefficient', () {
    final editor = editorWith(ethane);
    final far = editor.setText(null, const Point2(-40, 0), two)!;
    final under = editor.setText(null, const Point2(7, 25), two)!;
    editor.snaps = false;
    final shifted = editor.setText(null, const Point2(-9, 0), two)!;

    for (final id in [far, under, shifted]) {
      expect(editor.document.texts[id]!.coefficientOf, isNull);
    }
    expect(editor.document.texts[under]!.captionOf, isNotNull);
  });

  test('a coefficient moves with its structure, and takes it along', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(-9, 0), two)!;

    editor
      ..press(const Point2(7.2, 0))
      ..move(const Point2(57.2, 20))
      ..release(const Point2(57.2, 20));
    expectBefore(editor, id, left: 50 - bareAtomHalfSize);
    expect(editor.pageAnchorOf(id).y, closeTo(20, 1e-9));

    final at = editor.pageAnchorOf(id);
    editor
      ..press(at)
      ..move(at + const Point2(-30, 0))
      ..release(at + const Point2(-30, 0));
    expect(editor.document.texts[id]!.coefficientOf, isNotNull);
    expectBefore(editor, id, left: 20 - bareAtomHalfSize);
  });

  test('pluses and arrows measure from the coefficient', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(-9, 0), two)!;

    final box = structureBounds(editor.document, {0, 1}, editor.metrics);
    final (topLeft, _) = editor.metrics.textBox(
      id,
      editor.document.texts[id]!,
    );
    expect(box.topLeft.x, closeTo(topLeft.x, 1e-9));
  });

  test('an arrow arriving from the left stops before the coefficient', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(-9, 0), two)!;
    const gap = 5.0;

    final end = joinedEndAt(
      editor.document,
      const [ItemRef.atom(0)],
      const Point2(-1, 0),
      editor.metrics,
      gap,
    )!;
    final (topLeft, _) = editor.metrics.textBox(
      id,
      editor.document.texts[id]!,
    );
    expect(end.x, closeTo(topLeft.x - gap, 1e-9));
  });

  test('deleting an atom keeps the coefficient, deleting the structure '
      'not', () {
    final editor = editorWith(
      chain(const [Point2(0, 0), Point2(14.4, 0), Point2(28.8, 0)]),
    );
    final id = editor.setText(null, const Point2(-9, 0), two)!;
    final anchor = editor.document.texts[id]!.coefficientOf!.atomId!;

    editor
      ..hover(modelToPage(editor.molecule.atoms[anchor]!.position))
      ..deleteHovered();
    expect(editor.document.texts[id]!.coefficientOf, isNotNull);

    editor
      ..selectAll()
      ..deleteSelection();
    expect(editor.document.isEmpty, isTrue);
  });

  group('before a text', () {
    test('a number typed before a text stands a word space before it', () {
      final editor = Editor();
      final named = editor.setText(null, const Point2(40, 0), const [
        TextRun('H'),
        TextRun('2', script: TextScript.subscript),
        TextRun('O'),
      ])!;
      final left = editor.metrics
          .textBox(named, editor.document.texts[named]!)
          .$1
          .x;

      final id = editor.setText(null, Point2(left - 6, 2), two)!;

      expect(editor.document.texts[id]!.coefficientOf, ItemRef.text(named));
      expectBefore(editor, id, left: left);
      expect(editor.pageAnchorOf(id).y, closeTo(0, 1e-9));
    });

    test('it moves with its text and goes with it', () {
      final editor = Editor();
      final named = editor.setText(null, const Point2(40, 0), const [
        TextRun('NADH'),
      ])!;
      final left = editor.metrics
          .textBox(named, editor.document.texts[named]!)
          .$1
          .x;
      final id = editor.setText(null, Point2(left - 6, 0), two)!;

      final at = editor.pageAnchorOf(named);
      editor
        ..press(at)
        ..move(at + const Point2(30, 20))
        ..release(at + const Point2(30, 20));
      expectBefore(editor, id, left: left + 30);
      expect(editor.pageAnchorOf(id).y, closeTo(20, 1e-9));

      editor
        ..hover(editor.pageAnchorOf(named))
        ..deleteHovered();
      expect(editor.document.texts, isEmpty);
    });
  });
}

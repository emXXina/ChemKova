// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

/// Ethane on the page, its atoms 14.4 points apart.
Document ethane() => Document(
  molecule: Molecule(
    atoms: {
      0: Atom(carbon, position: pageToModel(const Point2(100, 100))),
      1: Atom(carbon, position: pageToModel(const Point2(114.4, 100))),
    },
    bonds: {0: const Bond(0, 1)},
  ),
);

Document template() => Document(
  molecule: Molecule(atoms: {0: Atom(ChemicalElement.parse('N'))}),
);

void main() {
  test('undo while a template is dragged takes only the template out', () {
    final editor = Editor()
      ..press(const Point2(100, 100))
      ..release(const Point2(100, 100));
    expect(editor.molecule.atoms, hasLength(1));

    editor
      ..dragTemplate(template(), const Point2(200, 200))
      ..undo();

    expect(editor.molecule.atoms, hasLength(1));
    expect(editor.canRedo, isFalse);
    editor.undo();
    expect(editor.molecule.atoms, isEmpty);
  });

  test('redo while a template is dragged takes only the template out', () {
    final editor = Editor()
      ..press(const Point2(100, 100))
      ..release(const Point2(100, 100))
      ..undo();

    editor
      ..dragTemplate(template(), const Point2(200, 200))
      ..redo();

    expect(editor.molecule.atoms, isEmpty);
    expect(editor.canRedo, isTrue);
    editor.redo();
    expect(editor.molecule.atoms, hasLength(1));
  });

  test('Delete while a template is dragged takes only the template out', () {
    final editor = Editor()..load(ethane());

    editor.dragTemplate(template(), const Point2(200, 200));
    expect(editor.molecule.atoms, hasLength(3));

    expect(editor.deleteSelection(), isTrue);
    expect(editor.molecule.atoms, hasLength(2));
    expect(editor.canUndo, isFalse);
    expect(() => editor.drawing, returnsNormally);
  });

  test('Delete while the selection is dragged deletes it and ends the '
      'drag', () {
    final editor = Editor()
      ..load(ethane())
      ..selectAll()
      ..press(const Point2(100, 100))
      ..move(const Point2(130, 120));

    expect(editor.deleteSelection(), isTrue);

    expect(editor.molecule.atoms, isEmpty);
    expect(editor.hasPress, isFalse);
    expect(() => editor.drawing, returnsNormally);
    editor.release(const Point2(130, 120));
    expect(editor.molecule.atoms, isEmpty);
    editor.undo();
    expect(editor.molecule.atoms, hasLength(2));
  });
}

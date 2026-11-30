// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/captions.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

/// Unlabelled atoms at [points] in page coordinates, bonded in a chain.
Molecule chain(List<Point2> points, {Molecule? onto}) {
  var molecule = onto ?? Molecule();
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

/// Ethane at the top left, its box from (-5, -5) to (19.4, 5).
final ethane = chain(const [Point2(0, 0), Point2(14.4, 0)]);

/// Where the first caption of a structure whose box ends at [bottom] is
/// centred.
double firstLine(double bottom) =>
    bottom + CaptionLayout.gap + AcsStyle.fontSize / 2;

Editor editorWith(Molecule molecule) =>
    Editor()..load(Document(molecule: molecule));

const one = [TextRun('1', bold: true)];

void main() {
  test('a text started under a structure is centred below it', () {
    final editor = editorWith(ethane);

    final id = editor.setText(null, const Point2(12, 30), one)!;

    expect(editor.document.texts[id]!.captionOf, isNotNull);
    expectPage(editor.pageAnchorOf(id), Point2(7.2, firstLine(5)));
    editor.undo();
    expect(editor.document.texts, isEmpty);
  });

  test('with Shift, or away from structures, a text stays free', () {
    final editor = editorWith(ethane)..snaps = false;
    final shifted = editor.setText(null, const Point2(12, 30), one)!;
    editor.snaps = true;
    final beside = editor.setText(null, const Point2(60, 30), one)!;
    final far = editor.setText(null, const Point2(7, 80), one)!;

    for (final id in [shifted, beside, far]) {
      expect(editor.document.texts[id]!.captionOf, isNull);
    }
    expectPage(editor.pageAnchorOf(shifted), const Point2(12, 30));
  });

  test('a caption moves with its structure and stays centred as it grows', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(7, 30), one)!;

    editor
      ..press(const Point2(7.2, 0))
      ..move(const Point2(57.2, 0));
    final dragged = editor.drawing.whereType<TextOp>().single;
    expect(dragged.anchor.x, closeTo(57.2, 1e-9));
    editor.release(const Point2(57.2, 0));
    expectPage(editor.pageAnchorOf(id), Point2(57.2, firstLine(5)));

    editor
      ..press(const Point2(64.4, 0))
      ..move(const Point2(100, 20))
      ..release(const Point2(100, 20));
    final box = structureBox(editor.molecule, editor.molecule.atoms.keys);
    expect(editor.molecule.atoms, hasLength(3));
    expectPage(
      editor.pageAnchorOf(id),
      Point2(
        (box.topLeft.x + box.bottomRight.x) / 2,
        firstLine(box.bottomRight.y),
      ),
    );
  });

  test('captions stack in their order from top to bottom', () {
    final editor = editorWith(ethane);
    final first = editor.setText(null, const Point2(7, 30), one)!;
    final formula = editor.setText(null, const Point2(7, 45), const [
      TextRun('C'),
      TextRun('2', script: TextScript.subscript),
      TextRun('H'),
      TextRun('6', script: TextScript.subscript),
    ])!;
    final above = editor.setText(null, const Point2(7, 12), const [
      TextRun('a'),
    ])!;

    final tops = {
      for (final id in [above, first, formula])
        id: textBounds(
          renderText(id, editor.document.texts[id]!),
          editor.spanWidth,
        ),
    };
    expect(tops[above]!.$1.y, closeTo(5 + CaptionLayout.gap, 1e-9));
    expect(
      tops[first]!.$1.y,
      closeTo(tops[above]!.$2.y + CaptionLayout.spacing, 1e-9),
    );
    expect(
      tops[formula]!.$1.y,
      closeTo(tops[first]!.$2.y + CaptionLayout.spacing, 1e-9),
    );
  });

  test('captions of structures side by side share a line', () {
    final tall = chain(const [Point2(100, 0), Point2(100, 14.4)], onto: ethane);
    final editor = editorWith(tall);

    final short = editor.setText(null, const Point2(7, 20), one)!;
    final long = editor.setText(null, const Point2(100, 40), one)!;

    expect(editor.pageAnchorOf(short).y, closeTo(firstLine(19.4), 1e-9));
    expect(editor.pageAnchorOf(long).y, closeTo(firstLine(19.4), 1e-9));
  });

  test('a caption dragged away is freed, and dropped under one attaches', () {
    final editor = editorWith(
      chain(const [Point2(200, 0), Point2(214.4, 0)], onto: ethane),
    );
    final id = editor.setText(null, const Point2(7, 30), one)!;
    final at = editor.pageAnchorOf(id);

    editor
      ..press(at)
      ..move(at + const Point2(0, 80))
      ..release(at + const Point2(0, 80));
    expect(editor.document.texts[id]!.captionOf, isNull);
    expectPage(editor.pageAnchorOf(id), at + const Point2(0, 80));

    final free = editor.pageAnchorOf(id);
    editor
      ..press(free)
      ..move(const Point2(210, 25));
    expect(
      editor.drawing.whereType<TextOp>().single.anchor.x,
      closeTo(207.2, 1e-9),
    );
    editor.release(const Point2(210, 25));
    expect(
      editor.molecule.atoms.keys.where(
        (atom) => editor.molecule.atoms[atom]!.position.x > 10,
      ),
      contains(editor.document.texts[id]!.captionOf),
    );

    editor.snaps = false;
    final caption = editor.pageAnchorOf(id);
    editor
      ..press(caption)
      ..move(caption + const Point2(0, 10))
      ..release(caption + const Point2(0, 10));
    expect(editor.document.texts[id]!.captionOf, isNull);
  });

  test('deleting an atom keeps the caption, deleting the structure not', () {
    final editor = editorWith(
      chain(const [Point2(0, 0), Point2(14.4, 0), Point2(28.8, 0)]),
    );
    final id = editor.setText(null, const Point2(14, 30), one)!;
    final anchor = editor.document.texts[id]!.captionOf!;

    editor
      ..hover(modelToPage(editor.molecule.atoms[anchor]!.position))
      ..deleteHovered();
    expect(editor.document.texts[id]!.captionOf, isNotNull);

    editor
      ..selectAll()
      ..deleteSelection();
    expect(editor.document.isEmpty, isTrue);
  });

  test('a definition under a structure stays free', () {
    final editor = editorWith(ethane);

    final id = editor.setText(null, const Point2(7, 30), const [
      TextRun('R'),
      TextRun('1', script: TextScript.superscript),
      TextRun(' = Me'),
    ])!;

    expect(editor.document.texts[id]!.captionOf, isNull);
  });

  test('copying copies only what is selected, captions staying captions', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(7, 30), one)!;

    editor
      ..press(const Point2(-10, -10))
      ..move(const Point2(25, 8))
      ..release(const Point2(25, 8));
    expect(editor.selectedPart!.texts, isEmpty);

    editor
      ..press(const Point2(-10, -10))
      ..move(const Point2(25, 30))
      ..release(const Point2(25, 30));
    final part = editor.selectedPart!;
    expect(part.texts.keys, [id]);
    editor.paste(part, at: const Point2(200, 0));
    final pasted = editor.selectedTextIds.single;
    expect(
      editor.selectedAtomIds,
      contains(editor.document.texts[pasted]!.captionOf),
    );

    editor.clearSelection();
    editor
      ..press(const Point2(-10, 15))
      ..move(const Point2(25, 30))
      ..release(const Point2(25, 30));
    expect(editor.selectedPart!.texts.values.single.captionOf, isNull);
  });

  group('highlights the structure a caption belongs to', () {
    test('a caption under the pointer shows its structure', () {
      final editor = editorWith(
        chain(const [Point2(200, 0), Point2(214.4, 0)], onto: ethane),
      );
      final id = editor.setText(null, const Point2(7, 30), one)!;

      editor.hover(editor.pageAnchorOf(id));

      expect(editor.drawing.whereType<AtomHighlightOp>(), hasLength(2));
      expect(editor.drawing.whereType<BondHighlightOp>(), hasLength(1));
    });

    test('a free text shows nothing, nor does a structure', () {
      final editor = editorWith(ethane);
      final free = editor.setText(null, const Point2(100, 100), one)!;
      editor.setText(null, const Point2(7, 30), one);

      editor.hover(editor.pageAnchorOf(free));
      expect(editor.drawing.whereType<AtomHighlightOp>(), isEmpty);
      editor.hover(const Point2(7.2, 0));
      expect(editor.drawing.whereType<TextHighlightOp>(), isEmpty);
    });

    test('a text being typed under a structure shows it', () {
      final editor = editorWith(ethane);

      final ops = editor.editingTextOf(null, const Point2(7, 30), one);

      expect(ops.whereType<AtomHighlightOp>(), hasLength(2));
    });
  });
}

void expectPage(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

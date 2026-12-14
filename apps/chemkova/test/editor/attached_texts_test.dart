// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/attached_texts.dart';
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

/// Ethane at the top left, its box [bareAtomHalfSize] around its atoms.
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

    final id = editor.setText(null, const Point2(12, 25), one)!;

    expect(editor.document.texts[id]!.captionOf, isNotNull);
    expectPage(
      editor.pageAnchorOf(id),
      Point2(7.2, firstLine(bareAtomHalfSize)),
    );
    editor.undo();
    expect(editor.document.texts, isEmpty);
  });

  test('with Shift, or away from structures, a text stays free', () {
    final editor = editorWith(ethane)..snaps = false;
    final shifted = editor.setText(null, const Point2(12, 25), one)!;
    editor.snaps = true;
    final beside = editor.setText(null, const Point2(60, 30), one)!;
    final far = editor.setText(null, const Point2(7, 80), one)!;

    for (final id in [shifted, beside, far]) {
      expect(editor.document.texts[id]!.captionOf, isNull);
    }
    expectPage(editor.pageAnchorOf(shifted), const Point2(12, 25));
  });

  test('the box takes in hydrogens stacked above a label', () {
    var molecule = chain(const [
      Point2(0, 0),
      Point2(14.4, 0),
      Point2(28.8, 0),
    ]);
    molecule = molecule.replaceAtom(
      1,
      Atom(
        ChemicalElement.parse('N'),
        position: molecule.atoms[1]!.position,
      ),
    );
    final editor = editorWith(molecule);

    final box = structureBox(molecule, {0, 1, 2}, editor.metrics);

    // The N's H is stacked above it, its line a half cap height tall either
    // way.
    expect(box.topLeft.y, closeTo(-stackedHydrogenSpacing - 3.6, 1e-6));
  });

  test('a caption moves with its structure and stays centred as it grows', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(7, 25), one)!;

    editor
      ..press(const Point2(7.2, 0))
      ..move(const Point2(57.2, 0));
    final dragged = editor.drawing.whereType<TextOp>().single;
    expect(dragged.anchor.x, closeTo(57.2, 1e-9));
    editor.release(const Point2(57.2, 0));
    expectPage(
      editor.pageAnchorOf(id),
      Point2(57.2, firstLine(bareAtomHalfSize)),
    );

    editor
      ..press(const Point2(64.4, 0))
      ..move(const Point2(100, 20))
      ..release(const Point2(100, 20));
    final box = structureBox(
      editor.molecule,
      editor.molecule.atoms.keys,
      editor.metrics,
    );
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
    final first = editor.setText(null, const Point2(7, 25), one)!;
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
    expect(
      tops[above]!.$1.y,
      closeTo(bareAtomHalfSize + CaptionLayout.gap, 1e-9),
    );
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

    expect(
      editor.pageAnchorOf(short).y,
      closeTo(firstLine(14.4 + bareAtomHalfSize), 1e-9),
    );
    expect(
      editor.pageAnchorOf(long).y,
      closeTo(firstLine(14.4 + bareAtomHalfSize), 1e-9),
    );
  });

  test('a caption dragged away is freed, and dropped under one attaches', () {
    final editor = editorWith(
      chain(const [Point2(200, 0), Point2(214.4, 0)], onto: ethane),
    );
    final id = editor.setText(null, const Point2(7, 25), one)!;
    final at = editor.pageAnchorOf(id);

    // Held first, as a plain drag moves its structure along.
    editor
      ..press(at)
      ..liftPress()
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
      ..liftPress()
      ..move(caption + const Point2(0, 10))
      ..release(caption + const Point2(0, 10));
    expect(editor.document.texts[id]!.captionOf, isNull);
  });

  test('dragging a caption moves its structure along, still attached', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(7, 25), one)!;
    final at = editor.pageAnchorOf(id);

    editor
      ..press(at)
      ..move(at + const Point2(50, 20))
      ..release(at + const Point2(50, 20));

    expect(editor.document.texts[id]!.captionOf, isNotNull);
    expectPage(editor.pagePositionOf(0), const Point2(50, 20));
    expectPage(editor.pageAnchorOf(id), at + const Point2(50, 20));
  });

  test('with Shift, dragging a caption still moves its structure, landing '
      'where dropped', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(7, 25), one)!;
    final at = editor.pageAnchorOf(id);
    editor
      ..extendsSelection = true
      ..snaps = false
      ..press(at)
      ..move(at + const Point2(51, 21))
      ..release(at + const Point2(51, 21));

    expect(editor.document.texts[id]!.captionOf, isNotNull);
    expectPage(editor.pagePositionOf(0), const Point2(51, 21));
    expectPage(editor.pageAnchorOf(id), at + const Point2(51, 21));
  });

  test('a held caption shows lifted until it moves', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(7, 25), one)!;
    final at = editor.pageAnchorOf(id);

    editor.press(at);
    expect(editor.drawing.whereType<SelectedTextOp>(), isEmpty);
    editor.liftPress();
    expect(editor.drawing.whereType<SelectedTextOp>(), hasLength(1));
    editor.cancel();
    expect(editor.drawing.whereType<SelectedTextOp>(), isEmpty);
    expect(editor.document.texts[id]!.captionOf, isNotNull);
  });

  test('deleting an atom keeps the caption, deleting the structure not', () {
    final editor = editorWith(
      chain(const [Point2(0, 0), Point2(14.4, 0), Point2(28.8, 0)]),
    );
    final id = editor.setText(null, const Point2(14, 25), one)!;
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

    final id = editor.setText(null, const Point2(7, 25), const [
      TextRun('R'),
      TextRun('1', script: TextScript.superscript),
      TextRun(' = Me'),
    ])!;

    expect(editor.document.texts[id]!.captionOf, isNull);
  });

  test('copying copies only what is selected, captions staying captions', () {
    final editor = editorWith(ethane);
    final id = editor.setText(null, const Point2(7, 25), one)!;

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

  group('formula captions', () {
    test('Add Formula captions what is selected, kept up to date', () {
      final editor = editorWith(ethane);
      final number = editor.setText(null, const Point2(7, 25), one)!;
      editor.selectAll();
      expect(editor.canAddFormula, isTrue);

      expect(editor.addFormula(), isTrue);
      final id = editor.document.texts.keys.singleWhere((id) => id != number);
      final formula = editor.document.texts[id]!;
      expect(formula.showsFormula, isTrue);
      expect(formula.captionOf, isNotNull);
      expect(formula.text, 'C2H6\nM = 30.07 g/mol');
      expect(formula.runs[1].script, TextScript.subscript);
      expect(editor.canAddFormula, isFalse);
      expect(
        editor.pageAnchorOf(id).y,
        greaterThan(editor.pageAnchorOf(number).y),
      );

      editor
        ..clearSelection()
        ..press(const Point2(14.4, 0))
        ..move(const Point2(30, 10))
        ..release(const Point2(30, 10));
      expect(editor.molecule.atoms, hasLength(3));
      expect(editor.document.texts[id]!.text, 'C3H8\nM = 44.10 g/mol');

      editor.undo();
      expect(editor.document.texts[id]!.text, 'C2H6\nM = 30.07 g/mol');
      editor.undo();
      expect(editor.document.texts.keys, [number]);
    });

    test('a formula retyped stays as typed', () {
      final editor = editorWith(ethane)..selectAll();
      editor.addFormula();
      final id = editor.document.texts.keys.single;

      editor.setText(id, editor.pageAnchorOf(id), const [TextRun('ethane')]);
      editor
        ..clearSelection()
        ..press(const Point2(14.4, 0))
        ..move(const Point2(30, 10))
        ..release(const Point2(30, 10));

      expect(editor.document.texts[id]!.showsFormula, isFalse);
      expect(editor.document.texts[id]!.text, 'ethane');
    });

    test('Unlink and Edit keeps the formula as it is, as typed text', () {
      final editor = editorWith(ethane)..selectAll();
      editor.addFormula();
      final id = editor.document.texts.keys.single;
      expect(editor.showsFormula(id), isTrue);

      editor.keepFormulaAsText(id);
      expect(editor.showsFormula(id), isFalse);
      expect(editor.document.texts[id]!.text, 'C2H6\nM = 30.07 g/mol');
      expect(editor.document.texts[id]!.captionOf, isNotNull);

      editor.undo();
      expect(editor.showsFormula(id), isTrue);
    });

    test('without a molar mass, the caption says why', () {
      final editor = editorWith(
        Molecule(
          atoms: {
            0: Atom(carbon),
            1: Atom(
              carbon,
              position: pageToModel(const Point2(14.4, 0)),
              alias: 'R',
            ),
          },
          bonds: {0: const Bond(0, 1)},
        ),
      )..selectAll();
      editor.addFormula();
      final id = editor.document.texts.keys.single;

      expect(editor.document.texts[id]!.text, 'CH3R');
      expect(
        editor.warnings.singleWhere((warning) => warning.textId == id).message,
        'The molar mass is left out, as R stands for a part of the '
        'structure left open.',
      );
      // Highlighted as the other likely mistakes are.
      editor.clearSelection();
      expect(editor.drawing.whereType<TextWarningOp>(), hasLength(1));
      editor.showWarnings = false;
      expect(editor.drawing.whereType<TextWarningOp>(), isEmpty);
    });

    test('runs lower counts and raise the charge, in Hill order', () {
      final runs = formulaCaptionRuns(
        molecularFormula(
          Molecule(atoms: {0: Atom(ChemicalElement.parse('N'), charge: 1)}),
          const [0],
        ),
      );

      expect([for (final run in runs) run.text], [
        'H',
        '4',
        'N',
        '+',
        '\nM = 18.04 g/mol',
      ]);
      expect(runs[3].script, TextScript.superscript);
    });

    test('runs raise a mass number before its symbol, D and T as they are', () {
      final hydrogen = ChemicalElement.parse('H');
      final carbon = ChemicalElement.parse('C');
      final runs = formulaCaptionRuns(
        molecularFormula(
          Molecule(
            atoms: {
              0: Atom(carbon, isotope: 13),
              1: Atom(carbon),
              2: Atom(hydrogen, isotope: 2),
            },
            bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
          ),
          const [0, 1, 2],
        ),
      );

      expect([for (final run in runs) run.text], [
        '13',
        'CCH',
        '5',
        'D\nM = 32.07 g/mol',
      ]);
      expect(runs[0].script, TextScript.superscript);
      expect(runs[2].script, TextScript.subscript);
    });

    test('runs raise an R group\'s number, as it\'s drawn', () {
      final carbon = ChemicalElement.parse('C');
      final runs = formulaCaptionRuns(
        molecularFormula(
          Molecule(
            atoms: {
              0: Atom(carbon),
              1: Atom(carbon, alias: 'R^1', position: const Point2(1.5, 0)),
            },
            bonds: {0: const Bond(0, 1)},
          ),
          const [0, 1],
        ),
      );

      expect([for (final run in runs) run.text], ['CH', '3', 'R', '1']);
      expect(runs[3].script, TextScript.superscript);
    });
  });

  group('highlights the structure a caption belongs to', () {
    test('a caption under the pointer shows its structure', () {
      final editor = editorWith(
        chain(const [Point2(200, 0), Point2(214.4, 0)], onto: ethane),
      );
      final id = editor.setText(null, const Point2(7, 25), one)!;

      editor.hover(editor.pageAnchorOf(id));

      expect(editor.drawing.whereType<AtomHighlightOp>(), hasLength(2));
      expect(editor.drawing.whereType<BondHighlightOp>(), hasLength(1));
    });

    test('a free text shows nothing, nor does a structure', () {
      final editor = editorWith(ethane);
      final free = editor.setText(null, const Point2(100, 100), one)!;
      editor.setText(null, const Point2(7, 25), one);

      editor.hover(editor.pageAnchorOf(free));
      expect(editor.drawing.whereType<AtomHighlightOp>(), isEmpty);
      editor.hover(const Point2(7.2, 0));
      expect(editor.drawing.whereType<TextHighlightOp>(), isEmpty);
    });

    test('a text being typed under a structure shows it', () {
      final editor = editorWith(ethane);

      final ops = editor.editingTextOf(null, const Point2(7, 25), one);

      expect(ops.whereType<AtomHighlightOp>(), hasLength(2));
    });
  });

  group('texts on arrows', () {
    test('texts above and below an arrow are centred on it and stacked', () {
      final editor = editorWithArrow();

      final above = editor.setText(null, const Point2(30, -8), thf)!;
      final below = editor.setText(null, const Point2(10, 9), thf)!;
      final further = editor.setText(null, const Point2(20, 20), thf)!;

      expect(editor.document.texts[above]!.onArrow, 0);
      expectPage(editor.pageAnchorOf(above), const Point2(21.6, -nextToArrow));
      expectPage(editor.pageAnchorOf(below), const Point2(21.6, nextToArrow));
      expectPage(
        editor.pageAnchorOf(further),
        const Point2(
          21.6,
          nextToArrow + AcsStyle.fontSize + ArrowTextLayout.spacing,
        ),
      );
      editor.undo();
      expect(editor.document.texts, hasLength(2));
    });

    test('an arrow grows around its middle to fit its texts', () {
      final editor = editorWithArrow();
      final id = editor.setText(null, const Point2(21.6, -8), const [
        TextRun('TMEDA, n-BuLi'),
      ])!;

      const needed = 13 * 6 + 2 * ArrowTextLayout.overhang;
      var drawn = editor.document.arrows[0]!;
      expectPage(modelToPage(drawn.tail), const Point2(21.6 - needed / 2, 0));
      expectPage(modelToPage(drawn.head), const Point2(21.6 + needed / 2, 0));

      editor.setText(id, const Point2(0, 0), thf);
      drawn = editor.document.arrows[0]!;
      expect(modelToPage(drawn.tail).x, closeTo(21.6 - needed / 2, 1e-9));
    });

    test('texts move with their arrow and go with it', () {
      final editor = editorWithArrow();
      final id = editor.setText(null, const Point2(21.6, -8), thf)!;

      editor
        ..press(const Point2(10, 0))
        ..move(const Point2(10, 50))
        ..release(const Point2(10, 50));
      expectPage(editor.pageAnchorOf(id), const Point2(21.6, 50 - nextToArrow));

      editor
        ..hover(const Point2(10, 50))
        ..deleteHovered();
      expect(editor.document.isEmpty, isTrue);
    });

    test('texts keep their sides however far their arrow moves', () {
      final editor = editorWithArrow();
      final above = editor.setText(null, const Point2(21.6, -8), thf)!;
      final below = editor.setText(null, const Point2(21.6, 8), thf)!;

      for (final dy in const [-40.0, 80.0]) {
        editor
          ..press(const Point2(10, 0))
          ..move(Point2(10, dy));
        final ops = editor.drawing.whereType<TextOp>().toList();
        final drawn = {for (final op in ops) op.textId: op.anchor.y};
        expect(drawn[above], closeTo(dy - nextToArrow, 1e-9));
        expect(drawn[below], closeTo(dy + nextToArrow, 1e-9));
        editor.release(Point2(10, dy));
        expect(editor.pageAnchorOf(above).y, closeTo(dy - nextToArrow, 1e-9));
        expect(editor.pageAnchorOf(below).y, closeTo(dy + nextToArrow, 1e-9));
        editor.undo();
      }
    });

    test('texts turn with their arrow, staying on its side', () {
      final editor = editorWithArrow();
      final above = editor.setText(null, const Point2(21.6, -8), thf)!;

      editor
        ..press(const Point2(-10, -3))
        ..move(const Point2(60, 3))
        ..release(const Point2(60, 3));
      final bounds = editor.selectionBounds!;
      final centre = (bounds.topLeft + bounds.bottomRight) * 0.5;
      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      // A quarter turn anticlockwise takes the handle from above to the left.
      final left = centre - Point2(handle.centre.distanceTo(centre), 0);
      editor
        ..press(handle.centre)
        ..move(left)
        ..release(left);

      final arrow = editor.document.arrows[0]!;
      final along = modelToPage(arrow.head) - modelToPage(arrow.tail);
      final out = editor.pageAnchorOf(above) - modelToPage(arrow.tail);
      expect(along.cross(out), lessThan(0));
    });

    test('mirroring an arrow alone keeps its texts on their sides', () {
      final editor = editorWithArrow();
      final above = editor.setText(null, const Point2(21.6, -8), thf)!;

      editor
        ..press(const Point2(-10, -3))
        ..move(const Point2(60, 3))
        ..release(const Point2(60, 3));
      expect(editor.selectedTextIds, isEmpty);
      editor.reflectSelection();

      expect(editor.pageAnchorOf(above).y, closeTo(-nextToArrow, 1e-9));
    });

    test('with Shift, or dragged away, a text is free', () {
      final editor = editorWithArrow()..snaps = false;
      final shifted = editor.setText(null, const Point2(30, -8), thf)!;
      expect(editor.document.texts[shifted]!.onArrow, isNull);

      editor.snaps = true;
      final id = editor.setText(null, const Point2(30, 8), thf)!;
      final at = editor.pageAnchorOf(id);
      editor
        ..press(at)
        ..move(at + const Point2(0, 60))
        ..release(at + const Point2(0, 60));
      expect(editor.document.texts[id]!.onArrow, isNull);
    });

    test('a text on an arrow highlights it', () {
      final editor = editorWithArrow();
      final id = editor.setText(null, const Point2(21.6, -8), thf)!;

      editor.hover(editor.pageAnchorOf(id));

      expect(editor.drawing.whereType<BondHighlightOp>(), hasLength(1));
    });

    test('copied without its arrow, a text is free', () {
      final editor = editorWithArrow();
      editor.setText(null, const Point2(21.6, -8), thf);

      editor
        ..press(const Point2(-10, -20))
        ..move(const Point2(60, -3))
        ..release(const Point2(60, -3));
      expect(editor.selectedPart!.texts.values.single.onArrow, isNull);

      editor.selectAll();
      editor.paste(editor.selectedPart!, at: const Point2(200, 200));
      final pasted = editor.document.texts[editor.selectedTextIds.single]!;
      expect(editor.selectedArrowIds, contains(pasted.onArrow));
    });
  });
}

/// Every character is 6 points wide at full size.
double widthOf(LabelSpan span) =>
    span.text.length * 6 * spanFontSize(span) / 10;

/// A reaction arrow 3 bond lengths long, pointing right from the origin,
/// its middle at (21.6, 0).
Editor editorWithArrow() => Editor()
  ..spanWidth = widthOf
  ..load(
    Document(
      arrows: {
        0: Arrow(
          pageToModel(const Point2(0, 0)),
          pageToModel(const Point2(3 * AcsStyle.bondLength, 0)),
        ),
      },
    ),
  );

/// From an arrow's line to the middle of a one-line text next to it.
const nextToArrow =
    ArrowLayout.headHalfWidth + ArrowTextLayout.gap + AcsStyle.fontSize / 2;

const thf = [TextRun('THF')];

void expectPage(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

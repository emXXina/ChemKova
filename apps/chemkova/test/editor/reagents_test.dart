// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/attached_texts.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/label_metrics.dart';
import 'package:chemkova/src/editor/reaction_plus.dart';
import 'package:chemkova/src/editor/reagents.dart';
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

/// Every character is 6 points wide at full size.
double widthOf(LabelSpan span) =>
    span.text.length * 6 * spanFontSize(span) / 10;

/// A reaction arrow from (0, 0) to (43.2, 0), and ethane from (100, 0) to
/// (114.4, 0), atoms 0 and 1, with [molecule] drawn onto it.
Editor editorWithArrow({Molecule? molecule}) => Editor()
  ..spanWidth = widthOf
  ..load(
    Document(
      molecule:
          molecule ?? chain(const [Point2(100, 0), Point2(114.4, 0)]),
      arrows: {
        0: Arrow(
          pageToModel(const Point2(0, 0)),
          pageToModel(const Point2(3 * AcsStyle.bondLength, 0)),
        ),
      },
    ),
  );

/// Where the middle of a bare structure one atom high goes above the arrow.
const aboveArrow =
    ArrowLayout.headHalfWidth + ArrowTextLayout.gap + bareAtomHalfSize;

/// Drags the ethane by its bond from (107.2, 0) to [to].
void dragEthane(Editor editor, Point2 to) => editor
  ..press(const Point2(107.2, 0))
  ..move(to)
  ..release(to);

void expectPage(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-6));
  expect(actual.y, closeTo(expected.y, 1e-6));
}

Point2 atomAt(Editor editor, int id) =>
    modelToPage(editor.molecule.atoms[id]!.position);

void main() {
  test('a structure dropped beside an arrow is written on it, centred '
      'above it', () {
    final editor = editorWithArrow();

    dragEthane(editor, const Point2(24, -10));

    expect(editor.document.arrows[0]!.reagents, anyOf({0}, {1}));
    expect(isReagent(editor.document, 1), isTrue);
    expectPage(atomAt(editor, 0), const Point2(21.6 - 7.2, -aboveArrow));
    expectPage(atomAt(editor, 1), const Point2(21.6 + 7.2, -aboveArrow));
    editor.undo();
    expect(editor.document.arrows[0]!.reagents, isEmpty);
    expectPage(atomAt(editor, 0), const Point2(100, 0));
  });

  test('an atom clicked beside an arrow is written on it', () {
    final editor = editorWithArrow()
      ..press(const Point2(20, 8))
      ..release(const Point2(20, 8));

    expect(editor.document.arrows[0]!.reagents, {2});
    // A lone carbon is drawn as CH₄, its box centred rather than its atom.
    final box = structureBox(editor.molecule, {2}, LabelMetrics(widthOf));
    expect((box.topLeft.x + box.bottomRight.x) / 2, closeTo(21.6, 1e-6));
    expect(
      box.topLeft.y,
      closeTo(ArrowLayout.headHalfWidth + ArrowTextLayout.gap, 1e-6),
    );
  });

  test('a reagent keeps its number as close under it as a text on the '
      'arrow keeps its own', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, 10));

    final id = editor.setText(
      null,
      const Point2(21.6, aboveArrow + bareAtomHalfSize + 4),
      const [TextRun('1', bold: true)],
    )!;

    final text = editor.document.texts[id]!;
    expect(text.captionOf, anyOf(0, 1));
    expectPage(atomAt(editor, 0), const Point2(21.6 - 7.2, aboveArrow));
    final (topLeft, bottomRight) = LabelMetrics(widthOf).textBox(id, text);
    expect((topLeft.x + bottomRight.x) / 2, closeTo(21.6, 1e-6));
    expect(
      topLeft.y,
      closeTo(aboveArrow + bareAtomHalfSize + ArrowTextLayout.spacing, 1e-6),
    );
  });

  test('the arrow grows to fit a wide reagent', () {
    final editor = editorWithArrow(
      molecule: chain(const [
        Point2(100, 0),
        Point2(114.4, 0),
        Point2(128.8, 0),
        Point2(143.2, 0),
        Point2(157.6, 0),
      ]),
    );

    editor
      ..press(const Point2(107.2, 0))
      ..move(const Point2(-7, -10))
      ..release(const Point2(-7, -10));

    final arrow = editor.document.arrows[0]!;
    const needed = 57.6 + 2 * bareAtomHalfSize + 2 * ArrowTextLayout.overhang;
    expectPage(modelToPage(arrow.tail), const Point2(21.6 - needed / 2, 0));
    expectPage(modelToPage(arrow.head), const Point2(21.6 + needed / 2, 0));
  });

  test('a minus dropped before a reagent is its sign and stands before it, '
      'the two centred on the arrow as one', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));

    editor.placeMinus(const Point2(6, -6));

    final signId = editor.document.texts.keys.single;
    final sign = editor.document.texts[signId]!;
    expect(isReagentSign(editor.document, sign), isTrue);
    expect(editor.isSign(signId), isTrue);
    expect(sign.plusBefore, const ItemRef.atom(0));
    expect(sign.plusAfter, isNull);
    final (signLeft, signRight) = LabelMetrics(widthOf).textBox(signId, sign);
    final left = atomAt(editor, 0).x - bareAtomHalfSize;
    expect(signRight.x + ReagentLayout.signGap, closeTo(left, 1e-6));
    // Level with the ethane, the taller sign keeping both clear of the
    // arrow.
    expect(editor.pageAnchorOf(signId).y, closeTo(atomAt(editor, 0).y, 1e-6));
    expect(
      signRight.y,
      closeTo(-ArrowLayout.headHalfWidth - ArrowTextLayout.gap, 1e-6),
    );
    final right = atomAt(editor, 1).x + bareAtomHalfSize;
    expect((signLeft.x + right) / 2, closeTo(21.6, 1e-6));
    editor.undo();
    expect(editor.document.texts, isEmpty);
    expectPage(atomAt(editor, 0), const Point2(21.6 - 7.2, -aboveArrow));
  });

  test('a plus is a sign too, before a text on the arrow, and highlights '
      'what it stands before', () {
    final editor = editorWithArrow();
    final water = editor.setText(null, const Point2(21.6, -8), const [
      TextRun('H'),
      TextRun('2', script: TextScript.subscript),
      TextRun('O'),
    ])!;

    editor.placePlus(const Point2(8, -8));

    final signId = editor.document.texts.keys.where((id) => id != water).single;
    final sign = editor.document.texts[signId]!;
    expect(sign.plusBefore, ItemRef.text(water));
    expect(sign.plusAfter, isNull);
    expect(isReactionPlus(sign), isTrue);
    expect(isReagentSign(editor.document, sign), isTrue);
    expect(
      editor.pageAnchorOf(signId).x,
      lessThan(editor.pageAnchorOf(water).x),
    );
    expect(
      editor.pageAnchorOf(signId).y,
      closeTo(editor.pageAnchorOf(water).y, 1e-6),
    );

    editor.hover(editor.pageAnchorOf(signId));
    final withSign = editor.drawing.whereType<TextHighlightOp>().length;
    editor.hover(editor.pageAnchorOf(water));
    expect(withSign, editor.drawing.whereType<TextHighlightOp>().length + 1);
  });

  test('a plus dragged before a reagent becomes its sign and stands level '
      'with it', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));
    editor.placePlus(const Point2(21.6, 45));
    final signId = editor.document.texts.keys.single;
    expect(
      isReagentSign(editor.document, editor.document.texts[signId]!),
      isFalse,
    );

    final from = editor.pageAnchorOf(signId);
    editor
      ..press(from)
      ..move(const Point2(6, -6))
      ..release(const Point2(6, -6));

    final sign = editor.document.texts[signId]!;
    expect(isReagentSign(editor.document, sign), isTrue);
    expect(sign.plusBefore, const ItemRef.atom(0));
    expect(editor.pageAnchorOf(signId).y, closeTo(atomAt(editor, 0).y, 1e-6));
    final (_, signRight) = LabelMetrics(widthOf).textBox(signId, sign);
    expect(
      signRight.x + ReagentLayout.signGap,
      closeTo(atomAt(editor, 0).x - bareAtomHalfSize, 1e-6),
    );
  });

  test('a plus placed beside an empty arrow is written on it alone, '
      'centred above it, and moves with it', () {
    final editor = editorWithArrow()..placePlus(const Point2(10, -6));

    final signId = editor.document.texts.keys.single;
    final sign = editor.document.texts[signId]!;
    expect(sign.onArrow, 0);
    expect(sign.plusAfter, isNull);
    expect(sign.plusBefore, isNull);
    expect(isReactionPlus(sign), isFalse);
    expect(isLoneArrowSign(sign), isTrue);
    expect(editor.isSign(signId), isTrue);
    final (_, signBottom) = LabelMetrics(widthOf).textBox(signId, sign);
    expect(editor.pageAnchorOf(signId).x, closeTo(21.6, 1e-6));
    expect(
      signBottom.y,
      closeTo(-ArrowLayout.headHalfWidth - ArrowTextLayout.gap, 1e-6),
    );

    editor
      ..press(const Point2(30, 0))
      ..move(const Point2(30, 50))
      ..release(const Point2(30, 50));
    expect(editor.document.texts[signId]!.onArrow, 0);
    expect(editor.pageAnchorOf(signId).x, closeTo(21.6, 1e-6));
    expect(editor.pageAnchorOf(signId).y, greaterThan(20));
  });

  test('a text typed after a plus alone on an arrow takes it as its sign',
      () {
    final editor = editorWithArrow()..placePlus(const Point2(21.6, -6));
    final signId = editor.document.texts.keys.single;
    final plusAt = editor.pageAnchorOf(signId);

    final water = editor.setText(null, plusAt + const Point2(14, 0), const [
      TextRun('H'),
      TextRun('2', script: TextScript.subscript),
      TextRun('O'),
    ])!;

    final sign = editor.document.texts[signId]!;
    expect(editor.document.texts[water]!.onArrow, 0);
    expect(sign.onArrow, isNull);
    expect(sign.plusBefore, ItemRef.text(water));
    expect(isReagentSign(editor.document, sign), isTrue);
    expect(
      editor.pageAnchorOf(signId).y,
      closeTo(editor.pageAnchorOf(water).y, 1e-6),
    );
    expect(
      editor.pageAnchorOf(signId).x,
      lessThan(editor.pageAnchorOf(water).x),
    );
    editor.undo();
    expect(editor.document.texts[signId]!.onArrow, 0);
  });

  test('a structure dropped after a minus alone on an arrow takes it as its '
      'sign', () {
    final editor = editorWithArrow()..placeMinus(const Point2(21.6, -6));
    final signId = editor.document.texts.keys.single;
    expect(editor.document.texts[signId]!.onArrow, 0);
    final minusAt = editor.pageAnchorOf(signId);

    dragEthane(editor, minusAt + const Point2(18, 0));

    final sign = editor.document.texts[signId]!;
    expect(editor.document.arrows[0]!.reagents, anyOf({0}, {1}));
    expect(sign.onArrow, isNull);
    expect(sign.plusBefore, const ItemRef.atom(0));
    expect(editor.pageAnchorOf(signId).y, closeTo(atomAt(editor, 0).y, 1e-6));
  });

  test('a sign alone on an arrow is deleted with it', () {
    final editor = editorWithArrow()..placePlus(const Point2(21.6, -6));

    editor.deleteArrow(0);

    expect(editor.document.texts, isEmpty);
  });

  test('a minus away from any reagent stays free and joins nothing', () {
    final editor = editorWithArrow()..placeMinus(const Point2(60, 0));

    final sign = editor.document.texts.values.single;
    expect(sign.plusAfter, isNull);
    expect(sign.plusBefore, isNull);
    expectPage(editor.pageAnchorOf(0), const Point2(60, 0));
  });

  test('dragged away, a reagent is free again, and with Shift it stays '
      'where it is dropped', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));
    editor.placeMinus(const Point2(6, -6));

    final bond = (atomAt(editor, 0) + atomAt(editor, 1)) * 0.5;
    editor
      ..press(bond)
      ..move(const Point2(100, 60))
      ..release(const Point2(100, 60));
    expect(editor.document.arrows[0]!.reagents, isEmpty);
    expect(editor.document.texts.values.single.plusBefore, isNull);

    editor.snaps = false;
    final moved = (atomAt(editor, 0) + atomAt(editor, 1)) * 0.5;
    editor
      ..press(moved)
      ..move(const Point2(24, -10))
      ..release(const Point2(24, -10));
    expect(editor.document.arrows[0]!.reagents, isEmpty);
    expectPage(atomAt(editor, 0), const Point2(24 - 7.2, -10));
  });

  test('a reagent follows its arrow and keeps its side', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));

    editor
      ..press(const Point2(10, 0))
      ..move(const Point2(10, 50))
      ..release(const Point2(10, 50));
    expectPage(atomAt(editor, 0), const Point2(21.6 - 7.2, 50 - aboveArrow));

    editor
      ..press(const Point2(10, 50))
      ..move(const Point2(10, -80))
      ..release(const Point2(10, -80));
    expectPage(atomAt(editor, 0), const Point2(21.6 - 7.2, -80 - aboveArrow));
  });

  test('deleting the arrow deletes its reagents and their signs', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));
    editor.placeMinus(const Point2(6, -6));

    editor
      ..hover(const Point2(10, 0))
      ..deleteHovered();

    expect(editor.document.isEmpty, isTrue);
    editor.undo();
    expect(editor.document.arrows[0]!.reagents, isNotEmpty);
    expect(editor.document.texts, hasLength(1));
  });

  test('deleting an atom keeps the reagent on the arrow, deleting all of '
      'it deletes the sign', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));
    editor.placeMinus(const Point2(6, -6));

    editor
      ..hover(atomAt(editor, 0))
      ..deleteHovered();
    expect(editor.document.arrows[0]!.reagents, {1});
    expect(
      editor.document.texts.values.single.plusBefore,
      const ItemRef.atom(1),
    );

    editor
      ..hover(atomAt(editor, 1))
      ..deleteHovered();
    expect(editor.document.arrows[0]!.reagents, isEmpty);
    expect(editor.document.texts, isEmpty);
  });

  test('a reagent is no item for arrows and pluses to join', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));

    editor.placePlus(const Point2(40, -6));

    final plus = editor.document.texts.values.single;
    expect(plus.plusAfter, isNull);
    expect(plus.plusBefore, isNull);
    expect(editor.document.arrows[0]!.from, isNull);
    expect(editor.document.arrows[0]!.to, isNull);
  });

  test('hovering a reagent highlights its arrow', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));

    editor.hover(atomAt(editor, 0));

    expect(editor.drawing.whereType<BondHighlightOp>(), hasLength(1));
  });

  test('hovering a reagent\'s bond highlights its arrow too', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));
    final bond = editor.document.molecule.bonds.keys.single;

    expect(
      editor.highlighting(bondId: bond).whereType<BondHighlightOp>(),
      hasLength(2),
    );
    expect(
      editor.highlighting(chargeAtomId: 0).whereType<BondHighlightOp>(),
      hasLength(1),
    );
    expect(
      editor.highlighting(ring: const [0, 1]).whereType<BondHighlightOp>(),
      hasLength(1),
    );
  });

  test('copied with its arrow, a reagent stays on it; without it, it is '
      'free', () {
    final editor = editorWithArrow();
    dragEthane(editor, const Point2(24, -10));

    editor.selectAll();
    final all = editor.selectedPart!;
    expect(all.arrows[0]!.reagents, isNotEmpty);

    editor
      ..clearSelection()
      ..press(const Point2(-10, -30))
      ..move(const Point2(60, -3))
      ..release(const Point2(60, -3));
    expect(editor.selectedPart!.arrows, isEmpty);
    expect(editor.selectedPart!.molecule.atoms, hasLength(2));

    editor.paste(all, at: const Point2(200, 200));
    final pasted = editor.document.arrows[editor.selectedArrowIds.single]!;
    expect(pasted.reagents, hasLength(1));
    expect(editor.selectedAtomIds, contains(pasted.reagents.single));
  });
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/attached_texts.dart';
import 'package:chemkova/src/editor/brackets.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/reaction_plus.dart';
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

/// Ethane at the top left and another from (80, 0), their boxes
/// [bareAtomHalfSize] around their atoms.
final twoEthanes = chain(
  const [Point2(80, 0), Point2(94.4, 0)],
  onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
);

/// Ethanes from (0, 0) and (60, 0).
final twoEthanesCloser = chain(
  const [Point2(60, 0), Point2(74.4, 0)],
  onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
);

Editor editorWith(Molecule molecule) =>
    Editor()..load(Document(molecule: molecule));

int plusIn(Editor editor) => editor.document.texts.entries
    .singleWhere((entry) => isReactionPlus(entry.value))
    .key;

void main() {
  test('a plus between two structures joins them, halfway and level', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));

    final id = plusIn(editor);
    final plus = editor.document.texts[id]!;
    expect(editor.isSign(id), isTrue);
    expect(plus.plusAfter, const ItemRef.atom(0));
    expect(plus.plusBefore, const ItemRef.atom(2));
    expectPage(editor.pageAnchorOf(id), const Point2((14.4 + 80) / 2, 0));
    editor.undo();
    expect(editor.document.texts, isEmpty);
  });

  test('a plus follows the structures it joins', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));
    final id = plusIn(editor);

    editor
      ..press(const Point2(87.2, 0))
      ..move(const Point2(107.2, 0))
      ..release(const Point2(107.2, 0));

    final left = editor.molecule.atoms.values
        .map((atom) => modelToPage(atom.position).x)
        .where((x) => x > 50)
        .reduce((a, b) => a < b ? a : b);
    expect(left, greaterThan(80));
    expectPage(editor.pageAnchorOf(id), Point2((14.4 + left) / 2, 0));
  });

  test('a structure moved snaps level with what a plus joins it to', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));
    final id = plusIn(editor);

    editor
      ..press(const Point2(87.2, 0))
      ..move(const Point2(107.2, 5))
      ..release(const Point2(107.2, 5));

    expect(modelToPage(editor.molecule.atoms[2]!.position).y, closeTo(0, 1e-9));
    expect(editor.pageAnchorOf(id).y, closeTo(0, 1e-9));
  });

  test('a text moved snaps level with what a plus joins it to', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final textId = editor.setText(null, const Point2(60, 0), const [
      TextRun('CH'),
      TextRun('4', script: TextScript.subscript),
    ])!;
    editor.placePlus(const Point2(35, 3));

    editor
      ..press(const Point2(60, 0))
      ..move(const Point2(80, 4))
      ..release(const Point2(80, 4));

    expect(editor.pageAnchorOf(textId).y, closeTo(0, 1e-9));
    expect(editor.pageAnchorOf(textId).x, closeTo(80, 1e-9));
  });

  test('with Shift, a structure a plus joins lands where dropped', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));
    editor.snaps = false;

    editor
      ..press(const Point2(87.2, 0))
      ..move(const Point2(107.2, 5))
      ..release(const Point2(107.2, 5));

    expect(modelToPage(editor.molecule.atoms[2]!.position).y, closeTo(5, 1e-9));
  });

  test('dragging a plus moves what it joins; held first, the plus '
      'alone', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));
    final id = plusIn(editor);
    final plus = editor.pageAnchorOf(id);
    final before = editor.molecule;

    editor
      ..clearSelection()
      ..press(plus)
      ..move(plus + const Point2(0, 60))
      ..release(plus + const Point2(0, 60));
    for (final atomId in before.atoms.keys) {
      expectPage(
        modelToPage(editor.molecule.atoms[atomId]!.position),
        modelToPage(before.atoms[atomId]!.position) + const Point2(0, 60),
      );
    }
    expect(editor.document.texts[id]!.plusAfter, isNotNull);
    expect(editor.document.texts[id]!.plusBefore, isNotNull);

    final moved = editor.molecule;
    final at = editor.pageAnchorOf(id);
    editor
      ..press(at)
      ..liftPress()
      ..move(at + const Point2(0, 80))
      ..release(at + const Point2(0, 80));
    expect(editor.molecule, same(moved));
    expect(editor.document.texts[id]!.plusAfter, isNull);
  });

  test('with Shift, dragging a plus still moves what it joins, '
      'landing where dropped', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));
    final id = plusIn(editor);
    final plus = editor.pageAnchorOf(id);
    final before = editor.molecule;

    editor
      ..clearSelection()
      ..extendsSelection = true
      ..snaps = false
      ..press(plus)
      ..move(plus + const Point2(7, 61))
      ..release(plus + const Point2(7, 61));
    for (final atomId in before.atoms.keys) {
      expectPage(
        modelToPage(editor.molecule.atoms[atomId]!.position),
        modelToPage(before.atoms[atomId]!.position) + const Point2(7, 61),
      );
    }
    expect(editor.document.texts[id]!.plusAfter, isNotNull);
    expect(editor.document.texts[id]!.plusBefore, isNotNull);
  });

  test('a plus beside CH₄ stands level with its letters, not its 4', () {
    final (methane, _) = chain(const [
      Point2(0, 0),
      Point2(14.4, 0),
    ]).addAtom(Atom(carbon, position: pageToModel(const Point2(60, 0))));
    final editor = editorWith(methane)..placePlus(const Point2(37, 3));
    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusBefore, isNotNull);

    expect(editor.pageAnchorOf(id).y, closeTo(0, 1e-9));
  });

  test('a plus at mid-height beside a tall ring stands level with its '
      'middle, and by a corner further up', () {
    var molecule = Molecule();
    final corners = <int>[];
    const points = [
      Point2(62.5, 57.2),
      Point2(50, 64.4),
      Point2(37.5, 57.2),
      Point2(37.5, 42.8),
      Point2(50, 35.6),
      Point2(62.5, 42.8),
    ];
    for (final point in points) {
      final int id;
      (molecule, id) = molecule.addAtom(
        Atom(carbon, position: pageToModel(point)),
      );
      corners.add(id);
    }
    for (var i = 0; i < corners.length; i++) {
      (molecule, _) = molecule.addBond(
        Bond(corners[i], corners[(i + 1) % corners.length]),
      );
    }
    final editor = editorWith(molecule)..placePlus(const Point2(90, 52));
    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusAfter, isNotNull);
    // The ring's middle, though no atom is at its height.
    expect(editor.pageAnchorOf(id).y, closeTo(50, 1e-6));

    editor.undo();
    editor.placePlus(const Point2(90, 41));
    // Out of the level band through the middle: by the corner atom.
    expect(editor.pageAnchorOf(plusIn(editor)).y, closeTo(42.8, 1e-6));
  });

  test('a plus beside a bracketed structure stands clear of its '
      'bracket', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]))
      ..selectAll()
      ..addBrackets()
      ..clearSelection();
    final frame = bracketFrame(
      editor.document,
      editor.document.brackets.keys.single,
      editor.metrics,
    )!;
    final textId = editor.setText(null, const Point2(80, 0), const [
      TextRun('B'),
    ])!;
    editor.placePlus(Point2(frame.bottomRight.x + 20, 2));
    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusAfter, isNotNull);
    expect(editor.document.texts[id]!.plusBefore, ItemRef.text(textId));

    final (plusTopLeft, plusBottomRight) = editor.metrics.textBox(
      id,
      editor.document.texts[id]!,
    );
    final (bTopLeft, _) = editor.metrics.textBox(
      textId,
      editor.document.texts[textId]!,
    );
    expect(plusTopLeft.x, greaterThan(frame.bottomRight.x));
    // Halfway between the bracket and the text.
    expect(
      plusTopLeft.x - frame.bottomRight.x,
      closeTo(bTopLeft.x - plusBottomRight.x, 1e-6),
    );
  });

  test('a plus beside one structure keeps a gap after it', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]))
      ..placePlus(const Point2(30, 3));
    final id = plusIn(editor);
    final (topLeft, bottomRight) = textBounds(
      renderText(id, editor.document.texts[id]!),
      editor.spanWidth,
    );

    expect(editor.document.texts[id]!.plusBefore, isNull);
    expectPage(
      editor.pageAnchorOf(id),
      Point2(
        14.4 +
            bareAtomHalfSize +
            ReactionPlusLayout.gap +
            (bottomRight.x - topLeft.x) / 2,
        0,
      ),
    );
  });

  test('deleting one structure leaves the plus beside the other', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));
    final id = plusIn(editor);

    editor.deleteBond(1);

    final plus = editor.document.texts[id]!;
    expect(plus.plusAfter, const ItemRef.atom(0));
    expect(plus.plusBefore, isNull);
    expect(editor.pageAnchorOf(id).x, lessThan((14.4 + 80) / 2));
  });

  test('a plus copied with both structures joins the copies', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));
    editor.selectAll();
    final part = editor.selectedPart!;
    final plus = part.texts.values.single;

    expect(plus.plusAfter, const ItemRef.atom(0));
    expect(plus.plusBefore, const ItemRef.atom(2));
  });

  test('a plus between a structure and a text joins both', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final textId = editor.setText(null, const Point2(60, 0), const [
      TextRun('e'),
      TextRun('−', script: TextScript.superscript),
    ])!;
    final text = editor.document.texts[textId]!;
    final (textLeft, _) = textBounds(
      renderText(textId, text),
      editor.spanWidth,
    );

    editor.placePlus(const Point2(35, 3));

    expect(
      editor.document.texts[plusIn(editor)]!.plusBefore,
      ItemRef.text(textId),
    );
    expectPage(
      editor.pageAnchorOf(plusIn(editor)),
      Point2((14.4 + bareAtomHalfSize + textLeft.x) / 2, 0),
    );
  });

  test('a structure dragged up to a plus snaps level and joins it', () {
    final editor = editorWith(
      chain(
        const [Point2(80, 60), Point2(94.4, 60)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    )..placePlus(const Point2(30, 3));
    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusBefore, isNull);

    editor
      ..press(const Point2(87.2, 60))
      ..move(const Point2(67.2, 4))
      ..release(const Point2(67.2, 4));

    // By the atom it was placed beside, which it stood by alone.
    expect(editor.document.texts[id]!.plusAfter, const ItemRef.atom(1));
    expect(editor.document.texts[id]!.plusBefore, const ItemRef.atom(2));
    final landed = modelToPage(editor.molecule.atoms[2]!.position);
    expect(landed.y, closeTo(0, 1e-9));
    // Halfway between the boxes; the bare sizes cancel.
    expectPage(editor.pageAnchorOf(id), Point2((14.4 + landed.x) / 2, 0));
  });

  test('a text dragged up to a plus snaps level and joins it', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final textId = editor.setText(null, const Point2(60, 50), const [
      TextRun('CH'),
      TextRun('4', script: TextScript.subscript),
    ])!;
    editor.placePlus(const Point2(30, 3));
    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusBefore, isNull);

    editor
      ..press(const Point2(60, 50))
      ..move(const Point2(60, 4))
      ..release(const Point2(60, 4));

    expect(editor.document.texts[id]!.plusBefore, ItemRef.text(textId));
    expectPage(editor.pageAnchorOf(textId), const Point2(60, 0));
  });

  test('with Shift, a structure dragged up to a plus joins nothing', () {
    final editor = editorWith(
      chain(
        const [Point2(80, 60), Point2(94.4, 60)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    )..placePlus(const Point2(30, 3));
    editor.snaps = false;

    editor
      ..press(const Point2(87.2, 60))
      ..move(const Point2(67.2, 4))
      ..release(const Point2(67.2, 4));

    expect(editor.document.texts[plusIn(editor)]!.plusBefore, isNull);
    expect(modelToPage(editor.molecule.atoms[2]!.position).y, closeTo(4, 1e-9));
  });

  test('a plus away from things, or placed with Shift, stays free', () {
    final editor = editorWith(twoEthanes)..placePlus(const Point2(7, 60));
    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusAfter, isNull);
    expectPage(editor.pageAnchorOf(id), const Point2(7, 60));

    final shifted = editorWith(twoEthanes)
      ..snaps = false
      ..placePlus(const Point2(50, 3));
    expectPage(shifted.pageAnchorOf(plusIn(shifted)), const Point2(50, 3));
    expect(shifted.document.texts.values.single.plusAfter, isNull);
  });

  test('+ places a plus over empty canvas, not over an atom', () {
    final editor = editorWith(twoEthanes)..hover(const Point2(0, 0));
    expect(editor.placePlusAtPointer(), isFalse);

    editor.hover(const Point2(50, 3));
    expect(editor.placePlusAtPointer(), isTrue);
    expect(editor.document.texts, hasLength(1));
  });

  test('only a lone + on the line is a plus', () {
    final editor = editorWith(twoEthanes);
    final withWater = editor.setText(null, const Point2(50, 40), const [
      TextRun('+ H'),
      TextRun('2', script: TextScript.subscript),
      TextRun('O'),
    ])!;
    final charge = editor.setText(null, const Point2(50, 60), const [
      TextRun('+', script: TextScript.superscript),
    ])!;

    expect(editor.isSign(withWater), isFalse);
    expect(editor.isSign(charge), isFalse);
  });

  test('a plus between structures above each other joins them, halfway', () {
    final editor = editorWith(
      chain(
        const [Point2(0, 80), Point2(14.4, 80)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    )..placePlus(const Point2(7, 40));

    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusAfter, const ItemRef.atom(0));
    expect(editor.document.texts[id]!.plusBefore, const ItemRef.atom(2));
    expectPage(editor.pageAnchorOf(id), const Point2(7.2, 40));
  });

  test('a plus placed by eye between a slanting pair joins them, on the '
      'line between them', () {
    final editor = editorWith(
      chain(
        const [Point2(60, 40), Point2(74.4, 40)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    )..placePlus(const Point2(37, 22));

    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusAfter, const ItemRef.atom(0));
    expect(editor.document.texts[id]!.plusBefore, const ItemRef.atom(2));
    final at = editor.pageAnchorOf(id) - const Point2(7.2, 0);
    expect(at.x * 40 - at.y * 60, closeTo(0, 1e-6));
  });

  test('a plus below one structure stands straight under the atom nearest '
      'it', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]))
      ..placePlus(const Point2(11, 25));

    final id = plusIn(editor);
    expect(editor.document.texts[id]!.captionOf, isNull);
    expect(editor.document.texts[id]!.plusAfter, const ItemRef.atom(1));
    expect(editor.document.texts[id]!.plusBefore, isNull);
    expectPage(
      editor.pageAnchorOf(id),
      const Point2(
        14.4,
        bareAtomHalfSize + ReactionPlusLayout.gap + AcsStyle.fontSize / 2,
      ),
    );
  });

  test('a plus slanting from one structure stands at 45° from the atom '
      'nearest it, and keeps its side when the structure moves', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]))
      ..placePlus(const Point2(35, 25));
    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusAfter, const ItemRef.atom(1));
    final away = editor.pageAnchorOf(id) - const Point2(14.4, 0);
    expect(away.x, closeTo(away.y, 1e-9));
    expect(away.x, greaterThan(0));

    editor
      ..clearSelection()
      ..press(const Point2(7.2, 0))
      ..move(const Point2(7.2, 60))
      ..release(const Point2(7.2, 60));

    final moved = editor.pageAnchorOf(id) - const Point2(14.4, 60);
    expect(moved.x, closeTo(away.x, 1e-9));
    expect(moved.y, closeTo(away.y, 1e-9));
  });

  test('a plus beside one structure stands at the angle it is put, away '
      'from the steps of 45°', () {
    // 30° below level from the atom, 30 points away.
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]))
      ..placePlus(const Point2(14.4 + 25.980762, 15));
    final id = plusIn(editor);

    expect(editor.document.texts[id]!.plusAfter, const ItemRef.atom(1));
    final away = editor.pageAnchorOf(id) - const Point2(14.4, 0);
    expect(away.y / away.x, closeTo(0.57735, 1e-4));
  });

  test('a plus carried along by its structure joins a text it comes up '
      'to', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final textId = editor.setText(null, const Point2(150, 100), const [
      TextRun('CH'),
      TextRun('4', script: TextScript.subscript),
    ])!;
    editor.placePlus(const Point2(30, 3));
    final id = plusIn(editor);
    expect(editor.document.texts[id]!.plusBefore, isNull);

    editor
      ..clearSelection()
      ..press(const Point2(7.2, 0))
      ..move(const Point2(107.2, 100))
      ..release(const Point2(107.2, 100));

    expect(editor.document.texts[id]!.plusAfter, const ItemRef.atom(1));
    expect(editor.document.texts[id]!.plusBefore, ItemRef.text(textId));
  });

  test('an atom placed with a click beside a plus joins it', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]))
      ..placePlus(const Point2(30, 3));
    final id = plusIn(editor);

    editor
      ..clearSelection()
      ..press(const Point2(60, 0))
      ..release(const Point2(60, 0));

    expect(editor.molecule.atoms, hasLength(3));
    expect(editor.document.texts[id]!.plusBefore, const ItemRef.atom(2));
  });

  group('an arrow down from a plus', () {
    /// [twoEthanes] joined by a plus, a third ethane below from
    /// ([productX], 80), and an arrow from the plus down to it, laid out.
    Editor scheme(double productX) {
      final molecule = chain([
        Point2(productX, 80),
        Point2(productX + 14.4, 80),
      ], onto: twoEthanes);
      final (withPlus, plus) = Document(molecule: molecule).addText(
        TextItem(
          plusRuns,
          position: pageToModel(const Point2(47.2, 0)),
          plusAfter: const ItemRef.atom(0),
          plusBefore: const ItemRef.atom(2),
        ),
      );
      final (document, _) = withPlus.addArrow(
        Arrow(
          pageToModel(const Point2(47.2, 10)),
          pageToModel(Point2(productX + 7.2, 70)),
        ).joiningItems([ItemRef.text(plus)], [const ItemRef.atom(4)]),
      );
      final editor = Editor()..load(document);
      return editor..load(laidOutAttachedTexts(document, editor.metrics));
    }

    /// How far the plus stands beside straight above the product's middle.
    double offset(Editor editor) =>
        (editor.pageAnchorOf(plusIn(editor)).x - 44.4).abs();

    test('dragging a structure the plus joins snaps the arrow upright', () {
      final editor = scheme(37.2);
      expect(offset(editor), closeTo(2.8, 1e-6));

      editor
        ..press(const Point2(7.2, 0))
        ..move(const Point2(2.7, 0))
        ..release(const Point2(2.7, 0));

      expect(offset(editor), closeTo(0, 1e-6));
      expect(editor.pageAnchorOf(plusIn(editor)).y, closeTo(0, 1e-6));
      final arrow = editor.document.arrows.values.single;
      expect(
        modelToPage(arrow.head).x,
        closeTo(modelToPage(arrow.tail).x, 1e-6),
      );
    });

    test('dragging the plus takes what it joins but leaves the arrow\'s '
        'product, stretching and turning the arrow', () {
      final editor = scheme(37.2);
      final id = plusIn(editor);
      final plus = editor.pageAnchorOf(id);
      final before = editor.molecule;
      final arrowBefore = editor.document.arrows.values.single;
      final length = modelToPage(
        arrowBefore.tail,
      ).distanceTo(modelToPage(arrowBefore.head));

      editor
        ..clearSelection()
        ..snaps = false
        ..press(plus)
        ..move(plus + const Point2(60, -40))
        ..release(plus + const Point2(60, -40));

      for (final atomId in [0, 1, 2, 3]) {
        expectPage(
          modelToPage(editor.molecule.atoms[atomId]!.position),
          modelToPage(before.atoms[atomId]!.position) + const Point2(60, -40),
        );
      }
      for (final atomId in [4, 5]) {
        expectPage(
          modelToPage(editor.molecule.atoms[atomId]!.position),
          modelToPage(before.atoms[atomId]!.position),
        );
      }
      expectPage(editor.pageAnchorOf(id), plus + const Point2(60, -40));
      final arrow = editor.document.arrows.values.single;
      expect(arrow.from, ItemRef.text(id));
      expect(arrow.to, const ItemRef.atom(4));
      final tail = modelToPage(arrow.tail);
      final head = modelToPage(arrow.head);
      expect(tail.distanceTo(head), greaterThan(length + 20));
      // It slants from the plus, now up and to the right, down to the
      // product.
      expect(tail.x - head.x, greaterThan(30));
    });

    test('dragged further, it lands where it is dropped', () {
      final editor = scheme(37.2);

      editor
        ..press(const Point2(7.2, 0))
        ..move(const Point2(-20, 0))
        ..release(const Point2(-20, 0));

      expect(offset(editor), greaterThan(10));
    });
  });

  group('spacing to the reaction\'s gap', () {
    double plusHalfWidth(Editor editor, int id) {
      final (topLeft, bottomRight) = editor.metrics.textBox(
        id,
        editor.document.texts[id]!,
      );
      return (bottomRight.x - topLeft.x) / 2;
    }

    test('a plus beside one structure stands as far from it as the '
        'reaction\'s plus between two', () {
      final editor = editorWith(
        chain(
          const [Point2(60, 0), Point2(74.4, 0)],
          onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
        ),
      )..placePlus(const Point2(37, 3));
      final between = plusIn(editor);
      final half = plusHalfWidth(editor, between);
      final gap =
          (60 - bareAtomHalfSize - (14.4 + bareAtomHalfSize)) / 2 - half;

      editor.placePlus(const Point2(95, 3));
      final beside = editor.document.texts.keys.singleWhere(
        (id) => id != between,
      );

      expect(
        editor.document.texts[beside]!.plusAfter,
        const ItemRef.atom(3),
      );
      expectPage(
        editor.pageAnchorOf(beside),
        Point2(74.4 + bareAtomHalfSize + gap + half, 0),
      );
    });

    test('a structure dragged up to a plus\'s free side snaps to the gap '
        'on its other side', () {
      final editor = editorWith(
        chain(
          const [Point2(80, 60), Point2(94.4, 60)],
          onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
        ),
      )..placePlus(const Point2(30, 3));
      final id = plusIn(editor);
      final half = plusHalfWidth(editor, id);
      final atom =
          14.4 + 2 * bareAtomHalfSize + 2 * (ReactionPlusLayout.gap + half);

      editor
        ..clearSelection()
        ..press(const Point2(87.2, 60))
        ..move(Point2(atom + 7.2 + 3, 2))
        ..release(Point2(atom + 7.2 + 3, 2));

      expect(editor.document.texts[id]!.plusBefore, const ItemRef.atom(2));
      expectPage(
        modelToPage(editor.molecule.atoms[2]!.position),
        Point2(atom, 0),
      );
    });

    test('a selection dropped into a reaction takes its gap at its own '
        'pluses', () {
      // A + B +, and C + D spaced wider below.
      final editor = editorWith(
        chain(
          const [Point2(80, 100), Point2(94.4, 100)],
          onto: chain(
            const [Point2(0, 100), Point2(14.4, 100)],
            onto: twoEthanesCloser,
          ),
        ),
      )..placePlus(const Point2(37, 3));
      editor
        ..placePlus(const Point2(95, 3))
        ..placePlus(const Point2(47, 103));
      final below = editor.document.texts.keys.last;
      expect(editor.document.texts[below]!.plusAfter, const ItemRef.atom(4));
      expectPage(
        editor.pageAnchorOf(editor.document.texts.keys.elementAt(1)),
        const Point2(97.2, 0),
      );

      editor
        ..select(atoms: {4, 5, 6, 7}, texts: {below})
        ..press(const Point2(7.2, 100))
        ..move(const Point2(129.2, 2))
        ..release(const Point2(129.2, 2));

      expectPage(
        modelToPage(editor.molecule.atoms[4]!.position),
        const Point2(120, 0),
      );
      expectPage(
        modelToPage(editor.molecule.atoms[6]!.position),
        const Point2(180, 0),
      );
    });

    test('a structure moved along a plus it joins snaps to the reaction\'s '
        'gap', () {
      final editor = editorWith(twoEthanes)..placePlus(const Point2(50, 3));
      final id = plusIn(editor);
      final half = plusHalfWidth(editor, id);
      final atom =
          14.4 + 2 * bareAtomHalfSize + 2 * (ReactionPlusLayout.gap + half);

      editor
        ..clearSelection()
        ..press(const Point2(87.2, 0))
        ..move(Point2(atom + 7.2 + 3, 2))
        ..release(Point2(atom + 7.2 + 3, 2));

      expectPage(
        modelToPage(editor.molecule.atoms[2]!.position),
        Point2(atom, 0),
      );
      expectPage(
        editor.pageAnchorOf(id),
        Point2(14.4 + bareAtomHalfSize + ReactionPlusLayout.gap + half, 0),
      );
    });
  });

  group('charges', () {
    /// Na⁺ at the origin, its charge placed automatically.
    final sodiumIon = Molecule()
        .addAtom(
          Atom(
            ChemicalElement.parse('Na'),
            position: pageToModel(const Point2(0, 0)),
            charge: 1,
          ),
        )
        .$1;

    test('a structure\'s box takes in its charge, its middle leaves it '
        'out', () {
      final editor = editorWith(sodiumIon);
      final (labelTopLeft, labelBottomRight) = labelBounds(
        atomLabel(editor.molecule, 0)!,
        editor.spanWidth,
      );

      final box = structureBox(editor.molecule, {0}, editor.metrics);
      final plain = structureBox(
        editor.molecule,
        {0},
        editor.metrics,
        withCharges: false,
      );

      expect(box.bottomRight.x, greaterThan(labelBottomRight.x));
      expect(box.topLeft.y, lessThan(labelTopLeft.y));
      expect(plain.bottomRight.x, closeTo(labelBottomRight.x, 1e-9));
      expect(plain.topLeft.y, closeTo(labelTopLeft.y, 1e-9));
    });

    test('a plus after Na⁺ stands halfway from its charge, level with its '
        'label', () {
      final editor = editorWith(sodiumIon);
      final e = editor.setText(null, const Point2(60, 0), const [
        TextRun('e'),
        TextRun('−', script: TextScript.superscript),
      ])!;

      editor.placePlus(const Point2(32, 1));

      final box = structureBox(editor.molecule, {0}, editor.metrics);
      final (eLeft, _) = editor.metrics.textBox(e, editor.document.texts[e]!);
      expectPage(
        editor.pageAnchorOf(plusIn(editor)),
        Point2((box.bottomRight.x + eLeft.x) / 2, 0),
      );
    });

    test('Distribute counts a joined arrow and a plus as blocks in the '
        'row', () {
      final sodium = ChemicalElement.parse('Na');
      var molecule = Molecule();
      (molecule, _) = molecule.addAtom(
        Atom(sodium, position: pageToModel(const Point2(0, 0))),
      );
      (molecule, _) = molecule.addAtom(
        Atom(sodium, position: pageToModel(const Point2(70, 0)), charge: 1),
      );
      final editor = editorWith(molecule);
      final e = editor.setText(null, const Point2(150, 0), const [
        TextRun('e'),
        TextRun('−', script: TextScript.superscript),
      ])!;
      final arrow = editor.addArrow(
        ArrowKind.reaction,
        at: const Point2(35, 0),
      );
      editor.placePlus(const Point2(110, 1));
      final plus = plusIn(editor);
      expect(editor.document.arrows[arrow]!.to, const ItemRef.atom(1));
      expect(editor.document.texts[plus]!.plusBefore, ItemRef.text(e));
      editor.selectAll();
      expect(editor.distributeSelection(horizontally: true), isTrue);

      // The arrow takes what's left once every gap is the reaction's.
      final na = structureBox(editor.molecule, {0}, editor.metrics);
      final ion = structureBox(editor.molecule, {1}, editor.metrics);
      final (plusLeft, plusRight) = editor.metrics.textBox(
        plus,
        editor.document.texts[plus]!,
      );
      final (eLeft, _) = editor.metrics.textBox(e, editor.document.texts[e]!);
      final (arrowLeft, arrowRight) = arrowBounds(
        editor.document.arrows[arrow]!,
      );
      final gap = plusLeft.x - ion.bottomRight.x;
      expect(eLeft.x - plusRight.x, closeTo(gap, 1e-9));
      expect(
        arrowLeft.x - na.bottomRight.x,
        closeTo(ion.topLeft.x - arrowRight.x, 1e-9),
      );
      expect(modelToPage(editor.molecule.atoms[0]!.position).x, 0);
      expect(editor.pageAnchorOf(e).x, closeTo(150, 1e-9));

      // Distributing again changes nothing.
      final ionAt = editor.molecule.atoms[1]!.position;
      editor.distributeSelection(horizontally: true);
      expect(editor.molecule.atoms[1]!.position.x, closeTo(ionAt.x, 1e-6));
    });

    test('circling charges lays the drawing out again', () {
      final editor = editorWith(sodiumIon)
        ..setText(null, const Point2(60, 0), const [TextRun('e')])
        ..placePlus(const Point2(32, 1));
      final id = plusIn(editor);
      final plain = editor.pageAnchorOf(id).x;

      editor.circledCharges = true;

      expect(editor.pageAnchorOf(id).x, greaterThan(plain));
    });
  });
}

void expectPage(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

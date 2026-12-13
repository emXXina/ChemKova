// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/attached_texts.dart';
import 'package:chemkova/src/editor/brackets.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

/// Ethane at the top left, its box [bareAtomHalfSize] around its atoms,
/// or with its first atom at [at], added to [onto].
Molecule ethane({Point2 at = const Point2(0, 0), Molecule? onto}) {
  var molecule = onto ?? Molecule();
  final ids = <int>[];
  for (final x in [0.0, 14.4]) {
    final int id;
    (molecule, id) = molecule.addAtom(
      Atom(carbon, position: pageToModel(at + Point2(x, 0))),
    );
    ids.add(id);
  }
  (molecule, _) = molecule.addBond(Bond(ids[0], ids[1]));
  return molecule;
}

const across = BracketLayout.gap + BracketLayout.depth;
const left = -bareAtomHalfSize - across;
const right = 14.4 + bareAtomHalfSize + across;
const top = -bareAtomHalfSize - BracketLayout.overhang;
const bottom = bareAtomHalfSize + BracketLayout.overhang;

Editor bracketedEthane() {
  final editor = Editor()..load(Document(molecule: ethane()));
  editor
    ..selectAll()
    ..addBrackets();
  return editor;
}

void expectPage(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

void drag(Editor editor, Point2 from, Point2 to) {
  editor
    ..press(from)
    ..move(to)
    ..release(to);
}

Box frameOf(Editor editor) => bracketFrame(
  editor.document,
  editor.document.brackets.keys.single,
  editor.metrics,
)!;

void main() {
  group('adding', () {
    test('Add Brackets puts square brackets around the selection', () {
      final editor = bracketedEthane();

      final bracket = editor.document.brackets.values.single;
      expect(bracket.kind, BracketKind.square);
      expect(bracket.wholeStructures, isTrue);
      expectPage(frameOf(editor).topLeft, const Point2(left, top));
      expectPage(frameOf(editor).bottomRight, const Point2(right, bottom));
      expect(editor.selectedAtomIds, {0, 1});
      editor.undo();
      expect(editor.document.brackets, isEmpty);
    });

    test('Add Brackets again turns them round, then curly, then square', () {
      final editor = bracketedEthane();
      final id = editor.document.brackets.keys.single;

      for (final kind in [
        BracketKind.round,
        BracketKind.curly,
        BracketKind.square,
      ]) {
        expect(editor.addBrackets(), isTrue);
        expect(editor.document.brackets.keys, [id]);
        expect(editor.document.brackets[id]!.kind, kind);
      }
      editor.undo();
      expect(editor.document.brackets[id]!.kind, BracketKind.curly);
    });

    test('braces point at the middle of the letters, where arrows run, not '
        'at the middle of the box with a charge above (issue 8)', () {
      final (molecule, _) = ethane().addAtom(
        Atom(
          ChemicalElement.parse('N'),
          position: pageToModel(const Point2(40, 0)),
          charge: 1,
        ),
      );
      final editor = Editor()..load(Document(molecule: molecule));
      editor
        ..selectAll()
        ..addBrackets()
        ..addBrackets()
        ..addBrackets();
      final id = editor.document.brackets.keys.single;
      expect(editor.document.brackets[id]!.kind, BracketKind.curly);

      final frame = frameOf(editor);
      final point = bracePoint(editor.document, id, editor.metrics)!;
      expect(point, closeTo(0, 1e-9));
      expect(
        (frame.topLeft.y + frame.bottomRight.y) / 2,
        lessThan(point - 0.5),
      );
      final lines = renderBrackets(editor.document, editor.metrics);
      final outermost = [
        for (final line in lines) ...[line.from, line.to],
      ].reduce((a, b) => a.x < b.x ? a : b);
      expect(outermost.x, closeTo(frame.topLeft.x, 1e-9));
      expect(outermost.y, closeTo(point, 1e-9));
    });

    test('around more or less than a pair encloses, it adds another', () {
      final editor = bracketedEthane()..clearSelection();
      drag(editor, const Point2(-10, -20), const Point2(8, 10));

      editor.addBrackets();

      expect(editor.document.brackets, hasLength(2));
    });

    test('there is nothing to bracket without a selection', () {
      final editor = Editor()..load(Document(molecule: ethane()));
      expect(editor.canAddBrackets, isFalse);
      expect(editor.addBrackets(), isFalse);
    });

    test('around part of a structure, only those atoms are enclosed', () {
      final editor = Editor()..load(Document(molecule: ethane()));
      drag(editor, const Point2(-10, -10), const Point2(8, 10));
      expect(editor.selectedAtomIds, {0});

      editor.addBrackets();

      expect(editor.document.brackets.values.single.wholeStructures, isFalse);
      expectPage(
        frameOf(editor).bottomRight,
        const Point2(bareAtomHalfSize + across, bottom),
      );
    });

    test('the selection with its brackets has their box', () {
      final editor = bracketedEthane();
      final bounds = editor.selectionBounds!;
      expect(bounds.topLeft.x, lessThan(left));
      expect(bounds.bottomRight.y, greaterThan(bottom));
    });
  });

  group('drawing', () {
    test('square brackets are two lines of three, in every export', () {
      final editor = bracketedEthane();
      final lines = editor.exportDrawing.whereType<LineOp>().where(
        (line) =>
            line.from.x < -bareAtomHalfSize ||
            line.from.x > 14.4 + bareAtomHalfSize,
      );
      expect(lines, hasLength(6));
      expect(
        lines.map((line) => line.from.y),
        everyElement(inInclusiveRange(top, bottom)),
      );
    });

    for (final kind in BracketKind.values) {
      test('$kind brackets stay within their frame and reach its ends', () {
        const frame = (topLeft: Point2(0, 0), bottomRight: Point2(50, 30));
        final points = [
          for (final line in bracketOps(kind, frame)) ...[line.from, line.to],
        ];
        for (final point in points) {
          expect(point.x, inInclusiveRange(-1e-9, 50 + 1e-9));
          expect(point.y, inInclusiveRange(-1e-9, 30 + 1e-9));
          final fromSide = point.x < 25 ? point.x : 50 - point.x;
          expect(fromSide, lessThanOrEqualTo(BracketLayout.depth + 1e-9));
        }
        expect(points.any((point) => point.x.abs() < 1e-9), isTrue);
        expect(points.any((point) => point.y.abs() < 1e-9), isTrue);
        expect(points.any((point) => (point.y - 30).abs() < 1e-9), isTrue);
      });
    }

    test('hovering one highlights it', () {
      final editor = bracketedEthane()..clearSelection();
      editor.hover(const Point2(left, 0));
      expect(editor.isOverMovable, isTrue);
      expect(editor.drawing.whereType<BondHighlightOp>(), isNotEmpty);
    });
  });

  group('following what it encloses', () {
    test('it moves with its structure', () {
      final editor = bracketedEthane();
      editor.nudgeSelection(const Point2(10, 20));
      expectPage(frameOf(editor).topLeft, const Point2(left + 10, top + 20));
    });

    test('atoms drawn onto a whole structure are enclosed too', () {
      final editor = bracketedEthane()..clearSelection();
      editor
        ..press(const Point2(14.4, 0))
        ..release(const Point2(14.4, 0));
      expect(editor.molecule.atoms, hasLength(3));
      expect(frameOf(editor).bottomRight.x, greaterThan(right));
    });

    test('it goes when what it encloses is deleted, with its texts', () {
      final editor = bracketedEthane();
      editor.setText(null, const Point2(right + 6, bottom), const [
        TextRun('n'),
      ]);
      editor
        ..selectAll()
        ..deleteSelection();
      expect(editor.document.brackets, isEmpty);
      expect(editor.document.texts, isEmpty);
    });
  });

  group('editing', () {
    test('a click on it opens its popup and changes nothing', () {
      final editor = bracketedEthane()..clearSelection();
      final before = editor.document;
      editor.press(const Point2(left, 0));
      expect(editor.pressedBracketId, editor.document.brackets.keys.single);
      editor.release(const Point2(left, 0));
      expect(identical(editor.document, before), isTrue);
    });

    test('a click with Shift draws no bond from it', () {
      final editor = bracketedEthane()..clearSelection();
      editor.extendsSelection = true;
      drag(editor, const Point2(left, 0), const Point2(left - 20, 0));
      expect(editor.molecule.atoms, hasLength(2));
    });

    test('dragging it moves what it encloses', () {
      final editor = bracketedEthane()..clearSelection();
      drag(editor, const Point2(left, 0), const Point2(left + 40, 30));
      expectPage(editor.pagePositionOf(0), const Point2(40, 30));
      expectPage(frameOf(editor).topLeft, const Point2(left + 40, top + 30));
    });

    test('its shape changes, and the trash can leaves what it encloses', () {
      final editor = bracketedEthane();
      final id = editor.document.brackets.keys.single;
      editor.setBracketKind(id, BracketKind.round);
      expect(editor.document.brackets[id]!.kind, BracketKind.round);
      editor.deleteBracket(id);
      expect(editor.document.brackets, isEmpty);
      expect(editor.molecule.atoms, hasLength(2));
      editor.undo();
      expect(editor.document.brackets[id]!.kind, BracketKind.round);
    });

    test('Delete over it deletes it', () {
      final editor = bracketedEthane()..clearSelection();
      editor.hover(const Point2(left, 0));
      expect(editor.deleteHovered(), isTrue);
      expect(editor.document.brackets, isEmpty);
      expect(editor.molecule.atoms, hasLength(2));
    });
  });

  group('texts at its corners', () {
    (Point2, Point2) boundsOf(Editor editor, int id) =>
        textBounds(
          renderText(id, editor.document.texts[id]!),
          editor.spanWidth,
        );

    test('one typed near its bottom right corner stands there', () {
      final editor = bracketedEthane()..clearSelection();
      final id = editor.setText(null, const Point2(right + 8, bottom + 4), [
        const TextRun('n'),
      ])!;

      expect(
        editor.document.texts[id]!.onBracket,
        editor.document.brackets.keys.single,
      );
      final (topLeft, bottomRight) = boundsOf(editor, id);
      expect(topLeft.x, closeTo(right + BracketLayout.textGap, 1e-9));
      expect((topLeft.y + bottomRight.y) / 2, closeTo(bottom, 1e-9));
    });

    test('one near its top right corner stands there, and follows it', () {
      final editor = bracketedEthane();
      final id = editor.setText(null, const Point2(right + 6, top - 3), [
        const TextRun('2+'),
      ])!;
      final (topLeft, bottomRight) = boundsOf(editor, id);
      expect((topLeft.y + bottomRight.y) / 2, closeTo(top, 1e-9));

      editor.nudgeSelection(const Point2(0, 15));

      final (_, moved) = boundsOf(editor, id);
      expect(moved.y, closeTo(bottomRight.y + 15, 1e-9));
    });

    test('with Shift, or far from it, a text stays free', () {
      final editor = bracketedEthane()..snaps = false;
      final shifted = editor.setText(null, const Point2(right + 6, bottom), [
        const TextRun('n'),
      ])!;
      editor.snaps = true;
      final far = editor.setText(null, const Point2(right + 60, bottom), [
        const TextRun('n'),
      ])!;
      expect(editor.document.texts[shifted]!.onBracket, isNull);
      expect(editor.document.texts[far]!.onBracket, isNull);
    });

    test('Transition state puts ‡ at the top corner, and takes it away', () {
      final editor = bracketedEthane();
      final bracketId = editor.document.brackets.keys.single;
      expect(editor.isTransitionState(bracketId), isFalse);

      editor.toggleTransitionState(bracketId);

      expect(editor.isTransitionState(bracketId), isTrue);
      final (id, text) = editor.document.texts.entries
          .map((entry) => (entry.key, entry.value))
          .single;
      expect(text.text, transitionStateMark);
      expect(text.onBracket, bracketId);
      final (topLeft, bottomRight) = boundsOf(editor, id);
      expect(topLeft.x, closeTo(right + BracketLayout.textGap, 1e-9));
      expect((topLeft.y + bottomRight.y) / 2, closeTo(top, 1e-9));

      editor.toggleTransitionState(bracketId);
      expect(editor.document.texts, isEmpty);
      editor.undo();
      expect(editor.isTransitionState(bracketId), isTrue);
      editor.undo();
      expect(editor.document.texts, isEmpty);
    });

    test('a ‡ typed at its corner marks a transition state too', () {
      final editor = bracketedEthane();
      editor.setText(null, const Point2(right + 6, top - 3), [
        const TextRun(transitionStateMark),
      ]);
      final bracketId = editor.document.brackets.keys.single;
      expect(editor.isTransitionState(bracketId), isTrue);
      editor.toggleTransitionState(bracketId);
      expect(editor.document.texts, isEmpty);
    });

    test('texts at one corner stand in a row, in the order dropped', () {
      final editor = bracketedEthane();
      final bracketId = editor.document.brackets.keys.single;
      editor.toggleTransitionState(bracketId);
      final dagger = editor.document.texts.keys.single;
      final (_, daggerEnd) = boundsOf(editor, dagger);

      final charge = editor.setText(
        null,
        Point2(daggerEnd.x + 6, top - 4),
        const [TextRun('−')],
      )!;

      expect(editor.document.texts[charge]!.onBracket, bracketId);
      final (daggerStart, _) = boundsOf(editor, dagger);
      expect(daggerStart.x, closeTo(right + BracketLayout.textGap, 1e-9));
      final (topLeft, bottomRight) = boundsOf(editor, charge);
      expect(topLeft.x, closeTo(daggerEnd.x + BracketLayout.textGap, 1e-9));
      expect((topLeft.y + bottomRight.y) / 2, closeTo(top, 1e-9));
    });

    test('+ and − step the charge at the top corner, after a ‡', () {
      final editor = bracketedEthane();
      final bracketId = editor.document.brackets.keys.single;
      editor.toggleTransitionState(bracketId);
      final dagger = editor.document.texts.keys.single;

      editor.changeBracketCharge(bracketId, -1);

      final charge = editor.document.texts.keys.firstWhere(
        (id) => id != dagger,
      );
      expect(editor.document.texts[charge]!.text, '−');
      expect(editor.document.texts[charge]!.onBracket, bracketId);
      final (_, daggerEnd) = boundsOf(editor, dagger);
      final (topLeft, bottomRight) = boundsOf(editor, charge);
      expect(topLeft.x, closeTo(daggerEnd.x + BracketLayout.textGap, 1e-9));
      expect((topLeft.y + bottomRight.y) / 2, closeTo(top, 1e-9));

      editor.changeBracketCharge(bracketId, -1);
      expect(editor.document.texts[charge]!.text, '2−');
      editor.changeBracketCharge(bracketId, 1);
      expect(editor.document.texts[charge]!.text, '−');
      editor.changeBracketCharge(bracketId, 1);
      expect(editor.document.texts.keys, [dagger]);
      editor.changeBracketCharge(bracketId, 1);
      expect(
        editor.document.texts.values.map((text) => text.text),
        containsAll(['‡', '+']),
      );
      editor.undo();
      expect(editor.document.texts.keys, [dagger]);
      expect(editor.isTransitionState(bracketId), isTrue);
    });

    test('the keys change the charge of the bracket under the pointer', () {
      final editor = bracketedEthane()..clearSelection();
      editor.hover(const Point2(right, 0));

      expect(editor.changeHoveredCharge(1), isTrue);
      expect(editor.changeHoveredCharge(1), isTrue);

      expect(editor.document.texts.values.single.text, '2+');
    });

    test('a sign at a corner is drawn as a charge, circled by the setting', () {
      final editor = bracketedEthane();
      final id = editor.setText(null, const Point2(right + 6, top - 3), [
        const TextRun('−'),
      ])!;
      final text = editor.document.texts[id]!;
      expect(bracketChargeOf(text), -1);

      final plain = textOps(renderText(id, text), editor.spanWidth);
      expect(plain.whereType<LabelOp>(), isEmpty);
      expect(plain.whereType<LineOp>(), hasLength(1));

      final circled = textOps(
        renderText(id, text, circledCharges: true),
        editor.spanWidth,
      );
      expect(circled.whereType<CircleOp>(), hasLength(1));
      final (topLeft, bottomRight) = boundsOf(editor, id);
      final centre = circled.whereType<CircleOp>().single.centre;
      expect(centre.x, closeTo((topLeft.x + bottomRight.x) / 2, 1e-9));

      final twice = textOps(
        renderText(id, text.withRuns(const [TextRun('2+')])),
        editor.spanWidth,
      );
      expect(twice.whereType<LabelOp>().single.spans.single.text, '2');
      expect(twice.whereType<LineOp>(), hasLength(2));

      // Away from brackets it's a reaction minus, a character.
      final free = textOps(
        renderText(id, text.atBracket(null)),
        editor.spanWidth,
      );
      expect(free.single, isA<LabelOp>());
    });

    test('a text it encloses stands for itself, not at a corner', () {
      final editor = Editor();
      final id = editor.setText(null, const Point2(50, 50), [
        const TextRun('Na+'),
      ])!;
      editor
        ..selectAll()
        ..addBrackets();
      expect(editor.document.texts[id]!.onBracket, isNull);
      expect(editor.document.brackets.values.single.texts, {id});
    });
  });

  test('copies and pastes with all it encloses and its texts', () {
    final editor = bracketedEthane();
    editor.setText(null, const Point2(right + 6, bottom), const [
      TextRun('n'),
    ]);
    editor.selectAll();

    final part = editor.selectedPart!;
    expect(part.brackets, hasLength(1));
    editor.paste(part, at: const Point2(300, 100));

    expect(editor.document.brackets, hasLength(2));
    final pasted = editor.document.brackets.keys.last;
    expect(
      editor.document.texts.values.where((text) => text.onBracket == pasted),
      hasLength(1),
    );
  });

  test('copying part of what it encloses leaves it out', () {
    final editor = bracketedEthane()..clearSelection();
    drag(editor, const Point2(-10, -20), const Point2(8, 10));
    expect(editor.selectedAtomIds, {0});
    expect(editor.selectedPart!.brackets, isEmpty);
  });

  group('highlighting', () {
    test('hovering it or opening its popup highlights what it encloses', () {
      final editor = bracketedEthane()..clearSelection();
      final id = editor.document.brackets.keys.single;
      expect(editor.drawing.whereType<AtomHighlightOp>(), isEmpty);

      editor.hover(const Point2(left, 0));
      final hovered = editor.drawing;
      final popup = editor.highlighting(bracketId: id);

      for (final ops in [hovered, popup]) {
        expect(ops.whereType<AtomHighlightOp>(), hasLength(2));
        // Its own six lines and ethane's bond.
        expect(ops.whereType<BondHighlightOp>(), hasLength(7));
      }
    });
  });

  group('aligning', () {
    /// Bracketed ethane at the top left and a free one at (100, 60).
    Editor withFreeEthane() {
      final editor = bracketedEthane();
      editor.load(
        Document(
          molecule: ethane(
            at: const Point2(100, 60),
            onto: editor.document.molecule,
          ),
          brackets: editor.document.brackets,
        ),
      );
      return editor;
    }

    test('beyond brackets, what they enclose is one item, by their box', () {
      final editor = withFreeEthane()..selectAll();

      expect(editor.alignSelection(ItemAlignment.left), isTrue);

      expectPage(editor.pagePositionOf(0), const Point2(0, 0));
      expectPage(
        editor.pagePositionOf(2),
        const Point2(left + bareAtomHalfSize, 60),
      );
    });

    test('part of what they enclose takes the rest along', () {
      final editor = withFreeEthane()..clearSelection();
      editor.extendsSelection = true;
      for (final point in const [Point2(0, 0), Point2(100, 60)]) {
        editor
          ..press(point)
          ..release(point);
      }
      expect(editor.selectedAtomIds, {0, 2});

      editor.alignSelection(ItemAlignment.top);

      expectPage(editor.pagePositionOf(0), const Point2(0, 0));
      expectPage(editor.pagePositionOf(1), const Point2(14.4, 0));
      expectPage(
        editor.pagePositionOf(2),
        const Point2(100, top + bareAtomHalfSize),
      );
    });

    test('within one pair of brackets, what is inside lines up', () {
      final editor = Editor()
        ..load(
          Document(
            molecule: ethane(at: const Point2(0, 40), onto: ethane()),
          ),
        );
      editor
        ..selectAll()
        ..addBrackets();

      expect(editor.alignSelection(ItemAlignment.middle), isTrue);

      expect(editor.pagePositionOf(0).y, closeTo(20, 1e-9));
      expect(editor.pagePositionOf(2).y, closeTo(20, 1e-9));
      expect(editor.document.brackets, hasLength(1));
    });

    test('Middle levels forms side by side within brackets, so the arrows '
        'joining them come out level (issue 8)', () {
      // An ethane, an arrow to a brace around two forms at different
      // heights and a resonance arrow between them.
      final molecule = ethane(
        at: const Point2(200, -20),
        onto: ethane(at: const Point2(100, 10), onto: ethane()),
      );
      final editor = Editor()
        ..load(
          Document(
            molecule: molecule,
            arrows: {
              0: Arrow(
                pageToModel(const Point2(30, 0)),
                pageToModel(const Point2(80, 10)),
                fromItems: const [ItemRef.atom(0)],
                toItems: const [ItemRef.atom(2)],
              ),
              1: Arrow(
                pageToModel(const Point2(130, 10)),
                pageToModel(const Point2(190, -20)),
                kind: ArrowKind.resonance,
                fromItems: const [ItemRef.atom(2)],
                toItems: const [ItemRef.atom(4)],
              ),
            },
          ),
        );
      editor.clearSelection();
      drag(editor, const Point2(90, -40), const Point2(230, 30));
      expect(editor.selectedAtomIds, {2, 3, 4, 5});
      editor
        ..addBrackets()
        ..selectAll();

      expect(editor.alignSelection(ItemAlignment.middle), isTrue);

      final row = editor.pagePositionOf(0).y;
      for (final id in [1, 2, 3, 4, 5]) {
        expect(editor.pagePositionOf(id).y, closeTo(row, 1e-9));
      }
      for (final arrow in editor.document.arrows.values) {
        expect(modelToPage(arrow.tail).y, closeTo(row, 1e-6));
        expect(modelToPage(arrow.head).y, closeTo(row, 1e-6));
      }
      expect(editor.document.brackets, hasLength(1));
    });

    test('Middle keeps forms one above the other within brackets as one '
        'item, so they are not put onto each other', () {
      final editor = Editor()
        ..load(
          Document(
            molecule: ethane(
              at: const Point2(100, 60),
              onto: ethane(at: const Point2(0, 40), onto: ethane()),
            ),
          ),
        );
      editor.clearSelection();
      drag(editor, const Point2(-10, -10), const Point2(30, 50));
      expect(editor.selectedAtomIds, {0, 1, 2, 3});
      editor
        ..addBrackets()
        ..selectAll()
        ..alignSelection(ItemAlignment.middle);

      expect(
        editor.pagePositionOf(2).y - editor.pagePositionOf(0).y,
        closeTo(40, 1e-9),
      );
    });

    test('texts at brackets are no items of their own', () {
      final editor = withFreeEthane();
      editor.setText(null, const Point2(right + 6, bottom), const [
        TextRun('n'),
      ]);
      editor.selectAll();
      expect(editor.canAlignSelection, isTrue);
      expect(editor.canDistributeSelection, isFalse);
    });
  });

  test('a caption stands below the brackets, not inside them', () {
    final editor = bracketedEthane()..clearSelection();
    final frame = frameOf(editor);
    final id = editor.setText(null, Point2(7.2, frame.bottomRight.y + 10), [
      const TextRun('1'),
    ])!;

    expect(editor.document.texts[id]!.captionOf, isNotNull);
    final (topLeft, _) = editor.metrics.textBox(
      id,
      editor.document.texts[id]!,
    );
    expect(topLeft.y, closeTo(frame.bottomRight.y + CaptionLayout.gap, 1e-6));
  });
}

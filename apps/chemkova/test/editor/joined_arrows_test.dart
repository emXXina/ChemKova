// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/attached_texts.dart';
import 'package:chemkova/src/editor/brackets.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/joined_arrows.dart';
import 'package:chemkova/src/editor/joined_items.dart';
import 'package:chemkova/src/editor/reaction_plus.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova/src/editor/ring_template.dart';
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

/// Ethane from (0, 0) to (14.4, 0) and a second one from (100, 0), their
/// boxes [bareAtomHalfSize] around their atoms.
final twoEthanes = chain(
  const [Point2(100, 0), Point2(114.4, 0)],
  onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
);

/// Where an arrow joining both of [twoEthanes] has its tail and head: a
/// gap from each box.
const joinedTail = Point2(
  14.4 + bareAtomHalfSize + JoinedArrowLayout.gap,
  0,
);
const joinedHead = Point2(
  100 - bareAtomHalfSize - JoinedArrowLayout.gap,
  0,
);

Editor editorWith(Molecule molecule) =>
    Editor()..load(Document(molecule: molecule));

Point2 tailOf(Editor editor, int id) =>
    modelToPage(editor.document.arrows[id]!.tail);

Point2 headOf(Editor editor, int id) =>
    modelToPage(editor.document.arrows[id]!.head);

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

void main() {
  test('an arrow placed between structures joins them, a gap from each', () {
    final editor = editorWith(twoEthanes);

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 3));

    final arrow = editor.document.arrows[id]!;
    expect(arrow.fromAtom, 0);
    expect(arrow.toAtom, 2);
    expectPage(tailOf(editor, id), joinedTail);
    expectPage(headOf(editor, id), joinedHead);
  });

  group('brackets around several structures', () {
    // Three ethanes in a row, the second and third in a brace, as
    // resonance forms are, with an arrow into the brace and one between the
    // forms inside it.
    final molecule = chain(
      const [Point2(200, 0), Point2(214.4, 0)],
      onto: twoEthanes,
    );
    final brace = {0: Bracket(kind: BracketKind.curly, atoms: const {2, 4})};

    // The right edge of the brace around the second and third ethanes.
    const braceRight =
        214.4 + bareAtomHalfSize + BracketLayout.gap + BracketLayout.depth;

    Editor laidOut(Document document) {
      final editor = Editor()..load(document);
      return editor
        ..load(laidOutAttachedTexts(editor.document, editor.metrics));
    }

    Editor loaded() => laidOut(
      Document(
        molecule: molecule,
        arrows: {
          0: Arrow(
            pageToModel(const Point2(30, 0)),
            pageToModel(const Point2(80, 0)),
            fromItems: const [ItemRef.atom(0)],
            toItems: const [ItemRef.atom(2)],
          ),
          1: Arrow(
            pageToModel(const Point2(130, 0)),
            pageToModel(const Point2(180, 0)),
            kind: ArrowKind.resonance,
            fromItems: const [ItemRef.atom(2)],
            toItems: const [ItemRef.atom(4)],
          ),
        },
        brackets: brace,
      ),
    );

    test('keep an arrow from outside a gap from the bracket', () {
      final editor = loaded();

      expectPage(
        headOf(editor, 0),
        const Point2(
          100 -
              bareAtomHalfSize -
              BracketLayout.gap -
              BracketLayout.depth -
              JoinedArrowLayout.gap,
          0,
        ),
      );
      expectPage(tailOf(editor, 0), joinedTail);
    });

    test('keep an arrow joined at one end only a gap from the bracket when '
        'it leaves them', () {
      final editor = laidOut(
        Document(
          molecule: molecule,
          arrows: {
            0: Arrow(
              pageToModel(const Point2(230, 0)),
              pageToModel(const Point2(280, 0)),
              fromItems: const [ItemRef.atom(4)],
            ),
            1: Arrow(
              pageToModel(const Point2(130, 0)),
              pageToModel(const Point2(160, 0)),
              kind: ArrowKind.resonance,
              fromItems: const [ItemRef.atom(2)],
            ),
          },
          brackets: brace,
        ),
      );

      expectPage(
        tailOf(editor, 0),
        const Point2(braceRight + JoinedArrowLayout.gap, 0),
      );
      // Towards the third ethane, inside the brace.
      expectPage(
        tailOf(editor, 1),
        const Point2(114.4 + bareAtomHalfSize + JoinedArrowLayout.gap, 0),
      );
    });

    test('keep a plus beside them a gap from the bracket', () {
      final editor = laidOut(
        Document(
          molecule: molecule,
          texts: {
            0: TextItem(
              plusRuns,
              position: pageToModel(const Point2(240, 0)),
              plusAfter: const ItemRef.atom(4),
            ),
          },
          brackets: brace,
        ),
      );

      final (topLeft, _) = editor.metrics.textBox(
        0,
        editor.document.texts[0]!,
      );
      expect(topLeft.x, closeTo(braceRight + ReactionPlusLayout.gap, 1e-9));
    });

    test('put a plus after them halfway between the bracket and the next '
        'item', () {
      final editor = laidOut(
        Document(
          molecule: chain(
            const [Point2(300, 0), Point2(314.4, 0)],
            onto: molecule,
          ),
          texts: {
            0: TextItem(
              plusRuns,
              position: pageToModel(const Point2(250, 0)),
              plusAfter: const ItemRef.atom(4),
              plusBefore: const ItemRef.atom(6),
            ),
          },
          brackets: brace,
        ),
      );

      final (topLeft, bottomRight) = editor.metrics.textBox(
        0,
        editor.document.texts[0]!,
      );
      expect(
        topLeft.x - braceRight,
        closeTo(300 - bareAtomHalfSize - bottomRight.x, 1e-9),
      );
    });

    test('leave an arrow between structures inside them a gap from each', () {
      final editor = loaded();

      expectPage(
        tailOf(editor, 1),
        const Point2(114.4 + bareAtomHalfSize + JoinedArrowLayout.gap, 0),
      );
      expectPage(
        headOf(editor, 1),
        const Point2(200 - bareAtomHalfSize - JoinedArrowLayout.gap, 0),
      );
    });
  });

  group('an arrow end joining several items as one', () {
    // Two ethanes above each other, and a third to the right, level with
    // their middle.
    final molecule = chain(
      const [Point2(100, 20), Point2(114.4, 20)],
      onto: chain(
        const [Point2(0, 40), Point2(14.4, 40)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    );
    final arrow = Arrow(
      pageToModel(const Point2(30, 0)),
      pageToModel(const Point2(80, 0)),
      fromItems: const [ItemRef.atom(0), ItemRef.atom(2)],
      toItems: const [ItemRef.atom(4)],
    );

    test('runs from the middle of the box around them all', () {
      final editor = Editor()
        ..load(Document(molecule: molecule, arrows: {0: arrow}));

      editor.load(laidOutAttachedTexts(editor.document, editor.metrics));

      expectPage(tailOf(editor, 0), Point2(joinedTail.x, 20));
      expectPage(headOf(editor, 0), Point2(joinedHead.x, 20));
    });

    test('one of them dragged snaps so the arrow stays level', () {
      final editor = Editor()
        ..load(Document(molecule: molecule, arrows: {0: arrow}));
      editor.load(laidOutAttachedTexts(editor.document, editor.metrics));
      editor.clearSelection();

      // The lower ethane makes the bottom of the box around both, so the
      // middle follows it halfway.
      drag(editor, const Point2(7.2, 40), const Point2(7.2, 46));

      expect(
        modelToPage(editor.molecule.atoms[2]!.position).y,
        closeTo(40, 1e-6),
      );
      expectPage(tailOf(editor, 0), Point2(joinedTail.x, 20));
      expectPage(headOf(editor, 0), Point2(joinedHead.x, 20));
    });

    test('the + beside an end\'s handle joins one more item', () {
      final one = Arrow(
        pageToModel(const Point2(30, 0)),
        pageToModel(const Point2(80, 0)),
        fromItems: const [ItemRef.atom(0)],
        toItems: const [ItemRef.atom(4)],
      );
      final editor = Editor()
        ..load(Document(molecule: molecule, arrows: {0: one}));
      editor.load(laidOutAttachedTexts(editor.document, editor.metrics));
      final tail = tailOf(editor, 0);
      final pluses = editor
          .highlighting(arrowId: 0, shapesArrow: true)
          .whereType<ArrowJoinHandleOp>()
          .toList();
      expect(pluses, hasLength(2));
      final plus = pluses.reduce(
        (a, b) => a.centre.distanceTo(tail) <= b.centre.distanceTo(tail)
            ? a
            : b,
      );
      expect(editor.arrowJoinHandleAt(0, plus.centre), (
        head: false,
        member: null,
      ));

      editor
        ..startJoiningArrow(0, (head: false, member: null), plus.centre)
        ..joinArrow(const Point2(7.2, 40))
        ..finishJoiningArrow();

      final joined = editor.document.arrows[0]!;
      expect(joined.fromItems, hasLength(2));
      expect(joined.fromItems.first, const ItemRef.atom(0));
      expect(
        sameItem(editor.document, joined.fromItems[1], const ItemRef.atom(2)),
        isTrue,
      );
      expectPage(tailOf(editor, 0), Point2(joinedTail.x, 20));
    });

    test('a member\'s handle swaps its item, or takes it off on empty '
        'canvas', () {
      final four = chain(
        const [Point2(0, 80), Point2(14.4, 80)],
        onto: molecule,
      );
      final editor = Editor()
        ..load(Document(molecule: four, arrows: {0: arrow}));
      editor.load(laidOutAttachedTexts(editor.document, editor.metrics));
      final handles = editor
          .highlighting(arrowId: 0, shapesArrow: true)
          .whereType<ArrowMemberHandleOp>()
          .toList();
      expect(handles, hasLength(2));
      final upper = handles.firstWhere((handle) => handle.centre.y > 30);
      const member = (head: false, member: 1);
      expect(editor.arrowJoinHandleAt(0, upper.centre), member);

      editor
        ..startJoiningArrow(0, member, upper.centre)
        ..joinArrow(const Point2(7.2, 80))
        ..finishJoiningArrow();

      final swapped = editor.document.arrows[0]!.fromItems;
      expect(swapped, hasLength(2));
      expect(swapped.first, const ItemRef.atom(0));
      expect(
        sameItem(editor.document, swapped[1], const ItemRef.atom(6)),
        isTrue,
      );

      editor
        ..startJoiningArrow(0, member, const Point2(7.2, 80))
        ..joinArrow(const Point2(300, 300))
        ..finishJoiningArrow();

      expect(editor.document.arrows[0]!.fromItems, const [ItemRef.atom(0)]);
      // Down at the first ethane alone, on the line slanting to the third.
      expect(tailOf(editor, 0).y, lessThan(10));
    });

    test('keeps the others when one is deleted', () {
      final editor = Editor()
        ..load(Document(molecule: molecule, arrows: {0: arrow}));

      editor
        ..deleteAtom(2)
        ..deleteAtom(3);

      expect(editor.document.arrows[0]!.fromItems, const [ItemRef.atom(0)]);
      // On the line from the first ethane's middle to the third's, which
      // slants now, with the tail down at the first.
      for (final end in [tailOf(editor, 0), headOf(editor, 0)]) {
        expect((end.x - 7.2) * 20 - end.y * 100, closeTo(0, 1e-6));
      }
      expect(tailOf(editor, 0).y, lessThan(10));
      expect(headOf(editor, 0).y, greaterThan(10));
    });

    test('an end dropped beside a selected structure joins everything '
        'selected', () {
      final editor = Editor()..load(Document(molecule: molecule));
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 3));
      expect(editor.document.arrows[id]!.fromItems, hasLength(1));
      final tail = tailOf(editor, id);

      // Pressing the end keeps the selection, so it shows what the end
      // joins.
      editor
        ..select(atoms: {0, 2})
        ..press(tail)
        ..move(const Point2(30, 20))
        ..release(const Point2(30, 20));

      final joined = editor.document.arrows[id]!;
      bool joins(int atomId) => joined.fromItems.any(
        (ref) => sameItem(editor.document, ref, ItemRef.atom(atomId)),
      );
      expect(joined.fromItems, hasLength(2));
      expect(joins(0) && joins(2), isTrue);
      expect(joined.toItems, const [ItemRef.atom(4)]);
      expect(editor.selectedAtomIds, {0, 2});
    });

    test('an arrow placed beside a selected structure joins everything '
        'selected', () {
      final editor = Editor()
        ..load(Document(molecule: molecule))
        ..select(atoms: {0, 2});

      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 23));

      final joined = editor.document.arrows[id]!;
      bool joins(int atomId) => joined.fromItems.any(
        (ref) => sameItem(editor.document, ref, ItemRef.atom(atomId)),
      );
      expect(joined.fromItems, hasLength(2));
      expect(joins(0) && joins(2), isTrue);
      expect(joined.toItems, const [ItemRef.atom(4)]);
      expectPage(tailOf(editor, id), Point2(joinedTail.x, 20));
      expectPage(headOf(editor, id), Point2(joinedHead.x, 20));
    });

    test('structures an electron-pushing arrow joins are items of their '
        'own', () {
      final mechanism = Arrow(
        pageToModel(const Point2(20, 0)),
        pageToModel(const Point2(-5, 40)),
      ).anchoring(ArrowPart.atom(1), ArrowPart.atom(2));
      final editor = Editor()
        ..load(Document(molecule: molecule, arrows: {0: mechanism}));

      expect(
        sameItem(
          editor.document,
          const ItemRef.atom(0),
          const ItemRef.atom(3),
        ),
        isFalse,
      );
    });
  });

  group('Distribute with arrows joining the items of a row', () {
    // Three ethanes in a row, the first arrow short and the second long.
    final molecule = chain(
      const [Point2(300, 0), Point2(314.4, 0)],
      onto: chain(
        const [Point2(60, 0), Point2(74.4, 0)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    );
    Arrow between(int from, int to, double tail, double head) => Arrow(
      pageToModel(Point2(tail, 0)),
      pageToModel(Point2(head, 0)),
      fromItems: [ItemRef.atom(from)],
      toItems: [ItemRef.atom(to)],
    );
    double lengthOf(Editor editor, int id) =>
        headOf(editor, id).x - tailOf(editor, id).x;
    Editor laidOut() {
      // A mechanism arrow on the first ethane follows it, no item of the
      // row.
      final mechanism = Arrow(
        pageToModel(const Point2(14.4, -5)),
        pageToModel(const Point2(0, -5)),
      ).anchoring(ArrowPart.atom(1), ArrowPart.atom(0));
      final editor = Editor()
        ..load(
          Document(
            molecule: molecule,
            arrows: {
              0: between(0, 2, 22, 52),
              1: between(2, 4, 82, 292),
              2: mechanism,
            },
          ),
        );
      editor.load(laidOutAttachedTexts(editor.document, editor.metrics));
      return editor;
    }

    test('makes the arrows equal, every gap the reaction\'s', () {
      final editor = laidOut()..selectAll();

      expect(editor.distributeSelection(horizontally: true), isTrue);

      expect(lengthOf(editor, 0), closeTo(lengthOf(editor, 1), 1e-6));
      expectPage(
        modelToPage(editor.molecule.atoms[0]!.position),
        const Point2(0, 0),
      );
      expectPage(
        modelToPage(editor.molecule.atoms[4]!.position),
        const Point2(300, 0),
      );
      expectPage(tailOf(editor, 0), joinedTail);
      final middle = modelToPage(editor.molecule.atoms[2]!.position);
      expectPage(
        headOf(editor, 0),
        Point2(middle.x - bareAtomHalfSize - JoinedArrowLayout.gap, 0),
      );

      // Distributing again changes nothing.
      editor.distributeSelection(horizontally: true);
      expectPage(modelToPage(editor.molecule.atoms[2]!.position), middle);
    });

    test('an arrow keeps the length its text needs, the other takes the '
        'rest', () {
      final editor = laidOut();
      editor.setText(null, const Point2(37, -14), const [
        TextRun('a rather long reagent'),
      ]);
      expect(editor.document.texts.values.single.onArrow, 0);
      editor.selectAll();

      expect(editor.distributeSelection(horizontally: true), isTrue);

      final needed = arrowNeededLength(editor.document, 0, editor.metrics);
      expect(lengthOf(editor, 0), closeTo(needed, 1e-6));
      expect(lengthOf(editor, 1), lessThan(needed));
      expect(lengthOf(editor, 1), greaterThan(ArrowLayout.minLength));
      expectPage(tailOf(editor, 0), joinedTail);
    });

    test('a substrate and the nucleophile its arrow leaves as one stay '
        'together, and the arrow shares the length', () {
      final nucleophile = chain(
        const [Point2(-40, 0), Point2(-25.6, 0)],
        onto: molecule,
      );
      final editor = Editor()
        ..load(
          Document(
            molecule: nucleophile,
            arrows: {
              0: Arrow(
                pageToModel(const Point2(22, 0)),
                pageToModel(const Point2(52, 0)),
                fromItems: const [ItemRef.atom(0), ItemRef.atom(6)],
                toItems: const [ItemRef.atom(2)],
              ),
              1: between(2, 4, 82, 292),
            },
          ),
        );
      editor.load(laidOutAttachedTexts(editor.document, editor.metrics));
      editor.selectAll();

      expect(editor.distributeSelection(horizontally: true), isTrue);

      expect(lengthOf(editor, 0), closeTo(lengthOf(editor, 1), 1e-6));
      expectPage(
        modelToPage(editor.molecule.atoms[6]!.position),
        const Point2(-40, 0),
      );
      expectPage(
        modelToPage(editor.molecule.atoms[0]!.position),
        const Point2(0, 0),
      );
      expectPage(
        modelToPage(editor.molecule.atoms[4]!.position),
        const Point2(300, 0),
      );
    });
  });

  group('a reagent an electron-pushing arrow joins to a structure', () {
    // Ethane at the left, a reagent ethane above the arrow's middle, and
    // the mechanism arrow from the reagent's left atom to the ethane's
    // right one.
    final molecule = chain(
      const [Point2(50, -30), Point2(64.4, -30)],
      onto: chain(
        const [Point2(100, 0), Point2(114.4, 0)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    );
    final mechanism = Arrow(
      pageToModel(const Point2(50, -25)),
      pageToModel(const Point2(14.4, -5)),
    ).anchoring(ArrowPart.atom(4), ArrowPart.atom(1));

    test('stays on the arrow, which keeps its gap from the structure', () {
      final editor = Editor()
        ..load(
          Document(
            molecule: molecule,
            arrows: {
              0: Arrow(
                pageToModel(joinedTail),
                pageToModel(joinedHead),
                fromItems: const [ItemRef.atom(0)],
                toItems: const [ItemRef.atom(2)],
                reagents: const {4},
              ),
              1: mechanism,
            },
          ),
        );

      final once = laidOutAttachedTexts(editor.document, editor.metrics);
      final twice = laidOutAttachedTexts(once, editor.metrics);

      for (final laidOut in [once, twice]) {
        final arrow = laidOut.arrows[0]!;
        expectPage(modelToPage(arrow.tail), joinedTail);
        expectPage(modelToPage(arrow.head), joinedHead);
        expect(arrow.reagents, {4});
      }
    });

    test('leaves the tail of an arrow with a free head where it is', () {
      final editor = Editor()
        ..load(
          Document(
            molecule: molecule,
            arrows: {
              0: Arrow(
                pageToModel(joinedTail),
                pageToModel(const Point2(80, 0)),
                fromItems: const [ItemRef.atom(0)],
                reagents: const {4},
              ),
              1: mechanism,
            },
          ),
        );

      final laidOut = laidOutAttachedTexts(editor.document, editor.metrics);

      expectPage(modelToPage(laidOut.arrows[0]!.tail), joinedTail);
      expectPage(modelToPage(laidOut.arrows[0]!.head), const Point2(80, 0));
    });
  });

  test('a text typed as an arrow becomes that arrow', () {
    expect(typedArrow(const [TextRun('->')])?.kind, ArrowKind.reaction);
    expect(typedArrow(const [TextRun(' <−')])?.back, isTrue);
    expect(typedArrow(const [TextRun('<->')])?.kind, ArrowKind.resonance);
    expect(typedArrow(const [TextRun('<=>')])?.kind, ArrowKind.equilibrium);
    expect(typedArrow(const [TextRun('=>')])?.kind, ArrowKind.retrosynthesis);
    expect(typedArrow(const [TextRun('<=')])?.back, isTrue);
    expect(typedArrow(const [TextRun('A ->')]), isNull);
  });

  test('-> typed between structures is an arrow joining them', () {
    final editor = editorWith(twoEthanes);

    expect(
      editor.setText(null, const Point2(57, 3), const [TextRun('->')]),
      isNull,
    );

    expect(editor.document.texts, isEmpty);
    final id = editor.document.arrows.keys.single;
    final arrow = editor.document.arrows[id]!;
    expect(arrow.fromAtom, 0);
    expect(arrow.toAtom, 2);
    expectPage(tailOf(editor, id), joinedTail);
    expectPage(headOf(editor, id), joinedHead);
    expect(editor.selectedArrowIds, {id});
  });

  test('<- typed between structures points back at the first', () {
    final editor = editorWith(twoEthanes)
      ..setText(null, const Point2(57, 3), const [TextRun('<-')]);

    final id = editor.document.arrows.keys.single;
    final arrow = editor.document.arrows[id]!;
    expect(arrow.fromAtom, 2);
    expect(arrow.toAtom, 0);
    expectPage(tailOf(editor, id), joinedHead);
    expectPage(headOf(editor, id), joinedTail);
  });

  test('a text retyped as <=> becomes an equilibrium arrow in its place', () {
    final editor = Editor();
    final textId = editor.setText(null, const Point2(50, 0), const [
      TextRun('heat'),
    ])!;

    editor.setText(textId, const Point2(50, 0), const [TextRun('<=>')]);

    expect(editor.document.texts, isEmpty);
    final arrow = editor.document.arrows.values.single;
    expect(arrow.kind, ArrowKind.equilibrium);
    expectPage(
      (modelToPage(arrow.tail) + modelToPage(arrow.head)) * 0.5,
      const Point2(50, 0),
    );
    editor.undo();
    expect(editor.document.texts[textId]!.runs.single.text, 'heat');
    expect(editor.document.arrows, isEmpty);
  });

  test('an arrow keeps its gap from what is drawn near its line, not from '
      'a corner of the box', () {
    // A chain from (0, 0) up to (100, -100), its box reaching x = 105 far
    // above the arrow's line at y = -50, which crosses its last bond.
    final editor = editorWith(
      chain(
        const [Point2(200, -50), Point2(214.4, -50)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0), Point2(100, -100)]),
      ),
    );

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(150, -47));

    final arrow = editor.document.arrows[id]!;
    expect(arrow.fromAtom, 0);
    expect(arrow.toAtom, 3);
    // Where the last bond leaves the band a gap either side of the line.
    const furthest = 14.4 + 85.6 * (64.4 / 100);
    expectPage(
      tailOf(editor, id),
      const Point2(furthest + JoinedArrowLayout.gap, -50),
    );
    expectPage(
      headOf(editor, id),
      const Point2(200 - bareAtomHalfSize - JoinedArrowLayout.gap, -50),
    );
  });

  test('a structure moved joins its arrow level with the other end', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor.clearSelection();

    drag(editor, const Point2(107.2, 0), const Point2(157.2, 5));

    expect(modelToPage(editor.molecule.atoms[2]!.position).y, closeTo(0, 1e-9));
    expectPage(tailOf(editor, id), joinedTail);
    expectPage(
      headOf(editor, id),
      const Point2(150 - bareAtomHalfSize - JoinedArrowLayout.gap, 0),
    );
  });

  test('with Shift, a structure moved lands where dropped', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor
      ..clearSelection()
      ..snaps = false;

    drag(editor, const Point2(107.2, 0), const Point2(157.2, 5));

    expect(modelToPage(editor.molecule.atoms[2]!.position).y, closeTo(5, 1e-9));
    // It still sits between their middles, a little slanted.
    expect(headOf(editor, id).y, greaterThan(tailOf(editor, id).y));
  });

  test('a structure moved far keeps its arrow, which follows it', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor.clearSelection();

    drag(editor, const Point2(107.2, 0), const Point2(107.2, 100));

    expect(editor.document.arrows[id]!.toAtom, 2);
    expect(headOf(editor, id).y, greaterThan(50));
  });

  test('an arrow joining one structure keeps its direction and length', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
    final length = tailOf(editor, id).distanceTo(headOf(editor, id));

    // By the atom nearest it, which it stands by.
    expect(editor.document.arrows[id]!.fromAtom, 1);
    expect(editor.document.arrows[id]!.toAtom, isNull);
    expectPage(tailOf(editor, id), joinedTail);
    expect(headOf(editor, id).x - tailOf(editor, id).x, closeTo(length, 1e-9));

    editor.clearSelection();
    drag(editor, const Point2(7.2, 0), const Point2(7.2, 30));
    expectPage(tailOf(editor, id), Point2(joinedTail.x, 30));
  });

  group('a structure dragged up to a free arrow head', () {
    /// Ethane at the top left with an arrow from it, and a second ethane
    /// from (100, 60), away from the arrow's line.
    (Editor, int) arrowAndEthaneBelow() {
      final editor = editorWith(
        chain(
          const [Point2(100, 60), Point2(114.4, 60)],
          onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
        ),
      );
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
      editor.clearSelection();
      return (editor, id);
    }

    /// Drags the second ethane to 10 pt beyond the arrow's head, 4 pt low.
    void dragAhead(Editor editor, int id) {
      final left = headOf(editor, id).x + 10;
      drag(
        editor,
        const Point2(107.2, 60),
        Point2(107.2 + left + 5 - 100, 4),
      );
    }

    test('snaps onto its line and joins it', () {
      final (editor, id) = arrowAndEthaneBelow();
      expect(editor.document.arrows[id]!.toAtom, isNull);

      dragAhead(editor, id);

      expect(editor.document.arrows[id]!.toAtom, 2);
      expect(
        modelToPage(editor.molecule.atoms[2]!.position).y,
        closeTo(0, 1e-9),
      );
      expect(headOf(editor, id).y, closeTo(0, 1e-9));
    });

    test('with Shift lands where dropped and joins nothing', () {
      final (editor, id) = arrowAndEthaneBelow();
      editor.snaps = false;

      dragAhead(editor, id);

      expect(editor.document.arrows[id]!.toAtom, isNull);
      expect(
        modelToPage(editor.molecule.atoms[2]!.position).y,
        closeTo(4, 1e-9),
      );
    });
  });

  test('a ring dragged up to a free arrow head shows the join before the '
      'drop', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
    editor.clearSelection();
    final ahead = Point2(headOf(editor, id).x + 25, 0);

    editor.dragRing(RingTemplate.benzene, ahead + const Point2(0, 200));
    expect(editor.drawing.whereType<AtomHighlightOp>(), isEmpty);

    editor.dragRing(RingTemplate.benzene, ahead);
    expect(editor.document.arrows[id]!.toAtom, isNull);
    expect(editor.drawing.whereType<AtomHighlightOp>(), hasLength(8));

    editor.dropRing();
    expect(editor.document.arrows[id]!.toAtom, isNotNull);
  });

  test('a structure snaps onto an arrow from the left and one down from it '
      'at once', () {
    final editor = editorWith(
      chain(
        const [Point2(100, 100), Point2(114.4, 100)],
        onto: twoEthanes,
      ),
    );
    final down = editor.addArrow(
      ArrowKind.reaction,
      at: const Point2(107.2, 50),
    );
    editor.snaps = false;
    final fromLeft = editor.addArrow(
      ArrowKind.reaction,
      at: const Point2(50, 0),
    );
    editor
      ..snaps = true
      ..clearSelection();
    expect(editor.document.arrows[down]!.fromAtom, 2);

    drag(editor, const Point2(107.2, 0), const Point2(110.2, 4));

    expectPage(
      modelToPage(editor.molecule.atoms[2]!.position),
      const Point2(100, 0),
    );
    expect(editor.document.arrows[fromLeft]!.toAtom, 2);
    expect(headOf(editor, down).x, closeTo(107.2, 1e-9));
  });

  test('an arrow held and dragged away is free, and with Shift joins '
      'nothing', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor.clearSelection();

    editor
      ..press(const Point2(47.2, 0))
      ..liftPress()
      ..move(const Point2(47.2, 80))
      ..release(const Point2(47.2, 80));
    expect(editor.document.arrows[id]!.fromAtom, isNull);
    expect(editor.document.arrows[id]!.toAtom, isNull);

    editor.snaps = false;
    final free = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    expect(editor.document.arrows[free]!.fromAtom, isNull);
  });

  test('an arrow dragged while it is all that is selected moves alone, as '
      'when held', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor.select(arrows: {id});
    final before = editor.molecule;

    drag(editor, const Point2(47.2, 0), const Point2(47.2, 80));

    expect(editor.document.arrows[id]!.fromAtom, isNull);
    expect(editor.document.arrows[id]!.toAtom, isNull);
    for (final atomId in before.atoms.keys) {
      expectPage(
        modelToPage(editor.molecule.atoms[atomId]!.position),
        modelToPage(before.atoms[atomId]!.position),
      );
    }
  });

  test('an end stretched with Shift joins nothing, and the other end keeps '
      'what it joins', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor
      ..clearSelection()
      ..snaps = false;

    drag(editor, joinedHead, joinedHead + const Point2(0, 40));

    expect(editor.document.arrows[id]!.fromAtom, 0);
    expect(editor.document.arrows[id]!.toAtom, isNull);
  });

  test('dragging a joined arrow moves its whole reaction, still joined', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor.clearSelection();
    final before = editor.molecule;

    drag(editor, const Point2(47.2, 0), const Point2(47.2, 80));

    for (final atomId in before.atoms.keys) {
      expectPage(
        modelToPage(editor.molecule.atoms[atomId]!.position),
        modelToPage(before.atoms[atomId]!.position) + const Point2(0, 80),
      );
    }
    expect(editor.document.arrows[id]!.fromAtom, isNotNull);
    expect(editor.document.arrows[id]!.toAtom, isNotNull);
    expect(editor.selectedAtomIds, isEmpty);
  });

  test('with Shift, dragging a joined arrow still moves its whole '
      'reaction, landing where dropped', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor
      ..clearSelection()
      ..extendsSelection = true
      ..snaps = false;
    final before = editor.molecule;

    drag(editor, const Point2(47.2, 0), const Point2(50.2, 81));

    for (final atomId in before.atoms.keys) {
      expectPage(
        modelToPage(editor.molecule.atoms[atomId]!.position),
        modelToPage(before.atoms[atomId]!.position) + const Point2(3, 81),
      );
    }
    expect(editor.document.arrows[id]!.fromAtom, isNotNull);
    expect(editor.document.arrows[id]!.toAtom, isNotNull);
  });

  test('a horizontal arrow at mid-height beside a tall ring runs level '
      'with its middle', () {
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
    final editor = editorWith(molecule);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(95, 50));
    editor.clearSelection();

    expect(editor.document.arrows[id]!.fromAtom, isNotNull);
    expect(tailOf(editor, id).y, closeTo(50, 1e-6));
    expect(headOf(editor, id).y, closeTo(50, 1e-6));
  });

  test('an arrow placed beside the top atom of an upright structure runs '
      'level with its middle, as it will once its head joins', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(0, 14.4)]));
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(36, 0));
    editor.clearSelection();

    expect(editor.document.arrows[id]!.fromAtom, isNotNull);
    expect(tailOf(editor, id).y, closeTo(7.2, 1e-6));
    expect(headOf(editor, id).y, closeTo(7.2, 1e-6));
  });

  test('curving a joined arrow keeps it joined, each end leaving or '
      'arriving through its structure\'s middle along the curve', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor.clearSelection();
    final handle = editor
        .highlighting(arrowId: id, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first
        .centre;

    editor
      ..startShapingArrow(id, (part: ArrowShapePart.tail, index: 0), handle)
      // Up off the arrow's line, so it leaves its tail turned.
      ..shapeArrow(handle - const Point2(0, 8))
      ..finishShapingArrow();

    final arrow = editor.document.arrows[id]!;
    expect(arrow.isStraight, isFalse);
    expect(arrow.fromAtom, isNotNull);
    expect(arrow.toAtom, isNotNull);
    final path = ArrowPath(arrow);
    final out = path.directionAt(0);
    final into = path.directionAt(path.length);
    final tail = tailOf(editor, id) - const Point2(7.2, 0);
    final head = const Point2(107.2, 0) - headOf(editor, id);
    expect(tail.cross(out), closeTo(0, 1e-6));
    expect(tail.dot(out), greaterThan(0));
    expect(head.cross(into), closeTo(0, 1e-6));
    expect(head.dot(into), greaterThan(0));
    expect(tailOf(editor, id).y, lessThan(-1));
  });

  test('a curved arrow joins what its end points at, not its line', () {
    // From below, round to the left of the second ethane, its head
    // stretched down level with it, arriving heading right, while the line
    // between its ends points up.
    Editor stretched({required bool curved}) {
      const tail = Point2(90, 60);
      const head = Point2(90, -6);
      final editor = Editor()
        ..load(
          Document(
            molecule: twoEthanes,
            arrows: {
              0: Arrow.arc(
                pageToModel(tail),
                pageToModel(head),
                bend: curved ? -math.pi : 0,
              ),
            },
          ),
        );
      drag(editor, head, const Point2(90, 0));
      return editor;
    }

    final curved = stretched(curved: true);
    expect(curved.document.arrows[0]!.toAtom, isNotNull);
    expect(curved.document.arrows[0]!.fromAtom, isNull);
    expect(headOf(curved, 0).y, closeTo(0, 1e-6));
    expect(headOf(curved, 0).x, lessThan(100));

    final straight = stretched(curved: false);
    expect(straight.document.arrows[0]!.toAtom, isNull);
  });

  test('an arc joining two structures stays on its circle as points are '
      'added on it, slid along it and taken off', () {
    final editor = Editor()
      ..load(
        Document(
          molecule: twoEthanes,
          arrows: {
            0: Arrow.arc(
              pageToModel(const Point2(30, 0)),
              pageToModel(const Point2(85, 0)),
              bend: -math.pi / 2,
              fromItems: const [ItemRef.atom(1)],
              toItems: const [ItemRef.atom(2)],
            ),
          },
        ),
      );
    final before = ArrowPath(
      laidOutJoinedArrows(editor.document, editor.metrics).arrows[0]!,
    );
    void expectSameCurve() {
      final arrow = editor.document.arrows[0]!;
      final after = ArrowPath(arrow);
      expect(after.tail.distanceTo(before.tail), lessThan(1e-6));
      expect(after.head.distanceTo(before.head), lessThan(1e-6));
      for (final share in [0.2, 0.5, 0.8]) {
        expect(
          after.at(after.length * share).distanceTo(
            before.at(before.length * share),
          ),
          lessThan(0.05),
        );
      }
    }

    editor.addArrowPoint(0);
    expect(editor.document.arrows[0]!.points, hasLength(1));
    expectSameCurve();
    editor.addArrowPoint(0);
    expect(editor.document.arrows[0]!.points, hasLength(2));
    expectSameCurve();

    final target = before.at(before.length * 0.4) + const Point2(0, 1);
    editor
      ..startShapingArrow(
        0,
        (part: ArrowShapePart.point, index: 0),
        editor.arrowPointAt(0, 0)!,
      )
      ..shapeArrow(target)
      ..finishShapingArrow();
    expect(editor.arrowPointAt(0, 0)!.distanceTo(target), lessThan(1.5));
    expectSameCurve();

    editor
      ..deleteArrowPoint(0, 0)
      ..deleteArrowPoint(0, 0);
    expect(editor.document.arrows[0]!.points, isEmpty);
    expectSameCurve();
  });

  group('a selected arrow joining two structures', () {
    Editor selectedArrow() {
      final editor = editorWith(twoEthanes);
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
      return editor..select(arrows: {id});
    }

    void turnByHandle(Editor editor, double quarterTurns) {
      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      final bounds = editor.selectionBounds!;
      final centre = (bounds.topLeft + bounds.bottomRight) * 0.5;
      final d = handle.centre - centre;
      final angle = quarterTurns * math.pi / 2;
      final to = Point2(
        centre.x + d.x * math.cos(angle) - d.y * math.sin(angle),
        centre.y + d.x * math.sin(angle) + d.y * math.cos(angle),
      );
      drag(editor, handle.centre, to);
    }

    test('half a turn by the rotation handle flips it', () {
      final editor = selectedArrow();
      final id = editor.document.arrows.keys.single;

      turnByHandle(editor, 2);

      final arrow = editor.document.arrows[id]!;
      expect(arrow.fromAtom, 2);
      expect(arrow.toAtom, 0);
      expectPage(tailOf(editor, id), joinedHead);
      expectPage(headOf(editor, id), joinedTail);
    });

    test('less than a quarter turn keeps it', () {
      final editor = selectedArrow();
      final id = editor.document.arrows.keys.single;

      turnByHandle(editor, 0.9);

      expect(editor.document.arrows[id]!.fromAtom, 0);
      expectPage(tailOf(editor, id), joinedTail);
      expectPage(headOf(editor, id), joinedHead);
    });

    test('Mirror flips it', () {
      final editor = selectedArrow();
      final id = editor.document.arrows.keys.single;

      expect(editor.reflectSelection(), isTrue);

      expect(editor.document.arrows[id]!.fromAtom, 2);
      expectPage(tailOf(editor, id), joinedHead);
    });
  });

  test('an arrow with nothing near joins nothing and points right', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(60, 80));

    expect(editor.document.arrows[id]!.fromAtom, isNull);
    expect(editor.document.arrows[id]!.toAtom, isNull);
    expect(tailOf(editor, id).y, closeTo(headOf(editor, id).y, 1e-9));
  });

  test('an arrow placed between structures above each other points down', () {
    final editor = editorWith(
      chain(
        const [Point2(0, 80), Point2(14.4, 80)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    );

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(7, 40));

    expect(editor.document.arrows[id]!.fromAtom, 0);
    expect(editor.document.arrows[id]!.toAtom, 2);
    expectPage(
      tailOf(editor, id),
      const Point2(7.2, bareAtomHalfSize + JoinedArrowLayout.gap),
    );
    expectPage(
      headOf(editor, id),
      const Point2(7.2, 80 - bareAtomHalfSize - JoinedArrowLayout.gap),
    );
  });

  test('the nearest item wins, the arrow turned to point away from it', () {
    final editor = editorWith(
      chain(
        const [Point2(60, 40), Point2(74.4, 40)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    );

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(7, 40));

    expect(editor.document.arrows[id]!.fromAtom, 0);
    expect(editor.document.arrows[id]!.toAtom, isNull);
    expect(tailOf(editor, id).x, closeTo(headOf(editor, id).x, 1e-9));
    expect(headOf(editor, id).y, greaterThan(tailOf(editor, id).y));
  });

  test('deleting a structure leaves its arrow, joining it no more', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor
      ..clearSelection()
      ..hover(const Point2(100, 0))
      ..deleteHovered();
    expect(editor.document.arrows[id]!.toAtom, 3);

    editor
      ..hover(const Point2(114.4, 0))
      ..deleteHovered();
    expect(editor.document.arrows[id]!.toAtom, isNull);
    expect(editor.document.arrows[id]!.fromAtom, 0);
  });

  test('copies join the structures copied with them', () {
    final editor = editorWith(twoEthanes);
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
    editor.selectAll();

    final part = editor.selectedPart!;
    expect(part.arrows[id]!.toAtom, 2);
    editor.paste(part, at: const Point2(60, 200));
    final pasted = editor.selectedArrowIds.single;
    final arrow = editor.document.arrows[pasted]!;
    expect(editor.selectedAtomIds, containsAll([arrow.fromAtom, arrow.toAtom]));
  });

  test('a copied arrow\'s branches join the copies, not the originals, and '
      'nothing where what they joined was left out', () {
    Document branched() {
      final molecule = chain(
        const [Point2(70, 60), Point2(84.4, 60)],
        onto: twoEthanes,
      );
      final document = Document(
        molecule: molecule,
        texts: {
          0: TextItem(
            const [TextRun('HX')],
            position: pageToModel(const Point2(40, 60)),
          ),
        },
      );
      return document.addArrow(
        Arrow(
          pageToModel(const Point2(25, 0)),
          pageToModel(const Point2(90, 0)),
          fromItems: const [ItemRef.atom(0)],
          toItems: const [ItemRef.atom(2)],
          branchIn: const ArrowBranch(
            junction: 0.4,
            along: -1,
            across: -4,
            angle: 100,
            joins: ItemRef.text(0),
          ),
          branchOut: const ArrowBranch(
            junction: 0.6,
            along: 1,
            across: -4,
            angle: 80,
            joins: ItemRef.atom(4),
          ),
        ),
      ).$1;
    }

    final editor = Editor()..load(branched());
    final originalAtoms = editor.molecule.atoms.keys.toSet();
    editor.selectAll();
    editor.paste(editor.selectedPart!, at: const Point2(60, 300));

    final arrow = editor.document.arrows[editor.selectedArrowIds.single]!;
    final text = arrow.branchIn!.joins!.textId!;
    final atom = arrow.branchOut!.joins!.atomId!;
    expect(text, isNot(0));
    expect(editor.selectedTextIds, contains(text));
    expect(originalAtoms, isNot(contains(atom)));
    expect(editor.selectedAtomIds, contains(atom));

    // Without the text and the third structure, the branches join nothing.
    final alone = Editor()..load(branched());
    final arrowId = alone.document.arrows.keys.single;
    alone.select(atoms: {0, 1, 2, 3}, arrows: {arrowId});
    alone.paste(alone.selectedPart!, at: const Point2(60, 300));
    final free = alone.document.arrows[alone.selectedArrowIds.single]!;
    expect(free.branchIn!.joins, isNull);
    expect(free.branchOut!.joins, isNull);
  });

  group('down to a second row', () {
    /// Ethane, with one below it, joined by an arrow down between them.
    Editor column() {
      final molecule = chain(
        const [Point2(0, 150), Point2(14.4, 150)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      );
      return Editor()..load(
        Document(
          molecule: molecule,
          arrows: {
            0: Arrow(
              pageToModel(const Point2(7.2, 40)),
              pageToModel(const Point2(7.2, 110)),
              fromItems: const [ItemRef.atom(0)],
              toItems: const [ItemRef.atom(2)],
            ),
          },
        ),
      );
    }

    test('an arrow down starts below the captions it would cross', () {
      final editor = column();
      final caption = editor.setText(null, const Point2(7, 20), const [
        TextRun('M = 116.12 g/mol'),
      ])!;

      final (_, bottomRight) = textBounds(
        renderText(caption, editor.document.texts[caption]!),
        editor.spanWidth,
      );
      expect(editor.document.texts[caption]!.captionOf, 0);
      expect(tailOf(editor, 0).x, closeTo(7.2, 1e-9));
      expect(
        tailOf(editor, 0).y,
        closeTo(bottomRight.y + JoinedArrowLayout.gap, 1e-9),
      );
    });

    test('captions under a structure don\'t keep an arrow beside it off', () {
      final editor = editorWith(twoEthanes);
      editor.setText(null, const Point2(7, 20), const [
        TextRun('M = 116.12 g/mol'),
      ]);

      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));

      expectPage(tailOf(editor, id), joinedTail);
    });

    test('texts beside it are stacked down, centred on its middle', () {
      final editor = column();
      final first = editor.setText(null, const Point2(20, 70), const [
        TextRun('THF'),
      ])!;
      final second = editor.setText(null, const Point2(20, 85), const [
        TextRun('RT, 3 h'),
      ])!;
      final left = editor.setText(null, const Point2(-5, 75), const [
        TextRun('2'),
      ])!;

      (Point2, Point2) bounds(int id) => textBounds(
        renderText(id, editor.document.texts[id]!),
        editor.spanWidth,
      );
      for (final id in [first, second, left]) {
        expect(editor.document.texts[id]!.onArrow, 0);
      }
      final (firstTop, firstBottom) = bounds(first);
      final (secondTop, secondBottom) = bounds(second);
      expect(firstTop.x, closeTo(secondTop.x, 1e-9));
      expect(firstTop.x, greaterThan(7.2));
      expect(
        secondTop.y - firstBottom.y,
        closeTo(ArrowTextLayout.spacing, 1e-9),
      );
      final middle = (tailOf(editor, 0).y + headOf(editor, 0).y) / 2;
      expect((firstTop.y + secondBottom.y) / 2, closeTo(middle, 1e-9));
      final (leftTop, leftBottom) = bounds(left);
      expect(leftBottom.x, lessThan(7.2));
      expect((leftTop.y + leftBottom.y) / 2, closeTo(middle, 1e-9));
    });
  });

  test('a highlighted arrow highlights the structures it joins', () {
    final editor = editorWith(twoEthanes);
    editor
      ..addArrow(ArrowKind.reaction, at: const Point2(57, 0))
      ..clearSelection()
      ..hover(const Point2(57.2, 0));

    expect(editor.drawing.whereType<AtomHighlightOp>(), hasLength(4));
  });

  group('texts', () {
    (Point2, Point2) boundsOf(Editor editor, int id) => textBounds(
      renderText(id, editor.document.texts[id]!),
      editor.spanWidth,
    );

    test('an arrow placed between texts joins them, a gap from each', () {
      final editor = Editor();
      final na = editor.setText(null, const Point2(0, 0), const [
        TextRun('Na'),
      ])!;
      final ion = editor.setText(null, const Point2(100, 0), const [
        TextRun('Na'),
        TextRun('+', script: TextScript.superscript),
      ])!;

      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));

      final arrow = editor.document.arrows[id]!;
      expect(arrow.from, ItemRef.text(na));
      expect(arrow.to, ItemRef.text(ion));
      final (_, naRight) = boundsOf(editor, na);
      final (ionLeft, _) = boundsOf(editor, ion);
      expectPage(
        tailOf(editor, id),
        Point2(naRight.x + JoinedArrowLayout.gap, 0),
      );
      expectPage(
        headOf(editor, id),
        Point2(ionLeft.x - JoinedArrowLayout.gap, 0),
      );
    });

    test('a text dragged up to a free arrow head snaps level and joins '
        'it', () {
      final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
      final textId = editor.setText(null, const Point2(100, 60), const [
        TextRun('e'),
      ])!;
      expect(editor.document.arrows[id]!.to, isNull);

      drag(editor, const Point2(100, 60), const Point2(100, 4));

      expect(editor.document.arrows[id]!.to, ItemRef.text(textId));
      expectPage(editor.pageAnchorOf(textId), const Point2(100, 0));
      final (left, _) = boundsOf(editor, textId);
      expectPage(
        headOf(editor, id),
        Point2(left.x - JoinedArrowLayout.gap, 0),
      );
    });

    test('a text typed beyond a free arrow end joins it', () {
      final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));

      final textId = editor.setText(null, const Point2(100, 0), const [
        TextRun('e'),
      ])!;

      expect(editor.document.arrows[id]!.to, ItemRef.text(textId));
    });

    test('deleting a text frees the arrow end joining it', () {
      final editor = Editor();
      final na = editor.setText(null, const Point2(0, 0), const [
        TextRun('Na'),
      ])!;
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(40, 0));
      expect(editor.document.arrows[id]!.from, ItemRef.text(na));

      editor.deleteText(na);

      expect(editor.document.arrows[id]!.from, isNull);
    });

    test('a highlighted arrow highlights the texts it joins', () {
      final editor = Editor();
      editor
        ..setText(null, const Point2(0, 0), const [TextRun('Na')])
        ..setText(null, const Point2(100, 0), const [TextRun('Na')])
        ..addArrow(ArrowKind.reaction, at: const Point2(50, 0))
        ..clearSelection()
        ..hover(const Point2(50, 0));

      expect(editor.drawing.whereType<TextHighlightOp>(), hasLength(2));
    });
  });

  group('from a plus', () {
    (Point2, Point2) boundsOf(Editor editor, int id) => textBounds(
      renderText(id, editor.document.texts[id]!),
      editor.spanWidth,
    );

    /// A + B as texts, with the id of A, B and the plus.
    (Editor, int, int, int) aPlusB() {
      final editor = Editor();
      final a = editor.setText(null, const Point2(0, 0), const [
        TextRun('A'),
      ])!;
      final b = editor.setText(null, const Point2(40, 0), const [
        TextRun('B'),
      ])!;
      editor.placePlus(const Point2(22, 1));
      final plus = editor.document.texts.keys.firstWhere(
        (id) => id != a && id != b,
      );
      expect(editor.document.texts[plus]!.plusAfter, ItemRef.text(a));
      return (editor, a, b, plus);
    }

    /// Expects arrow [id] to leave [plus] straight down, the reaction's gap
    /// below it.
    void expectBelow(Editor editor, int id, int a, int plus) {
      final (_, aRight) = boundsOf(editor, a);
      final (plusLeft, plusRight) = boundsOf(editor, plus);
      final gap = plusLeft.x - aRight.x;
      expect(
        gap,
        inInclusiveRange(ReactionPlusLayout.minGap, ReactionPlusLayout.reach),
      );
      final middle = (plusLeft.x + plusRight.x) / 2;
      expectPage(tailOf(editor, id), Point2(middle, plusRight.y + gap));
      expect(headOf(editor, id).x, closeTo(middle, 1e-9));
    }

    test('an arrow placed below a plus leaves it, the reaction\'s gap '
        'below it', () {
      final (editor, a, _, plus) = aPlusB();

      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(22, 40));

      expect(editor.document.arrows[id]!.from, ItemRef.text(plus));
      expectBelow(editor, id, a, plus);
    });

    test('A over a plus starts an arrow leaving it, down from its row', () {
      final (editor, a, _, plus) = aPlusB();
      final (left, right) = boundsOf(editor, plus);
      editor
        ..clearSelection()
        ..hover((left + right) * 0.5);

      expect(editor.placeArrowAtPointer(), isTrue);

      final id = editor.document.arrows.keys.single;
      expect(editor.document.arrows[id]!.from, ItemRef.text(plus));
      expectBelow(editor, id, a, plus);
      expect(headOf(editor, id).y, greaterThan(tailOf(editor, id).y));
    });

    test('A over a plus between items above each other points right', () {
      final editor = Editor();
      editor
        ..setText(null, const Point2(0, 0), const [TextRun('A')])
        ..setText(null, const Point2(0, 40), const [TextRun('A')])
        ..placePlus(const Point2(4, 20));
      final plus = editor.document.texts.keys.reduce(math.max);
      expect(editor.document.texts[plus]!.plusBefore, isNotNull);

      final id = editor.addArrowFromPlus(plus)!;

      expect(editor.document.arrows[id]!.from, ItemRef.text(plus));
      final along = headOf(editor, id) - tailOf(editor, id);
      expect(along.x, greaterThan(0));
      expect(along.y.abs(), lessThan(1e-6));
    });

    test('the arrow follows the plus as what it joins moves', () {
      final (editor, a, b, plus) = aPlusB();
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(22, 40));

      final (left, right) = boundsOf(editor, b);
      final at = (left + right) * 0.5;
      drag(editor, at, at + const Point2(20, 0));

      expect(boundsOf(editor, b).$1.x, greaterThan(left.x + 10));
      expect(editor.document.arrows[id]!.from, ItemRef.text(plus));
      expectBelow(editor, id, a, plus);
    });

    test('the arrow and what it joins belong to the plus\'s reaction', () {
      final (editor, a, _, plus) = aPlusB();
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(22, 40));
      final c = editor.setText(null, const Point2(22, 100), const [
        TextRun('C'),
      ])!;
      expect(editor.document.arrows[id]!.to, ItemRef.text(c));

      final parts = reactionParts(editor.document, textIds: {a});

      expect(parts.arrows, {id});
      expect(parts.texts, containsAll([plus, c]));
    });

    test('an arrow head stretched up to a plus joins it', () {
      final (editor, _, _, plus) = aPlusB();
      final (left, right) = boundsOf(editor, plus);
      final x = (left.x + right.x) / 2;
      final (document, id) = editor.document.addArrow(
        Arrow(pageToModel(Point2(x, 80)), pageToModel(Point2(x, 30))),
      );
      editor.load(document);

      drag(editor, Point2(x, 30), Point2(x, 25));

      expect(editor.document.arrows[id]!.to, ItemRef.text(plus));
    });

    test('deleting the plus frees the arrow', () {
      final (editor, _, _, plus) = aPlusB();
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(22, 40));

      editor.deleteText(plus);

      expect(editor.document.arrows[id]!.from, isNull);
    });

    /// Ethanes standing upright at [xs], their middles at height [y], with
    /// a plus placed between each two.
    Editor uprightRow(Editor editor, List<double> xs, double y) {
      var molecule = editor.document.molecule;
      for (final x in xs) {
        molecule = chain([Point2(x, y - 20), Point2(x, y + 20)], onto: molecule);
      }
      editor.load(editor.document.withMolecule(molecule));
      for (var i = 1; i < xs.length; i++) {
        editor.placePlus(Point2((xs[i - 1] + xs[i]) / 2, y));
      }
      return editor;
    }

    test('an arrow placed between the pluses of two rows joins the pluses, '
        'though the structures are nearer', () {
      final editor = uprightRow(uprightRow(Editor(), [0, 44], 0), [0, 44], 80);
      final pluses = editor.document.texts.keys.toList()..sort();
      expect(pluses, hasLength(2));

      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(22, 40));

      final arrow = editor.document.arrows[id]!;
      expect(arrow.from, ItemRef.text(pluses[0]));
      expect(arrow.to, ItemRef.text(pluses[1]));
      expect(headOf(editor, id).y, greaterThan(tailOf(editor, id).y));
    });

    test('an arrow placed in a row between two structures joins them, not '
        'the pluses beyond them', () {
      final editor = uprightRow(Editor(), [0, 44, 120, 164], 0);

      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(82, 0));

      final arrow = editor.document.arrows[id]!;
      expect(arrow.from?.atomId, isNotNull);
      expect(arrow.to?.atomId, isNotNull);
    });

    test('a plus doesn\'t join another plus', () {
      final (editor, _, b, _) = aPlusB();

      editor.placePlus(const Point2(58, 1));
      final second = editor.document.texts.keys.reduce(math.max);

      expect(editor.document.texts[second]!.plusAfter, ItemRef.text(b));
      expect(editor.document.texts[second]!.plusBefore, isNull);
    });
  });

  test('an arrow placed between a slanting pair points from one to the '
      'other', () {
    final editor = editorWith(
      chain(
        const [Point2(60, 40), Point2(74.4, 40)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    );

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(37, 22));

    final arrow = editor.document.arrows[id]!;
    expect(arrow.fromAtom, 0);
    expect(arrow.toAtom, 2);
    final along = headOf(editor, id) - tailOf(editor, id);
    expect(along.x * 40 - along.y * 60, closeTo(0, 1e-6));
    expect(along.x, greaterThan(0));
  });

  test('an arrow placed slanting from one structure turns to point away '
      'from it', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(35, 25));

    expect(editor.document.arrows[id]!.fromAtom, 1);
    expect(editor.document.arrows[id]!.toAtom, isNull);
    final along = headOf(editor, id) - tailOf(editor, id);
    expect(along.x, closeTo(along.y, 1e-9));
    expect(along.x, greaterThan(0));
  });

  test('an arrow placed level with a structure but below its top right '
      'corner, the part nearest it, points across, not away from it', () {
    final editor = editorWith(chain(const [Point2(0, 40), Point2(30, 0)]));

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(60, 30));

    expect(editor.document.arrows[id]!.fromAtom, isNotNull);
    expect(editor.document.arrows[id]!.toAtom, isNull);
    final along = headOf(editor, id) - tailOf(editor, id);
    expect(along.y, closeTo(0, 1e-9));
    expect(along.x, greaterThan(0));
  });

  test('an arrow placed left of a structure, level with it, points across '
      'at it', () {
    final editor = editorWith(chain(const [Point2(0, 40), Point2(30, 0)]));

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(-40, 5));

    expect(editor.document.arrows[id]!.fromAtom, isNull);
    expect(editor.document.arrows[id]!.toAtom, isNotNull);
    final along = headOf(editor, id) - tailOf(editor, id);
    expect(along.y, closeTo(0, 1e-9));
    expect(along.x, greaterThan(0));
  });

  test('an arrow placed below a structure, off its lowest atom, points '
      'straight down from it', () {
    final editor = editorWith(chain(const [Point2(0, 40), Point2(30, 0)]));

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(10, 80));

    expect(editor.document.arrows[id]!.fromAtom, isNotNull);
    expect(editor.document.arrows[id]!.toAtom, isNull);
    final along = headOf(editor, id) - tailOf(editor, id);
    expect(along.x, closeTo(0, 1e-9));
    expect(along.y, greaterThan(0));
  });

  test('an arrow placed above the end of a long structure rising to the '
      'right points down at it, though its middle is further left', () {
    final editor = editorWith(chain(const [Point2(0, 100), Point2(200, 0)]));

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(200, -30));

    expect(editor.document.arrows[id]!.fromAtom, isNull);
    expect(editor.document.arrows[id]!.toAtom, 1);
    final along = headOf(editor, id) - tailOf(editor, id);
    expect(along.x, closeTo(0, 1e-9));
    expect(along.y, greaterThan(0));
  });

  test('an arrow placed above CH₄ points down at the middle of its label, '
      'not at its C', () {
    final editor = editorWith(chain(const [Point2(0, 0)]));

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(3, -40));

    expect(editor.document.arrows[id]!.toAtom, 0);
    final (:topLeft, :bottomRight) = atomBox(
      editor.molecule,
      0,
      editor.metrics,
      withCharges: false,
    );
    final middle = (topLeft.x + bottomRight.x) / 2;
    expect(middle, greaterThan(1));
    expect(tailOf(editor, id).x, closeTo(middle, 1e-9));
    expect(headOf(editor, id).x, closeTo(middle, 1e-9));
  });

  test('an arrow carried along by its structure joins one it comes up '
      'to', () {
    final editor = editorWith(
      chain(
        const [Point2(200, 100), Point2(214.4, 100)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    );
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
    expect(editor.document.arrows[id]!.fromAtom, 1);
    expect(editor.document.arrows[id]!.toAtom, isNull);

    editor
      ..clearSelection()
      ..press(const Point2(7.2, 0))
      ..move(const Point2(107.2, 100))
      ..release(const Point2(107.2, 100));

    expect(editor.document.arrows[id]!.fromAtom, 1);
    expect(editor.document.arrows[id]!.toAtom, 2);
  });

  test('stretching an arrow\'s head keeps what its tail joins', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
    expect(editor.document.arrows[id]!.fromAtom, 1);
    final head = headOf(editor, id);

    editor
      ..clearSelection()
      ..press(head)
      ..move(head + const Point2(0, 40))
      ..release(head + const Point2(0, 40));

    expect(editor.document.arrows[id]!.fromAtom, 1);
  });

  test('a structure dragged up to an arrow\'s free end snaps so the arrow '
      'keeps its length', () {
    final editor = editorWith(
      chain(
        const [Point2(80, 60), Point2(94.4, 60)],
        onto: chain(const [Point2(0, 0), Point2(14.4, 0)]),
      ),
    );
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
    final head = headOf(editor, id);
    final atom = head.x + JoinedArrowLayout.gap + bareAtomHalfSize;

    editor
      ..clearSelection()
      ..press(const Point2(87.2, 60))
      ..move(Point2(atom + 7.2 + 3, 2))
      ..release(Point2(atom + 7.2 + 3, 2));

    expect(editor.document.arrows[id]!.toAtom, 2);
    expectPage(
      modelToPage(editor.molecule.atoms[2]!.position),
      Point2(atom, 0),
    );
    expectPage(headOf(editor, id), head);
  });

  test('a text typed beyond an arrow\'s free end snaps so the arrow keeps '
      'its length', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
    final head = headOf(editor, id);

    final textId = editor.setText(null, head + const Point2(12, 2), const [
      TextRun('e'),
    ])!;

    expect(editor.document.arrows[id]!.to, ItemRef.text(textId));
    expect(editor.pageAnchorOf(textId).y, closeTo(0, 1e-9));
    final (left, _) = editor.metrics.textBox(
      textId,
      editor.document.texts[textId]!,
    );
    expect(left.x, closeTo(head.x + JoinedArrowLayout.gap, 1e-9));
    expectPage(headOf(editor, id), head);
  });

  test('a structure dropped onto an arrow near its free end joins it, the '
      'end going past it', () {
    final editor = editorWith(chain(const [Point2(0, 60), Point2(14.4, 60)]))
      ..snaps = false;
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(100, 0));
    editor
      ..snaps = true
      ..clearSelection();
    expect(
      tailOf(editor, id).x,
      closeTo(100 - ArrowLayout.defaultLength / 2, 1e-9),
    );

    editor
      ..press(const Point2(7.2, 60))
      ..move(const Point2(88, 1))
      ..release(const Point2(88, 1));

    expect(editor.document.arrows[id]!.from, isNotNull);
    expect(editor.document.arrows[id]!.to, isNull);
    expect(tailOf(editor, id).x, greaterThan(95.2 + 5));
    expect(tailOf(editor, id).y, closeTo(0, 1e-9));
  });

  test('an arrow end deep inside a large structure\'s box doesn\'t join '
      'it', () {
    final editor = editorWith(
      chain(const [Point2(0, 0), Point2(150, 0), Point2(300, 150)]),
    );

    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(40, 100));

    expect(editor.document.arrows[id]!.from, isNull);
    expect(editor.document.arrows[id]!.to, isNull);
  });

  test('an arrow joined at one end follows its structure, not an item for '
      'Align', () {
    final editor = editorWith(chain(const [Point2(0, 0), Point2(14.4, 0)]));
    final id = editor.addArrow(ArrowKind.reaction, at: const Point2(50, 3));
    expect(editor.document.arrows[id]!.fromAtom, 1);

    editor.selectAll();

    expect(editor.canAlignSelection, isFalse);
  });

  group('gap from the reaction\'s pluses', () {
    test('an arrow\'s ends are as far from what it joins as the plus', () {
      final editor = editorWith(twoEthanes);
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
      final e = editor.setText(null, const Point2(160, 0), const [
        TextRun('e'),
      ])!;
      editor.placePlus(const Point2(140, 1));
      final plus = editor.document.texts.keys.firstWhere((t) => t != e);

      final (plusLeft, _) = textBounds(
        renderText(plus, editor.document.texts[plus]!),
        editor.spanWidth,
      );
      final gap = plusLeft.x - 114.4 - bareAtomHalfSize;
      expect(gap, lessThan(ReactionPlusLayout.reach));
      expectPage(
        tailOf(editor, id),
        Point2(14.4 + bareAtomHalfSize + gap, 0),
      );
      expectPage(
        headOf(editor, id),
        Point2(100 - bareAtomHalfSize - gap, 0),
      );
    });

    test('the tightest plus sets the gap, kept above a quarter of a bond '
        'length', () {
      final editor = editorWith(twoEthanes);
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 0));
      final near = editor.setText(null, const Point2(131, 0), const [
        TextRun('e'),
      ])!;
      editor.placePlus(const Point2(125, 1));
      final plus = editor.document.texts.keys.firstWhere((t) => t != near);
      expect(editor.document.texts[plus]!.plusBefore, ItemRef.text(near));

      expectPage(
        tailOf(editor, id),
        const Point2(
          14.4 + bareAtomHalfSize + ReactionPlusLayout.minGap,
          0,
        ),
      );
    });
  });

  group('branches', () {
    /// The arrow joining [twoEthanes], with a branch going out.
    (Editor, int) branchedArrow() {
      final editor = editorWith(twoEthanes);
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 3));
      editor
        ..clearSelection()
        ..setArrowBranches(id, out: true, into: false);
      return (editor, id);
    }

    ({Point2 end, Point2 away, Point2 junction}) freeEnd(
      Editor editor,
      int id,
    ) {
      final free = branchEnd(editor.document.arrows[id]!, out: true)!;
      return (end: free.end, away: free.ahead, junction: free.junction);
    }

    /// Expects the branch going out of arrow [id] to stay one arc, leaving
    /// the curve at its junction and running on through the middle of text
    /// [textId], its end the gap short of the text's box along it, unless
    /// [checksGap] is false, as when a plus sets the gap.
    void expectAtEnd(
      Editor editor,
      int id,
      int textId, {
      bool checksGap = true,
    }) {
      final arrow = editor.document.arrows[id]!;
      final branch = arrow.branchOut!;
      expect(isArcBranch(ArrowPath(arrow), branch, out: true), isTrue);
      final frame = branchFrame(ArrowPath(arrow), branch);
      final (junction, d, end) = (frame.junction, frame.direction, frame.end);
      final item = joinedItem(
        editor.document,
        ItemRef.text(textId),
        editor.metrics,
      )!;
      final middle = item.middle;
      final chord = end - junction;
      final n = d.perpendicular;
      final across = chord.dot(n);
      final Point2 onward;
      if (across.abs() < 1e-9) {
        expect((middle - junction).cross(d), closeTo(0, 1e-6));
        onward = d;
      } else {
        // The circle through the end that the branch leaves the curve
        // along.
        final centre = junction + n * (chord.dot(chord) / (2 * across));
        expect(
          centre.distanceTo(middle),
          closeTo(centre.distanceTo(junction), 1e-6),
        );
        final sense = (junction - centre).cross(d).sign;
        onward = (middle - centre).perpendicular.unit * sense;
      }
      expect((middle - end).dot(onward), greaterThan(0));
      if (!checksGap) return;
      final edge =
          middle -
          onward * (middle.distanceTo(end) - JoinedArrowLayout.gap);
      final box = item.box;
      final outside = Point2(
        math.max(
          0,
          math.max(box.topLeft.x - edge.x, edge.x - box.bottomRight.x),
        ),
        math.max(
          0,
          math.max(box.topLeft.y - edge.y, edge.y - box.bottomRight.y),
        ),
      );
      expect(outside.length, closeTo(0, 1e-6));
    }

    test('a text typed beyond its free end joins it, the gap beyond, and '
        'is not written on the arrow', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, junction: _) = freeEnd(editor, id);

      final textId = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;

      expect(
        editor.document.arrows[id]!.branchOut!.joins,
        ItemRef.text(textId),
      );
      expect(editor.document.texts[textId]!.onArrow, isNull);
      expectAtEnd(editor, id, textId);
    });

    test('what it joins and what a plus joins to it stay where they are, '
        'so the layout settles', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, junction: _) = freeEnd(editor, id);
      final co = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;
      final at = editor.pageAnchorOf(co);
      final h2 = editor.setText(null, at + const Point2(60, 0), const [
        TextRun('H2'),
      ])!;
      editor.placePlus(at + const Point2(35, 0));
      final plus = editor.document.texts.keys.reduce(math.max);
      expect(editor.document.texts[plus]!.plusAfter, ItemRef.text(co));
      expect(editor.document.texts[plus]!.plusBefore, ItemRef.text(h2));
      final placed = [
        for (final text in [co, h2, plus]) editor.pageAnchorOf(text),
      ];

      editor.setText(null, const Point2(400, 400), const [TextRun('e')]);

      for (final (i, text) in [co, h2, plus].indexed) {
        expect(editor.pageAnchorOf(text).distanceTo(placed[i]), lessThan(1e-6));
      }
      expect(editor.document.arrows[id]!.branchOut!.joins, ItemRef.text(co));
      expectAtEnd(editor, id, co, checksGap: false);
    });

    test('its free end stays at what it joins as its junction slides', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, :junction) = freeEnd(editor, id);
      final textId = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;
      final at = editor.pageAnchorOf(textId);
      const handle = (part: ArrowShapePart.junction, index: 0);
      final marker = editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowJunctionHandleOp>()
          .single
          .centre;

      editor
        ..startShapingArrow(id, handle, marker)
        ..shapeArrow(marker - const Point2(12, 0))
        ..finishShapingArrow();

      expect(freeEnd(editor, id).junction.x, lessThan(junction.x - 5));
      expectPage(editor.pageAnchorOf(textId), at);
      expectAtEnd(editor, id, textId);
    });

    test('dragged away, it stays joined where it is dropped, the free end '
        'following it', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, junction: _) = freeEnd(editor, id);
      final textId = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;
      final at = editor.pageAnchorOf(textId);

      drag(editor, at, at + const Point2(0, -80));

      expect(
        editor.document.arrows[id]!.branchOut!.joins,
        ItemRef.text(textId),
      );
      expectPage(editor.pageAnchorOf(textId), at + const Point2(0, -80));
      expectAtEnd(editor, id, textId);
    });

    test('it stays where it is when the arrow follows its tail, the free '
        'end coming to it', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, junction: _) = freeEnd(editor, id);
      final textId = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;
      final at = editor.pageAnchorOf(textId);
      final tail = tailOf(editor, id);

      drag(editor, const Point2(7.2, 0), const Point2(7.2, 30));

      expect(tailOf(editor, id).y, greaterThan(tail.y + 5));
      expect(
        editor.document.arrows[id]!.branchOut!.joins,
        ItemRef.text(textId),
      );
      expectPage(editor.pageAnchorOf(textId), at);
      expectAtEnd(editor, id, textId);
    });

    test('Other Side takes what it joins to the other side', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, junction: _) = freeEnd(editor, id);
      final textId = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;
      Point2 middle() => joinedItem(
        editor.document,
        ItemRef.text(textId),
        editor.metrics,
      )!.middle;
      final before = middle();
      expect(before.y, lessThan(-5));

      editor.turnArrowOver(id);

      expect(middle().x, closeTo(before.x, 1e-6));
      expect(middle().y, closeTo(-before.y, 1e-6));
      expect(
        editor.document.arrows[id]!.branchOut!.joins,
        ItemRef.text(textId),
      );
      expectAtEnd(editor, id, textId);
    });

    test('held and dragged with its arrow, the branch lets go of it', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, junction: _) = freeEnd(editor, id);
      final textId = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;
      final at = editor.pageAnchorOf(textId);
      final grip = (tailOf(editor, id) + headOf(editor, id)) * 0.5;

      editor
        ..press(grip)
        ..liftPress()
        ..move(grip + const Point2(0, 150))
        ..release(grip + const Point2(0, 150));

      expect(editor.document.arrows[id]!.branchOut!.joins, isNull);
      expectPage(editor.pageAnchorOf(textId), at);
    });

    test('its free end dropped beside a text joins it, as seen from the '
        'junction, though the branch runs another way there', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(57, 3));
      editor
        ..clearSelection()
        ..setArrowBranches(id, out: true, into: false);
      final (:end, away: ahead, junction: _) = freeEnd(editor, id);
      final arrow = editor.document.arrows[id]!;
      final runs = branchFrame(ArrowPath(arrow), arrow.branchOut!).endDirection;
      final beside = unitAt(ahead.angle + math.pi * 2 / 9);
      // Further off the way the branch runs at its end than an arrow's end
      // joins, but within the branch's reach as seen from the junction.
      expect(beside.dot(runs), lessThan(math.cos(betweenTolerance)));
      editor.snaps = false;
      final textId = editor.setText(null, end + beside * 20, const [
        TextRun('CO'),
      ])!;
      editor.snaps = true;
      expect(editor.document.arrows[id]!.branchOut!.joins, isNull);

      // Out along its line, as a drag shorter than a quarter bond length
      // is a click.
      drag(editor, end, end + ahead * 4);

      expect(
        editor.document.arrows[id]!.branchOut!.joins,
        ItemRef.text(textId),
      );
      expectAtEnd(editor, id, textId);
    });

    test('shaped by hand, it keeps its shape and arrives through the middle '
        'of what it joins, as an arrow\'s end does', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, junction: _) = freeEnd(editor, id);
      final textId = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;
      final at = editor.pageAnchorOf(textId);
      final arrow = editor.document.arrows[id]!;
      final shaped = editor.document.replaceArrow(
        id,
        arrow.copyWith(
          branchOut: () => arrow.branchOut!.copyWith(reach: () => 0.6),
        ),
      );

      editor.load(laidOutAttachedTexts(shaped, editor.metrics));

      final branch = editor.document.arrows[id]!.branchOut!;
      expect(branch.reach, 0.6);
      expect(branch.joins, ItemRef.text(textId));
      expectPage(editor.pageAnchorOf(textId), at);
      final frame = branchFrame(
        ArrowPath(editor.document.arrows[id]!),
        branch,
      );
      final middle = joinedItem(
        editor.document,
        ItemRef.text(textId),
        editor.metrics,
      )!.middle;
      expect((middle - frame.end).cross(frame.endDirection), closeTo(0, 1e-6));
      expect((middle - frame.end).dot(frame.endDirection), greaterThan(0));
    });

    test('its free end dragged up to a text joins it', () {
      final (editor, id) = branchedArrow();
      final (:end, away: _, junction: _) = freeEnd(editor, id);
      final target = end + const Point2(10, -20);
      drag(editor, end, target);
      final moved = freeEnd(editor, id);
      editor
        ..undo()
        // Placed without joining, as it might join the end where it is.
        ..snaps = false;
      final textId = editor.setText(
        null,
        moved.end + moved.away * 25,
        const [TextRun('CO')],
      )!;
      editor.snaps = true;
      expect(editor.document.arrows[id]!.branchOut!.joins, isNull);

      drag(editor, end, target);

      expect(
        editor.document.arrows[id]!.branchOut!.joins,
        ItemRef.text(textId),
      );
      expectAtEnd(editor, id, textId);
    });

    test('deleting what it joins frees it, and a highlighted arrow '
        'highlights it', () {
      final (editor, id) = branchedArrow();
      final (:end, :away, junction: _) = freeEnd(editor, id);
      final textId = editor.setText(null, end + away * 8, const [
        TextRun('CO'),
      ])!;

      editor.hover(tailOf(editor, id) + const Point2(5, 0));
      expect(editor.drawing.whereType<TextHighlightOp>(), hasLength(1));

      editor.deleteText(textId);
      expect(editor.document.arrows[id]!.branchOut!.joins, isNull);
    });
  });
  group('an arrow from the plus between two wide structures', () {
    final oxygen = ChemicalElement.parse('O');
    final nitrogen = ChemicalElement.parse('N');

    /// Benzoate, the plus's left item, atoms 0 to 3, a phosphonium with
    /// ester groups, its right item, atoms 4 to 8, and an ester far off,
    /// atoms 9 to 14, with a plus placed between the first two.
    (Editor, int) scheme() {
      var molecule = Molecule();
      final ids = <int>[];
      void atom(ChemicalElement element, Point2 at, {String? alias}) {
        final int id;
        (molecule, id) = molecule.addAtom(
          Atom(element, position: pageToModel(at), alias: alias),
        );
        ids.add(id);
      }

      void bond(int a, int b) =>
          (molecule, _) = molecule.addBond(Bond(ids[a], ids[b]));
      atom(carbon, const Point2(40, 30));
      atom(oxygen, const Point2(40, 15.6));
      atom(oxygen, const Point2(27.5, 37.2));
      atom(carbon, const Point2(52.5, 37.2), alias: 'Ph');
      bond(0, 1);
      bond(0, 2);
      bond(0, 3);
      atom(carbon, const Point2(140, 20), alias: 'Ph3P');
      atom(nitrogen, const Point2(152.5, 27.2));
      atom(carbon, const Point2(140, 41.6), alias: 'EtO2C');
      atom(nitrogen, const Point2(165, 27.2));
      atom(carbon, const Point2(177.5, 20), alias: 'CO2Et');
      bond(4, 5);
      bond(5, 6);
      bond(5, 7);
      bond(7, 8);
      atom(carbon, const Point2(250, 120), alias: 'Ph');
      atom(carbon, const Point2(262.5, 127.2));
      atom(carbon, const Point2(275, 120));
      atom(oxygen, const Point2(275, 105.6));
      atom(carbon, const Point2(287.5, 127.2), alias: 'OMe');
      atom(oxygen, const Point2(262.5, 141.6));
      bond(9, 10);
      bond(10, 11);
      bond(11, 12);
      bond(11, 13);
      bond(10, 14);
      final editor = editorWith(molecule)..placePlus(const Point2(90, 32));
      final plus = editor.document.texts.keys.single;
      expect(editor.document.texts[plus]!.plusAfter, const ItemRef.atom(0));
      return (editor, plus);
    }

    bool joinsEster(List<ItemRef> refs) =>
        refs.length == 1 && (refs.single.atomId ?? 0) >= 9;

    test('A pressed well below the plus, nearer the structures beside it, '
        'adds an arrow leaving the plus, pointing down', () {
      for (final y in [55.0, 70.0, 90.0, 120.0]) {
        final (editor, plus) = scheme();
        editor.hover(Point2(90, y));

        expect(editor.placeArrowAtPointer(), isTrue);

        final id = editor.document.arrows.keys.single;
        final arrow = editor.document.arrows[id]!;
        expect(arrow.fromItems, [ItemRef.text(plus)], reason: 'at y = $y');
        expect(arrow.toItems, isEmpty);
        final along = headOf(editor, id) - tailOf(editor, id);
        expect(along.y, greaterThan(0));
        expect(along.x.abs(), lessThan(along.y / 10));
      }
    });

    test('dragging the head away from what it joins keeps the tail on the '
        'plus', () {
      for (final to in const [
        Point2(60, 160),
        Point2(20, 140),
        Point2(150, 90),
        Point2(0, 60),
      ]) {
        final (editor, plus) = scheme();
        final id = editor.addArrowFromPlus(plus)!;
        final head = headOf(editor, id);
        drag(editor, const Point2(268.75, 123.6), head + const Point2(5, 30));
        expect(joinsEster(editor.document.arrows[id]!.toItems), isTrue);

        drag(editor, headOf(editor, id), to);

        final arrow = editor.document.arrows[id]!;
        expect(arrow.fromItems, [ItemRef.text(plus)], reason: 'to $to');
      }
    });

    test('the ester dropped beside the arrow\'s free head is written on it, '
        'even touching its line', () {
      for (final dx in [30.0, 45.0]) {
        final (editor, plus) = scheme();
        final id = editor.addArrowFromPlus(plus)!;
        final head = headOf(editor, id);
        drag(editor, head, head + const Point2(0, 50));
        final middle = (tailOf(editor, id) + headOf(editor, id)) * 0.5;

        drag(
          editor,
          const Point2(268.75, 123.6),
          middle + Point2(dx, 0),
        );

        final arrow = editor.document.arrows[id]!;
        expect(arrow.reagents, {9}, reason: 'beside by $dx');
        expect(arrow.toItems, isEmpty);
        expect(arrow.fromItems, [ItemRef.text(plus)]);
      }
    });

    test('A over a plus again adds no second arrow under the first, and one '
        'undo takes the first away', () {
      final (editor, plus) = scheme();
      expect(editor.addArrowFromPlus(plus), isNotNull);
      expect(editor.document.arrows, hasLength(1));
      final (left, right) = textBounds(
        renderText(plus, editor.document.texts[plus]!),
        editor.spanWidth,
      );
      editor.hover((left + right) * 0.5);
      expect(editor.placeArrowAtPointer(), isTrue);

      expect(editor.document.arrows, hasLength(1));
      editor.undo();
      expect(editor.document.arrows, isEmpty);
    });
  });

  group('A pressed again', () {
    // Between the ethanes the arrow joins both, on the line between them,
    // so a pointer 12 below it is over empty canvas.
    const below = Point2(57, 12);

    Editor pressedOnce() {
      final editor = editorWith(twoEthanes)..hover(below);
      expect(editor.placeArrowAtPointer(), isTrue);
      expectPage(tailOf(editor, editor.document.arrows.keys.single), joinedTail);
      return editor;
    }

    void expectAt(Editor editor, int id, Point2 middle) {
      final arrow = editor.document.arrows[id]!;
      expect([...arrow.fromItems, ...arrow.toItems], isEmpty);
      const half = Point2(ArrowLayout.defaultLength / 2, 0);
      expectPage(tailOf(editor, id), middle - half);
      expectPage(headOf(editor, id), middle + half);
    }

    test('in the same place moves the arrow to the pointer, in a step of '
        'its own, and a third press does nothing', () {
      final editor = pressedOnce();
      final id = editor.document.arrows.keys.single;
      final nudged = below + const Point2(1, 2);

      editor.hover(nudged);
      expect(editor.placeArrowAtPointer(), isTrue);
      expect(editor.document.arrows.keys, [id]);
      expectAt(editor, id, nudged);

      expect(editor.placeArrowAtPointer(), isFalse);
      expect(editor.document.arrows, hasLength(1));

      editor.undo();
      expectPage(tailOf(editor, id), joinedTail);
      expect(editor.document.arrows[id]!.toAtom, 2);
      editor.undo();
      expect(editor.document.arrows, isEmpty);
    });

    test('with the pointer moved adds a second arrow there, parallel', () {
      final editor = pressedOnce();
      final first = editor.document.arrows.keys.single;
      const moved = Point2(57, -12);

      editor.hover(moved);
      expect(editor.placeArrowAtPointer(), isTrue);

      expect(editor.document.arrows, hasLength(2));
      expectPage(tailOf(editor, first), joinedTail);
      expectAt(editor, editor.document.arrows.keys.last, moved);
      expect(editor.placeArrowAtPointer(), isFalse);

      editor.undo();
      expect(editor.document.arrows.keys, [first]);
    });

    test('after another change adds a second arrow, leaving the first', () {
      final editor = pressedOnce();
      final first = editor.document.arrows.keys.single;
      editor
        ..addArrow(ArrowKind.reaction, at: const Point2(57, 200))
        ..hover(below);

      expect(editor.placeArrowAtPointer(), isTrue);

      expect(editor.document.arrows, hasLength(3));
      expectPage(tailOf(editor, first), joinedTail);
      expectAt(editor, editor.document.arrows.keys.last, below);
    });

    test('from the popup it always adds, never moves', () {
      final editor = pressedOnce();
      final first = editor.document.arrows.keys.single;

      final second = editor.addArrow(ArrowKind.reaction, at: below);

      expect(second, isNot(first));
      expectPage(tailOf(editor, first), joinedTail);
      expectAt(editor, second, below);
    });

    test('beyond the end of an arrow slides along clear of it', () {
      final editor = editorWith(
        chain(const [Point2(0, 0), Point2(14.4, 0)]),
      );
      final first = editor.addArrow(ArrowKind.reaction, at: const Point2(40, 0));
      final head = headOf(editor, first);
      final at = head + const Point2(8, 0);

      final second = editor.addArrow(ArrowKind.reaction, at: at);

      expect(second, isNot(first));
      expectPage(
        tailOf(editor, second),
        head + const Point2(JoinedArrowLayout.gap, 0),
      );
    });
  });

  test('A pressed below the left item of a plus, where the right one\'s '
      'label hangs lower and nearer, joins the left item', () {
    final phosphorus = ChemicalElement.parse('P');
    final nitrogen = ChemicalElement.parse('N');
    var molecule = Molecule();
    final ids = <int>[];
    void atom(ChemicalElement element, Point2 at, {String? alias}) {
      final int id;
      (molecule, id) = molecule.addAtom(
        Atom(element, position: pageToModel(at), alias: alias),
      );
      ids.add(id);
    }

    atom(phosphorus, const Point2(46, 39), alias: 'PPh3');
    atom(nitrogen, const Point2(110, 39));
    atom(nitrogen, const Point2(124.4, 39));
    atom(carbon, const Point2(102.8, 51.5), alias: 'EtO2C');
    atom(carbon, const Point2(131.6, 26.5), alias: 'CO2Et');
    (molecule, _) = molecule.addBond(Bond(ids[1], ids[2]));
    (molecule, _) = molecule.addBond(Bond(ids[1], ids[3]));
    (molecule, _) = molecule.addBond(Bond(ids[2], ids[4]));
    for (final x in [50.0, 58.0]) {
      final editor = editorWith(molecule)..placePlus(const Point2(70, 39));
      editor.hover(Point2(x, 90));

      expect(editor.placeArrowAtPointer(), isTrue);

      final arrow = editor.document.arrows.values.single;
      expect(arrow.fromItems, [ItemRef.atom(ids[0])], reason: 'at x = $x');
    }
  });
}

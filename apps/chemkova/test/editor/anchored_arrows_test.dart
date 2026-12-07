// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');
final oxygen = ChemicalElement.parse('O');

/// Formaldehyde, its carbon at the page's origin and its oxygen to the
/// right with a lone pair above it, and a methane further right, with
/// their ids.
({Molecule molecule, int c, int o, int bond, int methane}) formaldehyde() {
  var molecule = Molecule();
  final int c;
  final int o;
  final int bond;
  final int methane;
  (molecule, c) = molecule.addAtom(
    Atom(carbon, position: pageToModel(const Point2(0, 0))),
  );
  (molecule, o) = molecule.addAtom(
    Atom(
      oxygen,
      position: pageToModel(const Point2(14.4, 0)),
      electronPairs: const [ElectronPair(angle: 90)],
    ),
  );
  (molecule, bond) = molecule.addBond(Bond(c, o, order: BondOrder.double));
  (molecule, methane) = molecule.addAtom(
    Atom(carbon, position: pageToModel(const Point2(60, 0))),
  );
  return (molecule: molecule, c: c, o: o, bond: bond, methane: methane);
}

Editor editorWith(Molecule molecule, Arrow arrow) =>
    Editor()..load(Document(molecule: molecule, arrows: {0: arrow}));

Arrow freeArrow() => Arrow(
  pageToModel(const Point2(30, 30)),
  pageToModel(const Point2(50, 30)),
);

Point2 tailOf(Editor editor) => modelToPage(editor.document.arrows[0]!.tail);
Point2 headOf(Editor editor) => modelToPage(editor.document.arrows[0]!.head);

void drag(Editor editor, Point2 from, Point2 to) {
  editor
    ..press(from)
    ..move(to)
    ..release(to);
}

/// Lays the drawing out again, as any change does.
void relayOut(Editor editor) => editor.setArrowKind(0, ArrowKind.fishhook);

void main() {
  test('an end dropped on an atom anchors to it, short of its label', () {
    final parts = formaldehyde();
    final editor = editorWith(parts.molecule, freeArrow());

    drag(editor, const Point2(50, 30), const Point2(60, 0));

    final arrow = editor.document.arrows[0]!;
    expect(arrow.headPart, ArrowPart.atom(parts.methane));
    expect(arrow.to, isNull);
    final distance = headOf(editor).distanceTo(const Point2(60, 0));
    expect(distance, greaterThan(2));
    expect(distance, lessThan(20));
    expect(arrow.isStraight, isFalse);
  });

  test('a tail dropped on a bond anchors beside its middle', () {
    final parts = formaldehyde();
    final editor = editorWith(parts.molecule, freeArrow());

    drag(editor, const Point2(30, 30), const Point2(7.2, 0));

    expect(editor.document.arrows[0]!.tailPart, ArrowPart.bond(parts.bond));
    final tail = tailOf(editor);
    expect(tail.x, closeTo(7.2, 1e-6));
    expect(tail.y.abs(), closeTo(0.25 * 14.4, 1e-6));
  });

  test('with Shift, an end anchors to nothing', () {
    final parts = formaldehyde();
    final editor = editorWith(parts.molecule, freeArrow())..snaps = false;

    drag(editor, const Point2(50, 30), const Point2(60, 0));

    expect(editor.document.arrows[0]!.headPart, isNull);
    expect(headOf(editor).distanceTo(const Point2(60, 0)), lessThan(1e-6));
  });

  test('from a lone pair it leaves along the pair, out from its atom', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.electron(parts.o, 0),
        ArrowPart.atom(parts.methane),
      ),
    );
    relayOut(editor);

    final arrow = editor.document.arrows[0]!;
    final leaving = ArrowPath(arrow).directionAt(0);
    expect(leaving.y, lessThan(-0.99));
    expect(tailOf(editor).y, lessThan(0));
    expect((tailOf(editor).x - 14.4).abs(), lessThan(1));
  });

  test('a head between two atoms anchors where a bond would form', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(ArrowPart.electron(parts.o, 0), null),
    );
    relayOut(editor);
    final middle = Point2((14.4 + 60) / 2, 0);

    drag(editor, headOf(editor), middle);

    expect(
      editor.document.arrows[0]!.headPart,
      ArrowPart.newBond(parts.o, parts.methane),
    );
    expect(headOf(editor).distanceTo(middle), lessThan(0.2 * 14.4));
  });

  test('from a C=O onto its oxygen it leaves the bond\'s side and arrives '
      'at the oxygen from it, with room for its handles', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.o),
      ),
    );
    relayOut(editor);

    final path = ArrowPath(editor.document.arrows[0]!);
    // The bond runs across. The tail leaves it square, and the head points
    // up or down into the oxygen, square to it, from the same side.
    expect(path.directionAt(0).y.abs(), greaterThan(0.2));
    expect(path.directionAt(0).x, lessThan(1e-9));
    final (_, head) = path.endAt(path.length);
    expect(head.y.abs(), greaterThan(0.98));
    expect(path.tail.y.sign, path.head.y.sign);
    expect(path.tail.x, closeTo(7.2, 1e-6));
    final handles = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>();
    for (final handle in handles) {
      for (final end in [path.tail, path.head]) {
        expect(handle.centre.distanceTo(end), greaterThan(6));
      }
    }
  });

  test('held and dragged with Shift, it goes where it is dropped, curved '
      'and anchored to nothing', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    );
    relayOut(editor);
    final before = editor.document.arrows[0]!;
    final middle = ArrowPath(before).middle;
    editor.snaps = false;

    editor
      ..press(middle)
      ..liftPress()
      ..move(middle + const Point2(0, 40))
      ..release(middle + const Point2(0, 40));

    final after = editor.document.arrows[0]!;
    expect(after.isAnchored, isFalse);
    expect(after.tailAngle, closeTo(before.tailAngle, 1e-9));
    expect(after.headAngle, closeTo(before.headAngle, 1e-9));
    expect(
      modelToPage(after.tail).distanceTo(
        modelToPage(before.tail) + const Point2(0, 40),
      ),
      lessThan(1e-6),
    );
    // The structures stay.
    final c = modelToPage(editor.molecule.atoms[parts.c]!.position);
    expect(c.distanceTo(const Point2(0, 0)), lessThan(1e-6));
  });

  test('Other Side curves a C=O\'s arrow round its other side', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.o),
      ),
    );
    relayOut(editor);
    final side = tailOf(editor).y.sign;
    expect(editor.canTurnArrowOver(0), isTrue);

    editor.turnArrowOver(0);

    expect(editor.document.arrows[0]!.otherSide, isTrue);
    expect(tailOf(editor).y.sign, -side);
    expect(headOf(editor).y.sign, -side);
    editor.undo();
    expect(tailOf(editor).y.sign, side);
  });

  test('an arrow from a lone pair, or a straight free one, has no other '
      'side', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.electron(parts.o, 0),
        ArrowPart.atom(parts.methane),
      ),
    );
    expect(editor.canTurnArrowOver(0), isFalse);
    final straight = editorWith(parts.molecule, freeArrow());
    expect(straight.canTurnArrowOver(0), isFalse);
  });

  test('a tangent handle dragged further out along its tangent lengthens '
      'it', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.o),
      ),
    );
    relayOut(editor);
    final before = ArrowPath(editor.document.arrows[0]!).controls;
    final op = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first;
    const tail = (part: ArrowShapePart.tail, index: 0);

    editor
      ..startShapingArrow(0, tail, op.centre)
      ..shapeArrow(op.end + (op.centre - op.end) * 1.5)
      ..finishShapingArrow();

    final arrow = editor.document.arrows[0]!;
    expect(arrow.tailStretch, closeTo(1.5, 0.05));
    expect(arrow.tailTurn, 0);
    final after = ArrowPath(arrow).controls;
    expect(
      after[1].distanceTo(after[0]),
      closeTo(1.5 * before[1].distanceTo(before[0]), 0.1),
    );
  });

  test('deleting an atom it is anchored to leaves that end free', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    );

    editor.deleteAtom(parts.methane);

    final arrow = editor.document.arrows[0]!;
    expect(arrow.tailPart, ArrowPart.bond(parts.bond));
    expect(arrow.headPart, isNull);
  });

  test('dragging an anchored arrow moves its structures, and it follows', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    );
    relayOut(editor);
    final arrow = editor.document.arrows[0]!;
    final middle = ArrowPath(arrow).middle;
    final tail = tailOf(editor);

    drag(editor, middle, middle + const Point2(0, 20));

    final c = modelToPage(editor.molecule.atoms[parts.c]!.position);
    expect(c.y, closeTo(20, 1e-6));
    final methane = modelToPage(
      editor.molecule.atoms[parts.methane]!.position,
    );
    expect(methane.y, closeTo(20, 1e-6));
    expect(
      tailOf(editor).distanceTo(tail + const Point2(0, 20)),
      lessThan(1e-6),
    );
    expect(editor.document.arrows[0]!.tailPart, ArrowPart.bond(parts.bond));
  });

  test('a shaping handle turns an anchored end from ChemKova\'s curve, and '
      'snaps back to it', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    );
    relayOut(editor);
    final op = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first;
    final own = op.centre;
    // Swung a little round its end.
    final arm = own - op.end;
    final aside = Point2(-arm.y, arm.x) * (4 / arm.length);
    const tail = (part: ArrowShapePart.tail, index: 0);

    editor
      ..startShapingArrow(0, tail, own)
      ..shapeArrow(own + aside)
      ..finishShapingArrow();
    final turned = editor.document.arrows[0]!;
    expect(turned.tailTurn, isNot(0));
    expect(turned.tailPart, ArrowPart.bond(parts.bond));

    final handle = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first
        .centre;
    editor
      ..startShapingArrow(0, tail, handle)
      ..shapeArrow(own)
      ..finishShapingArrow();
    expect(editor.document.arrows[0]!.tailTurn, 0);
    expect(editor.document.arrows[0]!.tailStretch, 1);
  });

  test('anchors survive saving and copying with their structures', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    );
    editor.selectAll();

    final copy = editor.selectedPart!;

    expect(copy.arrows.values.single.tailPart, ArrowPart.bond(parts.bond));
    expect(
      copy.arrows.values.single.headPart,
      ArrowPart.atom(parts.methane),
    );
  });
}

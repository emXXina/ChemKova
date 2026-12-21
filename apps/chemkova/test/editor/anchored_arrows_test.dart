// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/anchored_arrows.dart';
import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/charge_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/electron_layout.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/renderer.dart';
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

/// The middle of [bondId]'s line as drawn, short of its atoms' labels.
Point2 bondMiddle(Editor editor, int bondId) {
  final (from, to) = visibleBondEnds(
    editor.molecule,
    bondId,
    editor.metrics.widthOf,
  );
  return (from + to) * 0.5;
}

Point2 tailOf(Editor editor) => modelToPage(editor.document.arrows[0]!.tail);
Point2 headOf(Editor editor) => modelToPage(editor.document.arrows[0]!.head);

/// The way the arrow leaves its tail on the page, along its tangent.
Point2 leavingOf(Editor editor) {
  final controls = arrowControls(editor.document.arrows[0]!);
  return (modelToPage(controls[1]) - modelToPage(controls[0])).unit;
}

/// The way the arrow arrives at its head on the page, along its tangent.
Point2 arrivingOf(Editor editor) {
  final controls = arrowControls(editor.document.arrows[0]!);
  final last = controls.length - 1;
  return (modelToPage(controls[last]) - modelToPage(controls[last - 1])).unit;
}

/// The shaping handles of the arrow's tail and head, with its popup open.
Point2 tailHandleOf(Editor editor) => editor
    .highlighting(arrowId: 0, shapesArrow: true)
    .whereType<ArrowShapeHandleOp>()
    .first
    .centre;
Point2 headHandleOf(Editor editor) => editor
    .highlighting(arrowId: 0, shapesArrow: true)
    .whereType<ArrowShapeHandleOp>()
    .toList()[1]
    .centre;

/// [d] turned [angle] radians clockwise on the page.
Point2 turnedOnPage(Point2 d, double angle) => unitAt(d.angle + angle);

const tailHandle = (part: ArrowShapePart.tail, index: 0);
const headHandle = (part: ArrowShapePart.head, index: 0);

void drag(Editor editor, Point2 from, Point2 to) {
  editor
    ..press(from)
    ..move(to)
    ..release(to);
}

/// Lays the drawing out again, as any change does: by changing the
/// arrow's kind, as choosing the kind it has would reverse it.
void relayOut(Editor editor) => editor.setArrowKind(
  0,
  editor.document.arrows[0]!.kind == ArrowKind.fishhook
      ? ArrowKind.reaction
      : ArrowKind.fishhook,
);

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

  test('an end beside an atom is pressed as the atom, unless its arrow\'s '
      'ends come first, as while its popup is open', () {
    final parts = formaldehyde();
    final editor = editorWith(parts.molecule, freeArrow());
    drag(editor, const Point2(50, 30), const Point2(60, 0));
    final head = headOf(editor);

    editor.press(head);
    expect(editor.pressedAtomId, parts.methane);
    editor.cancel();

    editor
      ..press(head, arrowEndsFirst: 0)
      ..move(const Point2(50, 50))
      ..release(const Point2(50, 50));

    expect(editor.document.arrows[0]!.headPart, isNull);
    expect(headOf(editor).distanceTo(const Point2(60, 0)), greaterThan(20));
    expect(editor.molecule.bonds, hasLength(1));
  });

  test('from a charge it starts clear of the sign, curved towards its head '
      'rather than out along the charge, and can go round either side', () {
    final parts = formaldehyde();
    final molecule = parts.molecule.replaceAtom(
      parts.o,
      Atom(
        oxygen,
        position: pageToModel(const Point2(14.4, 0)),
        electronPairs: const [ElectronPair(angle: 90)],
        charge: -1,
      ),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.charge(parts.o),
        ArrowPart.atom(parts.c),
      ),
    )..circledCharges = true;
    relayOut(editor);

    final charge = marksOf(editor.molecule, parts.o, editor.metrics).charge!;
    final centre = chargeShape(charge, editor.metrics.widthOf).centre;
    final tail = tailOf(editor);
    expect(
      tail.distanceTo(centre),
      closeTo(
        ChargeLayout.circleRadius + AnchoredArrowLayout.markGap,
        1e-6,
      ),
    );
    final out = (centre - const Point2(14.4, 0)).unit;
    final leaving = ArrowPath(editor.document.arrows[0]!).directionAt(0);
    expect(leaving.x * out.x + leaving.y * out.y, lessThan(0.9));
    expect(editor.canTurnArrowOver(0), isTrue);
  });

  test('a tail dropped on a bond anchors beside its middle', () {
    final parts = formaldehyde();
    final editor = editorWith(parts.molecule, freeArrow());

    drag(editor, const Point2(30, 30), const Point2(7.2, 0));

    expect(editor.document.arrows[0]!.tailPart, ArrowPart.bond(parts.bond));
    final tail = tailOf(editor);
    // The middle of the line as drawn, which stops short of the O.
    expect(tail.x, closeTo(bondMiddle(editor, parts.bond).x, 1e-6));
    expect(tail.x, lessThan(7.2 - 1));
    // Its C=O is centred between the oxygen's label and the bare carbon.
    expect(
      tail.y.abs(),
      closeTo(
        AcsStyle.bondSpacing / 2 +
            AcsStyle.lineWidth / 2 +
            AnchoredArrowLayout.bondGap,
        1e-6,
      ),
    );
  });

  test('beside a double bond it stays clear of the second line on that side '
      'and closer on the other', () {
    // Propene, its C=C level and the methyl below it, so the second line
    // is drawn below.
    var molecule = Molecule();
    final int a;
    final int b;
    final int methyl;
    final int bond;
    (molecule, a) = molecule.addAtom(
      Atom(carbon, position: pageToModel(const Point2(0, 0))),
    );
    (molecule, b) = molecule.addAtom(
      Atom(carbon, position: pageToModel(const Point2(14.4, 0))),
    );
    (molecule, methyl) = molecule.addAtom(
      Atom(carbon, position: pageToModel(const Point2(21.6, 12.47))),
    );
    (molecule, bond) = molecule.addBond(Bond(a, b, order: BondOrder.double));
    (molecule, _) = molecule.addBond(Bond(b, methyl));
    double offset(Point2 headAt) {
      final editor = editorWith(
        molecule,
        Arrow(
          pageToModel(const Point2(7.2, 0)),
          pageToModel(headAt),
        ).anchoring(ArrowPart.bond(bond), null),
      );
      relayOut(editor);
      return tailOf(editor).y;
    }

    const halfLine = AcsStyle.lineWidth / 2;
    const gap = AnchoredArrowLayout.bondGap;
    expect(
      offset(const Point2(7.2, 40)),
      closeTo(AcsStyle.bondSpacing + halfLine + gap, 1e-6),
    );
    expect(offset(const Point2(7.2, -40)), closeTo(-(halfLine + gap), 1e-6));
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

  test('onto an atom it comes in clear of a text before it, such as the + '
      'of a reagent', () {
    final parts = formaldehyde();
    Editor laidOut({required bool withText}) {
      final editor = Editor()
        ..load(
          Document(
            molecule: parts.molecule,
            arrows: {
              0: freeArrow().anchoring(
                ArrowPart.electron(parts.o, 0),
                ArrowPart.atom(parts.methane),
              ),
            },
            texts: {
              if (withText)
                0: TextItem(const [
                  TextRun('cat.'),
                ], position: pageToModel(const Point2(38, -2))),
            },
          ),
        );
      relayOut(editor);
      return editor;
    }

    final text = laidOut(withText: true);
    final (topLeft, bottomRight) = text.metrics.textBox(
      0,
      text.document.texts[0]!,
    );
    int samplesInBox(Editor editor) {
      final path = ArrowPath(editor.document.arrows[0]!);
      var inside = 0;
      for (var i = 0; i <= 200; i++) {
        final point = path.at(path.length * i / 200);
        if (point.x >= topLeft.x &&
            point.x <= bottomRight.x &&
            point.y >= topLeft.y &&
            point.y <= bottomRight.y) {
          inside++;
        }
      }
      return inside;
    }

    expect(samplesInBox(laidOut(withText: false)), greaterThan(0));
    expect(samplesInBox(text), 0);
  });

  test('from a bond onto its own atom it curves to the side clear of an '
      'arrow before it', () {
    // A phenol's O attacking the C=O of an acetyl ester, and the C–O to its
    // leaving O breaking onto that O.
    var molecule = Molecule();
    int add(ChemicalElement element, double x, double y, {double? pair}) {
      final int id;
      (molecule, id) = molecule.addAtom(
        Atom(
          element,
          position: Point2(x, y),
          electronPairs: [if (pair != null) ElectronPair(angle: pair)],
        ),
      );
      return id;
    }

    final ring = add(carbon, 5.0435, -4.8248);
    final phenolO = add(oxygen, 6.3425, -4.0748, pair: -75);
    final c93 = add(carbon, 11.2137, -5.4030);
    final c94 = add(carbon, 12.5128, -4.6530);
    final leaving = add(oxygen, 13.8118, -5.4030);
    final carbonyl = add(carbon, 15.1108, -4.6530);
    final methyl = add(carbon, 16.4099, -5.4030);
    final o98 = add(oxygen, 12.5128, -3.1530);
    final o99 = add(oxygen, 15.1108, -3.1530);
    for (final (a, b) in [
      (ring, phenolO),
      (c93, c94),
      (c94, leaving),
      (carbonyl, methyl),
    ]) {
      (molecule, _) = molecule.addBond(Bond(a, b));
    }
    final int breaking;
    (molecule, breaking) = molecule.addBond(Bond(leaving, carbonyl));
    (molecule, _) = molecule.addBond(
      Bond(c94, o98, order: BondOrder.double),
    );
    (molecule, _) = molecule.addBond(
      Bond(carbonyl, o99, order: BondOrder.double),
    );
    final attack = freeArrow().anchoring(
      ArrowPart.electron(phenolO, 0),
      ArrowPart.atom(carbonyl),
    );
    final breakingArrow = freeArrow().anchoring(
      ArrowPart.bond(breaking),
      ArrowPart.atom(leaving),
    );
    final editor = Editor();
    Document laidOut(Map<int, Arrow> arrows) => laidOutAnchoredArrows(
      Document(molecule: molecule, arrows: arrows),
      editor.metrics,
    );
    double apart(Arrow a, Arrow b) {
      final (pathA, pathB) = (ArrowPath(a), ArrowPath(b));
      var nearest = double.infinity;
      for (var i = 0; i <= 200; i++) {
        for (var j = 0; j <= 200; j++) {
          nearest = math.min(
            nearest,
            pathA
                .at(pathA.length * i / 200)
                .distanceTo(pathB.at(pathB.length * j / 200)),
          );
        }
      }
      return nearest;
    }

    final alone = laidOut({1: breakingArrow});
    final both = laidOut({0: attack, 1: breakingArrow});
    // On its own it would take the side the attacking arrow comes in on.
    expect(apart(both.arrows[0]!, alone.arrows[1]!), lessThan(1));
    expect(apart(both.arrows[0]!, both.arrows[1]!), greaterThan(2));
  });

  test('two arrows curving into the same corner are drawn a little smaller '
      'to give each other room, and laying out again changes nothing', () {
    // An ester's C–O breaking onto its O and an O⁻ pushing back into its
    // C=O, both curving into the V above the ester's O.
    var molecule = Molecule();
    int add(ChemicalElement element, double x, double y) {
      final int id;
      (molecule, id) = molecule.addAtom(Atom(element, position: Point2(x, y)));
      return id;
    }

    final c94 = add(carbon, 12.5128, -4.6530);
    final esterO = add(oxygen, 13.8118, -5.4030);
    final carbonyl = add(carbon, 15.1108, -4.6530);
    final methyl = add(carbon, 16.4099, -5.4030);
    final o99 = add(oxygen, 15.1108, -3.1530);
    (molecule, _) = molecule.addBond(Bond(c94, esterO));
    (molecule, _) = molecule.addBond(Bond(carbonyl, methyl));
    final int breaking;
    (molecule, breaking) = molecule.addBond(Bond(esterO, carbonyl));
    final int cO;
    (molecule, cO) = molecule.addBond(
      Bond(carbonyl, o99, order: BondOrder.double),
    );
    final arrows = {
      // Both on the side facing the other, the first as it is clear of a
      // phenol's O attacking the C=O.
      0: freeArrow()
          .anchoring(ArrowPart.bond(breaking), ArrowPart.atom(esterO))
          .copyWith(otherSide: true),
      1: freeArrow()
          .anchoring(ArrowPart.atom(o99), ArrowPart.bond(cO))
          .copyWith(otherSide: true),
    };
    final metrics = Editor().metrics;
    final both = laidOutAnchoredArrows(
      Document(molecule: molecule, arrows: arrows),
      metrics,
    );
    double gap(Arrow a, Arrow b) {
      final (pathA, pathB) = (ArrowPath(a), ArrowPath(b));
      var nearest = double.infinity;
      for (var i = 0; i <= 200; i++) {
        for (var j = 0; j <= 200; j++) {
          nearest = math.min(
            nearest,
            pathA
                .at(pathA.length * i / 200)
                .distanceTo(pathB.at(pathB.length * j / 200)),
          );
        }
      }
      return nearest;
    }

    for (final id in [0, 1]) {
      final alone = laidOutAnchoredArrows(
        Document(molecule: molecule, arrows: {id: arrows[id]!}),
        metrics,
      ).arrows[id]!;
      final shrunk = both.arrows[id]!;
      expect(shrunk.tailReach!, lessThan(alone.tailReach!));
      expect(shrunk.headReach!, lessThan(alone.headReach!));
      expect(shrunk.tailReach!, greaterThan(0.65 * alone.tailReach!));
    }
    expect(gap(both.arrows[0]!, both.arrows[1]!), greaterThan(2.4));
    expect(identical(laidOutAnchoredArrows(both, metrics), both), isTrue);
  });

  test('from a lone pair facing away across its own structure it loops '
      'round the structure where every shorter curve runs through it', () {
    // Ethyl acetate's C(=O)–CH₃ end, the carbonyl O above the chain with a
    // pair up and to the right, and an H⁺ well below the chain, as when
    // the O is protonated.
    var molecule = Molecule();
    final ids = <int>[];
    for (final (x, y) in const [
      (12.5128, 5.6316),
      (13.8118, 4.8816),
      (15.1108, 5.6316),
      (16.4099, 4.8816),
      (12.5128, 7.1316),
    ]) {
      final int id;
      (molecule, id) = molecule.addAtom(
        Atom(
          ids.length == 1 ? oxygen : carbon,
          position: Point2(x, y),
        ),
      );
      ids.add(id);
    }
    final int o;
    (molecule, o) = molecule.addAtom(
      Atom(
        oxygen,
        position: const Point2(15.1108, 7.1316),
        electronPairs: const [ElectronPair(angle: 41)],
      ),
    );
    final int h;
    (molecule, h) = molecule.addAtom(
      Atom(
        ChemicalElement.parse('H'),
        position: const Point2(11.284, 0.7304),
        charge: 1,
      ),
    );
    for (final (a, b) in [(0, 1), (1, 2), (2, 3)]) {
      (molecule, _) = molecule.addBond(Bond(ids[a], ids[b]));
    }
    (molecule, _) = molecule.addBond(
      Bond(ids[0], ids[4], order: BondOrder.double),
    );
    (molecule, _) = molecule.addBond(
      Bond(ids[2], o, order: BondOrder.double),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(ArrowPart.electron(o, 0), ArrowPart.atom(h)),
    );
    relayOut(editor);

    final path = ArrowPath(editor.document.arrows[0]!);
    for (final id in editor.molecule.bonds.keys) {
      final (from, to) = visibleBondEnds(
        editor.molecule,
        id,
        editor.metrics.widthOf,
      );
      for (var i = 0; i <= 400; i++) {
        final point = path.at(path.length * i / 400);
        expect(distanceToSegment(point, from, to), greaterThan(1));
      }
    }
    // It goes round the CH₃ end, a gap right of it.
    var right = double.negativeInfinity;
    for (var i = 0; i <= 400; i++) {
      right = math.max(right, path.at(path.length * i / 400).x);
    }
    expect(
      right,
      greaterThan(
        modelToPage(molecule.atoms[ids[3]]!.position).x +
            0.2 * AcsStyle.bondLength,
      ),
    );
  });

  test('from a lone pair it leaves along the pair even with its head almost '
      'straight behind it', () {
    final parts = formaldehyde();
    // Below the oxygen, a little to the right, so the arrow from the pair
    // above it turns nearly back along the line between its ends.
    final (molecule, below) = parts.molecule.addAtom(
      Atom(carbon, position: pageToModel(const Point2(20, 50))),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.electron(parts.o, 0),
        ArrowPart.atom(below),
      ),
    );
    relayOut(editor);

    final arrow = editor.document.arrows[0]!;
    expect(arrow.tailAngle.abs(), greaterThan(maxArrowAngle));
    expect(ArrowPath(arrow).directionAt(0).y, lessThan(-0.999));
  });

  test('a long one turning far keeps its handles within a bond length of '
      'its ends', () {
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
    final path = ArrowPath(arrow);
    expect(path.directionAt(0).y, lessThan(-0.99));
    expect(arrow.tailReach, isNotNull);
    final handles = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .toList();
    expect(handles, hasLength(2));
    for (final (handle, end) in [
      (handles[0], path.tail),
      (handles[1], path.head),
    ]) {
      expect(handle.centre.distanceTo(end), lessThan(14.4 + 1e-6));
      expect(handle.centre.distanceTo(end), greaterThan(6));
    }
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
    expect(path.tail.x, closeTo(bondMiddle(editor, parts.bond).x, 1e-6));
    final handles = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>();
    for (final handle in handles) {
      for (final end in [path.tail, path.head]) {
        expect(handle.centre.distanceTo(end), greaterThan(6));
      }
    }
  });

  test('onto the oxygen of an OH₂ from its bond\'s right, the head sits at '
      'the O, clear of the hydrogens, pointing into it', () {
    // A protonated hemiaminal, as before water leaves: its carbon at the
    // origin, the OH₂⁺ up to the right, an NH₂ up to the left and two
    // methyls below.
    var molecule = Molecule();
    final int c;
    final int o;
    final int n;
    final int bond;
    const oxygenAt = Point2(7.2, -12.47);
    (molecule, c) = molecule.addAtom(
      Atom(carbon, position: pageToModel(const Point2(0, 0))),
    );
    (molecule, o) = molecule.addAtom(
      Atom(oxygen, position: pageToModel(oxygenAt), charge: 1),
    );
    (molecule, bond) = molecule.addBond(Bond(c, o));
    (molecule, n) = molecule.addAtom(
      Atom(
        ChemicalElement.parse('N'),
        position: pageToModel(const Point2(-7.2, -12.47)),
      ),
    );
    (molecule, _) = molecule.addBond(Bond(c, n));
    for (final x in [-12.47, 12.47]) {
      final int methyl;
      (molecule, methyl) = molecule.addAtom(
        Atom(carbon, position: pageToModel(Point2(x, 7.2))),
      );
      (molecule, _) = molecule.addBond(Bond(c, methyl));
    }
    expect(molecule.hydrogenCount(o), 2);

    for (final otherSide in [false, true]) {
      final editor = editorWith(
        molecule,
        freeArrow()
            .anchoring(ArrowPart.bond(bond), ArrowPart.atom(o))
            .copyWith(otherSide: otherSide),
      );
      relayOut(editor);

      final head = headOf(editor);
      // The O is about 7 pt wide, and the H₂ reach 12 pt further right:
      // on either side the head stays by the O.
      expect(head.x, lessThan(oxygenAt.x + 7), reason: 'other: $otherSide');
      final path = ArrowPath(editor.document.arrows[0]!);
      final (_, direction) = path.endAt(path.length);
      expect(
        direction.dot((oxygenAt - head).unit),
        greaterThan(0.9),
        reason: 'other: $otherSide',
      );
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

  test('a C=O\'s arrow on a symmetric structure keeps its side wherever the '
      'structure is', () {
    // Acetone, its methyls labelled Me, where rounding errors once picked
    // the side afresh at nearly every step of a drag.
    double side(Point2 shift) {
      Atom at(ChemicalElement element, double x, double y, [String? alias]) =>
          Atom(element, position: Point2(x, y) + shift, alias: alias);
      var molecule = Molecule();
      final int left;
      final int c;
      final int right;
      final int o;
      final int bond;
      (molecule, left) = molecule.addAtom(
        at(carbon, -0.5141278481962921, -8.21472328626582, 'Me'),
      );
      (molecule, c) = molecule.addAtom(
        at(carbon, 0.7849102574803659, -7.464723286265818),
      );
      (molecule, right) = molecule.addAtom(
        at(carbon, 2.083948363157024, -8.21472328626582, 'Me'),
      );
      (molecule, o) = molecule.addAtom(
        at(oxygen, 0.7849102574803659, -5.964723286265818),
      );
      (molecule, _) = molecule.addBond(Bond(left, c));
      (molecule, _) = molecule.addBond(Bond(c, right));
      (molecule, bond) = molecule.addBond(
        Bond(c, o, order: BondOrder.double),
      );
      final editor = editorWith(
        molecule,
        freeArrow().anchoring(ArrowPart.bond(bond), ArrowPart.atom(o)),
      );
      relayOut(editor);
      final carbonAt = modelToPage(editor.molecule.atoms[c]!.position);
      return (tailOf(editor).x - carbonAt.x).sign;
    }

    final first = side(const Point2(0, 0));
    for (var i = 1; i < 100; i++) {
      expect(side(Point2(i * 0.0371, i * 0.0213)), first);
    }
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

  test('a shaping handle at a bond snaps its tangent square to the bond', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    );
    relayOut(editor);
    final handle = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first
        .centre;
    final at = tailOf(editor);
    final side = at.y.sign;
    // 7° off square to the level C=O.
    const off = 7 * math.pi / 180;
    final target = at + Point2(math.sin(off), side * math.cos(off)) * 12;
    const tail = (part: ArrowShapePart.tail, index: 0);

    editor
      ..startShapingArrow(0, tail, handle)
      ..shapeArrow(target)
      ..finishShapingArrow();

    final leaving = ArrowPath(editor.document.arrows[0]!).directionAt(0);
    expect(leaving.x.abs(), lessThan(1e-3));
    expect(leaving.y.sign, side);

    final snapped = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first
        .centre;
    editor
      ..snaps = false
      ..startShapingArrow(0, tail, snapped)
      ..shapeArrow(target)
      ..finishShapingArrow();
    expect(
      ArrowPath(editor.document.arrows[0]!).directionAt(0).x,
      greaterThan(0.05),
    );
  });

  test('a shaping handle turns an anchored end far round to the other side, '
      'where it is dragged', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    )..snaps = false;
    relayOut(editor);
    final op = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first;
    final chord = (headOf(editor) - tailOf(editor)).unit;
    final side = chord.cross(op.centre - op.end).sign;
    // 130° from the line between the ends, on the side it doesn't bulge to,
    // more than half a turn from ChemKova's own way.
    final turn = -side * 130 * math.pi / 180;
    final away = Point2(
      chord.x * math.cos(turn) - chord.y * math.sin(turn),
      chord.x * math.sin(turn) + chord.y * math.cos(turn),
    );
    final target = op.end + away * 10;
    const tail = (part: ArrowShapePart.tail, index: 0);

    editor
      ..startShapingArrow(0, tail, op.centre)
      ..shapeArrow(target)
      ..finishShapingArrow();

    // Leaving the bond's other side now, its tail moved there, and
    // towards where the handle was dropped, which lies further round than
    // 130° from the moved tail, as an anchored end may turn up to
    // [maxAnchoredArrowAngle].
    final path = ArrowPath(editor.document.arrows[0]!);
    final leaving = path.directionAt(0);
    final towards = (target - path.tail).unit;
    expect(
      math.atan2(towards.cross(leaving), towards.dot(leaving)).abs(),
      lessThan(0.02),
    );
    expect(
      chord.cross(path.tail - bondMiddle(editor, parts.bond)).sign,
      -side,
    );
    // More than half a turn from ChemKova's way, it's kept as the turn the
    // other way round, as files only take turns under half a turn.
    expect(editor.document.arrows[0]!.tailTurn.abs(), lessThan(math.pi));
  });

  test('a turned head moves round its atom, still pointing at it', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    )..snaps = false;
    relayOut(editor);
    final op = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .toList()[1];
    final arm = op.centre - op.end;
    // Across the arm, towards the tail, so the head turns round the atom
    // gently; turned the other way it hooks in nearly square to the line
    // between the ends, and the arrowhead, drawn along the last head
    // length, then points past the atom.
    var aside = Point2(-arm.y, arm.x) * 0.7;
    if (aside.x > 0) aside = aside * -1;
    const head = (part: ArrowShapePart.head, index: 0);

    editor
      ..startShapingArrow(0, head, op.centre)
      ..shapeArrow(op.end + arm + aside)
      ..finishShapingArrow();

    final path = ArrowPath(editor.document.arrows[0]!);
    expect(path.head.distanceTo(op.end), greaterThan(1));
    final (_, arriving) = path.endAt(path.length);
    final towards = (const Point2(60, 0) - path.head).unit;
    expect(arriving.dot(towards), closeTo(1, 5e-3));
    // Its handle moved round with it, so it's still where it was dropped.
    final handle = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .toList()[1]
        .centre;
    expect(handle.distanceTo(op.end + arm + aside), lessThan(0.1));
  });

  test('a turned end keeps ChemKova\'s reach', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    )..snaps = false;
    relayOut(editor);
    final op = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first;
    final arm = op.centre - op.end;
    final aside = Point2(-arm.y, arm.x) * 0.5;
    final target = op.end + (arm + aside).unit * arm.length;
    const tail = (part: ArrowShapePart.tail, index: 0);

    editor
      ..startShapingArrow(0, tail, op.centre)
      ..shapeArrow(target)
      ..finishShapingArrow();

    final arrow = editor.document.arrows[0]!;
    expect(arrow.tailTurn, isNot(0));
    expect(arrow.tailStretch, closeTo(1, 1e-9));
    final handle = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .first
        .centre;
    // Turned ends are placed again, which settles the head a little further
    // round its label, so the line between the ends turns a little.
    expect(handle.distanceTo(target), lessThan(0.05));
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

  test('reversing an arrow from a lone pair keeps its curve, its head now '
      'arriving at the pair', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(ArrowPart.electron(parts.o, 0), null),
    );
    relayOut(editor);
    // The free head turned by hand, as in a drawn mechanism.
    final handle = editor
        .highlighting(arrowId: 0, shapesArrow: true)
        .whereType<ArrowShapeHandleOp>()
        .last
        .centre;
    const head = (part: ArrowShapePart.head, index: 0);
    editor
      ..startShapingArrow(0, head, handle)
      ..shapeArrow(handle + const Point2(-6, 10))
      ..finishShapingArrow();
    expect(editor.document.arrows[0]!.headTurn, isNot(0));
    final shaped = ArrowPath(editor.document.arrows[0]!);

    editor.reverseArrow(0);

    final arrow = editor.document.arrows[0]!;
    expect(arrow.headPart, ArrowPart.electron(parts.o, 0));
    expect(arrow.tailPart, isNull);
    final reversed = ArrowPath(arrow);
    expect(reversed.length, closeTo(shaped.length, 1e-6));
    for (var i = 0; i <= 10; i++) {
      final s = shaped.length * i / 10;
      expect(
        reversed.at(shaped.length - s).distanceTo(shaped.at(s)),
        lessThan(1e-6),
      );
    }
    expect(editor.canTurnArrowOver(0), isFalse);
  });

  test('an end joining a whole structure follows it, while the other end '
      'stays anchored', () {
    final parts = formaldehyde();
    Point2 headWithMethaneAt(Point2 at) {
      final molecule = parts.molecule.replaceAtom(
        parts.methane,
        Atom(carbon, position: pageToModel(at)),
      );
      final editor = editorWith(
        molecule,
        Arrow(
          pageToModel(const Point2(30, 30)),
          pageToModel(const Point2(50, 30)),
          toItems: [ItemRef.atom(parts.methane)],
        ).anchoring(ArrowPart.electron(parts.o, 0), null),
      );
      relayOut(editor);
      final arrow = editor.document.arrows[0]!;
      expect(arrow.tailPart, ArrowPart.electron(parts.o, 0));
      expect(arrow.toAtom, parts.methane);
      return headOf(editor);
    }

    const near = Point2(60, 0);
    const moved = Point2(60, 40);
    final before = headWithMethaneAt(near);
    final after = headWithMethaneAt(moved);

    // The reaction's gap clear of CH₄'s label, measured from its carbon.
    expect(before.distanceTo(near), lessThan(30));
    expect(after.distanceTo(moved), lessThan(30));
    expect(after.y - before.y, greaterThan(20));
  });

  test('an anchored arrow\'s free end joins no item at its own structure', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(ArrowPart.bond(parts.bond), null),
    );
    relayOut(editor);
    final head = headOf(editor);

    drag(editor, head, const Point2(7.2, -20));

    expect(editor.document.arrows[0]!.to, isNull);
  });

  test('A over a bond starts a mechanism arrow anchored to it, its head '
      'free beside it', () {
    final parts = formaldehyde();
    final editor = Editor()..load(Document(molecule: parts.molecule));

    editor.hover(const Point2(7.2, 0));
    expect(editor.addMechanismArrowAtPointer(), isTrue);

    final arrow = editor.document.arrows.values.single;
    expect(arrow.tailPart, ArrowPart.bond(parts.bond));
    expect(arrow.headPart, isNull);
    expect(arrow.kind, ArrowKind.reaction);
    expect(arrow.isStraight, isFalse);
    final head = modelToPage(arrow.head);
    expect(head.distanceTo(const Point2(7.2, 0)), greaterThan(10));

    editor.undo();
    expect(editor.document.arrows, isEmpty);
  });

  test('A over empty canvas starts no mechanism arrow, over an atom one '
      'anchored to it, curving away from its bonds', () {
    final parts = formaldehyde();
    final editor = Editor()..load(Document(molecule: parts.molecule));

    editor.hover(const Point2(30, 40));
    expect(editor.addMechanismArrowAtPointer(), isFalse);
    expect(editor.document.arrows, isEmpty);

    editor.hover(const Point2(0, 0));
    expect(editor.addMechanismArrowAtPointer(), isTrue);
    final arrow = editor.document.arrows.values.single;
    expect(arrow.tailPart, ArrowPart.atom(parts.c));
    expect(arrow.headPart, isNull);
    expect(arrow.isStraight, isFalse);
    // Away from the C=O, which runs right from the carbon.
    expect(modelToPage(arrow.head).x, lessThan(0));
  });

  test('a head dropped on a lone pair anchors to the pair and arrives along '
      'it', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(ArrowPart.bond(parts.bond), null),
    );
    relayOut(editor);
    final pair = electronMarkShapes(
      marksOf(editor.molecule, parts.o, editor.metrics).marks!,
      editor.metrics.widthOf,
    ).single.centre;

    drag(editor, headOf(editor), pair);

    expect(
      editor.document.arrows[0]!.headPart,
      ArrowPart.electron(parts.o, 0),
    );
    expect(
      headOf(editor).distanceTo(pair),
      closeTo(AnchoredArrowLayout.markGap, 1e-6),
    );
    expect(headOf(editor).y, lessThan(pair.y));
    expect(arrivingOf(editor).distanceTo(const Point2(0, 1)), lessThan(1e-9));
  });

  test('a head dropped on a charge anchors to the charge, as a tail does', () {
    final parts = formaldehyde();
    final molecule = parts.molecule.replaceAtom(
      parts.methane,
      Atom(carbon, position: pageToModel(const Point2(60, 0)), charge: 1),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(ArrowPart.bond(parts.bond), null),
    );
    relayOut(editor);
    final marks = marksOf(editor.molecule, parts.methane, editor.metrics);
    final centre = chargeShape(marks.charge!, editor.metrics.widthOf).centre;

    drag(editor, headOf(editor), centre);

    expect(
      editor.document.arrows[0]!.headPart,
      ArrowPart.charge(parts.methane),
    );
    expect(headOf(editor).distanceTo(centre), lessThan(10));
    expect(headOf(editor).distanceTo(centre), greaterThan(2));
  });

  test('reversing an arrow from a C=O onto its oxygen keeps its curve, now '
      'from the oxygen into the bond', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.o),
      ),
    );
    relayOut(editor);
    final shaped = ArrowPath(editor.document.arrows[0]!);

    editor.reverseArrow(0);

    final arrow = editor.document.arrows[0]!;
    expect(arrow.tailPart, ArrowPart.atom(parts.o));
    expect(arrow.headPart, ArrowPart.bond(parts.bond));
    final reversed = ArrowPath(arrow);
    expect(reversed.length, closeTo(shaped.length, 1e-6));
    for (var i = 0; i <= 10; i++) {
      final s = shaped.length * i / 10;
      expect(
        reversed.at(shaped.length - s).distanceTo(shaped.at(s)),
        lessThan(1e-6),
      );
    }
  });

  test('A again over a part anchors the head of the arrow A just started '
      'there, once, and not after another change', () {
    final parts = formaldehyde();
    final editor = Editor()..load(Document(molecule: parts.molecule));
    editor.hover(const Point2(7.2, 0));
    expect(editor.addMechanismArrowAtPointer(), isTrue);

    // Over nothing a head anchors to, nothing happens.
    editor.hover(const Point2(30, 40));
    expect(editor.anchorOpenArrowAtPointer(), isFalse);

    editor.hover(const Point2(60, 0));
    expect(editor.anchorOpenArrowAtPointer(), isTrue);
    final arrow = editor.document.arrows.values.single;
    expect(arrow.tailPart, ArrowPart.bond(parts.bond));
    expect(arrow.headPart, ArrowPart.atom(parts.methane));
    expect(headOf(editor).distanceTo(const Point2(60, 0)), lessThan(20));

    // Anchored, it's open no longer.
    editor.hover(const Point2(14.4, 0));
    expect(editor.anchorOpenArrowAtPointer(), isFalse);
    expect(editor.document.arrows.values.single.headPart, arrow.headPart);

    // One undo step, back to the free head, open again for the right part,
    // under the pointer once it has moved, as undoing clears the hover.
    editor.undo();
    expect(editor.document.arrows.values.single.headPart, isNull);
    expect(editor.document.arrows, hasLength(1));
    editor.hover(const Point2(14.4, 0));
    expect(editor.anchorOpenArrowAtPointer(), isTrue);
    expect(
      editor.document.arrows.values.single.headPart,
      ArrowPart.atom(parts.o),
    );

    // Another change in between leaves the head free.
    final again = Editor()..load(Document(molecule: parts.molecule));
    again.hover(const Point2(7.2, 0));
    expect(again.addMechanismArrowAtPointer(), isTrue);
    final id = again.document.arrows.keys.single;
    again.setArrowKind(id, ArrowKind.fishhook);
    again.hover(const Point2(60, 0));
    expect(again.anchorOpenArrowAtPointer(), isFalse);
    expect(again.document.arrows[id]!.headPart, isNull);
  });

  test('a mechanism arrow from a radical electron is a fishhook, from a lone '
      'pair a full-headed arrow', () {
    final parts = formaldehyde();
    final molecule = parts.molecule.replaceAtom(
      parts.methane,
      Atom(
        carbon,
        position: pageToModel(const Point2(60, 0)),
        radical: Radical.doublet,
      ),
    );
    final editor = Editor()..load(Document(molecule: molecule));
    final document = editor.document;

    final fromRadical = mechanismArrowFrom(
      document,
      ArrowPart.electron(parts.methane, 0),
      editor.metrics,
    )!;
    final fromPair = mechanismArrowFrom(
      document,
      ArrowPart.electron(parts.o, 0),
      editor.metrics,
    )!;

    expect(fromRadical.kind, ArrowKind.fishhook);
    expect(fromRadical.tailPart, ArrowPart.electron(parts.methane, 0));
    expect(fromPair.kind, ArrowKind.reaction);
    // It leaves the pair above the oxygen upward, then curves.
    expect(ArrowPath(fromPair).directionAt(0).y, lessThan(-0.99));
    expect(fromPair.isStraight, isFalse);
  });

  test('a head onto a radical\'s atom from the side of its dot lands beyond '
      'the dot, pointing into it, rather than on it', () {
    final parts = formaldehyde();
    Atom methylRadical(Point2 at, double angle) => Atom(
      carbon,
      position: pageToModel(at),
      radical: Radical.doublet,
      radicalAngles: [angle],
    );
    // The lower radical's electron points left, the upper one's down, at
    // the arrow coming straight up from below.
    var molecule = parts.molecule.replaceAtom(
      parts.methane,
      methylRadical(const Point2(60, 0), 180),
    );
    final int top;
    (molecule, top) = molecule.addAtom(
      methylRadical(const Point2(60, -40), 270),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.electron(parts.methane, 0),
        ArrowPart.atom(top),
      ),
    );
    relayOut(editor);

    final dot = electronMarkShapes(
      marksOf(editor.molecule, top, editor.metrics).marks!,
      editor.metrics.widthOf,
    ).single.centre;
    final path = ArrowPath(editor.document.arrows[0]!);
    expect(path.head.y, greaterThan(dot.y));
    expect(
      path.head.distanceTo(dot),
      closeTo(AnchoredArrowLayout.markGap, 1e-6),
    );
    // It arrives along the dot's direction, straight up.
    expect(path.directionAt(path.length).y, lessThan(-0.999));
    final (_, arriving) = path.endAt(path.length);
    expect(arriving.y, lessThan(-0.95));
  });

  test('a head onto an atom arrives level when the line between the ends '
      'is nearly so, and turned upright by hand arrives upright', () {
    final parts = formaldehyde();
    const centre = Point2(100, 0);
    final molecule = parts.molecule.replaceAtom(
      parts.methane,
      Atom(carbon, position: pageToModel(centre)),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.electron(parts.o, 0),
        ArrowPart.atom(parts.methane),
      ),
    )..snaps = true;
    relayOut(editor);

    // Leaving the pair straight up, it comes in along the line between its
    // ends, a few degrees off level as they sit at different heights, put
    // exactly level.
    final own = arrivingOf(editor);
    expect(own.y.abs(), lessThan(1e-9));
    expect(own.x, greaterThan(0));
    expect(headOf(editor).y, closeTo(0, 1e-9));

    editor
      ..startShapingArrow(0, headHandle, headHandleOf(editor))
      ..shapeArrow(centre + const Point2(0, -22))
      ..finishShapingArrow();

    expect(arrivingOf(editor).x.abs(), lessThan(1e-9));
    expect(editor.document.arrows[0]!.headTurn, isNot(0));
  });

  test('from a lone pair facing away from the atom its head is at, it '
      'leaves along the pair with a short tangent and arrives straight at '
      'the atom, upright, rather than mirroring the tail', () {
    // A hemiaminal's carbon at the origin, its OH up to the right with a
    // pair at the label's upper left, facing away from the carbon, an NH₂
    // up to the left and two methyls below.
    var molecule = Molecule();
    final int c;
    final int o;
    (molecule, c) = molecule.addAtom(
      Atom(carbon, position: pageToModel(const Point2(0, 0))),
    );
    (molecule, o) = molecule.addAtom(
      Atom(
        oxygen,
        position: pageToModel(const Point2(7.2, -12.47)),
        electronPairs: const [ElectronPair(angle: 125)],
      ),
    );
    (molecule, _) = molecule.addBond(Bond(c, o));
    final int n;
    (molecule, n) = molecule.addAtom(
      Atom(
        ChemicalElement.parse('N'),
        position: pageToModel(const Point2(-7.2, -12.47)),
      ),
    );
    (molecule, _) = molecule.addBond(Bond(c, n));
    for (final x in [-12.47, 12.47]) {
      final int methyl;
      (molecule, methyl) = molecule.addAtom(
        Atom(carbon, position: pageToModel(Point2(x, 7.2))),
      );
      (molecule, _) = molecule.addBond(Bond(c, methyl));
    }
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(ArrowPart.electron(o, 0), ArrowPart.atom(c)),
    );
    relayOut(editor);

    final arrow = editor.document.arrows[0]!;
    // The pair lies along the outline of OH, so it faces a little steeper
    // than its 125° from the atom.
    final out = unitAt(
      electronMarkShapes(
        editor.drawing.whereType<ElectronMarksOp>().single,
        editor.spanWidth,
      ).single.direction,
    );
    expect(out.x, lessThan(0));
    expect(out.y, lessThan(0));
    expect(leavingOf(editor).distanceTo(out), lessThan(1e-9));
    expect(arrivingOf(editor).distanceTo(const Point2(0, 1)), lessThan(1e-9));
    expect(headOf(editor).x, closeTo(0, 1e-9));
    expect(headOf(editor).y, lessThan(0));
    expect(arrow.headAngle.abs(), lessThan(arrow.tailAngle.abs() - 1));
    // The tail's tangent is the short one, the head's the long one.
    final tail = tailOf(editor);
    expect(
      tailHandleOf(editor).distanceTo(tail),
      lessThan(headHandleOf(editor).distanceTo(headOf(editor))),
    );
    expect(tailHandleOf(editor).distanceTo(tail), lessThan(11));
    // It stays between the NH₂ and the C–O bond, over neither.
    final path = ArrowPath(arrow);
    for (final point in path.points(0, path.length)) {
      expect(point.x, greaterThan(-3));
      expect(point.x, lessThan(5));
    }
    expect(editor.canTurnArrowOver(0), isFalse);
  });

  test('from a bond onto an atom it leaves square to the bond and arrives '
      'straight at the atom, and Other Side takes the bond\'s other side', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    );
    relayOut(editor);

    expect(leavingOf(editor).x.abs(), lessThan(1e-9));
    expect(arrivingOf(editor).distanceTo(const Point2(1, 0)), lessThan(1e-9));
    final side = tailOf(editor).y.sign;
    expect(editor.canTurnArrowOver(0), isTrue);

    editor.turnArrowOver(0);

    expect(tailOf(editor).y.sign, -side);
    expect(arrivingOf(editor).distanceTo(const Point2(1, 0)), lessThan(1e-9));
  });

  test('from a lone pair onto a bond it leaves along the pair and arrives '
      'square to the bond, from the side Other Side switches', () {
    final parts = formaldehyde();
    // An ethane up to the right, its bond level, so the arrow from the
    // pair rises to it and square to it from below is the way on.
    var molecule = parts.molecule;
    final int a;
    final int b;
    final int bond;
    (molecule, a) = molecule.addAtom(
      Atom(carbon, position: pageToModel(const Point2(60, -30))),
    );
    (molecule, b) = molecule.addAtom(
      Atom(carbon, position: pageToModel(const Point2(74.4, -30))),
    );
    (molecule, bond) = molecule.addBond(Bond(a, b));
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.electron(parts.o, 0),
        ArrowPart.bond(bond),
      ),
    );
    relayOut(editor);

    expect(leavingOf(editor).y, lessThan(-0.999));
    expect(arrivingOf(editor).x.abs(), lessThan(1e-9));
    expect(arrivingOf(editor).y, lessThan(0));
    expect(headOf(editor).y, greaterThan(-30));
    expect(editor.canTurnArrowOver(0), isTrue);

    editor.turnArrowOver(0);

    expect(leavingOf(editor).y, lessThan(-0.999));
    expect(arrivingOf(editor).y, greaterThan(0));
    expect(headOf(editor).y, lessThan(-30));
  });

  test('a head turned round a labelled atom turns about the atom, its '
      'handle under the pointer', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    )..snaps = false;
    relayOut(editor);
    // The methane is drawn as CH₄, a wide label the head moves far round.
    const centre = Point2(60, 0);
    final before = headOf(editor);
    // Up and to the left of the CH₄, where the arrow is to come in from.
    final target = centre + unitAt(-140 * math.pi / 180) * 22;

    editor
      ..startShapingArrow(0, headHandle, headHandleOf(editor))
      ..shapeArrow(target)
      ..finishShapingArrow();

    expect(headOf(editor).distanceTo(before), greaterThan(1));
    final way = (centre - target).unit;
    expect(arrivingOf(editor).distanceTo(way), lessThan(1e-6));
    expect((centre - headOf(editor)).unit.distanceTo(way), lessThan(1e-6));
    expect(headHandleOf(editor).distanceTo(target), lessThan(1e-4));
  });

  test('a head snaps upright onto the atom it points at, judged from the '
      'atom, and otherwise follows the pointer exactly', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    )..snaps = true;
    relayOut(editor);
    const centre = Point2(60, 0);
    Point2 above(double degreesOff) {
      final off = degreesOff * math.pi / 180;
      return centre + Point2(math.sin(off), -math.cos(off)) * 22;
    }

    editor
      ..startShapingArrow(0, headHandle, headHandleOf(editor))
      ..shapeArrow(above(4))
      ..finishShapingArrow();
    expect(arrivingOf(editor).x.abs(), lessThan(1e-9));
    expect(headOf(editor).x, closeTo(60, 1e-6));
    expect(headOf(editor).y, lessThan(-3));

    editor
      ..startShapingArrow(0, headHandle, headHandleOf(editor))
      ..shapeArrow(above(6))
      ..finishShapingArrow();
    final way = (centre - above(6)).unit;
    expect(arrivingOf(editor).distanceTo(way), lessThan(1e-6));
    expect(headHandleOf(editor).distanceTo(above(6)), lessThan(1e-4));
  });

  test('an arrow leaves a lone pair exactly along it, and its tail handle '
      'snaps along the pair', () {
    final parts = formaldehyde();
    final molecule = parts.molecule.replaceAtom(
      parts.o,
      Atom(
        oxygen,
        position: pageToModel(const Point2(14.4, 0)),
        electronPairs: const [ElectronPair(angle: 60)],
      ),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.electron(parts.o, 0),
        ArrowPart.atom(parts.methane),
      ),
    );
    relayOut(editor);
    final out = unitAt(-60 * math.pi / 180);
    expect(leavingOf(editor).distanceTo(out), lessThan(1e-9));
    final end = tailOf(editor);
    // 7° off the pair's direction.
    final target = end + turnedOnPage(out, 7 * math.pi / 180) * 12;

    editor
      ..startShapingArrow(0, tailHandle, tailHandleOf(editor))
      ..shapeArrow(target)
      ..finishShapingArrow();
    expect(editor.document.arrows[0]!.tailTurn, 0);
    expect(leavingOf(editor).distanceTo(out), lessThan(1e-9));
    expect(tailOf(editor).distanceTo(end), lessThan(1e-9));
    expect(tailHandleOf(editor).distanceTo(end), closeTo(12, 1e-6));

    editor
      ..snaps = false
      ..startShapingArrow(0, tailHandle, tailHandleOf(editor))
      ..shapeArrow(target)
      ..finishShapingArrow();
    final leaving = leavingOf(editor);
    expect(
      math.atan2(out.cross(leaving), out.dot(leaving)),
      closeTo(7 * math.pi / 180, 1e-6),
    );
    expect(tailHandleOf(editor).distanceTo(target), lessThan(1e-6));
  });

  test('dragged behind its end after turning round the front, a handle '
      'stays at the limit it came from', () {
    final parts = formaldehyde();
    final editor = editorWith(
      parts.molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    )..snaps = false;
    relayOut(editor);
    const centre = Point2(60, 0);
    Point2 chord() => (headOf(editor) - tailOf(editor)).unit;
    final side = chord().cross(arrivingOf(editor)).sign;

    editor.startShapingArrow(0, headHandle, headHandleOf(editor));
    // Round the front to the other side, then on nearly straight back
    // behind the head, further than an anchored end can turn.
    for (final degrees in [90, 150, 170, 178]) {
      final arriving = turnedOnPage(chord(), -side * degrees * math.pi / 180);
      editor.shapeArrow(centre - arriving * 20);
    }
    editor.finishShapingArrow();

    final arriving = arrivingOf(editor);
    expect(chord().cross(arriving).sign, -side);
    expect(
      math.acos(chord().dot(arriving).clamp(-1.0, 1.0)),
      closeTo(maxAnchoredArrowAngle, 1e-6),
    );
  });

  test('a tangent at a slanted bond snaps square to the bond and never '
      'level or upright', () {
    final parts = formaldehyde();
    // The C=O rising at 60°, so square to it is 30° off upright.
    final molecule = parts.molecule.replaceAtom(
      parts.o,
      Atom(
        oxygen,
        position: pageToModel(Point2(7.2, -7.2 * math.sqrt(3))),
        electronPairs: const [ElectronPair(angle: 150)],
      ),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.methane),
      ),
    )..snaps = true;
    relayOut(editor);
    final along = Point2(0.5, -math.sqrt(3) / 2);
    final normal = along.perpendicular;
    final middle = bondMiddle(editor, parts.bond);

    // 8° off straight down, below the bond, where the tail beside the bond
    // stands about 2 pt right of its middle: not snapped upright, the
    // tangent through the pointer from the tail.
    const off8 = 8 * math.pi / 180;
    final target = middle + Point2(math.sin(off8), math.cos(off8)) * 30;
    editor
      ..startShapingArrow(0, tailHandle, tailHandleOf(editor))
      ..shapeArrow(target)
      ..finishShapingArrow();
    final towards = (target - tailOf(editor)).unit;
    expect(leavingOf(editor).distanceTo(towards), lessThan(1e-6));
    expect(leavingOf(editor).x, greaterThan(0.04));

    // 8° off square: snapped square.
    final off = turnedOnPage(normal, 8 * math.pi / 180);
    editor
      ..startShapingArrow(0, tailHandle, tailHandleOf(editor))
      ..shapeArrow(middle + off * 12)
      ..finishShapingArrow();
    final leaving = leavingOf(editor);
    expect(leaving.dot(along).abs(), lessThan(1e-9));
    expect(leaving.dot(normal), greaterThan(0));
  });

  test('a head where a new bond forms snaps square to the line between its '
      'atoms, the bond\'s direction to be, and never level or upright', () {
    final parts = formaldehyde();
    // The methane up and to the right of the O, so the line between them
    // slants, and square to it is well off upright.
    const methaneAt = Point2(50, -20);
    final molecule = parts.molecule.replaceAtom(
      parts.methane,
      Atom(carbon, position: pageToModel(methaneAt)),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.newBond(parts.o, parts.methane),
      ),
    )..snaps = true;
    relayOut(editor);
    final along = (methaneAt - const Point2(14.4, 0)).unit;
    final normal = along.perpendicular;
    final middle = (methaneAt + const Point2(14.4, 0)) * 0.5;

    // 4° off straight up into the line from below: not snapped upright,
    // the tangent through the pointer from the head beside the line.
    const off4 = 4 * math.pi / 180;
    final below = middle + Point2(math.sin(off4), math.cos(off4)) * 30;
    editor
      ..startShapingArrow(0, headHandle, headHandleOf(editor))
      ..shapeArrow(below)
      ..finishShapingArrow();
    final towards = (headOf(editor) - below).unit;
    expect(arrivingOf(editor).distanceTo(towards), lessThan(1e-6));
    expect(arrivingOf(editor).x.abs(), greaterThan(0.02));

    // 8° off square: snapped square.
    final off = turnedOnPage(normal, 8 * math.pi / 180);
    editor
      ..startShapingArrow(0, headHandle, headHandleOf(editor))
      ..shapeArrow(middle + off * 12)
      ..finishShapingArrow();
    final arriving = arrivingOf(editor);
    expect(arriving.dot(along).abs(), lessThan(1e-9));
    expect(arriving.dot(normal), lessThan(0));
  });

  test('turning one end leaves the other\'s way as it is, so a tail square '
      'to its bond stays square while the head is turned upright', () {
    final parts = formaldehyde();
    // The C=O rising at 60° and the arrow from it onto its own oxygen, a
    // short one, so turning the head swings the line between the ends.
    final o = Point2(7.2, -7.2 * math.sqrt(3));
    final molecule = parts.molecule.replaceAtom(
      parts.o,
      Atom(oxygen, position: pageToModel(o)),
    );
    final editor = editorWith(
      molecule,
      freeArrow().anchoring(
        ArrowPart.bond(parts.bond),
        ArrowPart.atom(parts.o),
      ),
    )..snaps = true;
    relayOut(editor);
    final along = Point2(0.5, -math.sqrt(3) / 2);
    final leaving = leavingOf(editor);
    expect(leaving.dot(along).abs(), lessThan(1e-9));
    final tail = tailOf(editor);
    final tailHandleBefore = tailHandleOf(editor);

    editor
      ..startShapingArrow(0, headHandle, headHandleOf(editor))
      ..shapeArrow(o + const Point2(0, 24))
      ..finishShapingArrow();

    expect(editor.document.arrows[0]!.headTurn, isNot(0));
    expect(arrivingOf(editor).distanceTo(const Point2(0, -1)), lessThan(1e-9));
    expect(leavingOf(editor).distanceTo(leaving), lessThan(1e-9));
    expect(tailOf(editor).distanceTo(tail), lessThan(1e-9));
    expect(tailHandleOf(editor).distanceTo(tailHandleBefore), lessThan(1e-6));

    // Snapped square again from 5° off, the tail is where it was.
    final target = tail + turnedOnPage(leaving, 5 * math.pi / 180) * 11.52;
    editor
      ..startShapingArrow(0, tailHandle, tailHandleOf(editor))
      ..shapeArrow(target)
      ..finishShapingArrow();
    expect(editor.document.arrows[0]!.tailTurn, 0);
    expect(leavingOf(editor).distanceTo(leaving), lessThan(1e-9));
    expect(tailHandleOf(editor).distanceTo(tailHandleBefore), lessThan(1e-6));
  });
}

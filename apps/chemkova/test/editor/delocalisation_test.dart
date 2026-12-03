// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/charge_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova/src/editor/ring_template.dart';
import 'package:chemkova/src/editor/warnings.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

final benzene = addRing(
  Molecule(),
  const RingTemplate(6, unsaturated: true),
  const RingTarget.space(Point2(0, 0)),
);

List<int> ringOf(Molecule molecule) => findRings(molecule).single;

/// The allyl cation, bent at its middle atom, which is above the others.
Molecule allylCation() {
  final step = modelBondLength * math.cos(math.pi / 6);
  final rise = modelBondLength / 2;
  return Molecule(
    atoms: {
      0: Atom(carbon, position: const Point2(0, 0)),
      1: Atom(carbon, position: Point2(step, rise)),
      2: Atom(carbon, position: Point2(2 * step, 0), charge: 1),
    },
    bonds: {
      0: const Bond(0, 1, order: BondOrder.double),
      1: const Bond(1, 2),
    },
  );
}

Iterable<LineOp> linesOf(List<DrawOp> ops) => ops.whereType<LineOp>();

void main() {
  group('renderer', () {
    test('draws a circled ring with single lines and a circle', () {
      final circled = delocalise(benzene, benzene.bonds.keys);
      final ops = renderMolecule(circled);
      expect(linesOf(ops), hasLength(6));
      final circle = ops.whereType<CircleOp>().single;
      final corner = modelToPage(circled.atoms.values.first.position);
      final inside = corner.distanceTo(circle.centre) * math.cos(math.pi / 6);
      expect(circle.radius, closeTo(inside * 0.65, 1e-6));
    });

    test('draws a Kekulé ring with double bonds and no circle', () {
      final ops = renderMolecule(benzene);
      expect(linesOf(ops), hasLength(9));
      expect(ops.whereType<CircleOp>(), isEmpty);
    });

    test('draws an allyl cation with a curve inside its bend', () {
      final allyl = delocalise(allylCation(), [0, 1]);
      final ops = renderMolecule(allyl);
      final bonds = [
        for (final line in linesOf(ops))
          if (lengthOf(line) > AcsStyle.bondLength / 2) line,
      ];
      expect(bonds, hasLength(2));
      final dashes = [
        for (final line in linesOf(ops))
          if (lengthOf(line) < AcsStyle.hashSpacing) line,
      ];
      expect(dashes.length, greaterThan(5));
      // Inside the bend, below the middle atom on the page, as it's the
      // highest, and a bond spacing from the nearer bond, as a double bond's
      // inner line is, which takes it a little below the ends. Its rounded
      // corner cuts further in, to about 1.5 spacings.
      final middle = modelToPage(allyl.atoms[1]!.position);
      // Its charge goes inside the curve, below the middle atom.
      final charge = ops.whereType<ChargeOp>().single.at!;
      expect(charge.x, closeTo(middle.x, 0.01));
      expect(charge.y, greaterThan(middle.y + 2 * AcsStyle.bondSpacing));
      final ends = [
        for (final id in [0, 2]) modelToPage(allyl.atoms[id]!.position),
      ];
      for (final dash in dashes) {
        expect(dash.from.y, greaterThan(middle.y));
        final distance = math.min(
          distanceToSegment(dash.from, ends[0], middle),
          distanceToSegment(dash.from, middle, ends[1]),
        );
        expect(
          distance,
          inInclusiveRange(
            0.9 * AcsStyle.bondSpacing,
            1.7 * AcsStyle.bondSpacing,
          ),
        );
      }
    });

    test('draws a cyclohexadienyl cation with an arc', () {
      final ring = ringOf(benzene);
      final bonds = ringBonds(benzene, ring);
      // An electrophile's attack leaves the ring's first atom sp3 and the
      // cation on its last.
      var wheland = benzene;
      for (final (i, id) in bonds.indexed) {
        final bond = benzene.bonds[id]!;
        wheland = wheland.replaceBond(
          id,
          Bond(
            bond.begin,
            bond.end,
            order: i == 1 || i == 3 ? BondOrder.double : BondOrder.single,
          ),
        );
      }
      final cation = ring.last;
      wheland = wheland.replaceAtom(
        cation,
        Atom(carbon, position: wheland.atoms[cation]!.position, charge: 1),
      );
      final delocalised = delocalise(wheland, bonds);
      expect(delocalisedBonds(delocalised), hasLength(4));
      final ops = renderMolecule(delocalised);
      expect(ops.whereType<CircleOp>(), isEmpty);
      final centre = modelToPage(ringCentre(delocalised, ring));
      final dashes = [
        for (final line in linesOf(ops))
          if (lengthOf(line) < AcsStyle.hashSpacing) line,
      ];
      expect(dashes, isNotEmpty);
      final radius = dashes.first.from.distanceTo(centre);
      for (final dash in dashes) {
        expect(dash.from.distanceTo(centre), closeTo(radius, 0.01));
      }
      final charge = ops.whereType<ChargeOp>().single.at!;
      expect(charge.distanceTo(centre), closeTo(0, 1e-9));
    });

    test('puts the charge of a circled ring in its middle', () {
      final tropylium = addRing(
        Molecule(),
        const RingTemplate(7, unsaturated: true),
        const RingTarget.space(Point2(0, 0)),
      );
      final ring = ringOf(tropylium);
      final cation = ring.firstWhere(
        (id) => tropylium
            .bondIdsOf(id)
            .every((bond) => tropylium.bonds[bond]!.order == BondOrder.single),
      );
      final charged = tropylium.replaceAtom(
        cation,
        Atom(carbon, position: tropylium.atoms[cation]!.position, charge: 1),
      );
      final ops = renderMolecule(
        delocalise(charged, ringBonds(charged, ring)),
      );
      final circle = ops.whereType<CircleOp>().single;
      final charge = ops.whereType<ChargeOp>().single.at!;
      expect(charge.distanceTo(circle.centre), closeTo(0, 1e-9));
    });

    test('keeps a dragged charge where it was dragged', () {
      final allyl = allylCation();
      final dragged = allyl.replaceAtom(
        2,
        Atom(
          carbon,
          position: allyl.atoms[2]!.position,
          charge: 1,
          chargeAngle: 0,
        ),
      );
      final ops = renderMolecule(delocalise(dragged, [0, 1]));
      expect(ops.whereType<ChargeOp>().single.at, isNull);
    });

    test('centres the charge of a U-shaped chain in the U', () {
      const length = AcsStyle.bondLength;
      final across = length * math.cos(math.pi / 6);
      final corners = [
        const Point2(0, 0),
        const Point2(0, length),
        Point2(across, 1.5 * length),
        Point2(2 * across, length),
        Point2(2 * across, 0),
      ];
      final u = delocalise(
        Molecule(
          atoms: {
            for (final (i, corner) in corners.indexed)
              i: Atom(
                carbon,
                position: pageToModel(corner),
                charge: i == 2 ? 1 : 0,
              ),
          },
          // The pentadienyl cation, C=C–C⁺–C=C, conjugated end to end.
          bonds: {
            0: const Bond(0, 1, order: BondOrder.double),
            1: const Bond(1, 2),
            2: const Bond(2, 3),
            3: const Bond(3, 4, order: BondOrder.double),
          },
        ),
        [0, 1, 2, 3],
      );
      final charge = renderMolecule(u).whereType<ChargeOp>().single.at!;
      expect(charge.x, closeTo(across, 1e-6));
      expect(charge.y, closeTo(0.75 * length, 0.2 * length));
    });

    test('dashes the curve when asked to', () {
      final allyl = delocalise(allylCation(), [0, 1]);
      double curveLength({required bool dashed}) => [
        for (final line in linesOf(
          renderMolecule(allyl, dashedDelocalisation: dashed),
        ))
          if (lengthOf(line) < AcsStyle.bondLength / 2) lengthOf(line),
      ].fold(0.0, (sum, length) => sum + length);
      expect(
        curveLength(dashed: true),
        lessThan(0.5 * curveLength(dashed: false)),
      );
    });

    test('draws a long curve along a polyene', () {
      // A zigzag polyene of 20 carbons, whose rounded curve has hundreds of
      // short pieces.
      final step = modelBondLength * math.cos(math.pi / 6);
      const count = 20;
      final polyene = delocalise(
        Molecule(
          atoms: {
            for (var i = 0; i < count; i++)
              i: Atom(
                carbon,
                position: Point2(i * step, i.isEven ? 0 : modelBondLength / 2),
              ),
          },
          bonds: {
            for (var i = 0; i < count - 1; i++)
              i: Bond(
                i,
                i + 1,
                order: i.isEven ? BondOrder.double : BondOrder.single,
              ),
          },
        ),
        [for (var i = 0; i < count - 1; i++) i],
      );
      final pieces = [
        for (final line in linesOf(renderMolecule(polyene)))
          if (lengthOf(line) < AcsStyle.bondLength / 2) line,
      ];
      final drawn = pieces.fold(0.0, (sum, line) => sum + lengthOf(line));
      final chain = (count - 1) * AcsStyle.bondLength;
      expect(drawn, inInclusiveRange(0.8 * chain, 1.05 * chain));
    });

    test('a delocalised double bond has no side to switch', () {
      final circled = delocalise(benzene, benzene.bonds.keys);
      for (final id in circled.bonds.keys) {
        expect(drawnDoubleBondSide(circled, id), isNull);
      }
    });
  });

  group('editor', () {
    late Editor editor;
    late List<int> ring;

    setUp(() {
      editor = Editor()..load(Document(molecule: benzene));
      ring = ringOf(benzene);
    });

    test('aromatises a ring and shows its double bonds again', () {
      expect(editor.canAromatiseRing(ring), isTrue);
      editor.aromatiseRing(ring);
      expect(editor.isRingCircled(ring), isTrue);
      expect(editor.canRotateDoubleBonds(ring), isFalse);
      editor.setRingSaturated(ring, false);
      expect(editor.isRingCircled(ring), isFalse);
      expect(
        editor.molecule.bonds.values.where(
          (bond) => bond.order == BondOrder.double,
        ),
        hasLength(3),
      );
    });

    test('Aromatise makes a saturated ring aromatic', () {
      editor.setRingSaturated(ring, true);
      expect(editor.canAromatiseRing(ring), isTrue);
      editor.aromatiseRing(ring);
      expect(editor.isRingCircled(ring), isTrue);
      expect(
        editor.molecule.bonds.values.where(
          (bond) => bond.order == BondOrder.double,
        ),
        hasLength(3),
      );
    });

    test('Aromatise does nothing where no arrangement is aromatic', () {
      final cyclooctane = addRing(
        Molecule(),
        const RingTemplate(8),
        const RingTarget.space(Point2(0, 0)),
      );
      editor.load(Document(molecule: cyclooctane));
      final eight = ringOf(cyclooctane);
      expect(editor.canAromatiseRing(eight), isFalse);
      editor.aromatiseRing(eight);
      expect(editor.canUndo, isFalse);
      expect(
        editor.molecule.bonds.values.any((bond) => bond.delocalised),
        isFalse,
      );
    });

    group('a ring only aromatic as an ion', () {
      late List<int> five;

      int hydrogens() => editor.molecule.atoms.keys.fold(
        0,
        (sum, id) => sum + editor.molecule.hydrogenCount(id),
      );

      setUp(() {
        final cyclopentane = addRing(
          Molecule(),
          const RingTemplate(5),
          const RingTarget.space(Point2(0, 0)),
        );
        editor.load(Document(molecule: cyclopentane));
        five = ringOf(cyclopentane);
      });

      test('is aromatised as C₅H₅, with a warning asking for the −', () {
        expect(editor.canAromatiseRing(five), isTrue);
        editor.aromatiseRing(five);
        expect(editor.isRingCircled(five), isTrue);
        expect(hydrogens(), 5);
        expect(editor.drawing.whereType<CircleOp>(), hasLength(1));
        final warning = findWarnings(editor.molecule).single;
        expect(warning.message, contains('needs a − on one of its carbons'));
        expect(warning.bondIds.toSet(), editor.molecule.bonds.keys.toSet());
        expect(warning.aboutExports, isTrue);
        expect(writeSmiles(editor.molecule), isNot(contains('c')));
      });

      test('draws the carbon as a plain corner, with or without its −', () {
        editor.aromatiseRing(five);
        expect(editor.exportDrawing.whereType<LabelOp>(), isEmpty);
        final carbon = findWarnings(editor.molecule).single.atomId!;
        editor.setCharge(carbon, -1);
        expect(editor.exportDrawing.whereType<LabelOp>(), isEmpty);
      });

      test('gets no warning once it has the charge', () {
        editor.aromatiseRing(five);
        final carbon = findWarnings(editor.molecule).single.atomId!;
        editor.setCharge(carbon, -1);
        expect(editor.isRingCircled(five), isTrue);
        expect(findWarnings(editor.molecule), isEmpty);
        expect(writeSmiles(editor.molecule), contains('[cH-]'));
      });

      test('gets its hydrogen back when Unsaturate shows its double bonds', () {
        editor.aromatiseRing(five);
        editor.setRingSaturated(five, false);
        expect(editor.isRingCircled(five), isFalse);
        expect(hydrogens(), 6);
        expect(findWarnings(editor.molecule), isEmpty);
      });

      test('cycloheptane asks for a +, as in tropylium', () {
        final cycloheptane = addRing(
          Molecule(),
          const RingTemplate(7),
          const RingTarget.space(Point2(0, 0)),
        );
        editor.load(Document(molecule: cycloheptane));
        editor.aromatiseRing(ringOf(cycloheptane));
        expect(
          findWarnings(editor.molecule).single.message,
          contains('needs a + on one of its carbons'),
        );
      });

      test('takes the charge on any of its carbons', () {
        editor.aromatiseRing(five);
        final lacking = findWarnings(editor.molecule).single.atomId!;
        final other = five.firstWhere((id) => id != lacking);
        editor.setCharge(other, -1);
        expect(findWarnings(editor.molecule), isEmpty);
        expect(editor.isRingCircled(five), isTrue);
        expect(hydrogens(), 5);
        expect(editor.exportDrawing.whereType<LabelOp>(), isEmpty);
        expect(writeSmiles(editor.molecule), contains('[cH-]'));
      });
    });

    test('Saturate takes the circle away with the double bonds', () {
      editor.aromatiseRing(ring);
      editor.setRingSaturated(ring, true);
      expect(editor.isRingSaturated(ring), isTrue);
      expect(
        editor.molecule.bonds.values.any((bond) => bond.delocalised),
        isFalse,
      );
    });

    test('an order chosen for a delocalised bond localises only it', () {
      editor.aromatiseRing(ring);
      final bondId = editor.molecule.bonds.keys.first;
      expect(editor.isDelocalised(bondId), isTrue);
      editor.setBondOrder(bondId, editor.molecule.bonds[bondId]!.order);
      expect(editor.isDelocalised(bondId), isFalse);
      expect(
        editor.molecule.bonds.values.where((bond) => bond.delocalised),
        hasLength(5),
      );
    });

    test('delocalises only the bond it was chosen for', () {
      editor.load(Document(molecule: allylCation()));
      expect(editor.canDelocalise(0), isTrue);
      editor.setDelocalised(1, true);
      expect(editor.isDelocalised(0), isFalse);
      expect(editor.isDelocalised(1), isTrue);
      editor.undo();
      expect(editor.isDelocalised(1), isFalse);
    });

    test('delocalises a selection\'s conjugated bonds in one step', () {
      editor.load(Document(molecule: allylCation()));
      expect(editor.canDelocaliseSelection, isFalse);
      editor.selectAll();
      expect(editor.canDelocaliseSelection, isTrue);
      expect(editor.isSelectionDelocalised, isFalse);
      editor.setSelectionDelocalised(true);
      expect(editor.isDelocalised(0), isTrue);
      expect(editor.isDelocalised(1), isTrue);
      expect(editor.isSelectionDelocalised, isTrue);
      editor.setSelectionDelocalised(false);
      expect(editor.isDelocalised(0), isFalse);
      editor.undo();
      editor.undo();
      expect(editor.isDelocalised(0), isFalse);
      expect(editor.isDelocalised(1), isFalse);
    });

    test('a dragged charge snaps back inside its curve', () {
      editor.load(Document(molecule: delocalise(allylCation(), [0, 1])));
      Point2 chargeCentre() {
        editor.hover(null);
        return chargeShape(
          editor.drawing.whereType<ChargeOp>().single,
          estimateSpanWidth,
        ).centre;
      }

      final inside = chargeCentre();
      final away = modelToPage(editor.molecule.atoms[2]!.position) +
          const Point2(10, 0);
      editor
        ..press(inside)
        ..move(away)
        ..release(away);
      expect(editor.molecule.atoms[2]!.chargeAngle, isNotNull);

      final near = inside + const Point2(1, 1);
      editor
        ..press(chargeCentre())
        ..move(near)
        ..release(near);
      expect(editor.molecule.atoms[2]!.chargeAngle, isNull);
      expect(chargeCentre().distanceTo(inside), closeTo(0, 1e-9));
    });

    test('drops marks once a bond leaves its conjugated system', () {
      editor.load(Document(molecule: allylCation()));
      editor.setDelocalised(1, true);
      editor.setCharge(2, 0);
      expect(
        editor.molecule.bonds.values.any((bond) => bond.delocalised),
        isFalse,
      );
    });

    test('offers nothing for an isolated double bond', () {
      editor.load(
        Document(
          molecule: Molecule(
            atoms: {
              0: Atom(carbon),
              1: Atom(carbon, position: const Point2(modelBondLength, 0)),
            },
            bonds: {0: const Bond(0, 1, order: BondOrder.double)},
          ),
        ),
      );
      expect(editor.canDelocalise(0), isFalse);
    });
  });
}

double lengthOf(LineOp line) => line.from.distanceTo(line.to);

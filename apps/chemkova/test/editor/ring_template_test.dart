// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/ring_template.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

const origin = Point2(0, 0);

int doubleBonds(Molecule molecule) =>
    molecule.bonds.values.where((b) => b.order == BondOrder.double).length;

void expectRegular(Molecule molecule) {
  for (final bond in molecule.bonds.values) {
    final length = molecule.atoms[bond.begin]!.position.distanceTo(
      molecule.atoms[bond.end]!.position,
    );
    expect(length, closeTo(modelBondLength, 1e-9));
  }
}

/// Every atom has at most one double bond, as in a Kekulé structure.
void expectNoAllenes(Molecule molecule) {
  for (final id in molecule.atoms.keys) {
    final doubles = molecule
        .bondIdsOf(id)
        .where((b) => molecule.bonds[b]!.order == BondOrder.double);
    expect(doubles.length, lessThanOrEqualTo(1), reason: 'atom $id');
  }
}

Molecule chain(List<Point2> positions) {
  var molecule = Molecule();
  final ids = <int>[];
  for (final position in positions) {
    final (added, id) = molecule.addAtom(
      Atom(ChemicalElement.parse('C'), position: position),
    );
    molecule = added;
    ids.add(id);
  }
  for (var i = 1; i < ids.length; i++) {
    molecule = molecule.addBond(Bond(ids[i - 1], ids[i])).$1;
  }
  return molecule;
}

void main() {
  test('double bonds always rotate clockwise, whichever way round the '
      'ring is given', () {
    // A pentagon going round clockwise, with double bonds at 0–1 and 2–3.
    final carbon = ChemicalElement.parse('C');
    final ring = [0, 1, 2, 3, 4];
    final molecule = Molecule(
      atoms: {
        for (final i in ring)
          i: Atom(
            carbon,
            position: Point2(
              math.cos(math.pi / 2 - i * 2 * math.pi / 5),
              math.sin(math.pi / 2 - i * 2 * math.pi / 5),
            ),
          ),
      },
      bonds: {
        for (final i in ring)
          i: Bond(
            i,
            (i + 1) % 5,
            order: i == 0 || i == 2 ? BondOrder.double : BondOrder.single,
          ),
      },
    );
    Set<int> doubles(Molecule result) => {
      for (final MapEntry(key: id, value: bond) in result.bonds.entries)
        if (bond.order == BondOrder.double) id,
    };
    expect(doubles(rotateDoubleBonds(molecule, ring)!), {1, 3});
    expect(doubles(rotateDoubleBonds(molecule, ring.reversed.toList())!), {
      1,
      3,
    });
  });

  test('names the rings', () {
    expect(const RingTemplate(3).name, 'Cyclopropane');
    expect(const RingTemplate(8).name, 'Cyclooctane');
    expect(RingTemplate.benzene.name, 'Benzene');
    expect(const RingTemplate(5).toggled.name, 'Cyclopentadiene');
  });

  for (var size = 3; size <= 8; size++) {
    test('a ring of $size in space is regular and closed', () {
      final molecule = addRing(
        Molecule(),
        RingTemplate(size),
        const RingTarget.space(origin),
      );
      expect(molecule.atoms, hasLength(size));
      expect(molecule.bonds, hasLength(size));
      expectRegular(molecule);
      for (final id in molecule.atoms.keys) {
        expect(molecule.bondIdsOf(id), hasLength(2));
      }
    });

    test('the unsaturated ring of $size has ${size ~/ 2} double bonds', () {
      final molecule = addRing(
        Molecule(),
        RingTemplate(size, unsaturated: true),
        const RingTarget.space(origin),
      );
      expect(doubleBonds(molecule), size ~/ 2);
      expectNoAllenes(molecule);
    });
  }

  test('a hexagon in space has vertical sides, a pentagon a flat bottom', () {
    final hexagon = addRing(
      Molecule(),
      const RingTemplate(6),
      const RingTarget.space(origin),
    );
    final verticals = hexagon.bonds.values.where(
      (b) =>
          (hexagon.atoms[b.begin]!.position.x -
                  hexagon.atoms[b.end]!.position.x)
              .abs() <
          1e-9,
    );
    expect(verticals, hasLength(2));

    final pentagon = addRing(
      Molecule(),
      const RingTemplate(5),
      const RingTarget.space(origin),
    );
    final lowest = pentagon.atoms.values
        .map((a) => a.position.y)
        .reduce((a, b) => a < b ? a : b);
    expect(
      pentagon.atoms.values.where((a) => (a.position.y - lowest).abs() < 1e-9),
      hasLength(2),
    );
  });

  test('a ring on a chain end shares the end atom and points away', () {
    final start = chain([origin, const Point2(1.5, 0)]);
    final molecule = addRing(
      start,
      const RingTemplate(6),
      const RingTarget.atom(1),
    );
    expect(molecule.atoms, hasLength(7));
    expect(molecule.bonds, hasLength(7));
    expect(molecule.bondIdsOf(1), hasLength(3));
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries) {
      if (id != 0) expect(atom.position.x, greaterThanOrEqualTo(1.5 - 1e-9));
    }
    expectRegular(molecule);
  });

  test('a ring on a bond is fused on the side away from its neighbours', () {
    // A bent chain: the ring on the middle bond goes below it.
    final start = chain([
      const Point2(0, 1),
      origin,
      const Point2(1.5, 0),
      const Point2(1.5, 1),
    ]);
    final molecule = addRing(
      start,
      const RingTemplate(6),
      const RingTarget.bond(1),
    );
    expect(molecule.atoms, hasLength(8));
    expect(molecule.bonds, hasLength(8));
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries) {
      if (id >= 4) expect(atom.position.y, lessThan(0));
    }
  });

  test('a lone bond takes its ring on the side of the hint', () {
    final start = chain([origin, const Point2(1.5, 0)]);
    final below = addRing(
      start,
      const RingTemplate(5),
      const RingTarget.bond(0, side: Point2(0.7, -0.1)),
    );
    expect(below.atoms.values.every((a) => a.position.y <= 1e-9), isTrue);
    final above = addRing(
      start,
      const RingTemplate(5),
      const RingTarget.bond(0, side: Point2(0.7, 0.1)),
    );
    expect(above.atoms.values.every((a) => a.position.y >= -1e-9), isTrue);
  });

  test('benzene fused onto benzene gives naphthalene in Kekulé form', () {
    final first = addRing(
      Molecule(),
      RingTemplate.benzene,
      const RingTarget.space(origin),
    );
    for (final MapEntry(key: bondId, value: bond) in first.bonds.entries) {
      final naphthalene = addRing(
        first,
        RingTemplate.benzene,
        RingTarget.bond(bondId),
      );
      expect(naphthalene.atoms, hasLength(10), reason: '$bond');
      expect(naphthalene.bonds, hasLength(11));
      expect(doubleBonds(naphthalene), 5);
      expectNoAllenes(naphthalene);
      expect(
        naphthalene.atoms.keys.where(naphthalene.hasValenceProblem),
        isEmpty,
      );
    }
  });

  test('a ring whose corners land on existing atoms uses them', () {
    final hexagon = addRing(
      Molecule(),
      const RingTemplate(6),
      const RingTarget.space(origin),
    );
    final open = chain([
      for (final id in hexagon.atoms.keys.take(5)) hexagon.atoms[id]!.position,
    ]);
    final closed = addRing(
      open,
      const RingTemplate(6),
      const RingTarget.space(origin),
    );
    expect(closed.atoms, hasLength(6));
    expect(closed.bonds, hasLength(6));
  });

  test('a spiro centre with four bonds gets no double bond', () {
    final ring = addRing(
      Molecule(),
      const RingTemplate(5),
      const RingTarget.space(origin),
    );
    final spiro = addRing(
      ring,
      const RingTemplate(5, unsaturated: true),
      const RingTarget.atom(0),
    );
    expect(spiro.bondIdsOf(0), hasLength(4));
    expect(spiro.atoms.keys.where(spiro.hasValenceProblem), isEmpty);
    expect(doubleBonds(spiro), 2);
  });

  Set<int> doubleBondIds(Molecule molecule) => {
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      if (bond.order == BondOrder.double) id,
  };

  test('a rotated ring in space turns around its centre', () {
    final plain = addRing(
      Molecule(),
      const RingTemplate(5),
      const RingTarget.space(origin),
    );
    final turned = addRing(
      Molecule(),
      const RingTemplate(5),
      const RingTarget.space(origin),
      rotation: 0.3,
    );
    final first = plain.atoms.values.first.position;
    final turnedFirst = turned.atoms.values.first.position;
    expect(
      turnedFirst.distanceTo(origin),
      closeTo(first.distanceTo(origin), 1e-9),
    );
    expect(turnedFirst.angle - first.angle, closeTo(0.3, 1e-9));
    expectRegular(turned);
  });

  test('a rotated ring on an atom keeps that atom', () {
    final atom = chain([origin]);
    final turned = addRing(
      atom,
      const RingTemplate(6),
      const RingTarget.atom(0),
      rotation: 1,
    );
    expect(turned.atoms, hasLength(6));
    expect(turned.atoms[0]!.position.distanceTo(origin), lessThan(1e-9));
    expectRegular(turned);
  });

  test('shifting double bonds gives the other Kekulé structure', () {
    final first = addRing(
      Molecule(),
      RingTemplate.benzene,
      const RingTarget.space(origin),
    );
    final shifted = addRing(
      Molecule(),
      RingTemplate.benzene,
      const RingTarget.space(origin),
      doubleBondShift: 1,
    );
    expect(doubleBonds(shifted), 3);
    expect(doubleBondIds(shifted), isNot(doubleBondIds(first)));
    expect(
      doubleBondIds(
        addRing(
          Molecule(),
          RingTemplate.benzene,
          const RingTarget.space(origin),
          doubleBondShift: 2,
        ),
      ),
      doubleBondIds(first),
    );
  });

  test('snapping finds an atom, a bond or nothing near a ring', () {
    final bond = chain([origin, const Point2(modelBondLength, 0)]);
    final nearAtom = snapRingTarget(chain([origin]), 6, const Point2(0, -1.3));
    expect(nearAtom.atomId, 0);
    // The fused ring's centre would be at (0.75, ±1.3).
    final nearBond = snapRingTarget(bond, 6, const Point2(0.8, -1.1));
    expect(nearBond.bondId, isNotNull);
    expect(addRing(bond, RingTemplate.benzene, nearBond).atoms, hasLength(6));
    final far = snapRingTarget(bond, 6, const Point2(10, 10));
    expect(far.atomId, isNull);
    expect(far.bondId, isNull);
  });

  group('conformations', () {
    test('are named and sized by their shape', () {
      const chair = RingTemplate.conformation(RingConformation.chair);
      expect(chair.name, 'Cyclohexane, chair');
      expect(chair.size, 6);
      expect(
        const RingTemplate.conformation(RingConformation.envelope).size,
        5,
      );
      expect(chair, isNot(const RingTemplate(6)));
    });

    const haworth = {RingConformation.haworthSix, RingConformation.haworthFive};

    for (final conformation in RingConformation.values) {
      test('${conformation.title} keeps its shape and closes', () {
        const centre = Point2(3, 1);
        final molecule = addRing(
          Molecule(),
          RingTemplate.conformation(conformation),
          const RingTarget.space(centre),
        );
        final size = conformation.corners.length;
        expect(molecule.atoms, hasLength(size));
        expect(molecule.bonds, hasLength(size));
        final positions = [
          for (final atom in molecule.atoms.values) atom.position,
        ];
        for (final corner in conformation.corners) {
          expect(
            positions.any((p) => p.distanceTo(centre + corner) < 1e-9),
            isTrue,
          );
        }
        var total = 0.0;
        for (final bond in molecule.bonds.values) {
          total += molecule.atoms[bond.begin]!.position.distanceTo(
            molecule.atoms[bond.end]!.position,
          );
        }
        if (haworth.contains(conformation)) {
          // As IUPAC's figures draw them, larger than the bonds around them.
          final front = conformation.frontBonds.single;
          expect(
            conformation.corners[front].distanceTo(
              conformation.corners[front + 1],
            ),
            closeTo(1.5 * modelBondLength, 0.05),
          );
        } else {
          expect(total / size, closeTo(modelBondLength, 0.01));
        }
      });
    }

    test('only cyclooctadiene has double bonds, two, not touching', () {
      for (final conformation in RingConformation.values) {
        final molecule = addRing(
          Molecule(),
          RingTemplate.conformation(conformation),
          const RingTarget.space(origin),
        );
        expect(
          doubleBonds(molecule),
          conformation == RingConformation.cyclooctadiene ? 2 : 0,
        );
        expectNoAllenes(molecule);
      }
    });

    test('opposite bonds of the chair are parallel', () {
      final corners = RingConformation.chair.corners;
      for (var i = 0; i < 3; i++) {
        final a = corners[(i + 1) % 6] - corners[i];
        final b = corners[(i + 4) % 6] - corners[(i + 3) % 6];
        expect(a.cross(b).abs(), lessThan(0.02));
      }
    });

    test('Haworth rings lie flat, with a level front edge', () {
      for (final conformation in haworth) {
        final corners = conformation.corners;
        expect(corners[1].y, corners[2].y);
        expect(corners[1].x, -corners[2].x);
        expect(conformation.symmetric, isTrue);
      }
    });

    test('mirrored ones are flipped left to right and named so', () {
      const mirrored = RingTemplate.conformation(
        RingConformation.envelope,
        mirrored: true,
        boldFront: true,
      );
      expect(mirrored.name, 'Cyclopentane, envelope, mirrored, bold front');
      expect(mirrored.corners.first.x, -RingConformation.envelope.corners[0].x);
      expect(
        mirrored,
        isNot(const RingTemplate.conformation(RingConformation.envelope)),
      );
      expect(RingConformation.boat.symmetric, isTrue);
      expect(RingConformation.chair.symmetric, isFalse);
    });

    for (final conformation in RingConformation.values) {
      test('${conformation.title} with a bold front widens towards it', () {
        final molecule = addRing(
          Molecule(),
          RingTemplate.conformation(conformation, boldFront: true),
          const RingTarget.space(origin),
        );
        final bold = molecule.bonds.values
            .where((bond) => bond.stereo == BondStereo.bold)
            .toList();
        final perspective = molecule.bonds.values
            .where((bond) => bond.stereo == BondStereo.perspective)
            .toList();
        final corners = conformation.corners;
        final front = conformation.frontBonds;
        expect(bold, hasLength(front.length));
        // A double bond beside the front stays double, as in cyclooctadiene.
        expect(perspective, hasLength(frontSides(conformation).length));
        final frontAtoms = {
          for (final bond in bold) ...[bond.begin, bond.end],
        };
        for (final bond in perspective) {
          expect(frontAtoms, contains(bond.end));
          expect(frontAtoms, isNot(contains(bond.begin)));
        }
        double depth(int i) =>
            (corners[i].y + corners[(i + 1) % corners.length].y) / 2;
        // The front edge is the lowest of the ring's bonds on the page,
        // or nearly, as it's nearest the viewer looking down on the ring.
        final lowest = [for (var i = 0; i < corners.length; i++) depth(i)]
            .reduce(math.min);
        expect(front.map(depth).reduce(math.min), closeTo(lowest, 0.7));
        expect(writeSmiles(molecule), isNot(contains('@')));
      });
    }

    test(
      'the cyclooctadiene tub widens both bonds leading back from its front',
      () {
        final molecule = addRing(
          Molecule(),
          const RingTemplate.conformation(
            RingConformation.cyclooctadiene,
            boldFront: true,
          ),
          const RingTarget.space(origin),
        );

        expect(
          molecule.bonds.values.where(
            (b) => b.stereo == BondStereo.perspective,
          ),
          hasLength(2),
        );
        expect(
          molecule.bonds.values.where((b) => b.stereo == BondStereo.bold),
          hasLength(2),
        );
      },
    );

    test('turn around their centre', () {
      const template = RingTemplate.conformation(RingConformation.boat);
      final turned = addRing(
        Molecule(),
        template,
        const RingTarget.space(origin),
        rotation: math.pi,
      );
      final first = RingConformation.boat.corners.first;
      expect(
        turned.atoms.values.any(
          (atom) => atom.position.distanceTo(origin - first) < 1e-9,
        ),
        isTrue,
      );
    });

    test('snap a near corner onto an atom and share it', () {
      final molecule = chain([const Point2(10, 0), const Point2(11.5, 0)]);
      final corner = RingConformation.chair.corners.first;
      final centre = const Point2(10.2, 0.1) - corner;
      final target = snapConformationTarget(
        molecule,
        const RingTemplate.conformation(RingConformation.chair),
        centre,
      );
      expect(target.atomId, isNull);
      expect(target.bondId, isNull);
      final result = addRing(
        molecule,
        const RingTemplate.conformation(RingConformation.chair),
        target,
      );
      expect(result.atoms, hasLength(2 + 5));
    });

    test('put the corner nearest the atom under the pointer on it', () {
      final molecule = chain([const Point2(10, 0)]);
      final target = snapConformationTarget(
        molecule,
        const RingTemplate.conformation(RingConformation.envelope),
        const Point2(10, 0),
        atomId: molecule.atoms.keys.first,
      );
      final result = addRing(
        molecule,
        const RingTemplate.conformation(RingConformation.envelope),
        target,
      );
      expect(result.atoms, hasLength(5));
    });

    test('stay where they are without an atom near', () {
      final target = snapConformationTarget(
        chain([const Point2(10, 0)]),
        const RingTemplate.conformation(RingConformation.chair),
        origin,
      );
      expect(target.centre, origin);
    });
  });

  group('rings in a drawing', () {
    test('a partial bond, such as a hydrogen bond, closes no ring', () {
      final carbon = ChemicalElement.parse('C');
      final molecule = Molecule(
        atoms: {
          for (var i = 0; i < 4; i++)
            i: Atom(carbon, position: Point2(i % 2 * 1.5, i ~/ 2 * 1.5)),
        },
        bonds: {
          0: const Bond(0, 1),
          1: const Bond(1, 3),
          2: const Bond(3, 2),
          3: const Bond(2, 0, order: BondOrder.partial),
        },
      );

      expect(smallestRingThrough(molecule, 0, 1), isNull);
      expect(smallestRingThrough(molecule, 2, 0), isNull);
      expect(ringAt(molecule, const Point2(0.75, 0.75)), isNull);
    });

    final benzene = addRing(
      Molecule(),
      RingTemplate.benzene,
      const RingTarget.space(origin),
    );

    test('are found from their inside', () {
      expect(ringAt(benzene, origin), hasLength(6));
      expect(ringAt(benzene, const Point2(10, 0)), isNull);
      expect(isRing(benzene, ringAt(benzene, origin)!), isTrue);
    });

    test('of fused rings, the one under the point is found', () {
      final bondId = benzene.bonds.keys.first;
      final naphthalene = addRing(
        benzene,
        RingTemplate.benzene,
        RingTarget.bond(bondId),
      );
      final other = ringAt(naphthalene, origin)!;
      expect(other, hasLength(6));
      expect(other.every(benzene.atoms.containsKey), isTrue);
      // The second ring's centre mirrors the first's across the shared bond.
      final shared = benzene.bonds[bondId]!;
      final middle =
          (benzene.atoms[shared.begin]!.position +
              benzene.atoms[shared.end]!.position) *
          0.5;
      final second = ringAt(naphthalene, middle * 2)!;
      expect(second, hasLength(6));
      expect(second.where(benzene.atoms.containsKey), hasLength(2));
    });

    test('rotating double bonds gives the other Kekulé structure', () {
      final ring = ringAt(benzene, origin)!;
      final rotated = rotateDoubleBonds(benzene, ring)!;
      expect(doubleBonds(rotated), 3);
      expect(doubleBondIds(rotated), isNot(doubleBondIds(benzene)));
      expectNoAllenes(rotated);
      expect(
        doubleBondIds(rotateDoubleBonds(rotated, ring)!),
        doubleBondIds(benzene),
      );
    });

    test('saturating and unsaturating a ring', () {
      final ring = ringAt(benzene, origin)!;
      final saturated = saturateRing(benzene, ring);
      expect(doubleBonds(saturated), 0);
      expect(isSaturatedRing(saturated, ring), isTrue);
      expect(isSaturatedRing(benzene, ring), isFalse);
      expect(doubleBonds(unsaturateRing(saturated, ring)), 3);
    });

    test('removing a ring keeps what a fused ring shares', () {
      bool plainCarbon(Atom atom) =>
          atom.element.symbol == 'C' && atom.alias == null;
      expect(
        removeRing(benzene, ringAt(benzene, origin)!, plainCarbon).atoms,
        isEmpty,
      );
      final naphthalene = addRing(
        benzene,
        RingTemplate.benzene,
        RingTarget.bond(benzene.bonds.keys.first),
      );
      final removed = removeRing(
        naphthalene,
        ringAt(naphthalene, origin)!,
        plainCarbon,
      );
      expect(removed.atoms, hasLength(6));
      expect(removed.bonds, hasLength(6));
      expect(ringAt(removed, origin), isNull);
    });

    test('a ring without double bonds has none to rotate', () {
      final cyclohexane = addRing(
        Molecule(),
        const RingTemplate(6),
        const RingTarget.space(origin),
      );
      expect(
        rotateDoubleBonds(cyclohexane, ringAt(cyclohexane, origin)!),
        isNull,
      );
    });

    test('rotating keeps every atom to one double bond in fused rings', () {
      var naphthalene = addRing(
        benzene,
        RingTemplate.benzene,
        RingTarget.bond(benzene.bonds.keys.first),
      );
      final ring = ringAt(naphthalene, origin)!;
      for (var i = 0; i < 4; i++) {
        naphthalene = rotateDoubleBonds(naphthalene, ring) ?? naphthalene;
        expectNoAllenes(naphthalene);
        expect(
          naphthalene.atoms.keys.where(naphthalene.hasValenceProblem),
          isEmpty,
        );
      }
    });
  });

  group('Editor', () {
    test('a conformation is placed, dragged and turned like a ring', () {
      const chair = RingTemplate.conformation(RingConformation.chair);
      final editor = Editor()..addRingAt(chair, modelToPage(origin));
      expect(editor.molecule.atoms, hasLength(6));
      expect(editor.ringInsideAt(modelToPage(origin)), hasLength(6));

      final dragged = Editor()..dragRing(chair, modelToPage(origin));
      expect(dragged.turnDraggedRing(1), isTrue);
      dragged.dragRing(chair, modelToPage(origin));
      expect(dragged.dropRing(), isTrue);
      expect(dragged.molecule.atoms, hasLength(6));
      final unturned = chair.radius;
      final turned = dragged.molecule.atoms.values
          .map((atom) => atom.position.distanceTo(origin))
          .reduce(math.max);
      expect(turned, closeTo(unturned, 1e-9));
      expect(
        dragged.molecule.atoms.values.any(
          (atom) =>
              atom.position.distanceTo(RingConformation.chair.corners.first) <
              1e-9,
        ),
        isFalse,
      );
    });

    test('a conformation dropped on a bond isn\'t fused onto it', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin));
      final bond = editor.molecule.bonds.values.first;
      final middle =
          (editor.molecule.atoms[bond.begin]!.position +
              editor.molecule.atoms[bond.end]!.position) *
          0.5;
      editor.dragRing(
        const RingTemplate.conformation(RingConformation.boat),
        modelToPage(middle),
      );
      final before = editor.molecule;
      expect(editor.dropRing(), isTrue);
      final added = [
        for (final MapEntry(key: id, value: atom)
            in editor.molecule.atoms.entries)
          if (!before.atoms.containsKey(id)) atom.position,
      ];
      expect(added, hasLength(5));
      // The boat's corners, moved but not bent, with one on benzene.
      final corners = RingConformation.boat.corners;
      expect(
        corners.any((anchor) {
          final shift = added.first - anchor;
          return added.every(
            (position) => corners.any(
              (corner) => (corner + shift).distanceTo(position) < 1e-9,
            ),
          );
        }),
        isTrue,
      );
    });

    test('a number key after a conformation places a new ring', () {
      final editor = Editor()
        ..addRingAt(
          const RingTemplate.conformation(RingConformation.chair),
          modelToPage(origin),
        )
        ..hover(modelToPage(const Point2(20, 0)));
      expect(editor.placeRingAtPointer(6), isTrue);
      expect(editor.molecule.atoms, hasLength(12));
    });
    test('a key places the ring, again steps through its double bonds', () {
      final editor = Editor()..hover(modelToPage(origin));

      expect(editor.placeRingAtPointer(6), isTrue);
      expect(editor.molecule.atoms, hasLength(6));
      expect(doubleBonds(editor.molecule), 0);

      editor.placeRingAtPointer(6);
      expect(editor.molecule.atoms, hasLength(6));
      expect(doubleBonds(editor.molecule), 3);
      final first = doubleBondIds(editor.molecule);

      editor.placeRingAtPointer(6);
      expect(doubleBonds(editor.molecule), 3);
      expect(doubleBondIds(editor.molecule), isNot(first));

      editor.placeRingAtPointer(6);
      expect(doubleBonds(editor.molecule), 0);

      editor.undo();
      expect(doubleBonds(editor.molecule), 3);
      editor.undo();
      expect(doubleBondIds(editor.molecule), first);
      editor.undo();
      expect(doubleBonds(editor.molecule), 0);
      editor.undo();
      expect(editor.molecule.atoms, isEmpty);
    });

    test('odd rings come back to saturated after at most four presses', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor.placeRingAtPointer(5);
      for (var press = 1; press <= Editor.maxDoubleBondVariants; press++) {
        editor.placeRingAtPointer(5);
        expect(doubleBonds(editor.molecule), 2, reason: 'press $press');
      }
      editor.placeRingAtPointer(5);
      expect(doubleBonds(editor.molecule), 0);
    });

    test('a ring near an atom or a bond snaps onto it', () {
      final editor = Editor();
      final atom = modelToPage(origin);
      editor
        ..press(atom)
        ..release(atom);
      // A hexagon's corner reaches its radius, one bond length, from the
      // centre; this puts one just short of the atom.
      editor
        ..hover(modelToPage(const Point2(0, -1.3)))
        ..placeRingAtPointer(6);
      expect(editor.molecule.atoms, hasLength(6));
      expectRegular(editor.molecule);
    });

    test('another key places a new ring instead of switching', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor
        ..placeRingAtPointer(6)
        ..hover(modelToPage(const Point2(10, 0)))
        ..placeRingAtPointer(5);
      expect(editor.molecule.atoms, hasLength(11));
    });

    test('a placed ring is selected, and stays where it was placed', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor.placeRingAtPointer(6);
      final placed = editor.molecule;
      expect(editor.selectedAtomIds, placed.atoms.keys.toSet());

      editor.hover(modelToPage(const Point2(10, 0)));

      expect(identical(editor.molecule, placed), isTrue);
    });

    test('the wheel turns a placed ring as it turns the selection', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor.placeRingAtPointer(5);
      final placed = editor.molecule;
      expect(editor.turnSelectionAt(modelToPage(origin), 1), isTrue);
      expect(editor.molecule.atoms, hasLength(5));
      expect(
        editor.molecule.atoms.values.first.position.distanceTo(
          placed.atoms.values.first.position,
        ),
        greaterThan(0.1),
      );
      expect(editor.selectedAtomIds, hasLength(5));
    });

    test('a click on a placed ring draws on from it at once', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor.placeRingAtPointer(6);
      final corner = editor.pagePositionOf(editor.molecule.atoms.keys.first);

      editor
        ..press(corner)
        ..release(corner);

      expect(editor.molecule.atoms, hasLength(7));
      expect(editor.hasSelection, isFalse);
    });

    test('a click away from a placed ring only clears it', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor.placeRingAtPointer(6);
      final away = modelToPage(const Point2(10, 0));

      editor
        ..press(away)
        ..release(away);

      expect(editor.molecule.atoms, hasLength(6));
      expect(editor.hasSelection, isFalse);
    });

    test('dragging a placed ring moves it and keeps it selected', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor.placeRingAtPointer(6);
      final before = editor.molecule;
      final corner = editor.molecule.atoms.keys.first;
      final from = editor.pagePositionOf(corner);
      final to = from + modelToPage(const Point2(10, 0)) - modelToPage(origin);

      editor
        ..press(from)
        ..move(to)
        ..release(to);

      expect(editor.molecule.atoms, hasLength(6));
      expect(
        editor.molecule.atoms[corner]!.position.x -
            before.atoms[corner]!.position.x,
        closeTo(10, 1e-9),
      );
      expect(editor.selectedAtomIds, hasLength(6));

      // Still light: a click on it draws on.
      final moved = editor.pagePositionOf(corner);
      editor
        ..press(moved)
        ..release(moved);
      expect(editor.molecule.atoms, hasLength(7));
    });

    test('its key steps through variants after it was moved', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor.placeRingAtPointer(6);
      final to = modelToPage(const Point2(10, 0));
      editor
        ..press(modelToPage(origin))
        ..move(to)
        ..release(to)
        ..hover(to);

      editor.placeRingAtPointer(6);

      expect(editor.molecule.atoms, hasLength(6));
      expect(doubleBonds(editor.molecule), 3);
    });

    test('an element key over one of its atoms changes only that atom', () {
      final editor = Editor()..hover(modelToPage(origin));
      editor.placeRingAtPointer(6);
      final corner = editor.molecule.atoms.keys.first;
      editor.hover(editor.pagePositionOf(corner));

      expect(editor.setSelectedElement('N'), isFalse);
      expect(editor.setHoveredElement('N'), isTrue);

      expect(
        editor.molecule.atoms.values.where((a) => a.element.symbol == 'N'),
        hasLength(1),
      );
      expect(editor.hasSelection, isFalse);
    });

    test('a charge key or Delete over one of its atoms clears it too', () {
      final charged = Editor()..hover(modelToPage(origin));
      charged.placeRingAtPointer(6);
      final corner = charged.molecule.atoms.keys.first;
      charged.hover(charged.pagePositionOf(corner));
      expect(charged.changeHoveredCharge(1), isTrue);
      expect(charged.molecule.atoms[corner]!.charge, 1);
      expect(charged.hasSelection, isFalse);

      final deleted = Editor()..hover(modelToPage(origin));
      deleted.placeRingAtPointer(6);
      deleted.hover(deleted.pagePositionOf(deleted.molecule.atoms.keys.first));
      expect(deleted.deleteHovered(), isTrue);
      expect(deleted.molecule.atoms, hasLength(5));
      expect(deleted.hasSelection, isFalse);
    });

    test('deleting a ring placed onto a bond keeps the other ring', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin))
        ..clearSelection();
      final bond = editor.molecule.bonds.values.first;
      final middle =
          (editor.molecule.atoms[bond.begin]!.position +
              editor.molecule.atoms[bond.end]!.position) *
          0.5;
      editor
        ..hover(modelToPage(middle))
        ..placeRingAtPointer(6);
      expect(editor.molecule.atoms, hasLength(10));
      expect(editor.selectedAtomIds, hasLength(6));

      expect(editor.deleteSelection(), isTrue);

      expect(editor.molecule.atoms, hasLength(6));
      expect(editor.molecule.bonds, hasLength(6));
    });

    test('a ring from the Templates panel is selected too', () {
      final clicked = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin));
      expect(clicked.selectedAtomIds, hasLength(6));

      final dropped = Editor()
        ..dragRing(RingTemplate.benzene, modelToPage(origin))
        ..dropRing();
      expect(dropped.selectedAtomIds, hasLength(6));
    });

    test('a click inside a ring places no atom there', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin));
      final atoms = editor.molecule.atoms.length;
      final page = modelToPage(origin);
      expect(editor.ringInsideAt(page), hasLength(6));
      editor
        ..press(page)
        ..release(page);
      expect(editor.molecule.atoms, hasLength(atoms));
    });

    test('rotating a ring\'s double bonds is one undo step', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin));
      final before = editor.molecule;
      final ring = editor.ringInsideAt(modelToPage(origin))!;
      expect(editor.canRotateDoubleBonds(ring), isTrue);
      expect(editor.rotateRingDoubleBonds(ring), isTrue);
      expect(doubleBondIds(editor.molecule), isNot(doubleBondIds(before)));
      editor.undo();
      expect(identical(editor.molecule, before), isTrue);
    });

    test('hovering inside a ring highlights it', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin));
      editor.hover(modelToPage(origin));
      expect(editor.drawing.whereType<RingHighlightOp>(), hasLength(1));
      editor.hover(modelToPage(const Point2(10, 0)));
      expect(editor.drawing.whereType<RingHighlightOp>(), isEmpty);
    });

    test('the inside of a ring shows it can be dragged', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin))
        ..hover(modelToPage(origin));
      expect(editor.isOverMovable, isTrue);
    });

    test('dragging from inside a ring moves it in one undo step', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin))
        ..clearSelection();
      final before = editor.molecule;
      final to = modelToPage(const Point2(20, 3));

      editor
        ..press(modelToPage(origin))
        ..move(to);
      // Gone before they could be used, so they aren't shown.
      expect(editor.drawing.whereType<RotationHandleOp>(), isEmpty);
      editor.release(to);

      expect(editor.molecule.atoms, hasLength(6));
      expectRegular(editor.molecule);
      for (final MapEntry(key: id, value: atom) in before.atoms.entries) {
        final moved = editor.molecule.atoms[id]!.position;
        expect(moved.x - atom.position.x, closeTo(20, 1e-9));
        expect(moved.y - atom.position.y, closeTo(3, 1e-9));
      }
      expect(editor.hasSelection, isFalse);
      editor.undo();
      expect(identical(editor.molecule, before), isTrue);
    });

    test('dragging from inside a ring moves what is bonded to it too', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin));
      final corner = editor.molecule.atoms.keys.first;
      editor
        ..press(editor.pagePositionOf(corner))
        ..release(editor.pagePositionOf(corner));
      final substituent = editor.molecule.atoms.keys.last;
      final before = editor.molecule.atoms[substituent]!.position;
      final to = modelToPage(const Point2(20, 3));

      editor
        ..press(modelToPage(origin))
        ..move(to)
        ..release(to);

      final moved = editor.molecule.atoms[substituent]!.position;
      expect(moved.x - before.x, closeTo(20, 1e-9));
      expect(moved.y - before.y, closeTo(3, 1e-9));
    });

    test('a dragged ring snaps and merges as a dragged selection does', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin))
        ..addRingAt(RingTemplate.benzene, modelToPage(const Point2(20, 0)))
        ..clearSelection();
      expect(editor.molecule.atoms, hasLength(12));
      // Dropped a little off the first ring, it lands on it.
      final to = modelToPage(const Point2(0.2, 0.1));

      editor
        ..press(modelToPage(const Point2(20, 0)))
        ..move(to)
        ..release(to);

      expect(editor.molecule.atoms, hasLength(6));
      expect(editor.hasSelection, isFalse);
    });

    test('Esc drops a dragged ring where it was', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin))
        ..clearSelection();
      final before = editor.molecule;

      editor
        ..press(modelToPage(origin))
        ..move(modelToPage(const Point2(5, 0)))
        ..cancel();

      expect(identical(editor.molecule, before), isTrue);
      expect(editor.hasSelection, isFalse);
    });

    test('Shift+drag from inside a ring still selects', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin))
        ..extendsSelection = true;
      final before = editor.molecule;
      final to = modelToPage(const Point2(3, 3));

      editor
        ..press(modelToPage(const Point2(-3, -3)))
        ..move(to)
        ..release(to);

      expect(identical(editor.molecule, before), isTrue);
      expect(editor.selectedAtomIds, hasLength(6));
    });

    test('a key does nothing without the pointer over the drawing', () {
      final editor = Editor();
      expect(editor.placeRingAtPointer(6), isFalse);
    });

    test('a key over an atom puts the ring on it', () {
      final editor = Editor();
      final page = modelToPage(origin);
      editor
        ..press(page)
        ..release(page)
        ..hover(page)
        ..placeRingAtPointer(4);
      expect(editor.molecule.atoms, hasLength(4));
      expect(
        editor.molecule.atoms.values.map((a) => a.position),
        contains(predicate<Point2>((p) => p.distanceTo(origin) < 1e-9)),
      );
    });

    test('a dragged ring shows before it is dropped, in one undo step', () {
      final editor = Editor()
        ..dragRing(RingTemplate.benzene, modelToPage(origin));
      expect(editor.molecule.atoms, isEmpty);
      expect(editor.warnings, isEmpty);

      expect(editor.dropRing(), isTrue);
      expect(editor.molecule.atoms, hasLength(6));
      expect(doubleBonds(editor.molecule), 3);
      expect(editor.dropRing(), isFalse);

      editor.undo();
      expect(editor.molecule.atoms, isEmpty);
    });

    test('the wheel turns a dragged ring, or shifts its bonds on a bond', () {
      final editor = Editor()
        ..dragRing(const RingTemplate(5), modelToPage(origin));
      expect(editor.turnDraggedRing(1), isTrue);
      editor.dragRing(const RingTemplate(5), modelToPage(origin));
      expect(editor.dropRing(), isTrue);
      final ys = [for (final a in editor.molecule.atoms.values) a.position.y];
      final lowest = ys.reduce((a, b) => a < b ? a : b);
      // Unturned, the ring stands on a flat bottom edge of two atoms.
      expect(ys.where((y) => (y - lowest).abs() < 1e-6), hasLength(1));
      expect(editor.turnDraggedRing(1), isFalse);

      Set<int> doubles(Molecule molecule) => {
        for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
          if (bond.order == BondOrder.double) id,
      };
      final onBond = Editor()
        ..addRingAt(const RingTemplate(6), modelToPage(origin));
      final bond = onBond.molecule.bonds.values.first;
      final middle = modelToPage(
        (onBond.molecule.atoms[bond.begin]!.position +
                onBond.molecule.atoms[bond.end]!.position) *
            0.5,
      );
      onBond.dragRing(const RingTemplate(6), middle);
      expect(onBond.turnDraggedRing(1), isFalse);
      onBond
        ..dragRing(const RingTemplate(6), null)
        ..dragRing(RingTemplate.benzene, middle)
        ..dropRing();
      final unshifted = doubles(onBond.molecule);
      onBond
        ..undo()
        ..dragRing(RingTemplate.benzene, middle);
      expect(onBond.turnDraggedRing(1), isTrue);
      onBond.dropRing();
      expect(doubles(onBond.molecule), isNot(unshifted));
    });

    test('a dragged ring stays turned after leaving the canvas', () {
      final page = modelToPage(origin);
      Molecule dropped(void Function(Editor) drag) {
        final editor = Editor()..startRingDrag();
        drag(editor);
        editor.dropRing();
        return editor.molecule;
      }

      List<double> positions(Molecule m) => [
        for (final a in m.atoms.values) ...[a.position.x, a.position.y],
      ];
      final turned = dropped(
        (editor) => editor
          ..dragRing(const RingTemplate(5), page)
          ..turnDraggedRing(1)
          ..dragRing(const RingTemplate(5), null)
          ..dragRing(const RingTemplate(5), page),
      );
      final unturned = dropped(
        (editor) => editor.dragRing(const RingTemplate(5), page),
      );
      expect(positions(turned), isNot(positions(unturned)));

      final again = Editor()
        ..dragRing(const RingTemplate(5), page)
        ..turnDraggedRing(1)
        ..dragRing(const RingTemplate(5), null)
        ..startRingDrag()
        ..dragRing(const RingTemplate(5), page)
        ..dropRing();
      expect(positions(again.molecule), positions(unturned));
    });

    test('Delete over the inside of a ring deletes it', () {
      final editor = Editor()
        ..addRingAt(RingTemplate.benzene, modelToPage(origin))
        ..hover(modelToPage(origin));
      expect(editor.deleteHovered(), isTrue);
      expect(editor.molecule.atoms, isEmpty);
    });

    test('a ring can be unsaturated while double bonds still fit', () {
      final editor = Editor()
        ..addRingAt(const RingTemplate(6), modelToPage(origin));
      final ring = editor.ringInsideAt(modelToPage(origin))!;
      expect(editor.canUnsaturateRing(ring), isTrue);
      editor.setBondOrder(editor.molecule.bonds.keys.first, BondOrder.double);
      expect(editor.isRingSaturated(ring), isFalse);
      expect(editor.canUnsaturateRing(ring), isTrue);
      editor.setRingSaturated(ring, false);
      expect(editor.canUnsaturateRing(ring), isFalse);
    });

    test('a drag that leaves the canvas adds nothing', () {
      final editor = Editor()
        ..dragRing(RingTemplate.benzene, modelToPage(origin))
        ..dragRing(RingTemplate.benzene, null);
      expect(editor.dropRing(), isFalse);
      expect(editor.molecule.atoms, isEmpty);
      expect(editor.canUndo, isFalse);
    });

    test('a ring chosen without a place avoids the drawing', () {
      final editor = Editor()
        ..addRingAt(const RingTemplate(6), modelToPage(origin));
      expect(editor.molecule.atoms, hasLength(6));
      editor.addRingAt(RingTemplate.benzene, modelToPage(origin));
      expect(editor.molecule.atoms, hasLength(12));
      expect(doubleBonds(editor.molecule), 3);
      final xs = [for (final a in editor.molecule.atoms.values) a.position.x]
        ..sort();
      expect(xs[6] - xs[5], greaterThan(modelBondLength));
    });

    test('a ring chosen without a place avoids texts too, in view', () {
      const view = (topLeft: Point2(0, 0), bottomRight: Point2(400, 300));
      const middle = Point2(200, 150);
      final editor = Editor()
        ..visiblePage = view
        ..setText(null, middle, const [TextRun('- NAD+')]);
      final text = editor.drawingBounds!;

      editor.addRingAt(RingTemplate.benzene, middle);

      final ring = [
        for (final atom in editor.molecule.atoms.values)
          modelToPage(atom.position),
      ];
      expect(ring, hasLength(6));
      for (final corner in ring) {
        expect(corner.x, inInclusiveRange(0, 400));
        expect(corner.y, inInclusiveRange(0, 300));
        final clear =
            corner.x < text.topLeft.x - AcsStyle.bondLength ||
            corner.x > text.bottomRight.x + AcsStyle.bondLength ||
            corner.y < text.topLeft.y - AcsStyle.bondLength ||
            corner.y > text.bottomRight.y + AcsStyle.bondLength;
        expect(clear, isTrue);
      }
    });

    test('without room in view, a ring goes right of the drawing', () {
      const view = (topLeft: Point2(0, 0), bottomRight: Point2(60, 60));
      const middle = Point2(30, 30);
      final editor = Editor()
        ..visiblePage = view
        ..addRingAt(RingTemplate.benzene, middle);
      final first = editor.molecule.atoms.keys.toSet();
      final right = first
          .map((id) => modelToPage(editor.molecule.atoms[id]!.position).x)
          .reduce(math.max);

      editor.addRingAt(RingTemplate.benzene, middle);

      final second = editor.molecule.atoms.keys.toSet().difference(first);
      expect(second, hasLength(6));
      for (final id in second) {
        expect(
          modelToPage(editor.molecule.atoms[id]!.position).x,
          greaterThan(right + AcsStyle.bondLength),
        );
      }
    });
  });

  group('without snapping, as with Shift', () {
    Editor withAtom() => Editor()
      ..press(modelToPage(origin))
      ..release(modelToPage(origin));

    test('a ring goes around the pointer instead of onto an atom', () {
      final snapped = withAtom()..hover(modelToPage(origin));
      snapped.placeRingAtPointer(6);
      expect(snapped.molecule.atoms, hasLength(6));

      final free = withAtom()
        ..snaps = false
        ..hover(modelToPage(origin));
      free.placeRingAtPointer(6);
      expect(free.molecule.atoms, hasLength(7));
    });
  });

  test('a ring dragged to the edge stays on the page in view', () {
    final editor = Editor()
      ..visiblePage = (
        topLeft: const Point2(0, 0),
        bottomRight: const Point2(400, 300),
      );

    editor
      ..dragRing(RingTemplate.benzene, const Point2(0, 0))
      ..dropRing();

    expect(editor.molecule.atoms, hasLength(6));
    for (final atom in editor.molecule.atoms.values) {
      final page = modelToPage(atom.position);
      expect(page.x, greaterThan(0));
      expect(page.y, greaterThan(0));
    }
  });
}

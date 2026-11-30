// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

final carbon = ChemicalElement.parse('C');
final oxygen = ChemicalElement.parse('O');

bool same(Molecule a, Molecule b) =>
    sameStructure(a, a.atoms.keys, b, b.atoms.keys);

/// [molecule] turned by [degrees] around the origin, and mirrored left to
/// right first when [mirrored], with its atom ids shifted by [shift] and
/// listed backwards, so nothing matches by id or position.
Molecule redrawn(
  Molecule molecule, {
  double degrees = 0,
  bool mirrored = false,
  int shift = 10,
  BondStereo Function(BondStereo)? stereo,
}) {
  final angle = degrees * math.pi / 180;
  Point2 moved(Point2 point) {
    final x = mirrored ? -point.x : point.x;
    return Point2(
      x * math.cos(angle) - point.y * math.sin(angle),
      x * math.sin(angle) + point.y * math.cos(angle),
    );
  }

  return Molecule(
    atoms: {
      for (final id in molecule.atoms.keys.toList().reversed)
        id + shift: Atom(
          molecule.atoms[id]!.element,
          position: moved(molecule.atoms[id]!.position),
          charge: molecule.atoms[id]!.charge,
          alias: molecule.atoms[id]!.alias,
        ),
    },
    bonds: {
      for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
        id + shift: Bond(
          bond.begin + shift,
          bond.end + shift,
          order: bond.order,
          stereo: (stereo ?? (s) => s)(bond.stereo),
        ),
    },
  );
}

/// (R)- or (S)-butan-2-ol, with the OH on a wedge or a hash.
Molecule butanol({required BondStereo oh}) => Molecule(
  atoms: {
    0: Atom(carbon, position: const Point2(0, 0)),
    1: Atom(carbon, position: const Point2(1.3, 0.75)),
    2: Atom(carbon, position: const Point2(2.6, 0)),
    3: Atom(carbon, position: const Point2(3.9, 0.75)),
    4: Atom(oxygen, position: const Point2(1.3, 2.25)),
  },
  bonds: {
    0: const Bond(0, 1),
    1: const Bond(1, 2),
    2: const Bond(2, 3),
    3: Bond(1, 4, stereo: oh),
  },
);

Molecule but2ene({required bool trans}) => Molecule(
  atoms: {
    0: Atom(carbon, position: const Point2(0, 0)),
    1: Atom(carbon, position: const Point2(1.3, 0.75)),
    2: Atom(carbon, position: const Point2(2.6, 0)),
    3: Atom(carbon, position: Point2(3.9, trans ? 0.75 : -0.75)),
  },
  bonds: {
    0: const Bond(0, 1),
    1: const Bond(1, 2, order: BondOrder.double),
    2: const Bond(2, 3),
  },
);

/// Toluene with its ring's double bonds starting at [first], 0 or 1.
Molecule toluene(int first) {
  final ring = [
    for (var i = 0; i < 6; i++)
      Point2(1.5 * math.cos(i * math.pi / 3), 1.5 * math.sin(i * math.pi / 3)),
  ];
  return Molecule(
    atoms: {
      for (var i = 0; i < 6; i++) i: Atom(carbon, position: ring[i]),
      6: Atom(carbon, position: const Point2(3, 0)),
    },
    bonds: {
      for (var i = 0; i < 6; i++)
        i: Bond(
          i,
          (i + 1) % 6,
          order: i % 2 == first ? BondOrder.double : BondOrder.single,
        ),
      6: const Bond(0, 6),
    },
  );
}

/// Naphthalene with its double bonds at [doubles]: bonds 0 to 5 go round
/// one ring and 5 to 10 round the other, sharing bond 5.
Molecule naphthalene(Set<int> doubles) {
  final atoms = [
    for (var i = 0; i < 6; i++)
      Point2(1.5 * math.cos(i * math.pi / 3), 1.5 * math.sin(i * math.pi / 3)),
    for (var i = 1; i < 5; i++)
      Point2(
        2.25 + 1.5 * math.cos((2 - i) * math.pi / 3),
        -1.5 * math.sin(math.pi / 3) + 1.5 * math.sin((2 - i) * math.pi / 3),
      ),
  ];
  final pairs = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0)];
  return Molecule(
    atoms: {for (final (i, at) in atoms.indexed) i: Atom(carbon, position: at)},
    bonds: {
      for (final (i, (begin, end)) in [
        ...pairs,
        (0, 6),
        (6, 7),
        (7, 8),
        (8, 9),
        (9, 5),
      ].indexed)
        i: Bond(
          begin,
          end,
          order: doubles.contains(i) ? BondOrder.double : BondOrder.single,
        ),
    },
  );
}

void main() {
  test('finds a structure the same however it is turned and numbered', () {
    final ethanol = Molecule(
      atoms: {
        0: Atom(carbon, position: const Point2(0, 0)),
        1: Atom(carbon, position: const Point2(1.3, 0.75)),
        2: Atom(oxygen, position: const Point2(2.6, 0)),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
    );
    final ether = Molecule(
      atoms: {
        0: Atom(carbon, position: const Point2(0, 0)),
        1: Atom(oxygen, position: const Point2(1.3, 0.75)),
        2: Atom(carbon, position: const Point2(2.6, 0)),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
    );

    expect(same(ethanol, redrawn(ethanol, degrees: 90)), isTrue);
    expect(same(ethanol, ether), isFalse);
  });

  test('reads groups as their atoms', () {
    final drawnOut = Molecule(
      atoms: {
        0: Atom(carbon, position: const Point2(0, 0)),
        1: Atom(oxygen, position: const Point2(1.3, 0.75)),
        2: Atom(carbon, position: const Point2(2.6, 0)),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
    );
    final withGroup = Molecule(
      atoms: {
        0: Atom(carbon, position: const Point2(0, 0)),
        1: Atom(oxygen, position: const Point2(1.3, 0.75), alias: 'OMe'),
      },
      bonds: {0: const Bond(0, 1)},
    );

    expect(same(drawnOut, withGroup), isTrue);
  });

  test('takes both Kekulé forms of a benzene ring for the same', () {
    expect(same(toluene(0), toluene(1)), isTrue);
  });

  test('takes every Kekulé form of naphthalene for the same', () {
    final bothAlternate = naphthalene({1, 3, 5, 7, 9});
    final oneAlternates = naphthalene({0, 2, 4, 7, 9});

    expect(same(bothAlternate, oneAlternates), isTrue);
    expect(same(bothAlternate, redrawn(oneAlternates, degrees: 60)), isTrue);
  });

  test('tells enantiomers apart', () {
    final wedged = butanol(oh: BondStereo.wedge);
    final hashed = butanol(oh: BondStereo.hash);

    expect(same(wedged, hashed), isFalse);
    expect(same(wedged, redrawn(wedged, degrees: 180)), isTrue);
    expect(same(wedged, redrawn(hashed, mirrored: true)), isTrue);
    expect(same(wedged, redrawn(wedged, mirrored: true)), isFalse);
  });

  test('tells a stereocentre from one left open', () {
    final open = butanol(oh: BondStereo.none);

    expect(same(open, butanol(oh: BondStereo.wedge)), isFalse);
    expect(same(open, redrawn(open, degrees: 45)), isTrue);
  });

  test('tells cis from trans', () {
    final trans = but2ene(trans: true);
    final cis = but2ene(trans: false);

    expect(same(trans, cis), isFalse);
    expect(same(trans, redrawn(trans, degrees: 180)), isTrue);
    expect(same(trans, redrawn(trans, mirrored: true, degrees: 30)), isTrue);
    expect(same(cis, redrawn(cis, degrees: 90)), isTrue);
  });

  test('compares only the atoms given', () {
    final two = Molecule(
      atoms: {
        0: Atom(carbon, position: const Point2(0, 0)),
        1: Atom(oxygen, position: const Point2(1.3, 0.75)),
        2: Atom(oxygen, position: const Point2(5, 0)),
      },
      bonds: {0: const Bond(0, 1)},
    );
    final water = Molecule(atoms: {7: Atom(oxygen)});

    expect(sameStructure(two, [2], water, [7]), isTrue);
    expect(sameStructure(two, [0, 1], water, [7]), isFalse);
  });
}

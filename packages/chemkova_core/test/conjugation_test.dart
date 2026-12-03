// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

/// A ring of [symbols] in order, with double bonds after the atoms in
/// [doubles], so 0 is the bond from atom 0 to atom 1.
Molecule ring(
  List<String> symbols, {
  Set<int> doubles = const {},
  Map<int, int> charges = const {},
}) => chain(symbols, doubles: doubles, charges: charges, closed: true);

Molecule chain(
  List<String> symbols, {
  Set<int> doubles = const {},
  Map<int, int> charges = const {},
  bool closed = false,
}) {
  final n = symbols.length;
  return Molecule(
    atoms: {
      for (var i = 0; i < n; i++)
        i: Atom(ChemicalElement.parse(symbols[i]), charge: charges[i] ?? 0),
    },
    bonds: {
      for (var i = 0; i < (closed ? n : n - 1); i++)
        i: Bond(
          i,
          (i + 1) % n,
          order: doubles.contains(i) ? BondOrder.double : BondOrder.single,
        ),
    },
  );
}

Molecule withBond(Molecule molecule, int begin, int end, [BondOrder? order]) =>
    molecule
        .addBond(Bond(begin, end, order: order ?? BondOrder.single))
        .$1;

(Molecule, int) withAtom(Molecule molecule, String symbol, {int charge = 0}) =>
    molecule.addAtom(Atom(ChemicalElement.parse(symbol), charge: charge));

final benzene = ring(['C', 'C', 'C', 'C', 'C', 'C'], doubles: {0, 2, 4});

int aromaticCount(Molecule molecule) => aromaticRings(molecule).length;

/// [molecule] with its aromatic rings drawn with circles.
Molecule circled(Molecule molecule) => delocalise(molecule, [
  for (final ring in aromaticRings(molecule)) ...ringBonds(molecule, ring),
]);

Molecule delocalisedAll(Molecule molecule) => Molecule(
  atoms: molecule.atoms,
  bonds: {
    for (final MapEntry(:key, :value) in molecule.bonds.entries)
      key: value.withDelocalised(true),
  },
);

void main() {
  group('findRings', () {
    test('finds each ring of naphthalene once', () {
      var naphthalene = ring(
        ['C', 'C', 'C', 'C', 'C', 'C'],
        doubles: {0, 2, 4},
      );
      int add(String symbol) {
        final int id;
        (naphthalene, id) = withAtom(naphthalene, symbol);
        return id;
      }

      final a = add('C');
      final b = add('C');
      final c = add('C');
      final d = add('C');
      naphthalene = withBond(naphthalene, 0, a);
      naphthalene = withBond(naphthalene, a, b, BondOrder.double);
      naphthalene = withBond(naphthalene, b, c);
      naphthalene = withBond(naphthalene, c, d, BondOrder.double);
      naphthalene = withBond(naphthalene, d, 5);
      final rings = findRings(naphthalene);
      expect(rings, hasLength(2));
      expect(rings.every((ring) => ring.length == 6), isTrue);
      expect(aromaticCount(naphthalene), 2);
    });

    test('finds none in a chain', () {
      expect(findRings(chain(['C', 'C', 'C'])), isEmpty);
    });
  });

  group('aromaticRings', () {
    test('finds benzene aromatic', () {
      expect(aromaticCount(benzene), 1);
    });

    test('finds rings with sp3 atoms non-aromatic', () {
      expect(
        aromaticCount(ring(['C', 'C', 'C', 'C', 'C', 'C'], doubles: {0, 2})),
        0,
      );
    });

    test('counts lone pairs of pyrrole, furan and thiophene', () {
      for (final hetero in ['N', 'O', 'S']) {
        expect(
          aromaticCount(ring([hetero, 'C', 'C', 'C', 'C'], doubles: {1, 3})),
          1,
          reason: hetero,
        );
      }
    });

    test('finds pyridine and pyridinium aromatic', () {
      final pyridine = ring(['N', 'C', 'C', 'C', 'C', 'C'], doubles: {0, 2, 4});
      expect(aromaticCount(pyridine), 1);
      final pyridinium = ring(
        ['N', 'C', 'C', 'C', 'C', 'C'],
        doubles: {0, 2, 4},
        charges: {0: 1},
      );
      expect(aromaticCount(pyridinium), 1);
    });

    test('counts charges of cyclopentadienyl, tropylium, cyclopropenyl', () {
      expect(
        aromaticCount(
          ring(['C', 'C', 'C', 'C', 'C'], doubles: {1, 3}, charges: {0: -1}),
        ),
        1,
      );
      expect(
        aromaticCount(
          ring(['C', 'C', 'C', 'C', 'C'], doubles: {1, 3}, charges: {0: 1}),
        ),
        0,
      );
      expect(
        aromaticCount(
          ring(
            ['C', 'C', 'C', 'C', 'C', 'C', 'C'],
            doubles: {1, 3, 5},
            charges: {0: 1},
          ),
        ),
        1,
      );
      expect(
        aromaticCount(ring(['C', 'C', 'C'], doubles: {1}, charges: {0: 1})),
        1,
      );
    });

    test('finds antiaromatic rings non-aromatic', () {
      expect(aromaticCount(ring(['C', 'C', 'C', 'C'], doubles: {0, 2})), 0);
      expect(
        aromaticCount(
          ring(['C', 'C', 'C', 'C', 'C', 'C', 'C', 'C'], doubles: {0, 2, 4, 6}),
        ),
        0,
      );
    });

    test('counts exocyclic C=O as an empty p orbital, but not C=C', () {
      // 2-Pyridone: N1H, C2(=O), C3=C4, C5=C6.
      var pyridone = ring(['N', 'C', 'C', 'C', 'C', 'C'], doubles: {2, 4});
      final int oxygen;
      (pyridone, oxygen) = withAtom(pyridone, 'O');
      pyridone = withBond(pyridone, 1, oxygen, BondOrder.double);
      expect(aromaticCount(pyridone), 1);

      var benzoquinone = ring(
        ['C', 'C', 'C', 'C', 'C', 'C'],
        doubles: {1, 4},
      );
      for (final at in [0, 3]) {
        final int o;
        (benzoquinone, o) = withAtom(benzoquinone, 'O');
        benzoquinone = withBond(benzoquinone, at, o, BondOrder.double);
      }
      expect(aromaticCount(benzoquinone), 0);

      var fulvene = ring(['C', 'C', 'C', 'C', 'C'], doubles: {1, 3});
      final int methylene;
      (fulvene, methylene) = withAtom(fulvene, 'C');
      fulvene = withBond(fulvene, 0, methylene, BondOrder.double);
      expect(aromaticCount(fulvene), 0);
    });

    test('finds azulene aromatic through its outline', () {
      // Atoms 0–6 the seven-ring, 0 and 6 shared with the five-ring 6, 7,
      // 8, 9, 0. Kekulé: 0=1, 2=3, 4=5, 6=7, 8=9.
      var azulene = chain(
        ['C', 'C', 'C', 'C', 'C', 'C', 'C'],
        doubles: {0, 2, 4},
        closed: true,
      );
      final ids = <int>[];
      for (var i = 0; i < 3; i++) {
        final int id;
        (azulene, id) = withAtom(azulene, 'C');
        ids.add(id);
      }
      azulene = withBond(azulene, 6, ids[0], BondOrder.double);
      azulene = withBond(azulene, ids[0], ids[1]);
      azulene = withBond(azulene, ids[1], ids[2], BondOrder.double);
      azulene = withBond(azulene, ids[2], 0);
      expect(aromaticCount(azulene), 2);
    });

    test('leaves out rings with free text', () {
      final labelled = benzene.replaceAtom(
        5,
        Atom(ChemicalElement.parse('C'), alias: 'X'),
      );
      expect(aromaticCount(labelled), 0);
    });
  });

  group('rings missing a charge', () {
    /// Cyclopentadiene with its CH₂ a hydrogen short, as in ferrocene.
    Molecule cp() {
      final molecule = ring(['C', 'C', 'C', 'C', 'C'], doubles: {0, 2});
      return molecule.replaceAtom(
        4,
        Atom(ChemicalElement.parse('C'), explicitHydrogens: 1),
      );
    }

    test('are aromatic only when asked for', () {
      expect(aromaticRings(cp()), isEmpty);
      expect(aromaticRings(cp(), missingCharges: true), hasLength(1));
      expect(
        aromaticRings(
          ring(['C', 'C', 'C', 'C', 'C'], doubles: {0, 2}),
          missingCharges: true,
        ),
        isEmpty,
      );
    });

    test('name the carbon and the charge it needs once circled', () {
      final circled = delocalise(cp(), cp().bonds.keys);
      expect(circledRings(circled), isEmpty);
      expect(circledRings(circled, missingCharges: true), hasLength(1));
      expect(chargesMissing(circled), {4: -1});
      expect(chargesMissing(cp()), isEmpty);
    });

    test('a short carbon has a p orbital', () {
      expect(conjugatedBonds(cp()), hasLength(5));
    });
  });

  group('conjugatedSystems', () {
    test('finds the allyl cation and butadiene', () {
      final allyl = chain(['C', 'C', 'C'], doubles: {0}, charges: {2: 1});
      expect(conjugatedSystems(allyl), [
        {0, 1},
      ]);
      final butadiene = chain(['C', 'C', 'C', 'C'], doubles: {0, 2});
      expect(conjugatedSystems(butadiene), [
        {0, 1, 2},
      ]);
    });

    test('finds an enolate and a carboxylate', () {
      final enolate = chain(['O', 'C', 'C'], doubles: {1}, charges: {0: -1});
      expect(conjugatedSystems(enolate), [
        {0, 1},
      ]);
      final carboxylate = chain(
        ['O', 'C', 'O'],
        doubles: {0},
        charges: {2: -1},
      );
      expect(conjugatedSystems(carboxylate), [
        {0, 1},
      ]);
    });

    test('finds none for isolated double bonds or sp3 links', () {
      expect(conjugatedSystems(chain(['C', 'C'], doubles: {0})), isEmpty);
      expect(
        conjugatedSystems(chain(['C', 'C', 'C', 'C', 'C'], doubles: {0, 3})),
        isEmpty,
      );
      final ammonium = chain(['N', 'C', 'C'], doubles: {1}, charges: {0: 1});
      expect(conjugatedSystems(ammonium), isEmpty);
    });
  });

  group('delocalise and localise', () {
    test('circles an aromatic ring and takes the circle away', () {
      final all = benzene.bonds.keys;
      final drawn = delocalise(benzene, all);
      expect(drawn.bonds.values.every((bond) => bond.delocalised), isTrue);
      expect(circledRings(drawn), hasLength(1));
      // The Kekulé structure stays underneath.
      expect(drawn.bonds[0]!.order, BondOrder.double);
      final back = localise(drawn, all);
      expect(back.bonds.values.any((bond) => bond.delocalised), isFalse);
    });

    test("marks only the bonds it's given", () {
      final allyl = chain(['C', 'C', 'C'], doubles: {0}, charges: {2: 1});
      expect(conjugatedBonds(allyl), {0, 1});
      expect(delocalisedBonds(delocalise(allyl, [1])), {1});
      expect(delocalisedBonds(delocalise(allyl, [0, 1])), {0, 1});
      final partly = localise(delocalise(benzene, benzene.bonds.keys), [2]);
      expect(circledRings(partly), isEmpty);
      expect(delocalisedBonds(partly), hasLength(5));
    });

    test('leaves out bonds outside conjugated systems', () {
      final propene = chain(['C', 'C', 'C'], doubles: {0});
      expect(identical(delocalise(propene, [0, 1]), propene), isTrue);
    });

    test('circles fused aromatic rings one at a time', () {
      var indole = ring(['C', 'C', 'C', 'C', 'C', 'C'], doubles: {0, 2, 4});
      final ids = <int>[];
      for (final symbol in ['N', 'C', 'C']) {
        final int id;
        (indole, id) = withAtom(indole, symbol);
        ids.add(id);
      }
      indole = withBond(indole, 0, ids[0]);
      indole = withBond(indole, ids[0], ids[1]);
      indole = withBond(indole, ids[1], ids[2], BondOrder.double);
      indole = withBond(indole, ids[2], 5);
      final rings = aromaticRings(indole);
      expect(rings, hasLength(2));
      final one = delocalise(indole, ringBonds(indole, rings.first));
      expect(circledRings(one), hasLength(1));
      expect(circledRings(circled(indole)), hasLength(2));
    });

    test('keeps only marks that are still in a conjugated system', () {
      final propane = delocalisedAll(chain(['C', 'C', 'C']));
      expect(delocalisedBonds(propane), isEmpty);
      final cleared = withValidDelocalisation(propane);
      expect(cleared.bonds.values.any((bond) => bond.delocalised), isFalse);
      final drawn = circled(benzene);
      expect(identical(withValidDelocalisation(drawn), drawn), isTrue);
    });
  });

  group('SMILES of circled rings', () {
    test('writes lower-case aromatic atoms', () {
      expect(writeSmiles(circled(benzene)), 'c1ccccc1');
      expect(writeSmiles(benzene), 'C1=CC=CC=C1');
    });

    test('writes [nH] for pyrrole and plain n for pyridine', () {
      final pyrrole = ring(['N', 'C', 'C', 'C', 'C'], doubles: {1, 3});
      expect(writeSmiles(circled(pyrrole)), '[nH]1cccc1');
      final pyridine = ring(['N', 'C', 'C', 'C', 'C', 'C'], doubles: {0, 2, 4});
      expect(writeSmiles(circled(pyridine)), 'n1ccccc1');
    });

    test('writes charged aromatic rings', () {
      final anion = ring(
        ['C', 'C', 'C', 'C', 'C'],
        doubles: {1, 3},
        charges: {0: -1},
      );
      expect(writeSmiles(circled(anion)), '[cH-]1cccc1');
      final tropylium = ring(
        ['C', 'C', 'C', 'C', 'C', 'C', 'C'],
        doubles: {1, 3, 5},
        charges: {0: 1},
      );
      expect(writeSmiles(circled(tropylium)), '[cH+]1cccccc1');
    });

    test('marks the single bond between two aromatic rings', () {
      var biphenyl = benzene;
      final ids = <int>[];
      for (var i = 0; i < 6; i++) {
        final int id;
        (biphenyl, id) = withAtom(biphenyl, 'C');
        ids.add(id);
      }
      for (var i = 0; i < 6; i++) {
        biphenyl = withBond(
          biphenyl,
          ids[i],
          ids[(i + 1) % 6],
          i.isEven ? BondOrder.double : BondOrder.single,
        );
      }
      biphenyl = withBond(biphenyl, 0, ids[0]);
      biphenyl = circled(biphenyl);
      expect(writeSmiles(biphenyl), 'c1(ccccc1)-c1ccccc1');
    });

    test('writes substituents on aromatic atoms as usual', () {
      var phenol = benzene;
      final int oxygen;
      (phenol, oxygen) = withAtom(phenol, 'O');
      phenol = circled(withBond(phenol, 0, oxygen));
      expect(writeSmiles(phenol), 'c1(ccccc1)O');
    });

    test('writes the Kekulé structure of other delocalised bonds', () {
      final allyl = chain(['C', 'C', 'C'], doubles: {0}, charges: {2: 1});
      expect(writeSmiles(delocalise(allyl, [0, 1])), 'C=C[CH2+]');
    });
  });

  test('ChemKova files keep delocalised bonds', () {
    final read = readChemKovaFile(
      writeChemKovaFile(Document(molecule: circled(benzene))),
    );
    expect(circledRings(read.molecule), hasLength(1));
  });
}

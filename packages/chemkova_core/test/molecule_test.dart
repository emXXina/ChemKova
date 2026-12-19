// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

final carbon = Atom(ChemicalElement.parse('C'));

void main() {
  group('validation', () {
    test('rejects a bond to a missing atom', () {
      expect(
        () => Molecule(atoms: {0: carbon}, bonds: {0: const Bond(0, 1)}),
        throwsArgumentError,
      );
    });

    test('rejects a bond from an atom to itself', () {
      expect(
        () => Molecule(atoms: {0: carbon}, bonds: {0: const Bond(0, 0)}),
        throwsArgumentError,
      );
    });

    test('rejects a duplicate bond, even when reversed', () {
      expect(
        () => Molecule(
          atoms: {0: carbon, 1: carbon},
          bonds: {0: const Bond(0, 1), 1: const Bond(1, 0)},
        ),
        throwsArgumentError,
      );
    });
  });

  group('editing', () {
    test('returns a new molecule and leaves the original unchanged', () {
      final original = Molecule();
      final (edited, id) = original.addAtom(carbon);

      expect(original.atoms, isEmpty);
      expect(edited.atoms.keys, [id]);
    });

    test('removing an atom also removes its bonds', () {
      final molecule = Molecule(
        atoms: {0: carbon, 1: carbon, 2: carbon},
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );

      final edited = molecule.removeAtom(1);

      expect(edited.atoms.keys, unorderedEquals([0, 2]));
      expect(edited.bonds, isEmpty);
      expect(edited.bondIdsOf(0), isEmpty);
    });

    test('does not reuse an id after the newest atom is removed', () {
      final (withAtom, firstId) = Molecule().addAtom(carbon);
      final (reAdded, secondId) = withAtom.removeAtom(firstId).addAtom(carbon);

      expect(secondId, isNot(firstId));
      expect(reAdded.atoms.keys, [secondId]);
    });

    test('does not reuse a bond id after the newest bond is removed', () {
      final molecule = Molecule(atoms: {0: carbon, 1: carbon});
      final (withBond, firstId) = molecule.addBond(const Bond(0, 1));
      final (_, secondId) = withBond
          .removeBond(firstId)
          .addBond(const Bond(0, 1));

      expect(secondId, isNot(firstId));
    });

    test('moves a bond to the end or start, keeping its id', () {
      final molecule = Molecule(
        atoms: {0: carbon, 1: carbon, 2: carbon, 3: carbon},
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2), 2: const Bond(2, 3)},
      );

      expect(molecule.moveBondToEnd(0).bonds.keys, [1, 2, 0]);
      expect(molecule.moveBondToStart(2).bonds.keys, [2, 0, 1]);
      expect(molecule.moveBondToEnd(0).bonds[0], const Bond(0, 1));
      final (_, id) = molecule.moveBondToStart(2).addBond(const Bond(0, 3));
      expect(id, 3);
      expect(() => molecule.moveBondToEnd(5), throwsArgumentError);
    });

    test('replaces several atoms at once, keeping the bonds and the order', () {
      final molecule = Molecule(
        atoms: {0: carbon, 1: carbon, 2: carbon},
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );
      final moved = Atom(
        ChemicalElement.parse('O'),
        position: const Point2(3, 4),
      );

      final replaced = molecule.replaceAtoms({2: moved, 0: moved});

      expect(replaced.atoms.keys, [0, 1, 2]);
      expect(replaced.atoms[0], same(moved));
      expect(replaced.atoms[1], same(carbon));
      expect(replaced.atoms[2], same(moved));
      expect(replaced.bonds, molecule.bonds);
      expect(replaced.bondIdsOf(1), [0, 1]);
      final (_, id) = replaced.addAtom(carbon);
      expect(id, 3);
      expect(molecule.replaceAtoms(const {}), same(molecule));
      expect(() => molecule.replaceAtoms({5: moved}), throwsArgumentError);
    });

    test('replacing a missing atom or bond is an error', () {
      expect(() => Molecule().replaceAtom(0, carbon), throwsArgumentError);
      expect(
        () => Molecule().replaceBond(0, const Bond(0, 1)),
        throwsArgumentError,
      );
    });
  });

  group('hydrogens', () {
    test('are recalculated when bonds change', () {
      final molecule = Molecule(atoms: {0: carbon, 1: carbon});
      expect(molecule.hydrogenCount(0), 4);

      final (bonded, _) = molecule.addBond(
        const Bond(0, 1, order: BondOrder.double),
      );
      expect(bonded.hydrogenCount(0), 2);
    });

    test('a fixed count overrides the valence model', () {
      final molecule = Molecule(
        atoms: {0: Atom(ChemicalElement.parse('C'), explicitHydrogens: 1)},
      );
      expect(molecule.hydrogenCount(0), 1);
    });
  });

  group('valence problems', () {
    test('flags more electron pairs than the valence shell holds', () {
      Molecule bonded(
        int pairs, {
        int charge = 0,
        String symbol = 'O',
        bool bond = true,
      }) => Molecule(
        atoms: {
          0: Atom(
            ChemicalElement.parse(symbol),
            charge: charge,
            electronPairs: [
              for (var i = 0; i < pairs; i++) const ElectronPair(),
            ],
          ),
          1: carbon,
        },
        bonds: {if (bond) 0: const Bond(0, 1)},
      );
      expect(bonded(2).hasTooManyElectronPairs(0), isFalse);
      expect(bonded(3).hasTooManyElectronPairs(0), isTrue);
      // O⁻ has seven electrons: one bond and three pairs.
      expect(bonded(3, charge: -1).hasTooManyElectronPairs(0), isFalse);
      expect(bonded(3, symbol: 'Cl').hasTooManyElectronPairs(0), isFalse);
      expect(bonded(4, symbol: 'Cl').hasTooManyElectronPairs(0), isTrue);
      expect(bonded(1, symbol: 'Fe').hasTooManyElectronPairs(0), isFalse);
      expect(
        bonded(1, charge: -1, symbol: 'H', bond: false)
            .hasTooManyElectronPairs(0),
        isFalse,
      );
      expect(bonded(1, symbol: 'H').hasTooManyElectronPairs(0), isTrue);
    });

    test('electron pairs take hydrogens away, and molfiles keep that', () {
      final carbene = Molecule(
        atoms: {
          0: carbon,
          1: Atom(carbon.element, electronPairs: const [ElectronPair()]),
          2: carbon,
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );
      expect(carbene.hydrogenCount(1), 0);
      expect(carbene.hasTooManyElectronPairs(1), isFalse);

      final read = readMolfile(writeMolfile(carbene));
      expect(read.hydrogenCount(1), 0);
      expect(read.atoms[1]!.electronPairs, isEmpty);
    });

    test('flags a carbon with five bonds', () {
      final molecule = Molecule(
        atoms: {for (var i = 0; i < 6; i++) i: carbon},
        bonds: {for (var i = 1; i < 6; i++) i: Bond(0, i)},
      );
      expect(molecule.hasValenceProblem(0), isTrue);
      expect(molecule.hasValenceProblem(1), isFalse);
    });

    test('allows hypervalent sulfur and chlorine', () {
      final oxygen = Atom(ChemicalElement.parse('O'));
      for (final (symbol, charge) in [('S', 0), ('Cl', 0)]) {
        final molecule = Molecule(
          atoms: {
            0: Atom(ChemicalElement.parse(symbol), charge: charge),
            1: oxygen,
            2: oxygen,
          },
          bonds: {
            0: const Bond(0, 1, order: BondOrder.double),
            1: const Bond(0, 2, order: BondOrder.double),
          },
        );
        expect(molecule.hasValenceProblem(0), isFalse, reason: symbol);
      }
    });

    test('flags a hydrogen with two bonds', () {
      final molecule = Molecule(
        atoms: {0: Atom(ChemicalElement.parse('H')), 1: carbon, 2: carbon},
        bonds: {0: const Bond(0, 1), 1: const Bond(0, 2)},
      );
      expect(molecule.hasValenceProblem(0), isTrue);
      expect(molecule.hasValenceProblem(1), isFalse);
      expect(molecule.hydrogenCount(0), 0);
    });

    test('never flags metals', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(ChemicalElement.parse('Fe')),
          for (var i = 1; i < 8; i++) i: carbon,
        },
        bonds: {for (var i = 1; i < 8; i++) i: Bond(0, i)},
      );
      expect(molecule.hasValenceProblem(0), isFalse);
    });
  });

  group('aliases', () {
    final aliased = Molecule(
      atoms: {
        0: carbon,
        1: Atom(ChemicalElement.parse('C'), alias: 'COOH'),
        for (var i = 2; i < 6; i++) i: carbon,
      },
      bonds: {0: const Bond(0, 1), for (var i = 2; i < 6; i++) i: Bond(1, i)},
    );

    test('get no implicit hydrogens', () {
      expect(aliased.hydrogenCount(1), 0);
    });

    test('are never flagged for their bonds', () {
      expect(aliased.hasValenceProblem(1), isFalse);
      expect(aliased.hasUnfilledValence(1), isFalse);
    });
  });

  group('unfilled valence', () {
    Molecule withEnd(Atom end) =>
        Molecule(atoms: {0: carbon, 1: end}, bonds: {0: const Bond(0, 1)});

    test('flags a chain end with too few fixed hydrogens', () {
      final molecule = withEnd(
        Atom(ChemicalElement.parse('C'), explicitHydrogens: 2),
      );
      expect(molecule.usedValence(1), 3);
      expect(molecule.hasUnfilledValence(1), isTrue);
      expect(molecule.hasValenceProblem(1), isFalse);
    });

    test('accepts fixed hydrogens that fill the atom', () {
      final molecule = withEnd(
        Atom(ChemicalElement.parse('C'), explicitHydrogens: 3),
      );
      expect(molecule.hasUnfilledValence(1), isFalse);
    });

    test('never flags implicit hydrogens', () {
      expect(withEnd(carbon).hasUnfilledValence(1), isFalse);
    });

    test('accepts any typical valence of sulfur but not those between', () {
      final sulfur = ChemicalElement.parse('S');
      expect(
        withEnd(Atom(sulfur, explicitHydrogens: 1)).hasUnfilledValence(1),
        isFalse,
      );
      expect(
        withEnd(Atom(sulfur, explicitHydrogens: 2)).hasUnfilledValence(1),
        isTrue,
      );
      expect(
        withEnd(Atom(sulfur, explicitHydrogens: 3)).hasUnfilledValence(1),
        isFalse,
      );
    });

    test('leaves too many bonds to hasValenceProblem', () {
      final molecule = withEnd(
        Atom(ChemicalElement.parse('C'), explicitHydrogens: 4),
      );
      expect(molecule.hasUnfilledValence(1), isFalse);
      expect(molecule.hasValenceProblem(1), isTrue);
    });
  });
}

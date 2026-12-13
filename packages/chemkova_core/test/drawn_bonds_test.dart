// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

Atom atom(String symbol, double x, double y) =>
    Atom(ChemicalElement.parse(symbol), position: Point2(x, y));

/// A carbon with F above, Cl and Br below, and [bond] between it and F.
Molecule centre(Bond bond, {String top = 'F'}) => Molecule(
  atoms: {
    0: atom('C', 0, 0),
    1: atom(top, 0, 1.5),
    2: atom('Cl', -1.3, -0.75),
    3: atom('Br', 1.3, -0.75),
  },
  bonds: {0: bond, 1: const Bond(0, 2), 2: const Bond(0, 3)},
);

/// Two carbons that each have two more neighbours, joined by [stereo].
Molecule betweenCentres(BondStereo stereo) => Molecule(
  atoms: {
    0: atom('C', 0, 0),
    1: atom('C', 1.5, 0),
    2: atom('F', -0.75, 1.3),
    3: atom('Cl', -0.75, -1.3),
    4: atom('Br', 2.25, 1.3),
    5: atom('I', 2.25, -1.3),
  },
  bonds: {
    0: Bond(0, 1, stereo: stereo),
    1: const Bond(0, 2),
    2: const Bond(0, 3),
    3: const Bond(1, 4),
    4: const Bond(1, 5),
  },
);

void main() {
  group('partial bonds', () {
    // Water's oxygen and hydrogen bonded to a fluoride's fluorine.
    final hydrogenBond = Molecule(
      atoms: {
        0: atom('O', 0, 0),
        1: atom('H', 1, 0),
        2: Atom(ChemicalElement.parse('F'), charge: -1),
      },
      bonds: {
        0: const Bond(0, 1),
        1: const Bond(1, 2, order: BondOrder.hydrogenBond),
      },
    );

    test("hydrogen bonds don't count towards valence", () {
      expect(hydrogenBond.bondOrderSum(1), 1);
      expect(hydrogenBond.hasValenceProblem(1), isFalse);
      expect(hydrogenBond.hydrogenCount(0), 1);
    });

    test('are left out of SMILES and molfiles, keeping the ids', () {
      final resolved = resolveDrawnBonds(hydrogenBond);
      expect(resolved.bonds.keys, [0]);

      expect(writeSmiles(hydrogenBond).split('.'), hasLength(2));
      final molfile = writeMolfile(hydrogenBond);
      expect(molfile, contains('  3  1  0'));
    });

    test('round-trip through .chemkova files', () {
      final read = readChemKovaFile(
        writeChemKovaFile(Document(molecule: hydrogenBond)),
      ).molecule;
      expect(read.bonds[1]!.order, BondOrder.hydrogenBond);
    });

    test('hydrogen bonds read as partial bonds where the kind is missing', () {
      final json = writeChemKovaFile(
        Document(molecule: hydrogenBond),
      ).replaceAll('"hydrogenBond"', '"x"');
      expect(
        readChemKovaFile(json).molecule.bonds[1]!.order,
        BondOrder.transitionState,
      );
    });

    // A borane adding to an aldehyde's oxygen: B and O each take a
    // transition-state bond in place of a hydrogen.
    final transitionState = Molecule(
      atoms: {
        0: atom('C', 0, 0),
        1: atom('B', 1.5, 0),
        2: atom('C', 2.25, 1.3),
        3: atom('O', 1.5, -1.5),
        4: atom('C', 0, -1.5),
      },
      bonds: {
        0: const Bond(0, 1),
        1: const Bond(1, 2),
        2: const Bond(1, 3, order: BondOrder.transitionState),
        3: const Bond(3, 4, order: BondOrder.double),
      },
    );

    test('transition-state bonds keep their atoms from gaining hydrogens', () {
      expect(transitionState.hydrogenCount(1), 0);
      expect(transitionState.hydrogenCount(3), 0);
      expect(transitionState.bondOrderSum(1), 2);
      expect(transitionState.hasValenceProblem(3), isFalse);
    });

    test('two transition-state bonds at an atom make one bond', () {
      // The carbon of an SN2 transition state, between two partial bonds.
      final sn2 = Molecule(
        atoms: {
          0: atom('C', 0, 0),
          1: atom('I', -1.5, 0),
          2: atom('Br', 1.5, 0),
        },
        bonds: {
          0: const Bond(0, 1, order: BondOrder.transitionState),
          1: const Bond(0, 2, order: BondOrder.transitionState),
        },
      );
      expect(sn2.hydrogenCount(0), 3);
      expect(sn2.hydrogenCount(1), 0);
      expect(sn2.hasValenceProblem(1), isFalse);
      expect(conjugatedSystems(sn2), isEmpty);
    });

    test('a double bond pays for a transition-state bond at its atoms', () {
      // Ethene's carbons in a Diels–Alder transition state, each forming a
      // bond to an end of butadiene, whose π bonds are drawn as before.
      final dielsAlder = Molecule(
        atoms: {
          0: atom('C', 0, 0),
          1: atom('C', 1.3, 0),
          2: atom('C', -0.7, 2),
          3: atom('C', 2, 2),
          4: atom('C', 0, 3.2),
          5: atom('C', 1.3, 3.2),
        },
        bonds: {
          0: const Bond(0, 1, order: BondOrder.double),
          1: const Bond(0, 2, order: BondOrder.transitionState),
          2: const Bond(1, 3, order: BondOrder.transitionState),
          3: const Bond(2, 4, order: BondOrder.double),
          4: const Bond(3, 5, order: BondOrder.double),
          5: const Bond(4, 5),
        },
      );
      for (final id in [0, 1, 2, 3]) {
        expect(dielsAlder.hydrogenCount(id), 2, reason: 'atom $id');
      }
      expect(dielsAlder.hydrogenCount(4), 1);
    });

    test('an acyl carbon between two transition-state bonds has one', () {
      // Acetyl with a nucleophile arriving and a leaving group going.
      final acyl = Molecule(
        atoms: {
          0: atom('C', 0, 0),
          1: atom('O', 0, 1.5),
          2: atom('C', 0, -1.5),
          3: atom('N', -1.5, 0),
          4: atom('Cl', 1.5, 0),
        },
        bonds: {
          0: const Bond(0, 1, order: BondOrder.double),
          1: const Bond(0, 2),
          2: const Bond(0, 3, order: BondOrder.transitionState),
          3: const Bond(0, 4, order: BondOrder.transitionState),
        },
      );
      expect(acyl.hydrogenCount(0), 0);
      expect(acyl.hydrogenCount(3), 2);
      expect(acyl.hydrogenCount(4), 0);
    });

    test('exports keep the hydrogens drawn at transition-state bonds', () {
      final resolved = resolveDrawnBonds(transitionState);
      expect(resolved.bonds.keys, [0, 1, 3]);
      expect(resolved.hydrogenCount(1), 0);
      expect(resolved.hydrogenCount(3), 0);
      expect(writeSmiles(transitionState).split('.'), hasLength(2));
    });
  });

  group('unwedged hashes', () {
    test('are plain back edges in a ring, without stereo', () {
      // Cyclohexane with a hashed edge and fluorines on both its atoms.
      final molecule = Molecule(
        atoms: {
          for (var i = 0; i < 6; i++)
            i: atom('C', i.toDouble(), i.isEven ? 0 : 1),
          6: atom('F', 0, -1.5),
          7: atom('F', 1, 2.5),
        },
        bonds: {
          for (var i = 0; i < 6; i++)
            i: Bond(
              i,
              (i + 1) % 6,
              stereo: i == 0 ? BondStereo.unwedgedHash : BondStereo.none,
            ),
          6: const Bond(0, 6),
          7: const Bond(1, 7),
        },
      );

      expect(resolveDrawnBonds(molecule).bonds[0]!.stereo, BondStereo.none);
      final stereo = analyzeStereo(molecule);
      expect(stereo.centres, isEmpty);
      expect(stereo.ignoredCentres, isEmpty);
      expect(writeMolfile(molecule), contains('  1  2  1  0'));
    });

    test('read as a hash from the end with more neighbours', () {
      final hash = writeSmiles(
        centre(const Bond(0, 1, stereo: BondStereo.hash)),
      );
      for (final bond in [
        const Bond(0, 1, stereo: BondStereo.unwedgedHash),
        const Bond(1, 0, stereo: BondStereo.unwedgedHash),
      ]) {
        final molecule = centre(bond);
        final resolved = resolveDrawnBonds(molecule).bonds[0]!;
        expect((resolved.begin, resolved.end), (0, 1));
        expect(resolved.stereo, BondStereo.hash);
        expect(writeSmiles(molecule), hash);
        expect(analyzeStereo(molecule).ignoredCentres, isEmpty);
      }
    });

    test('are left out between atoms with more neighbours', () {
      final molecule = betweenCentres(BondStereo.unwedgedHash);

      final stereo = analyzeStereo(molecule);

      expect(stereo.centres, isEmpty);
      expect(stereo.ignoredCentres, {0: StereoProblem.ambiguousHash});
      expect(writeSmiles(molecule), isNot(contains('@')));
      expect(writeMolfile(molecule), contains('  1  2  1  0'));
    });

    test('are written to molfiles as hashes from their stereocentre', () {
      final molfile = writeMolfile(
        centre(const Bond(1, 0, stereo: BondStereo.unwedgedHash)),
      );
      expect(molfile, contains('  1  2  1  6'));
    });

    test('round-trip through .chemkova files', () {
      final molecule = betweenCentres(BondStereo.unwedgedHash);
      final read = readChemKovaFile(
        writeChemKovaFile(Document(molecule: molecule)),
      ).molecule;
      expect(read.bonds[0]!.stereo, BondStereo.unwedgedHash);
    });
  });
}

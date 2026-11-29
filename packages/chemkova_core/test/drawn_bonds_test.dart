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
        1: const Bond(1, 2, order: BondOrder.partial),
      },
    );

    test("don't count towards valence", () {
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
      expect(read.bonds[1]!.order, BondOrder.partial);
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

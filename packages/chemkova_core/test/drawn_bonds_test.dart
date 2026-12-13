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

  group('dashed lines of double and triple bonds', () {
    // Butadiene and ethene in a Diels–Alder transition state, with the
    // π bonds that break and the one that forms each drawn with a dashed
    // line: 0=1 ethene, 2=4 and 3=5 the diene's ends, 4–5 its middle.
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
        0: const Bond(0, 1, order: BondOrder.double, dashedLines: 1),
        1: const Bond(0, 2, order: BondOrder.transitionState),
        2: const Bond(1, 3, order: BondOrder.transitionState),
        3: const Bond(2, 4, order: BondOrder.double, dashedLines: 1),
        4: const Bond(3, 5, order: BondOrder.double, dashedLines: 1),
        5: const Bond(4, 5, order: BondOrder.double, dashedLines: 1),
      },
    );

    Molecule ethene(Bond bond) => Molecule(
      atoms: {0: atom('C', 0, 0), 1: atom('C', 1.3, 0)},
      bonds: {0: bond},
    );

    test('only the other lines count as solid', () {
      const dashed = Bond(0, 1, order: BondOrder.double, dashedLines: 1);
      expect(dashed.solidLines, 1);
      expect(
        const Bond(0, 1, order: BondOrder.triple, dashedLines: 2).solidLines,
        1,
      );
      expect(
        const Bond(0, 1, order: BondOrder.triple, dashedLines: 3).solidLines,
        0,
      );
      expect(
        const Bond(0, 1, order: BondOrder.double, dashedLines: 5).solidLines,
        0,
      );
      expect(const Bond(0, 1, dashedLines: 1).solidLines, 1);
      expect(ethene(dashed).bondOrderSum(0), 1);
    });

    test('each is half a bond when hydrogens fill an atom up', () {
      for (final id in [0, 1, 2, 3]) {
        expect(dielsAlder.hydrogenCount(id), 2, reason: 'atom $id');
      }
      // Two dashed lines at each middle carbon make one bond.
      expect(dielsAlder.hydrogenCount(4), 1);
      expect(dielsAlder.hydrogenCount(5), 1);
      for (final id in dielsAlder.atoms.keys) {
        expect(dielsAlder.hasValenceProblem(id), isFalse, reason: 'atom $id');
      }
    });

    test('an odd dashed line rounds up, as the bond it was or becomes', () {
      final dashed = ethene(
        const Bond(0, 1, order: BondOrder.double, dashedLines: 1),
      );
      expect(dashed.hydrogenCount(0), 2);
      final triple = ethene(
        const Bond(0, 1, order: BondOrder.triple, dashedLines: 1),
      );
      expect(triple.hydrogenCount(0), 1);
      final mostlyDashed = ethene(
        const Bond(0, 1, order: BondOrder.triple, dashedLines: 2),
      );
      expect(mostlyDashed.hydrogenCount(0), 2);
    });

    test('exports write the solid lines and keep the hydrogens', () {
      final resolved = resolveDrawnBonds(dielsAlder);
      expect(resolved.bonds.keys, [0, 3, 4, 5]);
      for (final bond in resolved.bonds.values) {
        expect(bond.order, BondOrder.single);
        expect(bond.dashedLines, 0);
      }
      for (final id in [0, 1, 2, 3]) {
        expect(resolved.hydrogenCount(id), 2, reason: 'atom $id');
      }
      expect(resolved.hydrogenCount(4), 1);

      final triple = resolveDrawnBonds(
        ethene(const Bond(0, 1, order: BondOrder.triple, dashedLines: 1)),
      );
      expect(triple.bonds[0]!.order, BondOrder.double);
      expect(triple.hydrogenCount(0), 1);

      // With all its lines dashed, the bond is left out like a
      // transition-state bond.
      final allDashed = ethene(
        const Bond(0, 1, order: BondOrder.triple, dashedLines: 3),
      );
      expect(allDashed.hydrogenCount(0), 2);
      expect(resolveDrawnBonds(allDashed).bonds, isEmpty);
      expect(resolveDrawnBonds(allDashed).hydrogenCount(0), 2);
      expect(writeMolfile(dielsAlder), isNot(contains('  1  2  2')));
    });

    test('round-trip through .chemkova files', () {
      final read = readChemKovaFile(
        writeChemKovaFile(Document(molecule: dielsAlder)),
      ).molecule;
      expect(read.bonds[0]!.order, BondOrder.double);
      expect(read.bonds[0]!.dashedLines, 1);
      expect(read.bonds[1]!.dashedLines, 0);
    });

    test('readers that skip them see whole double bonds', () {
      final json = writeChemKovaFile(
        Document(molecule: dielsAlder),
      ).replaceAll('"dashedLines"', '"x"');
      final bond = readChemKovaFile(json).molecule.bonds[0]!;
      expect(bond.order, BondOrder.double);
      expect(bond.dashedLines, 0);
    });

    test('a delocalised bond has none', () {
      const bond = Bond(0, 1, order: BondOrder.double, dashedLines: 1);
      expect(bond.withDelocalised(true).dashedLines, 0);
      expect(bond.withDelocalised(false).dashedLines, 1);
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

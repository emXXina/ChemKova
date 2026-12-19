// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

String atomLine(
  String symbol, {
  int massDifference = 0,
  int chargeCode = 0,
  int valence = 0,
}) =>
    '    0.0000    0.0000    0.0000 ${symbol.padRight(3)}'
    '${massDifference.toString().padLeft(2)}'
    '${chargeCode.toString().padLeft(3)}  0  0  0'
    '${valence.toString().padLeft(3)}  0  0  0  0  0  0';

String molfile({
  required List<String> atoms,
  List<String> bonds = const [],
  List<String> properties = const ['M  END'],
}) => [
  'title',
  '',
  '',
  '${atoms.length.toString().padLeft(3)}${bonds.length.toString().padLeft(3)}'
      '  0  0  0  0  0  0  0  0999 V2000',
  ...atoms,
  ...bonds,
  ...properties,
].join('\n');

void main() {
  group('reading', () {
    test('skips a blank line among the properties', () {
      final molecule = readMolfile(
        molfile(
          atoms: [atomLine('C'), atomLine('O')],
          properties: ['', 'M  CHG  1   2  -1', '   ', 'M  END'],
        ),
      );

      expect(molecule.atoms.values.last.charge, -1);
    });

    test('reads atoms, positions and bonds', () {
      final molecule = readMolfile(
        molfile(
          atoms: [
            '    1.5000   -2.2500    0.0000 C   0  0  0  0  0  0  0  0  0  0  0  0',
            atomLine('O'),
          ],
          bonds: ['  1  2  2  0  0  0  0'],
        ),
      );

      expect(molecule.atoms[0]!.element.symbol, 'C');
      expect(molecule.atoms[0]!.position.x, 1.5);
      expect(molecule.atoms[0]!.position.y, -2.25);
      expect(molecule.bonds[0]!.order, BondOrder.double);
      expect(writeSmiles(molecule), 'C=O');
    });

    test('accepts Windows line endings', () {
      final text = molfile(atoms: [atomLine('C')]).replaceAll('\n', '\r\n');
      expect(writeSmiles(readMolfile(text)), 'C');
    });

    test('reads bond stereo marks', () {
      Molecule withStereo(int code) => readMolfile(
        molfile(
          atoms: [atomLine('C'), atomLine('C')],
          bonds: ['  1  2  1${code.toString().padLeft(3)}'],
        ),
      );

      expect(withStereo(1).bonds[0]!.stereo, BondStereo.wedge);
      expect(withStereo(6).bonds[0]!.stereo, BondStereo.hash);
      expect(withStereo(4).bonds[0]!.stereo, BondStereo.wavy);
    });

    test('reads the old atom-block charge codes', () {
      Atom withCode(int code) => readMolfile(
        molfile(atoms: [atomLine('N', chargeCode: code)]),
      ).atoms[0]!;

      expect(withCode(1).charge, 3);
      expect(withCode(3).charge, 1);
      expect(withCode(5).charge, -1);
      expect(withCode(7).charge, -3);
      expect(withCode(4).charge, 0);
      expect(withCode(4).radical, Radical.doublet);
    });

    test('a CHG line overrides every atom-block charge', () {
      final molecule = readMolfile(
        molfile(
          atoms: [atomLine('N', chargeCode: 3), atomLine('O')],
          properties: ['M  CHG  1   2  -1', 'M  END'],
        ),
      );
      expect(molecule.atoms[0]!.charge, 0);
      expect(molecule.atoms[1]!.charge, -1);
    });

    test('reads charge, radical and isotope properties', () {
      final molecule = readMolfile(
        molfile(
          atoms: [atomLine('C'), atomLine('C')],
          properties: [
            'M  CHG  2   1   1   2  -1',
            'M  RAD  1   1   2',
            'M  ISO  1   2  13',
            'M  END',
          ],
        ),
      );
      expect(molecule.atoms[0]!.charge, 1);
      expect(molecule.atoms[0]!.radical, Radical.doublet);
      expect(molecule.atoms[1]!.charge, -1);
      expect(molecule.atoms[1]!.isotope, 13);
    });

    test('reads the valence field as a fixed hydrogen count', () {
      final zero = readMolfile(molfile(atoms: [atomLine('C', valence: 15)]));
      final two = readMolfile(molfile(atoms: [atomLine('C', valence: 2)]));
      expect(zero.hydrogenCount(0), 0);
      expect(two.hydrogenCount(0), 2);
    });

    test('reads D and T as hydrogen isotopes', () {
      final molecule = readMolfile(
        molfile(atoms: [atomLine('D'), atomLine('T')]),
      );
      expect(molecule.atoms[0]!.element.symbol, 'H');
      expect(molecule.atoms[0]!.isotope, 2);
      expect(molecule.atoms[1]!.isotope, 3);
    });
  });

  group('rejects', () {
    void expectRejected(String text) =>
        expect(() => readMolfile(text), throwsFormatException);

    test('a file that is too short', () => expectRejected('title\n\n'));

    test('V3000 files', () {
      expectRejected(
        'title\n\n\n  0  0  0  0  0  0  0  0  0  0999 V3000\nM  END',
      );
    });

    test('a file that ends before its atoms', () {
      expectRejected('title\n\n\n  5  0  0  0  0  0  0  0  0  0999 V2000\n');
    });

    test('a file with no end marker', () {
      expectRejected(molfile(atoms: [atomLine('C')], properties: []));
    });

    test('query atoms', () {
      expectRejected(molfile(atoms: [atomLine('Q')]));
    });

    test('aromatic and query bond types', () {
      expectRejected(
        molfile(atoms: [atomLine('C'), atomLine('C')], bonds: ['  1  2  4  0']),
      );
    });

    test('a bond to a missing atom', () {
      expectRejected(molfile(atoms: [atomLine('C')], bonds: ['  1  2  1  0']));
    });

    test('duplicate bonds', () {
      expectRejected(
        molfile(
          atoms: [atomLine('C'), atomLine('C')],
          bonds: ['  1  2  1  0', '  2  1  1  0'],
        ),
      );
    });

    test('the old mass difference field', () {
      expectRejected(molfile(atoms: [atomLine('C', massDifference: 1)]));
    });

    test('3D coordinates', () {
      expectRejected(
        molfile(
          atoms: [
            '    0.0000    0.0000    1.5000 C   0  0  0  0  0  0  0  0  0  0  0  0',
          ],
        ),
      );
    });

    test('properties that would change the structure if ignored', () {
      expectRejected(
        molfile(
          atoms: [atomLine('C')],
          // A polymer's repeating unit.
          properties: ['M  STY  1   1 SRU', 'M  END'],
        ),
      );
    });
  });

  group('groups and free text', () {
    final carbon = ChemicalElement.parse('C');

    /// A methyl with [label] on its right.
    Molecule methylWith(String label, {int charge = 0}) => Molecule(
      atoms: {
        0: Atom(carbon),
        1: Atom(
          carbon,
          position: const Point2(1.5, 0),
          alias: label,
          charge: charge,
        ),
      },
      bonds: {0: const Bond(0, 1)},
    );

    String written(Molecule molecule) {
      final (expanded, superatoms) = expandAbbreviationsToSuperatoms(molecule);
      return writeMolfile(expanded, superatoms: superatoms);
    }

    test('writes known groups as superatoms', () {
      final lines = written(methylWith('OMe')).split('\n');
      expect(
        lines,
        containsAllInOrder([
          'M  STY  1   1 SUP',
          'M  SAL   1  2   2   3',
          'M  SBL   1  1   1',
          'M  SMT   1 OMe',
          'M  END',
        ]),
      );
    });

    test('names a superatom as drawn, with its charge', () {
      final molecule = methylWith('CO2', charge: -1);
      expect(written(molecule), contains('M  SMT   1 CO2-'));
      // With its bond from the right, it's written the other way round.
      final turned = molecule.replaceAtom(
        0,
        Atom(carbon, position: const Point2(3, 0)),
      );
      expect(written(turned), contains('M  SMT   1 O2C-'));
    });

    test('reads superatoms of known groups back as labels', () {
      for (final (label, charge) in [
        ('OMe', 0),
        ('CH2OH', 0),
        ('CO2', -1),
        ('Boc', 0),
      ]) {
        final read = readMolfile(written(methylWith(label, charge: charge)));
        expect(read.atoms, hasLength(2), reason: label);
        expect(read.atoms[1]!.alias, label);
        expect(read.atoms[1]!.charge, charge);
      }
    });

    test('keeps the atoms of a superatom that doesn\'t match its label', () {
      final file = written(
        methylWith('OMe'),
      ).replaceFirst('M  SMT   1 OMe', 'M  SMT   1 OEt');
      final read = readMolfile(file);
      expect(read.atoms, hasLength(3));
      expect(read.atoms.values.map((atom) => atom.alias), everyElement(isNull));
    });

    test('writes and reads other free text as an atom alias', () {
      final file = written(methylWith('COQ'));
      expect(file, contains('A    2\nCOQ\n'));
      expect(readMolfile(file).atoms[1]!.alias, 'COQ');
    });
  });

  group('writing', () {
    test('writes the fixed V2000 layout', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(
            ChemicalElement.parse('C'),
            position: const Point2(1.5, -2.25),
          ),
          1: Atom(ChemicalElement.parse('Cl')),
        },
        bonds: {0: const Bond(0, 1, stereo: BondStereo.hash)},
      );

      expect(writeMolfile(molecule, name: 'test').split('\n'), [
        'test',
        '  ChemKova',
        '',
        '  2  1  0  0  0  0  0  0  0  0999 V2000',
        '    1.5000   -2.2500    0.0000 C   0  0  0  0  0  0  0  0  0  0  0  0',
        '    0.0000    0.0000    0.0000 Cl  0  0  0  0  0  0  0  0  0  0  0  0',
        '  1  2  1  6  0  0  0',
        'M  END',
        '',
      ]);
    });

    test('splits long property lists across lines', () {
      final molecule = Molecule(
        atoms: {
          for (var i = 0; i < 9; i++)
            i: Atom(ChemicalElement.parse('Na'), charge: 1),
        },
      );
      final lines = writeMolfile(molecule).split('\n');
      expect(lines.where((l) => l.startsWith('M  CHG  8')), hasLength(1));
      expect(lines.where((l) => l.startsWith('M  CHG  1')), hasLength(1));
    });

    test('maps sparse atom ids to consecutive molfile numbers', () {
      final molecule = Molecule(
        atoms: {
          10: Atom(ChemicalElement.parse('C')),
          42: Atom(ChemicalElement.parse('O')),
        },
        bonds: {7: const Bond(10, 42)},
      );
      expect(writeSmiles(readMolfile(writeMolfile(molecule))), 'CO');
    });

    test('refuses more atoms than the format allows', () {
      final molecule = Molecule(
        atoms: {
          for (var i = 0; i < 1000; i++) i: Atom(ChemicalElement.parse('C')),
        },
      );
      expect(() => writeMolfile(molecule), throwsStateError);
    });
  });

  group('round trip', () {
    test('keeps everything the format can store', () {
      final original = Molecule(
        atoms: {
          0: Atom(
            ChemicalElement.parse('C'),
            position: const Point2(0.5, 1.25),
            charge: 1,
          ),
          1: Atom(ChemicalElement.parse('C'), radical: Radical.triplet),
          2: Atom(ChemicalElement.parse('C'), isotope: 13),
          3: Atom(ChemicalElement.parse('N'), explicitHydrogens: 0),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.wedge),
          1: const Bond(1, 2, order: BondOrder.double),
          2: const Bond(2, 3, stereo: BondStereo.hash),
        },
      );

      final firstPass = writeMolfile(original);
      final restored = readMolfile(firstPass);

      expect(writeMolfile(restored), firstPass);
      expect(restored.atoms[0]!.position.y, 1.25);
      expect(restored.atoms[0]!.charge, 1);
      expect(restored.atoms[1]!.radical, Radical.triplet);
      expect(restored.atoms[2]!.isotope, 13);
      expect(restored.hydrogenCount(3), 0);
      expect(restored.bonds[0]!.stereo, BondStereo.wedge);
    });

    test('writes bold and perspective bonds as plain ones', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(ChemicalElement.parse('C')),
          1: Atom(ChemicalElement.parse('C'), position: const Point2(1.5, 0)),
          2: Atom(ChemicalElement.parse('C'), position: const Point2(3, 0)),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.bold),
          1: const Bond(1, 2, stereo: BondStereo.perspective),
        },
      );
      final restored = readMolfile(writeMolfile(molecule));
      expect(
        restored.bonds.values.map((bond) => bond.stereo),
        everyElement(BondStereo.none),
      );
    });
  });
}

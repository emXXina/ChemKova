// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

Molecule build(List<String> symbols, List<Bond> bonds) => Molecule(
  atoms: {
    for (var i = 0; i < symbols.length; i++)
      i: Atom(ChemicalElement.parse(symbols[i])),
  },
  bonds: {for (var i = 0; i < bonds.length; i++) i: bonds[i]},
);

const double_ = BondOrder.double;

void main() {
  test('writes an empty molecule as an empty string', () {
    expect(writeSmiles(Molecule()), '');
  });

  test('writes a chain', () {
    final ethanol = build(
      ['C', 'C', 'O'],
      [const Bond(0, 1), const Bond(1, 2)],
    );
    expect(writeSmiles(ethanol), 'CCO');
  });

  test('writes bond orders', () {
    final molecule = build(
      ['C', 'C', 'C', 'N'],
      [
        const Bond(0, 1, order: double_),
        const Bond(1, 2),
        const Bond(2, 3, order: BondOrder.triple),
      ],
    );
    expect(writeSmiles(molecule), 'C=CC#N');
  });

  test('writes branches in parentheses', () {
    final isobutane = build(
      ['C', 'C', 'C', 'C'],
      [const Bond(0, 1), const Bond(1, 2), const Bond(1, 3)],
    );
    expect(writeSmiles(isobutane), 'CC(C)C');
  });

  test('writes a double bond inside a branch', () {
    final acetone = build(
      ['C', 'C', 'O', 'C'],
      [const Bond(0, 1), const Bond(1, 2, order: double_), const Bond(1, 3)],
    );
    expect(writeSmiles(acetone), 'CC(=O)C');
  });

  test('writes a Kekulé ring', () {
    final benzene = build(
      ['C', 'C', 'C', 'C', 'C', 'C'],
      [
        const Bond(0, 1, order: double_),
        const Bond(1, 2),
        const Bond(2, 3, order: double_),
        const Bond(3, 4),
        const Bond(4, 5, order: double_),
        const Bond(5, 0),
      ],
    );
    expect(writeSmiles(benzene), 'C1=CC=CC=C1');
  });

  test('puts a double ring-closure bond on the opening digit', () {
    final cyclobutene = build(
      ['C', 'C', 'C', 'C'],
      [
        const Bond(0, 1),
        const Bond(1, 2),
        const Bond(2, 3),
        const Bond(3, 0, order: double_),
      ],
    );
    expect(writeSmiles(cyclobutene), 'C=1CCC1');
  });

  test('reuses a ring number once its ring has closed', () {
    final bicyclopropyl = build(
      ['C', 'C', 'C', 'C', 'C', 'C'],
      [
        const Bond(0, 1),
        const Bond(1, 2),
        const Bond(2, 0),
        const Bond(2, 3),
        const Bond(3, 4),
        const Bond(4, 5),
        const Bond(5, 3),
      ],
    );
    expect(writeSmiles(bicyclopropyl), 'C1CC1C1CC1');
  });

  test('does not reuse a ring number on the atom that closes it', () {
    final spiro = build(
      ['C', 'C', 'C', 'C', 'C'],
      [
        const Bond(0, 1),
        const Bond(1, 2),
        const Bond(2, 0),
        const Bond(2, 3),
        const Bond(3, 4),
        const Bond(4, 2),
      ],
    );
    expect(writeSmiles(spiro), 'C1CC12CC2');
  });

  test('joins disconnected parts with a dot', () {
    final molecule = Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('Na'), charge: 1),
        1: Atom(ChemicalElement.parse('Cl'), charge: -1),
      },
    );
    expect(writeSmiles(molecule), '[Na+].[Cl-]');
  });

  group('brackets', () {
    String single(Atom atom) => writeSmiles(Molecule(atoms: {0: atom}));
    final carbon = ChemicalElement.parse('C');
    final nitrogen = ChemicalElement.parse('N');

    test('are used for charges, with the hydrogen count', () {
      expect(single(Atom(nitrogen, charge: 1)), '[NH4+]');
      expect(single(Atom(ChemicalElement.parse('O'), charge: -1)), '[OH-]');
      expect(single(Atom(ChemicalElement.parse('Fe'), charge: 2)), '[Fe+2]');
      expect(single(Atom(ChemicalElement.parse('S'), charge: -2)), '[S-2]');
    });

    test('are used for isotopes', () {
      expect(single(Atom(carbon, isotope: 13)), '[13CH4]');
    });

    test('are used for radicals', () {
      expect(single(Atom(carbon, radical: Radical.doublet)), '[CH3]');
    });

    test('are used for elements outside the organic subset', () {
      expect(single(Atom(ChemicalElement.parse('Cu'))), '[Cu]');
      expect(single(Atom(ChemicalElement.parse('Si'))), '[SiH4]');
    });

    test('are used for a hydrogen count SMILES would not imply', () {
      expect(single(Atom(carbon, explicitHydrogens: 0)), '[C]');
      expect(single(Atom(carbon, explicitHydrogens: 2)), '[CH2]');
    });

    test('are not used when the fixed count matches the implied count', () {
      expect(single(Atom(carbon, explicitHydrogens: 4)), 'C');
    });

    test('keep a four-bonded neutral nitrogen from gaining a hydrogen', () {
      final molecule = build(
        ['N', 'C', 'C', 'C', 'C'],
        [for (var i = 1; i < 5; i++) Bond(0, i)],
      );
      expect(writeSmiles(molecule), '[N](C)(C)(C)C');
    });
  });

  test('gives the same output on repeated calls', () {
    final molecule = build(
      ['C', 'C', 'C'],
      [const Bond(0, 1), const Bond(1, 2), const Bond(2, 0)],
    );
    expect(writeSmiles(molecule), writeSmiles(molecule));
  });
}

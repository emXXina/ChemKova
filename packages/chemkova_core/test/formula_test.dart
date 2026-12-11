// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

final carbon = ChemicalElement.parse('C');
final oxygen = ChemicalElement.parse('O');

/// Methyl acetoacetate drawn as Me–C(=O)–CH₂–C(=O)–OMe, as in a scheme.
final methylAcetoacetate = Molecule(
  atoms: {
    0: Atom(carbon, alias: 'Me'),
    1: Atom(carbon),
    2: Atom(oxygen),
    3: Atom(carbon),
    4: Atom(carbon),
    5: Atom(oxygen),
    6: Atom(oxygen, alias: 'OMe'),
  },
  bonds: {
    0: const Bond(0, 1),
    1: const Bond(1, 2, order: BondOrder.double),
    2: const Bond(1, 3),
    3: const Bond(3, 4),
    4: const Bond(4, 5, order: BondOrder.double),
    5: const Bond(4, 6),
  },
);

MolecularFormula formulaOfAll(Molecule molecule) =>
    molecularFormula(molecule, molecule.atoms.keys);

void main() {
  test('counts groups as their atoms and fills in hydrogens', () {
    final formula = formulaOfAll(methylAcetoacetate);

    expect(formula.toString(), 'C5H8O3');
    expect(formula.molarMass!.toStringAsFixed(2), '116.12');
  });

  test('counts a molecule of its own as its atoms', () {
    final formula = formulaOfAll(
      Molecule(atoms: {0: Atom(carbon, alias: 'O2')}),
    );

    expect(formula.toString(), 'O2');
    expect(formula.molarMass!.toStringAsFixed(2), '32.00');
  });

  test('writes C and H first, then the others alphabetically', () {
    final molecule = Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('N')),
        1: Atom(carbon),
        2: Atom(ChemicalElement.parse('Li')),
        3: Atom(ChemicalElement.parse('Br')),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(1, 2), 2: const Bond(1, 3)},
    );

    expect(formulaOfAll(molecule).toString(), 'CH3BrLiN');
  });

  test('writes everything alphabetically without carbon', () {
    final water = Molecule(atoms: {0: Atom(oxygen)});
    final salt = Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('Na')),
        1: Atom(ChemicalElement.parse('Cl')),
      },
      bonds: {0: const Bond(0, 1)},
    );

    expect(formulaOfAll(water).toString(), 'H2O');
    expect(formulaOfAll(water).molarMass!.toStringAsFixed(2), '18.02');
    expect(formulaOfAll(salt).toString(), 'ClNa');
  });

  test('counts hydrogens drawn as atoms', () {
    final molecule = Molecule(
      atoms: {0: Atom(carbon), 1: Atom(ChemicalElement.parse('H'))},
      bonds: {0: const Bond(0, 1)},
    );

    expect(formulaOfAll(molecule).toString(), 'CH4');
  });

  test('adds the charge, without changing the molar mass', () {
    final acetate = Molecule(
      atoms: {
        0: Atom(carbon),
        1: Atom(carbon),
        2: Atom(oxygen),
        3: Atom(oxygen, charge: -1),
      },
      bonds: {
        0: const Bond(0, 1),
        1: const Bond(1, 2, order: BondOrder.double),
        2: const Bond(1, 3),
      },
    );
    final formula = formulaOfAll(acetate);

    expect(formula.toString(), 'C2H3O2-');
    expect(formula.charge, -1);
    expect(formula.molarMass!.toStringAsFixed(2), '59.04');
  });

  test('counts only the atoms asked for', () {
    final (molecule, _) = methylAcetoacetate.addAtom(Atom(oxygen));

    expect(
      molecularFormula(molecule, methylAcetoacetate.atoms.keys).toString(),
      'C5H8O3',
    );
  });

  test('writes other labels last, with no molar mass', () {
    final molecule = Molecule(
      atoms: {0: Atom(carbon), 1: Atom(carbon, alias: 'R')},
      bonds: {0: const Bond(0, 1)},
    );
    final formula = formulaOfAll(molecule);

    expect(formula.toString(), 'CH3R');
    expect(formula.otherLabels, ['R']);
    expect(formula.molarMass, isNull);
  });

  test('leaves attachment points out', () {
    final molecule = Molecule(
      atoms: {0: Atom(carbon), 1: Atom(carbon, alias: attachmentPointAlias)},
      bonds: {0: const Bond(0, 1)},
    );
    final formula = formulaOfAll(molecule);

    expect(formula.toString(), 'CH3');
    expect(formula.molarMass, isNotNull);
  });

  test('has no molar mass for elements without a weight', () {
    final technetium = Molecule(atoms: {0: Atom(ChemicalElement.parse('Tc'))});

    expect(
      formulaOfAll(technetium).withoutWeight.single,
      ChemicalElement.parse('Tc'),
    );
    expect(formulaOfAll(technetium).molarMass, isNull);
  });

  group('isotopes', () {
    final hydrogen = ChemicalElement.parse('H');

    test('count apart from their element, after it, with their masses', () {
      final labelled = Molecule(atoms: {0: Atom(carbon, isotope: 13)});
      final formula = formulaOfAll(labelled);

      expect(formula.toString(), '13CH4');
      expect(formula.parts.first, (symbol: 'C', isotope: 13, count: 1));
      expect(formula.molarMass!.toStringAsFixed(2), '17.04');
    });

    test('go before their element, with D and T as letters after H', () {
      final ethane = Molecule(
        atoms: {
          0: Atom(carbon, isotope: 13),
          1: Atom(carbon),
          2: Atom(hydrogen, isotope: 2),
          3: Atom(hydrogen, isotope: 3),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2), 2: const Bond(1, 3)},
      );
      final formula = formulaOfAll(ethane);

      expect(formula.toString(), '13CCH4DT');
      expect(formula.parts[3], (symbol: 'D', isotope: null, count: 1));
      expect(formula.molarMass!.toStringAsFixed(2), '34.08');
    });

    test('are read in condensed formulas', () {
      final water = Molecule(atoms: {0: Atom(carbon, alias: 'D2O')});
      final ethane = Molecule(
        atoms: {0: Atom(carbon), 1: Atom(carbon, alias: 'CD3')},
        bonds: {0: const Bond(0, 1)},
      );

      expect(formulaOfAll(water).toString(), 'D2O');
      expect(formulaOfAll(water).molarMass!.toStringAsFixed(2), '20.03');
      expect(formulaOfAll(ethane).toString(), 'C2H3D3');
      expect(formulaOfAll(ethane).molarMass!.toStringAsFixed(2), '33.09');
    });

    test('leave the molar mass out for those the table lacks', () {
      final molybdenum = ChemicalElement.parse('Mo');
      final formula = formulaOfAll(
        Molecule(atoms: {0: Atom(molybdenum, isotope: 100)}),
      );

      expect(formula.toString(), '100Mo');
      expect(formula.unknownIsotopes, [(molybdenum, 100)]);
      expect(formula.molarMass, isNull);
    });
  });
}

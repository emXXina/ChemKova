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

  test('has no molar mass for isotopes or elements without a weight', () {
    final labelled = Molecule(atoms: {0: Atom(carbon, isotope: 13)});
    final technetium = Molecule(atoms: {0: Atom(ChemicalElement.parse('Tc'))});

    expect(formulaOfAll(labelled).hasIsotopes, isTrue);
    expect(formulaOfAll(labelled).molarMass, isNull);
    expect(
      formulaOfAll(technetium).withoutWeight.single,
      ChemicalElement.parse('Tc'),
    );
    expect(formulaOfAll(technetium).molarMass, isNull);
  });
}

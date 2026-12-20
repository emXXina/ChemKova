// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/atom_label.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectLabel(String text, String symbol, int? hydrogens) {
    final label = parseAtomLabel(text);
    expect(label?.element.symbol, symbol, reason: text);
    expect(label?.hydrogens, hydrogens, reason: text);
  }

  test('reads the hydrogen count written in a label', () {
    expect(writtenHydrogenCount('BH1'), 1);
    expect(writtenHydrogenCount('NH0'), 0);
    expect(writtenHydrogenCount('oH2'), 2);
    expect(writtenHydrogenCount('H2N'), 2);
    expect(writtenHydrogenCount('NH'), isNull);
    expect(writtenHydrogenCount('N'), isNull);
    expect(writtenHydrogenCount('COOH'), isNull);
    expect(writtenHydrogenCount(''), isNull);
  });

  test('reads element symbols', () {
    expectLabel('O', 'O', null);
    expectLabel('Cl', 'Cl', null);
    expectLabel('H', 'H', null);
    expectLabel(' Br ', 'Br', null);
  });

  test('reads hydrogens after the symbol', () {
    expectLabel('OH', 'O', 1);
    expectLabel('NH2', 'N', 2);
    expectLabel('CH3', 'C', 3);
    expectLabel('CH0', 'C', 0);
  });

  test('reads hydrogens before the symbol', () {
    expectLabel('HO', 'O', 1);
    expectLabel('H2N', 'N', 2);
    expectLabel('H3C', 'C', 3);
    expectLabel('hO', 'O', 1);
    expect(parseAtomLabel('H2O')!.hydrogensFirst, isTrue);
    expect(parseAtomLabel('OH2')!.hydrogensFirst, isFalse);
  });

  test('keeps element symbols that start with H', () {
    expectLabel('Ho', 'Ho', null);
    expectLabel('Hg', 'Hg', null);
  });

  test('accepts a lower-case first letter', () {
    expectLabel('o', 'O', null);
    expectLabel('cl', 'Cl', null);
    expectLabel('nH2', 'N', 2);
  });

  test('reads D, T and mass numbers as isotopes', () {
    void expectIsotope(String text, String symbol, int? isotope) {
      final label = parseAtomLabel(text);
      expect(label?.element.symbol, symbol, reason: text);
      expect(label?.isotope, isotope, reason: text);
    }

    expectIsotope('D', 'H', 2);
    expectIsotope('T', 'H', 3);
    expectIsotope('d', 'H', 2);
    expectIsotope('2H', 'H', 2);
    expectIsotope('3H', 'H', 3);
    expectIsotope('13C', 'C', 13);
    expectIsotope('13c', 'C', 13);
    expectIsotope('13CH3', 'C', 13);
    expectIsotope('18OH', 'O', 18);
    expectIsotope('H218O', 'O', 18);
    expectIsotope('H2O', 'O', null);
    expectIsotope('Dy', 'Dy', null);
    expectIsotope('Th', 'Th', null);
    expectLabel('13CH3', 'C', 3);
    expectLabel('H218O', 'O', 2);
    expectLabel('HD', 'H', 1);
    expect(parseAtomLabel('H218O')!.hydrogensFirst, isTrue);
    expect(writtenHydrogenCount('H218O'), 2);
    expect(writtenHydrogenCount('13CH3'), 3);
    // No mass number carbon could have, nor a mass number for D or T.
    for (final text in ['2C', '13D', 'D2', 'T2', '13']) {
      expect(parseAtomLabel(text), isNull, reason: text);
    }
  });

  test('reads isotopes typed in lower case and with charges', () {
    expect(typedInDrawnCase('13c'), '13C');
    expect(typedInDrawnCase('13ch3'), '13CH3');
    expect(typedInDrawnCase('cd3'), 'CD3');
    expect(typedInDrawnCase('od'), 'OD');
    expect(typedInDrawnCase('d2o'), 'D2O');
    expect(typedInDrawnCase('cdcl3'), 'CDCl3');
    expect(typedInDrawnCase('cd3od'), 'CD3OD');
    expect(typedInDrawnCase('13co2me'), '13CO2Me');
    expect(typedInDrawnCase('cd'), 'Cd');
    // Cl is a common element and Cd isn't, as for cdcl3; the capital keeps it.
    expect(typedInDrawnCase('cdcl2'), 'CDCl2');
    expect(typedInDrawnCase('CdCl2'), 'CdCl2');
    expect(readLabel('13C2+'), (rest: '13C', charge: 2));
    expect(readLabel('D+'), (rest: 'D', charge: 1));
    expect(withCharge('13C', 2), '13C2+');
    expect(readLabel('^13C').rest, '13C');
    expect(readLabel('^{13}CH3').rest, '13CH3');
    expect(readLabel('^13X').rest, '^13X');
  });

  test('rejects text that is not a single atom label', () {
    for (final text in [
      '',
      'Xx',
      'CO',
      'OH-',
      'C H',
      'NH2O',
      'H2',
      'HOH',
      // Acetyl, propyl and tosyl rather than elements.
      'Ac',
      'Pr',
      'Ts',
      'ac',
      'pr',
      'ts',
    ]) {
      expect(parseAtomLabel(text), isNull, reason: text);
    }
  });

  test('reads labels typed in lower case as they are meant', () {
    for (final (typed, rest, charge) in [
      ('ch4', 'CH4', 0),
      ('Ch4', 'CH4', 0),
      ('h3c', 'H3C', 0),
      ('oh', 'OH', 0),
      ('nh', 'NH', 0),
      ('nh4+', 'NH4', 1),
      ('co2-', 'CO2', -1),
      ('ome', 'OMe', 0),
      ('boc', 'Boc', 0),
      ('ac', 'Ac', 0),
      ('ac+', 'Ac', 1),
      ('ts-', 'Ts', -1),
      ('otbs', 'OTBS', 0),
      ('t-bu', 't-Bu', 0),
      ('cooh', 'COOH', 0),
      ('co2me', 'CO2Me', 0),
      ('sime3', 'SiMe3', 0),
      ('ccl3', 'CCl3', 0),
      ('c(o)me', 'C(O)Me', 0),
      ('rmgx', 'RMgX', 0),
      ('memgbr', 'MeMgBr', 0),
      ('meli', 'MeLi', 0),
    ]) {
      final label = readLabel(typed);
      expect(label.rest, rest, reason: typed);
      expect(label.charge, charge, reason: typed);
    }
  });

  test('reads digits after R as a count, and raised ones as its number', () {
    for (final (typed, rest) in [
      ('R2', 'R_2'),
      ('r2', 'R_2'),
      ('R_2', 'R_2'),
      ('r_2', 'R_2'),
      ('R12', 'R_12'),
      ('R_{12}', 'R_12'),
      // A count of 1 isn't written, as in OH1.
      ('R1', 'R'),
      ('r1', 'R'),
      ('R^2', 'R^2'),
      ('R^{2}', 'R^2'),
      ('r^{12}', 'R^12'),
      ('R^12', 'R^12'),
      ('R_2^2', 'R^2_2'),
      ('R^2_2', 'R^2_2'),
      ('R2^2', 'R^2_2'),
      ('r^{2}_{2}', 'R^2_2'),
      ('R^{1}2', 'R^1_2'),
      ("R'_{2}", "R'_2"),
      ("R'2", "R'_2"),
      ('x_2', 'X_2'),
      ('X2', 'X_2'),
      ('ar2', 'Ar_2'),
      ('R^2_2^2', 'R^2_2^2'),
      ('R2_2', 'R2_2'),
      ('R0', 'R0'),
      ('ch_3', 'CH3'),
      ('NR^1R^2', 'NR^1R^2'),
    ]) {
      expect(readLabel(typed).rest, rest, reason: typed);
    }
    expect(readLabel('NR_2+'), (rest: 'NR2', charge: 1));
    expect(chargeStart('R^2+'), 3);
    expect(typedInDrawnCase('r_2^2'), 'R_2^2');
  });

  test('raises and lowers what ^ and _ come before in labels', () {
    String marked(String label) => [
      for (final (text, script) in labelScripts(label))
        switch (script) {
          TextScript.subscript => '_($text)',
          TextScript.superscript => '^($text)',
          TextScript.normal => text,
        },
    ].join();
    expect(marked('R_2'), 'R_(2)');
    expect(marked('R_2^2'), 'R_(2)^(2)');
    expect(marked('NR^1R^2'), 'NR^(1)R^(2)');
    expect(marked('R^{12}'), 'R^(12)');
    expect(marked('C_a'), 'C_(a)');
    expect(marked('CF3'), 'CF_(3)');
    expect(marked('R^'), 'R^');
    expect(marked('a_{}'), 'a_{}');
    expect(hasScriptMarks('R_2'), isTrue);
    expect(hasScriptMarks('CF3'), isFalse);
    expect(hasScriptMarks('R^'), isFalse);
  });

  test('finds where the charge at the end of a label starts', () {
    expect(chargeStart('C2+'), 1);
    expect(chargeStart('Fe+2'), 2);
    expect(chargeStart('O--'), 1);
    expect(chargeStart('NH4+'), 3);
    expect(chargeStart('nh4+'), 3);
    expect(chargeStart(' Fe 2+'), 3);
    expect(chargeStart('CH3'), isNull);
  });

  test('reads two letter keys as the label field reads them', () {
    expect(keyedLabel('n', 'a'), 'Na');
    expect(keyedLabel('N', 'A'), 'Na');
    expect(keyedLabel('o', 'h'), 'OH');
    expect(keyedLabel('n', 'h'), 'NH');
    expect(keyedLabel('b', 'r'), 'Br');
    expect(keyedLabel('c', 'o'), 'Co');
    expect(keyedLabel('a', 'l'), 'Al');
    expect(keyedLabel('z', 'n'), 'Zn');
    expect(keyedLabel('m', 'e'), 'Me');
    expect(keyedLabel('p', 'h'), 'Ph');
    expect(keyedLabel('a', 'c'), 'Ac');
  });

  test('makes no condensed formula of two letter keys', () {
    expect(keyedLabel('c', 'c'), isNull);
    expect(keyedLabel('h', 'h'), isNull);
    expect(keyedLabel('o', 'o'), isNull);
    expect(keyedLabel('n', 'o'), isNull);
    expect(keyedLabel('c', 'x'), isNull);
    expect(keyedLabel('c', '3'), isNull);
  });

  test('gives typed text in the case its label is drawn in', () {
    expect(typedInDrawnCase('ch2o'), 'CH2O');
    expect(typedInDrawnCase('cl'), 'Cl');
    expect(typedInDrawnCase('ome'), 'OMe');
    expect(typedInDrawnCase('nh4+'), 'NH4+');
    expect(typedInDrawnCase(' fe 2+'), ' Fe 2+');
    expect(typedInDrawnCase('rt'), 'rt');
    expect(typedInDrawnCase(''), '');
  });

  test('reads free text as a formula in a text would be', () {
    expect(typedInDrawnCase('na2co3'), 'Na2CO3');
    expect(typedInDrawnCase('thf'), 'THF');
    expect(typedInDrawnCase('fe(co)5'), 'Fe(CO)5');
  });

  test('reads groups whose capitals would be elements', () {
    expect(typedInDrawnCase('phco'), 'PhCO');
    expect(typedInDrawnCase('ph3p'), 'Ph3P');
    expect(typedInDrawnCase('ph3'), 'PH3');
    expect(typedInDrawnCase('tscl'), 'TsCl');
    expect(typedInDrawnCase('tsnh'), 'TsNH');
    expect(typedInDrawnCase('bnbr'), 'BnBr');
    expect(typedInDrawnCase('cootbu'), 'COOtBu');
    expect(typedInDrawnCase('tbuoco'), 'tBuOCO');
    expect(typedInDrawnCase('nbuli'), 'nBuLi');
    expect(typedInDrawnCase('ch3co'), 'CH3CO');
    expect(typedInDrawnCase('snbu3'), 'SnBu3');
  });

  test('reads a label that starts with a bracket', () {
    expect(typedInDrawnCase('(ch3)2co'), '(CH3)2CO');
    expect(typedInDrawnCase('(nh4)2so4'), '(NH4)2SO4');
    expect(typedInDrawnCase('(ch3co)2o'), '(CH3CO)2O');
    expect(typedInDrawnCase('('), '(');
  });

  test('reads molecules of their own', () {
    expect(typedInDrawnCase('h2'), 'H2');
    expect(typedInDrawnCase('o2'), 'O2');
    expect(typedInDrawnCase('cl2'), 'Cl2');
    expect(typedInDrawnCase('h2so4'), 'H2SO4');
    expect(typedInDrawnCase('et3n'), 'Et3N');
  });

  test('keeps the case of the longest start with a reading', () {
    expect(typedInDrawnCase('co2m'), 'CO2m');
    expect(typedInDrawnCase('sim'), 'Sim');
    expect(typedInDrawnCase('om'), 'om');
    expect(typedInDrawnCase('rt'), 'rt');
    expect(readLabel('co2m').rest, 'CO2m');
  });

  test('reads the small letters of labels typed with capitals', () {
    for (final (typed, rest) in [
      ('CH2oh', 'CH2OH'),
      ('CH2o', 'CH2O'),
      ('CH2Oh', 'CH2OH'),
      ('chO', 'CHO'),
      ('cOOH', 'COOH'),
      ('CO2me', 'CO2Me'),
      ('NHboc', 'NHBoc'),
      ('Et3n', 'Et3N'),
      ('OTbs', 'OTBS'),
    ]) {
      expect(readLabel(typed).rest, rest, reason: typed);
    }
    expect(readLabel('CH3o-'), (rest: 'CH3O', charge: -1));
    expect(typedInDrawnCase('CH2oh'), 'CH2OH');
  });

  test('keeps labels typed with capitals that read as typed', () {
    for (final typed in ['CH2Ph', 'SiMe3', 'NH4', 'CoCl', 'pKa', 'CO2m']) {
      expect(readLabel(typed).rest, typed, reason: typed);
    }
  });

  test('keeps element symbols and text without a reading as typed', () {
    for (final (typed, rest, charge) in [
      ('cl', 'cl', 0),
      ('co', 'co', 0),
      ('fe2+', 'fe', 2),
      ('Ho', 'Ho', 0),
      ('Nh', 'Nh', 0),
      ('CO', 'CO', 0),
      ('Rt', 'Rt', 0),
      ('rt', 'rt', 0),
      ('μ', 'μ', 0),
      ('Δ', 'Δ', 0),
      ('δ+', 'δ', 1),
    ]) {
      final label = readLabel(typed);
      expect(label.rest, rest, reason: typed);
      expect(label.charge, charge, reason: typed);
    }
  });
}

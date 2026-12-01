// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/text_formula.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('writes formulas typed in lower case in capitals', () {
    for (final (typed, formula) in [
      ('ch3', 'CH3'),
      ('h2o', 'H2O'),
      ('k2co3', 'K2CO3'),
      ('nabh4', 'NaBH4'),
      ('ch2cl2', 'CH2Cl2'),
      ('pd(pph3)4', 'Pd(PPh3)4'),
      ('pd2(dba)3', 'Pd2(dba)3'),
      ('zn(oac)2', 'Zn(OAc)2'),
      ('caco3', 'CaCO3'),
      ('co2', 'CO2'),
      ('cs2', 'CS2'),
      ('et3n', 'Et3N'),
      ('boc2o', 'Boc2O'),
      ('5h2o', '5H2O'),
      ('cu2+', 'Cu2+'),
    ]) {
      expect(autoFormulaCase(typed), formula, reason: typed);
    }
  });

  test('knows reagents and solvents without counts', () {
    for (final (typed, formula) in [
      ('thf', 'THF'),
      ('dmf', 'DMF'),
      ('hcl', 'HCl'),
      ('n-buli', 'n-BuLi'),
      ('cdcl3', 'CDCl3'),
      ('pd/c', 'Pd/C'),
      ('sn2', 'SN2'),
    ]) {
      expect(autoFormulaCase(typed), formula, reason: typed);
    }
  });

  test('keeps the case of the longest start that reads as a formula', () {
    expect(autoFormulaCase('co2m'), 'CO2m');
    expect(autoFormulaCase('h2o-thfx'), 'H2O-thfx');
    expect(autoFormulaCase('step2x'), isNull);
  });

  test('reads parts and keeps brackets around the word', () {
    expect(autoFormulaCase('h2o-thf'), 'H2O-THF');
    expect(autoFormulaCase('thf/h2o'), 'THF/H2O');
    expect(autoFormulaCase('(thf'), '(THF');
    expect(autoFormulaCase('thf)'), 'THF)');
  });

  test('leaves words, numbers and words typed with capitals', () {
    for (final word in [
      'no', 'co', 'in', 'ph', 'as', 'he', 'rt', 'r1', '1a', '12h', '2.5', //
      'e1', 'x2', 'step2', 'Ch3', 'THF',
    ]) {
      expect(autoFormulaCase(word), isNull, reason: word);
    }
  });

  test('the Format as Formula button reads words without counts too', () {
    expect(formulaWordCase('co'), 'CO');
    expect(formulaWordCase('Co'), 'CO');
    expect(formulaWordCase('no'), 'NO');
    expect(formulaWordCase('thf'), 'THF');
    expect(formulaWordCase('sime3'), 'SiMe3');
    expect(formulaWordCase('rt'), isNull);
  });
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/atom_label.dart';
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

  test('rejects text that is not a single atom label', () {
    for (final text in [
      '',
      'Xx',
      'CO',
      'OH-',
      '2H',
      'C H',
      'NH2O',
      'H2',
      'HOH',
      // Acetyl, propyl and tosyl rather than elements.
      'Ac',
      'Pr',
      'Ts',
    ]) {
      expect(parseAtomLabel(text), isNull, reason: text);
    }
  });
}

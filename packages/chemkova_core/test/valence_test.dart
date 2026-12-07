// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

int hydrogens(
  String symbol,
  int bonds, {
  int charge = 0,
  int radical = 0,
  int pairs = 0,
}) => implicitHydrogenCount(
  ChemicalElement.parse(symbol),
  bondOrderSum: bonds,
  charge: charge,
  radicalElectrons: radical,
  electronPairs: pairs,
);

void main() {
  test('lists the typical valences of an element', () {
    List<int> valences(String symbol, {int charge = 0}) =>
        typicalValences(ChemicalElement.parse(symbol), charge);

    expect(valences('C'), [4]);
    expect(valences('N'), [3]);
    expect(valences('N', charge: 1), [4]);
    expect(valences('P'), [3, 5]);
    expect(valences('S'), [2, 4, 6]);
    expect(valences('F'), [1]);
    expect(valences('Cl'), [1, 3, 5, 7]);
    expect(valences('H'), [1]);
    expect(valences('H', charge: 1), [0]);
    expect(valences('Fe'), isEmpty);
  });

  test('neutral atoms fill their normal valence', () {
    expect(hydrogens('C', 0), 4);
    expect(hydrogens('C', 3), 1);
    expect(hydrogens('N', 1), 2);
    expect(hydrogens('O', 2), 0);
    expect(hydrogens('Cl', 0), 1);
  });

  test('electron pairs take the electrons hydrogens would bond', () {
    expect(hydrogens('C', 2, pairs: 1), 0, reason: 'a carbene');
    expect(hydrogens('C', 1, pairs: 1), 1);
    expect(hydrogens('O', 1, pairs: 2), 1, reason: 'an alcohol');
    expect(hydrogens('O', 1, pairs: 3), 0);
    expect(hydrogens('N', 1, pairs: 1), 2, reason: 'an amine');
    expect(hydrogens('N', 1, pairs: 2), 0, reason: 'a nitrene');
    expect(hydrogens('S', 1, pairs: 2), 1, reason: 'a thiol');
    expect(hydrogens('Cl', 0, pairs: 3), 1);
    expect(hydrogens('C', 3, charge: -1, pairs: 1), 0, reason: 'a carbanion');
    expect(hydrogens('Fe', 0, pairs: 1), 0);
  });

  test('charged atoms behave like their isoelectronic neighbour', () {
    expect(hydrogens('N', 0, charge: 1), 4);
    expect(hydrogens('O', 0, charge: -1), 1);
    expect(hydrogens('C', 0, charge: 1), 3);
    expect(hydrogens('C', 0, charge: -1), 3);
    expect(hydrogens('B', 0, charge: -1), 4);
    expect(hydrogens('Cl', 0, charge: -1), 0);
  });

  test('third-period atoms can reach higher valences', () {
    expect(hydrogens('S', 0), 2);
    expect(hydrogens('S', 3), 1);
    expect(hydrogens('P', 4), 1);
  });

  test('second-period atoms do not gain hydrogens above their octet', () {
    expect(hydrogens('N', 4), 0);
    expect(hydrogens('C', 5), 0);
  });

  test('radical electrons reduce the hydrogen count', () {
    expect(hydrogens('C', 0, radical: 1), 3);
    expect(hydrogens('C', 0, radical: 2), 2);
  });

  test('metals, noble gases and hydrogen never get implicit hydrogens', () {
    expect(hydrogens('Fe', 0), 0);
    expect(hydrogens('Na', 0, charge: 1), 0);
    expect(hydrogens('He', 0), 0);
    expect(hydrogens('H', 0), 0);
  });
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/atom_label.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Labels with numbers no count, charge or mass number has. They once
/// threw, as an int can't hold 25 digits, or took minutes, building a
/// group of a billion atoms, so each must simply be read, as plain text.
void main() {
  const nines = '9999999999999999999999999';
  for (final label in [
    'CH$nines',
    'C$nines',
    '(CH2)$nines',
    '${nines}C',
    'NR$nines',
    'NR^1_$nines',
    'R^$nines',
    'R$nines',
    'Fe$nines+',
    'Fe^$nines+',
    'CH3(CH2)${nines}CH3',
    'Me$nines',
    'C999999999',
    '(CH2)999999999',
    '((((CH2)99)99)99)99',
    '((((CH2)99)99)99)2O',
    '(Me)9999',
  ]) {
    test('reads the label $label', () {
      final editor = Editor()
        ..press(const Point2(100, 100))
        ..release(const Point2(100, 100));
      final id = editor.molecule.atoms.keys.single;

      expect(editor.setAtomLabel(id, label), isTrue);
      expect(() => editor.drawing, returnsNormally);
      expect(() => editor.warnings, returnsNormally);
      expect(editor.molecule.atoms, hasLength(1));
      expect(() => typedPlaceholderLabel(label), returnsNormally);
      expect(() => writtenHydrogenCount(label), returnsNormally);
      expect(() => findPlaceholders(label), returnsNormally);
    }, timeout: const Timeout(Duration(seconds: 30)));
  }

  test('still reads long chains and their counts', () {
    expect(findAbbreviation('(CH2)17CH3')!.atoms.atoms, hasLength(18));
    expect(splitCharge('Fe3+'), (rest: 'Fe', charge: 3));
    expect(findPlaceholders('R_12')?.count, 12);
  });
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/custom_groups.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a label ChemKova reads already is refused', () {
    for (final label in ['Fmoc', 'Dde', 'CO2Bn2', 'Zzz']) {
      expect(groupLabelProblem(label), isNull, reason: label);
    }
    for (final label in [
      '',
      ' ',
      'My group',
      'Fmoc+',
      '*',
      'Cl',
      'NH2',
      'OMe',
      'Trt',
      'otbs',
      'CH2OH',
      'Ac',
      'ar',
      'R1',
      'X',
    ]) {
      expect(groupLabelProblem(label), isNotNull, reason: label);
    }
  });

  test('another of the user\'s groups takes a label in any case', () {
    expect(groupLabelProblem('fmoc', taken: ['Fmoc']), contains('Another'));
    expect(groupLabelProblem('Dde', taken: ['Fmoc']), isNull);
  });

  test('file names leave out what Windows doesn\'t allow', () {
    expect(groupFileName('Fmoc'), 'Fmoc');
    expect(groupFileName('A/B:C'), 'A_B_C');
    expect(groupFileName('...'), 'Group');
  });

  test('every group the panel offers is one ChemKova reads', () {
    final seen = <String>{};
    for (final section in builtInGroupSections) {
      for (final label in section.labels) {
        expect(seen.add(label), isTrue, reason: label);
        final picture = groupPicture(label);
        expect(picture, isNotNull, reason: label);
        expect(
          picture!.molecule.atoms.values.where(isAttachmentPoint),
          hasLength(1),
          reason: label,
        );
      }
    }
  });
}

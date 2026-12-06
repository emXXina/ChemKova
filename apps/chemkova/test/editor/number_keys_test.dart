// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/custom_groups.dart';
import 'package:chemkova/src/editor/number_keys.dart';
import 'package:chemkova/src/editor/ring_template.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every ring and conformation is named and found again', () {
    final templates = [
      for (var size = 3; size <= 8; size++)
        for (final unsaturated in [false, true])
          RingTemplate(size, unsaturated: unsaturated),
      for (final conformation in RingConformation.values)
        for (final mirrored in [false, if (!conformation.symmetric) true])
          for (final boldFront in [false, true])
            RingTemplate.conformation(
              conformation,
              mirrored: mirrored,
              boldFront: boldFront,
            ),
    ];

    for (final template in templates) {
      expect(ringTemplateOf(templateId(template)), template);
    }
    expect(templateId(RingTemplate.benzene), 'ring:6');
    expect(templateId(const RingTemplate(6)), 'ring:6:saturated');
  });

  test('ids that name no ring give none', () {
    for (final id in [
      'ring:9',
      'ring:x',
      'ring:6:aromatic',
      'conformation:twisted',
      'conformation:chair:upside-down',
      'file:Benzene.chemkova',
      '',
    ]) {
      expect(ringTemplateOf(id), isNull, reason: id);
    }
  });

  test('custom templates are named by their path in the folder', () {
    final id = customTemplateId('Reagents/Boc.mol');

    expect(customTemplatePath(id), 'Reagents/Boc.mol');
    expect(ringTemplateOf(id), isNull);
    expect(customTemplatePath('ring:6'), isNull);
  });

  test('the default groups are ones ChemKova reads and the panel offers', () {
    const elementLabels = {'OH', 'NH2', 'SH'};
    final offered = {
      for (final section in builtInGroupSections) ...section.labels,
    };
    for (final label in defaultAtomKeys.values) {
      expect(offered, contains(label));
      expect(
        elementLabels.contains(label) || findAbbreviation(label) != null,
        isTrue,
        reason: label,
      );
    }
  });

  test('the default keys place what they did before, and groups', () {
    for (var size = 3; size <= 8; size++) {
      expect(
        ringTemplateOf(defaultCanvasKeys[size]!),
        RingTemplate(size, unsaturated: true),
      );
    }
    expect(defaultAtomKeys.keys, containsAll(numberKeyOrder));
  });

  test('labels show their counts lowered', () {
    expect(shownLabel('NH2'), 'NH₂');
    expect(shownLabel('CO2Me'), 'CO₂Me');
    expect(shownLabel('OH'), 'OH');
  });
}

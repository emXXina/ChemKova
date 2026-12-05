// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'ring_template.dart';

/// The templates number keys place over empty canvas or a bond, by default
/// the unsaturated ring of the key's size, as benzene for 6. Each is named
/// as [templateId] names it.
const defaultCanvasKeys = {
  3: 'ring:3',
  4: 'ring:4',
  5: 'ring:5',
  6: 'ring:6',
  7: 'ring:7',
  8: 'ring:8',
};

/// The groups number keys write over an atom, as typed into its label, by
/// default some of the commonest substituents.
const defaultAtomKeys = {
  1: 'OH',
  2: 'NH2',
  3: 'COOH',
  4: 'CHO',
  5: 'OMe',
  6: 'Ph',
  7: 'NO2',
  8: 'CN',
  9: 'CF3',
  0: 'CO2Me',
};

/// The keys in the order they lie on the keyboard.
const numberKeyOrder = [1, 2, 3, 4, 5, 6, 7, 8, 9, 0];

/// Groups offered for number keys over an atom, as typed into a label, in
/// rough order of how often they're drawn.
const commonGroups = [
  'OH',
  'NH2',
  'SH',
  'Me',
  'Et',
  'iPr',
  'tBu',
  'Ph',
  'Bn',
  'OMe',
  'OEt',
  'OAc',
  'COOH',
  'CO2Me',
  'CO2Et',
  'CHO',
  'Ac',
  'CN',
  'NO2',
  'CF3',
  'NHAc',
  'NMe2',
  'Boc',
  'Cbz',
  'NHBoc',
  'Ts',
  'OTs',
  'OTBS',
  'OTMS',
  'Bpin',
];

/// What names a template for number keys in the settings: `ring:6` for
/// benzene, `ring:6:saturated` for cyclohexane, and `conformation:chair`,
/// with `:mirrored` and `:bold` when they apply.
String templateId(RingTemplate template) => switch (template.conformation) {
  final conformation? => [
    'conformation',
    conformation.name,
    if (template.mirrored) 'mirrored',
    if (template.boldFront) 'bold',
  ].join(':'),
  null =>
    template.unsaturated
        ? 'ring:${template.size}'
        : 'ring:${template.size}:saturated',
};

/// The ring [id] names, as [templateId] wrote it, or null for anything else,
/// such as a custom template's [customTemplateId].
RingTemplate? ringTemplateOf(String id) {
  final parts = id.split(':');
  switch (parts) {
    case ['ring', final size, ...final rest]
        when rest.length <= 1 && (rest.isEmpty || rest.single == 'saturated'):
      final n = int.tryParse(size);
      if (n == null || n < 3 || n > 8) return null;
      return RingTemplate(n, unsaturated: rest.isEmpty);
    case ['conformation', final name, ...final rest]:
      final conformation = RingConformation.values.asNameMap()[name];
      if (conformation == null ||
          rest.any((it) => it != 'mirrored' && it != 'bold')) {
        return null;
      }
      final mirrored = rest.contains('mirrored') && !conformation.symmetric;
      return RingTemplate.conformation(
        conformation,
        mirrored: mirrored,
        boldFront: rest.contains('bold'),
      );
    default:
      return null;
  }
}

const _customPrefix = 'file:';

/// Names a custom template by its path inside the Templates folder, with
/// `/` between folders on every system, such as `file:Reagents/Boc.mol`.
String customTemplateId(String pathInTemplates) =>
    '$_customPrefix$pathInTemplates';

/// The path inside the Templates folder that [id] names, or null if it
/// names no custom template.
String? customTemplatePath(String id) =>
    id.startsWith(_customPrefix) ? id.substring(_customPrefix.length) : null;

/// [label] with its digits lowered, as a label shows them, such as NH₂ for
/// NH2, for lists that show labels as text.
String shownLabel(String label) => label.replaceAllMapped(
  RegExp('[0-9]'),
  (match) => String.fromCharCode(0x2080 + int.parse(match[0]!)),
);

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

/// Runs without RDKit installed. tool/rdkit/verify.py does the full comparison
/// of the SMILES and molfile output, which needs RDKit.
void main() {
  final fixtures =
      jsonDecode(File('test/fixtures/conformance.json').readAsStringSync())
          as List<dynamic>;

  for (final fixture in fixtures.cast<Map<String, dynamic>>()) {
    test('${fixture['name']} has the hydrogens RDKit expects', () {
      final molecule = readMolfile(fixture['molfile'] as String);

      var hydrogens = 0;
      molecule.atoms.forEach((id, atom) {
        hydrogens += molecule.hydrogenCount(id);
        if (atom.element.symbol == 'H') hydrogens++;
      });

      expect(hydrogens, fixture['totalHydrogens']);
    });
  }
}

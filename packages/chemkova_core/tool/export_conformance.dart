// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// The output is piped into tool/rdkit/verify.py.

import 'dart:convert';
import 'dart:io';

import 'package:chemkova_core/chemkova_core.dart';

void main(List<String> arguments) {
  final path = arguments.isEmpty
      ? 'test/fixtures/conformance.json'
      : arguments.first;
  final fixtures = jsonDecode(File(path).readAsStringSync()) as List<dynamic>;

  final results = [
    for (final fixture in fixtures.cast<Map<String, dynamic>>())
      () {
        final molecule = readMolfile(fixture['molfile'] as String);
        return {
          'name': fixture['name'],
          'canonical': fixture['canonical'],
          'smiles': writeSmiles(molecule),
          'aromaticSmiles': writeSmiles(_circled(molecule)),
          'molfile': writeMolfile(molecule),
        };
      }(),
  ];
  stdout.write(jsonEncode(results));
}

/// [molecule] with every aromatic ring drawn with a circle, so its SMILES
/// has lower-case aromatic atoms.
Molecule _circled(Molecule molecule) {
  return delocalise(molecule, [
    for (final ring in aromaticRings(molecule)) ...ringBonds(molecule, ring),
  ]);
}

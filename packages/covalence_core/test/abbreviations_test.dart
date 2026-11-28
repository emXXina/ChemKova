import 'dart:math' as math;

import 'package:covalence_core/covalence_core.dart';
import 'package:test/test.dart';

final carbon = ChemicalElement.parse('C');

/// A methyl carbon at the origin with [label] on its right, as in H₃C–OMe.
Molecule methylWith(String label, {int charge = 0}) => Molecule(
  atoms: {
    0: Atom(carbon),
    1: Atom(
      carbon,
      position: const Point2(1.5, 0),
      alias: label,
      charge: charge,
    ),
  },
  bonds: {0: const Bond(0, 1)},
);

/// Element symbols with their counts, hydrogens included.
Map<String, int> formulaOf(Molecule molecule) {
  final counts = <String, int>{};
  for (final id in molecule.atoms.keys) {
    final symbol = molecule.atoms[id]!.element.symbol;
    counts[symbol] = (counts[symbol] ?? 0) + 1;
    final hydrogens = molecule.hydrogenCount(id);
    if (hydrogens > 0) counts['H'] = (counts['H'] ?? 0) + hydrogens;
  }
  return counts;
}

const labels = [
  'Me', 'Et', 'Pr', 'nPr', 'n-Pr', 'iPr', 'i-Pr', 'Bu', 'nBu', 'n-Bu', //
  'iBu', 'i-Bu', 'sBu', 's-Bu', 'tBu', 't-Bu', 'Ph', 'Bn', 'Tol', 'Ac', //
  'Bz', 'Boc', 'Cbz', 'Ts', 'Ms', 'Tf', 'TMS', 'TES', 'TBS', 'TBDMS', //
  'TIPS', 'OMe', 'OEt', 'OiPr', 'OtBu', 'OPh', 'OBn', 'OAc', 'OBz', //
  'OBoc', 'OTs', 'OMs', 'OTf', 'OTMS', 'OTBS', 'OTIPS', 'SMe', 'SPh', //
  'NMe2', 'NEt2', 'NHMe', 'NHAc', 'NHBoc', 'NHCbz', 'NHTs', 'NHPh', 'NO2', //
  'CN', 'CF3', 'CCl3', 'CHO', 'COOH', 'CO2H', 'COOMe', 'CO2Me', 'COOEt', //
  'CO2Et', 'CO2tBu', 'CO2Bn', 'COMe', 'COPh', 'CONH2', 'CONMe2', 'SO2Me', //
  'SO2Ph', 'SO3H', 'PPh2',
];

void main() {
  test('knows groups written either way round, with their charges', () {
    expect(findAbbreviation('OMe')!.reversed, 'MeO');
    expect(findAbbreviation('MeO')!.name, 'OMe');
    expect(findAbbreviation('CO2Me')!.reversed, 'MeO2C');
    expect(findAbbreviation('COOH')!.reversed, 'HOOC');
    expect(findAbbreviation('NO2')!.reversed, 'O2N');
    expect(findAbbreviation('CO2', charge: -1), isNotNull);
    expect(findAbbreviation('CO2'), isNull);
    expect(findAbbreviation('OMe', charge: 1), isNull);
    expect(findAbbreviation('R'), isNull);
    expect(findAbbreviation('ome'), isNull);
  });

  for (final label in labels) {
    test('$label expands without valence problems or overlapping atoms', () {
      final expanded = expandAbbreviations(methylWith(label));
      for (final id in expanded.atoms.keys) {
        expect(expanded.hasValenceProblem(id), isFalse, reason: '$id');
        expect(expanded.atoms[id]!.alias, isNull);
      }
      final positions = [
        for (final atom in expanded.atoms.values) atom.position,
      ];
      for (var i = 0; i < positions.length; i++) {
        for (var j = i + 1; j < positions.length; j++) {
          final dx = positions[i].x - positions[j].x;
          final dy = positions[i].y - positions[j].y;
          expect(
            math.sqrt(dx * dx + dy * dy),
            greaterThan(0.5),
            reason: 'atoms $i and $j',
          );
        }
      }
    });
  }

  test('expands groups into the atoms they stand for', () {
    expect(formulaOf(expandAbbreviations(methylWith('CO2Me'))), {
      'C': 3,
      'H': 6,
      'O': 2,
    });
    expect(formulaOf(expandAbbreviations(methylWith('OTBS'))), {
      'C': 7,
      'H': 18,
      'O': 1,
      'Si': 1,
    });
    expect(formulaOf(expandAbbreviations(methylWith('Ph'))), {'C': 7, 'H': 8});
    expect(
      writeSmiles(expandAbbreviations(methylWith('CO2', charge: -1))),
      contains('[O-]'),
    );
  });

  test('keeps the labelled atom as the one the group is bonded through', () {
    final expanded = expandAbbreviations(methylWith('OMe'));
    final oxygen = expanded.atoms[1]!;
    expect(oxygen.element.symbol, 'O');
    expect(oxygen.position.x, 1.5);
    expect(expanded.bondIdsOf(1), hasLength(2));
    // The methyl goes on away from the bond, to the right.
    final methyl = expanded.atoms.keys.firstWhere((id) => id > 1);
    expect(expanded.atoms[methyl]!.position.x, greaterThan(1.5));
  });

  test('leaves labels it doesn\'t know as they are', () {
    final molecule = methylWith('R');
    expect(identical(expandAbbreviations(molecule), molecule), isTrue);
  });
}

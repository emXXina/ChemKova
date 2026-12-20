// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';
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
  'SO2Ph', 'SO3H', 'PPh2', 'Cy', 'Mes', 'PMP', 'PMB', 'Tr', 'Trt', 'Piv', //
  'Alloc', 'Troc', 'MOM', 'SEM', 'THP', 'Ns', 'TBDPS', 'Bpin', 'N3', //
  'PO3H2',
  // Condensed formulas, either way round.
  'CH2OH', 'HOH2C', 'HOCH2', 'OCH3', 'CH2CH2OH', 'CH3CH2', 'CONHMe', //
  'C(O)Me', 'CH(OH)Me', 'B(OH)2', 'C(CH3)3', 'CH2CO2Me', 'MeO2CH2C', //
  'HO2CCH2', 'CH2Ph', 'PhCH2', 'COCl', 'SO2Cl', 'SO2NH2', 'CHCH2', 'CCH', //
  'OCF3', 'NHNH2', 'CH2NMe2', 'OCH2Ph', 'BocNH', 'CH2OTBS',
];

/// [label] between two methyls, as in H₃C–CO₂–CH₃, with one to the left
/// and one to the right.
Molecule between(String label) => Molecule(
  atoms: {
    0: Atom(carbon, position: const Point2(-1.5, 0)),
    1: Atom(carbon, alias: label),
    2: Atom(carbon, position: const Point2(1.5, 0)),
  },
  bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
);

void main() {
  test('a label reads the way its bonds lean, and where they leave that '
      'open, the way it was reflected', () {
    Molecule labelled(List<Point2> neighbours, {bool reflected = false}) =>
        Molecule(
          atoms: {
            0: Atom(carbon, alias: 'CO2', hydrogensFirst: reflected),
            for (final (i, at) in neighbours.indexed)
              i + 1: Atom(carbon, position: at),
          },
          bonds: {
            for (var i = 0; i < neighbours.length; i++) i: Bond(0, i + 1),
          },
        );

    for (final reflected in [false, true]) {
      // The bonds decide: one to the right turns it round, one to the left
      // doesn't.
      for (final (at, backwards) in const [
        (Point2(1.5, 0), true),
        (Point2(-1.5, 0), false),
      ]) {
        expect(
          labelWrittenBackwards(labelled([at], reflected: reflected), 0),
          backwards,
        );
      }
      // They leave it open: none, straight up, and a link in a chain.
      for (final neighbours in const [
        <Point2>[],
        [Point2(0, 1.5)],
        [Point2(-1.5, 0), Point2(1.5, 0)],
        [Point2(-1.3, 0.75), Point2(1.5, 0), Point2(1.3, 0.75)],
      ]) {
        final molecule = labelled(neighbours, reflected: reflected);
        expect(labelWrittenBackwards(molecule, 0), reflected);
      }
    }

    // The link's onward bond is the one its label reads towards.
    const chain = [Point2(-1.5, 0), Point2(1.5, 0)];
    expect(onwardBond(labelled(chain), 0), 1);
    expect(onwardBond(labelled(chain, reflected: true), 0), 0);
  });

  test('knows groups written either way round, with their charges', () {
    expect(findAbbreviation('OMe')!.reversed, 'MeO');
    expect(findAbbreviation('MeO')!.name, 'OMe');
    expect(findAbbreviation('CO2Me')!.reversed, 'MeO2C');
    expect(findAbbreviation('COOH')!.reversed, 'HOOC');
    expect(findAbbreviation('NO2')!.reversed, 'O2N');
    expect(findAbbreviation('CO2', charge: -1)!.bonds, 1);
    // Without the charge, the link in an ester.
    expect(findAbbreviation('CO2')!.bonds, 2);
    // An oxonium ion, as in a ring, has room for one more bond.
    expect(findAbbreviation('OMe', charge: 1)!.bonds, 2);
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

  test('carries the chain on through carbon, with =O branching off', () {
    // H₃C–O–C(=O)–CH₃: the methyl zigzags on, as aspirin is drawn.
    final expanded = expandAbbreviations(methylWith('OAc'));
    final carbonyl = expanded.atoms.keys.firstWhere(
      (id) =>
          expanded.atoms[id]!.element == carbon &&
          expanded.bondIdsOf(id).length == 3,
    );
    late Point2 doubled;
    late Point2 methyl;
    for (final bondId in expanded.bondIdsOf(carbonyl)) {
      final bond = expanded.bonds[bondId]!;
      final other = expanded.atoms[bond.otherAtom(carbonyl)]!;
      if (bond.order == BondOrder.double) doubled = other.position;
      if (other.element == carbon) methyl = other.position;
    }
    final at = expanded.atoms[carbonyl]!.position;
    // Straight on along the chain's direction, to the right.
    expect(methyl.x, closeTo(at.x + 1.5, 1e-9));
    expect(methyl.y, closeTo(at.y, 1e-9));
    expect(doubled.x, lessThan(at.x));
  });

  test('keeps clear of a label\'s far letters, such as COOH\'s', () {
    // Aspirin with OAc beside COOH, which is one atom at its C while its
    // letters run on to the right, where the zigzag went at first.
    Point2 around(Point2 centre, double degrees) => Point2(
      centre.x + 1.5 * math.cos(degrees * math.pi / 180),
      centre.y + 1.5 * math.sin(degrees * math.pi / 180),
    );
    const centre = Point2(0, 0);
    final ring = [for (var i = 0; i < 6; i++) around(centre, 90.0 - 60 * i)];
    final acid = around(ring[0], 90);
    final ester = around(ring[1], 30);
    final molecule = Molecule(
      atoms: {
        for (var i = 0; i < 6; i++) i: Atom(carbon, position: ring[i]),
        6: Atom(carbon, position: acid, alias: 'COOH'),
        7: Atom(carbon, position: ester, alias: 'OAc'),
      },
      bonds: {
        for (var i = 0; i < 6; i++)
          i: Bond(
            i,
            (i + 1) % 6,
            order: i.isEven ? BondOrder.double : BondOrder.single,
          ),
        6: const Bond(0, 6),
        7: const Bond(1, 7),
      },
    );
    final expanded = expandAbbreviation(molecule, 7)!;
    // COOH's letters, about a letter's width apart.
    final letters = [
      for (var i = 0; i < 4; i++) Point2(acid.x + 0.6 * i, acid.y),
    ];
    for (final MapEntry(key: id, value: atom) in expanded.atoms.entries) {
      if (id < 8) continue;
      for (final letter in letters) {
        final dx = atom.position.x - letter.x;
        final dy = atom.position.y - letter.y;
        expect(
          math.sqrt(dx * dx + dy * dy),
          greaterThan(1.0),
          reason: 'atom $id at ${atom.position} on COOH',
        );
      }
    }
  });

  test('leaves labels it doesn\'t know as they are', () {
    final molecule = methylWith('R');
    expect(identical(expandAbbreviations(molecule), molecule), isTrue);
    for (final text in ['COQ', 'Ar', 'CH2Pol', 'Pd(PPh3)4', 'ome', 'CH']) {
      expect(findAbbreviation(text), isNull, reason: text);
    }
  });

  group('condensed formulas', () {
    String smilesOf(String label) =>
        writeSmiles(expandAbbreviations(methylWith(label)));

    test('bond each atom to the one before that still has room', () {
      expect(smilesOf('CH2OH'), 'CCO');
      expect(smilesOf('CH2OMe'), 'CCOC');
      expect(smilesOf('CH(OH)Me'), 'CC(O)C');
      expect(smilesOf('C(CH3)3'), 'CC(C)(C)C');
      expect(smilesOf('B(OH)2'), 'CB(O)O');
    });

    test('give oxygens and sulfurs double bonds where there is room', () {
      expect(smilesOf('CHO'), 'CC=O');
      expect(smilesOf('CH2CO2H'), 'CCC(=O)O');
      expect(smilesOf('CONHMe'), 'CC(=O)NC');
      expect(smilesOf('SO2Cl'), 'CS(=O)(=O)Cl');
      expect(smilesOf('CCH'), 'CC#C');
    });

    test('read text written for a bond from the right', () {
      for (final (typed, name) in [
        ('HOH2C', 'CH2OH'),
        ('HOCH2', 'CH2OH'),
        ('MeOCH2', 'CH2OMe'),
        ('CH3CH2', 'CH2CH3'),
        ('HO2CCH2', 'CH2CO2H'),
      ]) {
        final group = findAbbreviation(typed)!;
        expect(group.name, name, reason: typed);
        // The way round it was typed keeps its spelling.
        expect(group.reversed, typed);
      }
      expect(findAbbreviation('HOCH2')!.reversedLead, 2);
      expect(findAbbreviation('CH3CH2')!.reversedLead, 3);
      expect(findAbbreviation('HOH2C')!.reversedLead, isNull);
      expect(findAbbreviation('CH2OH')!.reversed, 'HOH2C');
      expect(findAbbreviation('CH(OH)Me')!.reversed, 'Me(HO)HC');
    });

    test('read deuterium, tritium and mass numbers as isotopes', () {
      String smilesWith(String label) =>
          writeSmiles(expandAbbreviations(methylWith(label)));

      expect(smilesWith('CD3'), 'CC([2H])([2H])[2H]');
      expect(smilesWith('CHD2'), 'CC([2H])[2H]');
      expect(smilesWith('OD'), 'CO[2H]');
      expect(smilesWith('ND2'), 'CN([2H])[2H]');
      expect(smilesWith('CT3'), 'CC([3H])([3H])[3H]');
      expect(smilesWith('13CH3'), 'C[13CH3]');
      expect(smilesWith('13CO2Me'), 'C[13C](=O)OC');
      expect(smilesWith('CH(OH)13CH3'), 'CC(O)[13CH3]');
      // After a count, the digits are the count's, so a mass number there
      // can't be told apart from them.
      expect(smilesWith('(CH2)213CH3'), isNot('CCC[13CH3]'));
      expect(smilesWith('18OH'), 'C[18OH]');
      expect(smilesWith('C18O2Me'), 'CC(=[18O])[18O]C');
      for (final label in ['Cd3', 'CdCl2', 'Dy', 'TaCl5', 'OTf', 'TBS']) {
        final atoms = findAbbreviation(label)?.atoms.atoms.values;
        expect(
          atoms?.any((atom) => atom.isotope != null) ?? false,
          isFalse,
          reason: label,
        );
      }
    });

    test('write isotopes either way round, knowing where mass numbers are', () {
      expect(findAbbreviation('CD3')!.reversed, 'D3C');
      expect(findAbbreviation('D3C')!.name, 'CD3');
      expect(findAbbreviation('OD')!.reversed, 'DO');
      expect(findAbbreviation('CHD2')!.reversed, 'D2HC');
      final labelled = findAbbreviation('13CH3')!;
      expect(labelled.reversed, 'H313C');
      expect(labelled.massNumbersIn('13CH3'), [(0, 2)]);
      expect(labelled.massNumbersIn('H313C'), [(2, 4)]);
      expect(labelled.massNumbersIn('CH3'), isEmpty);
      final ester = findAbbreviation('13CO2Me')!;
      expect(ester.reversed, 'MeO213C');
      expect(ester.massNumbersIn('MeO213C'), [(4, 6)]);
      final typedBackwards = findAbbreviation('H313C')!;
      expect(typedBackwards.name, '13CH3');
      expect(typedBackwards.massNumbersIn('H313C'), [(2, 4)]);
      expect(findAbbreviation('CD3')!.massNumbersIn('CD3'), isEmpty);
    });

    test('hold placeholders, which stay open with one bond each', () {
      expect(smilesOf('OR'), 'CO[*:1]');
      expect(smilesOf('NR2'), 'CN([*:1])[*:1]');
      expect(smilesOf('B(R)2'), 'CB([*:1])[*:1]');
      expect(smilesOf('B(OR)2'), 'CB(O[*:1])O[*:1]');
      expect(smilesOf('B(OMe)2'), 'CB(OC)OC');
      expect(smilesOf('CO2R'), 'CC(=O)O[*:1]');
      expect(smilesOf('COR'), 'CC(=O)[*:1]');
      expect(smilesOf('NHAr'), 'CN*');
      expect(smilesOf('CH2X'), 'CC*');
      expect(smilesOf('CX3'), 'CC(*)(*)*');
      final expanded = expandAbbreviations(methylWith('NR^1R^2'));
      expect(
        [for (final atom in expanded.atoms.values) ?atom.alias],
        ['R^1', 'R^2'],
      );
      expect(findAbbreviation('OR')!.bonds, 1);
      expect(findAbbreviation('CR2')!.bonds, 2);
    });

    test('read a charge typed with them on the first atom it fits', () {
      // A borate, as in Suzuki couplings, between the oxygens that bond it.
      final borate = findAbbreviation('B(R)2', charge: -1)!;
      expect(borate.bonds, 2);
      expect(borate.charge, -1);
      expect(borate.atoms.atoms[0]!.charge, -1);
      final expanded = expandAbbreviations(
        Molecule(
          atoms: {
            0: Atom(carbon, position: const Point2(-1.5, 0)),
            1: Atom(carbon, alias: 'B(R)2', charge: -1),
            2: Atom(carbon, position: const Point2(1.5, 0)),
          },
          bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
        ),
      );
      expect(writeSmiles(expanded), 'C[B-](C)([*:1])[*:1]');
      expect(findAbbreviation('NMe3', charge: 1)!.bonds, 1);
      expect(findAbbreviation('B(OH)3', charge: -1)!.bonds, 1);
      expect(findAbbreviation('NH4', charge: 1, bonds: 0)!.bonds, 0);
      // The charge goes past atoms it doesn't fit, onto the O of OH2⁺.
      expect(findAbbreviation('CH2OH2', charge: 1)!.atoms.atoms[1]!.charge, 1);
      expect(findAbbreviation('B(R)2', charge: 2), isNull);
    });

    test('count a placeholder as a label does', () {
      // Digits after R¹'s raised 1 are raised too, so its count is lowered.
      final twice = findAbbreviation('NR^1_2')!;
      expect(twice.reversed, 'R^1_2N');
      expect(
        [for (final atom in twice.atoms.atoms.values) ?atom.alias],
        ['R^1', 'R^1'],
      );
      expect(findAbbreviation('NR^12')!.atoms.atoms[1]!.alias, 'R^12');
      expect(findAbbreviation('NR2')!.reversed, 'R2N');
      expect(findAbbreviation("OR'")!.reversed, "R'O");
      expect(findAbbreviation('RO')!.name, 'OR');
      expect(findAbbreviation('R^{1}O')!.name, 'OR^1');
    });

    test('read molecules of their own around placeholders', () {
      String wholeSmiles(String label) => writeSmiles(
        expandAbbreviations(Molecule(atoms: {0: Atom(carbon, alias: label)})),
      );

      expect(findAbbreviation('ROH', bonds: 0)!.bonds, 0);
      expect(wholeSmiles('ROH'), '[*:1]O');
      expect(wholeSmiles('R2NH'), '[*:1]N[*:1]');
      expect(wholeSmiles('ArB(OH)2'), '*B(O)O');
    });

    test('read organometallic reagents with their metals', () {
      String wholeSmiles(String label) => writeSmiles(
        expandAbbreviations(Molecule(atoms: {0: Atom(carbon, alias: label)})),
      );

      for (final (label, smiles) in [
        ('RMgX', '[*:1][Mg]*'),
        ('RMgBr', '[*:1][Mg]Br'),
        ('MeMgBr', 'C[Mg]Br'),
        ('PhMgCl', 'C1(=CC=CC=C1)[Mg]Cl'),
        ('MeLi', 'C[Li]'),
        ('Et2Zn', 'C(C)[Zn]CC'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(wholeSmiles(label), smiles, reason: label);
      }
      expect(findAbbreviation('MgBr')!.bonds, 1);
      expect(
        writeSmiles(expandAbbreviations(methylWith('CH2MgBr'))),
        'CC[Mg]Br',
      );
      // A metal with room left over is no molecule but a group, as RMg is
      // MgR written for a bond from the right, and it shares no double
      // bonds, so MgO is a link of single bonds.
      expect(findAbbreviation('RMg', bonds: 0)!.bonds, 1);
      expect(
        writeSmiles(expandAbbreviations(between('MgO'))),
        'C[Mg]OC',
      );
    });

    test('are no group of placeholders alone, nor of one with two bonds', () {
      for (final label in ['R', 'R2', "RR'", 'X', 'Ar', '(R)2', 'RH']) {
        expect(findAbbreviation(label, bonds: 1), isNull, reason: label);
      }
      // The second F would go onto the R, as the first has no room left.
      expect(findAbbreviation('RFF', bonds: 0), isNull);
      expect(findAbbreviation('RF', bonds: 0)!.bonds, 0);
      // An element that starts like a placeholder isn't one with a letter
      // left over.
      expect(findAbbreviation('ORb'), isNull);
    });

    test('links in a chain form two bonds', () {
      for (final link in ['CO2', 'CO', 'SO2', 'NMe', '(CH2)3', 'OCH2O']) {
        expect(findAbbreviation(link)!.bonds, 2, reason: link);
      }
      expect(findAbbreviation('CH2OH')!.bonds, 1);
    });
  });

  group('links in a chain', () {
    test('bond onward through their last atom', () {
      expect(writeSmiles(expandAbbreviations(between('CO2'))), 'CC(=O)OC');
      expect(writeSmiles(expandAbbreviations(between('SO2'))), 'CS(C)(=O)=O');
      expect(writeSmiles(expandAbbreviations(between('NMe'))), 'CN(C)C');
      expect(writeSmiles(expandAbbreviations(between('(CH2)3'))), 'CCCCC');
    });

    test('carry the chain on in a zigzag, moving what comes after', () {
      // Ethyl on the left and methyl on the right, zigzagging as drawn.
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon, position: const Point2(-2.598, 0)),
          1: Atom(carbon, position: const Point2(-1.299, 0.75)),
          2: Atom(carbon, alias: 'CO2'),
          3: Atom(carbon, position: const Point2(1.299, 0.75)),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2), 2: const Bond(2, 3)},
      );
      final expanded = expandAbbreviations(molecule);
      Point2 at(int id) => expanded.atoms[id]!.position;
      final oxygen = expanded.bonds[2]!.otherAtom(3);
      // The ester oxygen takes the methyl's place, and the methyl goes on.
      expect(expanded.atoms[oxygen]!.element.symbol, 'O');
      expect(at(oxygen).x, closeTo(1.299, 1e-3));
      expect(at(oxygen).y, closeTo(0.75, 1e-3));
      expect(at(3).x, closeTo(2.598, 1e-3));
      expect(at(3).y, closeTo(0, 1e-3));
      // The carbonyl oxygen points away from the chain.
      final carbonyl = expanded.atoms.keys.firstWhere(
        (id) => id != oxygen && expanded.atoms[id]!.element.symbol == 'O',
      );
      expect(at(carbonyl).y, closeTo(-1.5, 1e-3));
    });

    /// Ethyl, then [label], then [tail] zigzagging on to the right.
    Molecule chainWith(String label, List<Point2> tail) => Molecule(
      atoms: {
        0: Atom(carbon, position: const Point2(-2.598, 0)),
        1: Atom(carbon, position: const Point2(-1.299, 0.75)),
        2: Atom(carbon, alias: label),
        for (final (i, at) in tail.indexed) 3 + i: Atom(carbon, position: at),
      },
      bonds: {
        0: const Bond(0, 1),
        1: const Bond(1, 2),
        for (var i = 0; i < tail.length; i++)
          2 + i: Bond(i == 0 ? 2 : 2 + i, 3 + i),
      },
    );

    test('keep what comes after zigzagging the way it went', () {
      final expanded = expandAbbreviations(
        chainWith('CO2', const [Point2(1.299, 0.75), Point2(2.598, 0)]),
      );
      // Mirrored rather than turned, the ethyl goes on to the right instead
      // of hanging down.
      expect(expanded.atoms[3]!.position.x, closeTo(2.598, 1e-3));
      expect(expanded.atoms[3]!.position.y, closeTo(0, 1e-3));
      expect(expanded.atoms[4]!.position.x, closeTo(3.897, 1e-3));
      expect(expanded.atoms[4]!.position.y, closeTo(0.75, 1e-3));
    });

    /// The handedness of [centre], with its neighbours renamed by [rename],
    /// so centres in two molecules can be compared.
    bool handedness(TetrahedralCentre centre, Map<int, int> rename) {
      final ids = [
        for (final id in centre.neighbours) id == null ? -1 : rename[id] ?? id,
      ];
      var inversions = 0;
      for (var i = 0; i < ids.length; i++) {
        for (var j = i + 1; j < ids.length; j++) {
          if (ids[i] > ids[j]) inversions++;
        }
      }
      return centre.isCounterClockwise ^ inversions.isOdd;
    }

    for (final hash in [false, true]) {
      test('keep a stereocentre in what they mirror as it was, '
          '${hash ? 'hashed' : 'wedged'}', () {
        // A stereocentre on the ethyl after the link, with F going down.
        final chain = chainWith('CO2', const [
          Point2(1.299, 0.75),
          Point2(2.598, 0),
          Point2(3.897, 0.75),
        ]);
        final molecule = Molecule(
          atoms: {
            ...chain.atoms,
            6: Atom(
              ChemicalElement.parse('F'),
              position: const Point2(2.598, -1.5),
            ),
          },
          bonds: {
            ...chain.bonds,
            5: Bond(4, 6, stereo: hash ? BondStereo.hash : BondStereo.wedge),
          },
        );
        final before = analyzeStereo(molecule).centres[4]!;
        final expanded = expandAbbreviations(molecule);
        final after = analyzeStereo(expanded).centres[4]!;

        // Mirrored to zigzag on, so the F goes up and the wedge turns.
        expect(expanded.atoms[6]!.position.y, greaterThan(0));
        expect(
          expanded.bonds[5]!.stereo,
          hash ? BondStereo.wedge : BondStereo.hash,
        );
        expect(handedness(after, const {}), handedness(before, const {}));
      });
    }

    test('count what comes after from where its bond starts', () {
      // As the drawing makes room for the label, the ethyl after it was
      // drawn from the label's far letter, 0.7 right of the atom.
      const offset = 0.7;
      final molecule = chainWith('CO2', const [
        Point2(offset + 1.299, 0.75),
        Point2(offset + 2.598, 0),
      ]);
      final expanded = expandAbbreviation(molecule, 2, onwardOffset: offset)!;
      final a = expanded.atoms[3]!.position;
      final b = expanded.atoms[4]!.position;
      final degrees = math.atan2(b.y - a.y, b.x - a.x) * 180 / math.pi;
      // Still at a multiple of 30°, not turned askew.
      expect((degrees / 30 - (degrees / 30).round()).abs(), lessThan(1e-3));
    });

    test('keep the bond direction of a wedge they pass on', () {
      final molecule = between(
        'CO2',
      ).replaceBond(1, const Bond(2, 1, stereo: BondStereo.wedge));
      final bond = expandAbbreviations(molecule).bonds[1]!;
      expect(bond.begin, 2);
      expect(bond.stereo, BondStereo.wedge);
    });
  });

  test('lays groups out clear of other atoms', () {
    // A methyl where OMe's carbon would go straight on.
    final molecule = methylWith('OMe')
        .addAtom(
          Atom(
            carbon,
            position: Point2(
              1.5 + 1.5 * math.cos(math.pi / 3),
              1.5 * math.sin(math.pi / 3),
            ),
          ),
        )
        .$1;
    final expanded = expandAbbreviations(molecule);
    for (final id in expanded.atoms.keys) {
      for (final other in expanded.atoms.keys) {
        if (id >= other) continue;
        final a = expanded.atoms[id]!.position;
        final b = expanded.atoms[other]!.position;
        expect(
          math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2)),
          greaterThan(1),
          reason: 'atoms $id and $other',
        );
      }
    }
  });

  test('finds table spellings whatever their case', () {
    expect(tableSpellingIgnoringCase('otbs'), 'OTBS');
    expect(tableSpellingIgnoringCase('meo'), 'MeO');
    expect(tableSpellingIgnoringCase('BOC'), 'Boc');
    expect(tableSpellingIgnoringCase('co2', charge: -1), 'CO2');
    expect(tableSpellingIgnoringCase('co2'), isNull);
    expect(tableSpellingIgnoringCase('ch4'), isNull);
  });

  group('molecules of their own', () {
    Molecule lone(String label) =>
        Molecule(atoms: {0: Atom(carbon, alias: label)});
    String smilesOf(String label) =>
        writeSmiles(expandAbbreviations(lone(label)));

    test('form no bonds, read where no atom is left with room', () {
      for (final (label, smiles) in [
        ('H2', '[H][H]'),
        ('O2', 'O=O'),
        ('N2', 'N#N'),
        ('Cl2', 'ClCl'),
        ('H2O2', 'OO'),
        ('H2SO4', 'S(O)(O)(=O)=O'),
        ('H3PO4', 'P(=O)(O)(O)O'),
        ('HClO4', 'Cl(=O)(=O)(=O)O'),
        ('H2CO3', 'C(=O)(O)O'),
        ('CH3COOH', 'CC(=O)O'),
        ('HOCH2CH2OH', 'OCCO'),
        ('MeOH', 'CO'),
        ('Et2O', 'C(C)OCC'),
        ('Et3N', 'C(C)N(CC)CC'),
        ('PhH', 'C1=CC=CC=C1'),
        ('SF6', 'S(F)(F)(F)(F)(F)F'),
      ]) {
        expect(findAbbreviation(label)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('come before links on an atom without bonds', () {
      for (final (label, smiles) in [
        ('CO2', 'C(=O)=O'),
        ('SO2', 'S(=O)=O'),
        ('CS2', 'C(=S)=S'),
        ('HCN', 'C#N'),
        ('HCCH', 'C#C'),
        ('Me2CO', 'CC(C)=O'),
        ('Me2SO', 'CS(C)=O'),
      ]) {
        expect(findAbbreviation(label)!.bonds, 2, reason: label);
        expect(findAbbreviation(label, bonds: 1)!.bonds, 2, reason: label);
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      expect(writeSmiles(expandAbbreviations(between('CO2'))), 'CC(=O)OC');
    });

    test('leave groups, and text with atoms still open, as they are', () {
      for (final label in ['OMe', 'CH2OH', 'Me', 'Ph', 'CO', 'CS']) {
        expect(
          findAbbreviation(label, bonds: 0)!.bonds,
          isNot(0),
          reason: label,
        );
      }
      for (final label in [
        'HH', 'O3', 'S8', 'N2O', 'HNO3', 'MeCl2', 'NaNO3', 'C2H6', //
      ]) {
        expect(findAbbreviation(label, bonds: 0), isNull, reason: label);
      }
    });

    test('read salts as ions', () {
      for (final (label, smiles) in [
        ('NaCl', '[Na+].[Cl-]'),
        ('LiCl', '[Li+].[Cl-]'),
        ('NaOH', '[Na+].[OH-]'),
        ('NaOMe', '[Na+].[O-]C'),
        ('KOtBu', '[K+].[O-]C(C)(C)C'),
        ('NaCN', '[Na+].[C-]#N'),
        ('NaH', '[Na+].[H-]'),
        ('MgBr2', '[Mg+2].[Br-].[Br-]'),
        ('CaCl2', '[Ca+2].[Cl-].[Cl-]'),
      ]) {
        expect(findAbbreviation(label)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('keep ions apart', () {
      final ions = expandAbbreviations(lone('NaCl'));
      final [na, cl] = [for (final atom in ions.atoms.values) atom.position];
      expect(ions.bonds, isEmpty);
      expect(
        math.sqrt(math.pow(na.x - cl.x, 2) + math.pow(na.y - cl.y, 2)),
        closeTo(1.5 * 1.5, 1e-9),
      );
    });

    test('read salts with counts as cations and an anion to balance', () {
      for (final (label, smiles) in [
        ('Na2CO3', '[Na+].[Na+].C([O-])([O-])=O'),
        ('Cs2CO3', '[Cs+].[Cs+].C([O-])([O-])=O'),
        ('CaCO3', '[Ca+2].C([O-])([O-])=O'),
        ('Na2SO4', '[Na+].[Na+].S([O-])([O-])(=O)=O'),
        ('MgSO4', '[Mg+2].S([O-])([O-])(=O)=O'),
        ('K3PO4', '[K+].[K+].[K+].P([O-])([O-])([O-])=O'),
        (
          'Ca3(PO4)2',
          '[Ca+2].[Ca+2].[Ca+2].P([O-])([O-])([O-])=O.P([O-])([O-])([O-])=O',
        ),
        ('NaHCO3', '[Na+].C([O-])(=O)O'),
        ('KHSO4', '[K+].S([O-])(=O)(=O)O'),
        ('Na2S', '[Na+].[Na+].[S-2]'),
        ('MgO', '[Mg+2].[O-2]'),
        ('NH4Cl', '[NH4+].[Cl-]'),
        ('(NH4)2SO4', '[NH4+].[NH4+].S([O-])([O-])(=O)=O'),
        ('NH4OAc', '[NH4+].[O-]C(=O)C'),
        ('NaBH4', '[Na+].[BH4-]'),
        ('NaBH3CN', '[Na+].[BH3-]C#N'),
        ('NaBH(OAc)3', '[Na+].[BH-](OC(=O)C)(OC(=O)C)OC(=O)C'),
        ('LiAlH4', '[Li+].[AlH4-]'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      // Nitrate needs an N⁺, which the anion's charges don't make.
      expect(findAbbreviation('NaNO3'), isNull);
    });

    test('read ions in end groups, but not in links or on placeholders', () {
      for (final (label, smiles) in [
        ('CO2Na', 'CC(=O)[O-].[Na+]'),
        ('SO3Na', 'CS(=O)(=O)[O-].[Na+]'),
        ('ONa', 'C[O-].[Na+]'),
        ('OLi', 'C[O-].[Li+]'),
      ]) {
        expect(findAbbreviation(label, bonds: 1)!.bonds, 1, reason: label);
        expect(
          writeSmiles(expandAbbreviations(methylWith(label))),
          smiles,
          reason: label,
        );
      }
      expect(findAbbreviation('NaX', bonds: 1), isNull);
      expect(findAbbreviation('KCN', bonds: 1)!.bonds, 0);
      // A superatom can't hold atoms that fall apart.
      final (_, superatoms) = expandAbbreviationsToSuperatoms(
        methylWith('CO2Na'),
      );
      expect(superatoms, isEmpty);
    });

    test('read deuterium and tritium, and mass numbers, as isotopes', () {
      for (final (label, smiles) in [
        ('D2', '[2H][2H]'),
        ('HD', '[H][2H]'),
        ('T2', '[3H][3H]'),
        ('D2O', 'O([2H])[2H]'),
        ('CDCl3', 'C([2H])(Cl)(Cl)Cl'),
        ('CD3OD', 'C([2H])([2H])([2H])O[2H]'),
        ('CD3CN', 'C([2H])([2H])([2H])C#N'),
        ('CD2Cl2', 'C([2H])([2H])(Cl)Cl'),
        ('CD3SOCD3', 'C([2H])([2H])([2H])S(=O)C([2H])([2H])[2H]'),
        ('H218O', '[18OH2]'),
        ('13CO2', '[13C](=O)=O'),
        ('Me13CO2H', 'C[13C](=O)O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)?.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      for (final label in ['HH', 'DD', 'D', 'T', 'C2D6']) {
        expect(findAbbreviation(label, bonds: 0), isNull, reason: label);
      }
    });

    test('expand from the labelled atom at the usual bond length', () {
      final expanded = expandAbbreviations(lone('O2'));
      expect(expanded.atoms, hasLength(2));
      expect(expanded.bonds.values.single.order, BondOrder.double);
      final a = expanded.atoms[0]!.position;
      final b = expanded.atoms.values.last.position;
      expect(a.x, 0);
      expect(
        math.sqrt(math.pow(b.x - a.x, 2) + math.pow(b.y - a.y, 2)),
        closeTo(1.5, 1e-9),
      );
    });
  });
}

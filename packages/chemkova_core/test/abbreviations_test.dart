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
    // A link bonded onward through its first atom has none.
    for (final link in ['NMe', 'CH(CO2Na)']) {
      final molecule = labelled(chain);
      expect(
        onwardBond(
          molecule.replaceAtom(0, Atom(carbon, alias: link)),
          0,
        ),
        isNull,
        reason: link,
      );
    }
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
        // Halides and hydrides too, as PubChem writes them.
        ('MgBr2', '[Mg](Br)Br'),
        ('ZnCl2', '[Zn](Cl)Cl'),
        ('LiCl', '[Li]Cl'),
        ('LiH', '[LiH]'),
        ('ClMgOtBu', 'Cl[Mg+].[O-]C(C)(C)C'),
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
      // MgR written for a bond from the right.
      expect(findAbbreviation('RMg', bonds: 0)!.bonds, 1);
      // A lone MgBr is the end group, not Mg²⁺ with a bromide of charge −2.
      expect(findAbbreviation('MgBr', bonds: 0)!.bonds, 1);
      // Mg–O is ionic and never Mg=O, so MgO is the salt even in a chain.
      expect(findAbbreviation('MgO', bonds: 2)!.bonds, 0);
      expect(
        writeSmiles(expandAbbreviations(between('MgO'))),
        contains('[O-2]'),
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
      expect(findAbbreviation('ORn'), isNull);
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

    test('are written from their other end where that reads the same', () {
      for (final (label, turned) in [
        ('PPh3', 'Ph3P'),
        ('Ph3P', 'PPh3'),
        ('NEt3', 'Et3N'),
        ('Et2O', 'OEt2'),
        ('P(OEt)3', '(EtO)3P'),
        ('MeOH', 'HOMe'),
        ('H218O', '18OH2'),
      ]) {
        final molecule = findAbbreviation(label, bonds: 0)!;
        expect(molecule.name, label);
        expect(molecule.reversed, turned, reason: label);
        expect(
          sameStructure(lone(turned), const [0], lone(label), const [0]),
          isTrue,
          reason: label,
        );
      }
      expect(findAbbreviation('H218O', bonds: 0)!.massNumbersIn('18OH2'), [
        (0, 2),
      ]);
      // O₄SH₂ would be a chain of oxygens, and names have no other end.
      for (final label in ['H2SO4', 'CH3COOH', 'O2', 'THF', 'CO', 'C6H6']) {
        expect(
          findAbbreviation(label, bonds: 0)!.reversed,
          label,
          reason: label,
        );
      }
    });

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
      for (final label in ['OMe', 'CH2OH', 'Me', 'Ph', 'CS']) {
        expect(
          findAbbreviation(label, bonds: 0)!.bonds,
          isNot(0),
          reason: label,
        );
      }
      for (final label in ['HH', 'MeCl2', 'Pd(PPh3)4', 'C4H10']) {
        expect(findAbbreviation(label, bonds: 0), isNull, reason: label);
      }
    });

    test('read salts as ions', () {
      for (final (label, smiles) in [
        ('NaCl', '[Na+].[Cl-]'),
        ('LiOtBu', '[Li+].[O-]C(C)(C)C'),
        ('Zn(OTf)2', '[Zn+2].[O-]S(=O)(=O)C(F)(F)F.[O-]S(=O)(=O)C(F)(F)F'),
        ('NaOH', '[Na+].[OH-]'),
        ('NaOMe', '[Na+].[O-]C'),
        ('KOtBu', '[K+].[O-]C(C)(C)C'),
        ('NaCN', '[Na+].[C-]#N'),
        ('NaH', '[Na+].[H-]'),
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
    });

    test('read bridged anions from their table', () {
      for (final (label, smiles) in [
        ('K2Cr2O7', '[K+].[K+].[O-][Cr](=O)(=O)O[Cr](=O)(=O)[O-]'),
        ('Na2S2O8', '[Na+].[Na+].[O-]S(=O)(=O)OOS(=O)(=O)[O-]'),
        ('Na2S2O5', '[Na+].[Na+].[O-]S(=O)S(=O)(=O)[O-]'),
        (
          'Na4P2O7',
          '[Na+].[Na+].[Na+].[Na+].[O-]P(=O)([O-])OP(=O)([O-])[O-]',
        ),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read transition metals, halides covalent and the rest as ions', () {
      for (final (label, smiles) in [
        ('AgCl', '[Ag]Cl'),
        ('CuI', '[Cu]I'),
        ('CuCN', '[Cu]C#N'),
        ('FeCl2', '[Fe](Cl)Cl'),
        ('FeCl3', '[Fe](Cl)(Cl)Cl'),
        ('PdCl2', '[Pd](Cl)Cl'),
        ('TiCl4', '[Ti](Cl)(Cl)(Cl)Cl'),
        ('MeHgCl', 'C[Hg]Cl'),
        ('Bu3SnH', 'C(CCC)[SnH](CCCC)CCCC'),
        ('AgNO3', '[Ag+].[N+]([O-])([O-])=O'),
        ('AgOTf', '[Ag+].[O-]S(=O)(=O)C(F)(F)F'),
        ('Ag2O', '[Ag+].[Ag+].[O-2]'),
        ('Cu2O', '[Cu+].[Cu+].[O-2]'),
        ('CuSO4', '[Cu+2].S([O-])([O-])(=O)=O'),
        (
          'Fe2(SO4)3',
          '[Fe+3].[Fe+3].S([O-])([O-])(=O)=O.S([O-])([O-])(=O)=O'
              '.S([O-])([O-])(=O)=O',
        ),
        ('Pd(OAc)2', '[Pd+2].[O-]C(=O)C.[O-]C(=O)C'),
        ('Ti(OiPr)4', '[Ti+4].[O-]C(C)C.[O-]C(C)C.[O-]C(C)C.[O-]C(C)C'),
        ('BaSO4', '[Ba+2].S([O-])([O-])(=O)=O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      // A phosphine needs a dative bond, and no anion's carbon takes four
      // charges.
      expect(findAbbreviation('Pd(PPh3)4', bonds: 0), isNull);
      expect(findAbbreviation('Pd(PPh3)2Cl2', bonds: 0), isNull);
      expect(findAbbreviation('Co2Me', bonds: 0), isNull);
    });

    test('read metals in all their usual oxidation states', () {
      for (final (label, smiles) in [
        ('RhCl3', '[Rh](Cl)(Cl)Cl'),
        ('IrCl3', '[Ir](Cl)(Cl)Cl'),
        ('RuCl3', '[Ru](Cl)(Cl)Cl'),
        ('MoCl5', '[Mo](Cl)(Cl)(Cl)(Cl)Cl'),
        ('WCl6', '[W](Cl)(Cl)(Cl)(Cl)(Cl)Cl'),
        ('MnCl2', '[Mn](Cl)Cl'),
        ('CrCl3', '[Cr](Cl)(Cl)Cl'),
        ('CrCl2', '[Cr](Cl)Cl'),
        ('VCl3', '[V](Cl)(Cl)Cl'),
        ('ZrCl4', '[Zr](Cl)(Cl)(Cl)Cl'),
        ('InCl3', '[In](Cl)(Cl)Cl'),
        ('GaCl3', '[Ga](Cl)(Cl)Cl'),
        ('CdCl2', '[Cd](Cl)Cl'),
        ('LaCl3', '[La](Cl)(Cl)Cl'),
        ('TiCl3', '[Ti](Cl)(Cl)Cl'),
        ('Mn(OAc)3', '[Mn+3].[O-]C(=O)C.[O-]C(=O)C.[O-]C(=O)C'),
        ('Mn(OAc)2', '[Mn+2].[O-]C(=O)C.[O-]C(=O)C'),
        (
          'Eu(OTf)3',
          '[Eu+3].[O-]S(=O)(=O)C(F)(F)F.[O-]S(=O)(=O)C(F)(F)F'
              '.[O-]S(=O)(=O)C(F)(F)F',
        ),
        ('Tl(OAc)3', '[Tl+3].[O-]C(=O)C.[O-]C(=O)C.[O-]C(=O)C'),
        ('SrCO3', '[Sr+2].C([O-])([O-])=O'),
        ('RbOH', '[Rb+].[OH-]'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read double bonds from Mn, Cr and their like to oxygens', () {
      for (final (label, smiles) in [
        ('CrO3', '[Cr](=O)(=O)=O'),
        ('MnO2', '[Mn](=O)=O'),
        ('WO3', '[W](=O)(=O)=O'),
        ('MoO3', '[Mo](=O)(=O)=O'),
        ('CrO2Cl2', '[Cr](=O)(=O)(Cl)Cl'),
        ('VOCl3', '[V](=O)(Cl)(Cl)Cl'),
        ('VO(OiPr)3', '[V](=O)(OC(C)C)(OC(C)C)OC(C)C'),
        ('MeReO3', 'C[Re](=O)(=O)=O'),
        ('Na2MoO4', '[Na+].[Na+].[Mo]([O-])([O-])(=O)=O'),
        ('Na2WO4', '[Na+].[Na+].[W]([O-])([O-])(=O)=O'),
        ('K2OsO4', '[K+].[K+].[Os]([O-])([O-])(=O)=O'),
        ('KReO4', '[K+].[Re]([O-])(=O)(=O)=O'),
        ('NaVO3', '[Na+].[V]([O-])(=O)=O'),
        ('K2FeO4', '[K+].[K+].[Fe]([O-])([O-])(=O)=O'),
        ('K2MnO4', '[K+].[K+].[Mn]([O-])([O-])(=O)=O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read metals bonded to their own kind, and tin with a carbon', () {
      for (final (label, smiles) in [
        ('Bu3SnSnBu3', 'C(CCC)[Sn](CCCC)(CCCC)[Sn](CCCC)(CCCC)CCCC'),
        ('Me3SnSnMe3', 'C[Sn](C)(C)[Sn](C)(C)C'),
        ('Bu3SnOMe', 'C(CCC)[Sn](CCCC)(CCCC)OC'),
        ('PhHgOAc', 'C1(=CC=CC=C1)[Hg]OC(=O)C'),
        ('Al(OiPr)3', '[Al](OC(C)C)(OC(C)C)OC(C)C'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      // Sn read as S with an n-butyl would leave a sulfur with three bonds
      // and a charge.
      expect(smilesOf('Bu3SnSnBu3'), isNot(contains('S-')));
    });

    test('read oxides atom by atom, in two oxidation states where needed', () {
      for (final (label, smiles) in [
        ('Fe2O3', '[Fe+3].[Fe+3].[O-2].[O-2].[O-2]'),
        ('Fe3O4', '[Fe+3].[Fe+3].[Fe+2].[O-2].[O-2].[O-2].[O-2]'),
        ('Pb3O4', '[Pb+4].[Pb+2].[Pb+2].[O-2].[O-2].[O-2].[O-2]'),
        ('FeO', '[Fe+2].[O-2]'),
        ('Al2O3', '[Al+3].[Al+3].[O-2].[O-2].[O-2]'),
        ('Cr2O3', '[Cr+3].[Cr+3].[O-2].[O-2].[O-2]'),
        ('TiO2', '[Ti+4].[O-2].[O-2]'),
        ('PbO2', '[Pb+4].[O-2].[O-2]'),
        ('PtO2', '[Pt+4].[O-2].[O-2]'),
        ('MnO', '[Mn+2].[O-2]'),
        ('CuO', '[Cu+2].[O-2]'),
        ('Li3N', '[Li+].[Li+].[Li+].[N-3]'),
        ('Mg3N2', '[Mg+2].[Mg+2].[Mg+2].[N-3].[N-3]'),
        ('FeS', '[Fe+2].[S-2]'),
        ('BaO2', '[Ba+2].[O-][O-]'),
        ('Na2O2', '[Na+].[Na+].[O-][O-]'),
        ('KO2', '[K+].[O-][O]'),
        ('CaC2', '[Ca+2].[C-]#[C-]'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read anions around a metal, and their acids', () {
      for (final (label, smiles) in [
        ('K2PtCl4', '[K+].[K+].[Pt-2](Cl)(Cl)(Cl)Cl'),
        ('K2PdCl4', '[K+].[K+].[Pd-2](Cl)(Cl)(Cl)Cl'),
        ('NaAuCl4', '[Na+].[Au-](Cl)(Cl)(Cl)Cl'),
        ('K3Fe(CN)6', '[K+].[K+].[K+].[Fe-3](C#N)(C#N)(C#N)(C#N)(C#N)C#N'),
        ('K4Fe(CN)6', '[K+].[K+].[K+].[K+].[Fe-4](C#N)(C#N)(C#N)(C#N)(C#N)C#N'),
        ('LiAlH(OtBu)3', '[Li+].[AlH-](OC(C)(C)C)(OC(C)(C)C)OC(C)(C)C'),
        ('HAuCl4', '[H+].[Au-](Cl)(Cl)(Cl)Cl'),
        ('H2PtCl6', '[H+].[H+].[Pt-2](Cl)(Cl)(Cl)(Cl)(Cl)Cl'),
        ('HBF4', '[H+].[B-](F)(F)(F)F'),
        ('HPF6', '[H+].[P-](F)(F)(F)(F)(F)F'),
        ('Me2CuLi', '[Li+].C[Cu-]C'),
        ('Bu2CuLi', '[Li+].C(CCC)[Cu-]CCCC'),
        ('Ph2CuLi', '[Li+].C1(=CC=CC=C1)[Cu-]C1=CC=CC=C1'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('lay out ions that no anion joins', () {
      for (final (label, smiles) in [
        ('Hg2(NO3)2', '[Hg+].[Hg+].[N+]([O-])([O-])=O.[N+]([O-])([O-])=O'),
        (
          'Rh2(OAc)4',
          '[Rh+2].[Rh+2].[O-]C(=O)C.[O-]C(=O)C.[O-]C(=O)C.[O-]C(=O)C',
        ),
        ('Na2(NO3)2', '[Na+].[Na+].[N+]([O-])([O-])=O.[N+]([O-])([O-])=O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read onium salts', () {
      for (final (label, smiles) in [
        ('Bu4NF', 'C(CCC)[N+](CCCC)(CCCC)CCCC.[F-]'),
        ('Bu4NBr', 'C(CCC)[N+](CCCC)(CCCC)CCCC.[Br-]'),
        ('Bu4NHSO4', 'C(CCC)[N+](CCCC)(CCCC)CCCC.S([O-])(=O)(=O)O'),
        ('Bu4NOH', 'C(CCC)[N+](CCCC)(CCCC)CCCC.[OH-]'),
        ('Me4NOH', 'C[N+](C)(C)C.[OH-]'),
        ('Et3NHCl', 'C(C)[NH+](CC)CC.[Cl-]'),
        (
          'Ph4PBr',
          'C1(=CC=CC=C1)[P+](C1=CC=CC=C1)(C1=CC=CC=C1)C1=CC=CC=C1.[Br-]',
        ),
        ('Ph3PMeBr', 'C1(=CC=CC=C1)[P+](C1=CC=CC=C1)(C1=CC=CC=C1)C.[Br-]'),
        ('Me3SI', 'C[S+](C)C.[I-]'),
        ('Me3SOI', 'C[S+](C)(C)=O.[I-]'),
        ('Me3OBF4', 'C[O+](C)C.[B-](F)(F)(F)F'),
        ('Ph2IOTf', 'C1(=CC=CC=C1)[I+]C1=CC=CC=C1.[O-]S(=O)(=O)C(F)(F)F'),
        ('HCO2NH4', '[NH4+].C([O-])=O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      // A P with halogens around it keeps them.
      expect(smilesOf('PCl5'), 'P(Cl)(Cl)(Cl)(Cl)Cl');
      expect(
        smilesOf('Ph3PCl2'),
        'C1(=CC=CC=C1)P(C1=CC=CC=C1)(C1=CC=CC=C1)(Cl)Cl',
      );
      expect(findAbbreviation('Et3NCl', bonds: 0), isNull);
    });

    test('read more anions from their table', () {
      for (final (label, smiles) in [
        ('Na2S2O4', '[Na+].[Na+].[O-]S(=O)S(=O)[O-]'),
        ('KHSO5', '[K+].[O-]S(=O)(=O)OO'),
        ('Na2C2O4', '[Na+].[Na+].[O-]C(=O)C(=O)[O-]'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read molecules a formula read along can\'t give, and names', () {
      for (final (label, smiles) in [
        ('CO', '[C-]#[O+]'),
        ('N2O', '[N-]=[N+]=O'),
        ('O3', '[O-][O+]=O'),
        ('HNO3', 'O[N+]([O-])=O'),
        ('C2H6', 'CC'),
        ('C2H4', 'C=C'),
        ('C2H2', 'C#C'),
        ('C6H6', 'C1=CC=CC=C1'),
        ('C3H8', 'CCC'),
        ('S8', 'S1SSSSSSS1'),
        ('V2O5', 'O=[V](=O)O[V](=O)=O'),
        ('Mn2O7', 'O=[Mn](=O)(=O)O[Mn](=O)(=O)=O'),
        ('P2O5', 'O=P(=O)OP(=O)=O'),
        ('THF', 'C1CCOC1'),
        ('DMF', 'CN(C)C=O'),
        ('DMSO', 'CS(C)=O'),
        ('DCM', 'ClCCl'),
        ('TFA', 'OC(=O)C(F)(F)F'),
        ('DIPEA', 'CCN(C(C)C)C(C)C'),
        ('DMAP', 'CN(C)C1=CC=NC=C1'),
        ('NBS', 'BrN1C(=O)CCC1=O'),
        ('mCPBA', 'OOC(=O)C1=CC(Cl)=CC=C1'),
        ('DDQ', 'N#CC1=C(C#N)C(=O)C(Cl)=C(Cl)C1=O'),
        ('DCC', 'C1CCCCC1N=C=NC1CCCCC1'),
        ('TEMPO', 'CC1(C)CCCC(C)(C)N1[O]'),
        ('NMO', 'C[N+]1([O-])CCOCC1'),
        ('LAH', '[Li+].[AlH4-]'),
        ('TBAF', 'C(CCC)[N+](CCCC)(CCCC)CCCC.[F-]'),
        ('TPAP', 'C(CC)[N+](CCC)(CCC)CCC.[Ru]([O-])(=O)(=O)=O'),
        ('NO', '[N]=O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      // Beside a bond, CO is a carbonyl and NO a nitroso group.
      expect(findAbbreviation('CO', bonds: 2)!.bonds, 2);
      expect(findAbbreviation('NO', bonds: 1)!.bonds, 1);
      expect(tableSpellingIgnoringCase('thf'), 'THF');
      expect(tableSpellingIgnoringCase('mcpba'), 'mCPBA');
    });

    test('refuse links through a metal, and ligands for a dative bond', () {
      for (final label in ['Fe(CO)5', 'Ni(CO)4', 'Co2(CO)8', 'Pd(PPh3)4']) {
        expect(findAbbreviation(label, bonds: 0), isNull, reason: label);
      }
    });

    test('read groups and pairs of atoms written with counts', () {
      for (final (label, smiles) in [
        ('C2H5OH', 'C(C)O'),
        ('C6H5OH', 'C1(=CC=CC=C1)O'),
        ('C6H5CH3', 'C1(=CC=CC=C1)C'),
        ('C6H5NH2', 'C1(=CC=CC=C1)N'),
        ('C2H5Br', 'C(C)Br'),
        ('C4H9Li', 'C(CCC)[Li]'),
        ('C6H5MgBr', 'C1(=CC=CC=C1)[Mg]Br'),
        ('C6H5C6H5', 'C1(=CC=CC=C1)C1=CC=CC=C1'),
        ('C2H5OC2H5', 'C(C)OCC'),
        ('N(C2H5)3', 'N(CC)(CC)CC'),
        ('P(C6H5)3', 'P(C1=CC=CC=C1)(C1=CC=CC=C1)C1=CC=CC=C1'),
        ('CH3COOC2H5', 'CC(=O)OCC'),
        ('C6H11OH', 'C1(CCCCC1)O'),
        ('C2H3Cl', 'C(=C)Cl'),
        ('C6H5NO2', 'C1(=CC=CC=C1)[N+](=O)[O-]'),
        ('N2H4', 'NN'),
        ('N2H2', 'N=N'),
        ('Si2H6', '[SiH3][SiH3]'),
        ('C2H6', 'CC'),
        ('C2H4', 'C=C'),
        ('C2H2', 'C#C'),
        ('C2D6', 'C([2H])([2H])([2H])C([2H])([2H])[2H]'),
        ('C2Cl6', 'C(Cl)(Cl)(Cl)C(Cl)(Cl)Cl'),
        ('C2F4', 'C(F)(F)=C(F)F'),
        ('B2Cl4', 'B(Cl)(Cl)B(Cl)Cl'),
        ('P2Cl4', 'P(Cl)(Cl)P(Cl)Cl'),
        ('S2Cl2', 'S(Cl)SCl'),
        ('O2F2', 'O(F)OF'),
        ('Hg2Cl2', '[Hg](Cl)[Hg]Cl'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read halogens written before their atom', () {
      for (final (label, smiles) in [
        ('Cl2O', 'O(Cl)Cl'),
        ('F2O', 'O(F)F'),
        ('Cl2CO', 'C(Cl)(Cl)=O'),
        ('Cl3CCOOH', 'C(Cl)(Cl)(Cl)C(=O)O'),
        ('F3CSO3H', 'C(F)(F)(F)S(=O)(=O)O'),
        ('Cl2CHCOOH', 'C(Cl)(Cl)C(=O)O'),
        ('F3B', 'B(F)(F)F'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read a counted group in brackets that leads a molecule', () {
      for (final (label, smiles) in [
        ('(CH3)2CO', 'CC(C)=O'),
        ('(CH3)3N', 'CN(C)C'),
        ('(C2H5)2O', 'C(C)OCC'),
        ('(CH3)3COH', 'CC(C)(C)O'),
        ('(CH3)2CHOH', 'CC(C)O'),
        ('(CH3)3SiCl', 'C[Si](C)(C)Cl'),
        ('(MeO)2SO2', 'O(C)S(OC)(=O)=O'),
        ('(EtO)3P', 'O(CC)P(OCC)OCC'),
        ('(Me3Si)2NH', '[Si](C)(C)(C)N[Si](C)(C)C'),
        ('(Boc)2O', 'C(=O)(OC(C)(C)C)OC(=O)OC(C)(C)C'),
        ('(NH2)2CO', 'NC(N)=O'),
        ('(C6H5)3P', 'C1(=CC=CC=C1)P(C1=CC=CC=C1)C1=CC=CC=C1'),
        ('(CH3)4Si', 'C[Si](C)(C)C'),
        ('(CH3)2Zn', 'C[Zn]C'),
        ('(CH3)2CuLi', '[Li+].C[Cu-]C'),
        ('(iPr)2NEt', 'C(C)(C)N(C(C)C)CC'),
        ('(EtO)3CH', 'O(CC)C(OCC)OCC'),
        ('(AcO)2Pd', '[O-]C(=O)C.[Pd+2].[O-]C(=O)C'),
        ('(iPrO)4Ti', '[O-]C(C)C.[Ti+4].[O-]C(C)C.[O-]C(C)C.[O-]C(C)C'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('bond two of a group with nothing after them to each other', () {
      for (final (label, smiles) in [
        ('(COCl)2', 'C(=O)(Cl)C(=O)Cl'),
        ('(CH2OH)2', 'C(O)CO'),
        ('(CN)2', 'C(#N)C#N'),
        ('(SCN)2', 'S(C#N)SC#N'),
        ('(tBuO)2', 'O(C(C)(C)C)OC(C)(C)C'),
        ('(COOH)2', 'C(=O)(O)C(=O)O'),
        ('(PhS)2', 'S(C1=CC=CC=C1)SC1=CC=CC=C1'),
        ('(Me3Sn)2', '[Sn](C)(C)(C)[Sn](C)(C)C'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read the acids of anions in the table', () {
      for (final (label, smiles) in [
        ('H2C2O4', 'OC(=O)C(=O)O'),
        ('H2S2O7', 'OS(=O)(=O)OS(=O)(=O)O'),
        ('H4P2O7', 'OP(=O)(O)OP(=O)(O)O'),
        ('H2Cr2O7', 'O[Cr](=O)(=O)O[Cr](=O)(=O)O'),
        ('H2S2O8', 'OS(=O)(=O)OOS(=O)(=O)O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('give a second group to the next oxygen with room', () {
      for (final (label, smiles) in [
        ('PO4Et3', 'P(=O)(OCC)(OCC)OCC'),
        ('CO3Et2', 'C(=O)(OCC)OCC'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('read groups with counts, and oxygens that share groups', () {
      Molecule on(String label) => Molecule(
        atoms: {0: Atom(carbon), 1: Atom(carbon, alias: label)},
        bonds: {0: const Bond(0, 1)},
      );
      for (final (label, smiles) in [
        ('PO3Et2', 'CP(=O)(OCC)OCC'),
        ('OPO3Et2', 'COP(=O)(OCC)OCC'),
        ('AsO3H2', 'C[As](=O)(O)O'),
        ('C2H5', 'CCC'),
        ('H5C2', 'CCC'),
        ('OC2H5', 'COCC'),
        ('C6H5', 'CC1=CC=CC=C1'),
        ('COOC2H5', 'CC(=O)OCC'),
        ('CH2C6H5', 'CCC1=CC=CC=C1'),
      ]) {
        expect(findAbbreviation(label, bonds: 1)!.bonds, 1, reason: label);
        expect(writeSmiles(expandAbbreviations(on(label))), smiles);
      }
      // Lone, (CH₃)₂CO is acetone; between two bonds it's still a link.
      expect(findAbbreviation('(CH3)2CO', bonds: 2)!.bonds, 2);
    });

    test('read a group in brackets written towards its atom', () {
      for (final (label, smiles) in [
        ('(CH3CO)2O', 'C(C)(=O)OC(C)=O'),
        ('(CF3CO)2O', 'C(C(F)(F)F)(=O)OC(C(F)(F)F)=O'),
        ('(tBuOCO)2O', 'C(OC(C)(C)C)(=O)OC(OC(C)(C)C)=O'),
        ('(CH3SO2)2O', 'S(C)(=O)(=O)OS(C)(=O)=O'),
        ('(HOCH2CH2)3N', 'C(CO)N(CCO)CCO'),
        ('(CH3COO)2Ca', '[O-]C(C)=O.[Ca+2].[O-]C(C)=O'),
        ('(HCOO)2Mg', '[O-]C=O.[Mg+2].[O-]C=O'),
        ('(PhCOO)2', 'O(C(C1=CC=CC=C1)=O)OC(C1=CC=CC=C1)=O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      // Without brackets, two of a group are no molecule.
      for (final label in ['Me2', 'Ph2']) {
        expect(findAbbreviation(label, bonds: 0), isNull, reason: label);
      }
    });

    test('read radicals, carboxylates from their oxygens and formates', () {
      for (final (label, smiles) in [
        ('NO2', 'O=N[O]'),
        ('ClO2', 'O=Cl[O]'),
        ('I2O5', 'O=I(=O)OI(=O)=O'),
        ('NaO2CCH3', '[Na+].C([O-])(=O)C'),
        ('NaOOCCH3', '[Na+].C([O-])(=O)C'),
        ('KO2CCF3', '[K+].C([O-])(=O)C(F)(F)F'),
        ('Ca(O2CCH3)2', '[Ca+2].C([O-])(=O)C.C([O-])(=O)C'),
        ('HCOONa', 'C(=O)[O-].[Na+]'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      // Bonded, NO₂ stays the nitro group.
      expect(findAbbreviation('NO2', bonds: 1)!.bonds, 1);
    });

    test('read anions by their atoms, cages, tin on lithium, long chains', () {
      for (final (label, smiles) in [
        ('KNaC4H4O6', '[K+].[Na+].[O-]C(=O)C(O)C(O)C(=O)[O-]'),
        ('Na3C6H5O7', '[Na+].[Na+].[Na+].[O-]C(=O)CC(O)(C(=O)[O-])CC(=O)[O-]'),
        ('NaC2H3O2', '[Na+].[O-]C(=O)C'),
        ('H2C4H4O6', 'OC(=O)C(O)C(O)C(=O)O'),
        ('KHF2', '[K+].F[H-]F'),
        ('XeF2', 'F[Xe]F'),
        ('XeF4', 'F[Xe](F)(F)F'),
        ('P4', 'P12P3P1P23'),
        ('B2H6', 'B1([H])([H])[H]B([H])([H])[H]1'),
        ('Bu2SnO', 'C(CCC)[Sn](CCCC)=O'),
        ('SnO2', '[Sn](=O)=O'),
        ('Bu3SnLi', 'C(CCC)[Sn](CCCC)(CCCC)[Li]'),
        ('Bu3SnMgCl', 'C(CCC)[Sn](CCCC)(CCCC)[Mg]Cl'),
        ('C17H35COOH', 'C(CCCCCCCCCCCCCCCC)C(=O)O'),
        (
          '(C17H35COO)2Ca',
          '[O-]C(CCCCCCCCCCCCCCCCC)=O.[Ca+2].[O-]C(CCCCCCCCCCCCCCCCC)=O',
        ),
        ('C8H17OH', 'C(CCCCCCC)O'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      // Other pairs of metals, as in alloys, are no molecules.
      for (final label in ['NaHg', 'ZnCu']) {
        expect(findAbbreviation(label, bonds: 0), isNull, reason: label);
      }
    });

    test('read sulfate esters, sulfurous acid and sulfonyl chlorides', () {
      for (final (label, smiles) in [
        ('Me2SO4', 'COS(OC)(=O)=O'),
        ('(CH3)2SO4', 'COS(OC)(=O)=O'),
        ('MeSO4Na', 'COS(=O)(=O)[O-].[Na+]'),
        ('C12H25SO4Na', 'C(CCCCCCCCCCC)OS(=O)(=O)[O-].[Na+]'),
        ('NaC12H25SO4', '[Na+].C(CCCCCCCCCCC)OS([O-])(=O)=O'),
        ('Me3PO4', 'COP(OC)(OC)=O'),
        ('H2SO3', 'S(O)(O)=O'),
        ('NaHSO3', '[Na+].S([O-])(O)=O'),
        ('MeSO2Cl', 'CS(=O)(=O)Cl'),
        ('Me3SOI', 'C[S+](C)(C)=O.[I-]'),
        ('XeF6', 'F[Xe](F)(F)(F)(F)F'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
    });

    test('keep a nitrile and carbon dioxide straight', () {
      for (final label in ['CO2', 'MeCN', 'HNCO']) {
        final at = [
          for (final atom in expandAbbreviations(lone(label)).atoms.values)
            atom.position,
        ];
        expect(at, hasLength(3), reason: label);
        final cross =
            (at[1].x - at[0].x) * (at[2].y - at[0].y) -
            (at[1].y - at[0].y) * (at[2].x - at[0].x);
        expect(cross, closeTo(0, 1e-9), reason: label);
      }
    });

    test('spread five bonds or more round an atom evenly', () {
      for (final label in [
        'SF6', 'PCl5', 'IF7', 'XeF6', 'K3Fe(CN)6', 'NaPF6', 'K2PtCl6', //
      ]) {
        final atoms = expandAbbreviations(lone(label)).atoms.values.toList();
        for (final (i, a) in atoms.indexed) {
          for (final b in atoms.skip(i + 1)) {
            final dx = a.position.x - b.position.x;
            final dy = a.position.y - b.position.y;
            expect(dx * dx + dy * dy, greaterThan(1), reason: label);
          }
        }
      }
    });

    test('read groups written towards their atom', () {
      for (final (label, name, smiles) in [
        ('CH3CO', 'COCH3', 'CC(=O)C'),
        ('PhCO', 'COPh', 'CC(=O)C1=CC=CC=C1'),
        ('CH3COO', 'OCOCH3', 'COC(=O)C'),
        ('tBuOCO', 'COOtBu', 'CC(=O)OC(C)(C)C'),
        ('CH3SO2', 'SO2CH3', 'CS(=O)(=O)C'),
        ('(CH3)2CHCO', 'COCH(CH3)2', 'CC(=O)C(C)C'),
        ('Cl3CCO', 'COCCl3', 'CC(=O)C(Cl)(Cl)Cl'),
        ('H2NCO', 'CONH2', 'CC(=O)N'),
        ('CH3CONH', 'NHCOCH3', 'CNC(=O)C'),
        ('CH3CH(OH)', 'CH(OH)CH3', 'CC(O)C'),
        ('HOCH2CH2', 'CH2CH2OH', 'CCCO'),
        ('NCCH2', 'CH2CN', 'CCC#N'),
        ('(NC)2CH', 'CH(CN)2', 'CC(C#N)C#N'),
        ('(HO)2B', 'B(OH)2', 'CB(O)O'),
        ('Ph2PO', 'P(O)Ph2', 'CP(=O)(C1=CC=CC=C1)C1=CC=CC=C1'),
        ('(EtO)2P(O)CH2', 'CH2PO(OEt)2', 'CCP(=O)(OCC)OCC'),
      ]) {
        final group = findAbbreviation(label, bonds: 1)!;
        expect(group.bonds, 1, reason: label);
        expect(group.name, name, reason: label);
        expect(group.reversed, label, reason: label);
        expect(writeSmiles(expandAbbreviations(methylWith(label))), smiles,
            reason: label);
        // The name it's written with from the left reads as the same group.
        expect(writeSmiles(expandAbbreviations(methylWith(name))), smiles,
            reason: name);
      }
      // Isotopes keep their places, either way round.
      final labelled = findAbbreviation('13CH3CO', bonds: 1)!;
      expect(labelled.name, 'CO13CH3');
      expect(labelled.massNumbersIn('CO13CH3'), [(2, 4)]);
      expect(labelled.massNumbersIn('13CH3CO'), [(0, 2)]);
      expect(findAbbreviation('CH313CO', bonds: 1)!.reversedLead, 5);
      expect(findAbbreviation('CD3CO', bonds: 1)!.name, 'COCD3');
      // The letter on the atom, as the second C of CH3CO.
      expect(findAbbreviation('CH3CO', bonds: 1)!.reversedLead, 3);
      expect(findAbbreviation('PhCO', bonds: 1)!.reversedLead, 2);
      // Spellings read before stay as they were.
      for (final (label, name) in [
        ('MeO2C', 'CO2Me'),
        ('HOOC', 'COOH'),
        ('H3COC', 'COCH3'),
        ('HOH2C', 'CH2OH'),
        ('NCO', 'NCO'),
        ('OCN', 'OCN'),
      ]) {
        expect(findAbbreviation(label, bonds: 1)!.name, name, reason: label);
      }
    });

    test('read phosphorous acid, halosulfonic acids, iodanes and '
        'diazonium salts', () {
      for (final (text, smiles) in [
        ('H3PO3', 'P(=O)(O)O'),
        ('H3PO2', '[PH2](=O)O'),
        ('H3PO4', 'P(=O)(O)(O)O'),
        ('HSO3Cl', 'S(O)(=O)(=O)Cl'),
        ('ClSO3H', 'ClS(=O)(=O)O'),
        ('HSO3F', 'S(O)(=O)(=O)F'),
        ('MeSO3F', 'COS(=O)(=O)F'),
        ('MeSO3H', 'CS(=O)(=O)O'),
        ('MeSO2Cl', 'CS(=O)(=O)Cl'),
        ('PhICl2', 'C1(=CC=CC=C1)I(Cl)Cl'),
        ('PhI(OAc)2', 'C1(=CC=CC=C1)I(OC(=O)C)OC(=O)C'),
        ('PhIO', 'C1(=CC=CC=C1)I=O'),
        ('PhI', 'C1(=CC=CC=C1)I'),
        ('CH2I2', 'C(I)I'),
        ('PhN2Cl', 'C1(=CC=CC=C1)[N+]#N.[Cl-]'),
        ('PhN2BF4', 'C1(=CC=CC=C1)[N+]#N.[B-](F)(F)(F)F'),
        ('ArN2Cl', '*[N+]#N.[Cl-]'),
        ('PhN2Ph', 'C1(=CC=CC=C1)N=NC1=CC=CC=C1'),
        ('CH2N2', 'C=[N+]=[N-]'),
        ('AgNO3', '[Ag+].[N+]([O-])([O-])=O'),
      ]) {
        final molecule = findAbbreviation(text, bonds: 0)!;
        expect(molecule.bonds, 0, reason: text);
        expect(writeSmiles(molecule.atoms), smiles, reason: text);
      }
      expect(findAbbreviation('MeCl2'), isNull);
    });

    test('read esters and acids written from their far end, and diazo '
        'compounds', () {
      for (final (text, smiles) in [
        ('EtO2CCH3', 'C(=O)(OCC)C'),
        ('EtO2CCH2CO2Et', 'C(=O)(OCC)CC(=O)OCC'),
        ('HOOCCH2COOH', 'C(=O)(O)CC(=O)O'),
        ('HOOCCOOH', 'C(=O)(O)C(=O)O'),
        ('MeO2CCCCO2Me', 'C(=O)(OC)C#CC(=O)OC'),
        ('C2H5OOCCH3', 'C(=O)(OCC)C'),
        ('PhO2CCH3', 'C(=O)(OC1=CC=CC=C1)C'),
        ('NaOOCCH3', '[Na+].C([O-])(=O)C'),
        ('HCOOCH3', 'C(=O)OC'),
        ('CH3COOCH3', 'CC(=O)OC'),
        ('N2CHCO2Et', 'C(=[N+]=[N-])C(=O)OCC'),
        ('EtO2CCHN2', 'C(=O)(OCC)C=[N+]=[N-]'),
        ('TMSCHN2', '[Si](C)(C)(C)C=[N+]=[N-]'),
        ('Ph2CN2', 'C1(=CC=CC=C1)C(C1=CC=CC=C1)=[N+]=[N-]'),
        ('CH3COC(N2)CO2Et', 'CC(=O)C(=[N+]=[N-])C(=O)OCC'),
        ('MeN2Me', 'CN=NC'),
      ]) {
        final molecule = findAbbreviation(text, bonds: 0)!;
        expect(molecule.bonds, 0, reason: text);
        expect(writeSmiles(molecule.atoms), smiles, reason: text);
      }
      for (final (label, name, smiles) in [
        ('PhO2C', 'CO2Ph', 'CC(=O)OC1=CC=CC=C1'),
        ('iPrO2C', 'CO2iPr', 'CC(=O)OC(C)C'),
        ('C2H5OOC', 'COOC2H5', 'CC(=O)OCC'),
        ('N2CHCO', 'COCHN2', 'CC(=O)C=[N+]=[N-]'),
        ('CHN2', 'CHN2', 'CC=[N+]=[N-]'),
      ]) {
        final group = findAbbreviation(label, bonds: 1)!;
        expect(group.bonds, 1, reason: label);
        expect(group.name, name, reason: label);
        expect(writeSmiles(expandAbbreviations(methylWith(label))), smiles,
            reason: label);
      }
      // Two phenoxy groups on a carbon need their brackets.
      expect(findAbbreviation('(PhO)2C', bonds: 2)!.bonds, 2);
    });

    test('read nitrates, oxo metals, aluminium, two metals and names', () {
      for (final (label, smiles) in [
        ('NaNO3', '[Na+].[N+]([O-])([O-])=O'),
        ('Ca(NO3)2', '[Ca+2].[N+]([O-])([O-])=O.[N+]([O-])([O-])=O'),
        ('NaNO2', '[Na+].N(=O)[O-]'),
        ('KMnO4', '[K+].[Mn]([O-])(=O)(=O)=O'),
        ('MnO2', '[Mn](=O)=O'),
        ('OsO4', '[Os](=O)(=O)(=O)=O'),
        ('CrO3', '[Cr](=O)(=O)=O'),
        ('K2CrO4', '[K+].[K+].[Cr]([O-])([O-])(=O)=O'),
        ('AlCl3', '[Al](Cl)(Cl)Cl'),
        ('AlMe3', '[Al](C)(C)C'),
        ('iBu2AlH', 'C(C(C)C)[AlH]CC(C)C'),
        ('KAl(SO4)2', '[K+].[Al+3].S([O-])([O-])(=O)=O.S([O-])([O-])(=O)=O'),
        ('NaKCO3', '[Na+].[K+].C([O-])([O-])=O'),
        ('NaX', '[Na+].[*-]'),
        ('LDA', '[Li+].[N-](C(C)C)C(C)C'),
        ('KHMDS', '[K+].[N-]([Si](C)(C)C)[Si](C)(C)C'),
        ('DIBAL-H', 'C(C(C)C)[AlH]CC(C)C'),
      ]) {
        expect(findAbbreviation(label, bonds: 0)!.bonds, 0, reason: label);
        expect(smilesOf(label), smiles, reason: label);
      }
      expect(tableSpellingIgnoringCase('lihmds'), 'LiHMDS');
      // Read from the right, Et₂AlCl would be bonded through its Cl.
      expect(findAbbreviation('Et2AlCl', bonds: 1)!.bonds, 0);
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
      expect(findAbbreviation('NaX', bonds: 1)!.bonds, 0);
      expect(findAbbreviation('KCN', bonds: 1)!.bonds, 0);
      expect(
        writeSmiles(expandAbbreviations(between('CH(CO2Na)'))),
        'CC(C)C(=O)[O-].[Na+]',
      );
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
      for (final label in ['HH', 'DD', 'D', 'T']) {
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

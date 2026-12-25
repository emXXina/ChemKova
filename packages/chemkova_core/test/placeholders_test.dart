// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

final _carbon = ChemicalElement.parse('C');

Molecule chainWith(List<String> aliases) {
  var molecule = Molecule();
  final (withCentre, centre) = molecule.addAtom(Atom(_carbon));
  molecule = withCentre;
  for (final (i, alias) in aliases.indexed) {
    final (withAtom, id) = molecule.addAtom(
      Atom(_carbon, alias: alias, position: Point2(i + 1.0, 0)),
    );
    molecule = withAtom.addBond(Bond(centre, id)).$1;
  }
  return molecule;
}

void main() {
  group('several of a placeholder on one bond', () {
    final nitrogen = ChemicalElement.parse('N');
    final oxygen = ChemicalElement.parse('O');

    /// [element] with a bond to an atom labelled [alias] on its right.
    Molecule with_(ChemicalElement element, String alias) => Molecule(
      atoms: {
        0: Atom(element),
        1: Atom(_carbon, alias: alias, position: const Point2(1.5, 0)),
      },
      bonds: {0: const Bond(0, 1)},
    );

    test('count as a bond each for the atom they\'re drawn on', () {
      expect(placeholderCount('R_2'), 2);
      expect(placeholderCount('R^2_3'), 3);
      expect(placeholderCount('R^2'), 1);
      expect(placeholderCount('CH3'), 1);
      expect(placeholderCount(null), 1);

      final amine = with_(nitrogen, 'R_2');
      expect(severalAt(amine, 1), 2);
      expect(severalAt(amine, 0), 1);
      expect(amine.bondOrderSum(0), 2);
      expect(amine.hydrogenCount(0), 1);
      expect(with_(nitrogen, 'R').hydrogenCount(0), 2);
      expect(with_(nitrogen, 'R^2').hydrogenCount(0), 2);
      expect(with_(nitrogen, 'X_3').hydrogenCount(0), 0);
      expect(with_(oxygen, 'R_3').hasValenceProblem(0), isTrue);
      expect(with_(oxygen, 'R_2').hasValenceProblem(0), isFalse);
    });

    test('share no bond without one, or with two', () {
      final lone = Molecule(atoms: {0: Atom(_carbon, alias: 'R_2')});
      expect(severalAt(lone, 0), 1);
      final between = Molecule(
        atoms: {
          0: Atom(nitrogen, position: const Point2(-1.5, 0)),
          1: Atom(_carbon, alias: 'R_2'),
          2: Atom(nitrogen, position: const Point2(1.5, 0)),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );
      expect(severalAt(between, 1), 1);
      expect(between.hydrogenCount(0), 2);
      expect(drawOutSeveral(between), same(between));
    });

    test('are drawn out as an atom each, which exports write', () {
      final amine = with_(nitrogen, 'R^1_2');
      final drawn = drawOutSeveral(amine);
      expect(drawn.atoms, hasLength(3));
      expect(drawn.bonds, hasLength(2));
      expect([
        for (final id in [1, 2]) drawn.atoms[id]!.alias,
      ], ['R^1', 'R^1']);
      expect(drawn.hydrogenCount(0), 1);
      for (final id in [1, 2]) {
        final at = drawn.atoms[id]!.position;
        expect(at.x, closeTo(0.75, 1e-9));
        expect(at.y.abs(), closeTo(1.299, 1e-3));
      }
      expect(drawOutSeveral(amine, except: {1}), same(amine));
      expect(drawOutSeveral(with_(nitrogen, 'R^1')).atoms, hasLength(2));

      expect(writeSmiles(expandAbbreviations(amine)), writeSmiles(drawn));
      expect(writeSmiles(drawn), contains('[*:1]'));
      expect(
        '[*:1]'.allMatches(writeSmiles(expandAbbreviations(amine))),
        hasLength(2),
      );
      final formula = molecularFormula(amine, amine.atoms.keys);
      final drawnFormula = molecularFormula(drawn, drawn.atoms.keys);
      expect(formula.toString(), drawnFormula.toString());
      expect(formula.otherLabels, drawnFormula.otherLabels);
    });

    test('past the most an atom takes count once, and a charge stays on '
        'the first', () {
      expect(severalAt(with_(nitrogen, 'R_$mostSeveral'), 1), mostSeveral);
      final many = with_(nitrogen, 'R_9999');
      expect(severalAt(many, 1), 1);
      expect(many.hydrogenCount(0), 2);
      expect(drawOutSeveral(many), same(many));

      final charged = Molecule(
        atoms: {
          0: Atom(nitrogen),
          1: Atom(
            _carbon,
            alias: 'R_2',
            charge: -1,
            position: const Point2(1.5, 0),
          ),
        },
        bonds: {0: const Bond(0, 1)},
      );
      expect(
        drawOutSeveral(charged).atoms.values.map((atom) => atom.charge),
        [0, -1, 0],
      );
    });

    test('keep a wedge\'s narrow end where it was', () {
      final wedged = Molecule(
        atoms: with_(_carbon, 'X_3').atoms,
        bonds: {0: const Bond(1, 0, stereo: BondStereo.wedge)},
      );
      final bonds = drawOutSeveral(wedged).bonds.values;
      expect(bonds, hasLength(3));
      expect(bonds.map((bond) => bond.end), everyElement(0));
      expect(bonds.map((bond) => bond.stereo), everyElement(BondStereo.wedge));
    });
  });

  group('findPlaceholder', () {
    test('reads R groups with numbers and primes', () {
      expect(findPlaceholder('R')?.kind, PlaceholderKind.rGroup);
      expect(findPlaceholder('R^1')?.number, 1);
      expect(findPlaceholder('R^1')?.label, 'R^1');
      expect(findPlaceholder('R^{1}')?.label, 'R^1');
      expect(findPlaceholder('R^12')?.number, 12);
      expect(findPlaceholder('R^{12}')?.label, 'R^12');
      expect(findPlaceholder("R''")?.primes, 2);
      expect(findPlaceholder('R′')?.label, "R'");
      expect(findPlaceholder('R″')?.label, "R''");
    });

    test('reads X and Ar', () {
      expect(findPlaceholder('X')?.kind, PlaceholderKind.halogen);
      expect(findPlaceholder('Ar')?.kind, PlaceholderKind.aryl);
    });

    test('reads a metal in brackets with its oxidation state', () {
      final palladium = findPlaceholder('[Pd^{II}]')!;
      expect(palladium.kind, PlaceholderKind.metal);
      expect(palladium.symbol, 'Pd');
      expect(palladium.oxidationState, 'II');
      expect(findPlaceholder('[Pd^{0}]')?.label, '[Pd^0]');
      expect(findPlaceholder('[Fe^{III}]')?.label, '[Fe^{III}]');
      expect(findPlaceholder('[Cu]')?.oxidationState, isNull);
      expect(findPlaceholder('[M^I]')?.symbol, 'M');
      for (final label in ['[O]', '[Pd^II]', '[Pd^{9}]', '[Pd', 'Pd]', '[Q]']) {
        expect(findPlaceholder(label), isNull, reason: label);
      }
      expect(writeSmiles(chainWith(['[Pd^0]'])), 'C[Pd]');
      expect(writeSmiles(chainWith(['[M^I]'])), 'C*');
    });

    test('reads a metal after its ligands, or with its oxidation state', () {
      for (final (typed, label, ligands, state, raised, parentheses) in [
        ('L_nPd^{(0)}', 'L_nPd^{(0)}', 'n', '0', true, true),
        ('L_{(n-1)}Pd^{(II)}', 'L_{(n-1)}Pd^{(II)}', '(n-1)', 'II', true, true),
        ('L_{n-1}Pd(II)', 'L_{n-1}Pd(II)', 'n-1', 'II', false, true),
        ('LnPd(0)', 'L_nPd(0)', 'n', '0', false, true),
        ('L2Pd', 'L_2Pd', '2', null, true, false),
        ('LPd^{II}', 'LPd^{II}', '', 'II', true, false),
        ('Pd(0)', 'Pd(0)', null, '0', false, true),
        ('Pd^0', 'Pd^0', null, '0', true, false),
        ('[L_2Ni^{0}]', '[L_2Ni^0]', '2', '0', true, false),
      ]) {
        final metal = findPlaceholder(typed);
        expect(metal?.kind, PlaceholderKind.metal, reason: typed);
        expect(metal!.label, label, reason: typed);
        expect(metal.ligands, ligands, reason: typed);
        expect(metal.oxidationState, state, reason: typed);
        expect(metal.stateRaised, raised, reason: typed);
        expect(metal.stateInParentheses, parentheses, reason: typed);
        expect(findPlaceholder(metal.label)?.label, label, reason: typed);
      }
      // Without ligands, brackets or a state it's the element, and L before
      // a small letter is part of a symbol, as in La.
      for (final label in ['Pd', 'LnO', 'L_nSi(IV)', 'La', 'LaPd', 'Pd(9)']) {
        expect(findPlaceholder(label), isNull, reason: label);
      }
      expect(findPlaceholder('La(III)')?.symbol, 'La');
      expect(writeSmiles(chainWith(['L_nPd^{(0)}'])), 'C[Pd]');
    });

    test('exports a metal as its element, leaving only its ligands open', () {
      final molecule = chainWith(['L_{n-1}Pd^{(II)}']);
      final file = writeMolfile(molecule);
      expect(file, contains(' Pd  0'));
      expect(file, contains('A    2\nL_{n-1}Pd^{(II)}\n'));
      final read = readMolfile(file).atoms[1]!;
      expect(read.alias, 'L_{n-1}Pd^{(II)}');
      expect(read.element.symbol, 'C');

      final formula = molecularFormula(molecule, molecule.atoms.keys);
      expect(formula.toString(), 'CH3PdL_{n-1}');
      expect(formula.otherLabels, ['L_{n-1}']);
      final bare = chainWith(['Pd(0)']);
      final withoutLigands = molecularFormula(bare, bare.atoms.keys);
      expect(withoutLigands.otherLabels, isEmpty);
      expect(withoutLigands.molarMass, isNotNull);

      final charged = Molecule(
        atoms: {
          0: Atom(ChemicalElement.parse('C'), alias: '[Pd^{II}]', charge: 1),
        },
      );
      expect(writeSmiles(charged), '[Pd+]');
    });

    test('reads L as a ligand', () {
      expect(findPlaceholder('L')?.kind, PlaceholderKind.ligand);
      expect(findPlaceholders('L_2')?.count, 2);
      expect(writeSmiles(chainWith(['L'])), 'C*');
    });

    test('leaves out other labels', () {
      for (final label in [
        ...['R0', 'R01', 'Rb', 'RX', 'r', 'OR', 'XH', null],
        // Digits on the line after R are a count, as after any label.
        ...['R1', 'R12', 'R^0', 'R^01', 'R^123', 'R^{123}', "R'^1"],
      ]) {
        expect(findPlaceholder(label), isNull, reason: label);
      }
    });

    test('reads several of a placeholder with how many', () {
      expect(findPlaceholders('R^1')?.count, 1);
      final two = findPlaceholders('R_2')!;
      expect((two.placeholder.label, two.count), ('R', 2));
      final raised = findPlaceholders('R^2_2')!;
      expect((raised.placeholder.label, raised.count), ('R^2', 2));
      expect(findPlaceholders("R'_3")?.placeholder.label, "R'");
      expect(findPlaceholders('X_12')?.count, 12);
      for (final label in ['R_1', 'R_0', 'R_02', 'NR_2', 'R_', 'CH_3']) {
        expect(findPlaceholders(label), isNull, reason: label);
      }
      expect(
        placeholderOf(Atom(_carbon, alias: 'R^2_2'))?.label,
        'R^2',
      );
    });

    test('reads free text ChemKova doesn\'t know as a placeholder', () {
      final pol = findAliasPlaceholders('Pol')!;
      expect(pol.placeholder.kind, PlaceholderKind.unknown);
      expect(pol.placeholder.label, 'Pol');
      expect(pol.count, 1);
      expect(
        findAliasPlaceholders('R^1')?.placeholder.kind,
        PlaceholderKind.rGroup,
      );
      expect(findAliasPlaceholders('OMe'), isNull);
      expect(findAliasPlaceholders('Pol', charge: 1)?.placeholder.label, 'Pol');
      expect(findAliasPlaceholders(attachmentPointAlias), isNull);
      expect(findAliasPlaceholders(null), isNull);
      expect(placeholderOf(Atom(_carbon, alias: 'Pol'))?.label, 'Pol');
      expect(placeholderNamed('Pol').kind, PlaceholderKind.unknown);
      expect(placeholderNamed('R^1').number, 1);
    });

    test('leaves labels a drawing defines its own way to their warning', () {
      useDrawingGroups([
        (label: 'Qet', backwards: null, drawing: chainWith(['*'])),
      ]);
      addTearDown(() => useDrawingGroups(const []));
      expect(findAliasPlaceholders('Qet'), isNull);
      expect(findAliasPlaceholders('Qet', charge: 1), isNotNull);
    });

    test('translates the spelling molfiles use, where R1 is R¹', () {
      expect(fromMolfileSpelling('R1'), 'R^1');
      expect(fromMolfileSpelling('R12'), 'R^12');
      expect(fromMolfileSpelling('R2_2'), 'R^2_2');
      for (final alias in ['R', 'R_2', "R'", 'X', 'Pol', 'R0', 'Rb']) {
        expect(fromMolfileSpelling(alias), alias, reason: alias);
      }
      expect(toMolfileSpelling('R^1'), 'R1');
      expect(toMolfileSpelling('R^12'), 'R12');
      expect(toMolfileSpelling('R^{12}'), 'R12');
      expect(toMolfileSpelling('R^2_2'), 'R2_2');
      for (final alias in ['R', 'R_2', "R'", 'X', 'Pol']) {
        expect(toMolfileSpelling(alias), alias, reason: alias);
      }
    });
  });

  group('rGroupNumbers', () {
    test('keeps numbers and gives R and primes the free ones', () {
      final molecule = chainWith(["R''", 'R^1', 'R', 'R^3', 'X', 'R']);
      expect(rGroupNumbers(molecule), {2: 1, 1: 4, 3: 2, 4: 3, 6: 2});
    });

    test('numbers several of an R group as the R group', () {
      final molecule = chainWith(['R^2_2', 'R_2', 'R^2']);
      expect(rGroupNumbers(molecule), {1: 2, 2: 1, 3: 2});
    });
  });

  group('SMILES', () {
    test('writes R groups as numbered and X and Ar as any atom', () {
      expect(writeSmiles(chainWith(['R', 'X'])), 'C([*:1])*');
      expect(writeSmiles(chainWith(['Ar'])), 'C*');
      expect(writeSmiles(chainWith(['R^2'])), 'C[*:2]');
      expect(writeSmiles(chainWith(['Pol'])), 'C*');
    });

    test('keeps a charge on a placeholder', () {
      final molecule = chainWith(['R^1']);
      final charged = molecule.replaceAtom(
        1,
        Atom(_carbon, alias: 'R^1', charge: -1),
      );
      expect(writeSmiles(charged), 'C[*-:1]');
    });

    test('tells different R groups apart at a stereocentre', () {
      Molecule centre(String first, String second) => Molecule(
        atoms: {
          0: Atom(_carbon),
          1: Atom(_carbon, alias: first, position: const Point2(-1.3, -0.75)),
          2: Atom(_carbon, alias: second, position: const Point2(1.3, -0.75)),
          3: Atom(ChemicalElement.parse('F'), position: const Point2(0, 1.5)),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.wedge),
          1: const Bond(0, 2),
          2: const Bond(0, 3),
        },
      );
      expect(writeSmiles(centre('R^1', 'R^2')), contains('@'));
      expect(writeSmiles(centre('R', 'R')), isNot(contains('@')));
      expect(writeSmiles(centre('Pol', 'Sub')), contains('@'));
      expect(writeSmiles(centre('Pol', 'Pol')), isNot(contains('@')));
    });
  });

  group('molfile', () {
    test('writes R#, RGP, X and Ar and reads them back', () {
      final molecule = chainWith(['R', 'R^2', 'X', 'Ar', "R'"]);
      final text = writeMolfile(molecule);
      expect(text, contains(' R#  0'));
      expect(text, contains(' X   0'));
      expect(text, contains(' *   0'));
      expect(text, contains('M  RGP  3   2   1   3   2   6   3'));
      expect(text, contains('A    2\nR\n'));
      expect(text, contains("A    6\nR'\n"));
      expect(text, isNot(contains('A    3\n')));
      expect(text, isNot(contains('A    4\n')));
      expect(text, contains('A    5\nAr\n'));
      final read = readMolfile(text);
      expect(
        [for (final atom in read.atoms.values) atom.alias],
        [null, 'R', 'R^2', 'X', 'Ar', "R'"],
      );
    });

    test('reads the R1 of other programs\' aliases as R¹', () {
      final text = writeMolfile(
        chainWith(['Pol']),
      ).replaceFirst('A    2\nPol\n', 'A    2\nR1\n');
      expect(readMolfile(text).atoms[1]!.alias, 'R^1');
    });

    test('writes free text ChemKova doesn\'t know as * with its label', () {
      final text = writeMolfile(chainWith(['Pol']));
      expect(text, contains(' *   0'));
      expect(text, contains('A    2\nPol\n'));
      expect(readMolfile(text).atoms[1]!.alias, 'Pol');
    });

    test('writes two R groups as their R group with the label', () {
      final text = writeMolfile(chainWith(['R^2_2', 'R^2']));
      expect(text, contains('M  RGP  2   2   2   3   2'));
      expect(text, contains('A    2\nR2_2\n'));
      expect(text, isNot(contains('A    3\n')));
      expect(readMolfile(text).atoms[1]!.alias, 'R^2_2');
      expect(readMolfile(text).atoms[2]!.alias, 'R^2');
    });

    test('reads an R# without RGP as R', () {
      final text = writeMolfile(
        chainWith(['R^1']),
      ).replaceFirst(RegExp(r'M  RGP.*\n'), '');
      expect(readMolfile(text).atoms[1]!.alias, 'R');
    });

    test('a charge line after RGP keeps the charges', () {
      final molecule = chainWith([
        'R^1',
      ]).replaceAtom(0, Atom(_carbon, charge: 1));
      expect(readMolfile(writeMolfile(molecule)).atoms[0]!.charge, 1);
    });
  });

  group('attachment points', () {
    test('are * in SMILES and molfiles, and read back', () {
      final molecule = chainWith([attachmentPointAlias]);
      expect(writeSmiles(molecule), 'C*');
      final text = writeMolfile(molecule);
      expect(text, contains(' *   0'));
      expect(text, isNot(contains('A    2')));
      expect(isAttachmentPoint(readMolfile(text).atoms[1]!), isTrue);
    });
  });

  group('RGfile', () {
    Molecule fragment(List<String> symbols) {
      var molecule = Molecule();
      final (withPoint, point) = molecule.addAtom(
        Atom(_carbon, alias: attachmentPointAlias),
      );
      molecule = withPoint;
      var previous = point;
      for (final (i, symbol) in symbols.indexed) {
        final (withAtom, id) = molecule.addAtom(
          Atom(ChemicalElement.parse(symbol), position: Point2(i + 1.0, 0)),
        );
        molecule = withAtom.addBond(Bond(previous, id)).$1;
        previous = id;
      }
      return molecule;
    }

    test('writes the root and a block of members for each definition', () {
      final text = writeRGroupFile(chainWith(['R^1', 'X']), {
        'R^1': [
          fragment(['C']),
          fragment(['C', 'C']),
        ],
        'X': [
          fragment(['Cl']),
        ],
      });
      final lines = text.split('\n');
      expect(lines.take(4), [r'$MDL  REV  1', r'$MOL', r'$HDR', '']);
      expect(text, contains('M  RGP  2   2   1   3   2'));
      expect(text, contains('A    3\nX\n'));
      expect(RegExp(r'\$RGP\n   1\n').hasMatch(text), isTrue);
      expect(RegExp(r'\$RGP\n   2\n').hasMatch(text), isTrue);
      expect(RegExp(r'\$CTAB').allMatches(text).length, 4);
      expect(RegExp('M  APO  1   1   1').allMatches(text).length, 3);
      expect(text.trimRight(), endsWith(r'$END MOL'));
    });

    test('marks two attachment points and the order of a linker', () {
      final linker = Molecule(
        atoms: {
          0: Atom(_carbon, alias: attachmentPointAlias),
          1: Atom(_carbon, position: const Point2(1.3, 0.75)),
          2: Atom(ChemicalElement.parse('O'), position: const Point2(2.6, 0)),
          3: Atom(
            _carbon,
            alias: attachmentPointAlias,
            position: const Point2(3.9, 0.75),
          ),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2), 2: const Bond(2, 3)},
      );
      final root = Molecule(
        atoms: {
          0: Atom(_carbon, position: const Point2(3, 0)),
          1: Atom(_carbon, alias: 'R', position: const Point2(1.5, 0)),
          2: Atom(ChemicalElement.parse('N')),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );
      final text = writeRGroupFile(root, {
        'R': [linker],
      });
      expect(text, contains('M  APO  2   1   1   2   2'));
      expect(text, contains('M  AAL   2  2   3   1   1   2'));
      expect(writeMolfile(root), isNot(contains('AAL')));
    });

    test('an atom bonded to both attachment points is 3', () {
      final methylene = Molecule(
        atoms: {
          0: Atom(_carbon, alias: attachmentPointAlias),
          1: Atom(_carbon, position: const Point2(1.3, 0.75)),
          2: Atom(
            _carbon,
            alias: attachmentPointAlias,
            position: const Point2(2.6, 0),
          ),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );
      final text = writeRGroupFile(chainWith(['R']), {
        'R': [methylene],
      });
      expect(text, contains('M  APO  1   1   3'));
    });

    test('isn\'t read as a molfile', () {
      final text = writeRGroupFile(chainWith(['R']), {
        'R': [fragment(['C'])],
      });
      expect(() => readMolfile(text), throwsFormatException);
    });

    group('reading', () {
      test('reads the structure and each definition\'s fragments back', () {
        final text = writeRGroupFile(chainWith(['R^1', 'X']), {
          'R^1': [
            fragment(['C']),
            fragment(['C', 'O']),
          ],
          'X': [
            fragment(['Cl']),
          ],
        });

        final read = readRGroupFile(text);

        expect(
          [for (final atom in read.molecule.atoms.values) atom.alias],
          [null, 'R^1', 'X'],
        );
        expect(read.definitions.keys, unorderedEquals(['R^1', 'X']));
        final [methyl, hydroxymethyl] = read.definitions['R^1']!;
        expect(methyl.molecule.atoms, hasLength(2));
        expect(hydroxymethyl.molecule.atoms, hasLength(3));
        final chlorine = read.definitions['X']!.single;
        final point = chlorine.attachmentPoints.single;
        expect(isAttachmentPoint(chlorine.molecule.atoms[point]!), isTrue);
        final [bondId] = chlorine.molecule.bondIdsOf(point);
        final other = chlorine.molecule.bonds[bondId]!.otherAtom(point);
        expect(chlorine.molecule.atoms[other]!.element.symbol, 'Cl');
      });

      test('a linker gets its attachment points in order', () {
        final linker = Molecule(
          atoms: {
            0: Atom(_carbon, alias: attachmentPointAlias),
            1: Atom(_carbon, position: const Point2(1.3, 0.75)),
            2: Atom(ChemicalElement.parse('O'), position: const Point2(2.6, 0)),
            3: Atom(
              _carbon,
              alias: attachmentPointAlias,
              position: const Point2(3.9, 0.75),
            ),
          },
          bonds: {
            0: const Bond(0, 1),
            1: const Bond(1, 2),
            2: const Bond(2, 3),
          },
        );
        final text = writeRGroupFile(chainWith(['R']), {
          'R': [linker],
        });

        final member = readRGroupFile(text).definitions['R']!.single;

        final [first, second] = member.attachmentPoints;
        Atom neighbour(int point) => member.molecule.atoms[member
            .molecule
            .bonds[member.molecule.bondIdsOf(point).single]!
            .otherAtom(point)]!;
        expect(neighbour(first).element.symbol, 'C');
        expect(neighbour(second).element.symbol, 'O');
      });

      test('an atom marked 3 gets both attachment points', () {
        final text = writeRGroupFile(chainWith(['R']), {
          'R': [
            Molecule(
              atoms: {
                0: Atom(_carbon, alias: attachmentPointAlias),
                1: Atom(_carbon, position: const Point2(1.3, 0.75)),
                2: Atom(
                  _carbon,
                  alias: attachmentPointAlias,
                  position: const Point2(2.6, 0),
                ),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
            ),
          ],
        });

        final member = readRGroupFile(text).definitions['R']!.single;

        expect(member.attachmentPoints, hasLength(2));
        expect(member.molecule.atoms, hasLength(3));
      });

      test('reads a fragment\'s superatom back as its label', () {
        final text = writeRGroupFile(
          chainWith(['R^1']),
          {
            'R^1': [
              fragment(['C']),
              fragment(['C']),
            ],
          },
          fragmentSuperatoms: {
            'R^1': [
              [const Superatom('Me', {1})],
            ],
          },
        );
        expect(text, contains('M  SMT   1 Me'));

        final [methyl, drawn] = readRGroupFile(text).definitions['R^1']!;

        expect(methyl.molecule.atoms, hasLength(2));
        expect(
          methyl.molecule.atoms.values.where((atom) => atom.alias == 'Me'),
          hasLength(1),
        );
        expect(drawn.molecule.atoms.values.map((atom) => atom.alias), [
          null,
          attachmentPointAlias,
        ]);
      });

      test('ignores R-group logic, which changes nothing drawn', () {
        final text = writeRGroupFile(chainWith(['R^1']), {
          'R^1': [
            fragment(['C']),
          ],
        }).replaceFirst('M  END', 'M  LOG  1   1   0   0   0,1-\nM  END');
        expect(readRGroupFile(text).definitions['R^1'], hasLength(1));
      });

      test('refuses blocks out of order', () {
        final text = writeRGroupFile(chainWith(['R^1']), {
          'R^1': [
            fragment(['C']),
          ],
        }).replaceFirst(r'$END RGP', '');
        expect(() => readRGroupFile(text), throwsFormatException);
      });

      test('APO stays refused in plain molfiles', () {
        final text = writeMolfile(
          chainWith(['C']),
        ).replaceFirst('M  END', 'M  APO  1   1   1\nM  END');
        expect(() => readMolfile(text), throwsFormatException);
      });
    });

    test('refuses a fragment without an attachment point', () {
      expect(
        () => writeRGroupFile(chainWith(['R']), {
          'R': [chainWith([])],
        }),
        throwsArgumentError,
      );
    });
  });
}

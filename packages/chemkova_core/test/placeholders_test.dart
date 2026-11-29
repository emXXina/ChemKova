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
  group('findPlaceholder', () {
    test('reads R groups with numbers and primes', () {
      expect(findPlaceholder('R')?.kind, PlaceholderKind.rGroup);
      expect(findPlaceholder('R1')?.number, 1);
      expect(findPlaceholder('R12')?.number, 12);
      expect(findPlaceholder("R''")?.primes, 2);
      expect(findPlaceholder('R′')?.label, "R'");
      expect(findPlaceholder('R″')?.label, "R''");
    });

    test('reads X and Ar', () {
      expect(findPlaceholder('X')?.kind, PlaceholderKind.halogen);
      expect(findPlaceholder('Ar')?.kind, PlaceholderKind.aryl);
    });

    test('leaves out other labels', () {
      for (final label in ['R0', 'R01', 'Rb', 'RX', 'r', 'OR', 'XH', null]) {
        expect(findPlaceholder(label), isNull, reason: label);
      }
    });

    test('reads labels typed in lower case', () {
      expect(placeholderSpellingIgnoringCase('r1'), 'R1');
      expect(placeholderSpellingIgnoringCase('x'), 'X');
      expect(placeholderSpellingIgnoringCase("r'"), "R'");
      expect(placeholderSpellingIgnoringCase('ar'), 'Ar');
      expect(placeholderSpellingIgnoringCase('rb'), isNull);
    });
  });

  group('rGroupNumbers', () {
    test('keeps numbers and gives R and primes the free ones', () {
      final molecule = chainWith(["R''", 'R1', 'R', 'R3', 'X', 'R']);
      expect(rGroupNumbers(molecule), {2: 1, 1: 4, 3: 2, 4: 3, 6: 2});
    });
  });

  group('SMILES', () {
    test('writes R groups as numbered and X and Ar as any atom', () {
      expect(writeSmiles(chainWith(['R', 'X'])), 'C([*:1])*');
      expect(writeSmiles(chainWith(['Ar'])), 'C*');
      expect(writeSmiles(chainWith(['R2'])), 'C[*:2]');
    });

    test('keeps a charge on a placeholder', () {
      final molecule = chainWith(['R1']);
      final charged = molecule.replaceAtom(
        1,
        Atom(_carbon, alias: 'R1', charge: -1),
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
      expect(writeSmiles(centre('R1', 'R2')), contains('@'));
      expect(writeSmiles(centre('R', 'R')), isNot(contains('@')));
    });
  });

  group('molfile', () {
    test('writes R#, RGP, X and Ar and reads them back', () {
      final molecule = chainWith(['R', 'R2', 'X', 'Ar', "R'"]);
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
        [null, 'R', 'R2', 'X', 'Ar', "R'"],
      );
    });

    test('reads an R# without RGP as R', () {
      final text = writeMolfile(
        chainWith(['R1']),
      ).replaceFirst(RegExp(r'M  RGP.*\n'), '');
      expect(readMolfile(text).atoms[1]!.alias, 'R');
    });

    test('a charge line after RGP keeps the charges', () {
      final molecule = chainWith([
        'R1',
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
      final text = writeRGroupFile(chainWith(['R1', 'X']), {
        'R1': [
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

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/warnings.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = Atom(ChemicalElement.parse('C'));

Molecule withEnd(Atom end) =>
    Molecule(atoms: {0: carbon, 1: end}, bonds: {0: const Bond(0, 1)});

void main() {
  test('explains too many bonds', () {
    final molecule = Molecule(
      atoms: {for (var i = 0; i < 6; i++) i: carbon},
      bonds: {for (var i = 1; i < 6; i++) i: Bond(0, i)},
    );

    final warning = findWarnings(molecule).single;

    expect(warning.atomId, 0);
    expect(warning.message, 'C has 5 bonds, but can form at most 4.');
    expect(warning.unfinished, isFalse);
  });

  test('holds too many bonds a charge would allow', () {
    final nitrogen = Atom(ChemicalElement.parse('N'));
    final molecule = Molecule(
      atoms: {0: nitrogen, for (var i = 1; i < 5; i++) i: carbon},
      bonds: {for (var i = 1; i < 5; i++) i: Bond(0, i)},
    );

    final warning = findWarnings(molecule).single;

    expect(warning.message, 'N has 4 bonds, but can form at most 3.');
    expect(warning.unfinished, isTrue);
  });

  test('explains too many electron pairs', () {
    final oxygen = ChemicalElement.parse('O');
    Molecule alcohol(int pairs, {int charge = 0}) => withEnd(
      Atom(
        oxygen,
        charge: charge,
        electronPairs: [for (var i = 0; i < pairs; i++) const ElectronPair()],
      ),
    );

    expect(findWarnings(alcohol(2)), isEmpty);
    expect(
      findWarnings(alcohol(3)).single.message,
      'O has 1 bond and 3 electron pairs, but only 6 valence electrons '
          'for them.',
    );
    expect(findWarnings(alcohol(3, charge: -1)), isEmpty);
    expect(
      findWarnings(alcohol(4, charge: -1)).single.message,
      'O with a negative charge has 1 bond and 4 electron pairs, but only '
          '7 valence electrons for them.',
    );
  });

  test('names radical electrons among what uses the valence', () {
    final oxygen = ChemicalElement.parse('O');
    Molecule radical(Radical radical, {int pairs = 0}) => withEnd(
      Atom(
        oxygen,
        radical: radical,
        electronPairs: [for (var i = 0; i < pairs; i++) const ElectronPair()],
      ),
    );

    expect(findWarnings(radical(Radical.doublet, pairs: 2)), isEmpty);
    expect(
      findWarnings(radical(Radical.doublet, pairs: 3)).single.message,
      'O has 1 bond, 3 electron pairs and a radical electron, but only 6 '
          'valence electrons for them.',
    );
    expect(
      findWarnings(radical(Radical.triplet)).single.message,
      'O has 1 bond and 2 radical electrons, but can form at most 2.',
    );
  });

  test('names the charge that changes how many bonds an atom forms', () {
    Molecule charged(int charge) => Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('C'), charge: charge),
        for (var i = 1; i <= 3; i++) i: carbon,
      },
      bonds: {for (var i = 1; i <= 3; i++) i: Bond(0, i)},
    );

    expect(
      findWarnings(charged(-2)).single.message,
      'C with a charge of 2− has 3 bonds, but can form at most 2.',
    );
    expect(findWarnings(charged(-1)), isEmpty);
    expect(findWarnings(charged(1)), isEmpty);
    expect(
      findWarnings(charged(2)).single.message,
      startsWith('C with a charge of 2+ has 3 bonds'),
    );
  });

  test('explains too few bonds from fixed hydrogens', () {
    final molecule = withEnd(
      Atom(ChemicalElement.parse('C'), explicitHydrogens: 2),
    );

    expect(
      findWarnings(molecule).single.message,
      'C has 3 bonds, but normally forms 4.',
    );
  });

  test('lists every typical valence of elements with several', () {
    final molecule = withEnd(
      Atom(ChemicalElement.parse('S'), explicitHydrogens: 2),
    );

    expect(
      findWarnings(molecule).single.message,
      'S has 3 bonds, but normally forms 2, 4 or 6.',
    );
  });

  test('says "1 bond" for a single one', () {
    final molecule = Molecule(
      atoms: {0: Atom(ChemicalElement.parse('C'), explicitHydrogens: 0)},
    );
    final bonded = withEnd(
      Atom(ChemicalElement.parse('C'), explicitHydrogens: 0),
    );

    expect(
      findWarnings(molecule).single.message,
      'C has 0 bonds, but normally forms 4.',
    );
    expect(
      findWarnings(bonded).single.message,
      'C has 1 bond, but normally forms 4.',
    );
  });

  test('explains free text that is not an element', () {
    final molecule = withEnd(Atom(ChemicalElement.parse('C'), alias: 'COQ'));

    expect(
      findWarnings(molecule).single.message,
      '"COQ" isn\'t an element or a group ChemKova knows, so SMILES and '
      'molfile exports write it as any atom, *. To make it one, draw it out, '
      'select it and choose Save as Group…, or say what it stands for with '
      'Add Definition in its popup.',
    );
  });

  test('free text a legend defines has none, whatever its bonds', () {
    final molecule = withEnd(Atom(ChemicalElement.parse('C'), alias: 'COQ'));
    expect(findWarnings(molecule, defined: {'COQ'}), isEmpty);
  });

  test('finds nothing wrong with a known group on one bond', () {
    final carbon = ChemicalElement.parse('C');
    expect(findWarnings(withEnd(Atom(carbon, alias: 'OMe'))), isEmpty);
    expect(
      findWarnings(withEnd(Atom(carbon, alias: 'CO2', charge: -1))),
      isEmpty,
    );
  });

  test('explains a known group with too many bonds', () {
    final carbon = ChemicalElement.parse('C');
    final molecule = Molecule(
      atoms: {
        0: Atom(carbon, alias: 'OMe'),
        1: Atom(carbon, position: const Point2(1.5, 0)),
      },
      bonds: {0: const Bond(0, 1, order: BondOrder.double)},
    );

    expect(
      findWarnings(molecule).single.message,
      'OMe has 2 bonds, but can form only 1 bond.',
    );
  });

  test('finds nothing wrong with a formula or a link in a chain', () {
    expect(
      findWarnings(withEnd(Atom(carbon.element, alias: 'CH2OH'))),
      isEmpty,
    );
    final link = Molecule(
      atoms: {
        0: carbon,
        1: Atom(carbon.element, position: const Point2(1.5, 0), alias: 'CO2'),
        2: Atom(carbon.element, position: const Point2(3, 0)),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
    );
    expect(findWarnings(link), isEmpty);
  });

  test('explains a link in a chain with a bond missing', () {
    expect(
      findWarnings(withEnd(Atom(carbon.element, alias: 'CO2'))).single.message,
      'CO2 has 1 bond, but forms 2 bonds, so SMILES and molfile exports fill '
      'the missing bond with a hydrogen.',
    );
  });

  test('finds nothing wrong with a molecule of its own without bonds', () {
    for (final label in ['H2', 'O2', 'CO2', 'H2SO4', 'MeOH', 'Et2O']) {
      final lone = Molecule(atoms: {0: Atom(carbon.element, alias: label)});
      expect(findWarnings(lone), isEmpty, reason: label);
    }
  });

  test('explains a molecule of its own with a bond', () {
    expect(
      findWarnings(withEnd(Atom(carbon.element, alias: 'O2'))).single.message,
      'O2 has 1 bond, but is a molecule of its own, which forms none.',
    );
  });

  test('explains a link in a chain with a double bond', () {
    final molecule = Molecule(
      atoms: {
        0: carbon,
        1: Atom(carbon.element, position: const Point2(1.5, 0), alias: 'CO2'),
      },
      bonds: {0: const Bond(0, 1, order: BondOrder.double)},
    );
    expect(
      findWarnings(molecule).single.message,
      'CO2 can only form single bonds.',
    );
  });

  test('a charged formula is read with its charge, as OMe+ as oxonium', () {
    final carbon = ChemicalElement.parse('C');
    expect(
      findWarnings(withEnd(Atom(carbon, alias: 'OMe', charge: 1)))
          .single
          .message,
      startsWith('OMe+ has 1 bond, but forms 2 bonds'),
    );
  });

  test('marks the warnings about exports differing from the drawing', () {
    final element = carbon.element;
    bool aboutExports(Molecule molecule) =>
        findWarnings(molecule).single.aboutExports;

    expect(aboutExports(withEnd(Atom(element, alias: 'COQ'))), isTrue);
    expect(aboutExports(withEnd(Atom(element, alias: 'CO2'))), isTrue);
    expect(aboutExports(withEnd(Atom(element, explicitHydrogens: 2))), isFalse);
    final overloaded = Molecule(
      atoms: {
        0: Atom(element, alias: 'OMe'),
        1: Atom(element, position: const Point2(1.5, 0)),
      },
      bonds: {0: const Bond(0, 1, order: BondOrder.double)},
    );
    expect(aboutExports(overloaded), isFalse);
  });

  test('marks the warnings drawing on could settle', () {
    final element = carbon.element;
    bool unfinished(Molecule molecule) =>
        findWarnings(molecule).single.unfinished;

    expect(unfinished(withEnd(Atom(element, explicitHydrogens: 2))), isTrue);
    expect(unfinished(withEnd(Atom(element, alias: 'CO2'))), isTrue);
    // Free text needs a definition, not another bond.
    expect(unfinished(withEnd(Atom(element, alias: 'COQ'))), isFalse);
    final overloaded = Molecule(
      atoms: {
        0: carbon,
        1: Atom(ChemicalElement.parse('H'), position: const Point2(1.5, 0)),
        2: Atom(element, position: const Point2(3, 0)),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
    );
    expect(unfinished(overloaded), isFalse);
  });

  test('finds nothing wrong with ordinary atoms', () {
    expect(findWarnings(withEnd(carbon)), isEmpty);
  });

  group('wedges and hashes left out of SMILES', () {
    Atom at(String symbol, double x, double y) =>
        Atom(ChemicalElement.parse(symbol), position: Point2(x, y));

    /// A carbon with F above, Cl and Br below, and [stereo] towards F.
    Molecule centre(BondStereo stereo, {String top = 'F'}) => Molecule(
      atoms: {
        0: at('C', 0, 0),
        1: at(top, 0, 1.5),
        2: at('Cl', -1.3, -0.75),
        3: at('Br', 1.3, -0.75),
      },
      bonds: {
        0: Bond(0, 1, stereo: stereo),
        1: const Bond(0, 2),
        2: const Bond(0, 3),
      },
    );

    test('says nothing about a real stereocentre', () {
      expect(findWarnings(centre(BondStereo.wedge)), isEmpty);
    });

    test('explains identical neighbours and points at the wedge', () {
      final molecule = centre(BondStereo.hash, top: 'Cl');

      final warning = findWarnings(molecule).single;

      expect(warning.atomId, 0);
      expect(warning.bondIds, [0]);
      // About the drawing, though SMILES loses the hash too.
      expect(warning.aboutExports, isFalse);
      expect(warning.lostInExports, isTrue);
      expect(warning.unfinished, isTrue);
      expect(
        warning.message,
        'The hash at C doesn\'t mark a stereocentre: two of its neighbouring '
        'groups are the same. SMILES leaves it out.',
      );
    });

    test('a wedge at an atom still short of bonds can wait', () {
      final molecule = Molecule(
        atoms: {0: carbon, 1: at('C', 1.5, 0)},
        bonds: {0: const Bond(0, 1, stereo: BondStereo.wedge)},
      );

      final warning = findWarnings(molecule).single;

      expect(warning.unfinished, isTrue);
      expect(warning.aboutExports, isFalse);
      expect(warning.lostInExports, isTrue);
      expect(
        warning.message,
        'The wedge at C doesn\'t mark a stereocentre: C has only 1 bond, and '
        'a stereocentre needs at least three. SMILES leaves it out.',
      );
    });

    test('suggests turning a wedge drawn from the wrong end', () {
      final molecule = centre(BondStereo.none)
          .replaceBond(0, const Bond(1, 0, stereo: BondStereo.wedge));

      final warning = findWarnings(molecule).single;

      expect(warning.atomId, 1);
      // Drawn from the wrong end rather than not finished, so it doesn't
      // wait.
      expect(warning.unfinished, isFalse);
      expect(
        warning.message,
        'The wedge at F doesn\'t mark a stereocentre: F has only 1 bond, and '
        'a stereocentre needs at least three. SMILES leaves it out. The '
        'narrow end marks the stereocentre; click the wedge to turn it '
        'around.',
      );
    });

    test('explains marks that contradict each other', () {
      final molecule = Molecule(
        atoms: {
          0: at('C', 0, 0),
          1: at('F', 0, 1),
          2: at('Cl', 1, 0),
          3: at('Br', 0, -1),
          4: at('O', -1, 0),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.wedge),
          1: const Bond(0, 2),
          2: const Bond(0, 3, stereo: BondStereo.hash),
          3: const Bond(0, 4),
        },
      );

      final warning = findWarnings(molecule).single;

      expect(warning.bondIds, [0, 2]);
      expect(warning.unfinished, isFalse);
      expect(
        warning.message,
        startsWith('The wedges and hashes at C contradict each other, as '),
      );
      expect(warning.message, contains('IUPAC recommends against'));
      expect(warning.message, endsWith('this. SMILES leaves them out.'));
      expect(warning.link, iupacStereoDrawingLink);
    });

    /// A carbon with F above, a wedge towards it, and below two carbons
    /// labelled [left] and [right], where null leaves a drawn methyl.
    Molecule withGroups(String? left, String? right) => Molecule(
      atoms: {
        0: at('C', 0, 0),
        1: at('F', 0, 1.5),
        2: Atom(
          carbon.element,
          position: const Point2(-1.3, -0.75),
          alias: left,
        ),
        3: Atom(
          carbon.element,
          position: const Point2(1.3, -0.75),
          alias: right,
        ),
      },
      bonds: {
        0: const Bond(0, 1, stereo: BondStereo.wedge),
        1: const Bond(0, 2),
        2: const Bond(0, 3),
      },
    );

    test('compares groups by their atoms, as SMILES does', () {
      final drawnAndLabelled = findWarnings(withGroups(null, 'Me'));
      expect(drawnAndLabelled.single.message, contains('neighbouring groups'));
      expect(
        writeSmiles(expandAbbreviations(withGroups(null, 'Me'))),
        isNot(contains('@')),
      );

      expect(findWarnings(withGroups('Me', 'Et')), isEmpty);
      expect(
        writeSmiles(expandAbbreviations(withGroups('Me', 'Et'))),
        contains('@'),
      );
    });

    test('explains nitrogen inversion', () {
      final molecule = centre(BondStereo.wedge).replaceAtom(0, at('N', 0, 0));

      expect(
        findWarnings(molecule).single.message,
        contains('nitrogen turns inside out quickly'),
      );
    });

    test('reads an unwedged hash from the end with more neighbours', () {
      final molecule = centre(
        BondStereo.none,
      ).replaceBond(0, const Bond(1, 0, stereo: BondStereo.unwedgedHash));

      expect(findWarnings(molecule), isEmpty);
    });

    test('explains an unwedged hash that either end could be meant by', () {
      final molecule = Molecule(
        atoms: {
          0: at('C', 0, 0),
          1: at('C', 1.5, 0),
          2: at('F', -0.75, 1.3),
          3: at('Cl', -0.75, -1.3),
          4: at('Br', 2.25, 1.3),
          5: at('I', 2.25, -1.3),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.unwedgedHash),
          1: const Bond(0, 2),
          2: const Bond(0, 3),
          3: const Bond(1, 4),
          4: const Bond(1, 5),
        },
      );

      final warning = findWarnings(molecule).single;

      expect(warning.atomId, 0);
      expect(warning.bondIds, [0]);
      expect(warning.link, iupacStereoDrawingLink);
      expect(
        warning.message,
        startsWith(
          'The hashed bond at C doesn\'t say which end is the stereocentre: '
          'a hashed bond ',
        ),
      );
    });

    test('explains a perspective bond where a wedge would make a centre', () {
      final warning = findWarnings(centre(BondStereo.perspective)).single;

      expect(warning.atomId, 0);
      expect(warning.bondIds, [0]);
      expect(warning.aboutExports, isTrue);
      expect(
        warning.message,
        'The perspective bond at C only shows depth, so SMILES has no '
        'stereochemistry there. To show which way a bond points, use a '
        'wedge or hash.',
      );
    });

    test('explains a bold bond drawn from either end', () {
      final molecule = centre(
        BondStereo.none,
      ).replaceBond(0, const Bond(1, 0, stereo: BondStereo.bold));

      final warning = findWarnings(molecule).single;

      expect(warning.atomId, 0);
      expect(warning.message, startsWith('The bold bond at C only shows'));
    });

    test('says nothing about depth where a wedge makes no centre', () {
      expect(findWarnings(centre(BondStereo.bold, top: 'Cl')), isEmpty);
      final widening = centre(
        BondStereo.none,
      ).replaceBond(0, const Bond(1, 0, stereo: BondStereo.perspective));
      expect(findWarnings(widening), isEmpty);
    });

    test('says nothing about depth beside a wedge or in a ring', () {
      final withWedge = centre(
        BondStereo.bold,
      ).replaceBond(1, const Bond(0, 2, stereo: BondStereo.hash));
      expect(findWarnings(withWedge), isEmpty);

      final ring = Molecule(
        atoms: {
          0: at('C', 0, 0),
          1: at('C', 1.5, 0),
          2: at('C', 0.75, 1.3),
          3: at('F', -1.3, -0.75),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.bold),
          1: const Bond(1, 2),
          2: const Bond(2, 0),
          3: const Bond(0, 3),
        },
      );
      expect(findWarnings(ring), isEmpty);
    });
  });

  group('a drawing\'s own groups', () {
    final c = ChemicalElement.parse('C');
    final ethyl = Molecule(
      atoms: {
        0: Atom(c, alias: attachmentPointAlias),
        1: Atom(c, position: const Point2(1.5, 0)),
        2: Atom(c, position: const Point2(2.25, 1.299)),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
    );
    final methyl = Molecule(
      atoms: {
        0: Atom(c, alias: attachmentPointAlias),
        1: Atom(c, position: const Point2(1.5, 0)),
      },
      bonds: {0: const Bond(0, 1)},
    );

    tearDown(() {
      useDrawnGroups(const []);
      useDrawingGroups(const []);
    });

    List<String> titles(AtomWarning warning) => [
      for (final action in warning.actions) action.title,
    ];

    test('one the library doesn\'t know can be added or drawn out', () {
      useDrawingGroups([(label: 'Qet', backwards: null, drawing: ethyl)]);

      final warning = findWarnings(withEnd(Atom(c, alias: 'Qet'))).single;

      expect(warning.message, contains('another library'));
      expect(warning.aboutExports, isTrue);
      expect(titles(warning), ['Choose…']);
      expect(warning.actions.single.label, 'Qet');
    });

    test('one that means another of the user\'s reads as neither', () {
      useDrawnGroups([drawnGroup('Qet', null, methyl)]);
      useDrawingGroups([(label: 'Qet', backwards: null, drawing: ethyl)]);

      final warning = findWarnings(withEnd(Atom(c, alias: 'Qet'))).single;

      expect(warning.message, startsWith("Qet in this drawing isn't your Qet"));
      expect(titles(warning), ['Choose…']);
    });

    test('one that means a built-in group says so', () {
      useDrawingGroups([(label: 'Bn', backwards: null, drawing: ethyl)]);

      final warning = findWarnings(withEnd(Atom(c, alias: 'Bn'))).single;

      expect(warning.message, startsWith("Bn in this drawing isn't Chem"));
      expect(titles(warning), ['Choose…']);
    });
  });

  group('Export As only', () {
    test('says molfiles write bonds drawn for depth as plain bonds', () {
      final ring = Molecule(
        atoms: {for (var i = 0; i < 3; i++) i: carbon},
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.bold),
          1: const Bond(1, 2, stereo: BondStereo.unwedgedHash),
          2: const Bond(2, 0),
        },
      );
      final warning = depthBondsMadePlain(ring)!;

      expect(warning.bondIds, [0, 1]);
      expect(
        warning.message,
        'Molfiles write the bold and hashed bonds as plain bonds, as they '
        'can\'t show depth.',
      );
      expect(
        depthBondsMadePlain(
          withEnd(carbon).replaceBond(
            0,
            const Bond(0, 1, stereo: BondStereo.perspective),
          ),
        )!.message,
        'Molfiles write the perspective bond as a plain bond, as they '
        'can\'t show depth.',
      );
    });

    test('leaves out unwedged hashes that molfiles keep as hashes', () {
      final molecule = withEnd(
        carbon,
      ).replaceBond(0, const Bond(0, 1, stereo: BondStereo.unwedgedHash));

      expect(depthBondsMadePlain(molecule), isNull);
      expect(depthBondsMadePlain(withEnd(carbon)), isNull);
    });
  });
}

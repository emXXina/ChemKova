// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

Atom atom(String symbol, double x, double y) =>
    Atom(ChemicalElement.parse(symbol), position: Point2(x, y));

Molecule chiralDrawing({
  BondStereo stereo = BondStereo.wedge,
  double mirrorX = 1,
  double rotation = 0,
}) {
  Atom placed(String symbol, double x, double y) {
    final mirrored = x * mirrorX;
    return atom(
      symbol,
      mirrored * math.cos(rotation) - y * math.sin(rotation),
      mirrored * math.sin(rotation) + y * math.cos(rotation),
    );
  }

  return Molecule(
    atoms: {
      0: placed('C', 0, 0),
      1: placed('F', 0, 1),
      2: placed('Cl', -1, -0.5),
      3: placed('Br', 1, -0.5),
    },
    bonds: {
      0: Bond(0, 1, stereo: stereo),
      1: const Bond(0, 2),
      2: const Bond(0, 3),
    },
  );
}

Molecule butene({required double lastY, BondStereo stereo = BondStereo.none}) =>
    Molecule(
      atoms: {
        0: atom('C', -1, 1),
        1: atom('C', 0, 0),
        2: atom('C', 1, 0),
        3: atom('C', 2, lastY),
      },
      bonds: {
        0: const Bond(0, 1),
        1: Bond(1, 2, order: BondOrder.double, stereo: stereo),
        2: const Bond(2, 3),
      },
    );

void main() {
  group('tetrahedral centres', () {
    test('a wedge and a hash give opposite marks', () {
      final wedge = writeSmiles(chiralDrawing());
      final hash = writeSmiles(chiralDrawing(stereo: BondStereo.hash));

      expect(wedge, contains('@'));
      expect(hash, contains('@'));
      expect(wedge, isNot(hash));
    });

    test('a mirror image gives the opposite mark', () {
      expect(
        writeSmiles(chiralDrawing()),
        isNot(writeSmiles(chiralDrawing(mirrorX: -1))),
      );
    });

    test('rotating the drawing changes nothing', () {
      final original = writeSmiles(chiralDrawing());
      for (final rotation in [0.5, 1.5, 3.0, 5.0]) {
        expect(writeSmiles(chiralDrawing(rotation: rotation)), original);
      }
    });

    test('a wavy bond leaves the centre undefined', () {
      expect(
        writeSmiles(chiralDrawing(stereo: BondStereo.wavy)),
        isNot(contains('@')),
      );
    });

    test('says why marks at an atom are left out', () {
      expect(analyzeStereo(chiralDrawing()).ignoredCentres, isEmpty);
      expect(
        analyzeStereo(chiralDrawing(stereo: BondStereo.none)).ignoredCentres,
        isEmpty,
      );

      final wavyAndWedge = chiralDrawing(
        stereo: BondStereo.wavy,
      ).replaceBond(1, const Bond(0, 2, stereo: BondStereo.wedge));
      expect(analyzeStereo(wavyAndWedge).ignoredCentres, {
        0: StereoProblem.wavyBond,
      });

      final inLine = chiralDrawing()
          .replaceAtom(2, atom('Cl', 0, -1))
          .replaceAtom(3, atom('Br', 0, -2));
      expect(analyzeStereo(inLine).ignoredCentres, {0: StereoProblem.flat});
    });

    test('a plain drawing has no mark', () {
      expect(
        writeSmiles(chiralDrawing(stereo: BondStereo.none)),
        isNot(contains('@')),
      );
    });

    test('bold and perspective bonds carry no stereo', () {
      for (final stereo in [BondStereo.bold, BondStereo.perspective]) {
        final drawing = chiralDrawing(stereo: stereo);
        expect(writeSmiles(drawing), isNot(contains('@')));
        expect(analyzeStereo(drawing).ignoredCentres, isEmpty);
      }
    });

    test('a wedge only describes the atom at its narrow end', () {
      final molecule = Molecule(
        atoms: {
          0: atom('O', 0, 1),
          1: atom('C', 0, 0),
          2: atom('F', -1, -0.5),
          3: atom('Cl', 1, -0.5),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.wedge),
          1: const Bond(1, 2),
          2: const Bond(1, 3),
        },
      );
      expect(writeSmiles(molecule), isNot(contains('@')));
      expect(analyzeStereo(molecule).ignoredCentres, {
        0: StereoProblem.notTetrahedral,
      });
    });

    test('a wedge on a centre with identical neighbours is left out', () {
      final isopropanol = Molecule(
        atoms: {
          0: atom('C', 0, 0),
          1: atom('O', 0, 1),
          2: atom('C', -1, -0.5),
          3: atom('C', 1, -0.5),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.wedge),
          1: const Bond(0, 2),
          2: const Bond(0, 3),
        },
      );
      expect(writeSmiles(isopropanol), isNot(contains('@')));
      expect(analyzeStereo(isopropanol).ignoredCentres, {
        0: StereoProblem.identicalNeighbours,
      });
    });

    test('a wedge and a hash on opposite bonds are left undefined', () {
      final molecule = Molecule(
        atoms: {
          0: atom('C', 0, 0),
          1: atom('F', 0, 1),
          2: atom('Cl', 1, 0),
          3: atom('Br', 0, -1),
          4: atom('O', -1, 0),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.wedge),
          1: const Bond(0, 2),
          2: const Bond(0, 3, stereo: BondStereo.hash),
          3: const Bond(0, 4),
        },
      );
      expect(writeSmiles(molecule), isNot(contains('@')));
      expect(analyzeStereo(molecule).ignoredCentres, {
        0: StereoProblem.contradictoryMarks,
      });
    });

    test('an ordinary tertiary amine is not treated as a centre', () {
      final amine = Molecule(
        atoms: {
          0: atom('N', 0, 0),
          1: atom('C', 0, 1),
          2: atom('O', -1, -0.5),
          3: atom('F', 1, -0.5),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.wedge),
          1: const Bond(0, 2),
          2: const Bond(0, 3),
        },
      );
      expect(writeSmiles(amine), isNot(contains('@')));
      expect(analyzeStereo(amine).ignoredCentres, {
        0: StereoProblem.notTetrahedral,
      });
    });
  });

  group('double bonds', () {
    test('cis and trans give different strings', () {
      expect(writeSmiles(butene(lastY: 1)), r'C\C=C/C');
      expect(writeSmiles(butene(lastY: -1)), r'C\C=C\C');
    });

    test('a crossed double bond is left undefined', () {
      expect(
        writeSmiles(butene(lastY: -1, stereo: BondStereo.crossed)),
        'CC=CC',
      );
    });

    test('a substituent in line with the double bond is left undefined', () {
      expect(writeSmiles(butene(lastY: 0)), 'CC=CC');
    });

    test('a terminal double bond has no mark', () {
      final propene = Molecule(
        atoms: {0: atom('C', -1, 1), 1: atom('C', 0, 0), 2: atom('C', 1, 0)},
        bonds: {
          0: const Bond(0, 1),
          1: const Bond(1, 2, order: BondOrder.double),
        },
      );
      expect(writeSmiles(propene), 'CC=C');
    });

    test('identical substituents on one end are left out', () {
      final isobutene = Molecule(
        atoms: {
          0: atom('C', -1, 1),
          1: atom('C', 0, 0),
          2: atom('C', 1, 0),
          3: atom('C', 2, 1),
          4: atom('C', 2, -1),
        },
        bonds: {
          0: const Bond(0, 1),
          1: const Bond(1, 2, order: BondOrder.double),
          2: const Bond(2, 3),
          3: const Bond(2, 4),
        },
      );
      expect(writeSmiles(isobutene), isNot(matches(r'[/\\]')));
    });

    test('a double bond in a small ring has no mark', () {
      final cyclohexene = Molecule(
        atoms: {
          for (var i = 0; i < 6; i++)
            i: atom('C', math.cos(i * math.pi / 3), math.sin(i * math.pi / 3)),
        },
        bonds: {
          0: const Bond(0, 1, order: BondOrder.double),
          for (var i = 1; i < 6; i++) i: Bond(i, (i + 1) % 6),
        },
      );
      expect(writeSmiles(cyclohexene), 'C1=CCCCC1');
    });
  });
}

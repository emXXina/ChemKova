// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova/src/editor/ring_template.dart';
import 'package:chemkova/src/editor/settings.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

Molecule chain(List<Point2> positions, List<BondOrder> orders) => Molecule(
  atoms: {
    for (var i = 0; i < positions.length; i++)
      i: Atom(carbon, position: positions[i]),
  },
  bonds: {
    for (var i = 0; i < orders.length; i++) i: Bond(i, i + 1, order: orders[i]),
  },
);

double lengthOf(LineOp line) => line.from.distanceTo(line.to);

double offsetFromAxis(LineOp line) => (line.from.y + line.to.y) / 2;

void main() {
  test('raises an R group\'s number and draws primes as ′', () {
    String drawn(String label) => [
      for (final span in placeholderSpans(findPlaceholder(label)!))
        span.raised ? '^${span.text}' : span.text,
    ].join();
    expect(drawn('R^1'), 'R^1');
    expect(drawn('R^12'), 'R^12');
    expect(drawn("R''"), 'R″'.replaceAll('″', '′′'));
    expect(drawn('Ar'), 'Ar');
  });

  test('draws a bond at the ACS length and width', () {
    final drawing = renderMolecule(
      chain(
        [const Point2(0, 0), const Point2(modelBondLength, 0)],
        [BondOrder.single],
      ),
    );

    final line = drawing.cast<LineOp>().single;
    expect(lengthOf(line), closeTo(AcsStyle.bondLength, 1e-9));
    expect(line.width, AcsStyle.lineWidth);
  });

  test('centres a double bond that has no neighbours', () {
    final drawing = renderMolecule(
      chain(
        [const Point2(0, 0), const Point2(modelBondLength, 0)],
        [BondOrder.double],
      ),
    );

    final lines = drawing.cast<LineOp>();
    expect(lines.map(offsetFromAxis), [
      closeTo(-AcsStyle.bondSpacing / 2, 1e-9),
      closeTo(AcsStyle.bondSpacing / 2, 1e-9),
    ]);
  });

  test('runs a centred double bond on to meet the bonds beside it', () {
    // A carbonyl: O above C, with bonds leaving C down to either side.
    final across = modelBondLength * math.sqrt(3) / 2;
    final molecule = Molecule(
      atoms: {
        0: Atom(carbon),
        1: Atom(
          ChemicalElement.parse('O'),
          position: const Point2(0, modelBondLength),
        ),
        2: Atom(carbon, position: Point2(-across, -modelBondLength / 2)),
        3: Atom(carbon, position: Point2(across, -modelBondLength / 2)),
      },
      bonds: {
        0: const Bond(1, 0, order: BondOrder.double),
        1: const Bond(0, 2),
        2: const Bond(0, 3),
      },
    );
    final carbonAt = modelToPage(const Point2(0, 0));

    final lines = renderMolecule(molecule).whereType<LineOp>().toList();
    final [first, second, ...bonds] = lines;

    expect(bonds, hasLength(2));
    for (final line in [first, second]) {
      // The line's end lies on the centre line of the bond on its side.
      final side = (line.to.x - carbonAt.x).sign;
      final bond = bonds.firstWhere(
        (bond) => (bond.to.x - carbonAt.x).sign == side,
      );
      final along = (bond.to - bond.from).unit;
      expect((line.to - carbonAt).cross(along), closeTo(0, 1e-9));
      expect(line.to.y, greaterThan(carbonAt.y));
    }
  });

  test(
    'puts the second line of a double bond on the side of its neighbour',
    () {
      const end = Point2(modelBondLength, 0);
      final above = end + unitAt(1.0472) * modelBondLength;
      final drawing = renderMolecule(
        chain(
          [const Point2(0, 0), end, above],
          [BondOrder.double, BondOrder.single],
        ),
      );

      final lines = drawing.cast<LineOp>().toList();
      final (outer, inner) = (lines[0], lines[1]);
      expect(offsetFromAxis(outer), closeTo(0, 1e-9));
      // Page y points down, so the neighbour above sits at negative y.
      expect(offsetFromAxis(inner), closeTo(-AcsStyle.bondSpacing, 1e-9));
      expect(lengthOf(inner), lessThan(lengthOf(outer)));
    },
  );

  test(
    'ends the inner line of a double bond at the bisectors of its angles',
    () {
      // In cyclopropene's 60° corners, insets for 120° would reach the sides.
      const end = Point2(modelBondLength, 0);
      final drawing = renderMolecule(
        Molecule(
          atoms: {
            0: Atom(carbon, position: const Point2(0, 0)),
            1: Atom(carbon, position: end),
            2: Atom(carbon, position: unitAt(math.pi / 3) * modelBondLength),
          },
          bonds: {
            0: Bond(0, 1, order: BondOrder.double),
            1: Bond(1, 2),
            2: Bond(2, 0),
          },
        ),
      );

      final inner = drawing.whereType<LineOp>().elementAt(1);
      expect(offsetFromAxis(inner), closeTo(-AcsStyle.bondSpacing, 1e-9));
      expect(
        lengthOf(inner),
        closeTo(
          AcsStyle.bondLength - 2 * math.sqrt(3) * AcsStyle.bondSpacing,
          1e-9,
        ),
      );
    },
  );

  test('keeps the inner line of a double bond whole at narrow angles', () {
    const end = Point2(modelBondLength, 0);
    final drawing = renderMolecule(
      chain(
        [
          unitAt(math.pi / 6) * modelBondLength,
          const Point2(0, 0),
          end,
          end + unitAt(5 * math.pi / 6) * modelBondLength,
        ],
        [BondOrder.single, BondOrder.double, BondOrder.single],
      ),
    );

    final inner = drawing.whereType<LineOp>().elementAt(2);
    expect(inner.to.x, greaterThan(inner.from.x));
  });

  test('puts the second lines of hexafluorobenzene inside the ring', () {
    // Each double bond has as many neighbours outside the ring as inside.
    final fluorine = ChemicalElement.parse('F');
    final drawing = renderMolecule(
      Molecule(
        atoms: {
          for (var i = 0; i < 6; i++) ...{
            i: Atom(
              carbon,
              position: unitAt(i * math.pi / 3) * modelBondLength,
            ),
            i + 6: Atom(
              fluorine,
              position: unitAt(i * math.pi / 3) * (2 * modelBondLength),
            ),
          },
        },
        bonds: {
          for (var i = 0; i < 6; i++) ...{
            i: Bond(
              i,
              (i + 1) % 6,
              order: i.isEven ? BondOrder.double : BondOrder.single,
            ),
            i + 6: Bond(i, i + 6),
          },
        },
      ),
    );

    final lines = drawing.whereType<LineOp>().toList();
    Point2 middle(LineOp line) =>
        Point2((line.from.x + line.to.x) / 2, (line.from.y + line.to.y) / 2);
    final centre = Point2(
      lines.map((line) => middle(line).x).reduce((a, b) => a + b) /
          lines.length,
      lines.map((line) => middle(line).y).reduce((a, b) => a + b) /
          lines.length,
    );
    final apothem = AcsStyle.bondLength * math.sqrt(3) / 2;
    expect(
      lines.where(
        (line) =>
            middle(line).distanceTo(centre) <
            apothem - AcsStyle.bondSpacing / 2,
      ),
      hasLength(3),
    );
  });

  test('puts the second line of pyridine\'s C=N inside the ring', () {
    final nitrogen = ChemicalElement.parse('N');
    Point2 corner(int i) => unitAt(i * math.pi / 3) * modelBondLength;
    final drawing = renderMolecule(
      Molecule(
        atoms: {
          for (var i = 0; i < 6; i++)
            i: Atom(i == 0 ? nitrogen : carbon, position: corner(i)),
        },
        bonds: {
          for (var i = 0; i < 6; i++)
            i: Bond(
              i,
              (i + 1) % 6,
              order: i.isEven ? BondOrder.double : BondOrder.single,
            ),
        },
      ),
    );

    final lines = drawing.whereType<LineOp>().toList();
    Point2 middle(LineOp line) =>
        Point2((line.from.x + line.to.x) / 2, (line.from.y + line.to.y) / 2);
    final centre = modelToPage(const Point2(0, 0));
    final apothem = AcsStyle.bondLength * math.sqrt(3) / 2;
    final inner = lines
        .where(
          (line) =>
              middle(line).distanceTo(centre) <
              apothem - AcsStyle.bondSpacing / 2,
        )
        .toList();
    expect(inner, hasLength(3));
    // The C=N's inner line stops short of the N as its outer line does.
    final nitrogenAt = modelToPage(corner(0));
    final nearest = inner
        .expand((line) => [line.from, line.to])
        .map((point) => point.distanceTo(nitrogenAt))
        .reduce(math.min);
    expect(nearest, greaterThan(AcsStyle.fontSize * 0.36));
  });

  test('puts the second line on the side the bond keeps', () {
    const end = Point2(modelBondLength, 0);
    final above = end + unitAt(1.0472) * modelBondLength;
    final molecule = chain(
      [const Point2(0, 0), end, above],
      [BondOrder.double, BondOrder.single],
    );
    final switched = molecule.replaceBond(
      0,
      const Bond(
        0,
        1,
        order: BondOrder.double,
        doubleBondSide: DoubleBondSide.right,
      ),
    );

    expect(drawnDoubleBondSide(molecule, 0), DoubleBondSide.left);
    final inner = renderMolecule(switched).cast<LineOp>().elementAt(1);
    // Right of the bond pointing along x is below it, at positive page y.
    expect(offsetFromAxis(inner), closeTo(AcsStyle.bondSpacing, 1e-9));
  });

  test('offsets a double bond with neighbours on both sides', () {
    const begin = Point2(0, 0);
    const end = Point2(modelBondLength, 0);
    final drawing = renderMolecule(
      chain(
        [
          begin + unitAt(2.0944) * modelBondLength,
          begin,
          end,
          end + unitAt(-1.0472) * modelBondLength,
        ],
        [BondOrder.single, BondOrder.double, BondOrder.single],
      ),
    );

    final lines = drawing.cast<LineOp>().toList();
    expect(offsetFromAxis(lines[1]), closeTo(0, 1e-9));
    expect(offsetFromAxis(lines[2]).abs(), closeTo(AcsStyle.bondSpacing, 1e-9));
  });

  test('warns about a carbon with too many bonds', () {
    final molecule = Molecule(
      atoms: {
        for (var i = 0; i <= 5; i++)
          i: Atom(
            carbon,
            position: i == 0 ? const Point2(0, 0) : unitAt(i.toDouble()),
          ),
      },
      bonds: {for (var i = 1; i <= 5; i++) i: Bond(0, i)},
    );

    final warning = renderMolecule(molecule).whereType<ValenceWarningOp>();

    expect(warning, hasLength(1));
    expectPointNear(warning.single.frame.position, const Point2(0, 0));
    expect(warning.single.frame.label, isNull);
  });

  test('does not warn about a carbon with four bonds', () {
    final molecule = Molecule(
      atoms: {
        for (var i = 0; i <= 4; i++)
          i: Atom(
            carbon,
            position: i == 0 ? const Point2(0, 0) : unitAt(i.toDouble()),
          ),
      },
      bonds: {for (var i = 1; i <= 4; i++) i: Bond(0, i)},
    );

    expect(renderMolecule(molecule).whereType<ValenceWarningOp>(), isEmpty);
  });

  test('draws a triple bond as three parallel lines', () {
    final drawing = renderMolecule(
      chain(
        [const Point2(0, 0), const Point2(modelBondLength, 0)],
        [BondOrder.triple],
      ),
    );

    expect(drawing.cast<LineOp>().map(offsetFromAxis), [
      closeTo(0, 1e-9),
      closeTo(-AcsStyle.bondSpacing, 1e-9),
      closeTo(AcsStyle.bondSpacing, 1e-9),
    ]);
  });

  test('labels heteroatoms with their hydrogens and keeps bonds clear', () {
    final molecule = Molecule(
      atoms: {
        0: Atom(carbon),
        1: Atom(
          ChemicalElement.parse('O'),
          position: const Point2(modelBondLength, 0),
        ),
      },
      bonds: {0: const Bond(0, 1)},
    );

    final drawing = renderMolecule(molecule);

    final label = drawing.whereType<LabelOp>().single;
    expect(label.spans.map((span) => span.text), ['O', 'H']);
    final bond = drawing.whereType<LineOp>().single;
    expect(bond.to.x, lessThan(AcsStyle.bondLength - AcsStyle.marginWidth));
  });

  test('a slanted bond leaves the last letter of a symbol at its left end '
      'as it leaves a single letter', () {
    // Cl at the left end of a bond rising to the right at 30°: its l is on
    // the atom, and the bond starts as far from it as from an O there.
    final molecule = Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('Cl')),
        1: Atom(carbon, position: const Point2(1.299, 0.75)),
      },
      bonds: {0: const Bond(0, 1)},
    );

    final drawing = renderMolecule(molecule);

    final label = drawing.whereType<LabelOp>().single;
    expect(label.lead.text, 'Cl');
    expect(label.letterOnAtom, 1);
    final bond = drawing.whereType<LineOp>().single;
    final atom = modelToPage(const Point2(0, 0));
    expect(
      bond.from.distanceTo(atom),
      closeTo(
        AcsStyle.marginWidth + LabelLayout.capHeight * AcsStyle.fontSize / 2,
        1e-6,
      ),
    );
  });

  test('a bond keeps the margin from the corner of a letter with ink '
      'there, as N, and comes as close to a round O as from any side', () {
    // At 45° a bond 5.2 pt from an N's middle came within half a point of
    // its corner.
    Point2 startAt45(String element) {
      final bond = renderMolecule(
        Molecule(
          atoms: {
            0: Atom(ChemicalElement.parse(element)),
            1: Atom(carbon, position: const Point2(1.0607, 1.0607)),
          },
          bonds: {0: const Bond(0, 1)},
        ),
      ).whereType<LineOp>().single;
      return bond.from - modelToPage(const Point2(0, 0));
    }

    const clearance =
        AcsStyle.marginWidth + LabelLayout.capHeight * AcsStyle.fontSize / 2;
    final fromO = startAt45('O');
    expect(fromO.length, closeTo(clearance, 1e-6));

    final fromN = startAt45('N');
    final width = estimateSpanWidth(const LabelSpan('N'));
    final corner = Point2(
      width / 2 - 0.075 * AcsStyle.fontSize,
      -LabelLayout.capHeight * AcsStyle.fontSize / 2,
    );
    expect(fromN.distanceTo(corner), closeTo(AcsStyle.marginWidth, 1e-3));
    expect(fromN.length, greaterThan(clearance + 0.5));
  });

  test('a bond to a single letter stops the usual distance from it', () {
    final molecule = Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('O')),
        1: Atom(carbon, position: const Point2(1.299, 0.75)),
        2: Atom(carbon, position: const Point2(-1.299, 0.75)),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(0, 2)},
    );
    // Arial's O is 7.8 pt wide, so the margin from its box is further off
    // than the round letter's distance.
    double arialO(LabelSpan span) =>
        span.text == 'O' ? 7.8 : estimateSpanWidth(span);

    final lines = renderMolecule(
      molecule,
      widthOf: arialO,
    ).whereType<LineOp>();

    for (final line in lines) {
      expect(
        line.from.distanceTo(modelToPage(const Point2(0, 0))),
        closeTo(AcsStyle.fontSize * 0.36 + AcsStyle.marginWidth, 1e-9),
      );
    }
  });

  test('a level bond to a narrow single letter stops the margin from it', () {
    // I–C, the I 2.8 pt wide, so the bond stops the margin from its box,
    // nearer than the 5.2 pt a round letter takes.
    final molecule = Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('I')),
        1: Atom(carbon, position: const Point2(1.5, 0)),
      },
      bonds: {0: const Bond(0, 1)},
    );
    double narrowI(LabelSpan span) =>
        span.text == 'I' ? 2.8 : estimateSpanWidth(span);

    final line = renderMolecule(
      molecule,
      widthOf: narrowI,
    ).whereType<LineOp>().single;

    expect(
      line.from.distanceTo(modelToPage(const Point2(0, 0))),
      closeTo(1.4 + AcsStyle.marginWidth, 1e-9),
    );
  });

  group('puts hydrogens on the side away from the bonds', () {
    final oxygen = ChemicalElement.parse('O');

    List<String> spansOf(LabelOp label) =>
        label.spans.map((span) => span.text).toList();

    test('hydrogens go below an atom whose bonds rise on both sides', () {
      final nitrogen = ChemicalElement.parse('N');
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon, position: const Point2(-1.299, 0.75)),
          1: Atom(nitrogen),
          2: Atom(carbon, position: const Point2(1.299, 0.75)),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );
      final anchor = modelToPage(const Point2(0, 0));

      final labels = renderMolecule(molecule).whereType<LabelOp>().toList();

      expect(labels.map(spansOf), [
        ['N'],
        ['H'],
      ]);
      expect(labels[1].anchor.x, anchor.x);
      expect(labels[1].anchor.y, anchor.y + stackedHydrogenSpacing);
      // Turned over, they go above.
      final flipped = Molecule(
        atoms: {
          for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
            id: Atom(
              atom.element,
              position: Point2(atom.position.x, -atom.position.y),
            ),
        },
        bonds: molecule.bonds,
      );
      expect(
        renderMolecule(flipped).whereType<LabelOp>().last.anchor.y,
        anchor.y - stackedHydrogenSpacing,
      );
    });

    LabelOp oxygenLabel(Point2 carbonPosition) => renderMolecule(
      Molecule(
        atoms: {
          0: Atom(oxygen),
          1: Atom(carbon, position: carbonPosition),
        },
        bonds: {0: const Bond(0, 1)},
      ),
    ).whereType<LabelOp>().single;

    test('before the symbol for a bond on the right', () {
      final label = oxygenLabel(const Point2(modelBondLength, 0));

      expect(spansOf(label), ['H', 'O']);
      expect(label.lead.text, 'O');
    });

    test('after the symbol for a bond on the left', () {
      final label = oxygenLabel(const Point2(-modelBondLength, 0));

      expect(spansOf(label), ['O', 'H']);
      expect(label.lead.text, 'O');
    });

    test('after the symbol for a bond straight up', () {
      expect(spansOf(oxygenLabel(const Point2(0, modelBondLength))), [
        'O',
        'H',
      ]);
    });

    test('as typed for an atom without bonds', () {
      LabelOp water({required bool hydrogensFirst}) => renderMolecule(
        Molecule(atoms: {0: Atom(oxygen, hydrogensFirst: hydrogensFirst)}),
      ).whereType<LabelOp>().single;

      expect(spansOf(water(hydrogensFirst: true)), ['H', '2', 'O']);
      expect(spansOf(water(hydrogensFirst: false)), ['O', 'H', '2']);
    });

    test('before the symbol with their count for a carbon', () {
      final molecule = chain(
        [const Point2(0, 0), const Point2(modelBondLength, 0)],
        [BondOrder.single],
      );

      final label = fullLabel(molecule, 0);

      expect(spansOf(label), ['H', '3', 'C']);
      expect(label.leadIndex, 2);
    });
  });

  group('isotopes', () {
    List<String> spansOf(LabelOp label) => [
      for (final span in label.spans) span.text,
    ];

    test('draw their mass number raised before the symbol', () {
      final label = fullLabel(
        Molecule(atoms: {0: Atom(carbon, isotope: 13)}),
        0,
      );

      expect(spansOf(label), ['13', 'C', 'H', '4']);
      expect(label.spans.first.raised, isTrue);
      expect(label.leadIndex, 1);
      expect(label.lead.text, 'C');
    });

    test('keep the mass number with the symbol after the hydrogens', () {
      final molecule = chain(
        [const Point2(0, 0), const Point2(modelBondLength, 0)],
        [BondOrder.single],
      ).replaceAtom(0, Atom(carbon, isotope: 13));

      final label = fullLabel(molecule, 0);

      expect(spansOf(label), ['H', '3', '13', 'C']);
      expect(label.spans[2].raised, isTrue);
      expect(label.spans[2].stacked, isFalse);
      expect(label.leadIndex, 3);
    });

    test('draw deuterium and tritium as D and T', () {
      final hydrogen = ChemicalElement.parse('H');
      LabelOp labelOf(int isotope) =>
          fullLabel(Molecule(atoms: {0: Atom(hydrogen, isotope: isotope)}), 0);

      expect(spansOf(labelOf(2)), ['D']);
      expect(spansOf(labelOf(3)), ['T']);
    });

    test('keep the mass number of a chain carbon shown as its symbol', () {
      final molecule = chain(
        [
          const Point2(-modelBondLength, 0),
          const Point2(0, 0),
          const Point2(modelBondLength, 0),
        ],
        [BondOrder.single, BondOrder.single],
      ).replaceAtom(1, Atom(ChemicalElement.parse('N'), isotope: 15));

      final label = drawnLabel(molecule, 1);

      expect(spansOf(label), ['15', 'N']);
      expect(label.leadIndex, 1);
      expect(spansOf(stackedHydrogens(molecule, 1)!), ['H']);
    });

    test('raise the mass numbers of formulas, either way round', () {
      LabelOp labelOf(String alias, {bool bondOnRight = false}) {
        final molecule = Molecule(
          atoms: {
            0: Atom(carbon, alias: alias),
            1: Atom(
              carbon,
              position: Point2(
                bondOnRight ? modelBondLength : -modelBondLength,
                0,
              ),
            ),
          },
          bonds: {0: const Bond(0, 1)},
        );
        return fullLabel(molecule, 0);
      }

      final forwards = labelOf('13CH3');
      expect(spansOf(forwards), ['13', 'C', 'H', '3']);
      expect(forwards.spans[0].raised, isTrue);
      expect(forwards.spans[3].subscript, isTrue);
      expect(forwards.leadIndex, 1);
      final backwards = labelOf('13CH3', bondOnRight: true);
      expect(spansOf(backwards), ['H', '3', '13', 'C']);
      expect(backwards.spans[2].raised, isTrue);
      expect(backwards.spans[2].stacked, isFalse);
      expect(backwards.leadIndex, 3);
      final deuterated = labelOf('CD3', bondOnRight: true);
      expect(spansOf(deuterated), ['D', '3', 'C']);
      expect(deuterated.spans[1].subscript, isTrue);
    });
  });

  test('centres the lead span on the atom when hydrogens come first', () {
    const anchor = Point2(0, 0);
    final (topLeft, bottomRight) = estimateLabelBounds(
      const LabelOp(anchor, [LabelSpan('H'), LabelSpan('O')], leadIndex: 1),
    );

    final letter = LabelLayout.averageWidth * AcsStyle.fontSize;
    expect(topLeft.x, closeTo(-1.5 * letter, 1e-9));
    expect(bottomRight.x, closeTo(0.5 * letter, 1e-9));
  });

  test('frames the whole label of an atom with a warning', () {
    final molecule = Molecule(atoms: {0: Atom(carbon, alias: 'COQ')});

    final drawing = renderMolecule(molecule);

    final label = drawing.whereType<LabelOp>().single;
    final frame = drawing.whereType<ValenceWarningOp>().single.frame;
    expect(
      frame.label?.spans.map((span) => span.text),
      label.spans.map((span) => span.text),
    );
  });

  test('stacks the R groups\' number over their count in R^2_2', () {
    final molecule = Molecule(atoms: {0: Atom(carbon, alias: 'R^2_2')});

    final label = fullLabel(molecule, 0);

    expect(label.spans.map((span) => span.text), ['R', '2', '2']);
    expect(label.spans[1].raised, isTrue);
    expect(label.spans[2].subscript, isTrue);
    expect(label.spans[2].stacked, isTrue);
    final widths = [6.0, 4.0, 3.0];
    final lefts = spanLefts(label, widths);
    expect(lefts[2], lefts[1]);
    expect(spansRight(lefts, widths), lefts[1] + 4);
  });

  test('draws R_2 as two R groups and R^2 as R²', () {
    LabelSpan last(String alias) => fullLabel(
      Molecule(atoms: {0: Atom(carbon, alias: alias)}),
      0,
    ).spans.last;
    expect(last('R_2').subscript, isTrue);
    expect(last('R_2').stacked, isFalse);
    expect(last('R^2').raised, isTrue);
    expect(last('C_a^b').stacked, isTrue);
  });

  test('leaves room below a label only for subscripts', () {
    const anchor = Point2(0, 0);
    final (_, plainBottom) = estimateLabelBounds(
      const LabelOp(anchor, [LabelSpan('O'), LabelSpan('H')]),
    );
    final (_, subscriptBottom) = estimateLabelBounds(
      const LabelOp(anchor, [
        LabelSpan('C'),
        LabelSpan('H'),
        LabelSpan('2', subscript: true),
      ]),
    );

    expect(
      plainBottom.y,
      closeTo(LabelLayout.capHeight * AcsStyle.fontSize / 2, 1e-9),
    );
    expect(subscriptBottom.y, greaterThan(plainBottom.y));
  });

  test('draws warning highlights before bonds and labels', () {
    final molecule = Molecule(
      atoms: {
        0: Atom(carbon, alias: 'COQ'),
        1: Atom(carbon),
      },
      bonds: {0: const Bond(0, 1)},
    );

    expect(renderMolecule(molecule).first, isA<ValenceWarningOp>());
  });

  test('draws digits in free text as subscripts', () {
    final molecule = Molecule(atoms: {0: Atom(carbon, alias: 'CF3')});

    final spans = renderMolecule(molecule).whereType<LabelOp>().single.spans;

    expect(spans.map((span) => (span.text, span.subscript)), [
      ('CF', false),
      ('3', true),
    ]);
  });

  test('a symbol of two letters has its first letter on its atom, its last '
      'at the left end of its bonds, and all of it between bonds to both '
      'sides or without any', () {
    // GR-2.1.5 of IUPAC's 2008 recommendations.
    LabelOp symbol(String element, List<Point2> neighbours) => renderMolecule(
      Molecule(
        atoms: {
          0: Atom(ChemicalElement.parse(element)),
          for (final (i, at) in neighbours.indexed)
            i + 1: Atom(carbon, position: at),
        },
        bonds: {
          for (var i = 0; i < neighbours.length; i++) i: Bond(0, i + 1),
        },
      ),
    ).whereType<LabelOp>().firstWhere((label) => label.lead.text == element);
    const left = Point2(-1.5, 0);
    const right = Point2(1.5, 0);
    const up = Point2(0, 1.5);

    expect(symbol('Br', const [left]).letterOnAtom, 0);
    expect(symbol('Br', const [right]).letterOnAtom, 1);
    expect(symbol('Br', const [Point2(1.299, 0.75)]).letterOnAtom, 1);
    expect(symbol('Br', const [up]).letterOnAtom, 0);
    expect(
      symbol('Si', const [
        Point2(-1.299, 0.75),
        Point2(-1.299, -0.75),
      ]).letterOnAtom,
      0,
    );
    expect(symbol('Si', const [left, right]).letterOnAtom, isNull);
    expect(symbol('Se', const [left, right, up]).letterOnAtom, isNull);
    expect(symbol('Se', const [up, Point2(0, -1.5)]).letterOnAtom, isNull);

    // The letter is where the atom is, and the bond stops short of it as
    // of a single letter.
    for (final (to, letter) in const [(left, 'B'), (right, 'r')]) {
      final label = symbol('Br', [to]);
      final widths = [for (final span in label.spans) estimateSpanWidth(span)];
      final lefts = spanLefts(label, widths, widthOf: estimateSpanWidth);
      final width = estimateSpanWidth(LabelSpan(letter));
      final before = letter == 'B'
          ? 0.0
          : estimateSpanWidth(const LabelSpan('B'));
      expect(
        lefts[label.leadIndex] + before + width / 2,
        closeTo(label.anchor.x, 1e-9),
      );
    }
  });

  group('free text', () {
    // A carbon with free text, bonded to a carbon on its left or right.
    LabelOp labelWithBondTo(double x, String alias) => renderMolecule(
      Molecule(
        atoms: {
          0: Atom(carbon, alias: alias),
          1: Atom(carbon, position: Point2(x, 0)),
        },
        bonds: {0: const Bond(0, 1)},
      ),
    ).whereType<LabelOp>().single;

    List<(String, bool)> spansOf(LabelOp label) => [
      for (final span in label.spans) (span.text, span.subscript),
    ];

    test('starts at its atom when the bond goes to the left', () {
      final label = labelWithBondTo(-modelBondLength, 'COQ');
      expect(spansOf(label), [('C', false), ('OQ', false)]);
      expect(label.lead.text, 'C');
    });

    test('ends at its atom when the bond goes to the right', () {
      final label = labelWithBondTo(modelBondLength, 'COQ');
      expect(spansOf(label), [('CO', false), ('Q', false)]);
      expect(label.lead.text, 'Q');
    });

    test('is centred with its bond straight up or down', () {
      LabelOp withBondUp(String alias, {double up = modelBondLength}) =>
          renderMolecule(
            Molecule(
              atoms: {
                0: Atom(carbon, alias: alias),
                1: Atom(carbon, position: Point2(0, up)),
              },
              bonds: {0: const Bond(0, 1)},
            ),
          ).whereType<LabelOp>().single;
      for (final up in [modelBondLength, -modelBondLength]) {
        final rest = withBondUp('Rest', up: up);
        expect(spansOf(rest), [('Rest', false)]);
        expect(rest.lead.text, 'Rest');
      }
      // A known group keeps the atom it's bonded through on the bond.
      expect(withBondUp('OMe').lead.text, 'O');
    });

    test('a link\'s onward bond straight down is as long as one straight '
        'up, though the count at its label\'s other end drops below', () {
      // A borate, B(R)₂⁻ with two bonds, as in RO–B(R)₂–OR.
      double drawn(double y) {
        final other = modelToPage(Point2(0, y));
        final line =
            renderMolecule(
                  Molecule(
                    atoms: {
                      0: Atom(carbon, alias: 'B(R)2', charge: -1),
                      1: Atom(carbon, position: const Point2(-1.5, 0)),
                      2: Atom(carbon, position: Point2(0, y)),
                    },
                    bonds: {0: const Bond(0, 1), 1: const Bond(0, 2)},
                  ),
                )
                .whereType<LineOp>()
                .singleWhere(
                  (line) =>
                      line.to.distanceTo(other) < 1e-6 ||
                      line.from.distanceTo(other) < 1e-6,
                );
        return line.from.distanceTo(line.to);
      }

      expect(drawn(-1.5), closeTo(drawn(1.5), 1e-6));
      expect(drawn(-1.5), closeTo(AcsStyle.bondLength - 5.2, 1e-6));
    });

    test('a link in a chain is placed as a known one is', () {
      // Ethyl–Pol–methyl, zigzagging as drawn.
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon, position: const Point2(-2.598, 0)),
          1: Atom(carbon, position: const Point2(-1.299, 0.75)),
          2: Atom(carbon, alias: 'Pol'),
          3: Atom(carbon, position: const Point2(1.299, 0.75)),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2), 2: const Bond(2, 3)},
      );
      final label = renderMolecule(molecule).whereType<LabelOp>().single;
      expect(label.lead.text, 'P');
      final atom = modelToPage(const Point2(0, 0));
      final methyl = modelToPage(const Point2(1.299, 0.75));
      final onward = renderMolecule(molecule).whereType<LineOp>().singleWhere(
        (line) => line.to.distanceTo(methyl) < 1e-6,
      );
      // Cut past where it would leave the P alone, as it passes the o and
      // the l, as a metal's bonds are.
      final alone = atom + (methyl - atom).unit * 5.2;
      expect(onward.from.x, greaterThan(alone.x + 0.5));
    });

    test('is centred with a bond to the left and more to the right', () {
      final label = renderMolecule(
        Molecule(
          atoms: {
            0: Atom(carbon, alias: 'Rest'),
            1: Atom(carbon, position: const Point2(-1.299, -0.75)),
            2: Atom(carbon, position: const Point2(1.299, 0.75)),
            3: Atom(carbon, position: const Point2(1.299, -0.75)),
          },
          bonds: {
            0: const Bond(0, 1),
            1: const Bond(0, 2),
            2: const Bond(0, 3),
          },
        ),
      ).whereType<LabelOp>().single;
      expect(spansOf(label), [('Rest', false)]);
      expect(label.lead.text, 'Rest');
    });

    test('a known group is written the other way round on the right', () {
      final label = labelWithBondTo(modelBondLength, 'COOH');
      expect(spansOf(label), [('HOO', false), ('C', false)]);
      expect(label.lead.text, 'C');
      final ester = labelWithBondTo(modelBondLength, 'CO2Me');
      expect(spansOf(ester), [('MeO', false), ('2', true), ('C', false)]);
    });

    test('a known group typed the other way round faces its bond', () {
      final label = labelWithBondTo(-modelBondLength, 'MeO');
      expect(spansOf(label), [('O', false), ('Me', false)]);
      expect(label.lead.text, 'O');
    });

    test('a group written towards its atom turns with its bond', () {
      // Its bond from the left: written from the carbonyl carbon.
      final right = labelWithBondTo(-modelBondLength, 'CH3CO');
      expect(right.spans.map((span) => span.text).join(), 'COCH3');
      expect(right.lead.text, 'C');
      // From the right, as typed, with the bond at the second C.
      final left = labelWithBondTo(modelBondLength, 'CH3CO');
      expect(left.spans.map((span) => span.text).join(), 'CH3CO');
      expect(left.lead.text, 'C');
      final turned = labelWithBondTo(modelBondLength, 'COCH3');
      expect(turned.spans.map((span) => span.text).join(), 'H3COC');
    });

    test('a molecule of its own is written as typed', () {
      // With bonds it's the link, written from its bond as OC(CH₃)₂.
      final lone = Molecule(atoms: {0: Atom(carbon, alias: '(CH3)2CO')});
      final label = renderMolecule(lone).whereType<LabelOp>().single;
      expect(label.spans.map((span) => span.text).join(), '(CH3)2CO');
    });

    test('a link in a chain passes its bond on from its far letter', () {
      // Ethyl–CO2–methyl, zigzagging as drawn.
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon, position: const Point2(-2.598, 0)),
          1: Atom(carbon, position: const Point2(-1.299, 0.75)),
          2: Atom(carbon, alias: 'CO2'),
          3: Atom(carbon, position: const Point2(1.299, 0.75)),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2), 2: const Bond(2, 3)},
      );
      final atom = modelToPage(const Point2(0, 0));
      final methyl = modelToPage(const Point2(1.299, 0.75));
      final onward = renderMolecule(molecule).whereType<LineOp>().singleWhere(
        (line) => line.to.distanceTo(methyl) < 1e-6,
      );
      // It starts right of the C, past where the O is written.
      expect(onward.from.x, greaterThan(atom.x + AcsStyle.fontSize * 0.6));
    });

    test('a word such as Me has its first or last letter on its atom', () {
      final left = labelWithBondTo(-modelBondLength, 'Me');
      expect(spansOf(left), [('M', false), ('e', false)]);
      expect(left.lead.text, 'M');
      final right = labelWithBondTo(modelBondLength, 'Me');
      expect(right.lead.text, 'e');
      expect(labelWithBondTo(-modelBondLength, 'Ac').lead.text, 'A');
      final boc = labelWithBondTo(-modelBondLength, 'NHBoc');
      expect(boc.lead.text, 'N');
    });

    test('an element symbol stays one part, with its first or last letter '
        'on its atom', () {
      final left = labelWithBondTo(-modelBondLength, 'SiMe3');
      expect(left.lead.text, 'Si');
      expect(left.letterOnAtom, 0);
      final right = labelWithBondTo(modelBondLength, 'SiMe3');
      expect(right.lead.text, 'Si');
      expect(right.letterOnAtom, 1);
    });

    test('a bond on past a count starts beside the count, going up as '
        'going down', () {
      // CO₂ in a chain, as in IUPAC's CH₂CH₂OCH₂CH₂– (GR-2.3.2) and, on a
      // slant, CH₃COOCH₂– (GR-2.3.3).
      double startOf(double y) {
        final drawing = renderMolecule(
          Molecule(
            atoms: {
              0: Atom(carbon, position: const Point2(-modelBondLength, 0)),
              1: Atom(carbon, alias: 'CO2'),
              2: Atom(carbon, position: Point2(4, y)),
            },
            bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
          ),
        );
        final label = drawing.whereType<LabelOp>().single;
        expect(spansOf(label).last, ('2', true));
        final lefts = spanLefts(label, [
          for (final span in label.spans) estimateSpanWidth(span),
        ], widthOf: estimateSpanWidth);
        final right = lefts.last + estimateSpanWidth(label.spans.last);
        final onward = drawing.whereType<LineOp>().reduce(
          (a, b) =>
              math.min(a.from.x, a.to.x) > math.min(b.from.x, b.to.x) ? a : b,
        );
        final start = math.min(onward.from.x, onward.to.x);
        expect(start, greaterThan(right), reason: '$y');
        expect(
          start,
          lessThan(right + AcsStyle.marginWidth + 1e-6),
          reason: '$y',
        );
        return start;
      }

      startOf(0);
      expect(startOf(1), closeTo(startOf(-1), 1e-6));
    });

    test('a second bond starts after the label it would cross', () {
      // COOH with a bond from the left, and another off to the upper right.
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon, position: const Point2(-1.299, 0.75)),
          1: Atom(carbon, alias: 'COOH'),
          2: Atom(carbon, position: const Point2(1.299, 0.75)),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );
      final atom = modelToPage(const Point2(0, 0));
      final right = modelToPage(const Point2(1.299, 0.75));
      final left = modelToPage(const Point2(-1.299, 0.75));
      final lines = renderMolecule(molecule).whereType<LineOp>();

      final crossing = lines.singleWhere(
        (line) => line.to.distanceTo(right) < 1e-6,
      );
      // The methyl lies above the label rather than past it, so the bond
      // starts above the letters instead of crossing them.
      expect(
        crossing.from.y,
        lessThan(atom.y - LabelLayout.capHeight * AcsStyle.fontSize / 2),
      );

      // With both neighbours further away, the one past the label is
      // bonded from its H.
      final far = modelToPage(const Point2(4, 0.75));
      final stretched = molecule
          .replaceAtom(0, Atom(carbon, position: const Point2(-4, 0.75)))
          .replaceAtom(2, Atom(carbon, position: const Point2(4, 0.75)));
      final farLine = renderMolecule(stretched)
          .whereType<LineOp>()
          .singleWhere((line) => line.to.distanceTo(far) < 1e-6);
      expect(farLine.from.x, greaterThan(atom.x + 2 * AcsStyle.fontSize));
      // The bond from the left still ends at the C.
      final before = lines.singleWhere(
        (line) => line.from.distanceTo(left) < 1e-6,
      );
      expect(before.to.x, lessThan(atom.x));
    });

    test('a formula keeps the spelling it was typed with', () {
      final typed = labelWithBondTo(modelBondLength, 'HOCH2');
      expect(spansOf(typed), [
        ('HO', false),
        ('C', false),
        ('H', false),
        ('2', true),
      ]);
      expect(typed.lead.text, 'C');
      final turned = labelWithBondTo(modelBondLength, 'CH2OH');
      expect(spansOf(turned), [('HOH', false), ('2', true), ('C', false)]);
      expect(turned.lead.text, 'C');
      final left = labelWithBondTo(-modelBondLength, 'HOCH2');
      expect(spansOf(left), [('C', false), ('H', false), ('2', true), ('OH', false)]);
    });

    test('ends at its last letter, not a subscript, on the right', () {
      final label = labelWithBondTo(modelBondLength, 'CQ3');
      expect(spansOf(label), [('C', false), ('Q', false), ('3', true)]);
      expect(label.lead.text, 'Q');
      final (topLeft, bottomRight) = estimateLabelBounds(label);
      final anchor = modelToPage(const Point2(0, 0));
      expect(anchor.x - topLeft.x, greaterThan(bottomRight.x - anchor.x));
    });
  });

  test('converts between model and page coordinates', () {
    const model = Point2(1.5, 3);

    final page = modelToPage(model);

    expectPointNear(page, const Point2(AcsStyle.bondLength, -28.8));
    expectPointNear(pageToModel(page), model);
  });

  group('hover highlights', () {
    test('a bond band runs between unlabelled atoms', () {
      final molecule = chain(
        [
          const Point2(0, 0),
          const Point2(modelBondLength, 0),
          const Point2(2 * modelBondLength, 0),
        ],
        [BondOrder.single, BondOrder.single],
      );

      final band = bondHighlight(molecule, 1);

      expect(band.from.distanceTo(band.to), closeTo(AcsStyle.bondLength, 1e-9));
      expect(band.width, greaterThan(2 * AcsStyle.bondSpacing));
    });

    test('a bond band stops short of a label', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon),
          1: Atom(
            ChemicalElement.parse('O'),
            position: const Point2(modelBondLength, 0),
          ),
        },
        bonds: {0: const Bond(0, 1)},
      );

      final band = bondHighlight(molecule, 0);
      final line = renderMolecule(molecule).whereType<LineOp>().single;

      expect(band.to.x, lessThan(line.to.x));
    });

    test('an atom frame matches its warning frame', () {
      final molecule = Molecule(atoms: {0: Atom(carbon, explicitHydrogens: 5)});

      final frame = atomHighlight(molecule, 0);
      final warning = renderMolecule(molecule)
          .whereType<ValenceWarningOp>()
          .single;

      expectPointNear(frame.frame.position, warning.frame.position);
      expect(
        frame.frame.label?.spans.map((span) => span.text),
        warning.frame.label?.spans.map((span) => span.text),
      );
    });
  });
  group('stereo bonds', () {
    Molecule stereoBond(BondStereo stereo) => Molecule(
      atoms: {
        0: Atom(carbon),
        1: Atom(carbon, position: const Point2(modelBondLength, 0)),
        2: Atom(carbon, position: const Point2(-modelBondLength, 0)),
      },
      bonds: {
        0: Bond(0, 1, stereo: stereo),
        1: const Bond(0, 2),
      },
    );

    test('draws a wedge from a line-width end to a bold-width end', () {
      final drawing = renderMolecule(stereoBond(BondStereo.wedge));

      final wedge = drawing.whereType<PolygonOp>().single;
      final [a, b, c, d] = wedge.points;
      expect(
        ((a + d) * 0.5).distanceTo(modelToPage(const Point2(0, 0))),
        closeTo(0, 1e-9),
      );
      expect(a.distanceTo(d), closeTo(AcsStyle.lineWidth, 1e-9));
      expect(b.distanceTo(c), closeTo(AcsStyle.boldWidth, 1e-9));
      expect(
        ((b + c) * 0.5).distanceTo((a + d) * 0.5),
        closeTo(AcsStyle.bondLength, 1e-9),
      );
      expect(drawing.whereType<LineOp>(), hasLength(1));
    });

    test('draws a bold bond as wide as a wedge all along', () {
      final drawing = renderMolecule(stereoBond(BondStereo.bold));

      final bold = drawing.whereType<PolygonOp>().single;
      final [a, b, c, d] = bold.points;
      expect(b.distanceTo(c), closeTo(AcsStyle.boldWidth, 1e-9));
      expect(d.distanceTo(a), closeTo(AcsStyle.boldWidth, 1e-9));
      expect(a.distanceTo(b), closeTo(AcsStyle.bondLength, 1e-9));
    });

    test('draws a perspective bond widening from a plain line', () {
      final drawing = renderMolecule(stereoBond(BondStereo.perspective));

      final perspective = drawing.whereType<PolygonOp>().single;
      final [a, b, c, d] = perspective.points;
      expect(d.distanceTo(a), closeTo(AcsStyle.lineWidth, 1e-9));
      expect(b.distanceTo(c), closeTo(AcsStyle.boldWidth, 1e-9));
      expect(
        ((a + d) * 0.5).distanceTo(modelToPage(const Point2(0, 0))),
        closeTo(0, 1e-9),
      );
    });

    test('bold ends that meet share mitred corners, without a notch', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon),
          1: Atom(carbon, position: const Point2(modelBondLength, 0)),
          2: Atom(carbon, position: const Point2(modelBondLength * 1.5, 1.3)),
        },
        bonds: {
          0: const Bond(0, 1, stereo: BondStereo.perspective),
          1: const Bond(1, 2, stereo: BondStereo.bold),
        },
      );
      final [perspective, bold] = renderMolecule(molecule)
          .whereType<PolygonOp>()
          .toList();
      final perspectiveCorners = [perspective.points[1], perspective.points[2]];
      final boldCorners = [bold.points[0], bold.points[3]];
      for (final corner in perspectiveCorners) {
        expect(
          boldCorners.any((other) => other.distanceTo(corner) < 1e-9),
          isTrue,
        );
      }
      // Each corner lies on both bonds' edges, half a bold width from them.
      final atom = modelToPage(const Point2(modelBondLength, 0));
      for (final corner in boldCorners) {
        expect(corner.distanceTo(atom), greaterThan(AcsStyle.boldWidth / 2));
      }
    });

    test('a bold end with no bold neighbour is square', () {
      final drawing = renderMolecule(stereoBond(BondStereo.bold));
      final [a, _, _, d] = drawing.whereType<PolygonOp>().single.points;
      expect(
        ((a + d) * 0.5).distanceTo(modelToPage(const Point2(0, 0))),
        closeTo(0, 1e-9),
      );
    });

    // A hash bar's corners: two along the bond on one side, then back.
    double thicknessOf(PolygonOp bar) =>
        ((bar.points[0] + bar.points[3]) * 0.5).distanceTo(
          (bar.points[1] + bar.points[2]) * 0.5,
        );
    double widthOf(PolygonOp bar) => bar.points[1].distanceTo(bar.points[2]);
    Point2 centreOf(PolygonOp bar) =>
        bar.points.reduce((a, b) => a + b) * (1 / bar.points.length);

    test('draws a hash as widening bars a hash spacing apart', () {
      final drawing = renderMolecule(stereoBond(BondStereo.hash));

      final bars = drawing.whereType<PolygonOp>().toList();
      expect(bars, hasLength(6));
      final step = centreOf(bars[1]).distanceTo(centreOf(bars[0]));
      expect(step, closeTo(AcsStyle.hashSpacing, 0.2));
      // IUPAC's 2008 recommendations (GR-1.3) ask for gaps two to four
      // times a bond's width.
      final gap = step - AcsStyle.lineWidth;
      expect(gap, greaterThanOrEqualTo(2 * AcsStyle.lineWidth));
      expect(gap, lessThanOrEqualTo(4 * AcsStyle.lineWidth));
      for (final bar in bars) {
        expect(thicknessOf(bar), closeTo(AcsStyle.lineWidth, 1e-9));
      }
      expect(widthOf(bars.last), closeTo(AcsStyle.boldWidth, 1e-9));
      expect(
        bars.last.points[1].distanceTo(modelToPage(const Point2(0, 0))),
        closeTo(
          math.sqrt(
            math.pow(AcsStyle.bondLength, 2) +
                math.pow(AcsStyle.boldWidth / 2, 2),
          ),
          1e-9,
        ),
      );
      // A dash, wider than it's thick, not a dot.
      expect(widthOf(bars.first), greaterThan(AcsStyle.lineWidth * 1.3));
      for (var i = 1; i < bars.length; i++) {
        expect(widthOf(bars[i]), greaterThan(widthOf(bars[i - 1])));
      }
    });

    test('draws an unwedged hash as bold-width bars along the bond', () {
      final drawing = renderMolecule(stereoBond(BondStereo.unwedgedHash));

      final bars = drawing.whereType<PolygonOp>().toList();
      expect(bars, hasLength(6));
      for (final bar in bars) {
        expect(thicknessOf(bar), closeTo(AcsStyle.lineWidth, 1e-9));
        expect(widthOf(bar), closeTo(AcsStyle.boldWidth, 1e-9));
      }
    });

    test('a hash or wavy bond between labels keeps three hashes or '
        'half-waves', () {
      final oxygen = ChemicalElement.parse('O');
      Molecule between(BondStereo stereo) => Molecule(
        atoms: {
          0: Atom(oxygen),
          1: Atom(oxygen, position: const Point2(modelBondLength * 0.9, 0)),
        },
        bonds: {0: Bond(0, 1, stereo: stereo)},
      );

      for (final stereo in [BondStereo.hash, BondStereo.unwedgedHash]) {
        expect(
          renderMolecule(between(stereo)).whereType<PolygonOp>(),
          hasLength(3),
        );
      }
      final wave = renderMolecule(between(BondStereo.wavy))
          .whereType<LineOp>()
          .toList();
      final crossings = [
        for (var i = 1; i < wave.length; i++)
          if ((wave[i].from.y - wave.first.from.y).abs() < 1e-9) i,
      ];
      expect(crossings, hasLength(2));
    });

    test('draws a partial bond as dashes from atom to atom', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon),
          1: Atom(carbon, position: const Point2(modelBondLength, 0)),
        },
        bonds: {0: const Bond(0, 1, order: BondOrder.transitionState)},
      );

      final dashes = renderMolecule(molecule).whereType<LineOp>().toList();

      expect(dashes.length, greaterThan(3));
      expect(
        dashes.first.from.distanceTo(modelToPage(const Point2(0, 0))),
        lessThan(1e-9),
      );
      expect(
        dashes.last.to.distanceTo(
          modelToPage(const Point2(modelBondLength, 0)),
        ),
        lessThan(1e-9),
      );
      for (final dash in dashes) {
        expect(lengthOf(dash), lessThan(AcsStyle.hashSpacing / 2));
      }
    });

    test('dashes the second line of a double bond with a dashed line', () {
      // Propene, whose double bond has its second line to one side.
      Molecule propene(int dashedLines) => Molecule(
        atoms: {
          0: Atom(carbon),
          1: Atom(carbon, position: const Point2(modelBondLength, 0)),
          2: Atom(
            carbon,
            position: const Point2(modelBondLength * 1.5, modelBondLength),
          ),
        },
        bonds: {
          0: Bond(
            0,
            1,
            order: BondOrder.double,
            dashedLines: dashedLines,
          ),
          1: const Bond(1, 2),
        },
      );
      final whole = renderMolecule(propene(0)).whereType<LineOp>().toList();
      final lines = renderMolecule(propene(1)).whereType<LineOp>().toList();

      // The bond's own line and the single bond stay whole.
      final solid = lines.where(
        (line) => lengthOf(line) > AcsStyle.hashSpacing,
      );
      expect(whole, hasLength(3));
      expect(solid, hasLength(2));
      final dashes = lines
          .where((line) => lengthOf(line) < AcsStyle.hashSpacing / 2)
          .toList();
      expect(dashes.length, greaterThan(3));
      // The dashes lie along the second line, from end to end.
      final second = whole.firstWhere(
        (line) => !solid.any(
          (other) =>
              other.from.distanceTo(line.from) < 1e-9 &&
              other.to.distanceTo(line.to) < 1e-9,
        ),
      );
      expect(dashes.first.from.distanceTo(second.from), lessThan(1e-9));
      expect(dashes.last.to.distanceTo(second.to), lessThan(1e-9));
    });

    test('dashes one or both outer lines of a triple bond', () {
      List<LineOp> linesOf(int dashedLines) => renderMolecule(
        Molecule(
          atoms: {
            0: Atom(carbon),
            1: Atom(carbon, position: const Point2(modelBondLength, 0)),
          },
          bonds: {
            0: Bond(
              0,
              1,
              order: BondOrder.triple,
              dashedLines: dashedLines,
            ),
          },
        ),
      ).whereType<LineOp>().toList();
      int solid(List<LineOp> lines) => lines
          .where((line) => lengthOf(line) > AcsStyle.hashSpacing)
          .length;

      expect(solid(linesOf(0)), 3);
      expect(solid(linesOf(1)), 2);
      expect(solid(linesOf(2)), 1);
      expect(solid(linesOf(3)), 0);
      // The middle line, from atom to atom, is the one that stays.
      final middle = linesOf(2).firstWhere(
        (line) => lengthOf(line) > AcsStyle.hashSpacing,
      );
      expect(
        middle.from.distanceTo(modelToPage(const Point2(0, 0))),
        lessThan(1e-9),
      );
    });

    test('draws a hydrogen bond as round dots from atom to atom', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon),
          1: Atom(carbon, position: const Point2(modelBondLength, 0)),
        },
        bonds: {0: const Bond(0, 1, order: BondOrder.hydrogenBond)},
      );

      final drawing = renderMolecule(molecule);
      final dots = drawing.whereType<PolygonOp>().toList();
      Point2 centreOf(PolygonOp dot) =>
          dot.points.reduce((a, b) => a + b) * (1 / dot.points.length);

      expect(drawing.whereType<LineOp>(), isEmpty);
      expect(dots.length, greaterThanOrEqualTo(3));
      expect(
        centreOf(dots.first).distanceTo(modelToPage(const Point2(0, 0))),
        lessThan(1e-9),
      );
      expect(
        centreOf(dots.last).distanceTo(
          modelToPage(const Point2(modelBondLength, 0)),
        ),
        lessThan(1e-9),
      );
      for (final dot in dots) {
        for (final point in dot.points) {
          expect(
            point.distanceTo(centreOf(dot)),
            closeTo(AcsStyle.lineWidth, 1e-9),
          );
        }
      }
      // IUPAC's GR-1.3 asks for gaps of two to four line widths.
      final gap =
          centreOf(dots[0]).distanceTo(centreOf(dots[1])) -
          2 * AcsStyle.lineWidth;
      expect(
        gap,
        inInclusiveRange(
          2 * AcsStyle.lineWidth - 1e-9,
          4 * AcsStyle.lineWidth,
        ),
      );
    });

    test('draws a wavy bond as a wave from atom to atom', () {
      final drawing = renderMolecule(stereoBond(BondStereo.wavy));

      final wave = drawing.whereType<LineOp>().toList()..removeLast();
      expect(
        wave.first.from.distanceTo(modelToPage(const Point2(0, 0))),
        lessThan(1e-9),
      );
      expect(
        wave.last.to.distanceTo(modelToPage(const Point2(modelBondLength, 0))),
        lessThan(1e-9),
      );
      final offsets = [for (final line in wave) line.to.y - wave.first.from.y];
      expect(offsets.reduce(math.max), closeTo(AcsStyle.boldWidth / 2, 1e-9));
      expect(offsets.reduce(math.min), closeTo(-AcsStyle.boldWidth / 2, 1e-9));
    });

    test('highlights a wedge SMILES leaves out instead of its atom', () {
      final molecule = stereoBond(BondStereo.wedge);

      final drawing = renderMolecule(molecule);

      expect(drawing.first, isA<BondWarningOp>());
      expect(drawing.whereType<ValenceWarningOp>(), isEmpty);
    });

    test('stops a wedge short of a label like other bonds', () {
      final molecule = stereoBond(BondStereo.wedge);
      final labelled = molecule.replaceAtom(
        1,
        Atom(
          ChemicalElement.parse('O'),
          position: const Point2(modelBondLength, 0),
        ),
      );

      final plain = renderMolecule(labelled.replaceBond(0, const Bond(0, 1)))
          .whereType<LineOp>()
          .first;
      final wedge = renderMolecule(labelled).whereType<PolygonOp>().single;

      expect(wedge.points[1].x, closeTo(plain.to.x, 1e-9));
    });
  });

  group('crossing bonds', () {
    // Two bonds crossing in an X, the second drawn later.
    Molecule cross({
      BondStereo first = BondStereo.none,
      BondOrder firstOrder = BondOrder.single,
    }) => Molecule(
      atoms: {
        0: Atom(carbon, position: const Point2(-1, -1)),
        1: Atom(carbon, position: const Point2(1, 1)),
        2: Atom(carbon, position: const Point2(-1, 1)),
        3: Atom(carbon, position: const Point2(1, -1)),
      },
      bonds: {
        0: Bond(0, 1, order: firstOrder, stereo: first),
        1: const Bond(2, 3),
      },
    );

    // How far a point is from the line through the second bond.
    double fromSecond(Point2 point) {
      final from = modelToPage(const Point2(-1, 1));
      final to = modelToPage(const Point2(1, -1));
      return (point - from).cross((to - from).unit).abs();
    }

    test('leave a gap in the bond drawn first, clear of the other', () {
      final lines = renderMolecule(cross()).cast<LineOp>().toList();
      expect(lines, hasLength(3));
      final behind = lines.where((line) => fromSecond(line.from) > 1).toList();
      expect(behind, hasLength(2));
      const clear = AcsStyle.marginWidth + AcsStyle.lineWidth;
      for (final line in behind) {
        final ends = [line.from, line.to]
          ..sort((a, b) => fromSecond(a).compareTo(fromSecond(b)));
        expect(fromSecond(ends.first), closeTo(clear, 1e-9));
      }
    });

    test('put the bond later in the molecule in front, bold or not', () {
      final boldBehind = renderMolecule(cross(first: BondStereo.bold));
      expect(boldBehind.whereType<PolygonOp>(), hasLength(2));
      expect(boldBehind.whereType<LineOp>(), hasLength(1));

      final boldInFront = renderMolecule(
        cross(first: BondStereo.bold).moveBondToEnd(0),
      );
      expect(boldInFront.whereType<PolygonOp>(), hasLength(1));
      expect(boldInFront.whereType<LineOp>(), hasLength(2));
    });

    test('cut both lines of a double bond behind', () {
      final drawing = renderMolecule(
        Molecule(
          atoms: cross().atoms,
          bonds: {
            0: const Bond(0, 1, order: BondOrder.double),
            1: const Bond(2, 3),
          },
        ),
      );
      expect(drawing.whereType<LineOp>(), hasLength(5));
    });

    test('cut a bold bond behind into two pieces', () {
      final drawing = renderMolecule(
        Molecule(
          atoms: cross().atoms,
          bonds: {
            0: const Bond(2, 3, stereo: BondStereo.bold),
            1: const Bond(0, 1, stereo: BondStereo.bold),
          },
        ),
      );
      expect(drawing.whereType<PolygonOp>(), hasLength(3));
    });

    test('pass the cyclooctadiene template\'s front double bond in front', () {
      final drawing = renderMolecule(
        addRing(
          Molecule(),
          const RingTemplate.conformation(RingConformation.cyclooctadiene),
          const RingTarget.space(Point2(0, 0)),
        ),
      );
      // Six single bonds and two double bonds of two lines each, with one
      // single bond cut in two behind the front double bond.
      expect(drawing.whereType<LineOp>(), hasLength(6 + 4 + 1));
    });
  });

  group('bond ends', () {
    tearDown(() => bondEndLabels = BondEnds.nothing);

    Molecule propane([BondOrder last = BondOrder.single]) => chain(
      [const Point2(0, 0), const Point2(1.299, 0.75), const Point2(2.598, 0)],
      [BondOrder.single, last],
    );

    // In the order of their atoms.
    List<String> labels(Molecule molecule) => [
      for (final label in renderMolecule(molecule).whereType<LabelOp>())
        label.spans.map((span) => span.text).join(),
    ];

    Point2 at(Molecule molecule, int id) =>
        modelToPage(molecule.atoms[id]!.position);

    test('show nothing by default', () {
      expect(labels(propane()), isEmpty);
    });

    test('show their hydrogens, away from the bond', () {
      bondEndLabels = BondEnds.hydrogens;
      final molecule = propane();

      expect(labels(molecule), ['H3C', 'CH3']);
      expect(atomLabel(molecule, 1), isNull);
    });

    test('stop bonds short of their labels', () {
      bondEndLabels = BondEnds.hydrogens;
      final molecule = propane();

      for (final line in renderMolecule(molecule).whereType<LineOp>()) {
        for (final end in [0, 2]) {
          expect(line.from.distanceTo(at(molecule, end)), greaterThan(4));
          expect(line.to.distanceTo(at(molecule, end)), greaterThan(4));
        }
      }
    });

    test('show =CH₂ as CH₂, also beside Me', () {
      final molecule = propane(BondOrder.double);

      bondEndLabels = BondEnds.hydrogens;
      expect(labels(molecule), ['H3C', 'CH2']);

      bondEndLabels = BondEnds.methyl;
      expect(labels(molecule), ['Me', 'CH2']);
    });

    test('write methyls as Me', () {
      bondEndLabels = BondEnds.methyl;
      final molecule = propane();

      expect(labels(molecule), ['Me', 'Me']);
    });

    test('write charged ends with their hydrogens beside Me', () {
      bondEndLabels = BondEnds.methyl;
      final plain = propane();
      final molecule = plain.replaceAtom(
        2,
        Atom(carbon, position: plain.atoms[2]!.position, charge: 1),
      );

      expect(labels(molecule), ['Me', 'CH2']);
      final charge = renderMolecule(molecule).whereType<ChargeOp>().single;
      expect(charge.label?.spans.map((span) => span.text).join(), 'CH2');
    });
  });
}

void expectPointNear(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

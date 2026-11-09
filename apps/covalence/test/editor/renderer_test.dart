import 'package:covalence/src/editor/acs_style.dart';
import 'package:covalence/src/editor/coordinates.dart';
import 'package:covalence/src/editor/drawing.dart';
import 'package:covalence/src/editor/geometry.dart';
import 'package:covalence/src/editor/renderer.dart';
import 'package:covalence_core/covalence_core.dart';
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

  group('puts hydrogens on the side away from the bonds', () {
    final oxygen = ChemicalElement.parse('O');

    List<String> spansOf(LabelOp label) =>
        label.spans.map((span) => span.text).toList();

    LabelOp oxygenLabel(Point2 carbonPosition) => renderMolecule(
      Molecule(
        atoms: {0: Atom(oxygen), 1: Atom(carbon, position: carbonPosition)},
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
    final molecule = Molecule(atoms: {0: Atom(carbon, alias: 'COOH')});

    final drawing = renderMolecule(molecule);

    final label = drawing.whereType<LabelOp>().single;
    final frame = drawing.whereType<ValenceWarningOp>().single.frame;
    expect(
      frame.label?.spans.map((span) => span.text),
      label.spans.map((span) => span.text),
    );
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
        0: Atom(carbon, alias: 'COOH'),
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
}

void expectPointNear(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

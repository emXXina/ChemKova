// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/charge_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/electron_layout.dart';
import 'package:chemkova/src/editor/export_layout.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');
final oxygen = ChemicalElement.parse('O');

const origin = Point2(0, 0);

List<ElectronPair> pairs(int count) => [
  for (var i = 0; i < count; i++) const ElectronPair(),
];

/// A propane chain with its middle carbon, atom 1, as given. Its bonds go
/// down on the page, so the open side is above.
Molecule propaneWith(Atom middle) => Molecule(
  atoms: {
    0: Atom(carbon, position: const Point2(-1.3, -0.75)),
    1: middle,
    2: Atom(carbon, position: const Point2(1.3, -0.75)),
  },
  bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
);

/// A carbon to the left of atom 1, [element] with [count] pairs at the
/// origin, bonded with [order].
Molecule leftBondedWith(
  ChemicalElement element,
  int count, {
  BondOrder order = BondOrder.single,
}) => Molecule(
  atoms: {
    0: Atom(carbon, position: const Point2(-1.5, 0)),
    1: Atom(element, electronPairs: pairs(count)),
  },
  bonds: {0: Bond(0, 1, order: order)},
);

List<ElectronMarkShape> shapesOf(List<DrawOp> drawing) => electronMarkShapes(
  drawing.whereType<ElectronMarksOp>().single,
  estimateSpanWidth,
);

/// A direction's angle from straight right on the page, in degrees, between
/// -180 and 180.
double degreesOf(ElectronMarkShape shape) {
  final degrees = shape.direction * 180 / math.pi % 360;
  return degrees > 180 ? degrees - 360 : degrees;
}

bool overlap(ElectronMarkShape pair, ChargeShape charge) =>
    pair.topLeft.x < charge.bottomRight.x &&
    charge.topLeft.x < pair.bottomRight.x &&
    pair.topLeft.y < charge.bottomRight.y &&
    charge.topLeft.y < pair.bottomRight.y;

void main() {
  group('spreading directions', () {
    test('go round from the top with nothing taken', () {
      final directions = spreadDirections(const [], 4);
      expect(directions, hasLength(4));
      expect(directions.first, closeTo(-math.pi / 2, 1e-9));
      expect(directions[1], closeTo(0, 1e-9));
    });

    test('share the gaps out by size, largest remainders first', () {
      // A bond to the left leaves one gap all the way round.
      expect(
        spreadDirections([math.pi], 1).single,
        closeTo(2 * math.pi, 1e-9),
      );
      final two = spreadDirections([math.pi], 2);
      expect(two[0], closeTo(math.pi + 2 * math.pi / 3, 1e-9));
      expect(two[1], closeTo(math.pi + 4 * math.pi / 3, 1e-9));
      // Bonds left and right leave two gaps of a half turn each.
      final split = spreadDirections([0, math.pi], 2);
      expect(split[0], closeTo(math.pi / 2, 1e-9));
      expect(split[1], closeTo(3 * math.pi / 2, 1e-9));
      // Three pairs into a third and two thirds of a turn: one and two.
      final uneven = spreadDirections([0, 2 * math.pi / 3], 3);
      expect(uneven, hasLength(3));
      expect(uneven[0], closeTo(math.pi / 3, 1e-9));
    });
  });

  group('drawing', () {
    test('a carbonyl oxygen has two pairs on its far side, 120° apart', () {
      final shapes = shapesOf(
        renderMolecule(leftBondedWith(oxygen, 2, order: BondOrder.double)),
      );

      expect(shapes, hasLength(2));
      expect(
        shapes.map(degreesOf),
        unorderedEquals([closeTo(-60, 1e-6), closeTo(60, 1e-6)]),
      );
      for (final shape in shapes) {
        expect(shape.centre.x, greaterThan(0));
        expect(shape.ops.whereType<PolygonOp>(), hasLength(2));
      }
    });

    test('an alcohol oxygen has its pairs above and below, not by the H', () {
      final drawing = renderMolecule(leftBondedWith(oxygen, 2));
      final label = drawing.whereType<LabelOp>().single;
      expect(label.spans.map((s) => s.text), ['O', 'H']);

      final shapes = shapesOf(drawing);

      expect(
        shapes.map(degreesOf),
        unorderedEquals([closeTo(-90, 1e-6), closeTo(90, 1e-6)]),
      );
      for (final shape in shapes) {
        expect(shape.centre.x, closeTo(0, 1e-6));
      }
    });

    test('a lone atom has its pairs round from the top', () {
      final shapes = shapesOf(
        renderMolecule(
          Molecule(
            atoms: {
              0: Atom(oxygen, explicitHydrogens: 0, electronPairs: pairs(2)),
            },
          ),
        ),
      );

      expect(shapes.map(degreesOf), [closeTo(-90, 1e-6), closeTo(90, 1e-6)]);
    });

    test('a pair on a bare chain carbon goes to the open side', () {
      final drawing = renderMolecule(
        propaneWith(Atom(carbon, position: origin, electronPairs: pairs(1))),
      );

      expect(drawing.whereType<LabelOp>(), isEmpty);
      final shape = shapesOf(drawing).single;
      expect(shape.centre.x, closeTo(0, 1e-6));
      expect(shape.centre.y, lessThan(0));
      expect(
        shape.centre.distanceTo(modelToPage(origin)),
        closeTo(ElectronLayout.vertexGap + ElectronLayout.dotRadius, 1e-6),
      );
    });

    test('an automatic charge gives way to the pair on the open side', () {
      final drawing = renderMolecule(
        propaneWith(
          Atom(carbon, position: origin, charge: -1, electronPairs: pairs(1)),
        ),
      );

      final charge = chargeShape(
        drawing.whereType<ChargeOp>().single,
        estimateSpanWidth,
      );
      final pair = shapesOf(drawing).single;
      expect(degreesOf(pair), closeTo(-90, 1e-6));
      expect(charge.centre.x, isNot(closeTo(0, 1)));
      expect(charge.centre.y, lessThan(0));
      expect(overlap(pair, charge), isFalse);
    });

    test('a pair stays put under a charge dragged onto its spot', () {
      final drawing = renderMolecule(
        propaneWith(
          Atom(
            carbon,
            position: origin,
            charge: -1,
            chargeAngle: 90,
            electronPairs: pairs(1),
          ),
        ),
      );

      final charge = chargeShape(
        drawing.whereType<ChargeOp>().single,
        estimateSpanWidth,
      );
      final pair = shapesOf(drawing).single;
      expect(charge.centre.x, closeTo(0, 1e-6));
      expect(degreesOf(pair), closeTo(-90, 1e-6));
      expect(overlap(pair, charge), isTrue);
    });

    test('a pair dragged away leaves the others where they were', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(oxygen, explicitHydrogens: 0, electronPairs: pairs(3)),
        },
      );
      final before = shapesOf(renderMolecule(molecule));
      final after = shapesOf(
        renderMolecule(
          molecule.replaceAtom(
            0,
            Atom(
              oxygen,
              explicitHydrogens: 0,
              electronPairs: const [
                ElectronPair(),
                ElectronPair(angle: 45),
                ElectronPair(),
              ],
            ),
          ),
        ),
      );

      for (final i in [0, 2]) {
        expect(after[i].centre.distanceTo(before[i].centre), closeTo(0, 1e-9));
      }
      expect(degreesOf(after[1]), closeTo(-45, 1e-6));
    });

    test('a pair placed by hand follows its angle', () {
      final shape = shapesOf(
        renderMolecule(
          propaneWith(
            Atom(
              carbon,
              position: origin,
              electronPairs: const [ElectronPair(angle: -90)],
            ),
          ),
        ),
      ).single;

      // Straight down, which is +y on the page.
      expect(shape.centre.x, closeTo(0, 1e-6));
      expect(shape.centre.y, greaterThan(0));
    });

    test('a pair placed by hand beside PPh₃ lies along the label, level '
        'above it and upright at its ends', () {
      ElectronMarkShape pairAt(double angle) => shapesOf(
        renderMolecule(
          Molecule(
            atoms: {
              0: Atom(
                carbon,
                alias: 'PPh3',
                electronPairs: [ElectronPair(angle: angle)],
              ),
            },
          ),
        ),
      ).single;
      final halfCap = AcsStyle.fontSize * LabelLayout.capHeight / 2;
      final above =
          -halfCap - ElectronLayout.labelGap - ElectronLayout.dotRadius;

      // Molfile angles: 90 is up, which is -90 on the page.
      for (final angle in [150.0, 90.0, 45.0, 30.0]) {
        final shape = pairAt(angle);
        expect(degreesOf(shape), closeTo(-90, 1e-6), reason: '$angle');
        expect(shape.centre.y, closeTo(above, 1e-6), reason: '$angle');
      }
      expect(pairAt(30).centre.x, greaterThan(pairAt(45).centre.x));
      expect(degreesOf(pairAt(180)).abs(), closeTo(180, 1e-6));
      expect(degreesOf(pairAt(0)), closeTo(0, 1e-6));
      expect(pairAt(-90).centre.y, greaterThan(halfCap));
    });

    test('a pair and a radical dot placed by themselves on a lone PPh₃ sit '
        'level below and above its P', () {
      final drawing = renderMolecule(
        Molecule(
          atoms: {
            0: Atom(
              carbon,
              alias: 'PPh3',
              radical: Radical.doublet,
              electronPairs: const [ElectronPair()],
            ),
          },
        ),
      );
      final label = drawing.whereType<LabelOp>().single;
      final firstP =
          labelBoxes(label, label.anchor, estimateSpanWidth).first.left +
          estimateSpanWidth(const LabelSpan('P')) / 2;
      final [pair, dot] = shapesOf(drawing);

      expect(pair.centre.x, closeTo(firstP, 1e-6));
      expect(dot.centre.x, closeTo(firstP, 1e-6));
      expect(degreesOf(pair), closeTo(90, 1e-6));
      expect(degreesOf(dot), closeTo(-90, 1e-6));
    });

    test('a pair placed by hand beside a single letter still turns round '
        'it', () {
      final shape = shapesOf(
        renderMolecule(
          Molecule(
            atoms: {
              0: Atom(carbon, position: const Point2(-1.5, 0)),
              1: Atom(
                ChemicalElement.parse('Cl'),
                electronPairs: const [ElectronPair(angle: 30)],
              ),
            },
            bonds: {0: const Bond(0, 1)},
          ),
        ),
      ).single;

      expect(degreesOf(shape), closeTo(-30, 1e-6));
    });

    test('pairs are lines with the setting, and exports draw them', () {
      final molecule = leftBondedWith(oxygen, 2);
      final lines = renderMolecule(molecule, electronPairLines: true);
      for (final shape in shapesOf(lines)) {
        final line = shape.ops.whereType<LineOp>().single;
        expect(
          line.from.distanceTo(line.to),
          closeTo(2 * ElectronLayout.lineHalfLength, 1e-6),
        );
      }

      final layout = ExportLayout(renderMolecule(molecule), estimateSpanWidth);
      expect(layout.ops.whereType<ElectronMarksOp>(), isEmpty);
      expect(layout.ops.whereType<PolygonOp>(), hasLength(4));
      expect(
        ExportLayout(lines, estimateSpanWidth).ops.whereType<LineOp>().length,
        greaterThan(layout.ops.whereType<LineOp>().length),
      );
    });
  });

  group('editing', () {
    late Editor editor;

    setUp(() {
      editor = Editor()
        ..load(Document(molecule: propaneWith(Atom(carbon, position: origin))))
        ..hover(modelToPage(origin));
    });

    Atom middle() => editor.molecule.atoms[1]!;

    /// Where the pair is drawn while the pointer isn't over its atom, which
    /// moves it out of the way of the label preview.
    Point2 pairCentre() {
      editor.hover(null);
      return shapesOf(editor.drawing).single.centre;
    }

    test('the popup adds a pair with the typed label in one step', () {
      editor.setAtomLabel(1, 'O', addElectronPair: true);

      expect(middle().element.symbol, 'O');
      expect(middle().electronPairs, hasLength(1));
      editor.undo();
      expect(middle().element.symbol, 'C');
      expect(middle().electronPairs, isEmpty);
    });

    test('the key adds a pair to the atom under the pointer', () {
      expect(editor.addHoveredElectronPair(), isTrue);
      expect(editor.addHoveredElectronPair(), isTrue);
      expect(middle().electronPairs, hasLength(2));

      editor.hover(null);
      expect(editor.addHoveredElectronPair(), isFalse);
    });

    test('element keys and charges keep the pairs', () {
      editor
        ..addElectronPair(1)
        ..changeHoveredCharge(1)
        ..setHoveredElement('N');

      expect(middle().element.symbol, 'N');
      expect(middle().charge, 1);
      expect(middle().electronPairs, hasLength(1));
    });

    test('hovering a pair highlights it', () {
      editor
        ..addElectronPair(1)
        ..hover(pairCentre());

      expect(
        editor.drawing.whereType<ElectronMarkHighlightOp>(),
        hasLength(1),
      );
      expect(editor.isOverMovable, isTrue);
      expect(editor.isOverAtom, isTrue);
    });

    test('dragging a pair turns it around its atom in one step', () {
      editor.addElectronPair(1);
      final from = pairCentre();
      final below = modelToPage(const Point2(0, -1));

      editor
        ..press(from)
        ..move(below);
      expect(editor.isDragging, isTrue);
      expect(pairCentre().y, greaterThan(0));
      editor.release(below);

      expect(middle().electronPairs.single.angle, -90);
      expect(editor.molecule.atoms, hasLength(3));
      editor.undo();
      expect(middle().electronPairs.single.angle, isNull);
    });

    test('a dragged pair snaps back to where it was placed by itself', () {
      editor.addElectronPair(1);
      final suggested = pairCentre();
      final below = modelToPage(const Point2(0, -1));
      editor
        ..press(suggested)
        ..move(below)
        ..release(below);
      expect(middle().electronPairs.single.angle, isNotNull);

      final near = suggested + const Point2(1, 1);
      editor
        ..press(pairCentre())
        ..move(near)
        ..release(near);
      expect(middle().electronPairs.single.angle, isNull);
      expect(pairCentre().distanceTo(suggested), closeTo(0, 1e-9));
    });

    test('a dragged pair snaps upright over a place a little off it', () {
      editor
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon, position: const Point2(-1.3, -0.75)),
                1: Atom(carbon, position: origin),
                2: Atom(carbon, position: const Point2(1.3, -0.4)),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
            ),
          ),
        )
        ..hover(modelToPage(origin))
        ..addElectronPair(1);
      final suggested = shapesOf(editor.drawing).single.direction;
      expect(suggested, isNot(closeTo(-math.pi / 2, 0.05)));

      final above = modelToPage(const Point2(0, 1.2));
      editor
        ..press(pairCentre())
        ..move(above)
        ..release(above);
      expect(middle().electronPairs.single.angle, 90);

      final right = modelToPage(const Point2(1.2, 0.15));
      editor
        ..press(pairCentre())
        ..move(right)
        ..release(right);
      expect(middle().electronPairs.single.angle, 0);
      expect(middle().electronPairs.single.angle!.isNegative, isFalse);

      final nearSuggested = modelToPage(
        Point2(1.2 * math.cos(-suggested), 1.2 * math.sin(-suggested)),
      );
      editor
        ..press(pairCentre())
        ..move(nearSuggested)
        ..release(nearSuggested);
      expect(middle().electronPairs.single.angle, isNull);
    });

    test('Shift keeps a dragged pair from snapping back', () {
      editor.addElectronPair(1);
      final suggested = pairCentre();
      final below = modelToPage(const Point2(0, -1));
      editor
        ..press(suggested)
        ..move(below)
        ..release(below);

      final near = suggested + const Point2(1, 1);
      editor
        ..snaps = false
        ..press(pairCentre())
        ..move(near)
        ..release(near);

      expect(middle().electronPairs.single.angle, isNotNull);
      expect(pairCentre().distanceTo(suggested), greaterThan(1));
    });

    test('clicking a pair changes nothing', () {
      editor.addElectronPair(1);
      final before = editor.molecule;

      editor
        ..press(pairCentre())
        ..release(pairCentre());

      expect(editor.molecule, same(before));
    });

    test('deleting the hovered pair takes only that pair away', () {
      editor
        ..addElectronPair(1)
        ..hover(pairCentre());

      expect(editor.deleteHovered(), isTrue);
      expect(middle().electronPairs, isEmpty);
      expect(editor.molecule.atoms, hasLength(3));
    });

    test('a pair counts as its atom for right-clicks', () {
      editor.addElectronPair(1);

      expect(editor.itemAt(pairCentre()), (atomId: 1, bondId: null));
    });

    test('Mirror takes the pair of a lone :PPh₃ to the end of Ph₃P:, placed '
        'by itself or by hand', () {
      for (final angle in <double?>[null, 180]) {
        final phosphine = Editor()
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: Atom(
                    carbon,
                    alias: 'PPh3',
                    electronPairs: [ElectronPair(angle: angle)],
                  ),
                },
              ),
            ),
          )
          ..selectAll();
        // The pair's middle and the label's two ends, from the atom.
        (double, double, double) across() {
          final label = phosphine.drawing.whereType<LabelOp>().single;
          final boxes = labelBoxes(label, label.anchor, estimateSpanWidth);
          return (
            shapesOf(phosphine.drawing).single.centre.x - label.anchor.x,
            boxes.map((box) => box.left).reduce(math.min) - label.anchor.x,
            boxes.map((box) => box.right).reduce(math.max) - label.anchor.x,
          );
        }

        final (pair, left, _) = across();
        expect(pair, lessThan(left), reason: '$angle');

        phosphine.reflectSelection();

        final (mirrored, _, right) = across();
        expect(mirrored, greaterThan(right), reason: '$angle');
      }
    });

    group('beside a lone PPh₃', () {
      late Editor phosphine;
      late LabelOp label;
      late double firstP;

      setUp(() {
        phosphine = Editor()
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: Atom(
                    carbon,
                    alias: 'PPh3',
                    electronPairs: const [ElectronPair()],
                  ),
                },
              ),
            ),
          );
        label = phosphine.drawing.whereType<LabelOp>().single;
        firstP =
            labelBoxes(label, label.anchor, estimateSpanWidth).first.left +
            estimateSpanWidth(const LabelSpan('P')) / 2;
      });

      ElectronMarkShape pair() => shapesOf(phosphine.drawing).single;

      void drag(Point2 to) => phosphine
        ..press(pair().centre)
        ..move(to)
        ..release(to);

      test('a dragged pair follows the pointer along the label and snaps '
          'above a letter', () {
        drag(Point2(firstP + 1.5, label.anchor.y - 20));

        expect(pair().centre.x, closeTo(firstP, 0.01));
        expect(pair().centre.y, lessThan(label.anchor.y));
        expect(degreesOf(pair()), closeTo(-90, 1e-6));

        drag(Point2(firstP - 1, label.anchor.y + 20));

        expect(pair().centre.x, closeTo(firstP, 0.01));
        expect(pair().centre.y, greaterThan(label.anchor.y));
      });

      test('Shift leaves it between the letters where it is dropped', () {
        phosphine.snaps = false;
        drag(Point2(firstP + 1.5, label.anchor.y - 20));

        expect(pair().centre.x, closeTo(firstP + 1.5, 0.01));
      });

      test('it snaps upright behind the label', () {
        final right = labelBoxes(
          label,
          label.anchor,
          estimateSpanWidth,
        ).map((box) => box.right).reduce(math.max);
        drag(Point2(right + 15, label.anchor.y + 1));

        expect(phosphine.molecule.atoms[0]!.electronPairs.single.angle, 0);
        expect(pair().centre.x, greaterThan(right));
        expect(degreesOf(pair()), closeTo(0, 1e-6));
      });
    });

    test('a charge dragged above a lone PPh₃ follows the pointer and snaps '
        'above a letter, as a pair does', () {
      final phosphine = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {0: Atom(carbon, alias: 'PPh3', charge: 1)},
            ),
          ),
        );
      ChargeShape charge() => chargeShape(
        phosphine.drawing.whereType<ChargeOp>().single,
        estimateSpanWidth,
      );
      final label = phosphine.drawing.whereType<LabelOp>().single;
      final firstP =
          labelBoxes(label, label.anchor, estimateSpanWidth).first.left +
          estimateSpanWidth(const LabelSpan('P')) / 2;
      final above = Point2(firstP + 1.5, label.anchor.y - 20);

      phosphine
        ..press(charge().centre)
        ..move(above)
        ..release(above);

      expect(phosphine.molecule.atoms[0]!.chargeAngle, isNotNull);
      expect(charge().centre.x, closeTo(firstP, 0.01));
      expect(charge().centre.y, lessThan(label.anchor.y));
    });

    test('a hover preview moves the pair clear of the label', () {
      editor
        ..addElectronPair(1)
        ..hover(modelToPage(origin));

      expect(
        editor.drawing.whereType<ElectronMarksOp>().single.label,
        isNotNull,
      );
    });
  });
}

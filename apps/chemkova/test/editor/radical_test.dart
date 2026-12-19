// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/charge_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/electron_layout.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova/src/editor/warnings.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');
final oxygen = ChemicalElement.parse('O');

const origin = Point2(0, 0);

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

int dotsOf(ElectronMarkShape shape) => shape.ops.whereType<PolygonOp>().length;

void main() {
  test('taking away a dot that is not there changes nothing', () {
    final editor = Editor()
      ..load(
        Document(
          molecule: propaneWith(
            Atom(carbon, position: origin, radical: Radical.doublet),
          ),
        ),
      );
    final before = editor.document;

    editor
      ..removeRadicalElectron(1, 1)
      ..removeRadicalElectron(1, -1)
      ..removeRadicalElectron(7, 0);

    expect(editor.document, same(before));
    editor.removeRadicalElectron(1, 0);
    expect(editor.molecule.atoms[1]!.radical, Radical.none);
  });

  group('drawing', () {
    test('a radical on a bare chain carbon is one dot on the open side', () {
      final drawing = renderMolecule(
        propaneWith(
          Atom(carbon, position: origin, radical: Radical.doublet),
        ),
      );

      expect(drawing.whereType<LabelOp>(), isEmpty);
      final shape = shapesOf(drawing).single;
      expect(dotsOf(shape), 1);
      expect(shape.centre.x, closeTo(0, 1e-6));
      expect(shape.centre.y, lessThan(0));
      expect(
        shape.centre.distanceTo(modelToPage(origin)),
        closeTo(ElectronLayout.vertexGap + ElectronLayout.dotRadius, 1e-6),
      );
    });

    test('a radical electron takes the place of a hydrogen', () {
      final molecule = propaneWith(
        Atom(carbon, position: origin, radical: Radical.doublet),
      );

      expect(molecule.hydrogenCount(1), 1);
      expect(findWarnings(molecule), isEmpty);
    });

    test('a triplet is two dots, sharing the open angles with a pair', () {
      final shapes = shapesOf(
        renderMolecule(
          Molecule(
            atoms: {
              0: Atom(
                oxygen,
                explicitHydrogens: 0,
                radical: Radical.triplet,
                electronPairs: const [ElectronPair()],
              ),
            },
          ),
        ),
      );

      expect(shapes.map(dotsOf), [2, 1, 1]);
      expect(shapes.map(degreesOf), [
        closeTo(-90, 1e-6),
        closeTo(30, 1e-6),
        closeTo(150, 1e-6),
      ]);
    });

    test('a singlet is drawn as a pair', () {
      final shape = shapesOf(
        renderMolecule(
          propaneWith(
            Atom(carbon, position: origin, radical: Radical.singlet),
          ),
        ),
      ).single;

      expect(dotsOf(shape), 2);
    });

    test('a dot placed by hand follows its angle', () {
      final shape = shapesOf(
        renderMolecule(
          propaneWith(
            Atom(
              carbon,
              position: origin,
              radical: Radical.doublet,
              radicalAngles: const [-90],
            ),
          ),
        ),
      ).single;

      // Straight down, which is +y on the page.
      expect(shape.centre.x, closeTo(0, 1e-6));
      expect(shape.centre.y, greaterThan(0));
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

    /// Where the dot is drawn while the pointer isn't over its atom, which
    /// moves it out of the way of the label preview.
    Point2 dotCentre() {
      editor.hover(null);
      return shapesOf(editor.drawing).single.centre;
    }

    test('the popup adds a radical with the typed label in one step', () {
      editor.setAtomLabel(1, 'O', addRadical: true);

      expect(middle().element.symbol, 'O');
      expect(middle().radical, Radical.doublet);
      editor.undo();
      expect(middle().element.symbol, 'C');
      expect(middle().radical, Radical.none);
    });

    test('the key adds an electron, and a second makes a triplet', () {
      expect(editor.addHoveredRadical(), isTrue);
      expect(middle().radical, Radical.doublet);
      expect(editor.addHoveredRadical(), isTrue);
      expect(middle().radical, Radical.triplet);

      final before = editor.molecule;
      editor.addHoveredRadical();
      expect(editor.molecule, same(before));

      editor.hover(null);
      expect(editor.addHoveredRadical(), isFalse);
    });

    test('element keys, charges and pairs keep the radical', () {
      editor
        ..addRadical(1)
        ..changeHoveredCharge(1)
        ..addElectronPair(1)
        ..setHoveredElement('N');

      expect(middle().element.symbol, 'N');
      expect(middle().charge, 1);
      expect(middle().electronPairs, hasLength(1));
      expect(middle().radical, Radical.doublet);
    });

    test('hovering the dot highlights it', () {
      editor
        ..addRadical(1)
        ..hover(dotCentre());

      expect(
        editor.drawing.whereType<ElectronMarkHighlightOp>(),
        hasLength(1),
      );
      expect(editor.isOverMovable, isTrue);
      expect(editor.isOverAtom, isTrue);
    });

    test('dragging the dot turns it around its atom in one step', () {
      editor.addRadical(1);
      final from = dotCentre();
      final below = modelToPage(const Point2(0, -1));

      editor
        ..press(from)
        ..move(below);
      expect(editor.isDragging, isTrue);
      expect(dotCentre().y, greaterThan(0));
      editor.release(below);

      expect(middle().radicalAngles, [-90]);
      expect(middle().radical, Radical.doublet);
      expect(editor.molecule.atoms, hasLength(3));
      editor.undo();
      expect(middle().radicalAngles, isEmpty);
    });

    test('a dragged dot snaps back to where it was placed by itself', () {
      editor.addRadical(1);
      final suggested = dotCentre();
      final below = modelToPage(const Point2(0, -1));
      editor
        ..press(suggested)
        ..move(below)
        ..release(below);
      expect(middle().radicalAngles, [-90]);

      final near = suggested + const Point2(1, 1);
      editor
        ..press(dotCentre())
        ..move(near)
        ..release(near);
      expect(middle().radicalAngles, [null]);
      expect(dotCentre().distanceTo(suggested), closeTo(0, 1e-9));
    });

    test('Shift keeps a dragged dot from snapping back', () {
      editor.addRadical(1);
      final suggested = dotCentre();
      final below = modelToPage(const Point2(0, -1));
      editor
        ..press(suggested)
        ..move(below)
        ..release(below);

      final near = suggested + const Point2(1, 1);
      editor
        ..snaps = false
        ..press(dotCentre())
        ..move(near)
        ..release(near);

      expect(middle().radicalAngles, [isNotNull]);
      expect(dotCentre().distanceTo(suggested), greaterThan(1));
    });

    test('dragging one dot of a triplet leaves the other where it was', () {
      editor
        ..addRadical(1)
        ..addRadical(1)
        ..hover(null);
      final shapes = shapesOf(editor.drawing);
      expect(shapes, hasLength(2));
      final aside = modelToPage(const Point2(1, 0));

      editor
        ..press(shapes[1].centre)
        ..move(aside);
      final highlight = editor.drawing
          .whereType<ElectronMarkHighlightOp>()
          .single;
      expect(highlight.index, 1);
      editor.release(aside);

      expect(middle().radical, Radical.triplet);
      expect(middle().radicalAngles, [null, 0]);
      editor.hover(null);
      final after = shapesOf(editor.drawing);
      expect(after, hasLength(2));
      expect(after[0].centre.distanceTo(shapes[0].centre), closeTo(0, 1e-9));
      expect(after[1].centre.x, greaterThan(0));
      expect(after[1].centre.y, closeTo(0, 1e-6));
    });

    test('a dragged dot leaves the pairs and the charge where they were', () {
      editor
        ..addElectronPair(1)
        ..addElectronPair(1)
        ..changeHoveredCharge(-1)
        ..addRadical(1)
        ..hover(null);
      final before = editor.drawing;
      final marks = shapesOf(before);
      final charge = chargeShape(
        before.whereType<ChargeOp>().single,
        estimateSpanWidth,
      );
      // Onto the first pair's spot.
      final onto = marks[0].centre;

      editor
        ..snaps = false
        ..press(marks[2].centre)
        ..move(onto)
        ..release(onto);

      editor.hover(null);
      final after = editor.drawing;
      final moved = shapesOf(after);
      for (final i in [0, 1]) {
        expect(moved[i].centre.distanceTo(marks[i].centre), closeTo(0, 1e-9));
      }
      expect(moved[2].centre.distanceTo(onto), lessThan(1));
      expect(
        chargeShape(
          after.whereType<ChargeOp>().single,
          estimateSpanWidth,
        ).centre.distanceTo(charge.centre),
        closeTo(0, 1e-9),
      );
    });

    test('clicking the dot changes nothing', () {
      editor.addRadical(1);
      final before = editor.molecule;

      editor
        ..press(dotCentre())
        ..release(dotCentre());

      expect(editor.molecule, same(before));
    });

    test('deleting a dot takes that electron away and keeps the other', () {
      editor
        ..addRadical(1)
        ..addRadical(1)
        ..hover(null);
      final shapes = shapesOf(editor.drawing);
      final aside = modelToPage(const Point2(1, 0));
      editor
        ..press(shapes[1].centre)
        ..move(aside)
        ..release(aside);
      editor.hover(null);
      editor.hover(shapesOf(editor.drawing)[0].centre);

      expect(editor.deleteHovered(), isTrue);
      expect(middle().radical, Radical.doublet);
      expect(middle().radicalAngles, [0]);
      expect(dotCentre().x, greaterThan(0));
      editor.hover(dotCentre());
      expect(editor.deleteHovered(), isTrue);
      expect(middle().radical, Radical.none);
      expect(middle().radicalAngles, isEmpty);
      expect(editor.molecule.atoms, hasLength(3));
    });

    test('deleting a pair beside the dot keeps the radical', () {
      editor
        ..addRadical(1)
        ..addElectronPair(1)
        ..hover(null);
      final shapes = shapesOf(editor.drawing);
      expect(shapes.map(dotsOf), [2, 1]);

      editor.hover(shapes[0].centre);
      expect(editor.deleteHovered(), isTrue);
      expect(middle().electronPairs, isEmpty);
      expect(middle().radical, Radical.doublet);

      editor.hover(dotCentre());
      expect(editor.deleteHovered(), isTrue);
      expect(middle().radical, Radical.none);
    });

    test('the dot counts as its atom for right-clicks', () {
      editor.addRadical(1);

      expect(editor.itemAt(dotCentre()), (atomId: 1, bondId: null));
    });

    test('a hover preview moves the dot clear of the label', () {
      editor
        ..addRadical(1)
        ..hover(modelToPage(origin));

      expect(
        editor.drawing.whereType<ElectronMarksOp>().single.label,
        isNotNull,
      );
    });
  });
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:chemkova/src/editor/atom_label.dart';
import 'package:chemkova/src/editor/charge_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/emf_export.dart';
import 'package:chemkova/src/editor/export_layout.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/pdf_export.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova/src/editor/svg_export.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');
final nitrogen = ChemicalElement.parse('N');

/// A propane chain with its middle carbon, atom 1, as given.
Molecule propaneWith(Atom middle) => Molecule(
  atoms: {
    0: Atom(carbon, position: const Point2(-1.3, -0.75)),
    1: middle,
    2: Atom(carbon, position: const Point2(1.3, -0.75)),
  },
  bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
);

ChargeShape shapeOf(List<DrawOp> drawing) =>
    chargeShape(drawing.whereType<ChargeOp>().single, estimateSpanWidth);

void main() {
  group('typed charges', () {
    void expectSplit(String text, String rest, int charge) {
      final split = splitCharge(text);
      expect((split.rest, split.charge), (rest, charge), reason: text);
    }

    test('come off the end of a label', () {
      expectSplit('N', 'N', 0);
      expectSplit('NH4+', 'NH4', 1);
      expectSplit('O-', 'O', -1);
      expectSplit('O−', 'O', -1);
      expectSplit('+', '', 1);
    });

    test('count before or after the sign, or as repeated signs', () {
      expectSplit('Fe2+', 'Fe', 2);
      expectSplit('Fe+3', 'Fe', 3);
      expectSplit('O--', 'O', -2);
      expectSplit('o2-', 'o', -2);
    });

    test('leave digits after anything but a lone symbol to the text', () {
      expectSplit('NH4+', 'NH4', 1);
      expectSplit('C6H5-', 'C6H5', -1);
      expectSplit('CF3+', 'CF3', 1);
    });

    test('are written so that they read back the same', () {
      for (final (text, charge, typed) in [
        ('N', 0, 'N'),
        ('NH4', 1, 'NH4+'),
        ('O', -1, 'O-'),
        ('Fe', 2, 'Fe2+'),
        ('O', -2, 'O2-'),
        ('CH2', 2, 'CH2+2'),
        ('CF', -3, 'CF-3'),
      ]) {
        expect(withCharge(text, charge), typed);
        final split = splitCharge(typed);
        expect((split.rest, split.charge), (text, charge), reason: typed);
      }
    });
  });

  group('drawing', () {
    test('puts a bare charge beside a chain carbon, with no label', () {
      final drawing = renderMolecule(
        propaneWith(Atom(carbon, position: origin, charge: 1)),
      );

      expect(drawing.whereType<LabelOp>(), isEmpty);
      final shape = shapeOf(drawing);
      expect(
        shape.centre.distanceTo(modelToPage(origin)),
        closeTo(ChargeLayout.unlabelledRadius, 1e-6),
      );
      // Straight above, on the open side of the chain's bonds.
      expect(shape.centre.x, closeTo(0, 1e-6));
      expect(shape.centre.y, lessThan(0));
      expect(shape.ops.whereType<LineOp>(), hasLength(2));
    });

    test('puts a charge below a chain vertex whose bonds go up', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon, position: const Point2(-1.3, 0.75)),
          1: Atom(carbon, position: origin, charge: 1),
          2: Atom(carbon, position: const Point2(1.3, 0.75)),
        },
        bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
      );

      final shape = shapeOf(renderMolecule(molecule));

      expect(shape.centre.x, closeTo(0, 1e-6));
      expect(shape.centre.y, greaterThan(0));
    });

    test('draws a minus as one line and a count beside the sign', () {
      final shape = shapeOf(
        renderMolecule(propaneWith(Atom(carbon, position: origin, charge: -2))),
      );

      expect(shape.ops.whereType<LineOp>(), hasLength(1));
      final count = shape.ops.whereType<LabelOp>().single;
      expect(count.spans.single.text, '2');
      expect(count.anchor.x, lessThan(shape.centre.x));
    });

    test('keeps an automatic charge clear of a bond to the upper right', () {
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon, charge: 1),
          1: Atom(carbon, position: unitAt(math.pi / 4) * modelBondLength),
        },
        bonds: {0: const Bond(0, 1)},
      );

      final shape = shapeOf(renderMolecule(molecule));
      final bondEnd = modelToPage(molecule.atoms[1]!.position);

      expect(
        distanceToSegment(shape.centre, const Point2(0, 0), bondEnd),
        greaterThan(ChargeLayout.signHalfSize),
      );
    });

    test('goes after the hydrogens, over their count, as in NH₄⁺', () {
      final molecule = Molecule(atoms: {0: Atom(nitrogen, charge: 1)});
      final drawing = renderMolecule(molecule);
      final label = drawing.whereType<LabelOp>().single;
      final widths = [for (final span in label.spans) estimateSpanWidth(span)];
      final lefts = spanLefts(label, widths);
      final count = label.spans.last;
      final countTop =
          spanBaseline(label, count) -
          spanFontSize(count) * LabelLayout.capHeight;

      final shape = shapeOf(drawing);

      expect(label.spans.map((s) => s.text), ['N', 'H', '4']);
      expect(shape.centre.x, greaterThan(lefts[1] + widths[1]));
      expect(shape.centre.x, lessThan(lefts[2] + widths[2]));
      expect(shape.bottomRight.y, lessThan(countTop));
    });

    test('follows the direction it was turned to', () {
      final shape = shapeOf(
        renderMolecule(
          propaneWith(
            Atom(carbon, position: origin, charge: 1, chargeAngle: -90),
          ),
        ),
      );

      // Straight down, which is +y on the page.
      expect(shape.centre.x, closeTo(0, 1e-6));
      expect(shape.centre.y, closeTo(ChargeLayout.unlabelledRadius, 1e-6));
    });

    test('adds a circle when charges are circled', () {
      final drawing = renderMolecule(
        propaneWith(Atom(carbon, position: origin, charge: 1)),
        circledCharges: true,
      );

      final circle = shapeOf(drawing).ops.whereType<CircleOp>().single;
      expect(circle.radius, ChargeLayout.circleRadius);
    });

    test('exports turn charges into lines and circles', () {
      final drawing = renderMolecule(
        propaneWith(Atom(carbon, position: origin, charge: 1)),
        circledCharges: true,
      );

      final layout = ExportLayout(drawing, estimateSpanWidth);
      expect(layout.ops.whereType<ChargeOp>(), isEmpty);
      expect(layout.ops.whereType<CircleOp>(), hasLength(1));
      expect(writeSvg(drawing, estimateSpanWidth), contains('<circle '));
      // Four quarter circles.
      final pdf = latin1.decode(writePdf(drawing, estimateSpanWidth));
      expect(' c '.allMatches(pdf), hasLength(4));
      final emf = ByteData.sublistView(writeEmf(drawing, estimateSpanWidth));
      final types = <int>[];
      for (var offset = 0; offset < emf.lengthInBytes;) {
        types.add(emf.getUint32(offset, Endian.little));
        offset += emf.getUint32(offset + 4, Endian.little);
      }
      expect(types, contains(42)); // EMR_ELLIPSE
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

    test('typing a charge sets it and adjusts hydrogens', () {
      editor.setAtomLabel(1, 'C+');

      expect(middle().charge, 1);
      expect(editor.molecule.hydrogenCount(1), 1);
      expect(editor.labelText(1), 'C+');
      expect(editor.warnings, isEmpty);
    });

    test('text without a charge makes the atom neutral', () {
      editor
        ..setCharge(1, 1)
        ..setAtomLabel(1, 'CH2');

      expect(middle().charge, 0);
    });

    test('a charge alone keeps the rest of the label', () {
      editor
        ..setAtomLabel(1, 'N')
        ..setAtomLabel(1, '-');

      expect(middle().element.symbol, 'N');
      expect(middle().charge, -1);
    });

    test('the charge buttons apply the typed label in the same step', () {
      editor.setAtomLabel(1, 'N', chargeChange: 1);

      expect(middle().element.symbol, 'N');
      expect(middle().charge, 1);
      editor.undo();
      expect(middle().element.symbol, 'C');
      expect(middle().charge, 0);
    });

    test('keys change the charge of the atom under the pointer', () {
      expect(editor.changeHoveredCharge(1), isTrue);
      expect(editor.changeHoveredCharge(1), isTrue);
      expect(middle().charge, 2);

      editor.hover(null);
      expect(editor.changeHoveredCharge(-1), isFalse);
    });

    test('element keys keep the charge', () {
      editor
        ..setCharge(1, 1)
        ..setHoveredElement('N');

      expect(middle().element.symbol, 'N');
      expect(middle().charge, 1);
    });

    /// Where the charge is drawn while the pointer isn't over its atom,
    /// which moves it out of the way of the label preview.
    Point2 chargeCentre() {
      editor.hover(null);
      return shapeOf(editor.drawing).centre;
    }

    test('hovering a charge highlights it', () {
      editor
        ..setCharge(1, 1)
        ..hover(chargeCentre());

      expect(editor.drawing.whereType<ChargeHighlightOp>(), hasLength(1));
      expect(editor.drawing.whereType<HoverLabelOp>(), isEmpty);
      expect(editor.isOverMovable, isTrue);
    });

    test('a charge after a narrow label is found where it is drawn', () {
      // Much narrower than the estimate, as Arial's i is.
      double narrow(LabelSpan span) => estimateSpanWidth(span) / 3;
      final silicon = ChemicalElement.parse('Si');
      editor
        ..spanWidth = narrow
        ..load(
          Document(
            molecule: propaneWith(Atom(silicon, position: origin, charge: 1)),
          ),
        )
        ..hover(null);
      final drawn = chargeShape(
        editor.drawing.whereType<ChargeOp>().single,
        narrow,
      );

      for (final x in [drawn.topLeft.x + 0.5, drawn.bottomRight.x - 0.5]) {
        for (final y in [drawn.topLeft.y + 0.5, drawn.bottomRight.y - 0.5]) {
          final mark = editor.markAt(Point2(x, y));
          expect(mark.chargeAtomId, 1, reason: '$x, $y');
        }
      }
    });

    test('dragging a charge turns it around its atom in one step', () {
      editor.setCharge(1, 1);
      final from = chargeCentre();
      final below = modelToPage(const Point2(0, -1));

      editor
        ..press(from)
        ..move(below);
      expect(editor.isDragging, isTrue);
      expect(editor.isOverMovable, isTrue);
      expect(chargeCentre().y, greaterThan(0));
      editor.release(below);

      expect(middle().chargeAngle, -90);
      expect(editor.molecule.atoms, hasLength(3));
      expect(editor.molecule.bonds, hasLength(2));
      editor.undo();
      expect(middle().chargeAngle, isNull);
      expect(middle().charge, 1);
    });

    test('a dragged charge snaps back to where it was placed by itself', () {
      editor.setCharge(1, 1);
      final suggested = chargeCentre();
      final below = modelToPage(const Point2(0, -1));
      editor
        ..press(suggested)
        ..move(below)
        ..release(below);
      expect(middle().chargeAngle, isNotNull);

      final near = suggested + const Point2(1, 1);
      editor
        ..press(chargeCentre())
        ..move(near)
        ..release(near);
      expect(middle().chargeAngle, isNull);
      expect(chargeCentre().distanceTo(suggested), closeTo(0, 1e-9));
    });

    test('a charge swung around far out snaps back by its direction', () {
      editor.setCharge(1, 1);
      final suggested = chargeCentre();
      final atom = modelToPage(middle().position);
      final below = modelToPage(const Point2(0, -1));
      editor
        ..press(suggested)
        ..move(below)
        ..release(below);
      expect(middle().chargeAngle, isNotNull);

      final farOut = atom + (suggested - atom) * 6 + const Point2(2, 0);
      editor
        ..press(chargeCentre())
        ..move(farOut)
        ..release(farOut);
      expect(middle().chargeAngle, isNull);
      expect(chargeCentre().distanceTo(suggested), closeTo(0, 1e-9));
    });

    test('Shift keeps a dragged charge from snapping back', () {
      editor.setCharge(1, 1);
      final suggested = chargeCentre();
      final below = modelToPage(const Point2(0, -1));
      editor
        ..press(suggested)
        ..move(below)
        ..release(below);

      final near = suggested + const Point2(1, 1);
      editor
        ..snaps = false
        ..press(chargeCentre())
        ..move(near)
        ..release(near);

      expect(middle().chargeAngle, isNotNull);
      expect(chargeCentre().distanceTo(suggested), greaterThan(1));
    });

    test('clicking a charge changes nothing', () {
      editor.setCharge(1, 1);
      final before = editor.molecule;

      editor
        ..press(chargeCentre())
        ..release(chargeCentre());

      expect(editor.molecule, same(before));
    });

    test('deleting the hovered charge makes the atom neutral', () {
      editor
        ..setCharge(1, 1)
        ..hover(chargeCentre());

      expect(editor.deleteHovered(), isTrue);
      expect(middle().charge, 0);
      expect(editor.molecule.atoms, hasLength(3));
    });

    test('a charge counts as its atom for right-clicks', () {
      editor.setCharge(1, 1);

      expect(editor.itemAt(chargeCentre()), (atomId: 1, bondId: null));
    });

    test('a hover preview moves the charge clear of the label', () {
      editor.setCharge(1, 1);
      editor.hover(modelToPage(origin));

      final charge = editor.drawing.whereType<ChargeOp>().single;
      expect(charge.label, isNotNull);
    });
  });
}

const origin = Point2(0, 0);

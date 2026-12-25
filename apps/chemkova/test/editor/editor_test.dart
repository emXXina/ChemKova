// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/charge_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/electron_layout.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/joined_arrows.dart' show branchEnd;
import 'package:chemkova/src/editor/renderer.dart'
    show
        bondEndLabels,
        bondEnds,
        dashedLineSide,
        drawnDoubleBondSide,
        farBond,
        farLabelOffset,
        fullLabel,
        crowdedRoom,
        minShownBond,
        placeholderSpans,
        visibleBondEnds;
import 'package:chemkova/src/editor/ring_template.dart';
import 'package:chemkova/src/editor/warnings.dart' show placeholderName;
import 'package:chemkova/src/editor/settings.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void click(Editor editor, Point2 model) {
  final page = modelToPage(model);
  editor
    ..press(page)
    ..release(page);
}

void drag(Editor editor, Point2 from, Point2 to) {
  editor
    ..press(modelToPage(from))
    ..move(modelToPage(to))
    ..release(modelToPage(to));
}

/// Arial's widths, in thousandths of the font size, for the tests that
/// say how much of a bond shows: [estimateSpanWidth] makes every character
/// as wide as the widest, which hides more than the app's labels do.
const _arial = {
  'A': 667, 'B': 667, 'C': 722, 'D': 722, 'E': 667, 'F': 611, 'G': 778,
  'H': 722, 'I': 278, 'L': 556, 'M': 833, 'N': 722, 'O': 778, 'P': 667,
  'R': 722, 'S': 667, 'T': 611, 'X': 667, 'a': 556, 'c': 500, 'd': 556,
  'e': 556, 'g': 556, 'l': 222, 'n': 556, 'r': 333, 's': 500, '(': 333,
  ')': 333, '′': 191,
};

double arialWidth(LabelSpan span) => [
  for (final character in span.text.split(''))
    (_arial[character] ?? 556) * spanFontSize(span) / 1000,
].fold(0, (sum, width) => sum + width);

void expectPoint(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

Point2 positionOf(Editor editor, int atomId) =>
    editor.molecule.atoms[atomId]!.position;

const origin = Point2(0, 0);

void main() {
  test('clicking empty space places a methane carbon', () {
    final editor = Editor();

    click(editor, origin);

    expect(editor.molecule.atoms, hasLength(1));
    expect(editor.molecule.atoms[0]!.element.symbol, 'C');
    final label = editor.drawing.whereType<LabelOp>().single;
    expect(label.spans.map((span) => span.text), ['C', 'H', '4']);
    expect(label.spans.last.subscript, isTrue);
  });

  test('clicking an atom adds a bond up and to the right', () {
    final editor = Editor();

    click(editor, origin);
    click(editor, origin);

    expect(editor.molecule.bonds, hasLength(1));
    expectPoint(positionOf(editor, 1), unitAt(math.pi / 6) * modelBondLength);
  });

  test('clicking the end of a chain continues a zigzag', () {
    final editor = Editor();
    click(editor, origin);
    click(editor, origin);

    click(editor, positionOf(editor, 1));
    click(editor, positionOf(editor, 2));

    final down = unitAt(-math.pi / 6) * modelBondLength;
    final up = unitAt(math.pi / 6) * modelBondLength;
    expectPoint(positionOf(editor, 2), positionOf(editor, 1) + down);
    expectPoint(positionOf(editor, 3), positionOf(editor, 2) + up);
  });

  test('clicking the same spot three times draws a flat zigzag', () {
    final editor = Editor();

    click(editor, origin);
    click(editor, origin);
    click(editor, origin);

    expectPoint(
      positionOf(editor, 2),
      unitAt(5 * math.pi / 6) * modelBondLength,
    );
  });

  test('clicking a middle atom branches into the widest gap', () {
    final editor = Editor();
    click(editor, origin);
    click(editor, origin);
    click(editor, positionOf(editor, 1));

    click(editor, positionOf(editor, 1));

    expectPoint(
      positionOf(editor, 3),
      positionOf(editor, 1) + const Point2(0, modelBondLength),
    );
  });

  test('drags snap to 15° steps at the standard bond length', () {
    final editor = Editor();
    click(editor, origin);

    drag(editor, origin, const Point2(2, 0.2));

    expect(editor.molecule.bonds, hasLength(1));
    expectPoint(positionOf(editor, 0), origin);
    expectPoint(positionOf(editor, 1), const Point2(modelBondLength, 0));
  });

  test('drags snap to 15° and 45° as well as 30° steps', () {
    for (final degrees in [15, 45, 30]) {
      final editor = Editor();
      click(editor, origin);
      final angle = (degrees + 4) * math.pi / 180;

      drag(editor, origin, unitAt(angle) * 2);

      expectPoint(
        positionOf(editor, 1),
        unitAt(degrees * math.pi / 180) * modelBondLength,
      );
    }
  });

  test('without snapping, as with Shift, bonds point anywhere', () {
    final editor = Editor()..snaps = false;
    click(editor, origin);

    drag(editor, origin, const Point2(2, 0.3));

    expectPoint(
      positionOf(editor, 1),
      unitAt(math.atan2(0.3, 2)) * modelBondLength,
    );
  });

  test('turning snapping off updates the bond being drawn at once', () {
    final editor = Editor();
    click(editor, origin);
    editor
      ..press(modelToPage(origin))
      ..move(modelToPage(const Point2(2, 0.3)));

    editor.snaps = false;
    editor.release(modelToPage(const Point2(2, 0.3)));

    expect(positionOf(editor, 1).y, greaterThan(0.1));
  });

  test('a short drag counts as a click', () {
    final editor = Editor();

    drag(editor, origin, const Point2(0.05, 0));

    expect(editor.molecule.atoms, hasLength(1));
    expect(editor.molecule.bonds, isEmpty);
  });

  test('clicking the hydrogens of a label extends that atom', () {
    final editor = Editor();
    click(editor, origin);
    final onHydrogens = pageToModel(const Point2(10, 2));
    expect(onHydrogens.distanceTo(origin), greaterThan(0.45));

    click(editor, onHydrogens);

    expect(editor.molecule.atoms, hasLength(2));
    expect(editor.molecule.bonds.values.single.otherAtom(0), 1);
  });

  test('clicking just past a label places a new atom', () {
    final editor = Editor();
    click(editor, origin);

    click(editor, pageToModel(const Point2(25, 0)));

    expect(editor.molecule.atoms, hasLength(2));
    expect(editor.molecule.bonds, isEmpty);
  });

  test('dragging onto a label bonds to its atom', () {
    final editor = Editor();
    click(editor, origin);
    final farAway = pageToModel(const Point2(-40, 0));
    click(editor, farAway);

    drag(editor, farAway, pageToModel(const Point2(10, 2)));

    expect(editor.molecule.atoms, hasLength(2));
    expect(editor.molecule.bonds.values.single.otherAtom(1), 0);
  });

  test('dragging onto an atom bonds to it', () {
    final editor = Editor();
    click(editor, origin);
    click(editor, const Point2(3, 0));

    drag(editor, origin, const Point2(2.9, 0.1));

    expect(editor.molecule.atoms, hasLength(2));
    expect(editor.molecule.bonds.values.single.otherAtom(0), 1);
  });

  test('clicking a bond cycles single, double and triple', () {
    final editor = Editor();
    click(editor, origin);
    click(editor, origin);
    final middle = positionOf(editor, 1) * 0.5;

    final orders = <BondOrder>[];
    for (var i = 0; i < 3; i++) {
      click(editor, middle);
      orders.add(editor.molecule.bonds[0]!.order);
    }

    expect(orders, [BondOrder.double, BondOrder.triple, BondOrder.single]);
  });

  group('bonds win over their atoms outside the atom core (item 351)', () {
    test('a click a quarter of the way along a bond cycles it', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);

      click(editor, positionOf(editor, 1) * 0.25);

      expect(editor.molecule.atoms, hasLength(2));
      expect(editor.molecule.bonds[0]!.order, BondOrder.double);
    });

    test('a click near the atom draws on from it', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);

      click(editor, positionOf(editor, 1) * 0.1);

      expect(editor.molecule.atoms, hasLength(3));
      expect(editor.molecule.bonds[0]!.order, BondOrder.single);
    });

    test('a click behind the atom, away from its bond, hits the atom', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);

      click(editor, positionOf(editor, 1) * -0.25);

      expect(editor.molecule.atoms, hasLength(3));
      expect(editor.molecule.bonds[0]!.order, BondOrder.single);
    });

    test('a click on the second line of a double bond hits it', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, positionOf(editor, 1));
      editor.setBondOrder(0, BondOrder.double);
      final side = drawnDoubleBondSide(editor.molecule, 0);
      expect(side, isNotNull);
      final from = modelToPage(positionOf(editor, 0));
      final to = modelToPage(positionOf(editor, 1));
      final normal = (to - from).unit.perpendicular;
      final sign = side == DoubleBondSide.right ? 1.0 : -1.0;
      // Just past the second line, beyond what the line between the atoms
      // alone used to reach.
      final page =
          (from + to) * 0.5 + normal * (sign * (AcsStyle.bondSpacing + 1));

      click(editor, pageToModel(page));

      expect(editor.molecule.bonds[0]!.order, BondOrder.triple);
    });
  });

  for (final order in [BondOrder.transitionState, BondOrder.hydrogenBond]) {
    test('clicking a ${order.name} bond changes nothing', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      editor.setBondOrder(0, order);
      final before = editor.document;

      click(editor, positionOf(editor, 1) * 0.5);

      expect(editor.document, same(before));
    });
  }

  test('Export As says partial bonds are left out, the drawing not', () {
    final editor = Editor();
    click(editor, origin);
    click(editor, origin);
    expect(editor.exportWarnings, isEmpty);

    editor.setBondOrder(0, BondOrder.transitionState);

    expect(editor.exportWarnings.single, contains('partial bond'));
    expect(editor.warnings, isEmpty);
  });

  group('double and triple bonds with a dashed line', () {
    Editor bond() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      return editor;
    }

    test('are set with the order, and another order makes them whole', () {
      final editor = bond();
      editor.setBondOrder(0, BondOrder.double, dashedLines: 1);
      expect(editor.molecule.bonds[0]!.order, BondOrder.double);
      expect(editor.molecule.bonds[0]!.dashedLines, 1);
      expect(editor.molecule.hydrogenCount(0), 2);

      editor.setBondOrder(0, BondOrder.triple, dashedLines: 2);
      expect(editor.molecule.bonds[0]!.dashedLines, 2);
      editor.setBondOrder(0, BondOrder.triple, dashedLines: 5);
      expect(editor.molecule.bonds[0]!.dashedLines, 3);

      editor.setBondOrder(0, BondOrder.double);
      expect(editor.molecule.bonds[0]!.dashedLines, 0);
      editor.setBondOrder(0, BondOrder.single, dashedLines: 1);
      expect(editor.molecule.bonds[0]!.dashedLines, 0);
    });

    test('clicking one changes nothing', () {
      final editor = bond();
      editor.setBondOrder(0, BondOrder.double, dashedLines: 1);
      final before = editor.document;

      click(editor, positionOf(editor, 1) * 0.5);

      expect(editor.document, same(before));
    });

    test('a dashed line keeps the side the second line was on, and '
        'switches with it', () {
      final editor = bond();
      click(editor, positionOf(editor, 1));
      editor.setBondOrder(0, BondOrder.double);
      editor.switchDoubleBondSide(0);
      final side = editor.molecule.bonds[0]!.doubleBondSide;
      expect(side, isNotNull);

      editor.setBondOrder(0, BondOrder.double, dashedLines: 1);
      expect(editor.molecule.bonds[0]!.doubleBondSide, side);

      editor.switchDoubleBondSide(0);
      expect(editor.molecule.bonds[0]!.doubleBondSide, isNot(side));
      expect(editor.molecule.bonds[0]!.dashedLines, 1);
    });

    test('choosing a double bond\'s again dashes its other line, also '
        'where both lines are centred', () {
      final editor = bond();
      editor.setBondOrder(0, BondOrder.double, dashedLines: 1);
      expect(dashedLineSide(editor.molecule, 0), DoubleBondSide.right);

      editor.cycleDashedLines(0);
      expect(dashedLineSide(editor.molecule, 0), DoubleBondSide.left);
      // Without neighbours it stays centred, whichever line is dashed.
      expect(drawnDoubleBondSide(editor.molecule, 0), isNull);

      editor.cycleDashedLines(0);
      expect(dashedLineSide(editor.molecule, 0), DoubleBondSide.right);
      expect(editor.molecule.bonds[0]!.dashedLines, 1);
    });

    test('choosing a triple bond\'s again dashes the other outer line, '
        'both, all three, then one again', () {
      final editor = bond();
      editor.setBondOrder(0, BondOrder.triple, dashedLines: 1);
      final first = dashedLineSide(editor.molecule, 0);

      editor.cycleDashedLines(0);
      expect(editor.molecule.bonds[0]!.dashedLines, 1);
      expect(dashedLineSide(editor.molecule, 0), isNot(first));

      editor.cycleDashedLines(0);
      expect(editor.molecule.bonds[0]!.dashedLines, 2);
      editor.cycleDashedLines(0);
      expect(editor.molecule.bonds[0]!.dashedLines, 3);
      editor.cycleDashedLines(0);
      expect(editor.molecule.bonds[0]!.dashedLines, 1);
      expect(dashedLineSide(editor.molecule, 0), first);

      editor.setBondOrder(0, BondOrder.triple);
      final whole = editor.document;
      editor.cycleDashedLines(0);
      expect(editor.document, same(whole));
    });

    test('Export As says the dashed lines are left out, the drawing not', () {
      final editor = bond();
      editor.setBondOrder(0, BondOrder.double, dashedLines: 1);

      expect(editor.exportWarnings.single, contains('dashed lines'));
      expect(editor.warnings, isEmpty);
    });
  });

  group('hovering', () {
    Editor chainOfThree() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, positionOf(editor, 1));
      return editor;
    }

    test('shows the hidden hydrogens of a chain carbon', () {
      final editor = chainOfThree();

      expect(editor.hover(modelToPage(positionOf(editor, 1))), isTrue);

      // With bonds off to both sides, the hydrogens go above or below, in
      // the same highlight.
      final preview = editor.drawing.whereType<HoverLabelOp>().single;
      expect(preview.label.spans.map((span) => span.text), ['C']);
      expect(preview.hydrogens!.spans.map((span) => span.text), ['H', '2']);
      expect(preview.hydrogens!.anchor.x, preview.label.anchor.x);
    });

    test('adds nothing over an atom that already has a label', () {
      final editor = Editor();
      click(editor, origin);

      editor.hover(modelToPage(origin));

      expect(editor.drawing.whereType<HoverLabelOp>(), isEmpty);
    });

    test('ends when the pointer leaves or presses', () {
      final editor = chainOfThree();
      final atom = modelToPage(positionOf(editor, 1));

      editor.hover(atom);
      expect(editor.hover(null), isTrue);
      expect(editor.drawing.whereType<HoverLabelOp>(), isEmpty);

      editor
        ..hover(atom)
        ..press(atom);
      expect(editor.drawing.whereType<HoverLabelOp>(), isEmpty);
    });

    test('highlights a labelled atom behind everything', () {
      final editor = Editor();
      click(editor, origin);

      editor.hover(modelToPage(origin));

      expect(editor.drawing.first, isA<AtomHighlightOp>());
    });

    test('shows a hidden label instead of a separate highlight', () {
      final editor = chainOfThree()..hover(modelToPage(origin));

      editor.hover(modelToPage(positionOf(editor, 1)));

      expect(editor.drawing.whereType<AtomHighlightOp>(), isEmpty);
      expect(editor.drawing.whereType<HoverLabelOp>(), hasLength(1));
    });

    test('highlights a bond behind everything', () {
      final editor = chainOfThree();
      final a = positionOf(editor, 0);
      final b = positionOf(editor, 1);

      expect(
        editor.hover(modelToPage(Point2((a.x + b.x) / 2, (a.y + b.y) / 2))),
        isTrue,
      );

      expect(editor.drawing.first, isA<BondHighlightOp>());
      expect(editor.drawing.whereType<HoverLabelOp>(), isEmpty);
      expect(editor.hover(null), isTrue);
      expect(editor.drawing.whereType<BondHighlightOp>(), isEmpty);
    });

    test('can highlight a chosen bond wherever the pointer is', () {
      final editor = chainOfThree()..hover(modelToPage(origin));

      final drawing = editor.highlighting(
        bondId: editor.molecule.bonds.keys.first,
      );

      expect(drawing.first, isA<BondHighlightOp>());
      expect(drawing.whereType<AtomHighlightOp>(), isEmpty);
    });

    test('draws a label being typed like hovering over its atom', () {
      final chain = chainOfThree();
      final end = chain.molecule.atoms.keys.last;
      chain.hover(chain.pagePositionOf(end));
      final hovered = chain.drawing.whereType<HoverLabelOp>().single.label;

      final typing = chain.editingLabelOf(end, chain.labelText(end));

      final preview = typing.whereType<HoverLabelOp>().single.label;
      expect(
        preview.spans.map((span) => span.text),
        hovered.spans.map((span) => span.text),
      );
      expect(typing.whereType<AtomHighlightOp>(), isEmpty);

      final emptied = chain.editingLabelOf(end, '');
      expect(emptied.whereType<HoverLabelOp>(), isEmpty);
      expect(emptied.whereType<AtomHighlightOp>(), hasLength(1));
    });

    test('previews what the typed text gives, without changing anything', () {
      final editor = Editor();
      click(editor, origin);
      final atom = editor.molecule.atoms.keys.single;

      final typing = editor.editingLabelOf(atom, 'NH2');

      expect(typing.whereType<AtomHighlightOp>(), hasLength(1));
      expect(typing.whereType<LabelOp>().single.spans.map((s) => s.text), [
        'N',
        'H',
        '2',
      ]);
      expect(editor.molecule.atoms[atom]!.element.symbol, 'C');
      expect(editor.editingLabelOf(atom, '').whereType<LabelOp>(), isEmpty);
    });

    test('leaves out the warning of the atom being typed', () {
      final chain = chainOfThree()..setAtomLabel(1, 'H');
      // H with two bonds has a warning, sized for its old label.
      expect(chain.drawing.whereType<ValenceWarningOp>(), hasLength(1));

      final typing = chain.editingLabelOf(1, 'CH');

      expect(typing.whereType<ValenceWarningOp>(), isEmpty);
    });

    test('reports no change while over the same atom', () {
      final editor = chainOfThree();
      final atom = positionOf(editor, 1);

      editor.hover(modelToPage(atom));

      expect(editor.hover(modelToPage(atom + const Point2(0.05, 0))), isFalse);
    });
  });

  test('knows the pressed atom until the press becomes a drag', () {
    final editor = Editor();
    click(editor, origin);

    editor.press(modelToPage(origin));
    expect(editor.pressedAtomId, 0);
    editor.move(modelToPage(const Point2(modelBondLength, 0)));
    expect(editor.pressedAtomId, isNull);
  });

  group('editing labels', () {
    Editor chainEnd() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      return editor;
    }

    test('gives the label as text, even for unlabelled carbons, without '
        'the hydrogens their bonds imply', () {
      final editor = chainEnd();

      expect(editor.labelText(1), 'C');
      final before = editor.molecule;
      editor.setAtomLabel(1, editor.labelText(1));
      expect(editor.molecule, same(before));
    });

    test('reads and writes isotopes, which a label without one takes away', () {
      final editor = chainEnd()..setAtomLabel(1, '13ch3');

      expect(editor.molecule.atoms[1]!.isotope, 13);
      expect(editor.molecule.atoms[1]!.alias, isNull);
      expect(editor.labelText(1), '13C');
      editor.setAtomLabel(0, '13ch3');
      expect(editor.labelText(0), '13C');
      editor.setAtomLabel(0, editor.labelText(0));
      expect(editor.molecule.atoms[0]!.isotope, 13);
      expect(editor.molecule.atoms[0]!.explicitHydrogens, isNull);
      editor.setAtomLabel(1, 'd');
      expect(editor.molecule.atoms[1]!.element.symbol, 'H');
      expect(editor.molecule.atoms[1]!.isotope, 2);
      expect(editor.labelText(1), 'D');
      editor.setAtomLabel(1, 'cd3');
      expect(editor.molecule.atoms[1]!.alias, 'CD3');
      expect(editor.molecule.atoms[1]!.isotope, isNull);
      expect(editor.isGroupLabel('CD3', atomId: 1), isTrue);
      editor.setAtomLabel(1, '13C');
      editor.setAtomLabel(1, 'C');
      expect(editor.molecule.atoms[1]!.isotope, isNull);
    });

    test('shows what applying would give while typing, whatever count is '
        'typed', () {
      final editor = chainEnd();
      List<(String, bool)> typing(String text) => [
        for (final span in editor.labelWhileTyping(1, text).spans)
          (span.text, span.subscript),
      ];

      expect(typing('BH1'), [('B', false), ('H', false)]);
      expect(typing('NH0'), [('N', false)]);
      expect(typing('NH0+'), [('N', false)]);
      expect(typing('NH'), [('N', false), ('H', false)]);
      expect(typing('N'), [('N', false), ('H', false), ('2', true)]);
    });

    test('keeps a methyl written as Me a carbon when its label is '
        'confirmed unchanged', () {
      bondEndLabels = BondEnds.methyl;
      addTearDown(() => bondEndLabels = BondEnds.nothing);
      final editor = chainEnd();
      final before = editor.molecule;

      expect(editor.labelText(1), 'C');
      editor.setAtomLabel(1, 'Me');

      expect(editor.molecule, same(before));
      expect(editor.molecule.atoms[1]!.alias, isNull);
    });

    test('keeps R2, two R groups, apart from the placeholder R²', () {
      final editor = chainEnd()..setAtomLabel(1, 'r2');

      expect(editor.molecule.atoms[1]!.alias, 'R_2');
      expect(editor.labelText(1), 'R_2');
      expect(editor.isPlaceholderLabel(1, ''), isTrue);
      expect(editor.isPlaceholderLabel(1, 'R_2^2'), isTrue);
      expect(editor.isPlaceholderLabel(1, 'NR_2'), isFalse);
      expect(editor.isPlaceholderLabel(1, 'NMe2'), isFalse);
      editor.setAtomLabel(1, 'R2^2');
      expect(editor.molecule.atoms[1]!.alias, 'R^2_2');
      expect(editor.labelText(1), 'R^2_2');
      expect(editor.addDefinition(1, 'R^2_2'), isNotNull);
      expect(editor.legend.definitionsOf('R^2'), hasLength(1));
      editor.setAtomLabel(1, 'R^2');
      expect(editor.molecule.atoms[1]!.alias, 'R^2');
      expect(editor.labelText(1), 'R^2');
      editor.setAtomLabel(1, editor.labelText(1));
      expect(editor.molecule.atoms[1]!.alias, 'R^2');
      editor.setAtomLabel(1, 'ch_3');
      expect(editor.molecule.atoms[1]!.alias, isNull);
    });

    test('reads placeholders in formulas, such as OR or NR2, as groups', () {
      for (final (typed, alias) in [
        ('OR', 'OR'),
        ('or', 'OR'),
        ('NR2', 'NR2'),
        ('nr2', 'NR2'),
        ('B(OR)2', 'B(OR)2'),
        ('b(or)2', 'B(OR)2'),
        ('CO2R^1', 'CO2R^1'),
        ('co2r^1', 'CO2R^1'),
        ('NHAr', 'NHAr'),
        ('OAr', 'OAr'),
      ]) {
        final editor = chainEnd()..setAtomLabel(1, typed);
        expect(editor.molecule.atoms[1]!.alias, alias, reason: typed);
        expect(editor.isGroupLabel(alias), isTrue, reason: typed);
        expect(editor.isPlaceholderLabel(1, ''), isFalse, reason: typed);
        expect(editor.warnings, isEmpty, reason: typed);
      }
    });

    test('reads a charged formula, such as the borate B(R)2-, as a group', () {
      final editor = chainEnd()..setAtomLabel(1, 'B(R)2-');
      final atom = editor.molecule.atoms[1]!;
      expect(atom.alias, 'B(R)2');
      expect(atom.charge, -1);
      expect(editor.warnings, isEmpty);
      // A borate's fourth bond, still to be drawn, is a hydrogen until then.
      expect(writeSmiles(editor.expandedMolecule), 'C[BH-]([*:1])[*:1]');
    });

    test('centres free text without bonds as a whole, whatever is lowered '
        'in it', () {
      final editor = Editor();
      click(editor, origin);
      editor.setAtomLabel(0, 'Pol_2x');

      final label = editor.drawing.whereType<LabelOp>().single;
      expect(label.spans, hasLength(3));
      expect(label.centred, isTrue);
      final lefts = spanLefts(label, const [10, 4, 6]);
      expect(lefts.first, closeTo(label.anchor.x - 10, 1e-9));
      expect(lefts.last + 6, closeTo(label.anchor.x + 10, 1e-9));

      // With a bond its first letter is on the atom, where the bond meets
      // it.
      final bonded = chainEnd()..setAtomLabel(1, 'Pol_2x');
      expect(bonded.drawing.whereType<LabelOp>().single.centred, isFalse);
      // A group ChemKova knows keeps the atom it's bonded through there.
      editor.setAtomLabel(0, 'OMe');
      expect(editor.drawing.whereType<LabelOp>().single.centred, isFalse);
    });

    test('free text carries on from the label typed before it, which moves '
        'only once it reads as something', () {
      final editor = chainEnd();
      double leftOf(LabelOp label, String letter) {
        final lefts = spanLefts(label, [
          for (final span in label.spans) editor.spanWidth(span),
        ], widthOf: editor.spanWidth);
        final at = label.spans.indexWhere((span) => span.text.contains(letter));
        final span = label.spans[at];
        return lefts[at] +
            editor.spanWidth(
              span.withText(span.text.substring(0, span.text.indexOf(letter))),
            );
      }

      TypedLabel? shown;
      final palladium = <String, double>{};
      for (final text in [
        'L',
        'L_n',
        'L_nP',
        'L_nPd',
        'L_nPd^',
        'L_nPd^{(',
        'L_nPd^{(0',
        'L_nPd^{(0)',
        'L_nPd^{(0)}',
      ]) {
        final label = editor.labelWhileTyping(1, text, after: shown);
        shown = (text: text, label: label);
        if (text.contains('P')) palladium[text] = leftOf(label, 'P');
      }
      // The P stays where L_n left room for it, moves onto the atom with
      // Pd, and stays there while its state is typed.
      expect(palladium['L_nPd'], isNot(closeTo(palladium['L_nP']!, 1e-6)));
      for (final text in ['L_nPd^', 'L_nPd^{(', 'L_nPd^{(0', 'L_nPd^{(0)']) {
        expect(palladium[text], closeTo(palladium['L_nPd']!, 1e-6));
      }
      expect(palladium['L_nPd^{(0)}'], closeTo(palladium['L_nPd']!, 1e-6));
      // Without the label before it, free text goes by its own rules, as
      // it does once it's applied.
      expect(
        leftOf(editor.labelWhileTyping(1, 'L_nPd^{(0'), 'P'),
        isNot(closeTo(palladium['L_nPd']!, 1e-6)),
      );
      // Text that starts otherwise has nothing to carry on from.
      final other = editor.labelWhileTyping(1, 'Qx', after: shown);
      expect(
        leftOf(other, 'Q'),
        closeTo(leftOf(editor.labelWhileTyping(1, 'Qx'), 'Q'), 1e-6),
      );
    });

    test('keeps free text in braces as typed, drawn without them', () {
      final editor = chainEnd()..setAtomLabel(1, '{co2}');

      expect(editor.molecule.atoms[1]!.alias, '{co2}');
      expect(editor.labelText(1), '{co2}');
      final label = editor.drawing.whereType<LabelOp>().single;
      expect(label.spans.map((span) => (span.text, span.subscript)), [
        ('c', false),
        ('o2', false),
      ]);
      final before = editor.molecule;
      editor.setAtomLabel(1, editor.labelText(1));
      expect(editor.molecule, same(before));
      // Braces around nothing draw nothing, so the atom stays as it was.
      expect(editor.setAtomLabel(1, '{}'), isFalse);
      expect(editor.molecule, same(before));
    });

    test('shows hydrogens fixed at zero as H0', () {
      final editor = chainEnd()..setAtomLabel(1, 'CH0');

      expect(editor.labelText(1), 'CH0');
      final label = editor.drawing.whereType<LabelOp>().single;
      expect(label.spans.map((span) => span.text), ['C']);
    });

    test('changes the element and keeps hydrogens implicit', () {
      final editor = chainEnd();

      expect(editor.setAtomLabel(1, 'o'), isTrue);

      final atom = editor.molecule.atoms[1]!;
      expect(atom.element.symbol, 'O');
      expect(atom.explicitHydrogens, isNull);
      expect(editor.labelText(1), 'O');
    });

    test('keeps typed hydrogens that match the element implicit', () {
      final editor = chainEnd();

      editor.setAtomLabel(1, 'NH2');

      expect(editor.molecule.atoms[1]!.explicitHydrogens, isNull);
    });

    test('fixes typed hydrogens that differ from the element', () {
      final editor = chainEnd();

      editor.setAtomLabel(1, 'CH2');

      expect(editor.molecule.atoms[1]!.explicitHydrogens, 2);
      expect(editor.labelText(1), 'CH2');
    });

    test('keeps a carbon with typed hydrogens labelled and warns', () {
      final editor = chainEnd();

      editor.setAtomLabel(1, 'CH2');

      final label = editor.drawing.whereType<LabelOp>().single;
      expect(label.spans.map((span) => span.text), ['C', 'H', '2']);
      // Drawing on could give it its bonds, so the warning waits.
      expect(editor.warnings, isEmpty);
      editor.settleWarnings();
      expect(editor.drawing.whereType<ValenceWarningOp>(), hasLength(1));
      expect(editor.warnings.single.atomId, 1);
    });

    test('hides warning circles when warnings are off', () {
      final editor = chainEnd()
        ..setAtomLabel(1, 'CH2')
        ..settleWarnings();

      editor.showWarnings = false;

      expect(editor.drawing.whereType<ValenceWarningOp>(), isEmpty);
      expect(editor.warnings, isEmpty);
    });

    test('shows warnings about exports by their own setting', () {
      final editor = chainEnd()..setAtomLabel(1, 'Pol');
      expect(editor.warnings.single.aboutExports, isTrue);

      editor.showWarnings = false;
      expect(editor.warnings, hasLength(1));
      expect(editor.drawing.whereType<ValenceWarningOp>(), hasLength(1));

      editor
        ..showWarnings = true
        ..showExportWarnings = false;
      expect(editor.warnings, isEmpty);
      expect(editor.drawing.whereType<ValenceWarningOp>(), isEmpty);
      editor.hover(editor.pagePositionOf(1));
      expect(editor.hoveredWarnings, isNull);
      expect(editor.exportWarnings.single, startsWith('"Pol" isn\'t'));
    });

    test('explains the warning of the atom under the pointer', () {
      final editor = chainEnd()
        ..setAtomLabel(1, 'CH2')
        ..settleWarnings();

      editor.hover(editor.pagePositionOf(0));
      expect(editor.hoveredWarnings, isNull);

      editor.hover(editor.pagePositionOf(1));
      final hovered = editor.hoveredWarnings!;
      expect(hovered.warnings.single.atomId, 1);
      expect(hovered.anchor.x, editor.pagePositionOf(1).x);
      expect(hovered.anchor.y, editor.pagePositionOf(1).y);
      expect(hovered.onAtom, isTrue);

      editor.showWarnings = false;
      expect(editor.hoveredWarnings, isNull);
    });

    test('explains the warning of a wedge under the pointer', () {
      Atom at(String symbol, double x, double y) =>
          Atom(ChemicalElement.parse(symbol), position: Point2(x, y));
      // Two Cl make the wedge's atom no stereocentre.
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: at('C', 0, 0),
                1: at('Cl', 0, 1.5),
                2: at('Cl', -1.3, -0.75),
                3: at('Br', 1.3, -0.75),
              },
              bonds: {
                0: const Bond(0, 1, stereo: BondStereo.wedge),
                1: const Bond(0, 2),
                2: const Bond(0, 3),
              },
            ),
          ),
        );

      editor.hover(editor.pageMidpointOf(1));
      expect(editor.hoveredWarnings, isNull);

      editor.hover(editor.pageMidpointOf(0));
      final hovered = editor.hoveredWarnings!;
      expect(hovered.warnings.single.bondIds, [0]);
      expect(hovered.onAtom, isFalse);
      // Cl is above C, so a card above the bond clears Cl's end.
      expect(hovered.anchor.y, editor.pagePositionOf(0).y);
      expect(hovered.top, editor.pagePositionOf(1).y);
    });

    test('leaves the drawing untouched for an unchanged label', () {
      final editor = chainEnd();
      final before = editor.molecule;

      expect(editor.setAtomLabel(1, 'CH3'), isTrue);

      expect(editor.molecule, same(before));
    });

    test('rejects empty text', () {
      final editor = chainEnd();
      final before = editor.molecule;

      expect(editor.setAtomLabel(1, '  '), isFalse);

      expect(editor.molecule, same(before));
    });

    test('keeps other text as an alias and warns about it', () {
      final editor = chainEnd();

      expect(editor.setAtomLabel(1, 'COQ'), isTrue);

      final atom = editor.molecule.atoms[1]!;
      expect(atom.alias, 'COQ');
      expect(atom.element.symbol, 'C');
      expect(editor.labelText(1), 'COQ');
      expect(editor.labelLead(1), 'C');
      final label = editor.drawing.whereType<LabelOp>().single;
      expect(label.spans.map((span) => span.text), ['C', 'OQ']);
      editor.settleWarnings();
      expect(editor.warnings.single.atomId, 1);
    });

    test('gives hydrogens first when the label draws them first', () {
      final editor = chainEnd();

      editor.setAtomLabel(0, 'CH2');

      expect(editor.labelText(0), 'CH2');
      final before = editor.molecule;
      expect(editor.setAtomLabel(0, 'H2C'), isTrue);
      expect(editor.molecule, same(before));
    });

    test('keeps H2O on an atom without bonds as typed', () {
      final editor = Editor();
      click(editor, origin);

      editor.setAtomLabel(0, 'H2O');
      expect(editor.molecule.atoms[0]!.hydrogensFirst, isTrue);
      // Its text writes no hydrogens, so it says no side for them.
      expect(editor.labelText(0), 'O');
      final water = editor.molecule;
      editor.setAtomLabel(0, editor.labelText(0));
      expect(editor.molecule, same(water));
      editor.setAtomLabel(0, 'OH2');
      expect(editor.molecule.atoms[0]!.hydrogensFirst, isFalse);
      editor.setAtomLabel(0, 'H3O');
      expect(editor.labelText(0), 'H3O');
    });

    test('keeps the typed side of the hydrogens where bonds decide it', () {
      final editor = chainEnd()..setAtomLabel(0, 'O');
      final before = editor.molecule;

      editor.setAtomLabel(0, 'OH');

      expect(editor.labelText(0), 'O');
      expect(editor.molecule, same(before));
    });

    test('Ac, Pr and Ts are groups rather than elements', () {
      final editor = chainEnd()..setAtomLabel(1, 'Ac');

      expect(editor.molecule.atoms[1]!.alias, 'Ac');
      expect(editor.warnings, isEmpty);
      expect(writeSmiles(expandAbbreviations(editor.molecule)), 'CC(=O)C');
      expect(editor.isGroupLabel('Pr'), isTrue);
      expect(editor.isGroupLabel('Ts'), isTrue);
    });

    test('R, X and Ar are placeholders, in any case', () {
      final editor = chainEnd();
      for (final (typed, alias) in [
        ('r', 'R'),
        ('R^1', 'R^1'),
        ('r^2', 'R^2'),
        ('R1', 'R'),
        ('r2', 'R_2'),
        ("R'", "R'"),
        ('x', 'X'),
        ('Ar', 'Ar'),
        ('ar', 'Ar'),
      ]) {
        editor.setAtomLabel(1, typed);
        expect(editor.molecule.atoms[1]!.alias, alias, reason: typed);
        expect(editor.warnings, isEmpty, reason: typed);
      }
      expect(writeSmiles(editor.molecule), 'C*');
      editor.setAtomLabel(1, 'R^1');
      expect(writeSmiles(editor.molecule), 'C[*:1]');
    });

    test('Ar switches to argon like Ac', () {
      final editor = chainEnd()..setAtomLabel(1, 'Ar');
      editor.setLabelReading(1, 'Ar', element: true);
      expect(editor.molecule.atoms[1]!.alias, isNull);
      expect(editor.molecule.atoms[1]!.element.symbol, 'Ar');
    });

    test('placeholders may have any number of bonds', () {
      final editor = chainEnd();
      click(editor, editor.molecule.atoms[1]!.position);
      editor.setAtomLabel(1, 'R^1');
      expect(editor.warnings, isEmpty);
      editor.setAtomLabel(1, 'X');
      expect(editor.warnings, isEmpty);
    });

    test('the popup\'s reading makes Ac the element, and it stays so', () {
      final editor = chainEnd()..setAtomLabel(1, 'Ac');

      editor.setLabelReading(1, 'Ac', element: true);
      expect(editor.molecule.atoms[1]!.alias, isNull);
      expect(editor.molecule.atoms[1]!.element.symbol, 'Ac');
      expect(editor.isGroupLabel('Ac', atomId: 1), isFalse);
      // Applying the label again, as Enter does, keeps the element.
      editor.setAtomLabel(1, 'Ac');
      expect(editor.molecule.atoms[1]!.alias, isNull);

      editor.setLabelReading(1, 'Ac', element: false);
      expect(editor.molecule.atoms[1]!.alias, 'Ac');
      editor.undo();
      expect(editor.molecule.atoms[1]!.element.symbol, 'Ac');
    });

    test('a link in a chain moves what comes after along by its label', () {
      final carbon = ChemicalElement.parse('C');
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon, position: const Point2(-1.299, 0.75)),
                1: Atom(carbon),
                2: Atom(carbon, position: const Point2(1.299, 0.75)),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
            ),
          ),
        );

      editor.setAtomLabel(1, 'CO2');
      final moved = editor.molecule.atoms[2]!.position;
      expect(moved.x, greaterThan(1.299));
      expect(moved.y, 0.75);
      expect(editor.molecule.atoms[0]!.position.x, -1.299);

      // An element moves it back.
      editor.setAtomLabel(1, 'C');
      expect(editor.molecule.atoms[2]!.position.x, closeTo(1.299, 1e-9));
    });

    test('any label moves a bond past its end along, as COOH does', () {
      final carbon = ChemicalElement.parse('C');
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon, position: const Point2(-1.299, 0.75)),
                1: Atom(carbon),
                2: Atom(carbon, position: const Point2(1.299, 0.75)),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
            ),
          ),
        );

      editor.setAtomLabel(1, 'COOH');
      final moved = editor.molecule.atoms[2]!.position.x;
      // Past the whole label, which still reads COOH, not HOOC.
      expect(moved, greaterThan(1.299 + 1.5));
      expect(editor.labelLead(1), 'C');
      editor.setAtomLabel(1, 'C');
      expect(editor.molecule.atoms[2]!.position.x, closeTo(1.299, 1e-9));
    });

    test('a bond drawn off to the left of HOOC turns it to COOH and moves '
        'it back with the new atom, as if drawn from there on', () {
      final carbon = ChemicalElement.parse('C');
      for (final label in ['COOH', 'CO2Me', 'OMe', 'CO2']) {
        for (final to in const [Point2(-1.299, -0.75), Point2(-1.299, 0.75)]) {
          final editor = Editor()
            ..load(
              Document(
                molecule: Molecule(
                  atoms: {
                    0: Atom(carbon, alias: label),
                    1: Atom(carbon, position: const Point2(1.299, -0.75)),
                    2: Atom(carbon, position: const Point2(2.598, 0)),
                  },
                  bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
                ),
              ),
            );
          final lead = editor.labelLead(0);
          drag(editor, origin, to);

          final reason = '$label $to';
          // Read as typed now, from the atom on, up to the bond it had.
          expect(
            fullLabel(editor.molecule, 0).spans.map((s) => s.text).join(),
            startsWith(lead),
            reason: '$label $to',
          );
          expect(farBond(editor.molecule, 0), 0, reason: reason);
          final offset = pageShiftToModel(
            Point2(farLabelOffset(editor.molecule, 0, editor.spanWidth), 0),
          ).x;
          expect(offset, greaterThan(0.5), reason: reason);
          final at = positionOf(editor, 0);
          expect(at.x, closeTo(-offset, 1e-9), reason: reason);
          expect(at.y, closeTo(0, 1e-9), reason: reason);
          final drawn = positionOf(editor, 3) - at;
          expect(drawn.x, closeTo(to.x, 1e-3), reason: reason);
          expect(drawn.y, closeTo(to.y, 1e-3), reason: reason);
          // What was there stays, a bond's length from the far letter.
          expectPoint(positionOf(editor, 1), const Point2(1.299, -0.75));
          expectPoint(positionOf(editor, 2), const Point2(2.598, 0));
          // At the far letter, or as near a count such as the 2 of CO₂ as
          // the margin from the digit itself allows.
          final (from, _) = bondEnds(editor.molecule, 0, editor.spanWidth);
          expect(from.x, closeTo(0, 1), reason: reason);

          editor.undo();
          expectPoint(positionOf(editor, 0), origin);
        }
      }
    });

    test('a link with both bonds on one side, as CH(CO2Na) or CO2, moves '
        'nothing and shows both alike', () {
      final carbon = ChemicalElement.parse('C');
      for (final label in ['CH(CO2Na)', 'NMe', 'CO2']) {
        final editor = Editor()
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: Atom(carbon),
                  1: Atom(
                    carbon,
                    alias: 'R',
                    position: const Point2(-1.299, 0.75),
                  ),
                  2: Atom(
                    carbon,
                    alias: 'R',
                    position: const Point2(-1.299, -0.75),
                  ),
                },
                bonds: {0: const Bond(0, 1), 1: const Bond(0, 2)},
              ),
            ),
          );

        editor.setAtomLabel(0, label);
        expectPoint(positionOf(editor, 1), const Point2(-1.299, 0.75));
        expectPoint(positionOf(editor, 2), const Point2(-1.299, -0.75));
        double shown(int bondId) {
          final (from, to) = visibleBondEnds(
            editor.molecule,
            bondId,
            editor.spanWidth,
          );
          return from.distanceTo(to);
        }

        expect(shown(1), closeTo(shown(0), 1e-6), reason: label);
      }
    });

    test('a chain drawn on past a link zigzags from its bond as drawn', () {
      final carbon = ChemicalElement.parse('C');
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(
                  carbon,
                  position: unitAt(5 * math.pi / 6) * modelBondLength,
                ),
                1: Atom(carbon),
                2: Atom(
                  carbon,
                  position: unitAt(math.pi / 6) * modelBondLength,
                ),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
            ),
          ),
        );
      editor.setAtomLabel(1, 'CO2');
      final onward = positionOf(editor, 2);

      // From the O of CO₂ the onward bond goes up at 30°, so the next one
      // goes down at 30°, not 120° from the line to the C.
      click(editor, onward);
      final next = editor.molecule.atoms.keys.reduce(math.max);
      expectPoint(
        positionOf(editor, next) - onward,
        unitAt(-math.pi / 6) * modelBondLength,
      );
    });

    test('a steep bond past a link moves nothing, typed, drawn or turned', () {
      final carbon = ChemicalElement.parse('C');
      final steep = unitAt(5 * math.pi / 12) * modelBondLength;
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(
                  carbon,
                  position: unitAt(7 * math.pi / 6) * modelBondLength,
                ),
                1: Atom(carbon),
                2: Atom(carbon, position: steep),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
            ),
          ),
        );
      double shown(int bondId) {
        final (from, to) = visibleBondEnds(
          editor.molecule,
          bondId,
          editor.spanWidth,
        );
        return from.distanceTo(to);
      }

      // At 75° it doesn't get past the O of CO₂, so it's drawn from the C,
      // as long as the other bond.
      editor.setAtomLabel(1, 'CO2');
      expectPoint(positionOf(editor, 2), steep);
      expect(shown(1), closeTo(shown(0), 1e-6));

      // Turned a step and back, nothing has grown.
      void turn(double angle) {
        editor.selectAll();
        final handle = editor.drawing.whereType<RotationHandleOp>().single;
        final (:topLeft, :bottomRight) = editor.selectionBounds!;
        final centre = pageToModel((topLeft + bottomRight) * 0.5);
        final start = (pageToModel(handle.centre) - centre).angle;
        final to = modelToPage(centre + unitAt(start - angle) * 3);
        editor
          ..press(handle.centre)
          ..move(to)
          ..release(to)
          ..clearSelection();
      }

      turn(math.pi / 12);
      turn(-math.pi / 12);
      expect(
        positionOf(editor, 2).distanceTo(positionOf(editor, 1)),
        closeTo(modelBondLength, 1e-6),
      );

      // Drawn steeply from the label, the new bond keeps the ACS length.
      final drawn = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(
                  carbon,
                  position: unitAt(7 * math.pi / 6) * modelBondLength,
                ),
                1: Atom(carbon, alias: 'CO2'),
              },
              bonds: {0: const Bond(0, 1)},
            ),
          ),
        );
      drag(drawn, origin, steep);
      final added = drawn.molecule.atoms.keys.reduce(math.max);
      expectPoint(positionOf(drawn, added), steep);
    });

    test('turning a link keeps its bonds as long as they show', () {
      final carbon = ChemicalElement.parse('C');
      Editor zigzag(String label) => Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(
                  carbon,
                  position: unitAt(5 * math.pi / 6) * modelBondLength,
                ),
                1: Atom(carbon),
                2: Atom(
                  carbon,
                  position: unitAt(math.pi / 6) * modelBondLength,
                ),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
            ),
          ),
        )
        ..setAtomLabel(1, label);
      double shown(Editor editor, int bondId) {
        final (from, to) = visibleBondEnds(
          editor.molecule,
          bondId,
          editor.spanWidth,
        );
        return from.distanceTo(to);
      }

      void turn(Editor editor, double angle) {
        final handle = editor.drawing.whereType<RotationHandleOp>().single;
        final (:topLeft, :bottomRight) = editor.selectionBounds!;
        final centre = pageToModel((topLeft + bottomRight) * 0.5);
        final start = (pageToModel(handle.centre) - centre).angle;
        final to = modelToPage(centre + unitAt(start - angle) * 3);
        editor
          ..press(handle.centre)
          ..move(to)
          ..release(to);
      }

      for (final label in ['CO2', 'COOH', 'CH(CO2Na)']) {
        // As unturned, where a far bond from the ) of CH(CO2Na) keeps the
        // bracket's margin, and one from the 2 of CO₂ the digit's: going
        // up, away from the low digit, more of it shows than going down
        // past it.
        final unturned = zigzag(label);
        final usual = [shown(unturned, 0), shown(unturned, 1)];
        final least = usual.reduce(math.min) - 0.7;
        final most = usual.reduce(math.max) + 0.7;
        for (final angle in [math.pi / 3, math.pi / 2, math.pi]) {
          final editor = zigzag(label)..selectAll();
          turn(editor, angle);
          for (final bondId in [0, 1]) {
            final length = shown(editor, bondId);
            expect(
              length,
              inInclusiveRange(least, most),
              reason: '$label turned by $angle, bond $bondId',
            );
          }
        }
      }

      // Only what's turned moves: the bond to an atom left out stretches.
      final part = zigzag('CO2')..select(atoms: {1, 2});
      final left = positionOf(part, 0);
      turn(part, math.pi / 2);
      expectPoint(positionOf(part, 0), left);
    });

    group('a metal written with its ligands or state', () {
      final carbon = ChemicalElement.parse('C');

      /// The metal [label] at the origin, bonded to an atom at each of
      /// [neighbours], labelled with [labels] where given.
      Editor metal(
        String label,
        List<Point2> neighbours, {
        List<String?> labels = const [],
      }) => Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon, alias: label),
                for (final (i, at) in neighbours.indexed)
                  i + 1: Atom(
                    carbon,
                    position: at,
                    alias: i < labels.length ? labels[i] : null,
                  ),
              },
              bonds: {
                for (var i = 0; i < neighbours.length; i++) i: Bond(0, i + 1),
              },
            ),
          ),
        );

      List<String> written(Editor editor) => [
        for (final span in fullLabel(editor.molecule, 0).spans) span.text,
      ];

      (Point2, Point2) drawn(Editor editor, int bondId) =>
          visibleBondEnds(editor.molecule, bondId, editor.spanWidth);

      test('has bonds that mirror each other point at its symbol at mirrored '
          'angles, each stopping at the letters it passes', () {
        final editor = metal(
          'L_{(n-1)}Pd^{(II)}',
          const [Point2(2.1, 1.2), Point2(2.1, -1.2)],
          labels: ['R^1', 'R^2'],
        );
        final at = modelToPage(origin);
        final (upFrom, upTo) = drawn(editor, 0);
        final (downFrom, downTo) = drawn(editor, 1);

        // Only the upper one passes the raised state, so the lower one runs
        // on to the d, rather than stopping in the white below the state.
        expect(
          downFrom.distanceTo(at),
          lessThan(upFrom.distanceTo(at) - 2),
        );
        expect(upTo.x, closeTo(downTo.x, 1e-9));
        expect(upTo.y - at.y, closeTo(at.y - downTo.y, 1e-9));
        for (final (from, to, other) in [
          (upFrom, upTo, modelToPage(const Point2(2.1, 1.2))),
          (downFrom, downTo, modelToPage(const Point2(2.1, -1.2))),
        ]) {
          expect((to - from).unit.cross((other - at).unit), closeTo(0, 1e-9));
          expect((from - at).unit.cross((other - at).unit), closeTo(0, 1e-9));
        }
      });

      test('a labelled atom dragged onto its labelled neighbour, before '
          'they merge, still draws', () {
        for (final label in ['L_nPd^{(II)}', 'B(R)2', 'OMe']) {
          final editor = metal(
            label,
            const [Point2(-1.5, 0), Point2(0, -1.5)],
            labels: ['RO', 'OR'],
          );
          editor.select(atoms: {1});
          editor
            ..press(modelToPage(const Point2(-1.5, 0)))
            ..move(modelToPage(origin));

          final drawing = editor.drawing;
          expect(
            drawing.whereType<LabelOp>().where(
              (op) => op.anchor.distanceTo(modelToPage(origin)) < 1e-6,
            ),
            hasLength(2),
            reason: label,
          );
          for (final line in drawing.whereType<LineOp>()) {
            for (final value in [
              line.from.x,
              line.from.y,
              line.to.x,
              line.to.y,
            ]) {
              expect(value.isFinite, isTrue, reason: label);
            }
          }
        }
      });

      test('keeps a bond as it is while the atom of another moves', () {
        final editor = metal('L_{(n-1)}Pd^{(II)}', const [
          Point2(2.1, 1.2),
          Point2(2.1, -1.2),
        ]);
        final before = drawn(editor, 1);

        // Past the other bond's angle either way, and in and out, which
        // made the other bond the one leaving from the label's last letter.
        for (final to in const [
          Point2(2.3, 0.4),
          Point2(1.2, 2.1),
          Point2(3.5, 2),
          Point2(1.3, 0.75),
        ]) {
          editor.select(atoms: {1});
          editor.snaps = false;
          drag(editor, positionOf(editor, 1), to);
          expectPoint(positionOf(editor, 1), to);
          final after = drawn(editor, 1);
          expectPoint(after.$1, before.$1);
          expectPoint(after.$2, before.$2);
        }
      });

      test('writes its ligands on the side away from its bonds, and as '
          'typed where they leave it open', () {
        const typed = ['L', 'n', 'Pd', '(II)'];
        const after = ['Pd', '(II)', 'L', 'n'];
        for (final (neighbours, spans) in [
          (const <Point2>[], typed),
          (const [Point2(1.5, 0)], typed),
          (const [Point2(1.3, 0.75), Point2(1.3, -0.75)], typed),
          (const [Point2(-1.5, 0)], after),
          (const [Point2(-1.3, 0.75), Point2(-1.3, -0.75)], after),
          (const [Point2(0, 1.5)], typed),
          (const [Point2(-1.5, 0), Point2(1.5, 0)], typed),
        ]) {
          final editor = metal('L_nPd^{(II)}', neighbours);
          expect(written(editor), spans, reason: '$neighbours');
          expect(editor.labelLead(0), 'Pd', reason: '$neighbours');
        }
        expect(written(metal('[L_2Ni^0]', const [Point2(-1.5, 0)])), [
          '[',
          'Ni',
          '0',
          'L',
          '2',
          ']',
        ]);
      });

      test('gives a bond drawn from it only what is missing for it to show, '
          'and bonds that mirror each other the same, whichever is drawn '
          'first', () {
        double shown(Editor editor, int bondId) {
          final (from, to) = visibleBondEnds(
            editor.molecule,
            bondId,
            editor.spanWidth,
          );
          return to.distanceTo(from);
        }

        for (final first in const [0.75, -0.75]) {
          final editor = metal('L_nPd^{(II)}', const []);
          drag(editor, origin, Point2(1.299, first));
          final alone = positionOf(editor, 1);
          // Alone, a bond is as long as it needs itself: past the raised
          // state more than below it.
          expect(shown(editor, 0), greaterThan(minShownBond - 1e-6));
          drag(editor, origin, Point2(1.299, -first));
          final one = positionOf(editor, 1);
          final other = positionOf(editor, 2);

          expect(one.x, closeTo(other.x, 1e-6));
          expect(one.y, closeTo(-other.y, 1e-6));
          expect(one.y / one.x, closeTo(first / 1.299, 1e-3));
          expect(one.length, greaterThanOrEqualTo(alone.length - 1e-9));
          // The one past the state shows the least a bond does, and no
          // more.
          final past = first > 0 ? 0 : 1;
          expect(shown(editor, past), closeTo(minShownBond, 0.01));
          expect(shown(editor, 1 - past), greaterThan(minShownBond));
        }

        final editor = metal('L_nPd^{(II)}', const []);

        // Straight up it only passes the symbol, as from any other label.
        drag(editor, origin, const Point2(0, 1.5));
        expectPoint(positionOf(editor, 1), const Point2(0, 1.5));
      });

      test('shows a bond dragged from it, or from COOH or CO₂, as it is '
          'once dropped', () {
        List<String> lines(Editor editor) => [
          for (final op in editor.drawing.whereType<LineOp>())
            '${op.from.x.toStringAsFixed(6)} ${op.from.y.toStringAsFixed(6)} '
                '${op.to.x.toStringAsFixed(6)} ${op.to.y.toStringAsFixed(6)}',
        ];

        for (final label in ['L_nPd^{(II)}', 'COOH', 'CO2']) {
          for (final to in const [Point2(1.299, 0.75), Point2(1.5, 0)]) {
            final editor = metal(label, const [Point2(-1.299, 0.75)]);
            editor
              ..press(modelToPage(origin))
              ..move(modelToPage(to));
            final dragged = lines(editor);
            editor.release(modelToPage(to));

            expect(dragged, hasLength(2), reason: '$label $to');
            expect(dragged, lines(editor), reason: '$label $to');
            expect(
              positionOf(editor, 2).x,
              greaterThan(to.x + 0.2),
              reason: '$label $to',
            );
          }
        }
      });

      test('typed onto an atom, moves what is beyond each bond out along '
          'it, and an element moves it back', () {
        final editor = Editor()
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: Atom(carbon),
                  1: Atom(carbon, position: const Point2(1.299, 0.75)),
                  2: Atom(carbon, position: const Point2(1.299, -0.75)),
                },
                bonds: {0: const Bond(0, 1), 1: const Bond(0, 2)},
              ),
            ),
          );

        editor.setAtomLabel(0, '[Pd^{II}]');
        expect(editor.molecule.atoms[0]!.alias, '[Pd^{II}]');
        expect(editor.labelLead(0), 'Pd');
        final up = positionOf(editor, 1);
        final down = positionOf(editor, 2);
        expect(up.x, greaterThan(1.299));
        expect(up.y / up.x, closeTo(0.75 / 1.299, 1e-3));
        expect(down.x, closeTo(up.x, 1e-9));
        expect(down.y, closeTo(-up.y, 1e-9));
        expectPoint(positionOf(editor, 0), origin);

        editor.setAtomLabel(0, 'C');
        expect(positionOf(editor, 1).x, closeTo(1.299, 1e-9));
        expect(positionOf(editor, 1).y, closeTo(0.75, 1e-9));
        expect(positionOf(editor, 2).y, closeTo(-0.75, 1e-9));
      });

      test('snaps an atom moved beside it to the length a bond drawn there '
          'gets', () {
        final editor = metal('L_nPd^{(II)}', const [Point2(3, 0.2)]);
        editor.select(atoms: {1});
        drag(editor, positionOf(editor, 1), const Point2(1.6, 0.85));

        final at = positionOf(editor, 1);
        // The nearest 15° step, 30°.
        expect(at.y / at.x, closeTo(math.tan(math.pi / 6), 1e-6));
        final room = crowdedRoom(
          editor.molecule,
          0,
          0,
          modelToPage(at) - modelToPage(origin),
          editor.spanWidth,
        );
        expect(room, greaterThan(1));
        expect(
          modelToPage(at).distanceTo(modelToPage(origin)),
          closeTo(AcsStyle.bondLength + room, 1e-6),
        );
      });
    });

    test('an atom moved beside a metal written with its ligands snaps to '
        'steps from the page, not from another bond placed a little off', () {
      final carbon = ChemicalElement.parse('C');
      // The lower bond at −28°, from which 60° would be 32°.
      final lower = Point2(
        2.3 * math.cos(-28 * math.pi / 180),
        2.3 * math.sin(-28 * math.pi / 180),
      );
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon, alias: 'L_nPd^{(II)}'),
                1: Atom(carbon, position: const Point2(3.5, 0.4)),
                2: Atom(carbon, position: lower),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(0, 2)},
            ),
          ),
        );
      editor.select(atoms: {1});
      drag(editor, positionOf(editor, 1), const Point2(2.05, 1.2));
      final upper = positionOf(editor, 1);
      expect(upper.y / upper.x, closeTo(math.tan(math.pi / 6), 1e-6));

      editor.select(atoms: {2});
      drag(editor, positionOf(editor, 2), const Point2(3.5, -0.4));
      editor.select(atoms: {2});
      drag(editor, positionOf(editor, 2), const Point2(2.05, -1.2));

      expect(positionOf(editor, 2).x, closeTo(upper.x, 1e-9));
      expect(positionOf(editor, 2).y, closeTo(-upper.y, 1e-9));
    });

    test('a bond between labels shows at least as much as one straight up '
        'between two single letters, typed or snapped, and a bare end '
        'keeps the ACS length', () {
      double shown(Editor editor, int bondId) {
        final (from, to) = visibleBondEnds(
          editor.molecule,
          bondId,
          editor.spanWidth,
        );
        final bond = editor.molecule.bonds[bondId]!;
        final along =
            modelToPage(positionOf(editor, bond.end)) -
            modelToPage(positionOf(editor, bond.begin));
        return (to - from).dot(along.unit);
      }

      const ends = [
        Point2(1.5, 0),
        Point2(-1.5, 0),
        Point2(0, 1.5),
        Point2(0, -1.5),
        Point2(1.299038105676658, 0.75),
      ];
      for (final (centre, outer) in [('Os', 'O'), ('Mn', 'O'), ('Rh', 'Cl')]) {
        final editor = Editor()
          ..load(
            Document(
              molecule: Molecule(
                atoms: {0: Atom(ChemicalElement.parse(centre))},
              ),
            ),
          );
        for (final end in ends) {
          drag(editor, origin, end);
        }
        // Bare carbons at first, which leave plenty of each bond.
        for (final (i, end) in ends.indexed) {
          expectPoint(positionOf(editor, i + 1), end);
        }
        for (var i = 1; i <= ends.length; i++) {
          editor.setAtomLabel(i, outer);
        }
        for (final (i, end) in ends.indexed) {
          final reason = '$centre-$outer $end';
          expect(
            shown(editor, i),
            greaterThanOrEqualTo(minShownBond - 1e-6),
            reason: reason,
          );
          final at = positionOf(editor, i + 1);
          expect(at.cross(end), closeTo(0, 1e-9), reason: reason);
        }
        // Up and down already show that much, sideways not.
        expectPoint(positionOf(editor, 3), const Point2(0, 1.5));
        expectPoint(positionOf(editor, 4), const Point2(0, -1.5));
        expect(shown(editor, 0), closeTo(minShownBond, 1e-6));
        expect(positionOf(editor, 1).x, greaterThan(1.5 + 0.2));
        expect(
          positionOf(editor, 2).x,
          closeTo(-positionOf(editor, 1).x, 1e-9),
        );

        // Back to a bare carbon, the bond is as long as before.
        editor.setAtomLabel(1, 'C');
        expectPoint(positionOf(editor, 1), const Point2(1.5, 0));
      }

      for (final (centre, outer) in [('C', 'Cl'), ('O', 'O'), ('S', 'O')]) {
        final editor = Editor()
          ..load(
            Document(
              molecule: Molecule(
                atoms: {0: Atom(ChemicalElement.parse(centre))},
              ),
            ),
          );
        drag(editor, origin, const Point2(1.5, 0));
        editor.setAtomLabel(1, outer);
        expectPoint(positionOf(editor, 1), const Point2(1.5, 0));
      }

      final carbon = ChemicalElement.parse('C');
      // Cl moved beside Rh snaps as far out as a typed one goes, past the
      // h of an Rh that's written between its bonds.
      Editor beside(bool between) => Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(ChemicalElement.parse('Rh')),
                1: Atom(
                  ChemicalElement.parse('Cl'),
                  position: const Point2(4, 1),
                ),
                if (between) 2: Atom(carbon, position: const Point2(-1.5, 0)),
              },
              bonds: {
                0: const Bond(0, 1),
                if (between) 1: const Bond(0, 2),
              },
            ),
          ),
        )
        ..select(atoms: {1});
      final snapped = beside(true);
      drag(snapped, const Point2(4, 1), const Point2(1.9, 0.1));
      expect(positionOf(snapped, 1).y, closeTo(0, 1e-9));
      expect(shown(snapped, 0), closeTo(minShownBond, 1e-6));

      // With that bond alone, the h is on the atom and the C of Cl on
      // its own, so the bond shows enough at the ACS length.
      final alone = beside(false);
      drag(alone, const Point2(4, 1), const Point2(1.6, 0.1));
      expectPoint(positionOf(alone, 1), const Point2(1.5, 0));
      expect(shown(alone, 0), greaterThan(minShownBond));
    });

    test('bonds that mirror each other left to right get the same room too, '
        'so four O atoms round a metal with its state make an even X, '
        'whichever is drawn first', () {
      const ends = [
        Point2(1.299, 0.75),
        Point2(-1.299, 0.75),
        Point2(-1.299, -0.75),
        Point2(1.299, -0.75),
      ];
      for (final label in ['Pd^{(II)}', 'L_nPd^{(II)}']) {
        for (final order in const [
          [0, 1, 2, 3],
          [2, 0, 3, 1],
        ]) {
          final editor = Editor()
            ..spanWidth = arialWidth
            ..load(
              Document(
                molecule: Molecule(
                  atoms: {
                    0: Atom(ChemicalElement.parse('C'), alias: label),
                  },
                ),
              ),
            );
          // The first O typed moves the metal rather than itself.
          for (final (i, index) in order.indexed) {
            final metal = positionOf(editor, 0);
            drag(editor, metal, metal + ends[index]);
            editor.setAtomLabel(i + 1, 'O');
          }
          final metal = positionOf(editor, 0);
          final lengths = [
            for (var i = 1; i <= 4; i++)
              (positionOf(editor, i) - metal).length,
          ];
          final reason = '$label $order $lengths';
          for (final length in lengths) {
            expect(length, closeTo(lengths.first, 1e-6), reason: reason);
          }
          // Longer than the ACS length, as the state hides the bond past
          // it, and at the angles drawn.
          expect(lengths.first, greaterThan(1.5 + 0.3), reason: reason);
          for (final (i, index) in order.indexed) {
            final at = positionOf(editor, i + 1) - metal;
            expect(at.cross(ends[index]), closeTo(0, 1e-3), reason: reason);
          }
        }
      }
    });

    test('an atom dragged to where its bond mirrors another lengthens that '
        'one too, and a bond gives back what it got when the bond it '
        'mirrored is deleted or dragged away', () {
      const upLeft = Point2(-1.299, 0.75);
      const downLeft = Point2(-1.299, -0.75);
      Editor palladium(List<Point2> ends) {
        final editor = Editor()
          ..spanWidth = arialWidth
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: Atom(ChemicalElement.parse('C'), alias: 'Pd^{(II)}'),
                },
              ),
            ),
          );
        for (final (i, end) in ends.indexed) {
          final metal = positionOf(editor, 0);
          drag(editor, metal, metal + end);
          editor.setAtomLabel(i + 1, 'O');
        }
        return editor;
      }

      double lengthOf(Editor editor, int id) =>
          (positionOf(editor, id) - positionOf(editor, 0)).length;

      final editor = palladium(const [upLeft, downLeft, Point2(1.5, 0)]);
      final alone = lengthOf(editor, 1);
      expect(lengthOf(editor, 2), closeTo(alone, 1e-6));

      // To the upper right, past the state, where it mirrors both.
      editor.select(atoms: {3});
      drag(
        editor,
        positionOf(editor, 3),
        positionOf(editor, 0) + const Point2(1.299, 0.75) * 1.3,
      );
      final mirrored = lengthOf(editor, 3);
      expect(mirrored, greaterThan(alone + 0.3));
      expect(lengthOf(editor, 1), closeTo(mirrored, 1e-6));
      expect(lengthOf(editor, 2), closeTo(mirrored, 1e-6));
      expect(
        (positionOf(editor, 1) - positionOf(editor, 0)).cross(upLeft),
        closeTo(0, 1e-3),
      );

      editor.undo();
      expect(lengthOf(editor, 1), closeTo(alone, 1e-6));
      editor.redo();
      expect(lengthOf(editor, 1), closeTo(mirrored, 1e-6));

      // With bonds to the left only, the P sits on the atom, and they
      // need no more than the ACS length.
      editor.deleteAtom(3);
      final leftOnly = lengthOf(palladium(const [upLeft, downLeft]), 1);
      expect(lengthOf(editor, 1), closeTo(leftOnly, 1e-6));
      expect(lengthOf(editor, 2), closeTo(leftOnly, 1e-6));

      // A bond drawn longer by hand keeps what it has beyond that.
      final byHand = palladium(const [upLeft, Point2(1.299, 0.75)]);
      final both = lengthOf(byHand, 1);
      byHand.load(
        Document(
          molecule: byHand.molecule.replaceAtoms({
            1: byHand.molecule.atoms[1]!.movedTo(
              positionOf(byHand, 0) + upLeft * 3,
            ),
          }),
        ),
      );
      byHand.deleteAtom(2);
      final single = lengthOf(palladium(const [upLeft]), 1);
      expect(lengthOf(byHand, 1), closeTo(4.5 - (both - single), 1e-3));

      // With Shift held nothing else moves.
      final held = palladium(const [upLeft, downLeft, Point2(1.5, 0)]);
      final kept = positionOf(held, 1);
      held
        ..select(atoms: {3})
        ..snaps = false;
      drag(
        held,
        positionOf(held, 3),
        positionOf(held, 0) + const Point2(1.299, 0.75) * 1.3,
      );
      expectPoint(positionOf(held, 1), kept);
    });

    test('mirrored bonds between labels get the same room, though one passes '
        'a descender, as the g of Hg', () {
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(atoms: {0: Atom(ChemicalElement.parse('Hg'))}),
          ),
        );
      drag(editor, origin, const Point2(1.299038105676658, 0.75));
      drag(editor, origin, const Point2(1.299038105676658, -0.75));
      editor
        ..setAtomLabel(1, 'OAc')
        ..setAtomLabel(2, 'OAc');

      final upper = positionOf(editor, 1);
      final lower = positionOf(editor, 2);
      expect(lower.x, closeTo(upper.x, 1e-9));
      expect(lower.y, closeTo(-upper.y, 1e-9));
    });

    test('a bond from an R group keeps its length past the raised number '
        'or the count, and gets longer only where next to nothing would '
        'show', () {
      final carbon = ChemicalElement.parse('C');
      Editor lone(String label) => Editor()
        ..spanWidth = arialWidth
        ..load(
          Document(
            molecule: Molecule(atoms: {0: Atom(carbon, alias: label)}),
          ),
        );
      double length(Editor editor) =>
          modelToPage(positionOf(editor, 1)).distanceTo(modelToPage(origin));
      double shown(Editor editor) {
        final (from, to) = visibleBondEnds(editor.molecule, 0, editor.spanWidth);
        return to.distanceTo(from);
      }

      // Level, past the number or the count on a slant, and past nothing.
      for (final (label, to) in const [
        ('R^2', Point2(1.5, 0)),
        ('R^2', Point2(1.299, 0.75)),
        ('R^2', Point2(1.299, -0.75)),
        ('R_2', Point2(1.5, 0)),
        ('R_2', Point2(1.299, 0.75)),
        ('R_2', Point2(1.299, -0.75)),
        ('R^12', Point2(1.299, -0.75)),
        ('R^12', Point2(-1.5, 0)),
      ]) {
        final editor = lone(label);
        drag(editor, origin, to);
        final reason = '$label $to';
        // In Arial a bond past the 2 at 30° shows a tenth of a point less
        // than the least, and is that much longer, which nobody sees.
        expect(length(editor), closeTo(AcsStyle.bondLength, 0.15), reason: reason);
        expect(
          shown(editor),
          greaterThanOrEqualTo(minShownBond - 1e-6),
          reason: reason,
        );
      }

      // Under R¹²'s number most of a level bond would hide, and of one
      // going up past it: they get what's missing, and no more.
      for (final to in const [Point2(1.5, 0), Point2(1.299, 0.75)]) {
        final editor = lone('R^12');
        drag(editor, origin, to);
        final reason = 'R^12 $to';
        expect(length(editor), greaterThan(AcsStyle.bondLength + 1), reason: reason);
        expect(shown(editor), closeTo(minShownBond, 0.01), reason: reason);
        final at = positionOf(editor, 1);
        expect(at.y / at.x, closeTo(to.y / to.x, 1e-3), reason: reason);
      }

      // Typed over CO₂ at the end of a zigzag, nothing moves, so the labels
      // at both ends stay on one line.
      for (final y in const [0.75, -0.75]) {
        for (final label in ['R^2', 'R_2']) {
          final editor = Editor()
            ..spanWidth = arialWidth
            ..load(
              Document(
                molecule: Molecule(
                  atoms: {
                    0: Atom(carbon, alias: 'CO2', position: Point2(-1.299, y)),
                    1: Atom(carbon),
                    2: Atom(carbon, alias: 'R^2', position: Point2(1.299, y)),
                  },
                  bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
                ),
              ),
            );
          editor.setAtomLabel(0, label);
          expect(
            positionOf(editor, 0).distanceTo(Point2(-1.299, y)),
            lessThan(0.02),
          );
          expectPoint(positionOf(editor, 1), origin);
          expectPoint(positionOf(editor, 2), Point2(1.299, y));
        }
      }

      // Between two labels, as R¹–R², a bond shows what any other does.
      final snapped = Editor()
        ..spanWidth = arialWidth
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon, alias: 'R^1'),
                1: Atom(carbon, alias: 'R^2', position: const Point2(4, 1)),
              },
              bonds: {0: const Bond(0, 1)},
            ),
          ),
        )
        ..select(atoms: {1});
      drag(snapped, const Point2(4, 1), const Point2(2, 0.1));
      expect(positionOf(snapped, 1).y, closeTo(0, 1e-9));
      expect(shown(snapped), closeTo(minShownBond, 1e-6));

      // To an element, a bond going down from R² passes nothing and keeps
      // its length; its mirror image, past the number, gets what's missing.
      for (final (to, lengthened) in const [
        (Point2(-1.299, 0.75), false),
        (Point2(-1.299, -0.75), true),
      ]) {
        final editor = lone('O');
        drag(editor, origin, to);
        editor.setAtomLabel(1, 'R^2');
        final long = modelToPage(positionOf(editor, 1))
            .distanceTo(modelToPage(positionOf(editor, 0)));
        if (lengthened) {
          expect(long, greaterThan(AcsStyle.bondLength + 1));
          expect(shown(editor), closeTo(minShownBond, 0.01));
        } else {
          expect(long, closeTo(AcsStyle.bondLength, 1e-3));
        }
      }
    });

    test('an R group, X or Ar in the middle of a chain has both bonds at '
        'its symbol, as at the chain\'s end, and moves nothing', () {
      final carbon = ChemicalElement.parse('C');
      const places = [
        Point2(-2.598, 0),
        Point2(-1.299, 0.75),
        Point2(0, 0),
        Point2(1.299, 0.75),
        Point2(2.598, 0),
      ];
      for (final label in ['R^2', 'R_2', "R'", 'X', 'Ar']) {
        final editor = Editor()
          ..spanWidth = arialWidth
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  for (final (id, at) in places.indexed)
                    id: Atom(carbon, position: at),
                },
                bonds: {for (var id = 0; id < 4; id++) id: Bond(id, id + 1)},
              ),
            ),
          );
        editor.setAtomLabel(2, label);
        // Nothing one could see: past the 2 of R², a bond is a thirtieth
        // of a point longer.
        for (final (id, at) in places.indexed) {
          expect(
            positionOf(editor, id).distanceTo(at),
            lessThan(0.02),
            reason: '$label $id',
          );
        }
        expect(farBond(editor.molecule, 2), isNull, reason: label);
        expect(farLabelOffset(editor.molecule, 2, editor.spanWidth), 0);

        // A bond drawn on from it at the chain's end is as long as the
        // one that was there.
        final end = Editor()
          ..spanWidth = arialWidth
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: Atom(carbon, position: places[1]),
                  1: Atom(carbon, alias: label, position: places[2]),
                },
                bonds: {0: const Bond(0, 1)},
              ),
            ),
          );
        drag(end, places[2], places[3]);
        expect(positionOf(end, 2).distanceTo(places[3]), lessThan(0.02));
        // The bond before it mirrors the new one, so it gets the same
        // thirtieth of a point.
        expect(positionOf(end, 0).distanceTo(places[1]), lessThan(0.02));
        expect(farBond(end.molecule, 1), isNull, reason: label);
      }
    });

    group('Mirror switches the side a label is written to', () {
      final carbon = ChemicalElement.parse('C');

      List<String> written(Editor editor, int atomId) => [
        for (final span in fullLabel(editor.molecule, atomId).spans) span.text,
      ];

      Editor alone(Atom atom) => Editor()
        ..load(Document(molecule: Molecule(atoms: {0: atom})))
        ..selectAll();

      test('and gives bonds the room they need that way round', () {
        // A bond going up to the left from R¹² passes nothing; mirrored, it
        // goes up to the right, past the number.
        final editor = Editor()
          ..spanWidth = arialWidth
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: Atom(carbon, position: const Point2(-1.299, -0.75)),
                  1: Atom(carbon),
                  2: Atom(carbon, position: const Point2(1.299, -0.75)),
                },
                bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
              ),
            ),
          );
        editor.setAtomLabel(2, 'R^12');
        double shown() {
          final (from, to) = visibleBondEnds(
            editor.molecule,
            1,
            editor.spanWidth,
          );
          return from.distanceTo(to);
        }

        double length() => modelToPage(
          positionOf(editor, 1),
        ).distanceTo(modelToPage(positionOf(editor, 2)));
        expect(length(), closeTo(AcsStyle.bondLength, 1e-2));

        editor.selectAll();
        expect(editor.reflectSelection(), isTrue);
        expect(shown(), closeTo(minShownBond, 0.01));
        expect(length(), greaterThan(AcsStyle.bondLength + 1));

        expect(editor.reflectSelection(), isTrue);
        expect(length(), closeTo(AcsStyle.bondLength, 1e-2));
      });

      test('for hydrogens without bonds, as H₂O for OH₂', () {
        final editor = alone(Atom(ChemicalElement.parse('O')));
        expect(written(editor, 0), ['O', 'H', '2']);

        expect(editor.reflectSelection(), isTrue);
        expect(written(editor, 0), ['H', '2', 'O']);
        expect(editor.reflectSelection(), isTrue);
        expect(written(editor, 0), ['O', 'H', '2']);

        editor.undo();
        expect(written(editor, 0), ['H', '2', 'O']);
      });

      test('for a group without bonds, as MeO for OMe', () {
        final editor = alone(Atom(carbon, alias: 'OMe'));
        expect(written(editor, 0).join(), 'OMe');

        editor.reflectSelection();
        expect(written(editor, 0).join(), 'MeO');
        // Typed again, it stays the way it was reflected.
        editor.setAtomLabel(0, 'OMe');
        expect(written(editor, 0).join(), 'MeO');
        editor.reflectSelection();
        expect(written(editor, 0).join(), 'OMe');
      });

      test('for a molecule of its own, as Ph₃P for PPh₃, where it reads '
          'the same from its other end', () {
        final editor = alone(Atom(carbon, alias: 'PPh3'));
        expect(written(editor, 0).join(), 'PPh3');

        editor.reflectSelection();
        expect(written(editor, 0), ['Ph', '3', 'P']);
        expect(editor.labelLead(0), 'P');
        editor.reflectSelection();
        expect(written(editor, 0).join(), 'PPh3');

        final acid = alone(Atom(carbon, alias: 'H2SO4'));
        final before = fullLabel(acid.molecule, 0);
        acid.reflectSelection();
        final after = fullLabel(acid.molecule, 0);
        expect(written(acid, 0).join(), 'H2SO4');
        expect(after.leadIndex, before.leadIndex);
      });

      test('for a metal without bonds, as PdLₙ for LₙPd', () {
        final editor = alone(Atom(carbon, alias: 'L_nPd^{(0)}'));
        expect(written(editor, 0), ['L', 'n', 'Pd', '(0)']);

        editor.reflectSelection();
        expect(written(editor, 0), ['Pd', '(0)', 'L', 'n']);
        expect(editor.labelLead(0), 'Pd');
        editor.reflectSelection();
        expect(written(editor, 0), ['L', 'n', 'Pd', '(0)']);
      });

      test('with a bond straight up or bonds on both sides, where the '
          'bonds leave it open', () {
        Editor bonded(Atom atom, List<Point2> neighbours) => Editor()
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: atom,
                  for (final (i, at) in neighbours.indexed)
                    i + 1: Atom(carbon, position: at),
                },
                bonds: {
                  for (var i = 0; i < neighbours.length; i++)
                    i: Bond(0, i + 1),
                },
              ),
            ),
          )
          ..select(atoms: {0});

        final hydroxyl = bonded(Atom(ChemicalElement.parse('O')), const [
          Point2(0, -1.5),
        ]);
        expect(written(hydroxyl, 0), ['O', 'H']);
        hydroxyl.reflectSelection();
        expect(written(hydroxyl, 0), ['H', 'O']);

        final link = bonded(Atom(carbon, alias: 'CO2'), const [
          Point2(-1.5, 0),
          Point2(1.5, 0),
        ]);
        expect(written(link, 0).join(), 'CO2');
        link.reflectSelection();
        expect(written(link, 0).join(), 'O2C');

        final palladium = bonded(Atom(carbon, alias: 'L_nPd^{(II)}'), const [
          Point2(-1.5, 0),
          Point2(1.5, 0),
        ]);
        expect(written(palladium, 0), ['L', 'n', 'Pd', '(II)']);
        palladium.reflectSelection();
        expect(written(palladium, 0), ['Pd', '(II)', 'L', 'n']);
      });

      test('but not where a bond off to one side decides it', () {
        final editor = Editor()
          ..load(
            Document(
              molecule: Molecule(
                atoms: {
                  0: Atom(ChemicalElement.parse('O')),
                  1: Atom(carbon, position: const Point2(1.5, 0)),
                  2: Atom(carbon, alias: 'OMe', position: const Point2(0, 5)),
                  3: Atom(carbon, position: const Point2(1.5, 5)),
                },
                bonds: {0: const Bond(0, 1), 1: const Bond(2, 3)},
              ),
            ),
          )
          ..select(atoms: {0, 2});
        expect(written(editor, 0), ['H', 'O']);
        expect(written(editor, 2).join(), 'MeO');

        editor.reflectSelection();

        expect(written(editor, 0), ['H', 'O']);
        expect(written(editor, 2).join(), 'MeO');
      });
    });

    test('a metal after its ligands sits on its symbol and has no warning', () {
      for (final (typed, alias) in [
        ('L_nPd^{(0)}', 'L_nPd^{(0)}'),
        ('L_{(n-1)}Pd^{(II)}', 'L_{(n-1)}Pd^{(II)}'),
        ('L2Pd(II)', 'L_2Pd(II)'),
        ('Pd(0)', 'Pd(0)'),
        ('L', 'L'),
        ('L2', 'L_2'),
      ]) {
        final editor = chainEnd()..setAtomLabel(1, typed);
        expect(editor.molecule.atoms[1]!.alias, alias, reason: typed);
        expect(editor.warnings, isEmpty, reason: typed);
        if (typed != 'L' && typed != 'L2') {
          expect(editor.labelLead(1), 'Pd', reason: typed);
        }
      }
      expect(
        [
          for (final span in placeholderSpans(
            findPlaceholder('L_{n-1}Pd^{(II)}')!,
          ))
            (span.text, span.subscript, span.raised),
        ],
        [
          ('L', false, false),
          ('n−1', true, false),
          ('Pd', false, false),
          ('(II)', false, true),
        ],
      );
      expect(
        placeholderName(findPlaceholder('L_{n-1}Pd^{(II)}')!),
        'Lₙ₋₁Pd⁽ᴵᴵ⁾',
      );
      expect(placeholderName(findPlaceholder('L_2Pd(0)')!), 'L₂Pd(0)');
    });

    test('a bond drawn out past a label\'s end starts at its far letter', () {
      final carbon = ChemicalElement.parse('C');
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon, position: const Point2(-1.299, 0.75)),
                1: Atom(carbon),
              },
              bonds: {0: const Bond(0, 1)},
            ),
          ),
        );
      editor.setAtomLabel(1, 'COOH');
      final before = editor.molecule;

      drag(editor, origin, const Point2(1.299, 0.75));

      final added = editor.molecule.atoms.keys.firstWhere((id) => id > 1);
      expect(
        positionOf(editor, added).x,
        greaterThan(1.299 + 1.5),
        reason: 'past the whole label, as typing it would have moved it',
      );
      expect(positionOf(editor, 0).x, -1.299);
      editor.undo();
      expect(editor.molecule, same(before));
    });

    test('reads labels typed in lower case as they are meant', () {
      final editor = chainEnd()..setAtomLabel(1, 'ome');
      expect(editor.molecule.atoms[1]!.alias, 'OMe');
      expect(editor.isGroupLabel('co2me'), isTrue);
      expect(editor.isGroupLabel('rmgx'), isTrue);

      editor.setAtomLabel(1, 'nh2');
      final atom = editor.molecule.atoms[1]!;
      expect(atom.element.symbol, 'N');
      expect(atom.alias, isNull);
    });

    test('tells groups from elements and other free text', () {
      final editor = Editor();
      expect(editor.isGroupLabel('OMe'), isTrue);
      expect(editor.isGroupLabel('HOCH2'), isTrue);
      expect(editor.isGroupLabel('CO2-'), isTrue);
      expect(editor.isGroupLabel('OH'), isFalse);
      expect(editor.isGroupLabel('COQ'), isFalse);
    });

    test('expanding a label draws its group as atoms in one undo step', () {
      final editor = chainEnd()..setAtomLabel(1, 'CO2Me');
      final labelled = editor.molecule;

      expect(editor.expandLabel(1, 'CO2Me'), isTrue);

      expect(editor.molecule.atoms, hasLength(5));
      expect(editor.molecule.atoms[1]!.alias, isNull);
      expect(writeSmiles(editor.molecule), 'CC(=O)OC');
      expect(editor.warnings, isEmpty);
      editor.undo();
      expect(editor.molecule, same(labelled));
      expect(editor.expandLabel(1, 'COQ'), isFalse);
    });

    test('an element replaces an alias again', () {
      final editor = chainEnd()..setAtomLabel(1, 'COOH');

      editor.setAtomLabel(1, 'O');

      expect(editor.molecule.atoms[1]!.alias, isNull);
      expect(editor.labelText(1), 'O');
      expect(editor.warnings, isEmpty);
    });
  });

  test('dragging away from a bond leaves it unchanged', () {
    final editor = Editor();
    click(editor, origin);
    click(editor, origin);

    drag(editor, positionOf(editor, 1) * 0.5, const Point2(0, -3));

    expect(editor.molecule.atoms, hasLength(2));
    expect(editor.molecule.bonds[0]!.order, BondOrder.single);
  });

  test('shows the bond being dragged before it is added', () {
    final editor = Editor();
    click(editor, origin);

    editor
      ..press(modelToPage(origin))
      ..move(modelToPage(const Point2(modelBondLength, 0)));

    expect(editor.molecule.atoms, hasLength(1));
    expect(editor.drawing.whereType<LineOp>(), hasLength(1));
    expect(editor.drawing.whereType<LabelOp>(), isEmpty);
  });

  test('dragging a bond back onto its atom takes it away', () {
    final editor = Editor();
    click(editor, origin);
    final methane = editor.molecule;
    final steps = editor.historyIndex;

    editor
      ..press(modelToPage(origin))
      ..move(modelToPage(const Point2(modelBondLength, 0)))
      ..move(modelToPage(const Point2(0.1, 0)));

    expect(editor.drawing.whereType<LineOp>(), isEmpty);
    editor.release(modelToPage(const Point2(0.1, 0)));
    expect(editor.molecule, same(methane));
    expect(editor.historyIndex, steps);
  });

  test('dragging a bond over a lone carbon\'s hydrogens keeps it', () {
    final editor = Editor();
    click(editor, origin);

    drag(editor, origin, const Point2(modelBondLength, 0));

    expect(editor.molecule.bonds, hasLength(1));
  });

  test('dragging out again after taking a bond away draws it', () {
    final editor = Editor();
    click(editor, origin);

    editor
      ..press(modelToPage(origin))
      ..move(modelToPage(const Point2(modelBondLength, 0)))
      ..move(modelToPage(origin))
      ..move(modelToPage(const Point2(0, modelBondLength)))
      ..release(modelToPage(const Point2(0, modelBondLength)));

    expect(editor.molecule.bonds, hasLength(1));
  });

  test('loading replaces the drawing and drops the bond being dragged', () {
    final editor = Editor();
    final loaded = Molecule(atoms: {0: Atom(ChemicalElement.parse('O'))});
    click(editor, const Point2(5, 5));
    editor
      ..press(modelToPage(const Point2(5, 5)))
      ..move(modelToPage(const Point2(5 + modelBondLength, 5)));

    editor.load(Document(molecule: loaded));

    expect(editor.molecule, same(loaded));
    expect(editor.drawing.whereType<LineOp>(), isEmpty);
  });

  test('cancelling drops the bond being dragged', () {
    final editor = Editor();
    click(editor, origin);
    final methane = editor.molecule;

    editor
      ..press(modelToPage(origin))
      ..move(modelToPage(const Point2(modelBondLength, 0)))
      ..cancel();

    expect(editor.molecule, same(methane));
    expect(editor.drawing.whereType<LineOp>(), isEmpty);
  });

  group('undo and redo', () {
    test('keeps the last ${Editor.mostUndoSteps} steps', () {
      final editor = Editor();
      for (var i = 0; i < Editor.mostUndoSteps + 3; i++) {
        click(editor, Point2(i * 4, 0));
      }
      final history = editor.history;

      expect(editor.historyIndex, Editor.mostUndoSteps);
      expect(history.first.molecule.atoms, hasLength(3));

      final longer = [for (var i = 0; i < 5; i++) history.first, ...history];
      final restored = Editor()..loadHistory(longer, longer.length - 1);
      expect(restored.historyIndex, Editor.mostUndoSteps);
      expect(restored.molecule.atoms, hasLength(Editor.mostUndoSteps + 3));
    });

    test('step back and forward through each change', () {
      final editor = Editor();
      final empty = editor.molecule;
      click(editor, origin);
      final methane = editor.molecule;
      click(editor, origin);
      final ethane = editor.molecule;

      editor.undo();
      expect(editor.molecule, same(methane));
      editor.undo();
      expect(editor.molecule, same(empty));
      expect(editor.canUndo, isFalse);

      editor.redo();
      editor.redo();
      expect(editor.molecule, same(ethane));
      expect(editor.canRedo, isFalse);
    });

    test('a new change drops what could be redone', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);

      editor.undo();
      click(editor, const Point2(10, 10));

      expect(editor.canRedo, isFalse);
      expect(editor.molecule.atoms, hasLength(2));
      expect(editor.molecule.bonds, isEmpty);
    });

    test('label changes are undone, unchanged labels add no step', () {
      final editor = Editor();
      click(editor, origin);
      final methane = editor.molecule;

      editor.setAtomLabel(0, 'CH4');
      editor.undo();
      expect(editor.canUndo, isFalse);

      editor
        ..redo()
        ..setAtomLabel(0, 'O')
        ..undo();
      expect(editor.molecule, same(methane));
    });

    test('a drag that adds nothing adds no step', () {
      final editor = Editor();
      click(editor, origin);
      final methane = editor.molecule;
      click(editor, origin);

      // Dragging along an existing bond adds nothing.
      drag(editor, origin, positionOf(editor, 1));
      editor.undo();

      expect(editor.molecule, same(methane));
    });

    test('undo drops the bond being dragged and the hover label', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, const Point2(5, 5));
      editor
        ..hover(modelToPage(origin))
        ..press(modelToPage(origin))
        ..move(modelToPage(const Point2(modelBondLength, 0)))
        ..undo();

      expect(editor.hasPress, isFalse);
      expect(editor.drawing.whereType<LineOp>(), isEmpty);
      expect(editor.drawing.whereType<HoverLabelOp>(), isEmpty);
    });

    test('reverting takes back the last change without redo', () {
      final editor = Editor();
      click(editor, origin);
      final methane = editor.document;
      click(editor, origin);

      expect(editor.revertTo(methane), isTrue);
      expect(editor.document, same(methane));
      expect(editor.canRedo, isFalse);
      expect(editor.revertTo(methane), isFalse);
    });

    test('loading starts a new history', () {
      final editor = Editor();
      click(editor, origin);
      editor.undo();

      editor.load(Document());

      expect(editor.canUndo, isFalse);
      expect(editor.canRedo, isFalse);
    });

    test('the history can be taken out and loaded again', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, origin);
      editor.undo();
      final history = editor.history;
      expect(history, hasLength(4));
      expect(history[editor.historyIndex], same(editor.document));

      final restored = Editor()..loadHistory(history, editor.historyIndex);

      expect(restored.document, same(editor.document));
      restored.redo();
      expect(restored.document, same(history[3]));
      for (final step in history.reversed.skip(1)) {
        restored.undo();
        expect(restored.document, same(step));
      }
      expect(restored.canUndo, isFalse);
    });
  });

  group('deleting', () {
    /// Three carbons in a chain: atoms 0, 1 and 2, bonds 0 (0–1) and 1 (1–2).
    Editor propane() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, positionOf(editor, 1));
      return editor;
    }

    Point2 middleOf(Editor editor, int bondId) {
      final bond = editor.molecule.bonds[bondId]!;
      final a = positionOf(editor, bond.begin);
      final b = positionOf(editor, bond.end);
      return Point2((a.x + b.x) / 2, (a.y + b.y) / 2);
    }

    test('an atom goes with its bonds, its neighbours stay', () {
      final editor = propane()..deleteAtom(1);

      expect(editor.molecule.atoms.keys, unorderedEquals([0, 2]));
      expect(editor.molecule.bonds, isEmpty);
    });

    test('a bond goes with ends left as lone carbons', () {
      final editor = propane()..deleteBond(0);

      expect(editor.molecule.atoms.keys, unorderedEquals([1, 2]));
      expect(editor.molecule.bonds.keys, [1]);
    });

    test('a bond leaves labelled ends in place', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      editor
        ..setAtomLabel(1, 'O')
        ..deleteBond(0);

      expect(editor.molecule.atoms.keys, [1]);
    });

    test('the hovered atom or bond is deleted', () {
      final editor = propane();

      editor.hover(modelToPage(middleOf(editor, 1)));
      expect(editor.deleteHovered(), isTrue);
      expect(editor.molecule.bonds.keys, [0]);

      editor.hover(modelToPage(origin));
      expect(editor.deleteHovered(), isTrue);
      expect(editor.molecule.atoms.keys, [1]);

      expect(editor.deleteHovered(), isFalse);
    });

    test('nothing is deleted away from the drawing', () {
      final editor = propane();
      final before = editor.molecule;

      editor.hover(modelToPage(const Point2(20, 20)));

      expect(editor.deleteHovered(), isFalse);
      expect(editor.molecule, same(before));
    });

    test('a deletion is one undo step', () {
      final editor = propane();
      final before = editor.molecule;

      editor
        ..deleteBond(0)
        ..undo();

      expect(editor.molecule, same(before));
    });

    group('held Delete', () {
      test('rubs out what the pointer passes over, in one undo step', () {
        final editor = propane();
        final before = editor.molecule;
        editor.hover(modelToPage(origin));

        editor.startRubbing();
        expect(editor.deleteHovered(), isTrue);
        editor
          ..hover(modelToPage(positionOf(editor, 1)))
          ..hover(modelToPage(positionOf(editor, 2)));

        expect(editor.molecule.atoms, isEmpty);
        editor.undo();
        expect(editor.molecule, same(before));
        editor.undo();
        expect(editor.molecule.atoms, hasLength(2));
      });

      test('catches a bond crossed between two pointer events', () {
        final editor = propane();
        final middle = modelToPage(middleOf(editor, 1));
        final across =
            (modelToPage(positionOf(editor, 2)) -
                    modelToPage(positionOf(editor, 1)))
                .perpendicular
                .unit *
            15;

        editor
          ..hover(middle - across)
          ..startRubbing()
          ..hover(middle + across);

        expect(editor.molecule.bonds.keys, [0]);
      });

      test('stops when the key is let go', () {
        final editor = propane();
        final before = editor.molecule;

        editor
          ..hover(const Point2(-50, -50))
          ..startRubbing()
          ..stopRubbing()
          ..hover(modelToPage(origin))
          ..hover(modelToPage(positionOf(editor, 2)));

        expect(editor.molecule, same(before));
      });
    });
  });

  group('changing the hovered element', () {
    test('changes the atom under the pointer as its label would', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);

      editor.hover(modelToPage(origin));
      expect(editor.setHoveredElement('O'), isTrue);

      expect(editor.molecule.atoms[0]!.element.symbol, 'O');
      expect(editor.molecule.atoms[0]!.explicitHydrogens, isNull);
      expect(editor.molecule.hydrogenCount(0), 1);
    });

    test('turns free text back into a plain element', () {
      final editor = Editor();
      click(editor, origin);
      editor
        ..setAtomLabel(0, 'COOH')
        ..hover(modelToPage(origin))
        ..setHoveredElement('Cl');

      expect(editor.molecule.atoms[0]!.element.symbol, 'Cl');
      expect(editor.molecule.atoms[0]!.alias, isNull);
    });

    test('is one undo step, and none if nothing changes', () {
      final editor = Editor();
      click(editor, origin);
      final carbon = editor.molecule;
      editor.hover(modelToPage(origin));

      editor.setHoveredElement('C');
      expect(editor.molecule, same(carbon));

      editor
        ..setHoveredElement('N')
        ..undo();
      expect(editor.molecule, same(carbon));
    });

    test('does nothing away from atoms', () {
      final editor = Editor();
      click(editor, origin);
      drag(editor, origin, const Point2(modelBondLength, 0));
      final before = editor.molecule;

      editor.hover(modelToPage(const Point2(modelBondLength / 2, 0)));
      expect(editor.setHoveredElement('N'), isFalse);
      editor.hover(modelToPage(const Point2(20, 20)));
      expect(editor.setHoveredElement('N'), isFalse);

      expect(editor.molecule, same(before));
    });

    test('changes every selected atom, keeping charges, in one step', () {
      final editor = Editor();
      click(editor, origin);
      drag(editor, origin, const Point2(modelBondLength, 0));
      drag(
        editor,
        const Point2(modelBondLength, 0),
        const Point2(2 * modelBondLength, 0),
      );
      editor.setCharge(1, -1);
      final before = editor.molecule;
      editor.selectAll();

      expect(editor.setSelectedElement('O'), isTrue);

      expect(
        [for (final atom in editor.molecule.atoms.values) atom.element.symbol],
        ['O', 'O', 'O'],
      );
      expect(editor.molecule.atoms[1]!.charge, -1);
      expect(editor.selectedAtomIds, {0, 1, 2});
      editor.undo();
      expect(editor.molecule, same(before));
    });

    test('changes nothing for the selection without one', () {
      final editor = Editor();
      click(editor, origin);
      final before = editor.molecule;
      expect(editor.setSelectedElement('O'), isFalse);
      expect(editor.molecule, same(before));
    });

    test('makes a two-letter label of the last change, in its undo step', () {
      final editor = Editor();
      click(editor, origin);
      final carbon = editor.molecule;
      editor
        ..hover(modelToPage(origin))
        ..setHoveredElement('B');

      expect(editor.combineElement('Br'), isTrue);
      expect(editor.molecule.atoms[0]!.element.symbol, 'Br');
      editor.undo();
      expect(editor.molecule, same(carbon));
      expect(editor.canUndo, isTrue);
    });

    test('combines with a key that changed nothing', () {
      final editor = Editor();
      click(editor, origin);
      final undoable = editor.canUndo;
      editor
        ..hover(modelToPage(origin))
        ..setHoveredElement('C');

      expect(editor.combineElement('Cl'), isTrue);
      expect(editor.molecule.atoms[0]!.element.symbol, 'Cl');
      editor.undo();
      expect(editor.molecule.atoms[0]!.element.symbol, 'C');
      expect(editor.canUndo, undoable);
    });

    test('OH keeps its hydrogen', () {
      final editor = Editor();
      click(editor, origin);
      editor
        ..hover(modelToPage(origin))
        ..setHoveredElement('O')
        ..combineElement('OH');

      expect(editor.molecule.atoms[0]!.element.symbol, 'O');
      expect(editor.molecule.hydrogenCount(0), 1);
    });

    test('combines selected atoms in one step', () {
      final editor = Editor();
      click(editor, origin);
      drag(editor, origin, const Point2(modelBondLength, 0));
      final before = editor.molecule;
      editor
        ..selectAll()
        ..setSelectedElement('F');

      expect(editor.combineElement('Fe'), isTrue);
      expect(
        [for (final atom in editor.molecule.atoms.values) atom.element.symbol],
        ['Fe', 'Fe'],
      );
      editor.undo();
      expect(editor.molecule, same(before));
    });

    test('doesn\'t combine with another atom or after another change', () {
      final editor = Editor();
      click(editor, origin);
      drag(editor, origin, const Point2(modelBondLength, 0));
      editor
        ..hover(modelToPage(origin))
        ..setHoveredElement('B')
        ..hover(modelToPage(const Point2(modelBondLength, 0)));
      expect(editor.combineElement('Br'), isFalse);

      editor
        ..setHoveredElement('B')
        ..setCharge(1, 1);
      final before = editor.molecule;
      expect(editor.combineElement('Br'), isFalse);
      expect(editor.molecule, same(before));
    });

    test('combines again, as R then two apostrophes make R″', () {
      final editor = Editor();
      click(editor, origin);
      final carbon = editor.molecule;
      editor
        ..hover(modelToPage(origin))
        ..setHoveredElement('R');
      expect(editor.molecule.atoms[0]!.alias, 'R');
      expect(editor.combineElement("R'"), isTrue);
      expect(editor.combineElement("R''"), isTrue);
      expect(editor.molecule.atoms[0]!.alias, "R''");
      editor.undo();
      expect(editor.molecule, same(carbon));
    });

    test('doesn\'t combine without an element key before', () {
      final editor = Editor();
      click(editor, origin);
      editor.hover(modelToPage(origin));
      expect(editor.combineElement('Br'), isFalse);
    });
  });

  test('finds the atom or bond at a point', () {
    final editor = Editor();
    click(editor, origin);
    drag(editor, origin, const Point2(modelBondLength, 0));

    expect(editor.itemAt(modelToPage(origin)), (atomId: 0, bondId: null));
    expect(editor.itemAt(modelToPage(const Point2(modelBondLength / 2, 0))), (
      atomId: null,
      bondId: 0,
    ));
    expect(editor.itemAt(modelToPage(const Point2(0, 5))), (
      atomId: null,
      bondId: null,
    ));
  });

  group('bond order', () {
    test('can be set directly and undone', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      final single = editor.molecule;

      editor.setBondOrder(0, BondOrder.triple);
      expect(editor.molecule.bonds[0]!.order, BondOrder.triple);

      editor.undo();
      expect(editor.molecule, same(single));
    });

    test('adds no step when it stays the same', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      final single = editor.molecule;

      editor.setBondOrder(0, BondOrder.single);

      expect(editor.molecule, same(single));
      editor.undo();
      expect(editor.molecule.bonds, isEmpty);
    });
  });

  group('moving bonds and atoms', () {
    /// A chain of three atoms, 0 to 2, with bonds 0 and 1.
    Editor chain() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, positionOf(editor, 1));
      return editor;
    }

    test('dragging a bond moves its whole structure in one undo step', () {
      final editor = chain();
      click(editor, const Point2(20, 0));
      final before = editor.molecule;
      final middle = pageToModel(editor.pageMidpointOf(0));
      const offset = Point2(0, -5);

      drag(editor, middle, middle + offset);

      for (final id in [0, 1, 2]) {
        expectPoint(
          positionOf(editor, id),
          before.atoms[id]!.position + offset,
        );
      }
      expectPoint(positionOf(editor, 3), before.atoms[3]!.position);
      expect(editor.molecule.bonds, hasLength(2));
      expect(editor.hasSelection, isFalse);
      editor.undo();
      expect(editor.molecule, same(before));
    });

    test('clicking a bond still changes its order', () {
      final editor = chain();
      click(editor, pageToModel(editor.pageMidpointOf(0)));
      expect(editor.molecule.bonds[0]!.order, BondOrder.double);
    });

    test('a bond shows it can be dragged', () {
      final editor = chain();
      editor.hover(editor.pageMidpointOf(0));
      expect(editor.isOverMovable, isTrue);
    });

    test('an atom picked up moves alone and merges where it lands', () {
      final editor = chain();
      final start = editor.pagePositionOf(2);
      final onto = editor.pagePositionOf(0);

      editor
        ..startMoving({2}, start)
        ..move(onto);
      expect(editor.drawing.whereType<RotationHandleOp>(), isEmpty);
      editor.release(onto);

      expect(editor.molecule.atoms, hasLength(2));
      expect(editor.hasSelection, isFalse);
    });

    test('an atom picked up but not moved stays', () {
      final editor = chain();
      final before = editor.molecule;
      final at = editor.pagePositionOf(2);

      editor
        ..startMoving({2}, at)
        ..release(at);

      expect(editor.molecule, same(before));
      expect(editor.hasSelection, isFalse);
    });
  });

  test('gives the middle of a bond on the page', () {
    final editor = Editor();
    click(editor, origin);
    drag(editor, origin, const Point2(modelBondLength, 0));

    expectPoint(
      editor.pageMidpointOf(0),
      modelToPage(const Point2(modelBondLength / 2, 0)),
    );
  });

  group('groups', () {
    /// Ethane, atoms 0 and 1 with bond 0, and a lone carbon, atom 2, below.
    Editor ethaneAndMethane() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, const Point2(0, -6));
      return editor;
    }

    Point2 bondMiddle(Editor editor) => pageToModel(editor.pageMidpointOf(0));

    test('Group joins two structures, which then move as one', () {
      final editor = ethaneAndMethane()..selectAll();
      expect(editor.canGroupSelection, isTrue);
      expect(editor.canUngroupSelection, isFalse);
      final before = editor.molecule;

      expect(editor.groupSelection(), isTrue);
      expect(editor.document.groups, hasLength(1));
      expect(editor.canGroupSelection, isFalse);
      expect(editor.canUngroupSelection, isTrue);

      editor.clearSelection();
      const offset = Point2(4, 1);
      drag(editor, bondMiddle(editor), bondMiddle(editor) + offset);
      for (final id in [0, 1, 2]) {
        expectPoint(
          positionOf(editor, id),
          before.atoms[id]!.position + offset,
        );
      }
      expect(editor.hasSelection, isFalse);
    });

    test('a structure partly selected is one item, so Group does not show', () {
      final editor = ethaneAndMethane();
      drag(editor, const Point2(-1, -1), const Point2(0.5, 0.5));
      expect(editor.selectedAtomIds, {0});
      expect(editor.canGroupSelection, isFalse);
    });

    test('Group takes the whole structures of partly selected atoms', () {
      final editor = ethaneAndMethane();
      drag(editor, const Point2(-1, -7), const Point2(0.5, 0.5));
      expect(editor.selectedAtomIds, {0, 2});
      editor.groupSelection();
      expect(editor.selectedAtomIds, {0, 1, 2});
    });

    test('Ungroup lets them move one by one again, in one undo step', () {
      final editor = ethaneAndMethane()
        ..selectAll()
        ..groupSelection();
      final grouped = editor.document;

      expect(editor.ungroupSelection(), isTrue);
      expect(editor.document.groups, isEmpty);
      editor.clearSelection();
      final before = positionOf(editor, 2);
      drag(editor, bondMiddle(editor), bondMiddle(editor) + const Point2(4, 1));
      expectPoint(positionOf(editor, 2), before);

      editor
        ..undo()
        ..undo();
      expect(editor.document, same(grouped));
    });

    test('a group left with one item is dropped', () {
      final editor = ethaneAndMethane()
        ..selectAll()
        ..groupSelection()
        ..clearSelection();
      drag(editor, const Point2(-1, -7), const Point2(1, -5));
      editor.deleteSelection();

      expect(editor.document.groups, isEmpty);
    });

    test('dragging a grouped arrow moves the structure with it', () {
      final editor = ethaneAndMethane();
      editor.addArrow(
        ArrowKind.reaction,
        at: modelToPage(const Point2(8, 0)),
      );
      editor
        ..selectAll()
        ..groupSelection()
        ..clearSelection();
      final arrow = editor.document.arrows.values.single;
      final beside = (arrow.tail + arrow.head) * 0.5 + const Point2(0.7, 0);
      final before = positionOf(editor, 0);

      drag(editor, beside, beside + const Point2(0, 3));

      expectPoint(positionOf(editor, 0), before + const Point2(0, 3));
    });

    test('a copy of a group pastes as a group of its own', () {
      final editor = ethaneAndMethane()
        ..visiblePage = (
          topLeft: const Point2(0, 0),
          bottomRight: const Point2(400, 300),
        )
        ..selectAll()
        ..groupSelection();
      final part = editor.selectedPart!;
      editor.hover(const Point2(300, 200));

      editor.paste(part);

      expect(editor.document.groups, hasLength(2));
      expect(editor.document.groups.last.atoms, editor.selectedAtomIds);
    });
  });

  group('copy and paste', () {
    /// Ethane, and a lone carbon away from it.
    Editor drawn() {
      final editor = Editor()
        ..visiblePage = (
          topLeft: const Point2(0, 0),
          bottomRight: const Point2(400, 300),
        );
      click(editor, origin);
      drag(editor, origin, const Point2(modelBondLength, 0));
      click(editor, const Point2(0, -5));
      return editor;
    }

    test('copies the selected atoms with the bonds between them', () {
      final editor = drawn();
      expect(editor.selectedPart, isNull);
      editor.selectAll();
      expect(editor.selectedPart!.molecule.atoms, hasLength(3));
      expect(editor.selectedPart!.molecule.bonds, hasLength(1));
    });

    test('pastes a copy around the pointer, selected, in one step', () {
      final editor = drawn()..selectAll();
      final part = editor.selectedPart!;
      final before = editor.molecule;
      const pointer = Point2(300, 200);
      editor.hover(pointer);

      expect(editor.paste(part), isTrue);

      expect(editor.molecule.atoms, hasLength(6));
      expect(editor.molecule.bonds, hasLength(2));
      final pasted = editor.selectedAtomIds;
      expect(pasted, hasLength(3));
      expect(pasted.intersection(before.atoms.keys.toSet()), isEmpty);
      final bounds = editor.selectionBounds!;
      final middle = (bounds.topLeft + bounds.bottomRight) * 0.5;
      expect(middle.x, closeTo(pointer.x, 1e-9));
      expect(middle.y, closeTo(pointer.y, 1e-9));
      editor.undo();
      expect(editor.molecule, same(before));
    });

    test('pastes where it is told to, such as a popup', () {
      final editor = drawn()..selectAll();
      final part = editor.selectedPart!;
      editor.paste(part, at: const Point2(100, 250));
      final bounds = editor.selectionBounds!;
      expect((bounds.topLeft.x + bounds.bottomRight.x) / 2, closeTo(100, 1e-9));
    });

    test('without a pointer, pastes into free space in view', () {
      final editor = Editor()
        ..visiblePage = (
          topLeft: const Point2(0, 0),
          bottomRight: const Point2(400, 300),
        );
      click(editor, pageToModel(const Point2(200, 150)));
      editor.selectAll();
      final part = editor.selectedPart!;
      editor.hover(null);

      editor.paste(part);

      final pasted = editor.molecule.atoms[editor.selectedAtomIds.single]!;
      final page = modelToPage(pasted.position);
      expect(page.x, inInclusiveRange(0, 400));
      expect(page.y, inInclusiveRange(0, 300));
      expect(
        page.distanceTo(const Point2(200, 150)),
        greaterThan(AcsStyle.bondLength),
      );
    });

    group('beside others', () {
      const view = (topLeft: Point2(0, 0), bottomRight: Point2(400, 300));

      /// Ethane's atoms level at [page], the left one there.
      void ethaneAt(Editor editor, Point2 page) {
        final from = pageToModel(page);
        click(editor, from);
        drag(editor, from, from + const Point2(modelBondLength, 0));
      }

      Document ethane() {
        final editor = Editor();
        ethaneAt(editor, const Point2(50, 50));
        return (editor..selectAll()).selectedPart!;
      }

      ({Point2 topLeft, Point2 bottomRight}) pasteAt(
        Editor editor,
        Point2? pointer,
      ) {
        editor
          ..clearSelection()
          ..hover(pointer);
        expect(editor.paste(ethane()), isTrue);
        return editor.selectionBounds!;
      }

      ({Point2 topLeft, Point2 bottomRight}) pastePart(
        Editor editor,
        Document part,
        Point2 pointer,
      ) {
        editor
          ..clearSelection()
          ..hover(pointer);
        expect(editor.paste(part), isTrue);
        return editor.selectionBounds!;
      }

      double middle(({Point2 topLeft, Point2 bottomRight}) box) =>
          (box.topLeft.y + box.bottomRight.y) / 2;

      test('over a structure, pastes to its right, level with it', () {
        final editor = Editor()..visiblePage = view;
        ethaneAt(editor, const Point2(100, 150));
        final right = editor.drawingBounds!.bottomRight.x;

        final box = pasteAt(editor, const Point2(107, 150));

        expect(box.topLeft.x, closeTo(right + AcsStyle.bondLength, 1e-6));
        expect(middle(box), closeTo(150, 1e-6));
      });

      test('pasted again and again, makes a row', () {
        final editor = Editor()..visiblePage = view;
        const pointer = Point2(100, 150);
        var last = pasteAt(editor, pointer);
        for (var i = 0; i < 3; i++) {
          final next = pasteAt(editor, pointer);
          expect(
            next.topLeft.x,
            closeTo(last.bottomRight.x + AcsStyle.bondLength, 1e-6),
          );
          expect(middle(next), closeTo(middle(last), 1e-6));
          last = next;
        }
      });

      test('close to the right of a structure, joins its row', () {
        final editor = Editor()..visiblePage = view;
        ethaneAt(editor, const Point2(100, 150));
        final right = editor.drawingBounds!.bottomRight.x;

        final box = pasteAt(editor, Point2(right + 20, 151));

        expect(box.topLeft.x, closeTo(right + AcsStyle.bondLength, 1e-6));
        expect(middle(box), closeTo(150, 1e-6));
      });

      test('far to the right or below, pastes at the pointer', () {
        for (final pointer in const [Point2(250, 151), Point2(107, 200)]) {
          final editor = Editor()..visiblePage = view;
          ethaneAt(editor, const Point2(100, 150));
          final box = pasteAt(editor, pointer);
          expectPoint((box.topLeft + box.bottomRight) * 0.5, pointer);
        }
      });

      test('takes the first gap wide enough', () {
        final editor = Editor()..visiblePage = view;
        ethaneAt(editor, const Point2(50, 150));
        ethaneAt(editor, const Point2(90, 150));
        ethaneAt(editor, const Point2(200, 150));

        final box = pasteAt(editor, const Point2(57, 150));

        expect(box.topLeft.x, greaterThan(105));
        expect(box.bottomRight.x, lessThan(200));
        expect(middle(box), closeTo(150, 1e-6));
      });

      test('over a caption, lines up with its structure', () {
        final editor = Editor()..visiblePage = view;
        ethaneAt(editor, const Point2(100, 150));
        editor.setText(null, const Point2(107, 168), const [TextRun('1')]);
        final caption = editor.document.texts.values.single;
        expect(caption.captionOf, isNotNull);

        final box = pasteAt(editor, modelToPage(caption.position));

        expect(middle(box), closeTo(150, 1e-6));
        expect(box.topLeft.x, greaterThan(115));
      });

      test('over an arrow, goes after it and is joined by its free end', () {
        final editor = Editor()..visiblePage = view;
        final id = editor.addArrow(
          ArrowKind.reaction,
          at: const Point2(150, 150),
        );

        final box = pasteAt(editor, const Point2(150, 150));

        expect(middle(box), closeTo(150, 1e-6));
        final arrow = editor.document.arrows[id]!;
        expect(arrow.toItems, hasLength(1));
        expect(box.topLeft.x, greaterThan(modelToPage(arrow.head).x));
      });

      /// A copy `bonds` bonds long, drawn level.
      Document chain(int bonds) {
        final editor = Editor();
        final start = pageToModel(const Point2(50, 50));
        click(editor, start);
        for (var i = 0; i < bonds; i++) {
          drag(
            editor,
            start + Point2(i * modelBondLength, 0),
            start + Point2((i + 1) * modelBondLength, 0),
          );
        }
        return (editor..selectAll()).selectedPart!;
      }

      const arrowMiddle = Point2(200, 150);

      Editor withArrow({required bool upright}) {
        final half = upright ? const Point2(0, 40) : const Point2(40, 0);
        final (document, _) = Document().addArrow(
          Arrow(
            pageToModel(arrowMiddle - half),
            pageToModel(arrowMiddle + half),
          ),
        );
        return Editor()
          ..visiblePage = view
          ..load(document);
      }

      /// Where the copy pasted at [offset] from the arrow's middle ends up
      /// from there, or null when it isn't written on the arrow.
      Point2? writtenAt(Editor editor, Document part, Point2 offset) {
        editor
          ..clearSelection()
          ..hover(arrowMiddle + offset);
        expect(editor.paste(part), isTrue);
        final arrow = editor.document.arrows.values.single;
        if (!arrow.reagents.any(editor.selectedAtomIds.contains)) return null;
        final box = editor.selectionBounds!;
        final middle = (modelToPage(arrow.tail) + modelToPage(arrow.head)) * 0.5;
        return (box.topLeft + box.bottomRight) * 0.5 - middle;
      }

      test('beside an arrow, is written on it on the side pointed at', () {
        for (final upright in [false, true]) {
          for (final bonds in [1, 5]) {
            for (final distance in [6.0, 12.0, 20.0]) {
              for (final side in [-1, 1]) {
                for (final along in [-15.0, 0.0, 15.0]) {
                  final out = side * distance;
                  final at = writtenAt(
                    withArrow(upright: upright),
                    chain(bonds),
                    upright ? Point2(out, along) : Point2(along, out),
                  );
                  final reason =
                      'upright: $upright, bonds: $bonds, $out, $along';
                  expect(at, isNotNull, reason: reason);
                  expect(
                    (upright ? at!.x : at!.y).sign,
                    side,
                    reason: reason,
                  );
                }
              }
            }
          }
        }
      });

      test('further from an arrow, stays free at the pointer', () {
        for (final offset in const [Point2(0, -32), Point2(0, 32)]) {
          final editor = withArrow(upright: false);
          expect(writtenAt(editor, chain(1), offset), isNull);
          final box = editor.selectionBounds!;
          expectPoint(
            (box.topLeft + box.bottomRight) * 0.5,
            arrowMiddle + offset,
          );
        }
        for (final offset in const [Point2(-70, 0), Point2(70, 0)]) {
          expect(
            writtenAt(withArrow(upright: true), chain(5), offset),
            isNull,
          );
        }
      });

      test('pasted again beside an arrow, stacks on that side', () {
        final editor = withArrow(upright: false);
        for (var i = 0; i < 3; i++) {
          final at = writtenAt(editor, chain(1), const Point2(0, -14));
          expect(at, isNotNull);
          expect(at!.y, isNegative);
        }
        expect(editor.document.arrows.values.single.reagents, hasLength(3));
      });

      test('in a row, isn\'t written on an arrow it lands beside', () {
        final editor = withArrow(upright: true);
        ethaneAt(editor, const Point2(150, 150));
        expect(editor.document.arrows.values.single.reagents, isEmpty);

        pasteAt(editor, const Point2(157, 150));

        expect(editor.document.arrows.values.single.reagents, isEmpty);
      });

      test('below an upright arrow\'s free end, is joined by it, whatever '
          'is written beside it', () {
        for (final (bonds, reagent) in [(1, 1), (5, 1), (1, 5), (5, 5)]) {
          for (final below in [4.0, 12.0, 30.0]) {
            for (final aside in [-8.0, 0.0, 8.0]) {
              final editor = Editor()..visiblePage = view;
              ethaneAt(editor, const Point2(193, 60));
              final top = editor.molecule.atoms.keys.first;
              final (document, id) = editor.document.addArrow(
                Arrow(
                  pageToModel(const Point2(200, 70)),
                  pageToModel(const Point2(200, 130)),
                  fromItems: [ItemRef.atom(top)],
                ),
              );
              editor
                ..load(document)
                ..hover(const Point2(212, 100));
              expect(editor.paste(chain(reagent)), isTrue);
              final before = editor.document.arrows[id]!;
              expect(before.reagents, hasLength(1));
              expect(before.toItems, isEmpty);
              final end = modelToPage(before.head);

              final box = pastePart(
                editor,
                chain(bonds),
                end + Point2(aside, below),
              );

              final reason = '$bonds, $reagent, $below, $aside';
              final arrow = editor.document.arrows[id]!;
              expect(
                editor.selectedAtomIds,
                contains(arrow.toItems.single.atomId),
                reason: reason,
              );
              expect(arrow.reagents, hasLength(1), reason: reason);
              final head = modelToPage(arrow.head);
              expect(head.x, closeTo(modelToPage(arrow.tail).x, 0.01));
              expect(box.topLeft.y, greaterThan(head.y), reason: reason);
              expect(
                (box.topLeft.x + box.bottomRight.x) / 2,
                closeTo(head.x, 0.01),
                reason: reason,
              );
            }
          }
        }
      });

      test('ahead of either end of a level arrow, is joined by it', () {
        for (final side in [-1, 1]) {
          final editor = withArrow(upright: false);
          final offset = Point2(side * 60, 5);
          expect(writtenAt(editor, chain(1), offset), isNull);
          final arrow = editor.document.arrows.values.single;
          expect(arrow.fromItems, hasLength(side < 0 ? 1 : 0));
          expect(arrow.toItems, hasLength(side < 0 ? 0 : 1));
          expect(middle(editor.selectionBounds!), closeTo(150, 1e-6));
        }
      });

      test('past a free end and aside, goes onto its line and is joined', () {
        for (final upright in [false, true]) {
          for (final (past, aside) in [
            (5.0, 16.0),
            (20.0, 16.0),
            (20.0, -16.0),
            (30.0, -16.0),
          ]) {
            final editor = withArrow(upright: upright);
            final offset = upright
                ? Point2(aside, 40 + past)
                : Point2(40 + past, aside);
            expect(writtenAt(editor, chain(5), offset), isNull);
            final reason = '$upright, $past, $aside';
            final arrow = editor.document.arrows.values.single;
            expect(arrow.toItems, hasLength(1), reason: reason);
            expect(
              editor.selectedAtomIds,
              contains(arrow.toItems.single.atomId),
              reason: reason,
            );
            final box = editor.selectionBounds!;
            final centre = (box.topLeft + box.bottomRight) * 0.5;
            final head = modelToPage(arrow.head);
            expect(
              upright ? centre.x : centre.y,
              closeTo(upright ? head.x : head.y, 1),
              reason: reason,
            );
          }
        }
      });

      test('to the right of an upright arrow, out of its reach, stays where '
          'it is pasted', () {
        for (final (aside, down) in [(40.0, 0.0), (40.0, -30.0), (24.0, 42.0)]) {
          final editor = withArrow(upright: true);
          final pointer = arrowMiddle + Point2(aside, down);
          final box = pastePart(editor, chain(1), pointer);
          final arrow = editor.document.arrows.values.single;
          final reason = '$aside, $down';
          expect(arrow.reagents, isEmpty, reason: reason);
          expect(arrow.toItems, isEmpty, reason: reason);
          expect(middle(box), closeTo(pointer.y, 1), reason: reason);
        }
      });

      test('close below a structure, is centred under it', () {
        for (final bonds in [1, 2, 5]) {
          for (final (aside, below) in [(-5.0, 4.0), (0.0, 20.0), (6.0, 25.0)]) {
            final editor = Editor()..visiblePage = view;
            ethaneAt(editor, const Point2(193, 100));
            final above = editor.drawingBounds!;
            final pointer = Point2(200 + aside, above.bottomRight.y + below);

            final box = pastePart(editor, chain(bonds), pointer);

            expect(
              (box.topLeft.x + box.bottomRight.x) / 2,
              closeTo((above.topLeft.x + above.bottomRight.x) / 2, 1e-6),
            );
            expect(
              box.topLeft.y,
              greaterThan(above.bottomRight.y + AcsStyle.bondLength - 1e-6),
            );
          }
        }
      });

      group('with a branched arrow', () {
        /// A → B with both ends joined or free, branched, and its free
        /// branch ends with the way on from each.
        Editor branched({required bool upright, required bool joined}) {
          final editor = Editor()..visiblePage = view;
          final half = upright ? const Point2(0, 40) : const Point2(40, 0);
          var refs = <ItemRef>[];
          if (joined) {
            final off = upright ? const Point2(0, 50) : const Point2(56, 0);
            for (final at in [arrowMiddle - off, arrowMiddle + off]) {
              final known = editor.molecule.atoms.keys.toSet();
              ethaneAt(editor, at - const Point2(7.2, 0));
              final added = editor.molecule.atoms.keys.toSet().difference(
                known,
              );
              refs = [...refs, ItemRef.atom(added.first)];
            }
          }
          final (document, id) = editor.document.addArrow(
            Arrow(
              pageToModel(arrowMiddle - half),
              pageToModel(arrowMiddle + half),
              fromItems: [if (joined) refs.first],
              toItems: [if (joined) refs.last],
            ),
          );
          return editor
            ..load(document)
            ..setArrowBranches(id, out: true, into: true);
        }

        ItemRef? joinedBy(Arrow arrow, {required bool out}) =>
            (out ? arrow.branchOut : arrow.branchIn)!.joins;

        /// A zigzag of `bonds` bonds, or a benzene ring for 0.
        Document drawnPart(int bonds) {
          final editor = Editor();
          if (bonds == 0) {
            editor.addRingAt(RingTemplate.benzene, const Point2(50, 50));
          } else {
            var at = pageToModel(const Point2(50, 50));
            click(editor, at);
            for (var i = 0; i < bonds; i++) {
              final next =
                  at +
                  unitAt((i.isEven ? 1 : -1) * math.pi / 6) * modelBondLength;
              drag(editor, at, next);
              at = next;
            }
          }
          return (editor..selectAll()).selectedPart!;
        }

        test('ahead of a free branch end, is joined by it', () {
          for (final upright in [false, true]) {
            for (final joined in [false, true]) {
              for (final out in [true, false]) {
                for (final bonds in [0, 1, 2, 5]) {
                  final part = drawnPart(bonds);
                  for (final ahead in [3.0, 10.0, 22.0]) {
                    for (final aside in [-5.0, 0.0, 5.0]) {
                      final editor = branched(upright: upright, joined: joined);
                      final arrow = editor.document.arrows.values.single;
                      final free = branchEnd(arrow, out: out)!;

                      pastePart(
                        editor,
                        part,
                        free.end +
                            free.ahead * ahead +
                            free.ahead.perpendicular * aside,
                      );

                      final reason =
                          'upright: $upright, joined: $joined, out: $out, '
                          'bonds: $bonds, $ahead, $aside';
                      final after = editor.document.arrows.values.single;
                      expect(
                        editor.selectedAtomIds,
                        contains(joinedBy(after, out: out)?.atomId),
                        reason: reason,
                      );
                      expect(after.reagents, isEmpty, reason: reason);
                      expect(
                        joinedBy(after, out: !out),
                        isNull,
                        reason: reason,
                      );
                      expect(after.fromItems, arrow.fromItems, reason: reason);
                      expect(after.toItems, arrow.toItems, reason: reason);
                      // Its end comes close to the structure, not into it.
                      final end = branchEnd(after, out: out)!.end;
                      final apart = [
                        for (final bond in editor.molecule.bonds.values)
                          if (editor.selectedAtomIds.contains(bond.begin))
                            for (var i = 0; i <= 10; i++)
                              modelToPage(
                                positionOf(editor, bond.begin) * (1 - i / 10) +
                                    positionOf(editor, bond.end) * (i / 10),
                              ).distanceTo(end),
                      ].reduce(math.min);
                      expect(
                        apart,
                        inInclusiveRange(4, 1.5 * AcsStyle.bondLength),
                        reason: reason,
                      );
                    }
                  }
                }
              }
            }
          }
        });

        test('over what the arrow comes from, goes to the end of the row', () {
          final editor = branched(upright: false, joined: true);
          final right = editor.drawingBounds!.bottomRight.x;
          final box = pasteAt(editor, arrowMiddle - const Point2(56, 0));
          expect(box.topLeft.x, greaterThan(right));
          expect(middle(box), closeTo(150, 1e-6));
        });

        test('on the arrow, goes to its own free end, level with it', () {
          final editor = branched(upright: false, joined: false);
          final box = pasteAt(editor, arrowMiddle + const Point2(20, 0));
          final arrow = editor.document.arrows.values.single;
          expect(arrow.toItems, hasLength(1));
          expect(joinedBy(arrow, out: true), isNull);
          expect(joinedBy(arrow, out: false), isNull);
          expect(middle(box), closeTo(150, 1e-6));
        });

        test('on a branch, goes to its end', () {
          final editor = branched(upright: false, joined: true);
          final arrow = editor.document.arrows.values.single;
          final line = arrowBranches(
            arrow,
            ArrowPath(arrow),
          ).firstWhere((line) => line.out).path;
          final points = line.points(0, line.length);
          pasteAt(editor, points[points.length * 3 ~/ 4]);
          final after = editor.document.arrows.values.single;
          expect(joinedBy(after, out: true), isNotNull);
        });

        test('beside the arrow, away from its branches, is written on it', () {
          final editor = branched(upright: false, joined: true);
          final arrow = editor.document.arrows.values.single;
          final end = branchEnd(arrow, out: true)!.end;
          final side = end.y > arrowMiddle.y ? -1 : 1;
          pasteAt(editor, arrowMiddle + Point2(0, side * 14));
          final after = editor.document.arrows.values.single;
          expect(after.reagents, hasLength(1));
          expect(middle(editor.selectionBounds!).compareTo(150), side);
        });
      });

      test('a clicked template and ring join the row in the way too', () {
        final editor = Editor()..visiblePage = view;
        ethaneAt(editor, const Point2(193, 150));
        final right = editor.drawingBounds!.bottomRight.x;

        editor.addTemplateAt(ethane(), const Point2(200, 150));

        final box = editor.selectionBounds!;
        expect(box.topLeft.x, closeTo(right + AcsStyle.bondLength, 1e-6));
        expect(middle(box), closeTo(150, 1e-6));

        editor.addRingAt(RingTemplate.benzene, const Point2(200, 150));

        final ring = editor.selectionBounds!;
        expect(ring.topLeft.x, greaterThan(box.bottomRight.x));
        expect(middle(ring), closeTo(150, 1e-6));
      });
    });

    test('keeps charges, labels and stereo bonds', () {
      final editor = drawn()
        ..setAtomLabel(0, 'O-')
        ..setBondStereo(0, BondStereo.wedge)
        ..selectAll();
      final part = editor.selectedPart!;
      editor.paste(part, at: const Point2(200, 200));
      final ids = editor.selectedAtomIds;
      final atoms = [for (final id in ids) editor.molecule.atoms[id]!];
      expect(
        atoms.where((atom) => atom.element.symbol == 'O').single.charge,
        -1,
      );
      final bond = editor.molecule.bonds.values.last;
      expect(bond.stereo, BondStereo.wedge);
      expect(ids, containsAll([bond.begin, bond.end]));
    });
  });

  group('crossing bonds', () {
    Editor crossing() {
      final carbon = ChemicalElement.parse('C');
      return Editor()..load(
        Document(
          molecule: Molecule(
            atoms: {
              0: Atom(carbon, position: const Point2(-1, -1)),
              1: Atom(carbon, position: const Point2(1, 1)),
              2: Atom(carbon, position: const Point2(-1, 1)),
              3: Atom(carbon, position: const Point2(1, -1)),
              4: Atom(carbon, position: const Point2(3, 0)),
            },
            bonds: {
              0: const Bond(0, 1),
              1: const Bond(2, 3),
              2: const Bond(1, 4),
            },
          ),
        ),
      );
    }

    test('Bring to Front draws a bond in front of those it crosses', () {
      final editor = crossing();
      expect(editor.canBringBondToFront(0), isTrue);
      expect(editor.canMoveBondToBack(0), isFalse);

      editor.bringBondToFront(0);

      expect(editor.molecule.bonds.keys, [1, 2, 0]);
      expect(editor.canBringBondToFront(0), isFalse);
      expect(editor.canMoveBondToBack(0), isTrue);
      editor.undo();
      expect(editor.molecule.bonds.keys, [0, 1, 2]);
    });

    test('Move to Back draws a bond behind those it crosses', () {
      final editor = crossing();
      editor.moveBondToBack(1);
      expect(editor.molecule.bonds.keys, [1, 0, 2]);
    });

    test('a bond crossing nothing offers neither', () {
      final editor = crossing();
      expect(editor.canBringBondToFront(2), isFalse);
      expect(editor.canMoveBondToBack(2), isFalse);
      final before = editor.molecule;
      editor.bringBondToFront(2);
      expect(editor.molecule, same(before));
    });
  });

  group('double bond side', () {
    final carbon = ChemicalElement.parse('C');
    // Propene, with the methyl above the double bond's begin.
    Editor propene() => Editor()
      ..load(
        Document(
          molecule: Molecule(
            atoms: {
              0: Atom(carbon),
              1: Atom(carbon, position: const Point2(modelBondLength, 0)),
              2: Atom(carbon, position: unitAt(math.pi / 3) * modelBondLength),
            },
            bonds: {
              0: const Bond(0, 1, order: BondOrder.double),
              1: const Bond(0, 2),
            },
          ),
        ),
      );

    test('switches the second line to the other side and back', () {
      final editor = propene();
      expect(editor.canSwitchDoubleBondSide(0), isTrue);

      editor.switchDoubleBondSide(0);
      expect(editor.molecule.bonds[0]!.doubleBondSide, DoubleBondSide.right);
      editor.switchDoubleBondSide(0);
      expect(editor.molecule.bonds[0]!.doubleBondSide, DoubleBondSide.left);
      editor.undo();
      expect(editor.molecule.bonds[0]!.doubleBondSide, DoubleBondSide.right);
    });

    test('keeps the side once the bonds around it change', () {
      final editor = propene()..switchDoubleBondSide(0);
      // A second neighbour above would draw the line above again.
      click(editor, const Point2(modelBondLength, 0));
      expect(editor.molecule.bonds[0]!.doubleBondSide, DoubleBondSide.right);
    });

    test('a centred double bond or a single bond has no side to switch', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      expect(editor.canSwitchDoubleBondSide(0), isFalse);
      editor.setBondOrder(0, BondOrder.double);
      expect(editor.canSwitchDoubleBondSide(0), isFalse);
      final before = editor.molecule;
      editor.switchDoubleBondSide(0);
      expect(editor.molecule, same(before));
    });

    test('another bond order makes the side automatic again', () {
      final editor = propene()
        ..switchDoubleBondSide(0)
        ..setBondOrder(0, BondOrder.single)
        ..setBondOrder(0, BondOrder.double);
      expect(editor.molecule.bonds[0]!.doubleBondSide, isNull);
    });
  });

  group('wedges', () {
    Editor bond() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      return editor;
    }

    test('makes a bond a single wedge pointing at where it was drawn from', () {
      final editor = bond();
      editor.setBondOrder(0, BondOrder.double);

      editor.setBondStereo(0, BondStereo.wedge);

      final wedge = editor.molecule.bonds[0]!;
      expect(wedge.order, BondOrder.single);
      expect(wedge.stereo, BondStereo.wedge);
      expect((wedge.begin, wedge.end), (0, 1));
    });

    test('turns a wedge or hash around when chosen again', () {
      final editor = bond();
      editor
        ..setBondStereo(0, BondStereo.hash)
        ..setBondStereo(0, BondStereo.hash);

      final hash = editor.molecule.bonds[0]!;
      expect((hash.begin, hash.end), (1, 0));
      expect(hash.stereo, BondStereo.hash);
      editor.undo();
      expect(editor.molecule.bonds[0]!.begin, 0);
    });

    test('leaves a wavy bond as it is when chosen again', () {
      final editor = bond();
      editor.setBondStereo(0, BondStereo.wavy);
      final wavy = editor.molecule;

      editor.setBondStereo(0, BondStereo.wavy);

      expect(editor.molecule, same(wavy));
    });

    test('clicking a wedge or hash turns it around', () {
      final editor = bond();
      editor.setBondStereo(0, BondStereo.hash);
      final middle = positionOf(editor, 1) * 0.5;

      click(editor, middle);
      final hash = editor.molecule.bonds[0]!;
      expect((hash.begin, hash.end), (1, 0));
      expect(hash.stereo, BondStereo.hash);

      click(editor, middle);
      expect(editor.molecule.bonds[0]!.begin, 0);
    });

    test('perspective bonds turn around, bold ones stay', () {
      final editor = bond();
      editor
        ..setBondStereo(0, BondStereo.perspective)
        ..setBondStereo(0, BondStereo.perspective);
      expect(editor.molecule.bonds[0]!.begin, 1);
      click(editor, positionOf(editor, 1) * 0.5);
      expect(editor.molecule.bonds[0]!.begin, 0);

      editor.setBondStereo(0, BondStereo.bold);
      final bold = editor.molecule;
      editor.setBondStereo(0, BondStereo.bold);
      click(editor, positionOf(editor, 1) * 0.5);
      expect(editor.molecule, same(bold));
    });

    test('clicking a wavy bond changes nothing', () {
      final editor = bond();
      editor.setBondStereo(0, BondStereo.wavy);
      final wavy = editor.molecule;

      click(editor, positionOf(editor, 1) * 0.5);

      expect(editor.molecule, same(wavy));
    });

    test('a bond order makes a wedge plain again', () {
      final editor = bond();
      editor.setBondStereo(0, BondStereo.wedge);

      editor.setBondOrder(0, BondOrder.single);

      expect(editor.molecule.bonds[0]!.stereo, BondStereo.none);
    });
  });

  group('selection', () {
    /// Ethane, with the second carbon up and to the right of the first, and
    /// a lone carbon far below.
    Editor ethaneAndMethane() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, const Point2(0, -6));
      return editor;
    }

    void selectEthane(Editor editor) =>
        drag(editor, const Point2(-1, -1), const Point2(3, 2));

    Point2 pageCentreOfSelection(Editor editor) {
      final bounds = editor.selectionBounds!;
      return (bounds.topLeft + bounds.bottomRight) * 0.5;
    }

    /// Turns the selection by [degrees], anticlockwise, by dragging its
    /// rotation handle around its middle.
    void turnByHandle(Editor editor, Point2 centre, double degrees) {
      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      final from = pageToModel(handle.centre) - pageToModel(centre);
      final angle = degrees * math.pi / 180;
      final to = Point2(
        from.x * math.cos(angle) - from.y * math.sin(angle),
        from.x * math.sin(angle) + from.y * math.cos(angle),
      );
      final target = modelToPage(pageToModel(centre) + to);
      editor
        ..press(handle.centre)
        ..move(target)
        ..release(target);
    }

    test('a drag from empty space selects the atoms inside', () {
      final editor = ethaneAndMethane();
      final before = editor.molecule;

      selectEthane(editor);

      expect(editor.molecule, same(before));
      expect(editor.selectedAtomIds, {0, 1});
      expect(editor.drawing.whereType<SelectedAtomOp>(), hasLength(2));
      expect(editor.drawing.whereType<SelectedBondOp>(), hasLength(1));
      expect(editor.drawing.whereType<RotationHandleOp>(), hasLength(1));
      editor.undo();
      expect(editor.molecule.atoms, hasLength(2));
    });

    test('Select in a popup selects just that item, as a full selection', () {
      final editor = ethaneAndMethane();
      final bond = editor.molecule.bonds.values.single;

      editor.select(atoms: {bond.begin, bond.end, 99});

      expect(editor.selectedAtomIds, {bond.begin, bond.end});
      expect(editor.drawing.whereType<SelectedBondOp>(), hasLength(1));
      expect(editor.drawing.whereType<RotationHandleOp>(), hasLength(1));
    });

    test('shows the rectangle and what it would select while dragging', () {
      final editor = ethaneAndMethane();

      editor
        ..press(modelToPage(const Point2(-1, -1)))
        ..move(modelToPage(const Point2(3, 2)));

      expect(editor.drawing.whereType<SelectionBoxOp>(), hasLength(1));
      expect(editor.drawing.whereType<SelectedAtomOp>(), hasLength(2));
      expect(editor.drawing.whereType<LineOp>(), hasLength(1));
      expect(editor.selectedAtomIds, isEmpty);
    });

    test('dragging a selected atom moves the selection in one step', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final before = editor.molecule;
      final second = positionOf(editor, 1);

      drag(editor, origin, const Point2(2, 1));

      expectPoint(positionOf(editor, 0), const Point2(2, 1));
      expectPoint(positionOf(editor, 1), second + const Point2(2, 1));
      expectPoint(positionOf(editor, 2), const Point2(0, -6));
      expect(editor.molecule.bonds, hasLength(1));
      expect(editor.selectedAtomIds, {0, 1});
      editor.undo();
      expect(editor.molecule, same(before));
    });

    test('dragging from empty space inside its box moves it too', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final inside = editor.selectionBounds!.topLeft + const Point2(1, 1);
      expect(editor.itemAt(inside), (atomId: null, bondId: null));

      editor
        ..press(inside)
        ..move(inside + const Point2(30, 0))
        ..release(inside + const Point2(30, 0));

      expect(
        positionOf(editor, 0).x,
        closeTo(pageToModel(const Point2(30, 0)).x, 1e-9),
      );
    });

    test('a click on the selection or away from it only clears it', () {
      final editor = ethaneAndMethane();
      final before = editor.molecule;

      selectEthane(editor);
      click(editor, origin);
      expect(editor.selectedAtomIds, isEmpty);

      selectEthane(editor);
      click(editor, const Point2(10, 10));
      expect(editor.selectedAtomIds, isEmpty);

      selectEthane(editor);
      click(editor, const Point2(0, -6));
      expect(editor.selectedAtomIds, isEmpty);

      expect(editor.molecule, same(before));
    });

    test('a drag from an atom outside it draws a bond and clears it', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);

      drag(editor, const Point2(0, -6), const Point2(3, -6));

      expect(editor.molecule.bonds, hasLength(2));
      expect(editor.selectedAtomIds, isEmpty);
    });

    test('Delete deletes it in one step, keeping what is outside', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final before = editor.molecule;

      expect(editor.deleteHovered(), isTrue);

      expect(editor.molecule.atoms.keys, [2]);
      expect(editor.selectedAtomIds, isEmpty);
      editor.undo();
      expect(editor.molecule, same(before));
    });

    test('Select All selects every atom, and clearing it changes nothing', () {
      final editor = ethaneAndMethane();
      final before = editor.molecule;

      expect(editor.selectAll(), isTrue);
      expect(editor.selectedAtomIds, {0, 1, 2});
      expect(editor.clearSelection(), isTrue);
      expect(editor.clearSelection(), isFalse);

      expect(editor.molecule, same(before));
      expect(Editor().selectAll(), isFalse);
    });

    test('the rotation handle turns it in 15° steps around its middle', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      final centre = pageToModel(pageCentreOfSelection(editor));
      final first = positionOf(editor, 0);
      final second = positionOf(editor, 1);

      // A quarter turn clockwise from the handle, and a little more.
      final start = (pageToModel(handle.centre) - centre).angle;
      final to = modelToPage(centre + unitAt(start - math.pi / 2 - 0.03) * 3);
      editor
        ..press(handle.centre)
        ..move(to)
        ..release(to);

      Point2 turned(Point2 point) {
        final d = point - centre;
        return Point2(centre.x + d.y, centre.y - d.x);
      }

      expectPoint(positionOf(editor, 0), turned(first));
      expectPoint(positionOf(editor, 1), turned(second));
      expectPoint(positionOf(editor, 2), const Point2(0, -6));
      expect(editor.selectedAtomIds, {0, 1});
      expect(editor.drawing.whereType<SelectionOp>(), isNotEmpty);
    });

    test('a click on the rotation handle keeps it', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      final before = editor.molecule;

      editor
        ..press(handle.centre)
        ..release(handle.centre);

      expect(editor.molecule, same(before));
      expect(editor.selectedAtomIds, {0, 1});
    });

    test('turns charges dragged by hand with their atoms', () {
      final editor = Editor();
      click(editor, origin);
      final atom = editor.molecule.atoms[0]!;
      editor.load(
        Document(
          molecule: editor.molecule.replaceAtom(
            0,
            Atom(
              atom.element,
              position: atom.position,
              charge: 1,
              chargeAngle: 170,
            ),
          ),
        ),
      );
      editor.selectAll();

      turnByHandle(editor, pageCentreOfSelection(editor), 30);

      expect(editor.molecule.atoms[0]!.chargeAngle, -160);
    });

    void selectAround(Editor editor, Point2 from, Point2 to) =>
        drag(editor, from, to);

    test('dropped onto an atom, a selected atom merges into it', () {
      final editor = ethaneAndMethane();
      selectAround(editor, const Point2(-1, -7), const Point2(1, -5));
      expect(editor.selectedAtomIds, {2});

      editor
        ..press(modelToPage(const Point2(0, -6)))
        ..move(modelToPage(const Point2(0.1, 0.1)));
      expect(editor.drawing.whereType<AtomHighlightOp>(), hasLength(1));
      editor.release(modelToPage(const Point2(0.1, 0.1)));

      expect(editor.molecule.atoms.keys, unorderedEquals([0, 1]));
      expectPoint(positionOf(editor, 0), origin);
      expect(editor.selectedAtomIds, {0});
    });

    test('a bond dropped onto a bond merges both ends, keeping one bond', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, const Point2(0, -6));
      click(editor, const Point2(0, -6));
      selectAround(editor, const Point2(-1, -7), const Point2(3, -4));
      expect(editor.selectedAtomIds, {2, 3});

      drag(editor, const Point2(0, -6), const Point2(0.05, 0));

      expect(editor.molecule.atoms.keys, unorderedEquals([0, 1]));
      expect(editor.molecule.bonds, hasLength(1));
      expect(editor.selectedAtomIds, {0, 1});
    });

    test('a labelled atom dropped onto a plain carbon keeps its label', () {
      final editor = ethaneAndMethane();
      editor.setAtomLabel(2, 'OH');
      selectAround(editor, const Point2(-1, -7), const Point2(1, -5));

      drag(editor, const Point2(0, -6), positionOf(editor, 1));

      expect(editor.molecule.atoms, hasLength(2));
      expect(editor.molecule.atoms[1]!.element.symbol, 'O');
      expect(editor.molecule.bonds.values.single.otherAtom(1), 0);
    });

    test('a dragged selection snaps onto an atom it comes near', () {
      final editor = ethaneAndMethane();
      selectAround(editor, const Point2(-1, -7), const Point2(1, -5));

      editor
        ..press(modelToPage(const Point2(0, -6)))
        ..move(modelToPage(const Point2(0.6, 0.2)));
      final preview = editor.drawing.whereType<SelectedAtomOp>().single;
      expectPoint(preview.frame.position, modelToPage(origin));
      editor.release(modelToPage(const Point2(0.6, 0.2)));

      expect(editor.molecule.atoms.keys, unorderedEquals([0, 1]));
      expectPoint(positionOf(editor, 0), origin);
    });

    test('without snapping, as with Shift, it lands where it is dropped', () {
      final editor = ethaneAndMethane();
      selectAround(editor, const Point2(-1, -7), const Point2(1, -5));
      editor.snaps = false;

      drag(editor, const Point2(0, -6), const Point2(0.6, 0.2));

      expect(editor.molecule.atoms, hasLength(3));
      expectPoint(positionOf(editor, 2), const Point2(0.6, 0.2));
    });

    test('without snapping, its handle turns it freely', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      final centre = pageToModel(pageCentreOfSelection(editor));
      final first = positionOf(editor, 0);
      editor.snaps = false;

      // A tenth of a radian clockwise from the handle.
      final start = (pageToModel(handle.centre) - centre).angle;
      final to = centre + unitAt(start - 0.1) * 3;
      editor
        ..press(handle.centre)
        ..move(modelToPage(to))
        ..release(modelToPage(to));

      expect(
        positionOf(editor, 0).distanceTo(centre),
        closeTo(first.distanceTo(centre), 1e-9),
      );
      expect(
        (positionOf(editor, 0) - centre).angle - (first - centre).angle,
        closeTo(-0.1, 0.01),
      );
    });

    test('with Shift, a drag from empty space adds to it', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      editor.extendsSelection = true;

      selectAround(editor, const Point2(-1, -7), const Point2(1, -5));

      expect(editor.selectedAtomIds, {0, 1, 2});
    });

    test('with Shift, dragging a bond moves its structure freely', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      final middle = positionOf(editor, 1) * 0.5;
      editor
        ..extendsSelection = true
        ..snaps = false;

      drag(editor, middle, middle + const Point2(3, 2));

      expect(editor.molecule.atoms, hasLength(2));
      expectPoint(positionOf(editor, 0), const Point2(3, 2));
      expect(editor.selectedAtomIds, isEmpty);
    });

    test('with Shift, a click on a structure with nothing selected adds all '
        'of it while a whole structure is selected', () {
      final c = ChemicalElement.parse('C');
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(c),
                1: Atom(c, position: const Point2(1.5, 0)),
                2: Atom(c, position: const Point2(0, 4)),
                3: Atom(c, position: const Point2(1.5, 4)),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(2, 3)},
            ),
          ),
        )
        ..select(atoms: {0, 1})
        ..extendsSelection = true;

      click(editor, const Point2(0, 4));
      expect(editor.selectedAtomIds, {0, 1, 2, 3});
      // Once any of it is selected, a click takes out just the atom.
      click(editor, const Point2(0, 4));
      expect(editor.selectedAtomIds, {0, 1, 3});

      // Without a whole structure selected, a click adds just the atom.
      editor.select(atoms: {0});
      click(editor, const Point2(0, 4));
      expect(editor.selectedAtomIds, {0, 2});
    });

    test('with Shift, a click adds an atom or bond, or takes it out', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final before = editor.molecule;
      editor.extendsSelection = true;

      click(editor, const Point2(0, -6));
      expect(editor.selectedAtomIds, {0, 1, 2});
      click(editor, origin);
      expect(editor.selectedAtomIds, {1, 2});
      click(editor, positionOf(editor, 1) * 0.5);
      expect(editor.selectedAtomIds, {0, 1, 2});
      click(editor, positionOf(editor, 1) * 0.5);
      expect(editor.selectedAtomIds, {2});
      click(editor, const Point2(10, 10));
      expect(editor.selectedAtomIds, {2});

      expect(editor.molecule, same(before));
    });

    test('a selected bond snaps onto a bond its ends come near', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, const Point2(0, -6));
      drag(editor, const Point2(0, -6), const Point2(modelBondLength, -6));
      selectAround(editor, const Point2(-1, -7), const Point2(3, -5));
      expect(editor.selectedAtomIds, {2, 3});

      drag(editor, const Point2(0, -6), const Point2(0.1, 0.1));

      expect(editor.molecule.atoms.keys, unorderedEquals([0, 1]));
      expect(editor.molecule.bonds, hasLength(1));
    });

    test('a dragged selection stays on the page in view', () {
      final editor = ethaneAndMethane();
      editor.visiblePage = (
        topLeft: const Point2(0, 0),
        bottomRight: const Point2(400, 300),
      );
      final start = modelToPage(origin);
      // Moves the drawing into view first, as the page starts at 0, 0.
      editor.selectAll();
      editor
        ..press(start)
        ..move(start + const Point2(100, 150))
        ..release(start + const Point2(100, 150));
      final ethane = modelToPage(positionOf(editor, 0));

      editor
        ..press(ethane)
        ..move(ethane + const Point2(-500, -500))
        ..release(ethane + const Point2(-500, -500));

      final bounds = editor.selectionBounds!;
      expect(bounds.topLeft.x, closeTo(0, 1e-9));
      expect(bounds.topLeft.y, closeTo(0, 1e-9));
      // No room above, so the handle moves to its right.
      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      expect(handle.centre.x, greaterThan(bounds.bottomRight.x));
      editor.hover(handle.centre);
      expect(editor.hoveredSelectionPart, SelectionPart.rotationHandle);
    });

    test('a bond joining it to the rest snaps to length and angle', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      click(editor, positionOf(editor, 1));
      final end = positionOf(editor, 2);
      final anchor = positionOf(editor, 1);
      selectAround(
        editor,
        end - const Point2(0.6, 0.6),
        end + const Point2(0.6, 0.6),
      );

      drag(editor, end, anchor + const Point2(1.6, 0.05));

      expectPoint(positionOf(editor, 2), anchor + const Point2(1.5, 0));

      editor.snaps = false;
      drag(editor, positionOf(editor, 2), anchor + const Point2(1.9, 0.6));
      expectPoint(positionOf(editor, 2), anchor + const Point2(1.9, 0.6));
    });

    test('a press on the drawn rotation handle grabs it', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final handle = editor.drawing.whereType<RotationHandleOp>().single;

      editor.hover(handle.centre);

      expect(editor.hoveredSelectionPart, SelectionPart.rotationHandle);
    });

    test('the rotation handle comes before an atom under it', () {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      // Up to just above ethane, leaving out the atom placed above it.
      final corner = Point2(3, positionOf(editor, 1).y + 0.3);
      drag(editor, const Point2(-1, -1), corner);
      final place = editor.drawing.whereType<RotationHandleOp>().single.centre;
      editor.clearSelection();
      click(editor, pageToModel(place));
      expect(editor.molecule.atoms, hasLength(3));
      drag(editor, const Point2(-1, -1), corner);
      expect(editor.selectedAtomIds, {0, 1});
      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      expectPoint(handle.centre, place);
      final outside = positionOf(editor, 2);

      expect(editor.drawing.last, isA<RotationHandleOp>());
      editor.hover(handle.centre);
      expect(editor.hoveredSelectionPart, SelectionPart.rotationHandle);
      final centre = pageCentreOfSelection(editor);
      turnByHandle(editor, centre, 90);

      expect(editor.molecule.atoms, hasLength(3));
      expectPoint(positionOf(editor, 2), outside);
      expect(editor.selectedAtomIds, {0, 1});
    });

    test('the rotation handle is centred above the selection', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final rotation = editor.drawing.whereType<RotationHandleOp>().single;
      final bounds = editor.selectionBounds!;

      expect(
        rotation.centre.x,
        closeTo((bounds.topLeft.x + bounds.bottomRight.x) / 2, 1e-9),
      );
      expect(rotation.centre.y, lessThan(bounds.topLeft.y));
    });

    test('Mirror reflects it left to right', () {
      final carbon = ChemicalElement.parse('C');
      final oxygen = ChemicalElement.parse('O');
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon),
                1: Atom(carbon, position: const Point2(1.299, 0.75)),
                2: Atom(oxygen, position: const Point2(2.598, 0)),
                3: Atom(carbon, position: const Point2(1.299, 2.25)),
                4: Atom(
                  carbon,
                  position: const Point2(0, -6),
                  charge: 1,
                  chargeAngle: 30,
                ),
              },
              bonds: {
                0: const Bond(0, 1, stereo: BondStereo.wedge),
                1: const Bond(
                  1,
                  2,
                  order: BondOrder.double,
                  doubleBondSide: DoubleBondSide.left,
                ),
                2: const Bond(1, 3),
              },
            ),
          ),
        )
        ..selectAll();
      final middle = pageToModel(pageCentreOfSelection(editor)).x;
      final before = editor.molecule;

      expect(editor.canReflectSelection, isTrue);
      expect(editor.reflectSelection(), isTrue);

      for (final id in before.atoms.keys) {
        final was = before.atoms[id]!.position;
        expectPoint(positionOf(editor, id), Point2(2 * middle - was.x, was.y));
      }
      // Mirrored, wedges stay, so the stereocentre inverts.
      expect(editor.molecule.bonds[0]!.stereo, BondStereo.wedge);
      expect(editor.molecule.bonds[1]!.doubleBondSide, DoubleBondSide.right);
      expect(editor.molecule.atoms[4]!.chargeAngle, 150);
      expect(editor.selectedAtomIds, before.atoms.keys.toSet());

      editor.undo();
      expect(editor.molecule, same(before));
    });

    test('a selection of texts alone can\'t be mirrored', () {
      final editor = Editor()
        ..load(
          Document(
            texts: {
              0: TextItem(const [TextRun('rt')], position: const Point2(0, 0)),
            },
          ),
        )
        ..selectAll();
      expect(editor.canReflectSelection, isFalse);
      expect(editor.reflectSelection(), isFalse);
    });

    test('without a selection there is nothing to reflect', () {
      final editor = Editor();
      expect(editor.canReflectSelection, isFalse);
      expect(editor.reflectSelection(), isFalse);
    });

    test('exports leave it out', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);

      expect(editor.exportDrawing.whereType<SelectionOp>(), isEmpty);
    });

    test('undo and redo keep it, without atoms they take away', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      drag(editor, origin, const Point2(2, 1));

      editor.undo();
      expect(editor.selectedAtomIds, {0, 1});
      editor.redo();
      expect(editor.selectedAtomIds, {0, 1});

      editor
        ..selectAll()
        ..undo()
        ..undo();
      expect(editor.selectedAtomIds, {0, 1});
      editor.load(Document());
      expect(editor.selectedAtomIds, isEmpty);
    });

    test('arrow key nudges move it, in one undo step', () {
      final editor = ethaneAndMethane();
      selectEthane(editor);
      final before = editor.molecule;
      final start = modelToPage(origin);

      expect(editor.nudgeSelection(const Point2(1, 0)), isTrue);
      expect(editor.nudgeSelection(const Point2(1, 0)), isTrue);

      expectPoint(
        modelToPage(positionOf(editor, 0)),
        start + const Point2(2, 0),
      );
      expectPoint(positionOf(editor, 2), const Point2(0, -6));
      editor.undo();
      expect(editor.molecule, same(before));
      editor.clearSelection();
      expect(editor.nudgeSelection(const Point2(1, 0)), isFalse);
    });

    test('a caption follows its structure on every nudge', () {
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(
                  ChemicalElement.parse('C'),
                  position: const Point2(0, 0),
                ),
                1: Atom(
                  ChemicalElement.parse('C'),
                  position: const Point2(1.5, 0),
                ),
              },
              bonds: {0: const Bond(0, 1)},
            ),
            texts: {
              0: TextItem(
                const [TextRun('1')],
                position: const Point2(0.75, -2),
                captionOf: 0,
              ),
            },
          ),
        );
      editor
        ..press(const Point2(-6, -6))
        ..move(const Point2(22, 6))
        ..release(const Point2(22, 6));
      expect(editor.selectedAtomIds, {0, 1});
      expect(editor.selectedTextIds, isEmpty);
      Point2 gap() =>
          editor.document.texts[0]!.position - positionOf(editor, 0);
      // The first nudge lays the caption out under its structure.
      editor.nudgeSelection(const Point2(5, 0));
      final before = gap();

      editor
        ..nudgeSelection(const Point2(5, 0))
        ..nudgeSelection(const Point2(0, 5));

      expectPoint(gap(), before);
      editor.undo();
      expectPoint(positionOf(editor, 0), const Point2(0, 0));
    });

    test('turning keeps it on the page in view', () {
      final editor = Editor()
        ..visiblePage = (
          topLeft: const Point2(0, 0),
          bottomRight: const Point2(400, 300),
        );
      click(editor, const Point2(5, -2));
      drag(editor, const Point2(5, -2), const Point2(5 + modelBondLength, -2));
      editor.selectAll();
      // A long bond near the top, turned upright, would reach above it.
      for (var i = 0; i < 3; i++) {
        editor.nudgeSelection(const Point2(0, -10));
      }
      expect(editor.selectionBounds!.topLeft.y, closeTo(0, 1e-9));

      final handle = editor.drawing.whereType<RotationHandleOp>().single;
      final centre = pageToModel(pageCentreOfSelection(editor));
      editor
        ..press(handle.centre)
        ..move(modelToPage(centre + const Point2(3, 0)))
        ..release(modelToPage(centre + const Point2(3, 0)));
      expect(editor.selectionBounds!.topLeft.y, greaterThanOrEqualTo(-1e-9));
      expect(editor.selectionBounds!.topLeft.x, greaterThanOrEqualTo(-1e-9));
    });
  });

  group('aligning and distributing', () {
    final carbon = ChemicalElement.parse('C');

    /// An ethane, level, for each of [lefts], its left atom there, with
    /// atom ids 2i and 2i + 1.
    Editor ethanes(List<Point2> lefts, {List<ItemGroup> groups = const []}) {
      final atoms = <int, Atom>{};
      final bonds = <int, Bond>{};
      for (final (i, left) in lefts.indexed) {
        atoms[2 * i] = Atom(carbon, position: left);
        atoms[2 * i + 1] = Atom(
          carbon,
          position: left + const Point2(modelBondLength, 0),
        );
        bonds[i] = Bond(2 * i, 2 * i + 1);
      }
      return Editor()
        ..load(
          Document(
            molecule: Molecule(atoms: atoms, bonds: bonds),
            groups: groups,
          ),
        )
        ..selectAll();
    }

    test('Left lines up left edges with the leftmost, in one undo step', () {
      final editor = ethanes([
        origin,
        const Point2(3, -3),
        const Point2(1, -6),
      ]);
      final before = editor.document;
      expect(editor.canAlignSelection, isTrue);

      expect(editor.alignSelection(ItemAlignment.left), isTrue);
      for (final id in [0, 2, 4]) {
        expect(positionOf(editor, id).x, closeTo(0, 1e-9));
      }
      expectPoint(positionOf(editor, 2), const Point2(0, -3));
      editor.undo();
      expect(editor.document, same(before));
    });

    test('Right and Top line up the other edges', () {
      final editor = ethanes([origin, const Point2(3, -3)])
        ..alignSelection(ItemAlignment.right)
        ..alignSelection(ItemAlignment.top);
      expectPoint(positionOf(editor, 0), const Point2(3, 0));
      expectPoint(positionOf(editor, 2), const Point2(3, 0));
    });

    test('Centre and Middle line up middles', () {
      final editor = ethanes([origin, const Point2(3, -3)])
        ..alignSelection(ItemAlignment.centre)
        ..alignSelection(ItemAlignment.middle);
      expectPoint(positionOf(editor, 0), const Point2(1.5, -1.5));
      expectPoint(positionOf(editor, 2), const Point2(1.5, -1.5));
    });

    test('Middle lines up the letters of CH₄, as label and as text, not '
        'their 4', () {
      final editor = ethanes([origin]);
      final (molecule, methane) = editor.molecule.addAtom(
        Atom(carbon, position: const Point2(5, -2)),
      );
      editor.load(Document(molecule: molecule));
      final text = editor.setText(
        null,
        modelToPage(const Point2(10, 3)),
        const [
          TextRun('CH'),
          TextRun('4', script: TextScript.subscript),
        ],
      )!;
      editor
        ..selectAll()
        ..alignSelection(ItemAlignment.middle);

      final row = modelToPage(positionOf(editor, 0)).y;
      expect(modelToPage(positionOf(editor, methane)).y, closeTo(row, 1e-9));
      expect(editor.pageAnchorOf(text).y, closeTo(row, 1e-9));
    });

    test('Middle lines a text up by its first line, as rows do', () {
      final editor = ethanes([origin]);
      final id = editor.setText(null, modelToPage(const Point2(-6, 2)), const [
        TextRun('A\nB'),
      ])!;
      editor
        ..selectAll()
        ..alignSelection(ItemAlignment.middle);

      expect(
        editor.pageAnchorOf(id).y,
        closeTo(modelToPage(positionOf(editor, 0)).y, 1e-9),
      );
    });

    test('Distribute spaces items evenly in their order, keeping the ends', () {
      final editor = ethanes([
        origin,
        const Point2(10, -1),
        const Point2(3, -2),
      ]);
      expect(editor.canDistributeSelection, isTrue);
      expect(editor.distributeSelection(horizontally: true), isTrue);
      expectPoint(positionOf(editor, 0), origin);
      expectPoint(positionOf(editor, 2), const Point2(10, -1));
      expectPoint(positionOf(editor, 4), const Point2(5, -2));
    });

    test('Distribute keeps rows apart, each spaced on its own', () {
      final editor = Editor();
      for (final at in const [
        Point2(0, 0),
        Point2(10, 0),
        Point2(100, 0),
        Point2(0, 50),
        Point2(80, 50),
        Point2(100, 50),
      ]) {
        editor.setText(null, at, const [TextRun('A')]);
      }
      editor.selectAll();

      expect(editor.distributeSelection(horizontally: true), isTrue);
      expect(editor.pageAnchorOf(1).x, closeTo(50, 1e-9));
      expect(editor.pageAnchorOf(1).y, closeTo(0, 1e-9));
      expect(editor.pageAnchorOf(4).x, closeTo(50, 1e-9));
      expect(editor.pageAnchorOf(4).y, closeTo(50, 1e-9));
    });

    test('a group is one item and moves as one', () {
      final editor = ethanes(
        [origin, const Point2(3, -3), const Point2(6, -6)],
        groups: [
          ItemGroup(atoms: {0, 2}),
        ],
      );
      expect(editor.canAlignSelection, isTrue);
      expect(editor.canDistributeSelection, isFalse);

      editor.alignSelection(ItemAlignment.right);
      expectPoint(positionOf(editor, 0), const Point2(3, 0));
      expectPoint(positionOf(editor, 2), const Point2(6, -3));
      expectPoint(positionOf(editor, 4), const Point2(6, -6));
    });

    test('a partly selected structure counts whole, and one alone does not '
        'align', () {
      final editor = ethanes([origin, const Point2(3, -3)])..clearSelection();
      drag(editor, const Point2(-1, 1), const Point2(0.5, -0.5));
      expect(editor.selectedAtomIds, {0});
      expect(editor.canAlignSelection, isFalse);
      expect(editor.alignSelection(ItemAlignment.left), isFalse);
    });

    test('a structure aligns by its box without its captions, which '
        'follow it', () {
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: Atom(carbon, position: origin),
                1: Atom(carbon, position: const Point2(1.5, 0)),
                2: Atom(carbon, position: const Point2(3, -4)),
                3: Atom(carbon, position: const Point2(4.5, -4)),
              },
              bonds: {0: const Bond(0, 1), 1: const Bond(2, 3)},
            ),
            texts: {
              0: TextItem(
                const [TextRun('a long caption under it')],
                position: const Point2(0.75, -1.5),
                captionOf: 0,
              ),
            },
          ),
        )
        ..selectAll();
      editor.alignSelection(ItemAlignment.left);
      expectPoint(positionOf(editor, 0), origin);
      expectPoint(positionOf(editor, 2), const Point2(0, -4));
      expect(editor.document.texts[0]!.position.x, closeTo(0.75, 1e-9));
    });
  });

  group('custom templates', () {
    /// Ethane, with room around it in view, as a template dragged beside it
    /// is kept in view.
    Editor ethane() {
      final editor = Editor()
        ..visiblePage = (
          topLeft: const Point2(-200, -150),
          bottomRight: const Point2(400, 300),
        );
      click(editor, origin);
      drag(editor, origin, const Point2(modelBondLength, 0));
      return editor..clearSelection();
    }

    final template = (ethane()..selectAll()).selectedPart!;

    Point2 middleOf(Editor editor) {
      final bounds = editor.selectionBounds!;
      return (bounds.topLeft + bounds.bottomRight) * 0.5;
    }

    test('a clicked one goes into free space, selected, in one step', () {
      final editor = ethane();

      expect(editor.addTemplateAt(template, modelToPage(origin)), isTrue);

      expect(editor.molecule.atoms, hasLength(4));
      expect(editor.selectedAtomIds, hasLength(2));
      expect(editor.selectedAtomIds.intersection({0, 1}), isEmpty);
      editor.undo();
      expect(editor.molecule.atoms, hasLength(2));
    });

    test('a dragged one is moved as a selection, added in one step', () {
      final editor = ethane();
      const pointer = Point2(300, 200);

      editor.dragTemplate(template, pointer);

      expect(editor.molecule.atoms, hasLength(4));
      expectPoint(middleOf(editor), pointer);
      editor.dragTemplate(template, pointer + const Point2(20, 0));
      expect(editor.dropTemplate(), isTrue);
      expect(editor.molecule.atoms, hasLength(4));
      expectPoint(middleOf(editor), pointer + const Point2(20, 0));
      expect(editor.selectedAtomIds, hasLength(2));
      editor.undo();
      expect(editor.molecule.atoms, hasLength(2));
      expect(editor.canUndo, isTrue);
    });

    test('a dropped one snaps onto atoms near it and merges', () {
      final editor = ethane();

      editor
        ..dragTemplate(
          template,
          modelToPage(const Point2(modelBondLength * 1.5 + 0.1, 0.1)),
        )
        ..dropTemplate();

      expect(editor.molecule.atoms, hasLength(3));
      expect(editor.molecule.bonds, hasLength(2));
      expect(editor.selectedAtomIds, contains(1));
    });

    test('a number key places one centred on the pointer, in one step', () {
      final editor = ethane();
      const pointer = Point2(300, 200);
      editor.hover(pointer);

      expect(editor.placeTemplateAtPointer(template), isTrue);

      expect(editor.molecule.atoms, hasLength(4));
      expectPoint(middleOf(editor), pointer);
      editor.undo();
      expect(editor.molecule.atoms, hasLength(2));
    });

    test('leaving the canvas takes it out again', () {
      final editor = ethane();
      final before = editor.document;

      editor
        ..dragTemplate(template, const Point2(300, 200))
        ..dragTemplate(template, null);

      expect(editor.document, same(before));
      expect(editor.dropTemplate(), isFalse);
      expect(editor.selectedAtomIds, isEmpty);
    });

    test('Esc takes it out until the drag ends', () {
      final editor = ethane();
      final before = editor.document;

      editor
        ..dragTemplate(template, const Point2(300, 200))
        ..cancel()
        ..dragTemplate(template, const Point2(310, 200));

      expect(editor.document, same(before));
      expect(editor.dropTemplate(), isFalse);
      editor.dragTemplate(template, const Point2(300, 200));
      expect(editor.molecule.atoms, hasLength(4));
    });
  });

  group('save as group', () {
    Editor propane() {
      final editor = Editor();
      click(editor, origin);
      drag(editor, origin, const Point2(modelBondLength, 0));
      drag(
        editor,
        const Point2(modelBondLength, 0),
        const Point2(2 * modelBondLength, 0),
      );
      return editor..clearSelection();
    }

    test('needs the selection joined to the rest by one bond', () {
      final editor = propane();
      final ids = editor.molecule.atoms.keys.toList();

      expect(editor.selectionAsGroup.problem, contains('Select'));
      editor.selectAll();
      expect(editor.selectionAsGroup.problem, contains('nothing outside'));
      editor.select(atoms: {ids[1]});
      expect(editor.selectionAsGroup.problem, contains('2 bonds'));
    });

    test('marks where the bond leaves with an attachment point', () {
      final editor = propane();
      final ids = editor.molecule.atoms.keys.toList();
      editor.select(atoms: {ids[1], ids[2]});

      final (:group, :problem) = editor.selectionAsGroup;

      expect(problem, isNull);
      expect(group!.atoms, hasLength(3));
      expect(group.bonds, hasLength(2));
      expect(isAttachmentPoint(group.atoms[ids[0]]!), isTrue);
      expect(editor.molecule.atoms, hasLength(3));
    });
  });

  group('groups from the panel', () {
    test('one placed on its own is labelled and selected in one step', () {
      final editor = Editor();

      expect(editor.placeLabel('OMe', const Point2(50, 50)), isTrue);

      expect(editor.molecule.atoms.values.single.alias, 'OMe');
      expect(editor.selectedAtomIds, hasLength(1));
      editor.undo();
      expect(editor.molecule.atoms, isEmpty);
    });

    test('one placed with room to find keeps clear of the drawing', () {
      final editor = Editor()
        ..visiblePage = (
          topLeft: const Point2(-200, -150),
          bottomRight: const Point2(400, 300),
        );
      click(editor, origin);
      final atom = modelToPage(editor.molecule.atoms.values.single.position);

      expect(editor.placeLabel('Ph', atom, findRoom: true), isTrue);

      final placed = editor.molecule.atoms.values.last.position;
      expect(modelToPage(placed).distanceTo(atom), greaterThan(10));
    });
  });

  test('draws a drawing\'s own group out with its definition', () {
    final c = ChemicalElement.parse('C');
    final ethyl = Molecule(
      atoms: {
        0: Atom(c, alias: attachmentPointAlias),
        1: Atom(c, position: const Point2(1.5, 0)),
        2: Atom(c, position: const Point2(2.25, 1.299)),
      },
      bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
    );
    final editor = Editor();
    click(editor, origin);
    drag(editor, origin, const Point2(modelBondLength, 0));
    editor
      ..placeLabel('Qet', const Point2(200, 200))
      ..clearSelection();
    expect(editor.molecule.atoms, hasLength(3));

    expect(editor.drawOut(drawnGroup('Qet', null, ethyl)), isTrue);

    expect(editor.molecule.atoms, hasLength(4));
    expect(
      editor.molecule.atoms.values.where((atom) => atom.alias != null),
      isEmpty,
    );
    editor.undo();
    expect(editor.molecule.atoms, hasLength(3));
  });

  group('warnings that wait', () {
    Atom at(String symbol, double x, double y) =>
        Atom(ChemicalElement.parse(symbol), position: Point2(x, y));

    Editor chainEnd() {
      final editor = Editor();
      click(editor, origin);
      click(editor, origin);
      return editor;
    }

    test('stay as they are, waiting or shown, while a charge or an '
        'electron pair is only moved round its atom', () {
      final editor = chainEnd()
        ..setAtomLabel(1, 'CH')
        ..addElectronPair(0);
      Iterable<int?> flagged() => editor.warnings.map((w) => w.atomId);
      // To the far side of atom 0 from where the mark is.
      void drag(Point2 from) {
        final to = positionOf(editor, 0) * 4 - from * 3;
        editor
          ..press(from)
          ..move(to)
          ..release(to);
      }

      expect(flagged(), isNot(contains(1)));
      editor.hover(null);
      drag(
        electronMarkShapes(
          editor.drawing.whereType<ElectronMarksOp>().single,
          editor.spanWidth,
        ).single.centre,
      );
      expect(editor.molecule.atoms[0]!.electronPairs.single.angle, isNotNull);
      expect(flagged(), isNot(contains(1)));

      editor
        ..hover(positionOf(editor, 0))
        ..changeHoveredCharge(1)
        ..hover(null)
        ..settleWarnings();
      expect(flagged(), contains(1));
      drag(
        chargeShape(
          editor.drawing.whereType<ChargeOp>().single,
          editor.spanWidth,
        ).centre,
      );
      expect(editor.molecule.atoms[0]!.chargeAngle, isNotNull);
      expect(flagged(), contains(1));
    });

    test('wait while the structure is drawn on and show once another is '
        'started', () {
      final editor = chainEnd();
      editor.setAtomLabel(1, 'CH');
      expect(editor.warnings, isEmpty);
      expect(editor.drawing.whereType<ValenceWarningOp>(), isEmpty);

      click(editor, positionOf(editor, 1));
      expect(editor.molecule.atoms, hasLength(3));
      expect(editor.warnings, isEmpty);

      click(editor, const Point2(10, 10));
      expect(editor.warnings.single.atomId, 1);
      expect(editor.drawing.whereType<ValenceWarningOp>(), hasLength(1));
    });

    test('a wedge at an atom short of bonds waits, one from the wrong end '
        'shows at once', () {
      final editor = chainEnd();
      editor.setBondStereo(0, BondStereo.wedge);
      expect(editor.warnings, isEmpty);

      // The far end gets its bonds, so the wedge points the wrong way.
      click(editor, positionOf(editor, 1));
      click(editor, positionOf(editor, 1));
      expect(editor.warnings.single.message, contains('turn it around'));
    });

    test('a bond being dragged shows only the problems it would cause', () {
      // A stereocentre with F, a drawn methyl and an Et label.
      final editor = Editor()
        ..load(
          Document(
            molecule: Molecule(
              atoms: {
                0: at('C', 0, 0),
                1: at('F', 0, 1.5),
                2: at('C', -1.3, -0.75),
                3: Atom(
                  ChemicalElement.parse('C'),
                  position: const Point2(1.3, -0.75),
                  alias: 'Et',
                ),
              },
              bonds: {
                0: const Bond(0, 1, stereo: BondStereo.wedge),
                1: const Bond(0, 2),
                2: const Bond(0, 3),
              },
            ),
          ),
        );
      expect(editor.warnings, isEmpty);

      // Drawn on to an ethyl, the methyl matches the Et label, so C is no
      // stereocentre, which waits until the drawing goes on.
      const to = Point2(-2.6, -1.5);
      editor
        ..press(modelToPage(positionOf(editor, 2)))
        ..move(modelToPage(to));
      expect(editor.drawing.whereType<BondWarningOp>(), isEmpty);
      expect(editor.warnings, isEmpty);
      editor.release(modelToPage(to));
      expect(editor.molecule.atoms, hasLength(5));
      expect(editor.warnings, isEmpty);
      editor.settleWarnings();
      expect(editor.warnings.single.message, contains('neighbouring groups'));

      // Too many bonds no charge would allow show before the drop.
      editor
        ..press(modelToPage(positionOf(editor, 3)))
        ..move(modelToPage(const Point2(2.6, 0)));
      expect(editor.warnings.map((warning) => warning.atomId), contains(3));
      editor.cancel();
      expect(editor.warnings.map((warning) => warning.atomId), [0]);
    });

    test('are kept through undo and shown by load', () {
      final editor = chainEnd();
      editor.setAtomLabel(1, 'CH');
      click(editor, positionOf(editor, 1));
      editor.undo();
      expect(editor.warnings, isEmpty);

      editor.load(editor.document);
      expect(editor.warnings.single.atomId, 1);
    });
  });
}

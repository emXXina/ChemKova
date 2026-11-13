import 'dart:math' as math;

import 'package:covalence/src/editor/coordinates.dart';
import 'package:covalence/src/editor/drawing.dart';
import 'package:covalence/src/editor/editor.dart';
import 'package:covalence/src/editor/geometry.dart';
import 'package:covalence_core/covalence_core.dart';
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

  test('drags snap to 30° steps at the standard bond length', () {
    final editor = Editor();

    drag(editor, origin, const Point2(2, 0.3));

    expect(editor.molecule.bonds, hasLength(1));
    expectPoint(positionOf(editor, 0), origin);
    expectPoint(positionOf(editor, 1), const Point2(modelBondLength, 0));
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

      final preview = editor.drawing.whereType<HoverLabelOp>().single;
      expect(preview.label.spans.map((span) => span.text), ['C', 'H', '2']);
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
      final chain = chainOfThree()..setAtomLabel(1, 'F');
      // F with two bonds has a warning, sized for its old label.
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

    test('gives the label as text, even for unlabelled carbons', () {
      final editor = chainEnd();

      expect(editor.labelText(1), 'CH3');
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
      expect(editor.labelText(1), 'OH');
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
      expect(editor.drawing.whereType<ValenceWarningOp>(), hasLength(1));
      expect(editor.warnings.single.atomId, 1);
    });

    test('hides warning circles when warnings are off', () {
      final editor = chainEnd()..setAtomLabel(1, 'CH2');

      editor.showWarnings = false;

      expect(editor.drawing.whereType<ValenceWarningOp>(), isEmpty);
      expect(editor.warnings, hasLength(1));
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

      expect(editor.setAtomLabel(1, 'COOH'), isTrue);

      final atom = editor.molecule.atoms[1]!;
      expect(atom.alias, 'COOH');
      expect(atom.element.symbol, 'C');
      expect(editor.labelText(1), 'COOH');
      expect(editor.labelLead(1), 'COOH');
      final label = editor.drawing.whereType<LabelOp>().single;
      expect(label.spans.map((span) => span.text), ['COOH']);
      expect(editor.warnings.single.atomId, 1);
    });

    test('gives hydrogens first when the label draws them first', () {
      final editor = chainEnd();

      editor.setAtomLabel(0, 'O');

      expect(editor.labelText(0), 'HO');
      final before = editor.molecule;
      expect(editor.setAtomLabel(0, 'HO'), isTrue);
      expect(editor.molecule, same(before));
    });

    test('an element replaces an alias again', () {
      final editor = chainEnd()..setAtomLabel(1, 'COOH');

      editor.setAtomLabel(1, 'O');

      expect(editor.molecule.atoms[1]!.alias, isNull);
      expect(editor.labelText(1), 'OH');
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

    editor
      ..press(modelToPage(origin))
      ..move(modelToPage(const Point2(modelBondLength, 0)));

    expect(editor.molecule.atoms, isEmpty);
    expect(editor.drawing.whereType<LineOp>(), hasLength(1));
    expect(editor.drawing.whereType<LabelOp>(), isEmpty);
  });

  test('loading replaces the drawing and drops the bond being dragged', () {
    final editor = Editor();
    final loaded = Molecule(atoms: {0: Atom(ChemicalElement.parse('O'))});
    editor
      ..press(modelToPage(const Point2(5, 5)))
      ..move(modelToPage(const Point2(5 + modelBondLength, 5)));

    editor.load(loaded);

    expect(editor.molecule, same(loaded));
    expect(editor.drawing.whereType<LineOp>(), isEmpty);
  });

  test('cancelling drops the bond being dragged', () {
    final editor = Editor();

    editor
      ..press(modelToPage(origin))
      ..move(modelToPage(const Point2(modelBondLength, 0)))
      ..cancel();

    expect(editor.molecule.atoms, isEmpty);
    expect(editor.drawing, isEmpty);
  });

  group('undo and redo', () {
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
      final methane = editor.molecule;
      click(editor, origin);

      expect(editor.revertTo(methane), isTrue);
      expect(editor.molecule, same(methane));
      expect(editor.canRedo, isFalse);
      expect(editor.revertTo(methane), isFalse);
    });

    test('loading starts a new history', () {
      final editor = Editor();
      click(editor, origin);
      editor.undo();

      editor.load(Molecule());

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
      expect(history[editor.historyIndex], same(editor.molecule));

      final restored = Editor()..loadHistory(history, editor.historyIndex);

      expect(restored.molecule, same(editor.molecule));
      restored.redo();
      expect(restored.molecule, same(history[3]));
      for (final step in history.reversed.skip(1)) {
        restored.undo();
        expect(restored.molecule, same(step));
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

  test('gives the middle of a bond on the page', () {
    final editor = Editor();
    click(editor, origin);
    drag(editor, origin, const Point2(modelBondLength, 0));

    expectPoint(
      editor.pageMidpointOf(0),
      modelToPage(const Point2(modelBondLength / 2, 0)),
    );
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
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/compound_numbers.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

/// Unlabelled atoms at [points] in page coordinates, bonded in a chain.
Molecule chain(List<Point2> points, {Molecule? onto}) {
  var molecule = onto ?? Molecule();
  int? previous;
  for (final point in points) {
    final int id;
    (molecule, id) = molecule.addAtom(
      Atom(carbon, position: pageToModel(point)),
    );
    if (previous != null) (molecule, _) = molecule.addBond(Bond(previous, id));
    previous = id;
  }
  return molecule;
}

Molecule ethaneAt(double x, double y, {Molecule? onto}) =>
    chain([Point2(x, y), Point2(x + 14.4, y)], onto: onto);

Molecule propaneAt(double x, double y, {Molecule? onto}) => chain([
  Point2(x, y),
  Point2(x + 12.5, y - 7.2),
  Point2(x + 25, y),
], onto: onto);

Editor editorWith(Molecule molecule) =>
    Editor()..load(Document(molecule: molecule));

/// Types [number] as a caption under the structure whose left end is at
/// [x], on the top row.
int caption(Editor editor, double x, String number) =>
    editor.setText(null, Point2(x + 7, 25), [TextRun(number, bold: true)])!;

/// The compound numbers of the structures whose atoms include each of
/// [atomIds], in that order.
List<String> numbersOf(Editor editor, List<int> atomIds) => [
  for (final atomId in atomIds)
    editor.document.texts.values
        .where(
          (text) =>
              text.captionOf != null &&
              _structure(editor.molecule, text.captionOf!).contains(atomId) &&
              !text.showsFormula,
        )
        .map((text) => text.text)
        .join(','),
];

Set<int> _structure(Molecule molecule, int atomId) {
  final found = {atomId};
  final pending = [atomId];
  while (pending.isNotEmpty) {
    final current = pending.removeLast();
    for (final bondId in molecule.bondIdsOf(current)) {
      final other = molecule.bonds[bondId]!.otherAtom(current);
      if (found.add(other)) pending.add(other);
    }
  }
  return found;
}

/// Selects what lies between [left] and [right] on the top row, by
/// dragging a box over it from empty canvas.
void selectBetween(Editor editor, double left, double right) {
  editor
    ..clearSelection()
    ..press(Point2(left, -20))
    ..move(Point2(right, 15))
    ..release(Point2(right, 15));
}

void main() {
  group('Add Number', () {
    test('numbers each selected structure with the next free number', () {
      final editor = editorWith(
        propaneAt(100, 0, onto: ethaneAt(0, 0)),
      );
      caption(editor, 0, '4');
      editor.selectAll();
      expect(editor.canAddNumber, isTrue);

      expect(editor.addNumber(), isTrue);
      expect(numbersOf(editor, [0, 2]), ['4', '5']);
      final added = editor.document.texts.values.singleWhere(
        (text) => text.text == '5',
      );
      expect(added.runs.single.bold, isTrue);
      expect(editor.canAddNumber, isFalse);

      editor.undo();
      expect(numbersOf(editor, [0, 2]), ['4', '']);
    });

    test('starts at 1 in a drawing without numbers', () {
      final editor = editorWith(ethaneAt(0, 0))..selectAll();
      editor.addNumber();
      expect(numbersOf(editor, [0]), ['1']);
    });

    test('gives the same compound drawn again its number', () {
      final editor = editorWith(
        ethaneAt(200, 0, onto: propaneAt(100, 0, onto: ethaneAt(0, 0))),
      );
      caption(editor, 0, '1');
      editor.selectAll();
      editor.addNumber();

      expect(numbersOf(editor, [0, 2, 5]), ['1', '2', '1']);
    });

    test('goes above the structure\'s other captions', () {
      final editor = editorWith(ethaneAt(0, 0))..selectAll();
      editor.addFormula();
      editor.addNumber();
      final number = editor.document.texts.entries.singleWhere(
        (entry) => !entry.value.showsFormula,
      );
      final formula = editor.document.texts.entries.singleWhere(
        (entry) => entry.value.showsFormula,
      );

      expect(
        editor.pageAnchorOf(number.key).y,
        lessThan(editor.pageAnchorOf(formula.key).y),
      );
    });
  });

  group('Renumber', () {
    test('counts from the lowest number in reading order', () {
      final editor = editorWith(
        propaneAt(200, 0, onto: propaneAt(100, 0, onto: ethaneAt(0, 0))),
      );
      caption(editor, 0, '16');
      caption(editor, 100, '14');
      caption(editor, 200, '20');
      expect(editor.canRenumber, isFalse);
      editor.selectAll();
      expect(editor.canRenumber, isTrue);

      expect(editor.renumber(), isTrue);
      expect(numbersOf(editor, [0, 2, 5]), ['14', '15', '15']);
      expect(editor.canRenumber, isFalse);

      editor.undo();
      expect(numbersOf(editor, [0, 2, 5]), ['16', '14', '20']);
    });

    test('reads rows from the top, each left to right', () {
      var molecule = ethaneAt(100, 0);
      molecule = propaneAt(0, 0, onto: molecule);
      molecule = chain(const [
        Point2(0, 100),
        Point2(14.4, 100),
        Point2(28.8, 100),
        Point2(43.2, 100),
      ], onto: molecule);
      final editor = editorWith(molecule);
      editor.setText(null, const Point2(107, 25), const [TextRun('1')]);
      editor.setText(null, const Point2(12, 25), const [TextRun('3')]);
      editor.setText(null, const Point2(21, 125), const [TextRun('2')]);

      editor
        ..selectAll()
        ..renumber();

      expect(numbersOf(editor, [0, 2, 5]), ['2', '1', '3']);
    });

    test('keeps the numbers of what isn\'t selected', () {
      final editor = editorWith(
        propaneAt(300, 0, onto: propaneAt(200, 0, onto: ethaneAt(0, 0))),
      );
      // Butane, at 100.
      final molecule = chain(const [
        Point2(100, 0),
        Point2(114.4, 0),
        Point2(128.8, 0),
        Point2(143.2, 0),
      ], onto: editor.molecule);
      editor.load(Document(molecule: molecule));
      caption(editor, 0, '5');
      caption(editor, 100, '9');
      caption(editor, 200, '6');
      caption(editor, 300, '8');
      selectBetween(editor, 90, 360);

      expect(editor.renumber(), isTrue);
      expect(numbersOf(editor, [0, 8, 2, 5]), ['5', '6', '7', '7']);
    });

    test('gives a selected structure the number of the same one left out', () {
      final editor = editorWith(
        ethaneAt(200, 0, onto: propaneAt(100, 0, onto: ethaneAt(0, 0))),
      );
      caption(editor, 0, '2');
      caption(editor, 100, '9');
      caption(editor, 200, '4');
      selectBetween(editor, 90, 260);

      expect(editor.renumber(), isTrue);
      expect(numbersOf(editor, [0, 2, 5]), ['2', '4', '2']);
    });

    test('leaves numbers such as 3a as they are', () {
      final editor = editorWith(
        propaneAt(100, 0, onto: ethaneAt(0, 0)),
      );
      caption(editor, 0, '3a');
      caption(editor, 100, '7');
      editor.selectAll();

      expect(editor.canRenumber, isFalse);
      expect(numbersOf(editor, [0, 2]), ['3a', '7']);
    });
  });

  group('Numbers of texts', () {
    /// A reaction arrow 3 bond lengths long, pointing right from the
    /// origin, its middle at (21.6, 0).
    Editor editorWithArrow() => Editor()
      ..load(
        Document(
          arrows: {
            0: Arrow(
              pageToModel(const Point2(0, 0)),
              pageToModel(const Point2(3 * AcsStyle.bondLength, 0)),
            ),
          },
        ),
      );

    MapEntry<int, TextItem> numberOf(Editor editor, int textId) => editor
        .document
        .texts
        .entries
        .singleWhere((entry) => entry.value.numberOf == textId);

    test('stand under their text on an arrow, in its stack', () {
      final editor = editorWithArrow();
      final above = editor.setText(null, const Point2(21.6, -8), const [
        TextRun('+ NADH'),
      ])!;
      final below = editor.setText(null, const Point2(21.6, 9), const [
        TextRun('− NAD'),
        TextRun('+', script: TextScript.superscript),
      ])!;
      expect(editor.document.texts[above]!.onArrow, 0);
      expect(editor.canAddNumberTo(above), isTrue);

      expect(editor.addNumberTo(above), isTrue);
      expect(editor.addNumberTo(below), isTrue);
      expect(editor.canAddNumberTo(above), isFalse);

      final aboveNumber = numberOf(editor, above);
      final belowNumber = numberOf(editor, below);
      expect(aboveNumber.value.text, '1');
      expect(aboveNumber.value.runs.single.bold, isTrue);
      expect(belowNumber.value.text, '2');
      final textAbove = editor.pageAnchorOf(above);
      final numberAbove = editor.pageAnchorOf(aboveNumber.key);
      expect(numberAbove.x, closeTo(textAbove.x, 1e-9));
      expect(textAbove.y, lessThan(numberAbove.y));
      expect(numberAbove.y, lessThan(0));
      final textBelow = editor.pageAnchorOf(below);
      final numberBelow = editor.pageAnchorOf(belowNumber.key);
      expect(textBelow.y, greaterThan(0));
      expect(numberBelow.y, greaterThan(textBelow.y));

      editor.undo();
      expect(
        editor.document.texts.values.where((text) => text.numberOf != null),
        hasLength(1),
      );
    });

    test('give the same name the same number, without its + or −', () {
      final editor = editorWithArrow();
      final added = editor.setText(null, const Point2(21.6, -8), const [
        TextRun('+ NADH'),
      ])!;
      final free = editor.setText(null, const Point2(200, 100), const [
        TextRun('NADH'),
      ])!;
      editor.addNumberTo(added);
      editor.addNumberTo(free);

      expect(numberOf(editor, free).value.text, '1');
    });

    test('a whole number typed under a text becomes its number', () {
      final editor = Editor();
      final name = editor.setText(null, const Point2(100, 100), const [
        TextRun('NAD'),
      ])!;
      final number = editor.setText(null, const Point2(100, 112), const [
        TextRun('4', bold: true),
      ])!;
      final far = editor.setText(null, const Point2(100, 160), const [
        TextRun('5', bold: true),
      ])!;

      expect(editor.document.texts[number]!.numberOf, name);
      expect(editor.document.texts[far]!.numberOf, isNull);
      expect(editor.canAddNumberTo(name), isFalse);
    });

    test('go with their text when it\'s deleted', () {
      final editor = editorWithArrow();
      final name = editor.setText(null, const Point2(21.6, -8), const [
        TextRun('NADH'),
      ])!;
      editor.addNumberTo(name);
      editor.deleteText(name);

      expect(editor.document.texts, isEmpty);
    });

    test('are renumbered in reading order with structures', () {
      final editor = editorWith(ethaneAt(100, 0));
      caption(editor, 100, '3');
      final name = editor.setText(null, const Point2(20, 0), const [
        TextRun('NADH'),
      ])!;
      editor.addNumberTo(name);
      expect(numberOf(editor, name).value.text, '4');

      editor
        ..selectAll()
        ..renumber();

      expect(numberOf(editor, name).value.text, '3');
      expect(numbersOf(editor, [0]), ['4']);
    });

    test('aren\'t added to captions or numbers', () {
      final editor = editorWith(ethaneAt(0, 0));
      final number = caption(editor, 0, '1');
      final named = caption(editor, 0, 'ethane');

      expect(editor.canAddNumberTo(number), isFalse);
      expect(editor.canAddNumberTo(named), isFalse);
    });

    test('name a compound by its lines without their signs', () {
      TextItem text(String written) =>
          TextItem([TextRun(written)], position: const Point2(0, 0));

      expect(compoundName(text('+ H+\n+  NADH')), 'H+\nNADH');
      expect(compoundName(text('− NAD+')), 'NAD+');
      expect(compoundName(text(' - ')), '');
    });
  });

  test('only whole-number captions are compound numbers', () {
    TextItem captionWith(String text) =>
        TextItem([TextRun(text)], position: const Point2(0, 0), captionOf: 0);

    expect(compoundNumber(captionWith('12')), 12);
    expect(compoundNumber(captionWith('3a')), isNull);
    expect(compoundNumber(captionWith('0')), isNull);
    expect(
      compoundNumber(
        TextItem([const TextRun('2')], position: const Point2(0, 0)),
      ),
      isNull,
    );
    expect(
      compoundNumber(
        TextItem(
          [const TextRun('2')],
          position: const Point2(0, 0),
          numberOf: 3,
        ),
      ),
      2,
    );
  });
}

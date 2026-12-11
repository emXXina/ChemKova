// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/attached_texts.dart';
import 'package:chemkova/src/editor/compound_numbers.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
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

    test('counts Roman numbers apart from whole numbers', () {
      final editor = editorWith(
        ethaneAt(200, 0, onto: propaneAt(100, 0, onto: ethaneAt(0, 0))),
      );
      caption(editor, 0, '3');
      caption(editor, 100, 'I');
      editor.selectAll();

      expect(editor.addNumber(roman: true), isTrue);
      expect(numbersOf(editor, [0, 2, 5]), ['3', 'I', 'II']);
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

  group('Typing over a number', () {
    test('retypes it with up to three digits in one undo step', () {
      final editor = editorWith(ethaneAt(0, 0));
      final number = caption(editor, 0, '1');
      editor.hover(editor.pageAnchorOf(number));
      expect(editor.isOverNumber, isTrue);

      expect(editor.typeOnHoveredNumber(4, continues: false), isTrue);
      expect(editor.typeOnHoveredNumber(2, continues: true), isTrue);
      expect(numbersOf(editor, [0]), ['42']);
      expect(editor.document.texts[number]!.runs.single.bold, isTrue);
      editor.typeOnHoveredNumber(7, continues: true);
      expect(numbersOf(editor, [0]), ['427']);

      editor.undo();
      expect(numbersOf(editor, [0]), ['1']);
    });

    test('starts a new number after three digits or a pause', () {
      final editor = editorWith(ethaneAt(0, 0));
      final number = caption(editor, 0, '1');
      editor.hover(editor.pageAnchorOf(number));

      for (final digit in [1, 2, 3, 5]) {
        editor.typeOnHoveredNumber(digit, continues: true);
      }
      expect(numbersOf(editor, [0]), ['5']);
      editor.typeOnHoveredNumber(8, continues: false);
      expect(numbersOf(editor, [0]), ['8']);
    });

    test('doesn\'t start a number with 0', () {
      final editor = editorWith(ethaneAt(0, 0));
      final number = caption(editor, 0, '3');
      editor.hover(editor.pageAnchorOf(number));

      expect(editor.typeOnHoveredNumber(0, continues: false), isTrue);
      expect(numbersOf(editor, [0]), ['3']);
      editor
        ..typeOnHoveredNumber(1, continues: true)
        ..typeOnHoveredNumber(0, continues: true);
      expect(numbersOf(editor, [0]), ['10']);
    });

    test('keeps a Roman number Roman', () {
      final editor = editorWith(ethaneAt(0, 0));
      final number = caption(editor, 0, 'II');
      editor.hover(editor.pageAnchorOf(number));
      expect(editor.isOverNumber, isTrue);

      editor
        ..typeOnHoveredNumber(1, continues: false)
        ..typeOnHoveredNumber(3, continues: true);
      expect(numbersOf(editor, [0]), ['XIII']);
      expect(editor.document.texts[number]!.runs.single.bold, isTrue);
    });

    test('skips 50 on a Roman number, which would read as a letter', () {
      final editor = editorWith(ethaneAt(0, 0));
      final number = caption(editor, 0, 'I');
      editor.hover(editor.pageAnchorOf(number));

      editor
        ..typeOnHoveredNumber(5, continues: false)
        ..typeOnHoveredNumber(0, continues: true);
      expect(numbersOf(editor, [0]), ['V']);
      editor.typeOnHoveredNumber(1, continues: true);
      expect(numbersOf(editor, [0]), ['LI']);
    });

    test('leaves other texts and numbers such as 3a alone', () {
      final editor = editorWith(ethaneAt(0, 0));
      final related = caption(editor, 0, '3a');
      editor.hover(editor.pageAnchorOf(related));

      expect(editor.isOverNumber, isFalse);
      expect(editor.typeOnHoveredNumber(4, continues: false), isFalse);
      expect(numbersOf(editor, [0]), ['3a']);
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

    test('stand where hovering finds them as soon as they are added', () {
      final editor = editorWithArrow();
      final text = editor.setText(null, const Point2(21.6, -8), const [
        TextRun('+ H'),
        TextRun('+', script: TextScript.superscript),
      ])!;
      editor.addNumberTo(text);

      final number = numberOf(editor, text).key;
      expect(editor.textAt(editor.pageAnchorOf(number)), number);
      final laidOut = laidOutAttachedTexts(editor.document, editor.metrics);
      for (final id in [text, number]) {
        expect(
          laidOut.texts[id]!.position.distanceTo(
            editor.document.texts[id]!.position,
          ),
          lessThan(1e-6),
        );
      }
    });

    test('keep their text beside an arrow it is dropped on', () {
      const runs = [
        TextRun('− NAD'),
        TextRun('+', script: TextScript.superscript),
      ];
      final plain = editorWithArrow();
      final unnumbered = plain.setText(null, const Point2(21.6, 9), runs)!;

      final editor = editorWithArrow();
      final text = editor.setText(null, const Point2(21.6, 100), runs)!;
      editor.addNumberTo(text);
      final from = editor.pageAnchorOf(text);
      editor
        ..press(from)
        ..move(from + const Point2(0, -40))
        ..move(const Point2(21.6, 9))
        ..release(const Point2(21.6, 9));

      expect(editor.document.texts[text]!.onArrow, 0);
      expect(
        editor.pageAnchorOf(text).y,
        closeTo(plain.pageAnchorOf(unnumbered).y, 1e-6),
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

    test('can be Roman, counted apart', () {
      final editor = editorWithArrow();
      final first = editor.setText(null, const Point2(21.6, -8), const [
        TextRun('NADH'),
      ])!;
      final second = editor.setText(null, const Point2(200, 100), const [
        TextRun('ATP'),
      ])!;
      editor.addNumberTo(first);
      editor.addNumberTo(second, roman: true);

      expect(numberOf(editor, first).value.text, '1');
      expect(numberOf(editor, second).value.text, 'I');
    });

    test('a Roman numeral typed under a text becomes its number', () {
      final editor = Editor();
      final name = editor.setText(null, const Point2(100, 100), const [
        TextRun('NAD'),
      ])!;
      final number = editor.setText(null, const Point2(100, 112), const [
        TextRun('IV', bold: true),
      ])!;

      expect(editor.document.texts[number]!.numberOf, name);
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
      // A proton shift, as in Issue_005, is the same H⁺.
      expect(compoundName(text('~ H+')), 'H+');
      expect(compoundName(text(' - ')), '');
    });
  });

  test('write and read Roman numerals', () {
    expect(romanNumeral(4), 'IV');
    expect(romanNumeral(13), 'XIII');
    expect(romanNumeral(999), 'CMXCIX');
    for (var value = 1; value < 1000; value++) {
      if (const {50, 100, 500}.contains(value)) continue;
      expect(romanValue(romanNumeral(value)), value);
    }
    expect(romanValue('L'), isNull);
    expect(romanValue('VX'), isNull);
    expect(romanValue(''), isNull);
  });

  test('only whole-number and Roman captions are compound numbers', () {
    TextItem captionWith(String text) =>
        TextItem([TextRun(text)], position: const Point2(0, 0), captionOf: 0);

    expect(compoundNumber(captionWith('12')), (value: 12, roman: false));
    expect(compoundNumber(captionWith('XIV')), (value: 14, roman: true));
    expect(compoundNumber(captionWith('3a')), isNull);
    expect(compoundNumber(captionWith('0')), isNull);
    expect(compoundNumber(captionWith('IIII')), isNull);
    expect(compoundNumber(captionWith('ii')), isNull);
    expect(compoundNumber(captionWith('C')), isNull);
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
      (value: 2, roman: false),
    );
  });
}

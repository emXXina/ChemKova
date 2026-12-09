// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

void main() {
  final text = TextItem(const [TextRun('DMF')], position: const Point2(0, 0));

  test(
    'keeps itself for its own molecule, so unchanged edits stay identical',
    () {
      final document = Document();
      expect(
        identical(document.withMolecule(document.molecule), document),
        isTrue,
      );
      expect(identical(document.withMolecule(Molecule()), document), isFalse);
    },
  );

  test('never reuses the id of a removed text', () {
    final (withText, id) = Document().addText(text);
    final (_, next) = withText.removeText(id).addText(text);
    expect(next, id + 1);
  });

  test('keeps text ids when the molecule changes', () {
    final (withText, id) = Document().addText(text);
    final (_, next) = withText.withMolecule(Molecule()).addText(text);
    expect(next, id + 1);
  });

  test('rejects replacing or removing a missing text', () {
    expect(() => Document().replaceText(0, text), throwsArgumentError);
    expect(() => Document().removeText(0), throwsArgumentError);
  });

  test('keeps arrow ids apart from text ids, and never reuses them', () {
    const arrow = Arrow(Point2(0, 0), Point2(1, 0));
    final (withText, _) = Document().addText(text);
    final (withArrow, id) = withText.addArrow(arrow);
    expect(id, 0);
    final (_, next) = withArrow.removeArrow(id).addArrow(arrow);
    expect(next, 1);
    expect(withArrow.isEmpty, isFalse);
    expect(() => Document().removeArrow(0), throwsArgumentError);
  });

  test('an arrow joins one item at an end, or several as one', () {
    const one = Arrow(
      Point2(0, 0),
      Point2(1, 0),
      fromItems: [ItemRef.atom(3)],
    );
    expect(one.fromItems, const [ItemRef.atom(3)]);
    expect(one.toItems, isEmpty);
    expect(one.to, isNull);

    final several = one.joiningItems(
      const [ItemRef.atom(3), ItemRef.text(1)],
      const [ItemRef.atom(7)],
    );
    expect(several.from, const ItemRef.atom(3));
    expect(several.fromItems, const [ItemRef.atom(3), ItemRef.text(1)]);
    expect(several.to, const ItemRef.atom(7));
    expect(several.copyWith(kind: ArrowKind.fishhook).fromItems, hasLength(2));
    expect(several.joining(const ItemRef.text(1), null).fromItems, const [
      ItemRef.text(1),
    ]);
  });

  test('keeps bracket ids apart from the others, and never reuses them', () {
    final (withText, _) = Document().addText(text);
    final (withBracket, id) = withText.addBracket(Bracket(texts: {0}));
    expect(id, 0);
    final (_, next) = withBracket.removeBracket(id).addBracket(Bracket());
    expect(next, 1);
    expect(
      withBracket.replaceBracket(id, Bracket(kind: BracketKind.curly))
          .brackets[id]!
          .kind,
      BracketKind.curly,
    );
    expect(() => Document().removeBracket(0), throwsArgumentError);
  });

  test('keeps a text at its bracket only until it moves elsewhere', () {
    final atBracket = text.atBracket(3);
    expect(atBracket.onBracket, 3);
    expect(atBracket.movedTo(const Point2(1, 1)).onBracket, 3);
    expect(atBracket.captioning(2).onBracket, isNull);
    expect(atBracket.writtenOn(2).onBracket, isNull);
    expect(text.writtenOn(2).atBracket(3).onArrow, isNull);
  });

  test('keeps a number with its text only until it goes elsewhere', () {
    final number = text.numbering(3);
    expect(number.numberOf, 3);
    expect(number.movedTo(const Point2(1, 1)).numberOf, 3);
    expect(number.withRuns(const [TextRun('2')]).numberOf, 3);
    expect(number.writtenOn(2).numberOf, isNull);
    expect(number.captioning(2).numberOf, isNull);
    expect(number.numbering(null).numberOf, isNull);
  });
}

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
}

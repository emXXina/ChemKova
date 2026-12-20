// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/text_format.dart';
import 'package:chemkova/src/ui/text_editing.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  void type(StyledTextController controller, String text) {
    for (final char in text.split('')) {
      final caret = controller.selection.start;
      controller.value = TextEditingValue(
        text:
            controller.text.substring(0, caret) +
            char +
            controller.text.substring(caret),
        selection: TextSelection.collapsed(offset: caret + 1),
      );
    }
  }

  void select(StyledTextController controller, int from, int until) =>
      controller.selection = TextSelection(
        baseOffset: from,
        extentOffset: until,
      );

  StyledTextController empty() {
    final controller = StyledTextController()..load(StyledText.empty);
    addTearDown(controller.dispose);
    return controller;
  }

  String marked(StyledText styled) => [
    for (final (i, char) in styled.text.split('').indexed)
      switch (styled.styles[i].script) {
        TextScript.subscript => '_$char',
        TextScript.superscript => '^$char',
        TextScript.normal => char,
      },
  ].join();

  test('keeps the text as typed, whatever it reads as', () {
    final controller = empty();
    for (final text in [
      'in ch3 ',
      r'\alpha ',
      'x^{ab} ',
      'cu2+ ',
      'a--b ',
      '-78 ',
    ]) {
      final before = controller.text;
      type(controller, text);
      expect(controller.text, before + text);
    }
    expect(
      marked(controller.formatted),
      'in CH_3 α x^a^b Cu^2^+ a—b −78 ',
    );
  });

  test('shows how the word being typed reads on every key', () {
    final controller = empty();
    type(controller, 'ch');
    expect(marked(controller.formatted), 'ch');
    type(controller, '3');
    expect(marked(controller.formatted), 'CH_3');
    type(controller, 'x');
    expect(controller.formatted.text, 'CH3x');
  });

  test('Bold is for the selection, or for what is typed next', () {
    final controller = empty();
    type(controller, 'ab');
    select(controller, 0, 1);
    controller.toggleBold();
    expect(controller.isBold, isTrue);
    expect(controller.formatted.toRuns().first.bold, isTrue);
    expect(controller.formatted.toRuns().last.bold, isFalse);

    controller.selection = const TextSelection.collapsed(offset: 2);
    controller.toggleItalic();
    type(controller, 'c');
    expect(controller.typed.styles.last.italic, isTrue);
    expect(controller.typed.styles[1].italic, isFalse);
  });

  test('Subscript and Superscript write braces after _ and ^', () {
    final controller = empty();
    type(controller, 'xab');
    select(controller, 1, 3);
    controller.toggleScript(TextScript.superscript);
    expect(controller.text, 'x^{ab}');
    expect(controller.selection, const TextSelection(baseOffset: 3, extentOffset: 5));
    expect(controller.hasScript(TextScript.superscript), isTrue);
    expect(controller.hasScript(TextScript.subscript), isFalse);
    expect(marked(controller.formatted), 'x^a^b');

    controller.toggleScript(TextScript.superscript);
    expect(controller.text, 'xab');
    expect(controller.selection, const TextSelection(baseOffset: 1, extentOffset: 3));

    controller.selection = const TextSelection.collapsed(offset: 3);
    controller.toggleScript(TextScript.subscript);
    expect(controller.text, 'xab_{}');
    type(controller, 'n');
    expect(controller.text, 'xab_{n}');
    expect(marked(controller.formatted), 'xab_n');
  });

  test('co2 writes braces around the selection, and takes them away', () {
    final controller = empty();
    type(controller, 'co2 sn2');
    select(controller, 4, 7);
    expect(controller.isAsTyped, isFalse);
    controller.toggleAsTyped();
    expect(controller.text, 'co2 {sn2}');
    expect(controller.isAsTyped, isTrue);
    expect(marked(controller.formatted), 'CO_2 sn2');

    controller.toggleAsTyped();
    expect(controller.text, 'co2 sn2');
  });

  test('with nothing selected, co2 writes them around the whole text', () {
    final controller = empty();
    type(controller, 'co2 sn2');
    controller.toggleAsTyped();
    expect(controller.text, '{co2 sn2}');
    expect(controller.selection, const TextSelection.collapsed(offset: 8));
    expect(controller.isAsTyped, isTrue);
    expect(marked(controller.formatted), 'co2 sn2');

    controller.toggleAsTyped();
    expect(controller.text, 'co2 sn2');
    expect(controller.isAsTyped, isFalse);

    // Two parts in braces aren't the whole text in them.
    controller.load(StyledText.plain('{a} {b}'));
    controller.selection = const TextSelection.collapsed(offset: 0);
    expect(controller.isAsTyped, isFalse);
  });

  test('knows a text left as it was loaded', () {
    final controller = StyledTextController()
      ..load(StyledText.plain('K2CO3'));
    addTearDown(controller.dispose);
    expect(controller.isUnchanged, isTrue);
    controller.selection = const TextSelection.collapsed(offset: 5);
    expect(controller.isUnchanged, isTrue);
    type(controller, 'x');
    expect(controller.isUnchanged, isFalse);
  });
}

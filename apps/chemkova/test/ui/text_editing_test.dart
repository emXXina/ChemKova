// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/text_format.dart';
import 'package:chemkova/src/ui/text_editing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

  void backspace(StyledTextController controller) {
    final caret = controller.selection.start;
    controller.value = TextEditingValue(
      text:
          controller.text.substring(0, caret - 1) +
          controller.text.substring(caret),
      selection: TextSelection.collapsed(offset: caret - 1),
    );
  }

  StyledTextController empty() =>
      StyledTextController()..load(StyledText.empty);

  test('writes a formula in capitals once its word ends', () {
    final controller = empty();
    type(controller, 'in ch3');
    expect(controller.text, 'in ch3');
    type(controller, ' ');
    expect(controller.text, 'in CH3 ');
  });

  test('Backspace right after puts it back as typed, and it stays', () {
    final controller = empty();
    type(controller, 'ch3 ');
    backspace(controller);
    expect(controller.text, 'ch3');
    type(controller, ' ');
    expect(controller.text, 'ch3 ');
  });

  test('a later Backspace only deletes', () {
    final controller = empty();
    type(controller, 'ch3 a');
    backspace(controller);
    backspace(controller);
    expect(controller.text, 'CH3');
  });

  test('the word at the caret is written as a formula when applied', () {
    final controller = empty();
    type(controller, 'in thf');
    controller.finishWord();
    expect(controller.text, 'in THF');
  });

  test('the Format as Formula button formats the word at the caret', () {
    final controller = empty();
    type(controller, 'co');
    controller.formatAsFormula();
    expect(controller.text, 'CO');
  });
}

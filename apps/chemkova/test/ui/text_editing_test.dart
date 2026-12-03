// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova/src/editor/text_format.dart';
import 'package:chemkova/src/ui/drawing_painter.dart';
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

  test('writes hyphens as dashes once their word ends', () {
    final controller = empty();
    type(controller, 'C-H at -78 °C, 0-5 h');
    controller.finishWord();
    expect(controller.text, 'C—H at −78 °C, 0–5 h');
  });

  test('joins two hyphens into an em dash, and Backspace splits it', () {
    final controller = empty();
    type(controller, 'a--b ');
    expect(controller.text, 'a—b ');
    expect(controller.selection, const TextSelection.collapsed(offset: 4));
    backspace(controller);
    expect(controller.text, 'a--b');
    expect(controller.selection, const TextSelection.collapsed(offset: 4));
    type(controller, ' c');
    expect(controller.text, 'a--b c');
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

  test('shows a formula in capitals as soon as it reads as one', () {
    final controller = empty();
    type(controller, 'in ch');
    expect(controller.shown.text, 'in ch');
    type(controller, '2o');
    expect(controller.text, 'in ch2o');
    expect(controller.shown.text, 'in CH2O');
    expect(controller.shown.styles[5].script, TextScript.subscript);
  });

  test('a word put back as typed is shown as typed', () {
    final controller = empty();
    type(controller, 'ch3 ');
    backspace(controller);
    expect(controller.shown.text, 'ch3');
  });

  test('a formula is written in capitals once the caret leaves it', () {
    final controller = empty();
    type(controller, 'in ch3');
    controller.selection = const TextSelection.collapsed(offset: 4);
    expect(controller.text, 'in ch3');
    controller.selection = const TextSelection.collapsed(offset: 1);
    expect(controller.text, 'in CH3');
  });

  test('writes LaTeX commands for Greek letters as the letters', () {
    final controller = empty();
    type(controller, r'\DeltaG, \alpha-helix, 5 \mu');
    expect(controller.text, 'ΔG, α-helix, 5 μ');
    expect(controller.selection, const TextSelection.collapsed(offset: 16));
    type(controller, 'L');
    expect(controller.text, 'ΔG, α-helix, 5 μL');
  });

  test('^ stays until its word ends, then raises what follows it', () {
    final controller = empty();
    type(controller, 'c^2');
    expect(controller.text, 'c^2');
    type(controller, ' ');
    expect(controller.text, 'c2 ');
    expect(controller.selection, const TextSelection.collapsed(offset: 3));
    expect(controller.styled.styles[1].script, TextScript.superscript);
    expect(controller.styled.styles[2].script, TextScript.normal);
    backspace(controller);
    expect(controller.text, 'c^2');
    type(controller, ' ');
    expect(controller.text, 'c^2 ');
  });

  test('^ raises what follows it when the text is applied', () {
    final controller = empty();
    type(controller, 'c^2');
    controller.finishWord();
    expect(controller.text, 'c2');
    expect(controller.selection, const TextSelection.collapsed(offset: 2));
    expect(controller.styled.styles.last.script, TextScript.superscript);
  });

  test('with auto-formatting off, ^ and _ stay as typed', () {
    final controller = empty()..toggleAutoFormat();
    type(controller, 'c^2 H_2O');
    controller.finishWord();
    expect(controller.text, 'c^2 H_2O');
  });

  test('with auto-formatting off, LaTeX commands stay as typed', () {
    final controller = empty();
    controller.toggleAutoFormat();
    type(controller, r'\alpha');
    expect(controller.text, r'\alpha');
  });

  test('with auto-formatting off, typing stays as it is', () {
    final controller = empty();
    controller.toggleAutoFormat();
    type(controller, 'ch3 r1 ');
    expect(controller.text, 'ch3 r1 ');
    expect(controller.styled.styles.map((style) => style.script).toSet(), {
      TextScript.normal,
    });
    type(controller, 'ch2');
    expect(controller.shown.text, 'ch3 r1 ch2');
    controller.finishWord();
    expect(controller.text, 'ch3 r1 ch2');
    controller.toggleScript(TextScript.subscript);
    type(controller, '4');
    expect(controller.styled.styles.last.script, TextScript.subscript);
    controller.formatAsFormula();
    expect(controller.text, 'ch3 r1 CH24');
    controller.toggleAutoFormat();
    expect(controller.autoFormat, isTrue);
  });

  test('loads a text with auto-formatting off', () {
    final controller = StyledTextController()
      ..load(StyledText.empty, autoFormat: false);
    type(controller, 'ch3 ');
    expect(controller.text, 'ch3 ');
  });

  testWidgets('keeps the caret on the drawn text around superscript signs', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    const runs = [
      TextRun('C'),
      TextRun('2+', script: TextScript.superscript),
      TextRun(' X'),
      TextRun('4-', script: TextScript.superscript),
    ];
    final controller = StyledTextController()
      ..load(StyledText.fromRuns(runs));
    final widthOf = withSignRoom(DrawingPainter.spanWidth);
    final spans = renderText(
      null,
      TextItem(runs, position: const Point2(0, 0)),
    ).lines.single;
    // The screen at 200%, as in the field.
    const pixelsPerPoint = 2 * 96 / 72;
    final painter = TextPainter(
      text: controller.buildTextSpan(
        context: context,
        style: const TextStyle(
          inherit: false,
          fontFamily: AcsStyle.fontFamily,
          fontFamilyFallback: AcsStyle.fontFamilyFallback,
          fontSize: AcsStyle.fontSize * pixelsPerPoint,
          height: 1,
          letterSpacing: 0,
          wordSpacing: 0,
        ),
        withComposing: false,
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    addTearDown(painter.dispose);

    var offset = 0;
    var drawn = 0.0;
    for (final span in spans) {
      for (var i = 1; i <= span.text.length; i++) {
        final caret = painter.getOffsetForCaret(
          TextPosition(offset: offset + i),
          Rect.zero,
        );
        final before = span.withText(span.text.substring(0, i));
        expect(
          caret.dx / pixelsPerPoint,
          closeTo(drawn + widthOf(before), 0.05),
          reason: 'caret after ${offset + i} characters',
        );
      }
      offset += span.text.length;
      drawn += widthOf(span);
    }
    expect(painter.width / pixelsPerPoint, closeTo(drawn, 0.05));
  });

  /// The caret's place, with its row, after each step right from [start].
  List<(int, TextScript?)> walk(
    StyledTextController controller,
    int start,
    int steps,
  ) {
    controller.selection = TextSelection.collapsed(offset: start);
    return [
      for (var i = 0; i < steps; i++)
        if (controller.stepCaret(forward: true))
          (controller.selection.start, controller.caretScript)
        else
          (-1, null),
    ];
  }

  test('walks a superscript, then the subscript under it, then on', () {
    final controller = StyledTextController()
      ..load(
        StyledText.fromRuns(const [
          TextRun('e'),
          TextRun('−', script: TextScript.superscript),
          TextRun('so', script: TextScript.subscript),
        ]),
      );
    expect(walk(controller, 1, 7), [
      (1, TextScript.superscript),
      (2, TextScript.superscript),
      (2, TextScript.subscript),
      (3, TextScript.subscript),
      (4, TextScript.subscript),
      (4, TextScript.normal),
      (-1, null),
    ]);
    expect(controller.stepCaret(forward: false), isTrue);
    expect(controller.caretScript, TextScript.subscript);
  });

  test('walks the superscript first however they were typed', () {
    final controller = StyledTextController()
      ..load(
        StyledText.fromRuns(const [
          TextRun('t'),
          TextRun('12', script: TextScript.subscript),
          TextRun('34', script: TextScript.superscript),
          TextRun('x'),
        ]),
      );
    expect(walk(controller, 1, 9), [
      (3, TextScript.superscript),
      (4, TextScript.superscript),
      (5, TextScript.superscript),
      (1, TextScript.subscript),
      (2, TextScript.subscript),
      (3, TextScript.subscript),
      (5, TextScript.normal),
      (6, null),
      (-1, null),
    ]);
    controller.placeCaret(5, script: TextScript.normal);
    type(controller, 'y');
    expect(controller.styled.styles[5].script, TextScript.normal);
  });

  test('types in the row the caret stands in', () {
    final controller = StyledTextController()
      ..load(
        StyledText.fromRuns(const [
          TextRun('e'),
          TextRun('−', script: TextScript.superscript),
          TextRun('solv.', script: TextScript.subscript),
        ]),
      );
    controller.placeCaret(2, script: TextScript.subscript);
    expect(controller.selection, const TextSelection.collapsed(offset: 2));
    expect(controller.hasScript(TextScript.subscript), isTrue);
    type(controller, 'x');
    expect(controller.styled.styles[2].script, TextScript.subscript);
    expect(controller.caretScript, isNull);
  });

  testWidgets('lays out subscripts under superscripts as the drawing does', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    const runs = [
      TextRun('e'),
      TextRun('−', script: TextScript.superscript),
      TextRun('solv.', script: TextScript.subscript),
      TextRun(' +'),
    ];
    final controller = StyledTextController()
      ..load(StyledText.fromRuns(runs));
    final widthOf = withSignRoom(DrawingPainter.spanWidth);
    final spans = renderText(
      null,
      TextItem(runs, position: const Point2(0, 0)),
    ).lines.single;
    final layout = textLineLayout(spans, widthOf);
    const pixelsPerPoint = 2 * 96 / 72;
    final painter = TextPainter(
      text: controller.buildTextSpan(
        context: context,
        style: const TextStyle(
          inherit: false,
          fontFamily: AcsStyle.fontFamily,
          fontFamilyFallback: AcsStyle.fontFamilyFallback,
          fontSize: AcsStyle.fontSize * pixelsPerPoint,
          height: 1,
          letterSpacing: 0,
          wordSpacing: 0,
        ),
        withComposing: false,
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    addTearDown(painter.dispose);

    double caretAt(int offset) =>
        painter
            .getOffsetForCaret(TextPosition(offset: offset), Rect.zero)
            .dx /
        pixelsPerPoint;
    // The sign's own room and the step back nearly cancel, and a field
    // doesn't step back past a character's start, which may cost a tenth
    // of a pixel.
    const tolerance = 0.1;
    for (var i = 1; i <= 5; i++) {
      expect(
        caretAt(2 + i),
        closeTo(
          layout.lefts[2] + widthOf(spans[2].withText('solv.'.substring(0, i))),
          tolerance,
        ),
        reason: 'caret after ${2 + i} characters',
      );
    }
    expect(caretAt(9), closeTo(layout.width, tolerance));
    expect(painter.width / pixelsPerPoint, closeTo(layout.width, tolerance));
  });
}

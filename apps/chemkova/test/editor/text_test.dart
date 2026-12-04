// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/charge_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/export_layout.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/label_metrics.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova/src/editor/svg_export.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every character is 6 points wide at full size.
double widthOf(LabelSpan span) =>
    span.text.length * 6 * spanFontSize(span) / 10;

const k2co3 = [
  TextRun('K'),
  TextRun('2', script: TextScript.subscript),
  TextRun('CO'),
  TextRun('3', script: TextScript.subscript),
];

const page = Point2(100, 100);

void main() {
  group('rendering', () {
    test('splits runs into lines at line breaks, in their styles', () {
      final op = renderText(
        3,
        TextItem(const [
          TextRun('Cu'),
          TextRun('2+', script: TextScript.superscript),
          TextRun('\n'),
          TextRun('1', bold: true),
        ], position: const Point2(0, 0)),
      );

      expect(op.textId, 3);
      expect(op.lines, hasLength(2));
      expect([for (final span in op.lines[0]) span.text], ['Cu', '2+']);
      expect(op.lines[0][1].raised, isTrue);
      expect(op.lines[1].single.bold, isTrue);
    });

    test('Windows line breaks count as one', () {
      final op = renderText(
        0,
        TextItem(const [TextRun('a\r\nb\rc')], position: const Point2(0, 0)),
      );
      expect(op.lines, hasLength(3));
    });

    test('centres each line on the anchor, one line height apart', () {
      final op = TextOp(null, page, const [
        [LabelSpan('DMF')],
        [],
        [LabelSpan('rt')],
      ]);

      final lines = textLines(op, widthOf);

      expect(lines, hasLength(2));
      // 18 points wide, so it starts 9 to the left; the anchor is the middle
      // of its first span.
      expect(lines[0].anchor.x, 100);
      expect(lines[0].anchor.y, 100);
      expect(lines[1].anchor.x, 100);
      expect(lines[1].anchor.y, 100 + 2 * TextLayout.lineHeight);
      final (topLeft, bottomRight) = textBounds(op, widthOf);
      expect(topLeft.x, 91);
      expect(bottomRight.x, 109);
      expect(topLeft.y, 100 - AcsStyle.fontSize / 2);
      expect(
        bottomRight.y,
        100 + 2 * TextLayout.lineHeight + AcsStyle.fontSize / 2,
      );
    });

    test('superscripts sit above the line and subscripts below it', () {
      const label = LabelOp(page, [LabelSpan('x')]);
      final line = spanBaseline(label, const LabelSpan('x'));
      expect(
        spanBaseline(label, const LabelSpan('2', raised: true)),
        lessThan(line),
      );
      expect(
        spanBaseline(label, const LabelSpan('2', subscript: true)),
        greaterThan(line),
      );
    });

    test('exports draw texts as labels, bold where they are', () {
      final svg = writeSvg([
        renderText(
          0,
          TextItem(const [
            TextRun('2', bold: true),
          ], position: pageToModel(page)),
        ),
      ], widthOf);

      expect(svg, contains('font-weight="bold">2</tspan>'));
      final layout = ExportLayout([
        TextOp(0, page, const [
          [LabelSpan('ab')],
        ]),
      ], widthOf);
      expect(layout.ops.single, isA<LabelOp>());
    });

    test('draws small capitals as capitals made smaller', () {
      final op = renderText(
        0,
        TextItem(const [
          TextRun('d-Glc', smallCaps: true),
          TextRun('ß', smallCaps: true),
        ], position: pageToModel(page)),
      );

      final spans = op.lines.single;
      expect(
        [for (final span in spans) (span.text, span.smallCap)],
        [('D', true), ('-G', false), ('LC', true), ('ß', false)],
      );
      expect(spanFontSize(spans[0]), 8);
      expect(spanFontSize(spans[1]), 10);
      final (top, bottom) = textCaret(op, widthOf, 0, 1);
      final (fullTop, fullBottom) = textCaret(op, widthOf, 0, 2);
      expect(bottom.y - top.y, closeTo(fullBottom.y - fullTop.y, 1e-9));
    });

    test('exports draw italic texts in italic', () {
      final svg = writeSvg([
        renderText(
          0,
          TextItem(const [
            TextRun('in vivo', italic: true),
          ], position: pageToModel(page)),
        ),
      ], widthOf);

      expect(svg, contains('font-style="italic">in vivo</tspan>'));
    });

    test('superscript signs are drawn like atom charges, circled or not', () {
      final text = TextItem(const [
        TextRun('+ Cu'),
        TextRun('2+', script: TextScript.superscript),
      ], position: pageToModel(page));

      for (final circled in [false, true]) {
        final ops = textOps(
          renderText(0, text, circledCharges: circled),
          widthOf,
        );
        final labels = ops.whereType<LabelOp>().toList();
        expect([
          for (final label in labels)
            [for (final span in label.spans) span.text],
        ], [
          ['+ Cu'],
          ['2'],
        ]);
        // 24 + 4.2 points wide, and the sign's room after a count, centred
        // on 100.
        const left =
            100 - (24 + 4.2 + ChargeLayout.textSignAfterCountWidth) / 2;
        expect(labels.first.anchor.x, closeTo(left + 12, 1e-9));
        expect(labels.last.anchor.x, closeTo(left + 24 + 2.1, 1e-9));
        final lines = ops.whereType<LineOp>().toList();
        expect(lines, hasLength(2));
        final half = circled
            ? ChargeLayout.circledSignHalfSize
            : ChargeLayout.signHalfSize;
        expect(lines.first.to.x - lines.first.from.x, closeTo(2 * half, 1e-9));
        final centre = (lines.first.from + lines.first.to) * 0.5;
        final extent = circled
            ? ChargeLayout.circleRadius
            : ChargeLayout.signHalfSize;
        expect(
          centre.x,
          closeTo(left + 24 + 4.2 + ChargeLayout.countGap + extent, 1e-9),
        );
        // As high as an atom's charge at its label's upper right corner,
        // with the count centred on the sign.
        expect(
          centre.y,
          closeTo(
            page.y -
                AcsStyle.fontSize * LabelLayout.capHeight / 2 -
                ChargeLayout.aboveCaps(extent),
            1e-9,
          ),
        );
        expect(labels.last.anchor.y, closeTo(centre.y, 1e-9));
        expect(labels.last.spans.single.superscript, isTrue);
        expect(
          ops.whereType<CircleOp>().map((circle) => circle.radius),
          circled ? [ChargeLayout.circleRadius] : isEmpty,
        );
      }
      final (topLeft, bottomRight) = textBounds(renderText(0, text), widthOf);
      expect(
        bottomRight.x - topLeft.x,
        closeTo(
          24 + 4.2 + ChargeLayout.countGap + 2 * ChargeLayout.signHalfSize,
          1e-9,
        ),
      );
      final signTop = textOps(renderText(0, text), widthOf)
          .whereType<LineOp>()
          .map((line) => math.min(line.from.y, line.to.y))
          .reduce(math.min);
      expect(topLeft.y, lessThanOrEqualTo(signTop));
    });

    test('a superscript sign after a letter sits as an atom\'s charge does', () {
      final text = TextItem(const [
        TextRun('Na'),
        TextRun('+', script: TextScript.superscript),
      ], position: pageToModel(page));

      final ops = textOps(renderText(0, text), widthOf);
      final label = ops.whereType<LabelOp>().single;
      final width = widthOf(label.spans.single);
      final left = 100 - (width + ChargeLayout.textSignWidth) / 2;
      final line = ops.whereType<LineOp>().first;
      expect(
        (line.from.x + line.to.x) / 2,
        closeTo(
          left + width + ChargeLayout.aboveCaps(ChargeLayout.signHalfSize),
          1e-9,
        ),
      );
    });
  });

  group('subscripts after superscripts', () {
    final solvated = TextItem(const [
      TextRun('e'),
      TextRun('−', script: TextScript.superscript),
      TextRun('solv.', script: TextScript.subscript),
      TextRun(' +'),
    ], position: pageToModel(page));
    const e = LabelSpan('e');
    const solv = LabelSpan('solv.', subscript: true);
    const plus = LabelSpan(' +');

    test('stack under them, and the line goes on after the wider', () {
      final ops = textOps(renderText(0, solvated), widthOf);
      final labels = ops.whereType<LabelOp>().toList();
      final width =
          widthOf(e) +
          math.max(ChargeLayout.textSignWidth, widthOf(solv)) +
          widthOf(plus);
      final left = 100 - width / 2;
      final lowered = labels.singleWhere(
        (label) => label.spans.first.text == solv.text,
      );
      final lefts = spanLefts(lowered, [
        for (final span in lowered.spans) widthOf(span),
      ]);
      expect(lefts.first, closeTo(left + widthOf(e), 1e-9));
      expect(
        [for (final span in lowered.spans) span.text],
        [solv.text, plus.text],
      );
      expect(lefts.last, closeTo(left + width - widthOf(plus), 1e-9));
      final (topLeft, bottomRight) = textBounds(
        renderText(0, solvated),
        widthOf,
      );
      expect(bottomRight.x - topLeft.x, closeTo(width, 1e-9));
    });

    test('narrower than the superscript, go on after it', () {
      final text = TextItem(const [
        TextRun('e'),
        TextRun('−', script: TextScript.superscript),
        TextRun('i', script: TextScript.subscript),
        TextRun('x'),
      ], position: pageToModel(page));
      const i = LabelSpan('i', subscript: true);
      expect(widthOf(i), lessThan(ChargeLayout.textSignWidth));
      final width = widthOf(e) + ChargeLayout.textSignWidth + 6;
      final left = 100 - width / 2;
      final labels = textOps(
        renderText(0, text),
        widthOf,
      ).whereType<LabelOp>().toList();
      final x = labels.singleWhere((label) => label.spans.first.text == 'x');
      expect(spanLefts(x, [6]).single, closeTo(left + width - 6, 1e-9));
      final lowered = labels.singleWhere(
        (label) => label.spans.first.text == 'i',
      );
      expect(lowered.spans, hasLength(1));
    });

    test('and superscripts after subscripts stack over them', () {
      const spans = [
        LabelSpan('SO'),
        LabelSpan('4', subscript: true),
        LabelSpan('2−', raised: true),
        LabelSpan('x'),
      ];
      final layout = textLineLayout(spans, widthOf);
      expect(layout.lefts.take(3), [0, 12, 12]);
      expect(layout.lefts[3], closeTo(12 + widthOf(spans[2]), 1e-9));
    });

    test('stack in pairs from the left', () {
      const spans = [
        LabelSpan('a', subscript: true),
        LabelSpan('b', raised: true),
        LabelSpan('c', subscript: true),
        LabelSpan('d', raised: true),
      ];
      expect(textLineLayout(spans, widthOf).lefts, [0, 0, 4.2, 4.2]);
    });

    test('take a click above or below by which is nearer', () {
      final op = renderText(0, solvated);
      final width =
          widthOf(e) +
          math.max(ChargeLayout.textSignWidth, widthOf(solv)) +
          widthOf(plus);
      final stackLeft = 100 - width / 2 + widthOf(e);
      const above = 100 - AcsStyle.fontSize * 0.4;
      const below = 100 + AcsStyle.fontSize * 0.3;
      final perLetter = widthOf(const LabelSpan('s', subscript: true));

      expect(
        textCaretAt(op, widthOf, Point2(stackLeft + 0.4, below)),
        (line: 0, column: 2, script: TextScript.subscript),
      );
      expect(
        textCaretAt(op, widthOf, Point2(stackLeft + 2.1 * perLetter, below)),
        (line: 0, column: 4, script: TextScript.subscript),
      );
      expect(
        textCaretAt(op, widthOf, Point2(stackLeft + 0.4, above)),
        (line: 0, column: 1, script: TextScript.superscript),
      );
      expect(
        textCaretAt(op, widthOf, Point2(stackLeft + 4.5 * perLetter, above)),
        (line: 0, column: 2, script: TextScript.superscript),
      );
      expect(textCaretAt(op, widthOf, Point2(stackLeft - 3, below)), isNull);
    });

    test('put the caret in the row asked for, either order', () {
      final op = renderText(
        0,
        TextItem(const [
          TextRun('t'),
          TextRun('11', script: TextScript.subscript),
          TextRun('1', script: TextScript.superscript),
          TextRun('x'),
        ], position: pageToModel(page)),
      );
      const t = LabelSpan('t');
      const sub = LabelSpan('11', subscript: true);
      final width = widthOf(t) + widthOf(sub) + 6;
      final left = 100 - width / 2;
      final (upTop, _) = textCaret(
        op,
        widthOf,
        0,
        3,
        script: TextScript.superscript,
      );
      expect(upTop.x, closeTo(left + widthOf(t), 1e-9));
      final (lowTop, _) = textCaret(
        op,
        widthOf,
        0,
        3,
        script: TextScript.subscript,
      );
      expect(lowTop.x, closeTo(left + widthOf(t) + widthOf(sub), 1e-9));
      expect(lowTop.y, greaterThan(upTop.y));
      final (afterTop, afterBottom) = textCaret(
        op,
        widthOf,
        0,
        4,
        script: TextScript.normal,
      );
      expect(afterTop.x, closeTo(left + widthOf(t) + widthOf(sub), 1e-9));
      expect(
        afterBottom.y - afterTop.y,
        closeTo(
          AcsStyle.fontSize * (LabelLayout.ascent + LabelLayout.descent),
          1e-9,
        ),
      );
    });

    test('put the caret on the superscript, then under it', () {
      final op = renderText(0, solvated);
      final signWidth = withSignRoom(widthOf);
      final width =
          widthOf(e) +
          math.max(ChargeLayout.textSignWidth, widthOf(solv)) +
          widthOf(plus);
      final left = 100 - width / 2;
      final (raisedTop, raisedBottom) = textCaret(op, widthOf, 0, 2);
      expect(
        raisedTop.x,
        closeTo(
          left + widthOf(e) + signWidth(const LabelSpan('−', raised: true)),
          1e-9,
        ),
      );
      final (lowTop, lowBottom) = textCaret(
        op,
        widthOf,
        0,
        2,
        script: TextScript.subscript,
      );
      expect(lowTop.x, closeTo(left + widthOf(e), 1e-9));
      expect(lowTop.y, greaterThan(raisedTop.y));
      expect(
        lowBottom.y - lowTop.y,
        closeTo(raisedBottom.y - raisedTop.y, 1e-9),
      );
      final (lineTop, lineBottom) = textCaret(op, widthOf, 0, 1);
      expect(lineTop.x, closeTo(left + widthOf(e), 1e-9));
      expect(lineBottom.y - lineTop.y, greaterThan(lowBottom.y - lowTop.y));
      final signs = textOps(op, widthOf).whereType<LineOp>().toList();
      final signMiddle =
          signs.map((line) => line.from.y).reduce(math.min) / 2 +
          signs.map((line) => line.from.y).reduce(math.max) / 2;
      expect(
        (raisedTop.y + raisedBottom.y) / 2,
        closeTo(signMiddle, 1e-9),
        reason: 'centred on the charge',
      );
      final (afterTop, _) = textCaret(op, widthOf, 0, 4);
      expect(
        afterTop.x,
        closeTo(
          left + widthOf(e) + widthOf(const LabelSpan('so', subscript: true)),
          1e-9,
        ),
      );
    });
  });

  group('editing', () {
    test('adds a text where it was started, in one undo step', () {
      final editor = Editor();

      final id = editor.setText(null, page, k2co3);

      expect(editor.document.texts[id]!.text, 'K2CO3');
      expectPage(editor.pageAnchorOf(id!), page);
      expect(editor.exportDrawing.whereType<TextOp>(), hasLength(1));
      editor.undo();
      expect(editor.document.texts, isEmpty);
      expect(editor.canUndo, isFalse);
    });

    test('blank text adds nothing, and emptying a text deletes it', () {
      final editor = Editor();
      expect(editor.setText(null, page, const [TextRun(' \n')]), isNull);
      expect(editor.canUndo, isFalse);

      final id = editor.setText(null, page, k2co3);
      expect(editor.setText(id, page, const []), isNull);
      expect(editor.document.texts, isEmpty);
    });

    test(
      'changing a text keeps its place, and the same runs change nothing',
      () {
        final editor = Editor();
        final id = editor.setText(null, page, k2co3);
        final before = editor.document;

        editor.setText(id, const Point2(0, 0), k2co3);
        expect(editor.document, same(before));

        editor.setText(id, const Point2(0, 0), const [TextRun('DMF')]);
        expect(editor.document.texts[id]!.text, 'DMF');
        expectPage(editor.pageAnchorOf(id!), page);
      },
    );

    test('keeps auto-formatting off, and turning it off alone is a step', () {
      final editor = Editor();
      final id = editor.setText(null, page, k2co3, autoFormat: false);
      expect(editor.document.texts[id]!.autoFormat, isFalse);

      editor.setText(id, page, k2co3);
      expect(editor.document.texts[id]!.autoFormat, isTrue);
      expect(editor.document.texts[id]!.text, 'K2CO3');
      editor.undo();
      expect(editor.document.texts[id]!.autoFormat, isFalse);
    });

    test('the text being typed replaces the drawn one, on a highlight', () {
      final editor = Editor();
      final id = editor.setText(null, page, k2co3);

      final ops = editor.editingTextOf(id, page, const [TextRun('DMF')]);

      final texts = ops.whereType<TextOp>().toList();
      expect(texts, hasLength(1));
      expect(texts.single.lines.single.single.text, 'DMF');
      expect(ops.first, isA<TextHighlightOp>());
    });

    test('the pointer finds a text anywhere in its box and highlights it', () {
      final editor = Editor();
      final id = editor.setText(null, page, const [TextRun('DMF, 80 °C')]);

      expect(editor.textAt(page + const Point2(20, 3)), id);
      expect(editor.textAt(page + const Point2(0, 20)), isNull);
      editor.hover(page + const Point2(20, 3));
      expect(editor.drawing.whereType<TextHighlightOp>(), hasLength(1));
      expect(editor.deleteHovered(), isTrue);
      expect(editor.document.texts, isEmpty);
    });

    test('a click on a text is pressed for editing, not drawn on', () {
      final editor = Editor();
      editor.setText(null, page, k2co3);

      editor.press(page);
      expect(editor.pressedTextId, isNotNull);
      editor.release(page);

      expect(editor.molecule.atoms, isEmpty);
    });

    test('dragging a text moves it, in one undo step', () {
      final editor = Editor();
      final id = editor.setText(null, page, k2co3)!;

      editor
        ..press(page)
        ..move(page + const Point2(30, 10));
      expect(editor.drawing.whereType<TextHighlightOp>(), hasLength(1));
      editor.release(page + const Point2(30, 10));

      expectPage(editor.pageAnchorOf(id), page + const Point2(30, 10));
      expect(editor.molecule.atoms, isEmpty);
      editor.undo();
      expectPage(editor.pageAnchorOf(id), page);
    });

    test('a moved text stays on the page in view', () {
      final editor = Editor()
        ..visiblePage = (
          topLeft: const Point2(0, 0),
          bottomRight: const Point2(300, 300),
        );
      final id = editor.setText(null, page, k2co3)!;

      editor
        ..press(page)
        ..move(const Point2(100, -50))
        ..release(const Point2(100, -50));

      expect(editor.pageAnchorOf(id).y, greaterThan(0));
    });
  });

  group('selection', () {
    test('a rectangle selects the texts whose middle it encloses', () {
      final editor = Editor();
      final id = editor.setText(null, page, k2co3)!;
      editor.setText(null, const Point2(300, 300), k2co3);

      editor
        ..press(const Point2(50, 50))
        ..move(const Point2(150, 150))
        ..release(const Point2(150, 150));

      expect(editor.selectedTextIds, {id});
      expect(editor.drawing.whereType<SelectedTextOp>(), hasLength(1));
      expect(editor.selectionBounds, isNotNull);
    });

    test('moves, nudges and deletes texts with the atoms', () {
      final editor = Editor();
      final id = editor.setText(null, page, k2co3)!;
      editor
        ..press(modelToPage(const Point2(0, 0)))
        ..release(modelToPage(const Point2(0, 0)));
      editor.selectAll();

      editor.nudgeSelection(const Point2(1, 0));
      expectPage(editor.pageAnchorOf(id), page + const Point2(1, 0));

      editor
        ..press(page)
        ..move(page + const Point2(40, 0))
        ..release(page + const Point2(40, 0));
      expectPage(editor.pageAnchorOf(id), page + const Point2(41, 0));
      expect(editor.selectedTextIds, {id});

      expect(editor.deleteSelection(), isTrue);
      expect(editor.document.isEmpty, isTrue);
    });

    test('a selection of only texts has no rotation handle', () {
      final editor = Editor();
      editor.setText(null, page, k2co3);
      editor.selectAll();

      expect(editor.drawing.whereType<RotationHandleOp>(), isEmpty);
    });

    test('with Shift, a click adds a text or takes it out', () {
      final editor = Editor()..extendsSelection = true;
      final id = editor.setText(null, page, k2co3)!;

      editor
        ..press(page)
        ..release(page);
      expect(editor.selectedTextIds, {id});
      editor
        ..press(page)
        ..release(page);
      expect(editor.selectedTextIds, isEmpty);
    });

    test('copies and pastes texts with the structure', () {
      final editor = Editor();
      editor.setText(null, page, k2co3);
      editor.selectAll();

      final part = editor.selectedPart!;
      expect(part.texts, hasLength(1));
      editor.paste(part, at: const Point2(300, 100));

      expect(editor.document.texts, hasLength(2));
      expect(editor.selectedTextIds, hasLength(1));
      expect(editor.selectedTextIds.single, isNot(part.texts.keys.single));
    });
  });

  test('a text\'s box ends where its last sign is drawn', () {
    for (final circled in [false, true]) {
      final metrics = LabelMetrics(
        estimateSpanWidth,
        circledCharges: circled,
      );
      (Point2, Point2) boxOf(List<TextRun> runs) =>
          metrics.textBox(null, TextItem(runs, position: const Point2(0, 0)));
      final (plainLeft, plainRight) = boxOf(const [TextRun('Na')]);
      final (ionLeft, ionRight) = boxOf(const [
        TextRun('Na'),
        TextRun('+', script: TextScript.superscript),
      ]);

      final extent = circled
          ? ChargeLayout.circleRadius
          : ChargeLayout.signHalfSize;
      expect(
        ionRight.x - ionLeft.x,
        closeTo(
          plainRight.x - plainLeft.x + ChargeLayout.aboveCaps(extent) + extent,
          1e-9,
        ),
      );
    }
  });
}

void expectPage(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/pdf_export.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every character is 6 points wide at full size.
double widthOf(LabelSpan span) =>
    span.text.length * 6 * spanFontSize(span) / 10;

String textOf(Uint8List pdf) => latin1.decode(pdf);

void main() {
  test('has a cross-reference table that points at its objects', () {
    final pdf = writePdf([
      const LineOp(Point2(0, 0), Point2(14.4, 0)),
    ], widthOf);
    final text = textOf(pdf);

    expect(text, startsWith('%PDF-1.4\n'));
    expect(text, endsWith('%%EOF\n'));
    final xref = int.parse(RegExp(r'startxref\n(\d+)\n').firstMatch(text)![1]!);
    expect(text.substring(xref), startsWith('xref\n0 10\n'));
    final offsets = RegExp(r'(\d{10}) 00000 n \n')
        .allMatches(text)
        .map((match) => int.parse(match[1]!))
        .toList();
    expect(offsets, hasLength(9));
    for (final (i, offset) in offsets.indexed) {
      expect(text.substring(offset), startsWith('${i + 1} 0 obj\n'));
    }
  });

  test('cut at frames, has a page per frame with the fonts shared', () {
    const box1 = (topLeft: Point2(-5, -5), bottomRight: Point2(20, 10));
    const box2 = (topLeft: Point2(95, -5), bottomRight: Point2(120, 10));
    final text = textOf(
      writePdf(
        [
          const LineOp(Point2(0, 0), Point2(14.4, 0)),
          const LineOp(Point2(100, 0), Point2(114.4, 0)),
          const LineOp(Point2(0, 50), Point2(14.4, 50)),
        ],
        widthOf,
        cutAt: [box1, box2],
      ),
    );

    expect(text, contains('/Kids [3 0 R 5 0 R] /Count 2'));
    // Each page is its box, without a margin, and the fonts follow the
    // pages.
    expect(RegExp(r'/MediaBox \[0 0 25 15\]').allMatches(text), hasLength(2));
    expect(text, contains('/F1 7 0 R'));
    expect(text, contains('/Contents 4 0 R'));
    expect(text, contains('/Contents 6 0 R'));
    final streams = RegExp(
      r'stream\n(.*?)\nendstream',
      dotAll: true,
    ).allMatches(text).map((match) => match[1]!).toList();
    expect(streams, hasLength(2));
    // One line each, 5 points in from the box's left edge, 10 above its
    // bottom; the line at y 50 lies in neither box.
    for (final stream in streams) {
      expect(stream, contains('5 10 m 19.4 10 l S'));
      expect(RegExp(r' m ').allMatches(stream), hasLength(1));
    }
    final xref = int.parse(RegExp(r'startxref\n(\d+)\n').firstMatch(text)![1]!);
    expect(text.substring(xref), startsWith('xref\n0 12\n'));
  });

  test('gives the content stream its length in bytes', () {
    final text = textOf(
      writePdf([const LineOp(Point2(0, 0), Point2(14.4, 0))], widthOf),
    );

    final match = RegExp(r'/Length (\d+) >>\nstream\n').firstMatch(text)!;
    final length = int.parse(match[1]!);
    expect(text.substring(match.end + length), startsWith('\nendstream'));
  });

  test('crops the page to the drawing, with y pointing up', () {
    final text = textOf(
      writePdf([
        const LineOp(Point2(0, 0), Point2(14.4, 0)),
        const LineOp(Point2(0, 10), Point2(14.4, 10), width: 2),
      ], widthOf),
    );

    // Out to the bold line's round caps and the thin line's top edge, with a
    // 2 pt margin on every side, as in SVG exports.
    expect(text, contains('/MediaBox [0 0 20.4 15.3]'));
    // The thin line is 2.3 points below the top, 13 above the bottom.
    expect(text, contains('0.6 w 3 13 m 17.4 13 l S'));
    expect(text, contains('2 w 3 3 m 17.4 3 l S'));
  });

  test('centres the element symbol on the atom, in Helvetica', () {
    final text = textOf(
      writePdf([
        const LabelOp(Point2(100, 50), [
          LabelSpan('H'),
          LabelSpan('2', subscript: true),
          LabelSpan('N'),
        ], leadIndex: 2),
      ], widthOf),
    );

    expect(text, contains('/BaseFont /Helvetica'));
    final spans = RegExp(r'/F1 ([\d.]+) Tf ([\d.]+) ([\d.]+) Td \((.*?)\) Tj')
        .allMatches(text)
        .toList();
    expect([for (final span in spans) span[4]], ['H', '2', 'N']);
    expect([for (final span in spans) span[1]], ['10', '7', '10']);
    // H is 6 wide, the subscript 2 is 4.2, and N, 6 wide, is centred on the
    // atom, so the label starts 13.2 points to its left, at the margin.
    expect([for (final span in spans) double.parse(span[2]!)], [2, 8, 12.2]);
    final heights = [for (final span in spans) double.parse(span[3]!)];
    expect(heights[0], heights[2]);
    expect(heights[1], closeTo(heights[0] - 2.5, 0.01)); // The subscript drop.
  });

  test('writes italic text in Helvetica-Oblique', () {
    final text = textOf(
      writePdf([
        const LabelOp(Point2(0, 0), [
          LabelSpan('a', italic: true),
          LabelSpan('b', bold: true, italic: true),
        ]),
      ], widthOf),
    );

    expect(text, contains('/F3 7 0 R /F4 8 0 R'));
    expect(text, contains('/BaseFont /Helvetica-Oblique'));
    expect(text, contains('/BaseFont /Helvetica-BoldOblique'));
    expect(text, contains('/F3 10 Tf'));
    expect(text, contains('/F4 10 Tf'));
  });

  test('escapes free text and replaces what neither font has', () {
    const label = LabelOp(Point2(0, 0), [LabelSpan(r'(R)\⇌')]);
    final text = textOf(writePdf([label], widthOf));

    expect(text, contains(r'(\(R\)\\?) Tj'));
    expect(charactersMissingFromPdf([label], widthOf), ['⇌']);
  });

  test('finds what neither font has in texts too', () {
    const text = TextOp(0, Point2(0, 0), [
      [LabelSpan('A ⇌ B')],
    ]);

    expect(charactersMissingFromPdf([text], widthOf), ['⇌']);
    expect(
      pdfWarning([text], widthOf),
      'None of the fonts ChemKova can embed has ⇌, so PDFs write it as "?", '
      'and SVGs and copied images show it only on computers with a font for '
      'it.',
    );
  });

  test('writes Greek letters and arrows in Symbol, among Helvetica', () {
    const label = LabelOp(Point2(0, 0), [LabelSpan('α-D → β')]);
    final text = textOf(writePdf([label], widthOf));

    expect(text, contains('/BaseFont /Symbol >>'));
    expect(text, contains('/F5 9 0 R'));
    final runs = RegExp(r'/F(\d) 10 Tf ([\d.]+) [\d.]+ Td \((.*?)\) Tj')
        .allMatches(text)
        .map((match) => (match[1], double.parse(match[2]!), match[3]))
        .toList();
    expect(runs.map((run) => (run.$1, run.$3)), [
      ('5', r'\141'),
      ('1', '-D '),
      ('5', r'\256'),
      ('1', ' '),
      ('5', r'\142'),
    ]);
    // Each run starts where the measured text before it ends, 6 points a
    // character.
    expect(runs[1].$2 - runs[0].$2, closeTo(6, 0.01));
    expect(runs[4].$2 - runs[0].$2, closeTo(36, 0.01));
    expect(charactersMissingFromPdf([label], widthOf), isEmpty);
  });

  test('places each Symbol character where Arial\'s would be', () {
    final text = textOf(
      writePdf([
        const LabelOp(Point2(0, 0), [LabelSpan('αβ')]),
      ], widthOf),
    );

    final lefts = RegExp(r'/F5 10 Tf ([\d.]+) [\d.]+ Td')
        .allMatches(text)
        .map((match) => double.parse(match[1]!))
        .toList();
    expect(lefts, hasLength(2));
    expect(lefts[1] - lefts[0], closeTo(6, 0.01));
  });

  test('writes dashes and the minus sign, which Helvetica has', () {
    final text = textOf(
      writePdf([
        const LabelOp(Point2(0, 0), [LabelSpan('−78 – 0, C—H')]),
      ], widthOf),
    );

    expect(text, contains(r'(\20178 \226 0, C\227H) Tj'));
    expect(text, contains('/Differences [129 /minus]'));
  });

  test('writes the Greek mu as the micro sign', () {
    final text = textOf(
      writePdf([
        const LabelOp(Point2(0, 0), [LabelSpan('5 μL')]),
      ], widthOf),
    );

    expect(text, contains(r'(5 \265L) Tj'));
  });

  test('fills a white background only when asked', () {
    const line = LineOp(Point2(0, 0), Point2(14.4, 0));

    expect(textOf(writePdf([line], widthOf)), isNot(contains(' re f')));
    final text = textOf(writePdf([line], widthOf, whiteBackground: true));

    // The whole page, before the line, and back to black after.
    expect(text, contains('1 g 0 0 19 4.6 re f 0 g\n0 G'));
  });

  test('fills polygons, such as wedges', () {
    final text = textOf(
      writePdf([
        const PolygonOp([Point2(0, 0), Point2(14.4, 1), Point2(14.4, -1)]),
      ], widthOf),
    );

    expect(text, contains('2 3 m 16.4 2 l 16.4 4 l h f'));
  });
}

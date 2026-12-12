// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/svg_export.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every character is 6 points wide at full size.
double widthOf(LabelSpan span) =>
    span.text.length * 6 * spanFontSize(span) / 10;

List<double> numbers(String svg, String attribute) => [
  for (final match in RegExp('$attribute="(-?[0-9.]+)"').allMatches(svg))
    double.parse(match[1]!),
];

void main() {
  test('draws lines with their widths, in a box sized in points', () {
    final svg = writeSvg([
      const LineOp(Point2(0, 0), Point2(14.4, 0)),
      const LineOp(Point2(0, 10), Point2(14.4, 10), width: 2),
    ], widthOf);

    expect(svg, startsWith('<?xml'));
    expect(numbers(svg, 'x2'), [14.4, 14.4]);
    expect(numbers(svg, 'stroke-width'), [0.6, 2]);
    // Out to the bold line's round caps and the thin line's top edge, with a
    // 2 pt margin on every side.
    expect(svg, contains('viewBox="-3 -2.3 20.4 15.3"'));
    expect(svg, contains('width="20.4pt" height="15.3pt"'));
  });

  test('cut at a frame, is its box and clips to it', () {
    final svg = writeSvg(
      [
        const LineOp(Point2(0, 0), Point2(14.4, 0)),
        const LineOp(Point2(0, 50), Point2(14.4, 50)),
        const LineOp(Point2(10, 0), Point2(30, 0)),
      ],
      widthOf,
      cutAt: (topLeft: Point2(-5, -5), bottomRight: Point2(20, 10)),
    );

    expect(svg, contains('viewBox="-5 -5 25 15"'));
    expect(svg, contains('width="25pt" height="15pt"'));
    expect(svg, contains('<clipPath id="cut"><rect x="-5" y="-5" '));
    expect(svg, contains('<g clip-path="url(#cut)">'));
    // The line below the box is left out; the one crossing its edge stays
    // whole, for the clip to cut.
    expect(numbers(svg, 'y2'), [0, 0]);
    expect(numbers(svg, 'x2'), [14.4, 30]);
  });

  test('centres the element symbol on the atom, as on screen', () {
    final svg = writeSvg([
      const LabelOp(Point2(100, 50), [
        LabelSpan('H'),
        LabelSpan('2', subscript: true),
        LabelSpan('N'),
      ], leadIndex: 2),
    ], widthOf);

    // H is 6 wide, the subscript 2 is 4.2, and N, 6 wide, is centred on 100.
    expect(numbers(svg, 'x'), [86.8, 92.8, 97]);
    final baseline = 50 + AcsStyle.fontSize * LabelLayout.capHeight / 2;
    final subscript = baseline + AcsStyle.fontSize * LabelLayout.subscriptDrop;
    expect(numbers(svg, 'y'), [
      closeTo(baseline, 0.01),
      closeTo(subscript, 0.01),
      closeTo(baseline, 0.01),
    ]);
    expect(numbers(svg, 'font-size'), [10, 7, 10]);
    expect(svg, contains('>H</tspan><tspan'));
  });

  test('escapes free text', () {
    final svg = writeSvg([
      const LabelOp(Point2(0, 0), [LabelSpan('R&<S>')]),
    ], widthOf);

    expect(svg, contains('>R&amp;&lt;S&gt;</tspan>'));
  });

  test('leaves out highlights and warnings', () {
    const frame = AtomFrame(Point2(0, 0), null);
    final svg = writeSvg([
      const ValenceWarningOp(frame),
      const AtomHighlightOp(frame),
      const BondHighlightOp(Point2(0, 0), Point2(100, 0), 5),
      const HoverLabelOp(LabelOp(Point2(0, 0), [LabelSpan('CH4')])),
    ], widthOf);

    expect(svg, isNot(contains('<line')));
    expect(svg, isNot(contains('<text')));
    expect(svg, contains('viewBox="-2 -2 4 4"'));
  });

  test('fills a white background only when asked', () {
    const line = LineOp(Point2(0, 0), Point2(14.4, 0));

    expect(writeSvg([line], widthOf), isNot(contains('<rect')));
    final svg = writeSvg([line], widthOf, whiteBackground: true);

    // Exactly the viewBox, drawn first, so everything else is on top.
    expect(
      svg,
      contains('<rect x="-2.3" y="-2.3" width="19" height="4.6" fill="#fff"/>'),
    );
    expect(svg.indexOf('<rect'), lessThan(svg.indexOf('<line')));
  });

  test('fills polygons, such as wedges', () {
    final svg = writeSvg([
      const PolygonOp([Point2(0, 0), Point2(14.4, 1), Point2(14.4, -1)]),
    ], widthOf);

    expect(svg, contains('<polygon points="0,0 14.4,1 14.4,-1"/>'));
    expect(svg, contains('viewBox="-2 -3 18.4 6"'));
  });
}

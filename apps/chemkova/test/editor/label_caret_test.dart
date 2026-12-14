// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/label_caret.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

LabelOp drawn(String alias) =>
    fullLabel(Molecule(atoms: {0: Atom(carbon, alias: alias)}), 0);

List<(int, TextScript?)> stopsOf(TypedLabel typed) => [
  for (final stop in typed.stops) (stop.offset, stop.script),
];

void main() {
  test('matches the typed label with the drawn one', () {
    final typed = TypedLabel.of(drawn('R^2_2'), 'R^2_2')!;
    expect(typed.spans.map((span) => span.text), ['R', '2', '2']);
    expect([for (var i = 0; i < 5; i++) typed.spanOf(i)], [
      0,
      null,
      1,
      null,
      2,
    ]);
    final count = TypedLabel.of(drawn('R_2'), 'R2')!;
    expect(count.spans.last.subscript, isTrue);
    expect([for (var i = 0; i < 2; i++) count.spanOf(i)], [0, 1]);
    final braced = TypedLabel.of(drawn('R^12'), 'R^{12}')!;
    expect([for (var i = 0; i < 6; i++) braced.spanOf(i)], [
      0,
      null,
      null,
      1,
      1,
      null,
    ]);
    expect(TypedLabel.of(drawn('NR^1R^2'), 'NR^1R^2')!.spans, hasLength(4));
    expect(TypedLabel.of(drawn('R_2'), 'R_2+')!.end, 3);
  });

  test('swaps a stacked pair typed the other way round', () {
    final typed = TypedLabel.of(drawn('R^2_2'), 'R_2^2')!;
    expect(typed.spans[1].subscript, isTrue);
    expect(typed.spans[1].stacked, isFalse);
    expect(typed.spans[2].raised, isTrue);
    expect(typed.spans[2].stacked, isTrue);
    expect([for (var i = 0; i < 5; i++) typed.spanOf(i)], [
      0,
      null,
      1,
      null,
      2,
    ]);
  });

  test('gives up where the typed and drawn characters differ', () {
    const c = LabelOp(Point2(0, 0), [LabelSpan('C')]);
    expect(TypedLabel.of(c, 'CH0'), isNull);
    expect(TypedLabel.of(drawn("R''"), "R''"), isNull);
  });

  test('walks a stacked pair as texts do', () {
    final (sup, sub, line) = (
      TextScript.superscript,
      TextScript.subscript,
      TextScript.normal,
    );
    expect(stopsOf(TypedLabel.of(drawn('R^2_2'), 'R^2_2')!), [
      (0, null),
      (1, null),
      (2, sup),
      (3, sup),
      (4, sub),
      (5, sub),
      (5, line),
    ]);
    expect(stopsOf(TypedLabel.of(drawn('R^2_2'), 'R_2^2')!), [
      (0, null),
      (1, null),
      (4, sup),
      (5, sup),
      (2, sub),
      (3, sub),
      (5, line),
    ]);
    expect(
      stopsOf(TypedLabel.of(drawn('R^12'), 'R^{12}')!).map((stop) => stop.$1),
      [0, 1, 3, 4, 6],
    );
  });

  test('draws the caret in the row it stands in', () {
    final typed = TypedLabel.of(drawn('R^2_2'), 'R^2_2')!;
    final (afterR, afterRBottom) = typed.caret(estimateSpanWidth, 1);
    final (superStart, _) = typed.caret(
      estimateSpanWidth,
      2,
      script: TextScript.superscript,
    );
    final (subStart, subStartBottom) = typed.caret(estimateSpanWidth, 4);
    expect(superStart.x, afterR.x);
    expect(subStart.x, afterR.x);
    expect(superStart.y, lessThan(afterR.y));
    expect(subStartBottom.y, greaterThan(afterRBottom.y));
    final (lineTop, lineBottom) = typed.caret(
      estimateSpanWidth,
      5,
      script: TextScript.normal,
    );
    final (subEndTop, subEndBottom) = typed.caret(estimateSpanWidth, 5);
    expect(lineTop.x, subEndTop.x);
    expect(lineBottom.y - lineTop.y, greaterThan(subEndBottom.y - subEndTop.y));
    final (pastEnd, _) = typed.caret(estimateSpanWidth, 9);
    expect((pastEnd.x, pastEnd.y), (subEndTop.x, subEndTop.y));
  });

  test('a click on a stacked pair lands in the nearer row', () {
    final typed = TypedLabel.of(drawn('R^2_2'), 'R^2_2')!;
    final (top, _) = typed.caret(estimateSpanWidth, 3);
    final (_, bottom) = typed.caret(estimateSpanWidth, 5);
    final above = typed.stopAt(estimateSpanWidth, top)!;
    expect((above.offset, above.script), (3, TextScript.superscript));
    final below = typed.stopAt(estimateSpanWidth, bottom)!;
    expect((below.offset, below.script), (5, TextScript.subscript));
    expect(typed.stopAt(estimateSpanWidth, Point2(top.x - 100, top.y)), isNull);
  });
}

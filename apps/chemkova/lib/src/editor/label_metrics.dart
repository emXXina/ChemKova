// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'drawing.dart';
import 'renderer.dart';

/// What the size of labels, texts and charges depends on: [widthOf], the
/// UI's font metrics or estimates, and whether charges are drawn in
/// circles, which are larger than plain signs. Layouts that place items by
/// their boxes take it, so they measure what's drawn.
final class LabelMetrics {
  const LabelMetrics(
    this.widthOf, {
    this.circledCharges = false,
    this.electronPairLines = false,
  });

  /// Average character widths and plain signs, for when the font isn't
  /// known, as in tests.
  static const estimated = LabelMetrics(estimateSpanWidth);

  final SpanWidth widthOf;
  final bool circledCharges;

  /// Whether electron pairs are drawn as lines, which reach further along
  /// a label than dots.
  final bool electronPairLines;

  /// Text [id], or a text not in the drawing for null, as it's drawn.
  TextOp text(int? id, TextItem text) =>
      renderText(id, text, circledCharges: circledCharges);

  /// The corners of [text]'s box on the page, as [textBounds] gives them.
  (Point2, Point2) textBox(int? id, TextItem text) =>
      textBounds(this.text(id, text), widthOf);
}

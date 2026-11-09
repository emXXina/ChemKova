import 'package:covalence_core/covalence_core.dart';

import 'acs_style.dart';

/// A drawing instruction in page coordinates. The screen and file exports
/// both draw from these, so exports match what's on screen.
sealed class DrawOp {
  const DrawOp();
}

final class LineOp extends DrawOp {
  const LineOp(this.from, this.to, {this.width = AcsStyle.lineWidth});

  final Point2 from;
  final Point2 to;
  final double width;
}

final class LabelOp extends DrawOp {
  const LabelOp(this.anchor, this.spans);

  /// Where the centre of the first span goes. That span holds the element
  /// symbol, so the symbol sits on the atom.
  final Point2 anchor;
  final List<LabelSpan> spans;
}

/// Highlights an atom that has a warning: behind its label, or a small square
/// behind an unlabelled atom. Comes first in a drawing, so bonds and labels
/// are drawn over it. Shown on screen only; exports leave it out.
final class ValenceWarningOp extends DrawOp {
  const ValenceWarningOp(this.topLeft, this.bottomRight);

  final Point2 topLeft;
  final Point2 bottomRight;
}

/// Highlights the atom under the pointer behind its label, so it's clear
/// that it can be clicked. Shown on screen only; exports leave it out.
final class AtomHighlightOp extends DrawOp {
  const AtomHighlightOp(this.topLeft, this.bottomRight);

  final Point2 topLeft;
  final Point2 bottomRight;
}

/// Highlights the bond under the pointer as a band [width] wide behind its
/// lines. Shown on screen only; exports leave it out.
final class BondHighlightOp extends DrawOp {
  const BondHighlightOp(this.from, this.to, this.width);

  final Point2 from;
  final Point2 to;
  final double width;
}

/// Previews the label of an atom normally drawn without one, such as a
/// carbon in a chain, while the pointer is over it. Shown on screen only;
/// exports leave it out.
final class HoverLabelOp extends DrawOp {
  const HoverLabelOp(this.label);

  final LabelOp label;
}

final class LabelSpan {
  const LabelSpan(this.text, {this.subscript = false});

  final String text;
  final bool subscript;
}

/// Label layout as fractions of the font size, shared by the painter and hit
/// testing.
abstract final class LabelLayout {
  /// Arial's capitals are about this tall.
  static const capHeight = 0.72;
  static const subscriptScale = 0.7;
  static const subscriptDrop = 0.25;

  /// Arial's capitals and digits are about this wide on average.
  static const averageWidth = 0.68;
}

/// The top-left and bottom-right corners of [label], estimated from average
/// character widths because only the UI has font metrics. Close enough for hit
/// testing.
(Point2, Point2) estimateLabelBounds(LabelOp label) {
  double widthOf(LabelSpan span) =>
      span.text.length *
      LabelLayout.averageWidth *
      AcsStyle.fontSize *
      (span.subscript ? LabelLayout.subscriptScale : 1);

  final left = label.anchor.x - widthOf(label.spans.first) / 2;
  final width = label.spans.fold(0.0, (sum, span) => sum + widthOf(span));
  final halfCap = LabelLayout.capHeight * AcsStyle.fontSize / 2;
  final drop = label.spans.any((span) => span.subscript)
      ? LabelLayout.subscriptDrop * AcsStyle.fontSize
      : 0.0;
  return (
    Point2(left, label.anchor.y - halfCap),
    Point2(left + width, label.anchor.y + halfCap + drop),
  );
}

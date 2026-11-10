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

/// A filled shape, such as a wedge bond.
final class PolygonOp extends DrawOp {
  const PolygonOp(this.points);

  final List<Point2> points;
}

final class LabelOp extends DrawOp {
  const LabelOp(this.anchor, this.spans, {this.leadIndex = 0});

  /// Where the centre of the lead span goes. That span holds the element
  /// symbol, so the symbol sits on the atom even when hydrogens come first,
  /// as in HO.
  final Point2 anchor;
  final List<LabelSpan> spans;
  final int leadIndex;

  LabelSpan get lead => spans[leadIndex];

  Iterable<LabelSpan> get beforeLead => spans.take(leadIndex);
}

/// Highlights what a warning is about. Comes first in a drawing, so bonds
/// and labels are drawn over it. Shown on screen only; exports leave it out.
sealed class WarningOp extends DrawOp {
  const WarningOp();
}

final class ValenceWarningOp extends WarningOp {
  const ValenceWarningOp(this.frame);

  final AtomFrame frame;
}

/// A band behind a wedge or hash, like [BondHighlightOp].
final class BondWarningOp extends WarningOp {
  const BondWarningOp(this.from, this.to, this.width);

  final Point2 from;
  final Point2 to;
  final double width;
}

/// Highlights the atom under the pointer, so it's clear that it can be
/// clicked. Shown on screen only; exports leave it out.
final class AtomHighlightOp extends DrawOp {
  const AtomHighlightOp(this.frame);

  final AtomFrame frame;
}

/// What an atom's highlight surrounds: its [label], or a small square around
/// [position] when it's drawn without one. Label frames are measured where
/// the font is known, and the same way for hovering, warnings and typing.
final class AtomFrame {
  const AtomFrame(this.position, this.label);

  final Point2 position;
  final LabelOp? label;
}

/// Sizes of highlights in points.
abstract final class HighlightLayout {
  /// Around a label's text, which is one line high and centred on the atom.
  static const padding = 1.5;
  static const cornerRadius = 1.5;

  /// Half the side of the square around an atom drawn without a label.
  static const unlabelledHalfSize = 5.0;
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

/// Where each span of [label] starts, given their [widths], so that the lead
/// span is centred on the anchor.
List<double> spanLefts(LabelOp label, List<double> widths) {
  var x =
      label.anchor.x -
      widths.take(label.leadIndex).fold(0.0, (sum, width) => sum + width) -
      widths[label.leadIndex] / 2;
  final lefts = <double>[];
  for (final width in widths) {
    lefts.add(x);
    x += width;
  }
  return lefts;
}

/// The baseline of [span] in [label]: capitals are centred on the anchor, and
/// subscripts drop below them.
double spanBaseline(LabelOp label, LabelSpan span) =>
    label.anchor.y +
    AcsStyle.fontSize * LabelLayout.capHeight / 2 +
    (span.subscript ? AcsStyle.fontSize * LabelLayout.subscriptDrop : 0);

double spanFontSize(LabelSpan span) => span.subscript
    ? AcsStyle.fontSize * LabelLayout.subscriptScale
    : AcsStyle.fontSize;

/// The top-left and bottom-right corners of [label], estimated from average
/// character widths because only the UI has font metrics. Close enough for hit
/// testing.
(Point2, Point2) estimateLabelBounds(LabelOp label) {
  double widthOf(LabelSpan span) =>
      span.text.length *
      LabelLayout.averageWidth *
      AcsStyle.fontSize *
      (span.subscript ? LabelLayout.subscriptScale : 1);

  final left =
      label.anchor.x -
      label.beforeLead.fold(0.0, (sum, span) => sum + widthOf(span)) -
      widthOf(label.lead) / 2;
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

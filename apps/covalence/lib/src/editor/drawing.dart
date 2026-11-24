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

/// An unfilled circle, such as the ring around a circled charge.
final class CircleOp extends DrawOp {
  const CircleOp(this.centre, this.radius, {this.width = AcsStyle.lineWidth});

  final Point2 centre;
  final double radius;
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

/// An atom's charge, such as + or 2−, beside its [label], or beside the atom
/// itself when it's drawn without one. Where it goes depends on the label's
/// width, which only the UI can measure, so `chargeShape` in
/// `charge_layout.dart` turns it into lines and text for each output.
final class ChargeOp extends DrawOp {
  const ChargeOp({
    required this.atomId,
    required this.anchor,
    required this.label,
    required this.charge,
    required this.direction,
    required this.bonds,
    this.circled = false,
  });

  final int atomId;

  /// The atom's position.
  final Point2 anchor;
  final LabelOp? label;
  final int charge;

  /// From [anchor] towards the charge, in radians on the page (y down), or
  /// null to place it where it's clear of [bonds].
  final double? direction;

  /// The bonds leaving the atom, to keep an automatically placed charge clear
  /// of them.
  final List<ChargeObstacle> bonds;

  /// In a circle, as many German textbooks draw charges; ACS style doesn't.
  final bool circled;

  ChargeOp withLabel(LabelOp? label) => ChargeOp(
    atomId: atomId,
    anchor: anchor,
    label: label,
    charge: charge,
    direction: direction,
    bonds: bonds,
    circled: circled,
  );
}

/// A bond leaving a charged atom: its direction in radians on the page, and
/// how far its lines reach to either side of its axis.
typedef ChargeObstacle = ({double direction, double halfWidth});

/// Highlights a charge under the pointer, so it's clear it can be dragged.
/// Shown on screen only; exports leave it out.
final class ChargeHighlightOp extends DrawOp {
  const ChargeHighlightOp(this.charge);

  final ChargeOp charge;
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

  /// Bands behind bonds cover all lines of a triple bond with some room.
  static const bandWidth = 2 * AcsStyle.bondSpacing + 2 * padding;
}

/// Highlights the bond under the pointer as a band [width] wide behind its
/// lines. Shown on screen only; exports leave it out.
final class BondHighlightOp extends DrawOp {
  const BondHighlightOp(this.from, this.to, this.width);

  final Point2 from;
  final Point2 to;
  final double width;
}

/// Highlights the inside of the ring under the pointer, away from its atoms
/// and bonds, so it's clear that clicking there acts on the ring. Shown on
/// screen only; exports leave it out.
final class RingHighlightOp extends DrawOp {
  const RingHighlightOp(this.points);

  final List<Point2> points;
}

/// Marks what's selected, and the controls that act on it. Shown on screen
/// only; exports leave it out.
sealed class SelectionOp extends DrawOp {
  const SelectionOp();
}

/// Behind a selected atom: its label's frame, or for an atom drawn without
/// one, a dot as wide as [SelectedBondOp]'s band, so the bands of a selected
/// structure join into one smooth shape.
final class SelectedAtomOp extends SelectionOp {
  const SelectedAtomOp(this.frame);

  final AtomFrame frame;
}

/// Behind a selected bond: a band like [BondHighlightOp], with round ends.
final class SelectedBondOp extends SelectionOp {
  const SelectedBondOp(this.from, this.to, this.width);

  final Point2 from;
  final Point2 to;
  final double width;
}

/// The rectangle being dragged to select what's inside it.
final class SelectionBoxOp extends SelectionOp {
  const SelectionBoxOp(this.topLeft, this.bottomRight);

  final Point2 topLeft;
  final Point2 bottomRight;
}

/// The handle that turns the selection: a round button at [centre] with a
/// circular arrow, turned by [angle] radians on the page (clockwise, as y
/// points down) while it turns the selection.
final class RotationHandleOp extends SelectionOp {
  const RotationHandleOp(this.centre, {this.angle = 0});

  final Point2 centre;
  final double angle;

  static const radius = 5.0;
}

/// Previews the label of an atom normally drawn without one, such as a
/// carbon in a chain, while the pointer is over it. Shown on screen only;
/// exports leave it out.
final class HoverLabelOp extends DrawOp {
  const HoverLabelOp(this.label);

  final LabelOp label;
}

final class LabelSpan {
  const LabelSpan(
    this.text, {
    this.subscript = false,
    this.superscript = false,
  });

  final String text;
  final bool subscript;

  /// As small as a subscript, but centred on the anchor, such as the 2 of a
  /// 2+ charge.
  final bool superscript;

  bool get small => subscript || superscript;
}

/// Measures a label span in points. Only the UI knows the font, so it passes
/// the widths the screen uses, and exports place labels where it draws them.
typedef SpanWidth = double Function(LabelSpan span);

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
double spanBaseline(LabelOp label, LabelSpan span) => span.superscript
    ? label.anchor.y + spanFontSize(span) * LabelLayout.capHeight / 2
    : label.anchor.y +
          AcsStyle.fontSize * LabelLayout.capHeight / 2 +
          (span.subscript ? AcsStyle.fontSize * LabelLayout.subscriptDrop : 0);

double spanFontSize(LabelSpan span) => span.small
    ? AcsStyle.fontSize * LabelLayout.subscriptScale
    : AcsStyle.fontSize;

/// A span's width estimated from average character widths, for when the
/// font isn't known.
double estimateSpanWidth(LabelSpan span) =>
    span.text.length * LabelLayout.averageWidth * spanFontSize(span);

/// The top-left and bottom-right corners of [label], estimated from average
/// character widths because only the UI has font metrics. Close enough for hit
/// testing.
(Point2, Point2) estimateLabelBounds(LabelOp label) {
  const widthOf = estimateSpanWidth;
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

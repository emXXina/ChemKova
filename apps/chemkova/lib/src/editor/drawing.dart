// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'charge_layout.dart';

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

/// A text object, such as reagents above an arrow or a compound number:
/// lines of spans, each centred on [anchor]'s x, the first with its capitals
/// centred on [anchor]'s y, like a label, and each further one
/// [TextLayout.lineHeight] lower. The screen and exports turn it into
/// [LabelOp]s with [textOps], because only the UI can measure the spans.
final class TextOp extends DrawOp {
  const TextOp(
    this.textId,
    this.anchor,
    this.lines, {
    this.circledCharges = false,
  });

  /// Null for a text that isn't in the drawing yet, such as a new one being
  /// typed.
  final int? textId;
  final Point2 anchor;
  final List<List<LabelSpan>> lines;

  /// Draws superscript signs, as in H⁺ or Cu²⁺, in circles like atoms'
  /// charges.
  final bool circledCharges;
}

/// Line spacing of text objects, as a multiple of the font size.
abstract final class TextLayout {
  /// Room for a subscript on one line and a superscript on the next.
  static const lineHeight = 1.2 * AcsStyle.fontSize;
}

/// A [LabelOp] for each line of [text] that isn't empty, centred as the
/// screen draws it with [widthOf].
List<LabelOp> textLines(TextOp text, SpanWidth widthOf) => [
  for (final (i, line) in text.lines.indexed)
    if (line.isNotEmpty) _lineLabel(text, i, line, withSignRoom(widthOf)),
];

/// The signs a text's superscript draws as charges, as in H⁺ or Cu²⁺.
const textSigns = {'+', '-', '−'};

final _anySign = RegExp(r'[+\-−]');
final _signOrRest = RegExp(r'[+\-−]|[^+\-−]+');

/// [text] split into single signs and what lies between them.
Iterable<String> signParts(String text) =>
    _signOrRest.allMatches(text).map((match) => match[0]!);

final _endsInCount = RegExp(r'[0-9]$');

/// Whether a superscript sign after [before], the superscript it follows,
/// stands after a count, as in Cu²⁺.
bool signAfterCount(String before) => _endsInCount.hasMatch(before);

/// The room a superscript sign takes instead of its character, after
/// [before], the superscript it follows.
double textSignRoom(String before) => signAfterCount(before)
    ? ChargeLayout.textSignAfterCountWidth
    : ChargeLayout.textSignWidth;

/// Measures text spans as [textOps] draws them: each superscript sign takes
/// [textSignRoom] instead of its character's width. The text field gives the
/// sign the same room, so the caret stays on the drawn text.
SpanWidth withSignRoom(SpanWidth widthOf) => (span) {
  if (!span.raised || !span.text.contains(_anySign)) return widthOf(span);
  var width = 0.0;
  var before = '';
  for (final part in signParts(span.text)) {
    width += textSigns.contains(part)
        ? textSignRoom(before)
        : widthOf(span.withText(part));
    before += part;
  }
  return width;
};

/// What [text] draws: [textLines], with superscript signs drawn as atoms'
/// charges are, the same size and in circles where it has
/// [TextOp.circledCharges], so a charge looks the same in a text as on an
/// atom. Signs on the line, such as the + of + H⁺, are plus signs and stay
/// characters.
List<DrawOp> textOps(TextOp text, SpanWidth widthOf) => [
  for (final line in textLines(text, widthOf))
    ..._withSigns(line, withSignRoom(widthOf), circled: text.circledCharges),
];

List<DrawOp> _withSigns(
  LabelOp line,
  SpanWidth widthOf, {
  required bool circled,
}) {
  if (!line.spans.any((span) => span.raised && span.text.contains(_anySign))) {
    return [line];
  }
  final ops = <DrawOp>[];
  var segment = <LabelSpan>[];
  var segmentLeft = 0.0;
  void flush() {
    if (segment.isEmpty) return;
    ops.add(
      LabelOp(
        Point2(segmentLeft + widthOf(segment.first) / 2, line.anchor.y),
        segment,
      ),
    );
    segment = [];
  }

  final widths = [for (final span in line.spans) widthOf(span)];
  final lefts = spanLefts(line, widths);
  for (final (i, span) in line.spans.indexed) {
    if (!span.raised) {
      if (segment.isEmpty) segmentLeft = lefts[i];
      segment.add(span);
      continue;
    }
    final signY = line.anchor.y - _textSignAbove(circled: circled);
    final parts = [
      for (final part in signParts(span.text))
        if (_beforeCount.firstMatch(part) case final match?) ...[
          if (match[1]!.isNotEmpty) match[1]!,
          match[2]!,
        ] else
          part,
    ];
    var before = '';
    for (final (j, part) in parts.indexed) {
      final left =
          lefts[i] + (before.isEmpty ? 0 : widthOf(span.withText(before)));
      final afterCount = signAfterCount(before);
      before += part;
      if (!textSigns.contains(part)) {
        final count =
            j + 1 < parts.length &&
            textSigns.contains(parts[j + 1]) &&
            _endsInCount.hasMatch(part);
        if (count) {
          flush();
          // Centred on the sign, as an atom's count is.
          final digits = LabelSpan(part, superscript: true, bold: span.bold);
          ops.add(LabelOp(Point2(left + widthOf(digits) / 2, signY), [digits]));
          continue;
        }
        if (segment.isEmpty) segmentLeft = left;
        segment.add(span.withText(part));
        continue;
      }
      flush();
      ops.addAll(
        signOps(
          Point2(
            afterCount
                ? left +
                      ChargeLayout.countGap +
                      (circled
                          ? ChargeLayout.circleRadius
                          : ChargeLayout.signHalfSize)
                : left +
                      ChargeLayout.aboveCaps(
                        circled
                            ? ChargeLayout.circleRadius
                            : ChargeLayout.signHalfSize,
                      ),
            signY,
          ),
          positive: part == '+',
          circled: circled,
        ),
      );
    }
  }
  flush();
  return ops;
}

/// Splits a part ending in a count, such as the 2 of Cu²⁺, from what comes
/// before it.
final _beforeCount = RegExp(r'^(.*?)([0-9]+)$');

/// How far a text's charge sits above its line's anchor: as high as an
/// atom's charge above its label, so they look the same.
double _textSignAbove({required bool circled}) =>
    AcsStyle.fontSize * LabelLayout.capHeight / 2 +
    ChargeLayout.aboveCaps(
      circled ? ChargeLayout.circleRadius : ChargeLayout.signHalfSize,
    );

LabelOp _lineLabel(
  TextOp text,
  int index,
  List<LabelSpan> line,
  SpanWidth widthOf,
) {
  final widths = [for (final span in line) widthOf(span)];
  final width = widths.fold(0.0, (sum, width) => sum + width);
  final left = text.anchor.x - width / 2;
  return LabelOp(
    Point2(
      left + widths.first / 2,
      text.anchor.y + index * TextLayout.lineHeight,
    ),
    line,
  );
}

/// The box around [text], one font size high per line like a label's
/// frame, and lower where the last line has subscripts. A text without
/// letters, such as a new one, is a narrow box around its anchor, so it can
/// still be shown and clicked.
(Point2, Point2) textBounds(TextOp text, SpanWidth glyphWidth) {
  final widthOf = withSignRoom(glyphWidth);
  var width = 0.0;
  for (final line in text.lines) {
    width = math.max(width, line.fold(0.0, (sum, span) => sum + widthOf(span)));
  }
  width = math.max(width, AcsStyle.fontSize / 2);
  final last = text.lines.isEmpty ? const <LabelSpan>[] : text.lines.last;
  final drop = last.any((span) => span.subscript)
      ? AcsStyle.fontSize * LabelLayout.subscriptDrop
      : 0.0;
  final first = text.lines.isEmpty ? const <LabelSpan>[] : text.lines.first;
  final charged = first.any(
    (span) => span.raised && span.text.contains(_anySign),
  );
  final circled = text.circledCharges;
  final above = charged
      ? _textSignAbove(circled: circled) +
            math.max(
              circled ? ChargeLayout.circleRadius : ChargeLayout.signHalfSize,
              spanFontSize(const LabelSpan('', superscript: true)) *
                  LabelLayout.capHeight /
                  2,
            )
      : 0.0;
  final lineCount = math.max(1, text.lines.length);
  return (
    Point2(
      text.anchor.x - width / 2,
      text.anchor.y - math.max(AcsStyle.fontSize / 2, above),
    ),
    Point2(
      text.anchor.x + width / 2,
      text.anchor.y +
          (lineCount - 1) * TextLayout.lineHeight +
          AcsStyle.fontSize / 2 +
          drop,
    ),
  );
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
    this.at,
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

  /// Where the sign's centre goes instead of beside the atom, as inside the
  /// curve or circle of a delocalised system the charge spreads over.
  final Point2? at;

  ChargeOp withLabel(LabelOp? label) => ChargeOp(
    atomId: atomId,
    anchor: anchor,
    label: label,
    charge: charge,
    direction: direction,
    bonds: bonds,
    circled: circled,
    at: at,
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

/// Behind a text with a warning, such as an R-group definition nothing
/// uses.
final class TextWarningOp extends WarningOp {
  const TextWarningOp(this.text);

  final TextOp text;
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

/// Highlights the text under the pointer, or the one being typed, behind its
/// box. Shown on screen only; exports leave it out.
final class TextHighlightOp extends DrawOp {
  const TextHighlightOp(this.text);

  final TextOp text;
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
  const AtomFrame(this.position, this.label, {this.hydrogens});

  final Point2 position;
  final LabelOp? label;

  /// Hydrogens drawn above or below the label, which the frame takes in.
  final LabelOp? hydrogens;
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

/// Behind a selected text, its box with the corners of [SelectedAtomOp]'s
/// frame.
final class SelectedTextOp extends SelectionOp {
  const SelectedTextOp(this.text);

  final TextOp text;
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

/// A round handle on an end of the arrow under the pointer, which a drag
/// stretches and turns the arrow by.
final class ArrowHandleOp extends SelectionOp {
  const ArrowHandleOp(this.centre);

  final Point2 centre;

  static const radius = 2.5;
}

/// Previews the label of an atom normally drawn without one, such as a
/// carbon in a chain, while the pointer is over it. Shown on screen only;
/// exports leave it out.
final class HoverLabelOp extends DrawOp {
  const HoverLabelOp(this.label, {this.hydrogens});

  final LabelOp label;

  /// Hydrogens above or below [label], in the same highlight.
  final LabelOp? hydrogens;
}

final class LabelSpan {
  const LabelSpan(
    this.text, {
    this.subscript = false,
    this.superscript = false,
    this.raised = false,
    this.bold = false,
  });

  final String text;
  final bool subscript;

  /// As small as a subscript, but centred on the anchor, such as the 2 of a
  /// 2+ charge.
  final bool superscript;

  /// As small as a subscript, but above the line, as superscripts are in
  /// text objects, such as the 2+ of Cu²⁺.
  final bool raised;

  /// For compound numbers in text objects; labels are never bold.
  final bool bold;

  bool get small => subscript || superscript || raised;

  /// [text] in this span's style, such as for measuring one character.
  LabelSpan withText(String text) => LabelSpan(
    text,
    subscript: subscript,
    superscript: superscript,
    raised: raised,
    bold: bold,
  );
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

  /// How far a raised superscript's baseline sits above the line's.
  static const superscriptRise = 0.33;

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
double spanBaseline(LabelOp label, LabelSpan span) {
  if (span.superscript) {
    return label.anchor.y + spanFontSize(span) * LabelLayout.capHeight / 2;
  }
  final line = label.anchor.y + AcsStyle.fontSize * LabelLayout.capHeight / 2;
  if (span.subscript) {
    return line + AcsStyle.fontSize * LabelLayout.subscriptDrop;
  }
  if (span.raised) {
    return line - AcsStyle.fontSize * LabelLayout.superscriptRise;
  }
  return line;
}

double spanFontSize(LabelSpan span) => span.small
    ? AcsStyle.fontSize * LabelLayout.subscriptScale
    : AcsStyle.fontSize;

/// A span's width estimated from average character widths, for when the
/// font isn't known. Bold letters are about a tenth wider.
double estimateSpanWidth(LabelSpan span) =>
    span.text.length *
    LabelLayout.averageWidth *
    spanFontSize(span) *
    (span.bold ? 1.1 : 1);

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

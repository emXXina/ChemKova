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

/// A filled round dot, as a polygon, so every export draws it alike.
PolygonOp dotOp(Point2 centre, double radius) => PolygonOp([
  for (var i = 0; i < 16; i++)
    Point2(
      centre.x + radius * math.cos(2 * math.pi * i / 16),
      centre.y + radius * math.sin(2 * math.pi * i / 16),
    ),
]);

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
    this.chargeOnLine = false,
  });

  /// Null for a text that isn't in the drawing yet, such as a new one being
  /// typed.
  final int? textId;
  final Point2 anchor;
  final List<List<LabelSpan>> lines;

  /// Draws superscript signs, as in H⁺ or Cu²⁺, in circles like atoms'
  /// charges.
  final bool circledCharges;

  /// Draws the sign its line ends with as an atom's charge too, for the
  /// charge at a bracket's corner, as in − or 2+, which stands on the
  /// line.
  final bool chargeOnLine;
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

/// Where each span of a text's [line] starts, from the line's left, and
/// how wide the line is, measured with [widthOf]: one after the other,
/// except that a superscript and a subscript right after each other are
/// stacked, the second starting where the first does, as in e⁻ with solv.
/// below it or SO₄²⁻ with the 2⁻ above the 4, and what follows goes on
/// after the wider of the two. Of more scripts in a row, they're stacked
/// in pairs from the left.
({List<double> lefts, double width}) textLineLayout(
  List<LabelSpan> line,
  SpanWidth widthOf,
) {
  final lefts = <double>[];
  var x = 0.0;
  var pairStart = 0.0;
  double? firstEnd;
  var groups = 0;
  int? previous;
  void endStack() {
    if (firstEnd case final end?) x = math.max(x, end);
    firstEnd = null;
  }

  for (final span in line) {
    final script = _scriptOf(span);
    if (script == 0) {
      groups = 0;
      endStack();
    } else if (script != previous) {
      groups++;
      if (groups.isEven) {
        firstEnd = x;
        x = pairStart;
      } else {
        endStack();
        pairStart = x;
      }
    }
    lefts.add(x);
    x += widthOf(span);
    previous = script;
  }
  endStack();
  return (lefts: lefts, width: x);
}

/// 0 for a span on the line, 1 for a subscript and 2 for a superscript.
int _scriptOf(LabelSpan span) => span.subscript
    ? 1
    : span.raised
    ? 2
    : 0;

/// Whether [line] stacks a subscript and a superscript, as
/// [textLineLayout] lays it out.
bool _stacks(List<LabelSpan> line) {
  for (var i = 1; i < line.length; i++) {
    final (before, after) = (_scriptOf(line[i - 1]), _scriptOf(line[i]));
    if (before != 0 && after != 0 && before != after) return true;
  }
  return false;
}

/// Whether the character at [at] of the superscript [span] is drawn as a
/// charge, as [textOps] draws it: a sign, or a count right before one.
bool _isCharge(LabelSpan span, int at) {
  final text = span.text;
  if (textSigns.contains(text[at])) return true;
  var end = at;
  while (end < text.length && _isDigit(text[end])) {
    end++;
  }
  return end > at && end < text.length && textSigns.contains(text[end]);
}

bool _isDigit(String char) =>
    char.codeUnitAt(0) >= 0x30 && char.codeUnitAt(0) <= 0x39;

/// The subscripts and superscripts of [spans] stacked on each other, as
/// [layout] lays them out: for each pair, the span the first starts at,
/// the span the second starts at and the span after the second.
List<({int first, int second, int end})> _stackedPairs(
  List<LabelSpan> spans,
  ({List<double> lefts, double width}) layout,
  SpanWidth widthOf,
) => [
  for (var i = 1; i < spans.length; i++)
    if (layout.lefts[i] < layout.lefts[i - 1] + widthOf(spans[i - 1]) - 1e-9)
      (
        first: _groupStart(spans, i - 1),
        second: i,
        end: _groupEnd(spans, i),
      ),
];

int _groupStart(List<LabelSpan> spans, int at) {
  var start = at;
  while (start > 0 && _scriptOf(spans[start - 1]) == _scriptOf(spans[at])) {
    start--;
  }
  return start;
}

int _groupEnd(List<LabelSpan> spans, int at) {
  var end = at + 1;
  while (end < spans.length && _scriptOf(spans[end]) == _scriptOf(spans[at])) {
    end++;
  }
  return end;
}

/// The top and bottom of the caret before the character at [column] of
/// line [line] of [text], as [textOps] draws it with [glyphWidth]: as
/// high as the character before it, so it's small and raised after a
/// superscript, centred on a charge's sign after one, and small and
/// lowered after a subscript, or as the one after it at the start of a
/// line.
///
/// Where a subscript and a superscript are stacked, [script] says which
/// row the caret stands in, as the same column can be in both: in the
/// superscript or the subscript, from its start to its end, or with
/// [TextScript.normal] on the line, after the wider of the two at the
/// pair's end. Without it, or where it has no such row, the character
/// before the caret decides.
(Point2, Point2) textCaret(
  TextOp text,
  SpanWidth glyphWidth,
  int line,
  int column, {
  TextScript? script,
}) {
  final widthOf = withSignRoom(glyphWidth);
  final spans = line < text.lines.length ? text.lines[line] : <LabelSpan>[];
  final layout = textLineLayout(spans, widthOf);
  final left = text.anchor.x - layout.width / 2;
  final lineY = text.anchor.y + line * TextLayout.lineHeight;
  final starts = <int>[0];
  for (final span in spans) {
    starts.add(starts.last + span.text.length);
  }
  double xAt(int span, int column) =>
      left +
      layout.lefts[span] +
      widthOf(
        spans[span].withText(
          spans[span].text.substring(0, column - starts[span]),
        ),
      );

  var x = left;
  LabelSpan? style = spans.isEmpty ? null : spans.first;
  var charge = style != null && style.raised && _isCharge(style, 0);
  var placed = false;
  if (script != null) {
    for (final pair in _stackedPairs(spans, layout, widthOf)) {
      if (script == TextScript.normal) {
        if (column != starts[pair.end]) continue;
        final firstEnd =
            layout.lefts[pair.second - 1] + widthOf(spans[pair.second - 1]);
        final secondEnd =
            layout.lefts[pair.end - 1] + widthOf(spans[pair.end - 1]);
        x = left + math.max(firstEnd, secondEnd);
        style = const LabelSpan('');
        charge = false;
        placed = true;
        break;
      }
      final wanted = script == TextScript.superscript ? 2 : 1;
      final (from, to) = _scriptOf(spans[pair.first]) == wanted
          ? (pair.first, pair.second)
          : (pair.second, pair.end);
      if (column < starts[from] || column > starts[to]) continue;
      if (column == starts[from]) {
        x = left + layout.lefts[from];
        style = spans[from];
        charge = style.raised && _isCharge(style, 0);
      } else {
        var j = from;
        while (starts[j + 1] < column) {
          j++;
        }
        x = xAt(j, column);
        style = spans[j];
        charge = style.raised && _isCharge(style, column - starts[j] - 1);
      }
      placed = true;
      break;
    }
  }
  if (!placed) {
    for (final (i, span) in spans.indexed) {
      if (column > starts[i] && column <= starts[i + 1]) {
        x = xAt(i, column);
        style = span;
        charge = span.raised && _isCharge(span, column - starts[i] - 1);
        if (script == TextScript.normal) {
          style = const LabelSpan('');
          charge = false;
        }
        break;
      }
    }
  }
  final fontSize = lineFontSize(style ?? const LabelSpan(''));
  if (charge) {
    final middle = lineY - _textSignAbove(circled: text.circledCharges);
    final half = fontSize * (LabelLayout.ascent + LabelLayout.descent) / 2;
    return (Point2(x, middle - half), Point2(x, middle + half));
  }
  final baseline = style == null
      ? lineY + AcsStyle.fontSize * LabelLayout.capHeight / 2
      : spanBaseline(LabelOp(Point2(x, lineY), [style]), style);
  return (
    Point2(x, baseline - fontSize * LabelLayout.ascent),
    Point2(x, baseline + fontSize * LabelLayout.descent),
  );
}

/// Where a click at [point] puts the caret in [text], as [textOps] draws it
/// with [glyphWidth], when it's on a subscript and a superscript stacked
/// on each other: in the row above or below, by which is nearer, at the
/// place between its characters nearest across, with the row as
/// [textCaret] takes it. Null for a click anywhere else, which the text
/// field places itself, as it lays the text out on one line and can't
/// tell above from below.
({int line, int column, TextScript script})? textCaretAt(
  TextOp text,
  SpanWidth glyphWidth,
  Point2 point,
) {
  if (text.lines.isEmpty) return null;
  final widthOf = withSignRoom(glyphWidth);
  final line = ((point.y - text.anchor.y) / TextLayout.lineHeight)
      .round()
      .clamp(0, text.lines.length - 1);
  final spans = text.lines[line];
  final layout = textLineLayout(spans, widthOf);
  final left = text.anchor.x - layout.width / 2;
  final lineY = text.anchor.y + line * TextLayout.lineHeight;
  final starts = <int>[0];
  for (final span in spans) {
    starts.add(starts.last + span.text.length);
  }
  double groupEnd(int to) => layout.lefts[to - 1] + widthOf(spans[to - 1]);
  double middle(LabelSpan span) =>
      spanBaseline(LabelOp(Point2(0, lineY), [span]), span) -
      lineFontSize(span) * LabelLayout.capHeight / 2;
  for (final pair in _stackedPairs(spans, layout, widthOf)) {
    final pairLeft = left + layout.lefts[pair.first];
    final pairRight =
        left + math.max(groupEnd(pair.second), groupEnd(pair.end));
    if (point.x < pairLeft || point.x > pairRight) continue;
    final inSecond =
        (point.y - middle(spans[pair.second])).abs() <
        (point.y - middle(spans[pair.first])).abs();
    final (from, to) = inSecond
        ? (pair.second, pair.end)
        : (pair.first, pair.second);
    var bestColumn = starts[from];
    var bestDistance = double.infinity;
    for (var j = from; j < to; j++) {
      final span = spans[j];
      for (var k = j == from ? 0 : 1; k <= span.text.length; k++) {
        final x =
            left +
            layout.lefts[j] +
            widthOf(span.withText(span.text.substring(0, k)));
        final distance = (point.x - x).abs();
        if (distance < bestDistance) {
          (bestColumn, bestDistance) = (starts[j] + k, distance);
        }
      }
    }
    return (
      line: line,
      column: bestColumn,
      script: spans[from].raised
          ? TextScript.superscript
          : TextScript.subscript,
    );
  }
  return null;
}

/// What [text] draws: [textLines], with superscript signs drawn as atoms'
/// charges are, the same size and in circles where it has
/// [TextOp.circledCharges], so a charge looks the same in a text as on an
/// atom. Signs on the line, such as the + of + H⁺, are plus signs and stay
/// characters.
List<DrawOp> textOps(TextOp text, SpanWidth widthOf) => [
  for (final line in textLines(text, widthOf))
    if (text.chargeOnLine)
      ..._chargeOnLine(line, widthOf, circled: text.circledCharges)
    else
      ..._withSigns(line, withSignRoom(widthOf), circled: text.circledCharges),
];

/// [line], a charge at a bracket's corner such as − or 2+, with its sign
/// drawn as an atom's charge is, in the middle of its character's room
/// and of the capitals' height, so the text's box stays as its characters
/// make it; or [line] itself when it doesn't end with a sign.
List<DrawOp> _chargeOnLine(
  LabelOp line,
  SpanWidth widthOf, {
  required bool circled,
}) {
  final span = line.spans.last;
  if (line.spans.length != 1 ||
      span.text.isEmpty ||
      !textSigns.contains(span.text[span.text.length - 1])) {
    return [line];
  }
  final count = span.withText(span.text.substring(0, span.text.length - 1));
  final left = line.anchor.x - widthOf(span) / 2;
  final countWidth = count.text.isEmpty ? 0.0 : widthOf(count);
  final extent = circled
      ? ChargeLayout.circleRadius
      : ChargeLayout.signHalfSize;
  return [
    if (count.text.isNotEmpty)
      LabelOp(Point2(left + countWidth / 2, line.anchor.y), [count]),
    ...signOps(
      Point2(
        // After a count, the gap an atom's charge keeps from its count,
        // which reaches a little past the character's room when circled.
        count.text.isEmpty
            ? left + widthOf(span) / 2
            : left + countWidth + ChargeLayout.countGap + extent,
        line.anchor.y,
      ),
      positive: span.text.endsWith('+'),
      circled: circled,
    ),
  ];
}

List<DrawOp> _withSigns(
  LabelOp line,
  SpanWidth widthOf, {
  required bool circled,
}) {
  if (!line.spans.any((span) => span.raised && span.text.contains(_anySign)) &&
      !_stacks(line.spans)) {
    return [line];
  }
  final ops = <DrawOp>[];
  var segment = <LabelSpan>[];
  var segmentLeft = 0.0;
  var segmentEnd = 0.0;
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

  final lineLeft = line.anchor.x - widthOf(line.spans.first) / 2;
  final lefts = [
    for (final left in textLineLayout(line.spans, widthOf).lefts)
      lineLeft + left,
  ];
  for (final (i, span) in line.spans.indexed) {
    if (!span.raised) {
      // A script stacked on another, or what follows it, starts elsewhere
      // than where the segment ends.
      if (segment.isNotEmpty && (lefts[i] - segmentEnd).abs() > 1e-9) flush();
      if (segment.isEmpty) segmentLeft = lefts[i];
      segment.add(span);
      segmentEnd = lefts[i] + widthOf(span);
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
          final digits = LabelSpan(
            part,
            superscript: true,
            bold: span.bold,
            italic: span.italic,
          );
          ops.add(LabelOp(Point2(left + widthOf(digits) / 2, signY), [digits]));
          continue;
        }
        if (segment.isNotEmpty && (left - segmentEnd).abs() > 1e-9) flush();
        if (segment.isEmpty) segmentLeft = left;
        segment.add(span.withText(part));
        segmentEnd = left + widthOf(span.withText(part));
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
  final width = textLineLayout(line, widthOf).width;
  final left = text.anchor.x - width / 2;
  return LabelOp(
    Point2(
      left + widthOf(line.first) / 2,
      text.anchor.y + index * TextLayout.lineHeight,
    ),
    line,
  );
}

/// How much of [span]'s room is left after the sign it ends with, if it's
/// a superscript ending in one, drawn [extent] either side of its centre:
/// [textSignRoom] makes room for a circled sign and [ChargeLayout.labelGap]
/// after it, circled or not.
double _roomAfterSign(LabelSpan span, double extent) {
  if (!span.raised) return 0;
  final parts = signParts(span.text).toList();
  if (parts.isEmpty || !textSigns.contains(parts.last)) return 0;
  final before = parts.take(parts.length - 1).join();
  final drawn = signAfterCount(before)
      ? ChargeLayout.countGap + 2 * extent
      : ChargeLayout.aboveCaps(extent) + extent;
  return textSignRoom(before) - drawn;
}

/// The box around [text], one font size high per line like a label's
/// frame, and lower where the last line has subscripts. It ends on the
/// right where the last sign is drawn, without the room left after it. A
/// text without letters, such as a new one, is a narrow box around its
/// anchor, so it can still be shown and clicked.
(Point2, Point2) textBounds(TextOp text, SpanWidth glyphWidth) {
  final widthOf = withSignRoom(glyphWidth);
  final circled = text.circledCharges;
  final extent = circled
      ? ChargeLayout.circleRadius
      : ChargeLayout.signHalfSize;
  var width = 0.0;
  var right = double.negativeInfinity;
  for (final line in text.lines) {
    final layout = textLineLayout(line, widthOf);
    width = math.max(width, layout.width);
    var drawn = 0.0;
    for (final (i, span) in line.indexed) {
      drawn = math.max(
        drawn,
        layout.lefts[i] + widthOf(span) - _roomAfterSign(span, extent),
      );
    }
    right = math.max(right, drawn - layout.width / 2);
  }
  if (width < AcsStyle.fontSize / 2) {
    width = AcsStyle.fontSize / 2;
    right = width / 2;
  }
  final last = text.lines.isEmpty ? const <LabelSpan>[] : text.lines.last;
  final drop = last.any((span) => span.subscript)
      ? AcsStyle.fontSize * LabelLayout.subscriptDrop
      : 0.0;
  final first = text.lines.isEmpty ? const <LabelSpan>[] : text.lines.first;
  final charged = first.any(
    (span) => span.raised && span.text.contains(_anySign),
  );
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
      text.anchor.x + right,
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
    this.marks,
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

  /// The atom's electron pairs and radical electrons, where they're placed
  /// by themselves, which an automatically placed charge keeps clear of, as
  /// they take the open angles between the bonds and the charge is only a
  /// mark beside them. Marks dragged elsewhere never move the charge.
  final ElectronMarksOp? marks;

  ChargeOp withLabel(LabelOp? label) => ChargeOp(
    atomId: atomId,
    anchor: anchor,
    label: label,
    charge: charge,
    direction: direction,
    bonds: bonds,
    circled: circled,
    at: at,
    marks: marks?.withLabel(label),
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

/// One mark beside an atom: an electron pair, or a radical's single
/// electron. [direction] is from the atom towards it, in radians on the
/// page (y down), or null to place it in the open angles between the atom's
/// bonds.
typedef ElectronMark = ({double? direction, bool single});

/// An atom's electron pairs and radical electrons, as pairs of dots or
/// lines and single dots beside its [label], or beside the atom itself when
/// it's drawn without one. Where each goes depends on the label's width,
/// which only the UI can measure, so `electronMarkShapes` in
/// `electron_layout.dart` lays them out for each output.
final class ElectronMarksOp extends DrawOp {
  const ElectronMarksOp({
    required this.atomId,
    required this.anchor,
    required this.label,
    required this.marks,
    required this.bonds,
    required this.blocked,
    this.charge,
    this.lines = false,
  });

  final int atomId;

  /// The atom's position.
  final Point2 anchor;
  final LabelOp? label;

  /// The pairs, in their order, then the radical's electrons. Each is
  /// placed by itself in the direction it would take if none had been
  /// dragged, so dragging one never moves another.
  final List<ElectronMark> marks;

  /// The bonds leaving the atom, which automatically placed marks keep
  /// clear of.
  final List<ChargeObstacle> bonds;

  /// Directions the label's hydrogens take up, written beside the symbol or
  /// stacked above or below it, which automatically placed marks stay out
  /// of as they do of bonds, in radians on the page.
  final List<double> blocked;

  /// The atom's charge where it sits inside a delocalised system, which
  /// automatically placed marks keep clear of. Any other charge keeps clear
  /// of the marks instead ([ChargeOp.marks]), or sits where it was dragged.
  final ChargeOp? charge;

  /// Pairs as lines rather than two dots, as German textbooks draw them.
  final bool lines;

  ElectronMarksOp withLabel(LabelOp? label) => ElectronMarksOp(
    atomId: atomId,
    anchor: anchor,
    label: label,
    marks: marks,
    bonds: bonds,
    blocked: blocked,
    charge: charge?.withLabel(label),
    lines: lines,
  );

  /// The marks as they're placed by themselves, as if none had been
  /// dragged.
  ElectronMarksOp get allAutomatic => ElectronMarksOp(
    atomId: atomId,
    anchor: anchor,
    label: label,
    marks: [
      for (final mark in marks) (direction: null, single: mark.single),
    ],
    bonds: bonds,
    blocked: blocked,
    charge: charge,
    lines: lines,
  );
}

/// Highlights mark [index] of [marks] under the pointer, so it's clear it
/// can be dragged. Shown on screen only; exports leave it out.
final class ElectronMarkHighlightOp extends DrawOp {
  const ElectronMarkHighlightOp(this.marks, this.index);

  final ElectronMarksOp marks;
  final int index;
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

/// A bare atom measures half a line width around its spot, the ink of its
/// bond ends, so gaps, captions, brackets and middles measure to what's
/// drawn, the same beside a vertex as beside a label. It measured the
/// hover highlight's 5 pt at first, which stood a plus halfway between
/// benzene and CH₃⁺ visibly nearer the CH₃⁺.
const bareAtomHalfSize = AcsStyle.lineWidth / 2;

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

/// A frame: a page's edge and, inside its margins, the text area, drawn
/// as thin grey lines behind the drawing, the one exports cut at darker,
/// with its name at the top left corner. Shown on screen only; exports
/// leave it out, and cut at it instead.
final class FrameOp extends DrawOp {
  const FrameOp(
    this.page,
    this.textArea, {
    required this.cutAtTextArea,
    this.name,
  });

  final ({Point2 topLeft, Point2 bottomRight}) page;
  final ({Point2 topLeft, Point2 bottomRight}) textArea;
  final bool cutAtTextArea;
  final String? name;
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
/// points down) while it turns the selection. It's drawn last, on a white
/// disc, so whatever lies under it can't hide it.
final class RotationHandleOp extends SelectionOp {
  const RotationHandleOp(this.centre, {this.angle = 0});

  final Point2 centre;
  final double angle;

  static const radius = 5.0;

  /// The arrow with its heads reaches about [radius] + 1 from [centre], and
  /// the disc leaves a margin around it, as bonds leave one around labels.
  static const discRadius = radius + 1 + AcsStyle.marginWidth;
}

/// A round handle on an end of the arrow under the pointer, which a drag
/// stretches and turns the arrow by.
final class ArrowHandleOp extends SelectionOp {
  const ArrowHandleOp(this.centre);

  final Point2 centre;

  static const radius = 2.5;
}

/// A handle at a corner or the middle of an edge of a selected frame's
/// page, which a drag resizes, drawn like [ArrowHandleOp].
final class FrameHandleOp extends SelectionOp {
  const FrameHandleOp(this.centre);

  final Point2 centre;
}

/// A measurement shown beside an edge while a frame's edge or margin is
/// dragged, such as "210 mm · A4", on a small card at the same size on
/// screen at every zoom: [at] is the middle of the edge, and the card sits
/// on its [side], outside what it measures, so it doesn't cover it.
final class ReadoutOp extends SelectionOp {
  const ReadoutOp(this.at, this.text, this.side);

  final Point2 at;
  final String text;
  final ReadoutSide side;
}

/// Which side of its edge a [ReadoutOp]'s card sits on.
enum ReadoutSide { left, top, right, bottom }

/// A handle at [centre] at the far end of a tangent of an arrow's curve
/// from [end], an end of the arrow or a point added on it, joined to it by
/// a thin line, shown while the arrow's popup is open. Dragged, it turns
/// the tangent and sets how far it reaches.
final class ArrowShapeHandleOp extends SelectionOp {
  const ArrowShapeHandleOp(this.end, this.centre);

  final Point2 end;
  final Point2 centre;
}

/// A point added on an arrow's curve, at [centre], shown while the arrow's
/// popup is open: dragged, it moves the point, and clicked, it opens the
/// point's popup.
final class ArrowPointHandleOp extends SelectionOp {
  const ArrowPointHandleOp(this.centre);

  final Point2 centre;
}

/// The junction of an arrow's branch, at [centre] on the branch just off
/// the arrow's curve, so two junctions in one place stay apart, shown
/// while the arrow's popup is open: dragged, it slides the junction along
/// the curve.
final class ArrowJunctionHandleOp extends SelectionOp {
  const ArrowJunctionHandleOp(this.centre);

  final Point2 centre;
}

/// A small + at [centre] beside the handle of an arrow's end that joins
/// something, shown while the arrow's popup is open: dragged to another
/// structure or text, it joins that to the end too, as one with the rest.
final class ArrowJoinHandleOp extends SelectionOp {
  const ArrowJoinHandleOp(this.centre);

  final Point2 centre;
}

/// A small handle at [centre], the middle of one of several items an
/// arrow's end joins as one, shown while the arrow's popup is open:
/// dragged to another structure or text, it swaps the item for that, and
/// dragged into empty space, it takes the item off the end.
final class ArrowMemberHandleOp extends SelectionOp {
  const ArrowMemberHandleOp(this.centre);

  final Point2 centre;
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
    this.stacked = false,
    this.bold = false,
    this.italic = false,
    this.smallCap = false,
  });

  final String text;
  final bool subscript;

  /// As small as a subscript, but centred on the anchor, such as the 2 of a
  /// 2+ charge.
  final bool superscript;

  /// As small as a subscript, but above the line, as superscripts are in
  /// text objects, such as the 2+ of Cu²⁺.
  final bool raised;

  /// Starts where the span before it does, over or under it, as the ² of
  /// R₂² in a label, and what follows goes on after the wider of the two.
  final bool stacked;

  /// For compound numbers in text objects; labels are never bold.
  final bool bold;

  final bool italic;

  /// Capitals standing for small letters in small capitals, drawn smaller,
  /// as Arial has no small capitals of its own (see [smallCapParts]).
  final bool smallCap;

  bool get small => subscript || superscript || raised;

  /// [text] in this span's style, such as for measuring one character.
  LabelSpan withText(String text) => _copy(text: text, stacked: stacked);

  /// This span [stacked] on the one before it, or not.
  LabelSpan withStacked(bool stacked) => _copy(text: text, stacked: stacked);

  LabelSpan _copy({required String text, required bool stacked}) => LabelSpan(
    text,
    subscript: subscript,
    superscript: superscript,
    raised: raised,
    stacked: stacked,
    bold: bold,
    italic: italic,
    smallCap: smallCap,
  );
}

/// [text] in small capitals, as Arial has none: its small letters as
/// capitals, [LabelLayout.smallCapScale] as large, as word processors make
/// them up, and the rest as it is, each part with whether it's such a
/// capital. Letters whose capital is more than one character, such as ß,
/// stay small, so each character still has one, which carets count on.
Iterable<(String, bool)> smallCapParts(String text) sync* {
  final buffer = StringBuffer();
  var small = false;
  for (final char in text.split('')) {
    final upper = char.toUpperCase();
    final isSmall = upper.length == 1 && upper != char;
    if (buffer.isNotEmpty && isSmall != small) {
      yield (buffer.toString(), small);
      buffer.clear();
    }
    small = isSmall;
    buffer.write(isSmall ? upper : char);
  }
  if (buffer.isNotEmpty) yield (buffer.toString(), small);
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

  /// Small capitals' size, as LibreOffice makes them up for fonts without
  /// them.
  static const smallCapScale = 0.8;
  static const subscriptDrop = 0.25;

  /// How far a raised superscript's baseline sits above the line's.
  static const superscriptRise = 0.33;

  /// Arial's ascent and descent, which a text's caret spans.
  static const ascent = 0.905;
  static const descent = 0.212;

  /// Arial's capitals and digits are about this wide on average.
  static const averageWidth = 0.68;
}

/// Where each span of [label] starts, given their [widths], so that the lead
/// span is centred on the anchor.
List<double> spanLefts(LabelOp label, List<double> widths) {
  final offsets = spanOffsets(label.spans, widths);
  final left =
      label.anchor.x - offsets[label.leadIndex] - widths[label.leadIndex] / 2;
  return [for (final offset in offsets) left + offset];
}

/// Where each of [spans] starts, from the start of the first, given their
/// [widths]: one after another, except that a [LabelSpan.stacked] one
/// starts where the one before it does.
List<double> spanOffsets(List<LabelSpan> spans, List<double> widths) {
  final offsets = <double>[];
  var x = 0.0;
  for (final (i, width) in widths.indexed) {
    final left = i > 0 && spans[i].stacked ? offsets[i - 1] : x;
    offsets.add(left);
    x = math.max(x, left + width);
  }
  return offsets;
}

/// How far the spans starting at [lefts], [widths] wide, reach right.
double spansRight(List<double> lefts, List<double> widths) => [
  for (final (i, left) in lefts.indexed) left + widths[i],
].reduce(math.max);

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

double spanFontSize(LabelSpan span) =>
    lineFontSize(span) * (span.smallCap ? LabelLayout.smallCapScale : 1);

/// [spanFontSize] without small capitals' scale, as high as the caret
/// stands in such a span, as in the rest of its line.
double lineFontSize(LabelSpan span) => span.small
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
(Point2, Point2) estimateLabelBounds(LabelOp label) =>
    labelBounds(label, estimateSpanWidth);

/// The top-left and bottom-right corners of [label], its spans measured with
/// [widthOf].
(Point2, Point2) labelBounds(LabelOp label, SpanWidth widthOf) {
  final widths = [for (final span in label.spans) widthOf(span)];
  final lefts = spanLefts(label, widths);
  final left = lefts.first;
  final halfCap = LabelLayout.capHeight * AcsStyle.fontSize / 2;
  final drop = label.spans.any((span) => span.subscript)
      ? LabelLayout.subscriptDrop * AcsStyle.fontSize
      : 0.0;
  return (
    Point2(left, label.anchor.y - halfCap),
    Point2(spansRight(lefts, widths), label.anchor.y + halfCap + drop),
  );
}

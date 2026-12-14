// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'atom_label.dart';
import 'drawing.dart';

/// Where the label field's caret can stand: before character [offset] of
/// the field's text. Where a subscript and a superscript are stacked,
/// [script] says which row, as the same offset can be the end of one and
/// the line after the pair: the superscript, the subscript, or
/// [TextScript.normal] for the line after the pair. Null where the
/// character before the caret decides.
final class LabelStop {
  const LabelStop._(this.offset, this.script, this._span, this._column);

  final int offset;
  final TextScript? script;

  /// The span the caret stands in and how many of its characters come
  /// before it; -1 for the line before the first span, and for the line
  /// after a stacked pair the pair's first span with -1.
  final int _span;
  final int _column;

  bool _at(int span, int column) => _span == span && _column == column;
}

/// The label typed in the field, matched character by character with how
/// it's drawn, so the field's caret can stand where the drawn label puts
/// each character: raised, lowered, or in one row of a subscript and a
/// superscript stacked on each other.
final class TypedLabel {
  TypedLabel._(
    this.text,
    this.end,
    this._anchor,
    this._leadIndex,
    this.spans,
    this._spanOf,
  );

  /// The field's text.
  final String text;

  /// Where its charge starts, or its length.
  final int end;

  final Point2 _anchor;
  final int _leadIndex;

  /// The drawn label's spans in the order typed: a stacked pair typed the
  /// other way round, as R_2^2 for R^2_2, is swapped, which draws the same.
  final List<LabelSpan> spans;

  /// For each character before [end], the span it's drawn in, or null for
  /// the ^, _ and braces that aren't drawn.
  final List<int?> _spanOf;

  /// [typed]'s characters matched with [label]'s, or null where they
  /// differ, as for OH drawn as HO, R'' drawn as R″ or CH0 drawn as C.
  static TypedLabel? of(LabelOp label, String typed) {
    final end = chargeStart(typed) ?? typed.length;
    final shown = typedInDrawnCase(typed).substring(0, end);
    final scripts = labelCharScripts(shown);
    final chars = [
      for (final (i, script) in scripts.indexed)
        if (script != null) i,
    ];
    final spans = <LabelSpan>[];
    final spanOf = List<int?>.filled(end, null);
    var next = 0;
    String segment(int length) =>
        [for (var k = next; k < next + length; k++) shown[chars[k]]].join();
    void take(LabelSpan span) {
      for (var k = 0; k < span.text.length; k++) {
        spanOf[chars[next++]] = spans.length;
      }
      spans.add(span);
    }

    var i = 0;
    while (i < label.spans.length) {
      final first = label.spans[i];
      final second = i + 1 < label.spans.length && label.spans[i + 1].stacked
          ? label.spans[i + 1]
          : null;
      final length = first.text.length + (second?.text.length ?? 0);
      if (next + length > chars.length) return null;
      final typedPart = segment(length);
      if (second == null) {
        if (typedPart != first.text) return null;
        take(first);
        i++;
        continue;
      }
      final asDrawn = typedPart == first.text + second.text;
      final theOtherWay = typedPart == second.text + first.text;
      final bool swapped;
      if (asDrawn && theOtherWay) {
        swapped =
            scripts[chars[next]] == _rowOf(second) &&
            scripts[chars[next + second.text.length]] == _rowOf(first);
      } else if (asDrawn) {
        swapped = false;
      } else if (theOtherWay) {
        swapped = true;
      } else {
        return null;
      }
      if (swapped) {
        take(second.withStacked(false));
        take(first.withStacked(true));
      } else {
        take(first);
        take(second);
      }
      i += 2;
    }
    if (next != chars.length) return null;
    return TypedLabel._(
      typed,
      end,
      label.anchor,
      label.leadIndex,
      spans,
      spanOf,
    );
  }

  static TextScript _rowOf(LabelSpan span) => span.subscript
      ? TextScript.subscript
      : span.small
      ? TextScript.superscript
      : TextScript.normal;

  /// The span character [index] of the text is drawn in, or null for a ^,
  /// _ or brace that isn't, and for the charge.
  int? spanOf(int index) => index < end ? _spanOf[index] : null;

  /// Whether [span] is the second of a stacked pair.
  bool isStacked(int span) => span > 0 && spans[span].stacked;

  /// How much wider the second of the stacked pair [span] ends is than
  /// its first, measured with [widthOf], or 0 where it isn't.
  double stackedExtra(int span, SpanWidth widthOf) => math.max(
    0,
    widthOf(spans[span]) - widthOf(spans[span - 1]),
  );

  late final List<List<int>> _charsOf = () {
    final chars = [for (final _ in spans) <int>[]];
    for (final (i, span) in _spanOf.indexed) {
      if (span != null) chars[span].add(i);
    }
    return chars;
  }();

  /// Whether [span] is one of a stacked pair.
  bool _inPair(int span) =>
      span >= 0 &&
      (isStacked(span) || span + 1 < spans.length && isStacked(span + 1));

  /// Where the caret before [offset] stands, as the character before it
  /// draws it: in that character's span, after it. After a ^, _ or brace,
  /// or at the start, the next drawn character's span, before it; after
  /// the last one, the last drawn character.
  (int, int) _placeOf(int offset) {
    final at = math.min(offset, end);
    int columnBefore(int index, int span) =>
        _charsOf[span].where((i) => i < index).length;
    if (at > 0) {
      if (_spanOf[at - 1] case final span?) {
        return (span, columnBefore(at, span));
      }
    }
    for (var i = at; i < end; i++) {
      if (_spanOf[i] case final span?) return (span, columnBefore(i, span));
    }
    for (var i = at - 1; i >= 0; i--) {
      if (_spanOf[i] case final span?) {
        return (span, columnBefore(i, span) + 1);
      }
    }
    return (-1, 0);
  }

  /// Where the caret can stand, in the order the arrow keys walk them: one
  /// stop for each place in the drawn label, so an offset before a brace
  /// and one after it, which draw the same, are one. A stacked pair is
  /// walked as texts walk it: into the superscript's start, along it, down
  /// to the subscript's start, along it, and on to the line after the pair.
  late final List<LabelStop> stops = () {
    final stops = <LabelStop>[];
    (int, int)? last;
    var added = false;
    for (var offset = 0; offset <= end; offset++) {
      final place = _placeOf(offset);
      if (place == last) {
        if (added) stops.last = LabelStop._(offset, null, place.$1, place.$2);
        continue;
      }
      last = place;
      added = !_inPair(place.$1);
      if (added) {
        stops.add(LabelStop._(offset, null, place.$1, place.$2));
      } else if (stops.isEmpty) {
        stops.add(LabelStop._(offset, null, -1, 0));
      }
    }
    for (var span = 1; span < spans.length; span++) {
      if (!spans[span].stacked) continue;
      final pair = [span - 1, span];
      final pairEnd = () {
        var at = end;
        while (at > 0 && !pair.contains(_placeOf(at).$1)) {
          at--;
        }
        return at;
      }();
      final after = stops.indexWhere((stop) => stop.offset > pairEnd);
      final rows = <LabelStop>[];
      for (final row in [TextScript.superscript, TextScript.subscript]) {
        final s = pair.firstWhere((s) => _rowOf(spans[s]) == row);
        final chars = _charsOf[s];
        rows.add(LabelStop._(chars.first, row, s, 0));
        for (final (k, index) in chars.indexed) {
          rows.add(LabelStop._(index + 1, row, s, k + 1));
        }
      }
      rows.add(LabelStop._(pairEnd, TextScript.normal, span - 1, -1));
      stops.insertAll(after < 0 ? stops.length : after, rows);
    }
    return stops;
  }();

  /// The stop the caret before [offset] stands at, in the row [script]
  /// where it has one, or -1 for none.
  int stopIndex(int offset, TextScript? script) {
    if (script != null) {
      final index = stops.indexWhere(
        (stop) => stop.offset == offset && stop.script == script,
      );
      if (index >= 0) return index;
    }
    final (span, column) = _placeOf(offset);
    final index = stops.indexWhere(
      (stop) => stop.script != TextScript.normal && stop._at(span, column),
    );
    return index >= 0
        ? index
        : stops.lastIndexWhere((stop) => stop.offset <= offset);
  }

  LabelOp get _label => LabelOp(_anchor, spans, leadIndex: _leadIndex);

  /// The top and bottom of the caret before [offset], in the row [script],
  /// as the drawn label places it with [widthOf]: as high as the character
  /// before it, so small and raised in a superscript or a placeholder's
  /// number, and small and lowered in a subscript, or at full height on
  /// the line after a stacked pair.
  (Point2, Point2) caret(SpanWidth widthOf, int offset, {TextScript? script}) {
    final index = stopIndex(offset, script);
    final stop = stops[index < 0 ? 0 : index];
    final widths = [for (final span in spans) widthOf(span)];
    final lefts = spans.isEmpty ? const <double>[] : spanLefts(_label, widths);
    final double x;
    final LabelSpan style;
    if (stop._span < 0) {
      x = spans.isEmpty ? _anchor.x : lefts.first;
      style = const LabelSpan('');
    } else if (stop._column < 0) {
      final first = stop._span;
      x = math.max(
        lefts[first] + widths[first],
        lefts[first + 1] + widths[first + 1],
      );
      style = const LabelSpan('');
    } else {
      style = spans[stop._span];
      x =
          lefts[stop._span] +
          widthOf(style.withText(style.text.substring(0, stop._column)));
    }
    final fontSize = lineFontSize(style);
    final baseline = spanBaseline(_label, style);
    return (
      Point2(x, baseline - fontSize * LabelLayout.ascent),
      Point2(x, baseline + fontSize * LabelLayout.descent),
    );
  }

  /// Where a click at [point] puts the caret when it's on a subscript and
  /// a superscript stacked on each other, as the drawn label places them
  /// with [widthOf]: in the row above or below, by which is nearer, at the
  /// place between its characters nearest across. Null for a click
  /// anywhere else, which the field places itself.
  LabelStop? stopAt(SpanWidth widthOf, Point2 point) {
    if (spans.isEmpty) return null;
    final widths = [for (final span in spans) widthOf(span)];
    final lefts = spanLefts(_label, widths);
    double middle(LabelSpan span) =>
        spanBaseline(_label, span) -
        lineFontSize(span) * LabelLayout.capHeight / 2;
    for (var span = 1; span < spans.length; span++) {
      if (!spans[span].stacked) continue;
      final first = span - 1;
      final right = math.max(
        lefts[first] + widths[first],
        lefts[span] + widths[span],
      );
      if (point.x < lefts[first] || point.x > right) continue;
      final nearer =
          (point.y - middle(spans[span])).abs() <
              (point.y - middle(spans[first])).abs()
          ? span
          : first;
      LabelStop? best;
      var bestDistance = double.infinity;
      for (final stop in stops) {
        if (stop._span != nearer || stop._column < 0) continue;
        final x =
            lefts[nearer] +
            widthOf(
              spans[nearer].withText(
                spans[nearer].text.substring(0, stop._column),
              ),
            );
        final distance = (point.x - x).abs();
        if (distance < bestDistance) {
          (best, bestDistance) = (stop, distance);
        }
      }
      return best;
    }
    return null;
  }
}

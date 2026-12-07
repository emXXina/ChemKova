// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart' show Point2;

import 'drawing.dart';
import 'true_type.dart';

/// A font the screen falls back on for characters Arial lacks, such as ⇌
/// from Segoe UI Symbol, as `AcsStyle.fontFamilyFallback` lists them.
final class FallbackFont {
  const FallbackFont(
    this.font, {
    this.fakeBold = false,
    this.fakeItalic = false,
  });

  final TrueTypeFont font;

  /// For a style its family lacks, such as bold Segoe UI Symbol, which the
  /// screen makes up by thickening or slanting the regular glyphs.
  final bool fakeBold;
  final bool fakeItalic;
}

/// The fonts found on the computer that exports draw labels with, so they
/// look as on screen: Arial, or a font with its widths, and the fonts the
/// screen falls back on for what it lacks.
final class ExportFonts {
  const ExportFonts({
    this.styles = const [null, null, null, null],
    this.fallbacks = const [[], [], [], []],
  });

  /// Nothing found, such as in tests: PDFs use Helvetica, and SVGs and EMFs
  /// leave every character to the program showing them.
  static const none = ExportFonts();

  /// Regular, bold, italic and bold italic, as [fontStyleOf] numbers them,
  /// null where none was found.
  final List<TrueTypeFont?> styles;

  /// By style, in the order the screen tries them.
  final List<List<FallbackFont>> fallbacks;

  TrueTypeFont? mainFont(LabelSpan span) => styles[fontStyleOf(span)];

  /// Whether [span]'s main font draws [rune]: the font found, or without
  /// one, Windows' Western European characters, which Helvetica has in
  /// PDFs, and which programs showing SVGs and EMFs find in any font.
  bool hasInMain(int rune, LabelSpan span) => switch (mainFont(span)) {
    final font? => font.glyphOf(rune) != 0,
    null => inWinAnsi(rune),
  };

  /// The first fallback font with [rune] in [span]'s style, or null.
  FallbackFont? fallbackFor(int rune, LabelSpan span) {
    for (final fallback in fallbacks[fontStyleOf(span)]) {
      if (fallback.font.glyphOf(rune) != 0) return fallback;
    }
    return null;
  }
}

/// 0 regular, 1 bold, 2 italic, 3 bold italic.
int fontStyleOf(LabelSpan span) =>
    (span.bold ? 1 : 0) + (span.italic ? 2 : 0);

/// A piece of a span drawn in one font: the main one when [fallback] is
/// null, from [left] in points, where the screen puts it.
typedef FontRun = ({String text, FallbackFont? fallback, double left});

/// [span], starting at [left], cut where its font changes: characters the
/// main font has ([ExportFonts.hasInMain]) stay together, and each character a
/// fallback font draws is a run of its own. Every run starts where [widthOf]
/// measures the text before it, as the screen places it, so another
/// font's widths never shift what follows. Characters no font has stay with
/// the main font.
List<FontRun> fontRuns(
  LabelSpan span,
  double left,
  SpanWidth widthOf,
  ExportFonts fonts,
) {
  final runs = <FontRun>[];
  final run = StringBuffer();
  FallbackFont? current;
  var start = 0;
  var runStart = 0;
  void finish() {
    if (run.isEmpty) return;
    final before = span.text.substring(0, runStart);
    runs.add((
      text: run.toString(),
      fallback: current,
      left: before.isEmpty ? left : left + widthOf(span.withText(before)),
    ));
    run.clear();
  }

  for (final rune in span.text.runes) {
    final char = String.fromCharCode(rune);
    final fallback = fonts.hasInMain(rune, span)
        ? null
        : fonts.fallbackFor(rune, span);
    if (fallback != null || current != null) {
      finish();
      runStart = start;
    }
    current = fallback;
    run.write(char);
    start += char.length;
  }
  finish();
  return runs;
}

/// The slant the screen gives a font without italics, as Arial's italics
/// lean, 12°.
final fakeItalicSlant = math.tan(12 * math.pi / 180);

/// How wide a stroke around a glyph's outline thickens it as the screen
/// does for a font without bold, as Skia makes up bold: from 1/24 of the
/// font size at 9 points to 1/32 at 36 points.
double fakeBoldWidth(double size) {
  final t = ((size - 9) / (36 - 9)).clamp(0.0, 1.0);
  return size * (1 / 24 + t * (1 / 32 - 1 / 24));
}

/// A closed contour of a glyph's outline in points, y down: from [start],
/// lines to each segment's end, or quadratic curves through its [control].
typedef OutlineContour = ({
  Point2 start,
  List<({Point2? control, Point2 to})> segments,
});

/// [rune]'s outline in [fallback] at [size] points, its origin at [left]
/// on [baseline], slanted for a made-up italic.
List<OutlineContour> glyphOutline(
  FallbackFont fallback,
  int rune,
  double size,
  double left,
  double baseline,
) {
  final font = fallback.font;
  final scale = size / font.unitsPerEm;
  final slant = fallback.fakeItalic ? fakeItalicSlant : 0.0;
  Point2 place(({double x, double y, bool onCurve}) point) => Point2(
    left + (point.x + point.y * slant) * scale,
    baseline - point.y * scale,
  );
  return [
    for (final contour in font.outline(font.glyphOf(rune)))
      if (contour.isNotEmpty) _contour(contour, place),
  ];
}

/// TrueType leaves out the on-curve point between two control points,
/// which lies halfway between them, so it's put back here.
OutlineContour _contour(
  List<({double x, double y, bool onCurve})> points,
  Point2 Function(({double x, double y, bool onCurve})) place,
) {
  Point2 halfway(Point2 a, Point2 b) =>
      Point2((a.x + b.x) / 2, (a.y + b.y) / 2);
  final placed = [for (final point in points) place(point)];
  final first = points.indexWhere((point) => point.onCurve);
  final count = points.length;
  final Point2 start;
  final int from;
  if (first < 0) {
    start = halfway(placed.last, placed.first);
    from = 0;
  } else {
    start = placed[first];
    from = first + 1;
  }
  final segments = <({Point2? control, Point2 to})>[];
  Point2? control;
  for (var k = 0; k < count; k++) {
    final i = (from + k) % count;
    final point = placed[i];
    if (points[i].onCurve) {
      segments.add((control: control, to: point));
      control = null;
    } else if (control != null) {
      segments.add((control: control, to: halfway(control, point)));
      control = point;
    } else {
      control = point;
    }
  }
  if (first < 0 || control != null) {
    segments.add((control: control, to: start));
  }
  return (start: start, segments: segments);
}

/// A code WinAnsiEncoding leaves unused, which the fonts' encoding gives
/// the minus sign: Helvetica has one, but WinAnsiEncoding doesn't name it.
const minusCode = 0x81;

/// Characters outside Latin-1 that WinAnsiEncoding, or [minusCode], has.
/// The Greek μ, as typed with \mu, is drawn as the micro sign, which looks
/// the same, as in µL.
const winAnsiExtras = {
  '€': 0x80,
  '‚': 0x82,
  'ƒ': 0x83,
  '„': 0x84,
  '…': 0x85,
  '†': 0x86,
  '‡': 0x87,
  'ˆ': 0x88,
  '‰': 0x89,
  'Š': 0x8A,
  '‹': 0x8B,
  'Œ': 0x8C,
  'Ž': 0x8E,
  '‘': 0x91,
  '’': 0x92,
  '“': 0x93,
  '”': 0x94,
  '•': 0x95,
  '–': 0x96,
  '—': 0x97,
  '˜': 0x98,
  '™': 0x99,
  'š': 0x9A,
  '›': 0x9B,
  'œ': 0x9C,
  'ž': 0x9E,
  'Ÿ': 0x9F,
  '−': minusCode,
  'μ': 0xB5,
};

/// Whether WinAnsiEncoding has [rune], as Helvetica draws it.
bool inWinAnsi(int rune) =>
    rune >= 0x20 && rune < 0x7F ||
    rune >= 0xA0 && rune <= 0xFF ||
    winAnsiExtras.containsKey(String.fromCharCode(rune));

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:chemkova_core/chemkova_core.dart' show Point2;

import 'drawing.dart';
import 'export_layout.dart';

/// A one-page PDF of [drawing], with the page cropped to it and sized in
/// points, so it keeps the ACS sizes when placed in a document or printed.
/// Highlights and warnings are left out.
///
/// Labels use Helvetica, bold text Helvetica-Bold, and italic text
/// Helvetica-Oblique or Helvetica-BoldOblique, fonts every PDF reader has
/// built in, so nothing needs embedding. Its letters are as wide as Arial's,
/// which [widthOf] measures, so they sit where the screen draws them.
///
/// The page is transparent unless [whiteBackground]: readers show it white,
/// but documents it's placed in show through.
Uint8List writePdf(
  List<DrawOp> drawing,
  SpanWidth widthOf, {
  bool whiteBackground = false,
}) {
  final layout = ExportLayout(drawing, widthOf);
  // PDF's y axis points up, from the bottom of the page.
  String x(double points) => formatPoints(points - layout.left);
  String y(double points) => formatPoints(layout.bottom - points);

  final content = StringBuffer();
  if (whiteBackground) {
    // Filled white, then back to black for the labels.
    content.writeln(
      '1 g 0 0 ${formatPoints(layout.width)} ${formatPoints(layout.height)} '
      're f 0 g',
    );
  }
  final lines = layout.ops.whereType<LineOp>();
  final circles = layout.ops.whereType<CircleOp>();
  if (lines.isNotEmpty || circles.isNotEmpty) {
    content.writeln('0 G 1 J 1 j'); // Black, with round caps and joins.
    for (final line in lines) {
      content.writeln(
        '${formatPoints(line.width)} w '
        '${x(line.from.x)} ${y(line.from.y)} m '
        '${x(line.to.x)} ${y(line.to.y)} l S',
      );
    }
    for (final circle in circles) {
      content.writeln(
        '${formatPoints(circle.width)} w ${_circle(circle, x, y)}',
      );
    }
  }
  for (final polygon in layout.ops.whereType<PolygonOp>()) {
    final points = polygon.points;
    content.writeln(
      '${x(points.first.x)} ${y(points.first.y)} m '
      '${[for (final p in points.skip(1)) '${x(p.x)} ${y(p.y)} l'].join(' ')} '
      'h f',
    );
  }
  for (final label in layout.ops.whereType<LabelOp>()) {
    final lefts = spanLefts(label, [
      for (final span in label.spans) widthOf(span),
    ]);
    for (final (i, span) in label.spans.indexed) {
      content.writeln(
        'BT /F${1 + (span.bold ? 1 : 0) + (span.italic ? 2 : 0)} '
        '${formatPoints(spanFontSize(span))} Tf '
        '${x(lefts[i])} ${y(spanBaseline(label, span))} Td '
        '(${_pdfString(span.text)}) Tj ET',
      );
    }
  }
  final stream = latin1.encode(content.toString());

  final pdf = BytesBuilder(copy: false);
  final offsets = <int>[];
  void write(String text) => pdf.add(latin1.encode(text));
  void object(String body, [List<int>? streamBytes]) {
    offsets.add(pdf.length);
    write('${offsets.length} 0 obj\n$body\n');
    if (streamBytes != null) {
      write('stream\n');
      pdf.add(streamBytes);
      write('\nendstream\n');
    }
    write('endobj\n');
  }

  // A comment with bytes above 127 tells tools that the file is binary.
  write('%PDF-1.4\n%âãÏÓ\n');
  object('<< /Type /Catalog /Pages 2 0 R >>');
  object('<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
  object(
    '<< /Type /Page /Parent 2 0 R '
    '/MediaBox [0 0 ${formatPoints(layout.width)} '
    '${formatPoints(layout.height)}] '
    '/Resources << /Font << /F1 5 0 R /F2 6 0 R /F3 7 0 R /F4 8 0 R >> >> '
    '/Contents 4 0 R >>',
  );
  object('<< /Length ${stream.length} >>', stream);
  for (final font in [
    'Helvetica',
    'Helvetica-Bold',
    'Helvetica-Oblique',
    'Helvetica-BoldOblique',
  ]) {
    object(
      '<< /Type /Font /Subtype /Type1 /BaseFont /$font '
      '/Encoding << /Type /Encoding /BaseEncoding /WinAnsiEncoding '
      '/Differences [$_minusCode /minus] >> >>',
    );
  }

  final xref = pdf.length;
  // Each entry must be exactly 20 bytes, including its line break.
  write('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  write(
    'trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return pdf.takeBytes();
}

/// PDF has no circles, so this draws four Bézier curves, each a quarter
/// circle, with control points [_kappa] of the radius from the ends.
String _circle(
  CircleOp circle,
  String Function(double) x,
  String Function(double) y,
) {
  final Point2(x: cx, y: cy) = circle.centre;
  final r = circle.radius;
  final k = _kappa * r;
  String point(double px, double py) => '${x(px)} ${y(py)}';
  return [
    '${point(cx + r, cy)} m',
    '${point(cx + r, cy + k)} ${point(cx + k, cy + r)} ${point(cx, cy + r)} c',
    '${point(cx - k, cy + r)} ${point(cx - r, cy + k)} ${point(cx - r, cy)} c',
    '${point(cx - r, cy - k)} ${point(cx - k, cy - r)} ${point(cx, cy - r)} c',
    '${point(cx + k, cy - r)} ${point(cx + r, cy - k)} ${point(cx + r, cy)} c',
    'S',
  ].join(' ');
}

/// 4/3 (√2 − 1), the usual constant for drawing circles with Bézier curves.
const _kappa = 0.5522847498;

/// A code WinAnsiEncoding leaves unused, which the fonts' encoding gives
/// the minus sign: Helvetica has one, but WinAnsiEncoding doesn't name it.
const _minusCode = 0x81;

/// Characters outside Latin-1 that WinAnsiEncoding, or [_minusCode], has.
/// The Greek μ, as typed with \mu, is drawn as the micro sign, which looks
/// the same, as in µL.
const _winAnsiExtras = {'–': 0x96, '—': 0x97, '−': _minusCode, 'μ': 0xB5};

/// A PDF string in WinAnsiEncoding, which matches Latin-1 for letters and
/// digits. Characters it lacks, such as Greek letters in free text, become
/// "?", because the built-in fonts can't draw them.
String _pdfString(String text) {
  final escaped = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    if (char == r'\' || char == '(' || char == ')') {
      escaped.write('\\$char');
    } else if (rune >= 0x20 && rune < 0x7F || rune >= 0xA0 && rune <= 0xFF) {
      escaped.write(char);
    } else if (_winAnsiExtras[char] case final code?) {
      escaped.write('\\${code.toRadixString(8)}');
    } else {
      escaped.write('?');
    }
  }
  return escaped.toString();
}

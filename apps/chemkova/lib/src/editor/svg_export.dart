// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'drawing.dart';
import 'export_layout.dart';

/// An SVG image of [drawing], sized in points like the page, so it keeps the
/// ACS sizes when placed in a document. Highlights and warnings are left out.
/// It's transparent unless [whiteBackground].
String writeSvg(
  List<DrawOp> drawing,
  SpanWidth widthOf, {
  bool whiteBackground = false,
}) {
  final layout = ExportLayout(drawing, widthOf);
  final lines = layout.ops.whereType<LineOp>().toList();
  final circles = layout.ops.whereType<CircleOp>().toList();
  final polygons = layout.ops.whereType<PolygonOp>().toList();
  final labels = [
    for (final label in layout.ops.whereType<LabelOp>())
      (label, spanLefts(label, [for (final s in label.spans) widthOf(s)])),
  ];
  final width = formatPoints(layout.width);
  final height = formatPoints(layout.height);
  final svg = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" '
      'width="${width}pt" height="${height}pt" '
      'viewBox="${formatPoints(layout.left)} ${formatPoints(layout.top)} '
      '$width $height">',
    );
  if (whiteBackground) {
    svg.writeln(
      '<rect x="${formatPoints(layout.left)}" y="${formatPoints(layout.top)}" '
      'width="$width" height="$height" fill="#fff"/>',
    );
  }
  if (lines.isNotEmpty || circles.isNotEmpty) {
    svg.writeln('<g stroke="#000" stroke-linecap="round" fill="none">');
    for (final line in lines) {
      svg.writeln(
        '<line x1="${formatPoints(line.from.x)}" '
        'y1="${formatPoints(line.from.y)}" '
        'x2="${formatPoints(line.to.x)}" y2="${formatPoints(line.to.y)}" '
        'stroke-width="${formatPoints(line.width)}"/>',
      );
    }
    for (final circle in circles) {
      svg.writeln(
        '<circle cx="${formatPoints(circle.centre.x)}" '
        'cy="${formatPoints(circle.centre.y)}" '
        'r="${formatPoints(circle.radius)}" '
        'stroke-width="${formatPoints(circle.width)}"/>',
      );
    }
    svg.writeln('</g>');
  }
  if (polygons.isNotEmpty) {
    svg.writeln('<g fill="#000">');
    for (final polygon in polygons) {
      final points = [
        for (final p in polygon.points)
          '${formatPoints(p.x)},${formatPoints(p.y)}',
      ];
      svg.writeln('<polygon points="${points.join(' ')}"/>');
    }
    svg.writeln('</g>');
  }
  if (labels.isNotEmpty) {
    // Liberation Sans on Linux and Arimo on ChromeOS have Arial's widths, so
    // labels stay where they were measured.
    svg.writeln(
      '<g font-family="Arial, \'Liberation Sans\', Arimo, Helvetica, '
      'sans-serif" fill="#000">',
    );
    for (final (label, lefts) in labels) {
      // No whitespace between the spans, which SVG would draw as a space.
      svg.write('<text>');
      for (final (i, span) in label.spans.indexed) {
        svg.write(
          '<tspan x="${formatPoints(lefts[i])}" '
          'y="${formatPoints(spanBaseline(label, span))}" '
          'font-size="${formatPoints(spanFontSize(span))}"'
          '${span.bold ? ' font-weight="bold"' : ''}'
          '${span.italic ? ' font-style="italic"' : ''}>'
          '${_escape(span.text)}</tspan>',
        );
      }
      svg.writeln('</text>');
    }
    svg.writeln('</g>');
  }
  svg.writeln('</svg>');
  return svg.toString();
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

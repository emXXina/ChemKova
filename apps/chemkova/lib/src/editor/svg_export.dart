// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart' show Point2;

import 'drawing.dart';
import 'export_fonts.dart';
import 'export_layout.dart';
import 'view.dart';

/// An SVG image of [drawing], sized in points like the page, so it keeps the
/// ACS sizes when placed in a document. Highlights and warnings are left out.
/// It's transparent unless [whiteBackground]. Cut at [cutAt], a frame's
/// cutting edge, it's that box, clipped, so viewers that draw outside the
/// view box, as Inkscape does, show nothing of the rest.
///
/// Labels are text in Arial, so they can be edited. Characters Arial lacks,
/// such as ⇌, are drawn as the outlines of the glyphs the screen falls back
/// on in [fonts] (see [fontRuns]), so they look the same wherever the image
/// is opened, as the computer showing it may have no font for them.
String writeSvg(
  List<DrawOp> drawing,
  SpanWidth widthOf, {
  bool whiteBackground = false,
  ExportFonts fonts = ExportFonts.none,
  PageBox? cutAt,
}) {
  final layout = ExportLayout(drawing, widthOf, cutAt: cutAt);
  final lines = layout.ops.whereType<LineOp>().toList();
  final circles = layout.ops.whereType<CircleOp>().toList();
  final polygons = layout.ops.whereType<PolygonOp>().toList();
  final labels = [
    for (final label in layout.ops.whereType<LabelOp>())
      (label, spanLefts(label, [for (final s in label.spans) widthOf(s)], widthOf: widthOf)),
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
  if (layout.cut != null) {
    svg
      ..writeln(
        '<clipPath id="cut"><rect x="${formatPoints(layout.left)}" '
        'y="${formatPoints(layout.top)}" width="$width" height="$height"/>'
        '</clipPath>',
      )
      ..writeln('<g clip-path="url(#cut)">');
  }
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
    final glyphs = StringBuffer();
    for (final (label, lefts) in labels) {
      // No whitespace between the spans, which SVG would draw as a space.
      // Kept as typed, or two spaces in a text would be drawn as one and
      // the rest of its run end up left of where it was measured.
      svg.write('<text xml:space="preserve">');
      for (final (i, span) in label.spans.indexed) {
        final size = spanFontSize(span);
        final baseline = spanBaseline(label, span);
        for (final run in fontRuns(
          span,
          lefts[i],
          widthOf,
          fonts,
        )) {
          if (run.fallback case final fallback?) {
            glyphs.writeln(
              _glyphPath(fallback, run.text.runes.single, size, run, baseline),
            );
            continue;
          }
          svg.write(
            '<tspan x="${formatPoints(run.left)}" '
            'y="${formatPoints(baseline)}" '
            'font-size="${formatPoints(size)}"'
            '${span.bold ? ' font-weight="bold"' : ''}'
            '${span.italic ? ' font-style="italic"' : ''}>'
            '${_escape(run.text)}</tspan>',
          );
        }
      }
      svg.writeln('</text>');
    }
    svg.writeln('</g>');
    if (glyphs.isNotEmpty) {
      svg
        ..writeln('<g fill="#000">')
        ..write(glyphs)
        ..writeln('</g>');
    }
  }
  if (layout.cut != null) svg.writeln('</g>');
  svg.writeln('</svg>');
  return svg.toString();
}

/// A glyph from a fallback font as a path, thickened by a stroke where the
/// screen makes up its bold.
String _glyphPath(
  FallbackFont fallback,
  int rune,
  double size,
  FontRun run,
  double baseline,
) {
  String point(Point2 p) => '${formatPoints(p.x)} ${formatPoints(p.y)}';
  final path = [
    for (final contour in glyphOutline(
      fallback,
      rune,
      size,
      run.left,
      baseline,
    )) ...[
      'M${point(contour.start)}',
      for (final segment in contour.segments)
        segment.control == null
            ? 'L${point(segment.to)}'
            : 'Q${point(segment.control!)} ${point(segment.to)}',
      'Z',
    ],
  ].join();
  final stroke = fallback.fakeBold
      ? ' stroke="#000" stroke-width="${formatPoints(fakeBoldWidth(size))}"'
      : '';
  return '<path d="$path"$stroke/>';
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

import 'dart:math' as math;

import 'acs_style.dart';
import 'drawing.dart';

/// Room around the drawing, so viewers that clip to the image don't cut off
/// round line caps or the edges of letters.
const _margin = 2.0;

/// An SVG image of [ops], sized in points like the page, so it keeps the ACS
/// sizes when placed in a document. Highlights and warnings are left out.
///
/// [widthOf] measures a label span in points. Only the UI knows the font, so
/// it passes the widths the screen uses, and labels sit where they're drawn.
String writeSvg(List<DrawOp> ops, double Function(LabelSpan span) widthOf) {
  final lines = <LineOp>[];
  final labels = <(LabelOp, List<double>)>[];
  for (final op in ops) {
    switch (op) {
      case LineOp():
        lines.add(op);
      case LabelOp():
        labels.add((op, spanLefts(op, [for (final s in op.spans) widthOf(s)])));
      case ValenceWarningOp() ||
          AtomHighlightOp() ||
          BondHighlightOp() ||
          HoverLabelOp():
        break;
    }
  }

  var left = double.infinity;
  var top = double.infinity;
  var right = double.negativeInfinity;
  var bottom = double.negativeInfinity;
  void include(double x1, double y1, double x2, double y2) {
    left = math.min(left, x1);
    top = math.min(top, y1);
    right = math.max(right, x2);
    bottom = math.max(bottom, y2);
  }

  for (final line in lines) {
    final half = line.width / 2;
    include(
      math.min(line.from.x, line.to.x) - half,
      math.min(line.from.y, line.to.y) - half,
      math.max(line.from.x, line.to.x) + half,
      math.max(line.from.y, line.to.y) + half,
    );
  }
  for (final (label, lefts) in labels) {
    final drop = label.spans.any((span) => span.subscript)
        ? AcsStyle.fontSize * LabelLayout.subscriptDrop
        : 0.0;
    include(
      lefts.first,
      label.anchor.y - AcsStyle.fontSize / 2,
      lefts.last + widthOf(label.spans.last),
      label.anchor.y + AcsStyle.fontSize / 2 + drop,
    );
  }
  if (left > right) left = top = right = bottom = 0;
  left -= _margin;
  top -= _margin;
  right += _margin;
  bottom += _margin;

  final width = _number(right - left);
  final height = _number(bottom - top);
  final svg = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" '
      'width="${width}pt" height="${height}pt" '
      'viewBox="${_number(left)} ${_number(top)} $width $height">',
    );
  if (lines.isNotEmpty) {
    svg.writeln('<g stroke="#000" stroke-linecap="round" fill="none">');
    for (final line in lines) {
      svg.writeln(
        '<line x1="${_number(line.from.x)}" y1="${_number(line.from.y)}" '
        'x2="${_number(line.to.x)}" y2="${_number(line.to.y)}" '
        'stroke-width="${_number(line.width)}"/>',
      );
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
          '<tspan x="${_number(lefts[i])}" '
          'y="${_number(spanBaseline(label, span))}" '
          'font-size="${_number(spanFontSize(span))}">'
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

/// Rounded to a hundredth of a point, far below what anyone can see, to keep
/// files short and repeatable.
String _number(double value) {
  final text = value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0+$'), '');
  return text == '-0' ? '0' : text;
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

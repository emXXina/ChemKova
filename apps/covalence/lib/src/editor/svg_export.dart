import 'drawing.dart';
import 'export_layout.dart';

/// An SVG image of [drawing], sized in points like the page, so it keeps the
/// ACS sizes when placed in a document. Highlights and warnings are left out.
String writeSvg(List<DrawOp> drawing, SpanWidth widthOf) {
  final layout = ExportLayout(drawing, widthOf);
  final lines = layout.ops.whereType<LineOp>().toList();
  final labels = [
    for (final label in layout.ops.whereType<LabelOp>())
      (label, spanLefts(label, [for (final s in label.spans) widthOf(s)])),
  ];
  final width = _number(layout.width);
  final height = _number(layout.height);
  final svg = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" '
      'width="${width}pt" height="${height}pt" '
      'viewBox="${_number(layout.left)} ${_number(layout.top)} '
      '$width $height">',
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
  final text = value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return text == '-0' ? '0' : text;
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

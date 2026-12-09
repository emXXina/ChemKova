// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// Draws the macOS app icon set from design/icon/chemkova.svg into
// macos/Runner/Assets.xcassets/AppIcon.appiconset, so no drawing program is
// needed when the logo changes:
//
//   dart tool/macos_icons.dart        (in apps/chemkova)
//
// The rounded square takes 824 of 1024 pixels, as Apple's icon grid asks, so
// ChemKova's icon isn't larger than the Dock's others, while the Windows and
// Linux icons fill their canvas. The SVG is read as it is, not as any SVG: a
// rounded rect, a path of absolute lines and curves with round ends and
// joins, and a circle, painted in that order with the edges anti-aliased by
// their distance from the pixel's centre.

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const sizes = [16, 32, 64, 128, 256, 512, 1024];
const iconShare = 824 / 1024;

void main() {
  final app = File.fromUri(Platform.script).parent.parent;
  final svg = File('${app.parent.parent.path}/design/icon/chemkova.svg');
  final out = Directory(
    '${app.path}/macos/Runner/Assets.xcassets/AppIcon.appiconset',
  );
  final shapes = parseSvg(svg.readAsStringSync());
  out.createSync(recursive: true);
  for (final size in sizes) {
    File('${out.path}/app_icon_$size.png').writeAsBytesSync(
      encodePng(size, render(shapes, size)),
    );
  }
}

final class Rgb {
  const Rgb(this.r, this.g, this.b);

  final double r, g, b;

  static Rgb? parse(String? text) {
    if (text == null || text == 'none') return null;
    final value = int.parse(text.substring(1), radix: 16);
    return Rgb(
      ((value >> 16) & 0xFF) / 255,
      ((value >> 8) & 0xFF) / 255,
      (value & 0xFF) / 255,
    );
  }
}

abstract class Shape {
  Shape(Map<String, String> attributes)
    : fill = Rgb.parse(attributes['fill']),
      stroke = Rgb.parse(attributes['stroke']),
      strokeWidth = double.parse(attributes['stroke-width'] ?? '1');

  final Rgb? fill;
  final Rgb? stroke;
  final double strokeWidth;

  /// Signed distance from (x, y) to the outline, negative inside.
  double distance(double x, double y);
}

final class RoundedRect extends Shape {
  RoundedRect(super.attributes)
    : x = double.parse(attributes['x'] ?? '0'),
      y = double.parse(attributes['y'] ?? '0'),
      width = double.parse(attributes['width']!),
      height = double.parse(attributes['height']!),
      radius = double.parse(attributes['rx'] ?? '0');

  final double x, y, width, height, radius;

  @override
  double distance(double px, double py) {
    final qx = (px - x - width / 2).abs() - (width / 2 - radius);
    final qy = (py - y - height / 2).abs() - (height / 2 - radius);
    final outside = sqrt(max(qx, 0) * max(qx, 0) + max(qy, 0) * max(qy, 0));
    return outside + min(max(qx, qy), 0) - radius;
  }
}

final class Circle extends Shape {
  Circle(super.attributes)
    : cx = double.parse(attributes['cx']!),
      cy = double.parse(attributes['cy']!),
      r = double.parse(attributes['r']!);

  final double cx, cy, r;

  @override
  double distance(double px, double py) =>
      sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy)) - r;
}

/// An open path, flattened to straight pieces; the distance to them is never
/// negative, and a round stroke of it is everything within half the width.
final class Polyline extends Shape {
  Polyline(super.attributes) : points = _flatten(attributes['d']!);

  final List<Point<double>> points;

  static List<Point<double>> _flatten(String d) {
    final tokens = RegExp(
      r'[A-Za-z]|-?\d*\.?\d+(?:e-?\d+)?',
    ).allMatches(d).map((m) => m[0]!).toList();
    final points = <Point<double>>[];
    var i = 0;
    double number() => double.parse(tokens[i++]);
    while (i < tokens.length) {
      final command = tokens[i++];
      switch (command) {
        case 'M' || 'L':
          points.add(Point(number(), number()));
        case 'C':
          final p0 = points.last;
          final p1 = Point(number(), number());
          final p2 = Point(number(), number());
          final p3 = Point(number(), number());
          const pieces = 64;
          for (var k = 1; k <= pieces; k++) {
            final t = k / pieces;
            final u = 1 - t;
            points.add(
              p0 * (u * u * u) +
                  p1 * (3 * u * u * t) +
                  p2 * (3 * u * t * t) +
                  p3 * (t * t * t),
            );
          }
        default:
          throw FormatException('Path command $command is not supported');
      }
    }
    return points;
  }

  @override
  double distance(double px, double py) {
    var best = double.infinity;
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      final dx = b.x - a.x;
      final dy = b.y - a.y;
      final length2 = dx * dx + dy * dy;
      var t = length2 == 0
          ? 0.0
          : ((px - a.x) * dx + (py - a.y) * dy) / length2;
      t = t.clamp(0.0, 1.0);
      final ex = a.x + t * dx - px;
      final ey = a.y + t * dy - py;
      best = min(best, ex * ex + ey * ey);
    }
    return sqrt(best);
  }
}

List<Shape> parseSvg(String text) {
  final shapes = <Shape>[];
  for (final element in RegExp(r'<(rect|path|circle)\b([^>]*)/?>').allMatches(
    text,
  )) {
    final attributes = {
      for (final m in RegExp(r'([\w-]+)="([^"]*)"').allMatches(element[2]!))
        m[1]!: m[2]!,
    };
    shapes.add(switch (element[1]) {
      'rect' => RoundedRect(attributes),
      'path' => Polyline(attributes),
      _ => Circle(attributes),
    });
  }
  return shapes;
}

/// Straight (not premultiplied) RGBA, 8 bits each, row by row.
Uint8List render(List<Shape> shapes, int size) {
  final square = shapes.whereType<RoundedRect>().first;
  final scale = size * iconShare / square.width;
  final offsetX = size * (1 - iconShare) / 2 - square.x * scale;
  final offsetY = size * (1 - iconShare) / 2 - square.y * scale;
  final canvas = Float64List(size * size * 4);

  void paint(int index, Rgb color, double coverage) {
    if (coverage <= 0) return;
    final i = index * 4;
    final dstA = canvas[i + 3];
    final outA = coverage + dstA * (1 - coverage);
    final keep = dstA * (1 - coverage) / outA;
    final add = coverage / outA;
    canvas[i] = color.r * add + canvas[i] * keep;
    canvas[i + 1] = color.g * add + canvas[i + 1] * keep;
    canvas[i + 2] = color.b * add + canvas[i + 2] * keep;
    canvas[i + 3] = outA;
  }

  for (final shape in shapes) {
    final halfStroke = shape.strokeWidth * scale / 2;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final d =
            shape.distance(
              (x + 0.5 - offsetX) / scale,
              (y + 0.5 - offsetY) / scale,
            ) *
            scale;
        if (shape.fill case final fill?) {
          paint(y * size + x, fill, (0.5 - d).clamp(0.0, 1.0));
        }
        if (shape.stroke case final stroke?) {
          paint(
            y * size + x,
            stroke,
            (0.5 - (d.abs() - halfStroke)).clamp(0.0, 1.0),
          );
        }
      }
    }
  }
  return Uint8List.fromList([
    for (final value in canvas) (value * 255).round().clamp(0, 255),
  ]);
}

Uint8List encodePng(int size, Uint8List rgba) {
  final rows = BytesBuilder(copy: false);
  for (var y = 0; y < size; y++) {
    rows.addByte(0);
    rows.add(Uint8List.sublistView(rgba, y * size * 4, (y + 1) * size * 4));
  }
  final header = ByteData(13)
    ..setUint32(0, size)
    ..setUint32(4, size)
    ..setUint8(8, 8)
    ..setUint8(9, 6);
  final png = BytesBuilder()
    ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  for (final (type, data) in [
    ('IHDR', header.buffer.asUint8List()),
    ('IDAT', Uint8List.fromList(ZLibCodec(level: 9).encode(rows.toBytes()))),
    ('IEND', Uint8List(0)),
  ]) {
    final typed = Uint8List.fromList([...type.codeUnits, ...data]);
    png
      ..add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List())
      ..add(typed)
      ..add((ByteData(4)..setUint32(0, _crc32(typed))).buffer.asUint8List());
  }
  return png.toBytes();
}

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(Uint8List bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

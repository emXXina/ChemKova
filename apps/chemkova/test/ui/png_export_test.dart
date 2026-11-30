// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/ui/png_export.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  testWidgets('writes a 300 dpi JPEG on white', (tester) async {
    // Two lines an inch apart, with nothing between them.
    final drawing = [
      const LineOp(Point2(0, 0), Point2(72, 0)),
      const LineOp(Point2(0, 72), Point2(72, 72)),
    ];

    final jpeg = (await tester.runAsync(() => writeJpg(drawing)))!;

    final decoded = img.decodeJpg(jpeg)!;
    // An inch is 300 pixels, and the box adds a little around it.
    expect(decoded.width, greaterThanOrEqualTo(300));
    expect(decoded.height, greaterThanOrEqualTo(300));
    final middle = decoded.getPixel(decoded.width ~/ 2, decoded.height ~/ 2);
    expect(middle.r, greaterThan(250));
    expect(middle.g, greaterThan(250));
    expect(middle.b, greaterThan(250));
    final density = ByteData.sublistView(jpeg, 13, 18);
    expect(density.getUint8(0), 1);
    expect(density.getUint16(1), 300);
  });
}

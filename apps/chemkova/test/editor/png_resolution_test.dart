// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:chemkova/src/editor/png_resolution.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('adds a pHYs chunk after the header', () {
    final signature = [137, 80, 78, 71, 13, 10, 26, 10];
    final header = [0, 0, 0, 13, ...'IHDR'.codeUnits, ...List.filled(17, 7)];
    final end = [0, 0, 0, 0, ...'IEND'.codeUnits, 0xAE, 0x42, 0x60, 0x82];
    final png = Uint8List.fromList([...signature, ...header, ...end]);

    final result = withResolution(png, 300);

    final chunk = ByteData.sublistView(result, 33, 33 + 21);
    expect(chunk.getUint32(0), 9);
    expect(String.fromCharCodes(result.sublist(37, 41)), 'pHYs');
    // 300 dpi is 11811 dots per metre, in both directions.
    expect(chunk.getUint32(8), 11811);
    expect(chunk.getUint32(12), 11811);
    expect(chunk.getUint8(16), 1);
    // Worked out separately with Python's zlib.crc32.
    expect(chunk.getUint32(17), 0x78a53f76);
    expect(result.sublist(0, 33), png.sublist(0, 33));
    expect(result.sublist(54), end);
  });
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:chemkova/src/editor/dib_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('writes a 24-bit bitmap from the bottom up, laid onto white', () {
    // Two rows of two pixels: opaque red and transparent above, opaque
    // black and half-transparent blue below.
    final rgba = Uint8List.fromList([
      255, 0, 0, 255, 0, 0, 0, 0, //
      0, 0, 0, 255, 0, 0, 255, 128,
    ]);

    final dib = writeDib(rgba, 2, 2, dotsPerInch: 300);

    final header = ByteData.sublistView(dib, 0, 40);
    expect(header.getUint32(0, Endian.little), 40);
    expect(header.getInt32(4, Endian.little), 2);
    expect(header.getInt32(8, Endian.little), 2);
    expect(header.getUint16(12, Endian.little), 1);
    expect(header.getUint16(14, Endian.little), 24);
    expect(header.getUint32(16, Endian.little), 0);
    expect(header.getInt32(24, Endian.little), 11811);
    // Each row is 6 bytes of pixels padded to 8.
    expect(dib.length, 40 + 2 * 8);
    expect(dib.sublist(40), [
      0, 0, 0, 255, 127, 127, 0, 0, // the bottom row first, in BGR
      0, 0, 255, 255, 255, 255, 0, 0,
    ]);
  });
}

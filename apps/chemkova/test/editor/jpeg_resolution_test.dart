// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:chemkova/src/editor/jpeg_resolution.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const start = [0xFF, 0xD8];
  const rest = [0xFF, 0xDB, 0, 4, 1, 2, 0xFF, 0xD9];

  void expectDensity(Uint8List jpeg, int at) {
    final data = ByteData.sublistView(jpeg);
    expect(data.getUint8(at), 1, reason: 'the unit is the inch');
    expect(data.getUint16(at + 1), 300);
    expect(data.getUint16(at + 3), 300);
  }

  test('sets the density in an existing JFIF header', () {
    final header = [
      0xFF, 0xE0, 0, 16, ...'JFIF\u0000'.codeUnits, 1, 1, //
      0, 0, 1, 0, 1, 0, 0,
    ];
    final jpeg = Uint8List.fromList([...start, ...header, ...rest]);

    final result = withJpegResolution(jpeg, 300);

    expect(result, hasLength(jpeg.length));
    expectDensity(result, 13);
    expect(result.sublist(0, 13), jpeg.sublist(0, 13));
    expect(result.sublist(18), jpeg.sublist(18));
  });

  test('adds a JFIF header to a JPEG without one', () {
    final jpeg = Uint8List.fromList([...start, ...rest]);

    final result = withJpegResolution(jpeg, 300);

    expect(result.sublist(0, 2), start);
    expect(result.sublist(2, 4), [0xFF, 0xE0]);
    expect(ByteData.sublistView(result).getUint16(4), 16);
    expect(String.fromCharCodes(result.sublist(6, 11)), 'JFIF\u0000');
    expectDensity(result, 13);
    expect(result.sublist(20), rest);
  });
}

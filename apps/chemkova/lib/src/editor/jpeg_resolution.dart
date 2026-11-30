// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

/// [jpeg] with its JFIF header saying it has [dotsPerInch], so programs such
/// as Word place it at its real size, as `withResolution` does for PNGs.
/// Encoders often write a density of 1:1 without a unit, which readers take
/// as 96 or 72 dpi. A JPEG without a JFIF header gets one after its start.
Uint8List withJpegResolution(Uint8List jpeg, double dotsPerInch) {
  final dots = dotsPerInch.round();
  if (_hasJfifHeader(jpeg)) {
    final result = Uint8List.fromList(jpeg);
    // After the start marker, the APP0 marker, its length and "JFIF\0",
    // then the version.
    ByteData.sublistView(result)
      ..setUint8(13, 1) // The unit is the inch.
      ..setUint16(14, dots)
      ..setUint16(16, dots);
    return result;
  }
  final header = ByteData(18)
    ..setUint16(0, 0xFFE0)
    ..setUint16(2, 16)
    // Version 1.1, and the unit is the inch.
    ..setUint8(9, 1)
    ..setUint8(10, 1)
    ..setUint8(11, 1)
    ..setUint16(12, dots)
    ..setUint16(14, dots);
  final bytes = header.buffer.asUint8List()
    ..setAll(4, 'JFIF\u0000'.codeUnits);
  return Uint8List.fromList([
    ...jpeg.sublist(0, 2),
    ...bytes,
    ...jpeg.sublist(2),
  ]);
}

bool _hasJfifHeader(Uint8List jpeg) =>
    jpeg.length >= 20 &&
    jpeg[2] == 0xFF &&
    jpeg[3] == 0xE0 &&
    String.fromCharCodes(jpeg.sublist(6, 11)) == 'JFIF\u0000';

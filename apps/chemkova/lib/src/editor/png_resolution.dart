// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

/// [png] with a pHYs chunk saying it has [dotsPerInch], so programs such as
/// Word place it at its real size. Flutter's encoder writes none, and readers
/// then assume 96 dpi, which makes a 300 dpi image three times too big.
Uint8List withResolution(Uint8List png, double dotsPerInch) {
  // The 8-byte signature, then the IHDR chunk, which must come first: its
  // length, type, 13 bytes of data and CRC.
  const afterHeader = 8 + 4 + 4 + 13 + 4;
  final dotsPerMetre = (dotsPerInch / 0.0254).round();
  final chunk = ByteData(4 + 4 + 9 + 4)
    ..setUint32(0, 9)
    ..setUint32(8, dotsPerMetre)
    ..setUint32(12, dotsPerMetre)
    ..setUint8(16, 1); // The unit is the metre.
  final bytes = chunk.buffer.asUint8List();
  bytes.setAll(4, 'pHYs'.codeUnits);
  chunk.setUint32(17, _crc32(bytes.sublist(4, 17)));
  return Uint8List.fromList([
    ...png.sublist(0, afterHeader),
    ...bytes,
    ...png.sublist(afterHeader),
  ]);
}

final _crcTable = [
  for (var n = 0; n < 256; n++)
    () {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = c & 1 != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
      }
      return c;
    }(),
];

/// The CRC-32 that PNG chunks end with, over their type and data.
int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final byte in bytes) {
    c = _crcTable[(c ^ byte) & 0xFF] ^ (c >>> 8);
  }
  return c ^ 0xFFFFFFFF;
}

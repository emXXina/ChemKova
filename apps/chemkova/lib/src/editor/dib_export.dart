// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

/// A device-independent bitmap, the clipboard's CF_DIB format, of an image
/// given as [rgba]: [width] × [height] pixels, rows from the top, four bytes
/// each with straight (not premultiplied) alpha.
///
/// Many programs, Discord and other Chromium-based apps among them, paste
/// images only from CF_DIB and ignore both EMF and PNG on the clipboard. Most
/// of them drop a bitmap's alpha too, which turns a transparent background
/// black and hides black bonds on it, so the image is laid onto white and
/// written as 24-bit colour without alpha.
Uint8List writeDib(
  Uint8List rgba,
  int width,
  int height, {
  required double dotsPerInch,
}) {
  const headerSize = 40;
  // Rows are padded to whole 4-byte words.
  final rowSize = (width * 3 + 3) & ~3;
  final bytes = Uint8List(headerSize + rowSize * height);
  final dotsPerMetre = (dotsPerInch / 0.0254).round();
  ByteData.sublistView(bytes)
    ..setUint32(0, headerSize, Endian.little)
    ..setInt32(4, width, Endian.little)
    // A positive height means the rows go from the bottom up.
    ..setInt32(8, height, Endian.little)
    ..setUint16(12, 1, Endian.little)
    ..setUint16(14, 24, Endian.little)
    // BI_RGB, uncompressed, so the image size may stay 0.
    ..setUint32(16, 0, Endian.little)
    ..setUint32(20, rowSize * height, Endian.little)
    ..setInt32(24, dotsPerMetre, Endian.little)
    ..setInt32(28, dotsPerMetre, Endian.little);
  for (var y = 0; y < height; y++) {
    final row = headerSize + (height - 1 - y) * rowSize;
    for (var x = 0; x < width; x++) {
      final source = (y * width + x) * 4;
      final alpha = rgba[source + 3];
      int onWhite(int channel) =>
          (channel * alpha + 255 * (255 - alpha) + 127) ~/ 255;
      final target = row + x * 3;
      bytes[target] = onWhite(rgba[source + 2]);
      bytes[target + 1] = onWhite(rgba[source + 1]);
      bytes[target + 2] = onWhite(rgba[source]);
    }
  }
  return bytes;
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import '../editor/dib_export.dart';
import '../editor/drawing.dart';
import '../editor/export_layout.dart';
import '../editor/jpeg_resolution.dart';
import '../editor/png_resolution.dart';
import '../editor/view.dart';
import 'drawing_painter.dart';

/// Sharp enough for print, and still small enough to share. JPEGs have it
/// too.
const pngDotsPerInch = 300.0;

/// A PNG of [drawing] at [pngDotsPerInch], cropped like the other exports,
/// or cut at [cutAt], a frame's cutting edge, on a transparent background
/// unless [whiteBackground]. It's painted by the screen's painter, so it
/// looks like the screen. Highlights and warnings are left out.
Future<Uint8List> writePng(
  List<DrawOp> drawing, {
  bool whiteBackground = false,
  PageBox? cutAt,
}) async {
  final image = await _paint(drawing, whiteBackground, cutAt);
  try {
    return await _png(image);
  } finally {
    image.dispose();
  }
}

/// High, as the drawing is sharp black lines on white, around which lower
/// qualities leave visible smudges.
const _jpegQuality = 95;

/// The image [writePng] makes, as a JPEG, always on white, as JPEG has no
/// transparency. Flutter can't encode JPEG, so the `image` package does.
Future<Uint8List> writeJpg(List<DrawOp> drawing, {PageBox? cutAt}) async {
  final image = await _paint(drawing, true, cutAt);
  try {
    final rgba = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    final jpeg = img.encodeJpg(
      img.Image.fromBytes(
        width: image.width,
        height: image.height,
        bytes: rgba!.buffer,
        numChannels: 4,
      ),
      quality: _jpegQuality,
    );
    return withJpegResolution(jpeg, pngDotsPerInch);
  } finally {
    image.dispose();
  }
}

/// The image [writePng] makes, as a PNG and as a bitmap for the clipboard
/// (see [writeDib]), painted once for both.
Future<({Uint8List png, Uint8List dib})> writePngAndDib(
  List<DrawOp> drawing, {
  bool whiteBackground = false,
  PageBox? cutAt,
}) async {
  final image = await _paint(drawing, whiteBackground, cutAt);
  try {
    final rgba = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    return (
      png: await _png(image),
      dib: writeDib(
        rgba!.buffer.asUint8List(),
        image.width,
        image.height,
        dotsPerInch: pngDotsPerInch,
      ),
    );
  } finally {
    image.dispose();
  }
}

Future<ui.Image> _paint(
  List<DrawOp> drawing,
  bool whiteBackground,
  PageBox? cutAt,
) async {
  final layout = ExportLayout(drawing, DrawingPainter.spanWidth, cutAt: cutAt);
  const pixelsPerPoint = pngDotsPerInch / 72;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..scale(pixelsPerPoint)
    ..translate(-layout.left, -layout.top);
  if (whiteBackground) {
    canvas.drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
  }
  // Scaled already, so the painter's own scale stays at 1.
  DrawingPainter(layout.ops, 1).paint(canvas, ui.Size.zero);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      (layout.width * pixelsPerPoint).ceil(),
      (layout.height * pixelsPerPoint).ceil(),
    );
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _png(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return withResolution(data!.buffer.asUint8List(), pngDotsPerInch);
}

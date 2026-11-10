import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../editor/drawing.dart';
import '../editor/emf_export.dart';
import '../editor/export_layout.dart';
import '../editor/png_resolution.dart';
import 'drawing_painter.dart';

/// Handled by the Windows runner (`windows/runner/clipboard_image.cpp`),
/// because Flutter's clipboard only takes text.
const clipboardChannel = MethodChannel('covalence/clipboard');

/// Sharp enough for print, and still small on the clipboard.
const _pngDotsPerInch = 300.0;

/// Puts [drawing] on the clipboard as an EMF, which Word and PowerPoint
/// paste as a vector image, and as a PNG for programs that only take
/// pictures. Throws a [PlatformException] if the clipboard refuses it, and a
/// [MissingPluginException] on platforms without the channel yet.
Future<void> copyDrawingAsImage(List<DrawOp> drawing) async {
  final layout = ExportLayout(drawing, DrawingPainter.spanWidth);
  await clipboardChannel.invokeMethod<void>('copyImage', {
    'emf': writeEmf(drawing, DrawingPainter.spanWidth),
    'png': await _renderPng(layout),
  });
}

/// Painted by the screen's painter, so it looks like the screen, on a
/// transparent background.
Future<Uint8List> _renderPng(ExportLayout layout) async {
  const pixelsPerPoint = _pngDotsPerInch / 72;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..scale(pixelsPerPoint)
    ..translate(-layout.left, -layout.top);
  // Scaled already, so the painter's own scale stays at 1.
  DrawingPainter(layout.ops, 1).paint(canvas, ui.Size.zero);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (layout.width * pixelsPerPoint).ceil(),
    (layout.height * pixelsPerPoint).ceil(),
  );
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return withResolution(data!.buffer.asUint8List(), _pngDotsPerInch);
  } finally {
    image.dispose();
  }
}

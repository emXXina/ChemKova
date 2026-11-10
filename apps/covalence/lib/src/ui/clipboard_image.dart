import 'package:flutter/services.dart';

import '../editor/drawing.dart';
import '../editor/emf_export.dart';
import 'drawing_painter.dart';
import 'png_export.dart';

/// Handled by the Windows runner (`windows/runner/clipboard_image.cpp`),
/// because Flutter's clipboard only takes text.
const clipboardChannel = MethodChannel('covalence/clipboard');

/// Puts [drawing] on the clipboard as an EMF, which Word and PowerPoint
/// paste as a vector image, and as a PNG for programs that only take
/// pictures. Both are transparent unless [whiteBackground]. Throws a
/// [PlatformException] if the clipboard refuses it, and a
/// [MissingPluginException] on platforms without the channel yet.
Future<void> copyDrawingAsImage(
  List<DrawOp> drawing, {
  bool whiteBackground = false,
}) async {
  await clipboardChannel.invokeMethod<void>('copyImage', {
    'emf': writeEmf(
      drawing,
      DrawingPainter.spanWidth,
      whiteBackground: whiteBackground,
    ),
    'png': await writePng(drawing, whiteBackground: whiteBackground),
  });
}

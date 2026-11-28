import 'package:covalence_core/covalence_core.dart';
import 'package:flutter/services.dart';

import '../editor/drawing.dart';
import '../editor/emf_export.dart';
import '../editor/renderer.dart';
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
  String? covalenceFile,
}) async {
  await clipboardChannel.invokeMethod<void>('copyImage', {
    'emf': writeEmf(
      drawing,
      DrawingPainter.spanWidth,
      whiteBackground: whiteBackground,
    ),
    'png': await writePng(drawing, whiteBackground: whiteBackground),
    'drawing': ?covalenceFile,
  });
}

/// Copies [part] as a picture, as [copyDrawingAsImage] does, and as a
/// `.covalence` file in a format only Covalence reads, so pasting it into
/// Covalence gives the structure back, and into Word a picture. Where the
/// runner can't put images on the clipboard yet, the file goes on as text,
/// so copying still works between Covalence windows. Throws a
/// [PlatformException] if the clipboard refuses it.
Future<void> copyPart(
  Document part, {
  bool circledCharges = false,
  bool whiteBackground = false,
}) async {
  final file = writeCovalenceFile(part);
  try {
    await copyDrawingAsImage(
      renderDocument(
        part,
        circledCharges: circledCharges,
        widthOf: DrawingPainter.spanWidth,
      ),
      whiteBackground: whiteBackground,
      covalenceFile: file,
    );
  } on MissingPluginException {
    await Clipboard.setData(ClipboardData(text: file));
  }
}

/// What a Covalence window last copied, or null if the clipboard holds
/// something else.
Future<Document?> readCopiedPart() async {
  String? text;
  try {
    text = await clipboardChannel.invokeMethod<String>('readDrawing');
  } on MissingPluginException {
    text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  }
  if (text == null) return null;
  try {
    return readCovalenceFile(text);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

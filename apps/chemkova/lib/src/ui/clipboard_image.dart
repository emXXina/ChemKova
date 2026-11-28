// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter/services.dart';

import '../editor/dib_export.dart';
import '../editor/drawing.dart';
import '../editor/emf_export.dart';
import '../editor/renderer.dart';
import 'drawing_painter.dart';
import 'png_export.dart';

/// Handled by the Windows runner (`windows/runner/clipboard_image.cpp`),
/// because Flutter's clipboard only takes text.
const clipboardChannel = MethodChannel('chemkova/clipboard');

/// Puts [drawing] on the clipboard as an EMF, which Word and PowerPoint
/// paste as a vector image, as a PNG for programs that only take
/// pictures, and as a bitmap (CF_DIB) for programs such as Discord that take
/// nothing else. The EMF and PNG are transparent unless [whiteBackground];
/// the bitmap is always on white, as [writeDib] explains. Throws a
/// [PlatformException] if the clipboard refuses it, and a
/// [MissingPluginException] on platforms without the channel yet.
Future<void> copyDrawingAsImage(
  List<DrawOp> drawing, {
  bool whiteBackground = false,
  String? chemKovaFile,
}) async {
  final bitmaps = await writePngAndDib(
    drawing,
    whiteBackground: whiteBackground,
  );
  await clipboardChannel.invokeMethod<void>('copyImage', {
    'emf': writeEmf(
      drawing,
      DrawingPainter.spanWidth,
      whiteBackground: whiteBackground,
    ),
    'png': bitmaps.png,
    'dib': bitmaps.dib,
    'drawing': ?chemKovaFile,
  });
}

/// Copies [part] as a picture, as [copyDrawingAsImage] does, and as a
/// `.chemkova` file in a format only ChemKova reads, so pasting it into
/// ChemKova gives the structure back, and into Word a picture. Where the
/// runner can't put images on the clipboard yet, the file goes on as text,
/// so copying still works between ChemKova windows. Throws a
/// [PlatformException] if the clipboard refuses it.
Future<void> copyPart(
  Document part, {
  bool circledCharges = false,
  bool whiteBackground = false,
}) async {
  final file = writeChemKovaFile(part);
  try {
    await copyDrawingAsImage(
      renderDocument(
        part,
        circledCharges: circledCharges,
        widthOf: DrawingPainter.spanWidth,
      ),
      whiteBackground: whiteBackground,
      chemKovaFile: file,
    );
  } on MissingPluginException {
    await Clipboard.setData(ClipboardData(text: file));
  }
}

/// What a ChemKova window last copied, or null if the clipboard holds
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
    return readChemKovaFile(text);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

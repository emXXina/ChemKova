// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter/services.dart';

import '../editor/dib_export.dart';
import '../editor/drawing.dart';
import '../editor/emf_export.dart';
import '../editor/pdf_export.dart';
import '../editor/renderer.dart';
import '../editor/svg_export.dart';
import '../editor/view.dart';
import 'drawing_painter.dart';
import 'export_font_files.dart';
import 'png_export.dart';

/// Handled by the Windows runner (`windows/runner/clipboard_image.cpp`), the
/// Linux runner (`linux/runner/clipboard_channel.cc`) and the macOS runner
/// (`macos/Runner/ClipboardChannel.swift`), because Flutter's clipboard only
/// takes text.
const clipboardChannel = MethodChannel('chemkova/clipboard');

/// Puts [drawing] on the clipboard as a PNG for programs that only take
/// pictures, and as a vector image: an EMF, which Word and PowerPoint paste,
/// on Windows, an SVG on Linux, and a PDF on macOS, which Pages, Keynote and
/// Word paste there. Windows also gets a bitmap (CF_DIB) for programs such
/// as Discord that take nothing else. The runners take the formats their
/// systems use, so every one is sent, but the PDF, which only macOS takes,
/// is only made there. The EMF, SVG, PDF and PNG are transparent unless
/// [whiteBackground]; the bitmap is always on white, as [writeDib] explains.
/// Cut at [cutAt], a frame's cutting edge, every picture shows only what
/// lies inside it.
/// Throws a [PlatformException] if the clipboard refuses it, and a
/// [MissingPluginException] on platforms without the channel yet.
Future<void> copyDrawingAsImage(
  List<DrawOp> drawing, {
  bool whiteBackground = false,
  PageBox? cutAt,
  String? chemKovaFile,
}) async {
  final bitmaps = await writePngAndDib(
    drawing,
    whiteBackground: whiteBackground,
    cutAt: cutAt,
  );
  final fonts = await exportFonts();
  await clipboardChannel.invokeMethod<void>('copyImage', {
    'emf': writeEmf(
      drawing,
      DrawingPainter.spanWidth,
      whiteBackground: whiteBackground,
      fonts: fonts,
      cutAt: cutAt,
    ),
    'svg': writeSvg(
      drawing,
      DrawingPainter.spanWidth,
      whiteBackground: whiteBackground,
      fonts: fonts,
      cutAt: cutAt,
    ),
    if (Platform.isMacOS)
      'pdf': writePdf(
        drawing,
        DrawingPainter.spanWidth,
        whiteBackground: whiteBackground,
        fonts: fonts,
        cutAt: cutAt == null ? null : [cutAt],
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
  bool dashedDelocalisation = false,
  bool electronPairLines = false,
  bool whiteBackground = false,
}) async {
  final file = writeChemKovaFile(part);
  try {
    await copyDrawingAsImage(
      renderDocument(
        part,
        circledCharges: circledCharges,
        dashedDelocalisation: dashedDelocalisation,
        electronPairLines: electronPairLines,
        widthOf: DrawingPainter.spanWidth,
      ),
      whiteBackground: whiteBackground,
      chemKovaFile: file,
    );
  } on MissingPluginException {
    await Clipboard.setData(ClipboardData(text: file));
  }
}

/// The text on the clipboard, such as part of a text copied from its field
/// or from another program, or null when it holds none, or only spaces.
Future<String?> readCopiedText() async {
  final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  return text == null || text.trim().isEmpty ? null : text;
}

/// What a ChemKova window last copied, with the definitions of custom
/// groups it carries, or null if the clipboard holds something else.
///
/// Throws a [FormatException] saying why when it holds a drawing that can't
/// be read, such as one copied in a newer version of ChemKova, so pasting
/// can explain it rather than do nothing.
Future<({Document part, List<GroupDefinition> definitions})?>
readCopiedPart() async {
  String? text;
  try {
    text = await clipboardChannel.invokeMethod<String>('readDrawing');
  } on MissingPluginException {
    text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  }
  if (text == null) return null;
  try {
    return (
      part: readChemKovaFile(text),
      definitions: readChemKovaGroupDefinitions(text),
    );
  } on FormatException {
    final version = chemKovaFileVersion(text);
    if (version == null) return null;
    if (version > chemKovaFormatVersion) {
      throw const FormatException(
        'It was copied in a newer version of ChemKova. Update this one to '
        'paste it.',
      );
    }
    rethrow;
  } on ArgumentError {
    return null;
  }
}

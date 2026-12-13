// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:ui' as ui;

import 'recorder.dart';

/// Writes a video's frames as numbered PNGs into [folder], for systems
/// without an encoder; ffmpeg and video editors read such a sequence.
class PngSequenceSink implements FrameSink {
  PngSequenceSink(this.folder);

  final Directory folder;
  var _next = 1;

  File _file(int number) => File(
    '${folder.path}${Platform.pathSeparator}'
    'frame-${number.toString().padLeft(6, '0')}.png',
  );

  @override
  Future<void> add(ui.Image image, int repeats) async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) {
      throw const FileSystemException('Couldn\'t render a frame.');
    }
    await folder.create(recursive: true);
    final first = _file(_next++);
    await first.writeAsBytes(png.buffer.asUint8List());
    for (var i = 1; i < repeats; i++) {
      await first.copy(_file(_next++).path);
    }
  }

  @override
  Future<void> finish() async {}

  /// Keeps the frames written, which are still of use.
  @override
  Future<void> cancel() async {}
}

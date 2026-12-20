// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

import 'recorder.dart';

const videoChannel = MethodChannel('chemkova/video');

/// Whether this system's runner writes MP4 itself (`chemkova/video`).
bool get canWriteMp4 =>
    debugCanWriteMp4 ?? (Platform.isWindows || Platform.isMacOS);

/// Set by the tests, so a take is saved on Linux as on Windows, through
/// the mocked channel, rather than by an installed ffmpeg, whose process
/// never ends under the tests' fake clock.
@visibleForTesting
bool? debugCanWriteMp4;

/// Writes H.264 in an MP4 through the runner: Media Foundation on Windows,
/// AVFoundation on macOS (`macos/Runner/VideoChannel.swift`).
/// Frames go over as raw RGBA, which the runner turns into the video's
/// colours itself.
class Mp4Sink implements FrameSink {
  Mp4Sink._();

  /// Starts a video at [path] with frames [width] by [height] pixels.
  static Future<Mp4Sink> start(String path, int width, int height) async {
    await videoChannel.invokeMethod<void>('start', {
      'path': path,
      'width': width,
      'height': height,
      'fps': RecordingController.fps,
      'bitrate': bitrateFor(width, height),
    });
    return Mp4Sink._();
  }

  /// 14 Mbps at 1080p, and as much more as there are more pixels: thin
  /// lines on white blur at the bitrates usual for filmed video.
  static int bitrateFor(int width, int height) =>
      (14000000 * width * height / (1920 * 1080)).round();

  @override
  Future<void> add(ui.Image image, int repeats) async {
    final rgba = await image.toByteData();
    if (rgba == null) {
      throw const FileSystemException('Couldn\'t render a frame.');
    }
    await videoChannel.invokeMethod<void>('add', {
      'rgba': rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      'repeats': repeats,
    });
  }

  @override
  Future<void> finish() => videoChannel.invokeMethod<void>('finish');

  @override
  Future<void> cancel() => videoChannel.invokeMethod<void>('cancel');
}

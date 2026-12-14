// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'mp4_sink.dart' show Mp4Sink;
import 'recorder.dart';

/// Starts a program, as `Process.start` does; tests give one of their own.
typedef StartProcess = Future<Process> Function(
  String executable,
  List<String> arguments,
);

/// Writes H.264 in an MP4 through the system's own ffmpeg, where the runner
/// writes no video itself, as on Linux: frames go to it as raw RGBA through
/// its standard input. ChemKova doesn't ship ffmpeg, whose licence depends
/// on how it was built, but uses one that's installed.
class FfmpegSink implements FrameSink {
  FfmpegSink._(this._process, this._file) {
    _errors = _process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(_keepError);
    // A broken pipe is also reported here, which [add] and [finish] handle.
    unawaited(_process.stdin.done.then<void>((_) {}, onError: (_) {}));
  }

  final Process _process;
  final File _file;
  late final StreamSubscription<String> _errors;
  var _error = '';

  /// The H.264 encoders tried, best first: x264, then Cisco's OpenH264,
  /// which distributions such as Fedora build ffmpeg with instead.
  static const encoders = ['libx264', 'libopenh264'];

  /// The H.264 encoder of the installed ffmpeg, or null where there's no
  /// ffmpeg or it has none of [encoders].
  static Future<String?> findEncoder({
    StartProcess start = Process.start,
  }) async {
    try {
      final process = await start('ffmpeg', const [
        '-hide_banner',
        '-encoders',
      ]);
      unawaited(process.stderr.drain<void>());
      final listed = await process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .join();
      if (await process.exitCode != 0) return null;
      return encoderIn(listed);
    } on ProcessException {
      return null;
    }
  }

  /// The best of [encoders] that `ffmpeg -encoders` lists in [listed].
  static String? encoderIn(String listed) {
    final names = {
      for (final line in const LineSplitter().convert(listed))
        if (line.trim().split(RegExp(r'\s+')) case [_, final name, ...]) name,
    };
    for (final encoder in encoders) {
      if (names.contains(encoder)) return encoder;
    }
    return null;
  }

  /// What ffmpeg is given for a video at [path], [width] by [height]
  /// pixels: BT.709 with limited range, as players expect for HD, as on
  /// Windows, at [Mp4Sink.bitrateFor]'s bitrate, with a key frame every
  /// 2 s, and the index at the front, so the file plays while it loads.
  static List<String> argumentsFor(
    String encoder,
    String path,
    int width,
    int height,
  ) {
    const fps = RecordingController.fps;
    final bitrate = Mp4Sink.bitrateFor(width, height);
    return [
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-f',
      'rawvideo',
      '-pix_fmt',
      'rgba',
      '-video_size',
      '${width}x$height',
      '-framerate',
      '$fps',
      '-i',
      'pipe:0',
      '-vf',
      // The frames themselves are marked too, as ffmpeg 8 takes primaries
      // and transfer from them, and raw RGBA comes without: the options
      // below alone left both unknown.
      'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,'
          'setparams=range=tv:color_primaries=bt709:color_trc=bt709:'
          'colorspace=bt709',
      '-c:v',
      encoder,
      if (encoder == 'libx264') ...['-preset', 'medium', '-profile:v', 'high'],
      '-b:v',
      '$bitrate',
      '-maxrate',
      '${bitrate * 3 ~/ 2}',
      '-bufsize',
      '${bitrate * 2}',
      '-g',
      '${fps * 2}',
      '-color_primaries',
      'bt709',
      '-color_trc',
      'bt709',
      '-colorspace',
      'bt709',
      '-color_range',
      'tv',
      '-movflags',
      '+faststart',
      path,
    ];
  }

  /// Starts a video at [path] with frames [width] by [height] pixels.
  static Future<FfmpegSink> start(
    String encoder,
    String path,
    int width,
    int height, {
    StartProcess start = Process.start,
  }) async {
    final process = await start(
      'ffmpeg',
      argumentsFor(encoder, path, width, height),
    );
    unawaited(process.stdout.drain<void>());
    return FfmpegSink._(process, File(path));
  }

  /// The end of what ffmpeg said went wrong, enough for a message.
  void _keepError(String text) {
    _error += text;
    if (_error.length > 2000) _error = _error.substring(_error.length - 2000);
  }

  Future<Never> _failed() async {
    final code = await _process.exitCode;
    await _errors.cancel();
    final said = _error.trim().split('\n').last.trim();
    throw FileSystemException(
      said.isEmpty ? 'ffmpeg stopped (exit code $code).' : 'ffmpeg: $said',
      _file.path,
    );
  }

  @override
  Future<void> add(ui.Image image, int repeats) async {
    final rgba = await image.toByteData();
    if (rgba == null) {
      throw const FileSystemException('Couldn\'t render a frame.');
    }
    final bytes = Uint8List.sublistView(rgba);
    try {
      for (var i = 0; i < repeats; i++) {
        _process.stdin.add(bytes);
        // Waits for ffmpeg to take it, so frames don't pile up in memory.
        await _process.stdin.flush();
      }
    } on IOException {
      // A broken pipe: ffmpeg stopped, and says why.
      await _failed();
    }
  }

  @override
  Future<void> finish() async {
    try {
      await _process.stdin.close();
    } on IOException {
      // ffmpeg already stopped: its exit code says why.
    }
    if (await _process.exitCode != 0) await _failed();
    await _errors.cancel();
  }

  /// Stops ffmpeg and deletes the half-written file.
  @override
  Future<void> cancel() async {
    _process.kill();
    await _process.exitCode;
    await _errors.cancel();
    try {
      if (await _file.exists()) await _file.delete();
    } on FileSystemException {
      // Left as it is.
    }
  }
}

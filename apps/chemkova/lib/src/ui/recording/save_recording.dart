// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../copyable_area.dart';
import '../file_names.dart';
import 'ffmpeg_sink.dart';
import 'mp4_sink.dart';
import 'png_sequence.dart';
import 'recorder.dart';

/// After a recording stopped: asks where to save it, then renders it
/// there, showing how far it is: an MP4 where the runner can write one or
/// on Linux an installed ffmpeg can, else a folder of PNGs. Cancelling the
/// file dialog asks whether to discard the recording, as a slipped click
/// would otherwise lose it.
Future<void> saveRecording(
  BuildContext context,
  RecordingController controller,
) async {
  final take = controller.take;
  if (take == null) return;
  if (take.frames.isEmpty) {
    controller.clear();
    return;
  }
  String? ffmpeg;
  if (!canWriteMp4 && Platform.isLinux) {
    final (save, encoder) = await ffmpegForRecording(context);
    if (!save) {
      controller.clear();
      return;
    }
    ffmpeg = encoder;
  }
  final mp4 = canWriteMp4 || ffmpeg != null;
  var suggested = '${_name(DateTime.now())}.mp4';
  while (true) {
    if (!context.mounted) break;
    final chosen = mp4
        ? await _askForVideoPath(context, suggested)
        : await getDirectoryPath(confirmButtonText: 'Save Recording Here');
    if (!context.mounted) break;
    if (chosen == null) {
      if (await _confirmDiscard(context)) break;
      continue;
    }
    final String? error;
    if (mp4) {
      final path = chosen;
      suggested = _nameOf(path);
      error = await _render(
        context,
        take,
        () => ffmpeg == null
            ? Mp4Sink.start(path, take.width, take.height)
            : FfmpegSink.start(ffmpeg, path, take.width, take.height),
      );
      if (error == null) await writtenWithChosenName(path);
    } else {
      final folder = Directory(
        '$chosen${Platform.pathSeparator}${_name(DateTime.now())}',
      );
      error = await _render(context, take, () async => PngSequenceSink(folder));
    }
    if (error == null) break;
    if (!context.mounted) break;
    await _showError(context, error);
  }
  controller.clear();
}

String _nameOf(String path) => path.split(RegExp(r'[\\/]')).last;

const _savePngs = 'Save as PNGs';
const _checkAgain = 'Check Again';

/// The installed ffmpeg's H.264 encoder, looked for each time a take is
/// saved, so one installed meanwhile is found. Without one, says so and
/// asks: Save as PNGs gives no encoder, and Check Again looks again, once
/// ffmpeg was installed in a terminal, with the take kept meanwhile.
/// Closing the dialog asks whether to discard the take, as cancelling the
/// file dialog does; the first of the answer is false when it's discarded.
Future<(bool save, String? encoder)> ffmpegForRecording(
  BuildContext context, {
  Future<String?> Function() find = FfmpegSink.findEncoder,
}) async {
  while (true) {
    final encoder = await find();
    if (encoder != null) return (true, encoder);
    if (!context.mounted) return (false, null);
    final answer = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const CopyableArea(child: Text('Saving as MP4 needs ffmpeg')),
        content: const SizedBox(
          width: 440,
          child: CopyableArea(
            child: Text(
              'ffmpeg isn\'t installed, or has no H.264 encoder. Install '
              'it, for example with sudo apt install ffmpeg, then choose '
              'Check Again for an MP4. Or save the recording as numbered '
              'PNGs.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _savePngs),
            child: const Text(_savePngs),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _checkAgain),
            child: const Text(_checkAgain),
          ),
        ],
      ),
    );
    if (answer == _savePngs) return (true, null);
    if (answer == _checkAgain || !context.mounted) continue;
    if (await _confirmDiscard(context)) return (false, null);
  }
}

/// The file to write, with .mp4 added to a name typed without it. The
/// dialog only asked before replacing the name typed, so this asks before
/// replacing the file with .mp4 added, as exports do.
Future<String?> _askForVideoPath(BuildContext context, String suggested) async {
  while (true) {
    final location = await getSaveLocation(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'MP4 video', extensions: ['mp4']),
      ],
      suggestedName: suggested,
      confirmButtonText: 'Save Recording',
    );
    if (location == null) return null;
    final typed = location.path;
    if (typed.toLowerCase().endsWith('.mp4')) return typed;
    final path = '$typed.mp4';
    final existing = await existingFileName(path);
    if (existing == null || !context.mounted) return path;
    if (await _confirmReplacing(context, existing)) return path;
    suggested = _nameOf(path);
  }
}

Future<bool> _confirmReplacing(BuildContext context, String name) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: CopyableArea(child: Text('Replace $name?')),
        content: CopyableArea(
          child: Text(
            '$name already exists in this folder. Replacing it overwrites '
            'what it holds.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Choose Another Name'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    ) ??
    false;

String _name(DateTime now) {
  String two(int value) => value.toString().padLeft(2, '0');
  return 'ChemKova recording ${now.year}-${two(now.month)}-${two(now.day)} '
      '${two(now.hour)}.${two(now.minute)}.${two(now.second)}';
}

Future<bool> _confirmDiscard(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this recording?'),
        content: const Text('It hasn\'t been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Choose Where to Save'),
          ),
        ],
      ),
    ) ??
    false;

/// Returns what went wrong, or null.
Future<String?> _render(
  BuildContext context,
  Recording take,
  Future<FrameSink> Function() open,
) async {
  // The picture being rendered, or null once the video is being finished.
  final done = ValueNotifier<int?>(1);
  final total = take.frames.length;
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Rendering the Recording'),
          content: SizedBox(
            width: 320,
            child: ValueListenableBuilder(
              valueListenable: done,
              builder: (context, count, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    count == null
                        ? 'Finishing the video…'
                        : 'Frame $count of $total',
                  ),
                  const SizedBox(height: 12),
                  // Running without an end while the video is finished,
                  // as the encoder doesn't say how far it is.
                  LinearProgressIndicator(
                    value: count == null ? null : (count - 1) / total,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  String? error;
  try {
    await renderRecording(
      take,
      await open(),
      onProgress: (count) => done.value = count,
      onFinishing: () => done.value = null,
    );
  } on FileSystemException catch (exception) {
    error = 'Couldn\'t save the recording: ${reasonOf(exception)}';
  } on PlatformException catch (exception) {
    error = 'Couldn\'t save the recording: ${exception.message}';
  } on ProcessException catch (exception) {
    error = 'Couldn\'t save the recording: ${exception.message}';
  } finally {
    // Whatever else goes wrong, the dialog mustn't stay over the window.
    navigator.pop();
    done.dispose();
  }
  return error;
}

Future<void> _showError(BuildContext context, String message) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: CopyableArea(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );

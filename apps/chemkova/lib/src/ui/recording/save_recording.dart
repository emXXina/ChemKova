// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../copyable_area.dart';
import '../file_names.dart';
import 'mp4_sink.dart';
import 'png_sequence.dart';
import 'recorder.dart';

/// After a recording stopped: asks where to save it, then renders it
/// there, showing how far it is: an MP4 where the runner can write one,
/// else a folder of PNGs. Cancelling the file dialog asks whether
/// to discard the recording, as a slipped click would otherwise lose it.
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
  var suggested = '${_name(DateTime.now())}.mp4';
  while (true) {
    if (!context.mounted) break;
    final chosen = canWriteMp4
        ? await _askForVideoPath(context, suggested)
        : await getDirectoryPath(confirmButtonText: 'Save Recording Here');
    if (!context.mounted) break;
    if (chosen == null) {
      if (await _confirmDiscard(context)) break;
      continue;
    }
    final String? error;
    if (canWriteMp4) {
      final path = chosen;
      suggested = _nameOf(path);
      error = await _render(
        context,
        take,
        () => Mp4Sink.start(path, take.width, take.height),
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
  final done = ValueNotifier(0);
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
                  Text('Frame $count of ${take.frames.length}'),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: count / take.frames.length,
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
    );
  } on FileSystemException catch (exception) {
    error = 'Couldn\'t save the recording: ${exception.message}';
  } on PlatformException catch (exception) {
    error = 'Couldn\'t save the recording: ${exception.message}';
  }
  navigator.pop();
  done.dispose();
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

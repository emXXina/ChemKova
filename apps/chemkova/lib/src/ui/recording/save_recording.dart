// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../copyable_area.dart';
import 'png_sequence.dart';
import 'recorder.dart';

/// After a recording stopped: asks where to save it, then renders it
/// there, showing how far it is. Cancelling the file dialog asks whether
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
  while (context.mounted) {
    final chosen = await getDirectoryPath(
      confirmButtonText: 'Save Recording Here',
    );
    if (!context.mounted) break;
    if (chosen == null) {
      if (await _confirmDiscard(context)) break;
      continue;
    }
    final folder = Directory(
      '$chosen${Platform.pathSeparator}${_folderName(DateTime.now())}',
    );
    final error = await _render(context, take, PngSequenceSink(folder));
    if (error == null) break;
    if (!context.mounted) break;
    await _showError(context, error);
  }
  controller.clear();
}

String _folderName(DateTime now) {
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
  FrameSink sink,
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
      sink,
      onProgress: (count) => done.value = count,
    );
  } on FileSystemException catch (exception) {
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

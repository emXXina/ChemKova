// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import '../editor/recording_setup.dart';

/// The argument that hands a new window the opening window's Presenting and
/// Recording setup, as base64url JSON, so no shell or quoting rule can get
/// in its way.
const _recordingArgument = '--chemkova-recording=';

/// Starts another copy of ChemKova, which opens its own window, as starting
/// ChemKova again from the system does: it reopens the newest session no
/// running copy holds, or else a blank drawing, which starts with a copy of
/// [recording]. On a Mac, where opening a running app only brings it to the
/// front, `open -n` starts a second copy of the bundle; elsewhere the
/// program is started again. Detached, so it outlives this window. Throws a
/// [ProcessException] if it can't be started.
Future<void> startAnotherWindow({RecordingSetup? recording}) async {
  final arguments = [if (recording != null) argumentFor(recording)];
  if (Platform.isMacOS) {
    final bundle = File(Platform.resolvedExecutable).parent.parent.parent;
    await Process.start(
      'open',
      ['-n', bundle.path, if (arguments.isNotEmpty) ...['--args', ...arguments]],
      mode: ProcessStartMode.detached,
    );
  } else {
    await Process.start(
      Platform.resolvedExecutable,
      arguments,
      mode: ProcessStartMode.detached,
    );
  }
}

/// The argument that hands [recording] to a new window.
String argumentFor(RecordingSetup recording) =>
    '$_recordingArgument'
    '${base64Url.encode(utf8.encode(jsonEncode(recording.toJson())))}';

/// The setup [startAnotherWindow] handed this window, or null.
RecordingSetup? recordingFromArguments(List<String> arguments) {
  for (final argument in arguments) {
    if (!argument.startsWith(_recordingArgument)) continue;
    try {
      return RecordingSetup.fromJson(
        jsonDecode(
          utf8.decode(
            base64Url.decode(argument.substring(_recordingArgument.length)),
          ),
        ),
      );
    } on FormatException {
      return null;
    }
  }
  return null;
}

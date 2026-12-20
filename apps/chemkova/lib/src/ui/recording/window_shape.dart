// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';

import '../window_title.dart' show windowChannel;

/// Gives the window the shape [aspect] (width / height) of a recording, as
/// large as its screen allows, or for null the place it had before it was
/// first given one. Returns the size inside the window the runner gave it,
/// in logical pixels, which the window gets a moment later, or null where
/// the runner couldn't say. Throws a [MissingPluginException] where the
/// runner can't change the window, as in tests.
Future<Size?> shapeWindow(double? aspect) async {
  final reply = aspect == null
      ? await windowChannel.invokeMethod<Object?>('restoreRecordingArea')
      : await windowChannel.invokeMethod<Object?>('fitRecordingArea', aspect);
  return switch (reply) {
    [final num width, final num height] => Size(
      width.toDouble(),
      height.toDouble(),
    ),
    _ => null,
  };
}

/// Lets the runner forget the place the window had before it took a
/// recording's shape, as the user resized it since, and keep it as it is
/// from now on, also on closing.
Future<void> forgetWindowPlace() async {
  try {
    await windowChannel.invokeMethod<void>('forgetRecordingArea');
  } on MissingPluginException {
    // Nothing was kept there.
  }
}

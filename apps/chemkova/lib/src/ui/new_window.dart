// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

/// Starts another copy of ChemKova, which opens its own window, as starting
/// ChemKova again from the system does: it reopens the newest session no
/// running copy holds, or else a blank drawing. On a Mac, where opening a
/// running app only brings it to the front, `open -n` starts a second copy
/// of the bundle; elsewhere the program is started again. Detached, so it
/// outlives this window. Throws a [ProcessException] if it can't be started.
Future<void> startAnotherWindow() async {
  if (Platform.isMacOS) {
    final bundle = File(Platform.resolvedExecutable).parent.parent.parent;
    await Process.start(
      'open',
      ['-n', bundle.path],
      mode: ProcessStartMode.detached,
    );
  } else {
    await Process.start(
      Platform.resolvedExecutable,
      const [],
      mode: ProcessStartMode.detached,
    );
  }
}

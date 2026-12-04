// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

/// The per-user folder each platform keeps application data in, or null on
/// platforms that need a plugin to find it, such as Android and iOS.
Directory? appFolderForCurrentUser() {
  final environment = Platform.environment;
  final String? folder;
  if (Platform.isWindows) {
    folder = switch (environment['APPDATA']) {
      final appData? => '$appData\\ChemKova',
      null => null,
    };
  } else if (Platform.isMacOS) {
    folder = switch (environment['HOME']) {
      final home? => '$home/Library/Application Support/ChemKova',
      null => null,
    };
  } else if (Platform.isLinux) {
    folder = switch ((environment['XDG_STATE_HOME'], environment['HOME'])) {
      (final state?, _) when state.isNotEmpty => '$state/chemkova',
      (_, final home?) => '$home/.local/state/chemkova',
      _ => null,
    };
  } else {
    folder = null;
  }
  return folder == null ? null : Directory(folder);
}

/// Where the library of templates goes unless the user chose another folder:
/// beside the settings on Windows and macOS, and on Linux in the data folder
/// rather than the state folder the session uses, as templates are the
/// user's own work. Null where [appFolderForCurrentUser] is.
Directory? defaultLibraryFolder() {
  if (!Platform.isLinux) return appFolderForCurrentUser();
  final environment = Platform.environment;
  return switch ((environment['XDG_DATA_HOME'], environment['HOME'])) {
    (final data?, _) when data.isNotEmpty => Directory('$data/chemkova'),
    (_, final home?) => Directory('$home/.local/share/chemkova'),
    _ => null,
  };
}

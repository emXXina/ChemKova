import 'dart:io';

/// The per-user folder each platform keeps application data in, or null on
/// platforms that need a plugin to find it, such as Android and iOS.
Directory? appFolderForCurrentUser() {
  final environment = Platform.environment;
  final String? folder;
  if (Platform.isWindows) {
    folder = switch (environment['APPDATA']) {
      final appData? => '$appData\\Covalence',
      null => null,
    };
  } else if (Platform.isMacOS) {
    folder = switch (environment['HOME']) {
      final home? => '$home/Library/Application Support/Covalence',
      null => null,
    };
  } else if (Platform.isLinux) {
    folder = switch ((environment['XDG_STATE_HOME'], environment['HOME'])) {
      (final state?, _) when state.isNotEmpty => '$state/covalence',
      (_, final home?) => '$home/.local/state/covalence',
      _ => null,
    };
  } else {
    folder = null;
  }
  return folder == null ? null : Directory(folder);
}

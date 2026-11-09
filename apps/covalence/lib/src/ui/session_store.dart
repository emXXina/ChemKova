import 'dart:io';

import '../editor/session.dart';

/// Keeps the session between runs of Covalence.
abstract interface class SessionStore {
  Future<void> save(Session session);
}

final class FileSessionStore implements SessionStore {
  FileSessionStore(this.file);

  /// The per-user folder each platform keeps application data in, or null on
  /// platforms that need a plugin to find it, such as Android and iOS.
  static FileSessionStore? forCurrentUser() {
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
    if (folder == null) return null;
    return FileSessionStore(
      File('$folder${Platform.pathSeparator}session.json'),
    );
  }

  final File file;

  /// Saves one at a time, so an older session can't overwrite a newer one.
  Future<void> _lastSave = Future.value();

  /// Null if no session was saved yet. Throws a [FormatException] or a
  /// [FileSystemException] if the saved one can't be read.
  Future<Session?> load() async {
    if (!await file.exists()) return null;
    return Session.decode(await file.readAsString());
  }

  /// Writes a temporary file and renames it over the session, so a crash
  /// while writing leaves the previous session intact. Failures are ignored,
  /// because they only cost the restored state, and the next change retries.
  @override
  Future<void> save(Session session) {
    final text = session.encode();
    return _lastSave = _lastSave.then((_) async {
      try {
        await file.parent.create(recursive: true);
        final temporary = File('${file.path}.tmp');
        await temporary.writeAsString(text, flush: true);
        await temporary.rename(file.path);
      } on FileSystemException {
        // See above.
      }
    });
  }
}

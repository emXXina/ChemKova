import 'dart:io';

import '../editor/session.dart';

/// Keeps the session between runs of Covalence.
abstract interface class SessionStore {
  /// Throws a [FileSystemException] if the session can't be saved.
  Future<void> save(Session session);
}

/// Each running Covalence has a session file of its own, so windows don't
/// overwrite each other's drawings. A starting Covalence reopens the most
/// recently saved session that no running one has, so after closing several
/// windows, starting Covalence again reopens them one by one.
///
/// A running Covalence holds a lock on `<session>.lock`. The operating system
/// releases it when the process ends, even in a crash, so the session is
/// free to be reopened.
final class FileSessionStore implements SessionStore {
  FileSessionStore._(this.file, this._lock);

  /// The per-user folder each platform keeps application data in, or null on
  /// platforms that need a plugin to find it, such as Android and iOS.
  static Directory? folderForCurrentUser() {
    final environment = Platform.environment;
    final String? folder;
    if (Platform.isWindows) {
      folder = switch (environment['APPDATA']) {
        final appData? => '$appData\\Covalence\\sessions',
        null => null,
      };
    } else if (Platform.isMacOS) {
      folder = switch (environment['HOME']) {
        final home? => '$home/Library/Application Support/Covalence/sessions',
        null => null,
      };
    } else if (Platform.isLinux) {
      folder = switch ((environment['XDG_STATE_HOME'], environment['HOME'])) {
        (final state?, _) when state.isNotEmpty => '$state/covalence/sessions',
        (_, final home?) => '$home/.local/state/covalence/sessions',
        _ => null,
      };
    } else {
      folder = null;
    }
    return folder == null ? null : Directory(folder);
  }

  /// Takes the newest session in [folder] that no running Covalence has, or
  /// starts a new one. Never throws: if [folder] can't be used, saving fails
  /// later, and the window says so.
  static Future<FileSessionStore> claim(Directory folder) async {
    try {
      await folder.create(recursive: true);
      for (final file in await _sessionsNewestFirst(folder)) {
        if (await _tryLock(_lockFileOf(file)) case final lock?) {
          return FileSessionStore._(file, lock);
        }
      }
      await _removeUnusedLockFiles(folder);
    } on FileSystemException {
      // Falls through to a new session, whose saving reports the problem.
    }
    // The process id is unique among running processes, and the time among
    // earlier ones.
    final name = '${DateTime.now().millisecondsSinceEpoch}-$pid';
    final file = File('${folder.path}${Platform.pathSeparator}$name.json');
    return FileSessionStore._(file, await _tryLock(_lockFileOf(file)));
  }

  static Future<List<File>> _sessionsNewestFirst(Directory folder) async {
    final modified = <File, DateTime>{};
    await for (final entry in folder.list()) {
      if (entry is! File || !entry.path.endsWith('.json')) continue;
      try {
        modified[entry] = await entry.lastModified();
      } on FileSystemException {
        // Deleted by another Covalence in the meantime.
      }
    }
    return modified.keys.toList()
      ..sort((a, b) => modified[b]!.compareTo(modified[a]!));
  }

  /// Lock files stay behind when a blank session is deleted, because the
  /// window still holds them, so a later start removes them.
  static Future<void> _removeUnusedLockFiles(Directory folder) async {
    await for (final entry in folder.list()) {
      if (entry is! File || !entry.path.endsWith('.lock')) continue;
      final session = File(
        entry.path.replaceFirst(RegExp(r'\.lock$'), '.json'),
      );
      if (await session.exists()) continue;
      if (await _tryLock(entry) case final lock?) {
        await lock.close();
        try {
          await entry.delete();
        } on FileSystemException {
          // Claimed by another Covalence in the meantime.
        }
      }
    }
  }

  static File _lockFileOf(File session) =>
      File(session.path.replaceFirst(RegExp(r'\.json$'), '.lock'));

  /// Null if another running Covalence holds the lock.
  static Future<RandomAccessFile?> _tryLock(File lockFile) async {
    RandomAccessFile? handle;
    try {
      handle = await lockFile.open(mode: FileMode.append);
      await handle.lock(FileLock.exclusive);
      return handle;
    } on FileSystemException {
      await handle?.close();
      return null;
    }
  }

  final File file;

  /// Held while Covalence runs. Null if the lock file couldn't be created,
  /// in which case saving is likely to fail too.
  final RandomAccessFile? _lock;

  /// Lets another store claim the session. Covalence itself never calls
  /// this: a window keeps its session until the process ends.
  Future<void> close() async => _lock?.close();

  /// Saves one at a time, so an older session can't overwrite a newer one.
  Future<void> _lastSave = Future.value();

  /// Null if this session wasn't saved yet. Throws a [FormatException] or a
  /// [FileSystemException] if it can't be read.
  Future<Session?> load() async {
    if (!await file.exists()) return null;
    return Session.decode(await file.readAsString());
  }

  /// Writes a temporary file and renames it over the session, so a crash
  /// while writing leaves the previous session intact. A blank drawing has
  /// nothing worth reopening, so its session is deleted instead, and blank
  /// windows don't pile up as sessions.
  @override
  Future<void> save(Session session) {
    final text = session.isBlank ? null : session.encode();
    final previous = _lastSave;
    final saving = () async {
      await previous;
      if (text == null) {
        if (await file.exists()) await file.delete();
        return;
      }
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(text, flush: true);
      await temporary.rename(file.path);
    }();
    // The caller gets the error; the next save only waits.
    _lastSave = saving.then((_) {}, onError: (_) {});
    return saving;
  }
}

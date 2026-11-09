import 'dart:io';

import '../editor/session.dart';

/// Keeps the session between runs of Covalence.
abstract interface class SessionStore {
  /// Throws a [FileSystemException] if the session can't be saved.
  Future<void> save(Session session);

  /// Called on closing when the session couldn't be saved, so a later start
  /// doesn't reopen what was saved before as if it were current. Never throws.
  Future<void> markOutOfDate();
}

/// Each running Covalence has a session file of its own, so windows don't
/// overwrite each other's drawings. A starting Covalence reopens the most
/// recently saved session that no running one has, so after closing several
/// windows, starting Covalence again reopens them one by one.
///
/// A running Covalence holds a lock on `<session>.lock`. The operating system
/// releases it when the process ends, even in a crash, so the session is
/// free to be reopened. A lock file with anything in it marks its session as
/// out of date, for when the session file itself can't be changed, such as
/// a read-only one.
final class FileSessionStore implements SessionStore {
  FileSessionStore._(this._folder, this._file, this._lock);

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
        final lock = await _tryLock(_lockFileOf(file));
        if (lock == null) continue;
        if (await lock.length() == 0) {
          return FileSessionStore._(folder, file, lock);
        }
        await _deleteOutOfDate(file, lock);
      }
      await _removeUnusedLockFiles(folder);
    } on FileSystemException {
      // Falls through to a new session, whose saving reports the problem.
    }
    final file = _newSessionFile(folder);
    return FileSessionStore._(folder, file, await _tryLock(_lockFileOf(file)));
  }

  /// The process id is unique among running processes, and the time among
  /// earlier ones. A store moving to a new file within the same millisecond
  /// gets a suffix.
  static File _newSessionFile(Directory folder, [int attempt = 0]) {
    final suffix = attempt == 0 ? '' : '-$attempt';
    final name = '${DateTime.now().millisecondsSinceEpoch}-$pid$suffix';
    return File('${folder.path}${Platform.pathSeparator}$name.json');
  }

  /// Leaves the lock file if the session can't be deleted, so its mark keeps
  /// the session from being reopened.
  static Future<void> _deleteOutOfDate(
    File session,
    RandomAccessFile lock,
  ) async {
    try {
      if (await session.exists()) await session.delete();
    } on FileSystemException {
      await lock.close();
      return;
    }
    await lock.close();
    try {
      await _lockFileOf(session).delete();
    } on FileSystemException {
      // Claimed by another Covalence in the meantime.
    }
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

  final Directory _folder;

  /// Changes when the session can't be saved where it was and moves to a
  /// new file.
  File get file => _file;
  File _file;

  /// Held while Covalence runs. Null if the lock file couldn't be created,
  /// in which case saving is likely to fail too.
  RandomAccessFile? _lock;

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
  ///
  /// If the session file can't be written, such as when it's read-only, the
  /// session moves to a new file, and the old one is marked out of date.
  @override
  Future<void> save(Session session) {
    final text = session.isBlank ? null : session.encode();
    final previous = _lastSave;
    final saving = () async {
      await previous;
      if (text == null) return _markOutOfDate(_file, _lock);
      try {
        await _write(_file, text);
        final lock = _lock;
        if (lock != null && await lock.length() > 0) await lock.truncate(0);
      } on FileSystemException {
        if (!await _moveTo(text)) rethrow;
      }
    }();
    // The caller gets the error; the next save only waits.
    _lastSave = saving.then((_) {}, onError: (_) {});
    return saving;
  }

  @override
  Future<void> markOutOfDate() async {
    await _lastSave;
    try {
      await _markOutOfDate(_file, _lock);
    } on FileSystemException {
      // Nothing more can be done: the disk refuses every change.
    }
  }

  static Future<void> _write(File file, String text) async {
    final temporary = File('${file.path}.tmp');
    try {
      await temporary.writeAsString(text, flush: true);
      await temporary.rename(file.path);
    } on FileSystemException {
      try {
        if (await temporary.exists()) await temporary.delete();
      } on FileSystemException {
        // Left for the operating system's own cleanup.
      }
      rethrow;
    }
  }

  /// Deletes [session], or if it can't, writes the mark into [lock]. Throws
  /// if neither works.
  static Future<void> _markOutOfDate(
    File session,
    RandomAccessFile? lock,
  ) async {
    try {
      if (await session.exists()) await session.delete();
      return;
    } on FileSystemException {
      if (lock == null) rethrow;
    }
    if (await lock.length() > 0) return;
    await lock.setPosition(0);
    await lock.writeString(
      'The session next to this file is out of date. Covalence ignores it.\n',
    );
    await lock.flush();
  }

  /// Whether [text] could be saved in a new session file instead.
  Future<bool> _moveTo(String text) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      final file = _newSessionFile(_folder, attempt);
      final lockFile = _lockFileOf(file);
      if (await file.exists() || await lockFile.exists()) continue;
      final lock = await _tryLock(lockFile);
      if (lock == null) return false;
      try {
        await _write(file, text);
      } on FileSystemException {
        await lock.close();
        try {
          await lockFile.delete();
        } on FileSystemException {
          // Removed by a later start, as an unused lock file.
        }
        return false;
      }
      final (oldFile, oldLock) = (_file, _lock);
      _file = file;
      _lock = lock;
      try {
        await _markOutOfDate(oldFile, oldLock);
      } on FileSystemException {
        // Out of date but unmarked; still held, so no other window takes it.
        return true;
      }
      await oldLock?.close();
      return true;
    }
    return false;
  }
}

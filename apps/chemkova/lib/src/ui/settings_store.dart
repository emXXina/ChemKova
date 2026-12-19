// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import '../editor/settings.dart';

/// Keeps the settings between runs of ChemKova.
abstract interface class SettingsStore {
  /// The settings as last saved by any ChemKova window, or the defaults if
  /// none were. Throws a [FormatException] or a [FileSystemException] if they
  /// can't be read.
  Future<Settings> load();

  /// Throws a [FileSystemException] if the settings can't be saved.
  Future<void> save(Settings settings);
}

/// One file for all windows, so a setting changed in one counts in the
/// others too.
final class FileSettingsStore implements SettingsStore {
  FileSettingsStore(Directory appFolder)
    : file = File('${appFolder.path}${Platform.pathSeparator}settings.json');

  final File file;

  /// Saves one at a time and in order, so an older change can't overwrite
  /// a newer one or write into its temporary file.
  Future<void> _lastSave = Future.value();

  /// Waits for this window's saves first, so it never reads the settings
  /// from before a change that's still being written.
  @override
  Future<Settings> load() async {
    await _lastSave;
    if (!await file.exists()) return const Settings();
    return Settings.decode(await file.readAsString());
  }

  /// Writes a temporary file and renames it over the settings, so a crash
  /// while writing leaves the previous settings intact. Each window has its
  /// own temporary file, so windows saving at once don't write into each
  /// other's.
  @override
  Future<void> save(Settings settings) {
    final text = settings.encode();
    final previous = _lastSave;
    final saving = () async {
      await previous;
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.$pid.tmp');
      await temporary.writeAsString(text, flush: true);
      await temporary.rename(file.path);
    }();
    // The caller gets the error; the next save only waits.
    _lastSave = saving.then((_) {}, onError: (_) {});
    return saving;
  }
}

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

  @override
  Future<Settings> load() async {
    if (!await file.exists()) return const Settings();
    return Settings.decode(await file.readAsString());
  }

  /// Writes a temporary file and renames it over the settings, so a crash
  /// while writing leaves the previous settings intact. Each window has its
  /// own temporary file, so windows saving at once don't write into each
  /// other's.
  @override
  Future<void> save(Settings settings) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.$pid.tmp');
    await temporary.writeAsString(settings.encode(), flush: true);
    await temporary.rename(file.path);
  }
}

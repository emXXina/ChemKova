// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

/// Windows and macOS ignore case in file names, so writing Test.pdf where
/// TEst.pdf is replaces TEst.pdf and keeps its name. The file written then
/// gets the name chosen. Where case counts, as on Linux, the file has the
/// name chosen already, so nothing changes.
Future<void> writtenWithChosenName(String path) async {
  final name = _nameOf(path);
  String? written;
  await for (final entry in File(path).parent.list()) {
    final entryName = _nameOf(entry.path);
    if (entryName == name) return;
    if (entry is File && entryName.toLowerCase() == name.toLowerCase()) {
      written = entry.path;
    }
  }
  if (written != null) await File(written).rename(path);
}

/// The name of the file at [path] as its folder has it, which differs in
/// case where the system ignores case, as Windows does, or null where
/// there's none.
Future<String?> existingFileName(String path) async {
  if (!await File(path).exists()) return null;
  final name = _nameOf(path);
  String? otherCase;
  await for (final entry in File(path).parent.list()) {
    final entryName = _nameOf(entry.path);
    if (entryName == name) return name;
    if (entryName.toLowerCase() == name.toLowerCase()) otherCase = entryName;
  }
  return otherCase ?? name;
}

String _nameOf(String path) => path.split(RegExp(r'[\\/]')).last;

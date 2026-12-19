// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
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

/// Why [error] happened in the system's words, such as "Access is denied",
/// which say more than Dart's "Cannot open file".
String reasonOf(FileSystemException error) =>
    (error.osError?.message ?? error.message).trim();

/// Writes [bytes] to the file at [path] by way of a temporary file beside
/// it that then takes its place, so a crash or a full disk while writing
/// leaves the file as it was instead of cut short. Where that can't be
/// done, as in a folder that takes no new files, for a link, which would
/// be replaced rather than followed, or for a file whose permissions the
/// new one wouldn't have, the file is written directly.
Future<void> writeWhole(String path, List<int> bytes) async {
  final target = File(path);
  if (!await FileSystemEntity.isLink(path)) {
    // Taking a file's place needs only a folder that can be written to,
    // so a write-protected file has to fail here as it does written
    // directly.
    if (await target.exists()) {
      await (await target.open(mode: FileMode.append)).close();
    }
    // Named after this process, so it's no file of the user's, such as a
    // copy kept as drawing.chemkova.tmp; one that's there is left alone.
    final temporary = File('$path.$pid.tmp');
    if (await FileSystemEntity.type(temporary.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      try {
        await temporary.writeAsBytes(bytes, flush: true);
        if (await _sameMode(temporary, target)) {
          await temporary.rename(path);
          return;
        }
      } on FileSystemException {
        // Written directly below.
      }
      try {
        if (await temporary.exists()) await temporary.delete();
      } on FileSystemException {
        // Left behind.
      }
    }
  }
  await target.writeAsBytes(bytes, flush: true);
}

/// Whether [replacement] has the permissions of [target], so taking its
/// place changes none, or [target] doesn't exist.
Future<bool> _sameMode(File replacement, File target) async {
  final theirs = await target.stat();
  return theirs.type == FileSystemEntityType.notFound ||
      theirs.mode == (await replacement.stat()).mode;
}

/// Writes [text] to the file at [path] as [writeWhole] does.
Future<void> writeWholeText(String path, String text) =>
    writeWhole(path, utf8.encode(text));

/// The text in [bytes]: UTF-8, or else Latin-1, as molfiles from older
/// programs come with names such as "Säure" in it.
String textOf(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

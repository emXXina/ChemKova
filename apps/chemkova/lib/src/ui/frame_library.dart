// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova_core/chemkova_core.dart'
    show Document, Frame, Point2, readChemKovaFile, writeChemKovaFile;

import '../editor/frames.dart';

/// A frame of the user's own: a `.chemkova` file in the library's Frames
/// folder holding one frame, which File → Add Frame adds under the file's
/// name.
final class SavedFrame {
  const SavedFrame({
    required this.path,
    required this.pathInFrames,
    required this.name,
    this.preset,
    this.problem,
  });

  final String path;

  /// Where it lies inside the Frames folder, such as `Thesis/Page.chemkova`.
  final String pathInFrames;

  /// The file name without its extension, which the frame is named after
  /// when it's added, so renaming the file renames the frame.
  final String name;

  /// The frame's size, margins, cutting edge and unit, or null when the
  /// file can't be used, as [problem] says.
  final FramePreset? preset;
  final String? problem;
}

/// Reads the Frames folder of a library, every `.chemkova` file at any
/// depth, again only for files that changed, as every window reads it each
/// time it gets the focus.
final class FrameLibrary {
  static const folderName = 'Frames';

  static Directory framesFolder(Directory library) =>
      Directory('${library.path}${Platform.pathSeparator}$folderName');

  final _read = <String, ({DateTime modified, SavedFrame frame})>{};

  /// The saved frames in alphabetical order of their paths, ignoring case.
  /// A folder that doesn't exist yet has none.
  Future<List<SavedFrame>> scan(Directory library) async {
    final folder = framesFolder(library);
    final frames = <SavedFrame>[];
    final seen = <String>{};
    if (await folder.exists()) {
      final files = await folder
          .list(recursive: true, followLinks: false)
          .where(
            (entry) =>
                entry is File && entry.path.toLowerCase().endsWith('.chemkova'),
          )
          .cast<File>()
          .toList();
      String inside(File file) => file.path
          .substring(folder.path.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
      files.sort(
        (a, b) => inside(a).toLowerCase().compareTo(inside(b).toLowerCase()),
      );
      for (final file in files) {
        seen.add(file.path);
        frames.add(await _frame(file, inside(file)));
      }
    }
    _read.removeWhere((path, _) => !seen.contains(path));
    return frames;
  }

  Future<SavedFrame> _frame(File file, String pathInFrames) async {
    final fileName = pathInFrames.substring(pathInFrames.lastIndexOf('/') + 1);
    final name = fileName.substring(0, fileName.lastIndexOf('.'));
    SavedFrame unusable(String problem) => SavedFrame(
      path: file.path,
      pathInFrames: pathInFrames,
      name: name,
      problem: problem,
    );
    final DateTime modified;
    final String text;
    try {
      modified = await file.lastModified();
      if (_read[file.path] case final known?
          when known.modified == modified) {
        return known.frame;
      }
      text = await file.readAsString();
    } on FileSystemException catch (error) {
      return unusable((error.osError?.message ?? error.message).trim());
    }
    SavedFrame read() {
      final List<Frame> frames;
      try {
        frames = readChemKovaFile(text).frames.values.toList();
      } on FormatException catch (error) {
        return unusable(error.message);
      }
      return switch (frames) {
        [final single] => SavedFrame(
          path: file.path,
          pathInFrames: pathInFrames,
          name: name,
          preset: (
            name: name,
            width: single.width,
            height: single.height,
            margins: single.margins,
            cutAtTextArea: single.cutAtTextArea,
            unit: single.unit,
          ),
        ),
        [] => unusable('The file holds no frame.'),
        _ => unusable(
          'The file holds ${frames.length} frames; a saved frame is one.',
        ),
      };
    }

    final frame = read();
    _read[file.path] = (modified: modified, frame: frame);
    return frame;
  }

  /// Where a saved frame called [name] goes, directly in the Frames folder.
  static File fileFor(Directory library, String name) => File(
    '${framesFolder(library).path}${Platform.pathSeparator}$name.chemkova',
  );

  /// Writes [preset] as a `.chemkova` file holding one frame at [file],
  /// making its folders. Throws a [FileSystemException] if it can't.
  static Future<void> save(File file, FramePreset preset) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(
      writeChemKovaFile(
        Document(frames: {0: FramePresets.at(preset, const Point2(0, 0))}),
      ),
      flush: true,
    );
  }

  /// Renames [frame]'s file to [name], keeping its folder. Throws a
  /// [FileSystemException] if it can't, or another file has that name;
  /// Windows and macOS find a file under another case of its name, so only
  /// changing the case isn't a clash.
  static Future<void> rename(SavedFrame frame, String name) async {
    final file = File(frame.path);
    final target = File(
      '${file.parent.path}${Platform.pathSeparator}$name.chemkova',
    );
    if (target.path == file.path) return;
    if (target.path.toLowerCase() != file.path.toLowerCase() &&
        await target.exists()) {
      throw FileSystemException(
        'There\'s already a file called $name.chemkova there.',
        target.path,
      );
    }
    await file.rename(target.path);
  }

  static Future<void> delete(SavedFrame frame) => File(frame.path).delete();
}

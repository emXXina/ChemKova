import 'dart:convert';

import 'package:covalence_core/covalence_core.dart';

import 'warnings.dart';

/// The version [Session.encode] writes. Molecules are embedded as in
/// `.covalence` files, so this goes up whenever their format does, and
/// [Session.decode] must keep reading every earlier version.
///
/// Version 2 came with version 2 of `.covalence` files.
const sessionFormatVersion = 2;

/// What Covalence reopens with: the drawing, its undo history and its file,
/// and how warnings are shown. Unsaved changes are kept too, so closing
/// Covalence loses nothing.
final class Session {
  Session({
    required this.history,
    required this.historyIndex,
    required this.savedIndex,
    required this.path,
    required this.importedFrom,
    required this.baseName,
    required this.warningDisplay,
  }) {
    RangeError.checkValidIndex(historyIndex, history, 'historyIndex');
    if (savedIndex case final saved?) {
      RangeError.checkValidIndex(saved, history, 'savedIndex');
    }
  }

  /// Oldest first, as `Editor.history` gives it.
  final List<Molecule> history;
  final int historyIndex;

  /// The entry of [history] that matches the drawing's file, or null if none
  /// does, such as after undoing past a save and drawing something else.
  final int? savedIndex;

  final String? path;
  final String? importedFrom;
  final String baseName;
  final WarningDisplay warningDisplay;

  /// An empty drawing with no file and nothing to undo or redo, as in a
  /// newly started Covalence, so there is nothing worth reopening.
  bool get isBlank =>
      history.length == 1 &&
      history.single.atoms.isEmpty &&
      path == null &&
      importedFrom == null;

  // The names of WarningDisplay values are written into the session, so
  // renaming them resets the setting once.
  String encode() => jsonEncode({
    'format': 'covalence-session',
    'version': sessionFormatVersion,
    'history': [
      for (final molecule in history) covalenceMoleculeToJson(molecule),
    ],
    'historyIndex': historyIndex,
    'savedIndex': ?savedIndex,
    'path': ?path,
    'importedFrom': ?importedFrom,
    'baseName': baseName,
    'warnings': warningDisplay.name,
  });

  /// Throws a [FormatException] if [text] isn't a session, is damaged, or was
  /// written by a newer version of Covalence.
  static Session decode(String text) {
    final Object? document;
    try {
      document = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Not a Covalence session');
    }
    if (document is! Map<String, Object?> ||
        document['format'] != 'covalence-session') {
      throw const FormatException('Not a Covalence session');
    }
    final version = _field<int>(document, 'version');
    if (version > sessionFormatVersion) {
      throw FormatException(
        'It needs a newer version of Covalence (session version $version)',
      );
    }
    if (version < 1) throw FormatException('Unknown session version $version');

    try {
      return Session(
        history: [
          for (final molecule in _field<List<Object?>>(document, 'history'))
            covalenceMoleculeFromJson(molecule),
        ],
        historyIndex: _field<int>(document, 'historyIndex'),
        savedIndex: _field<int?>(document, 'savedIndex'),
        path: _field<String?>(document, 'path'),
        importedFrom: _field<String?>(document, 'importedFrom'),
        baseName: _field<String>(document, 'baseName'),
        warningDisplay:
            WarningDisplay.values.asNameMap()[document['warnings']] ??
            WarningDisplay.compact,
      );
    } on RangeError catch (error) {
      throw FormatException('${error.message}');
    }
  }

  static T _field<T>(Map<String, Object?> document, String key) {
    final value = document[key];
    if (value is T) return value;
    throw FormatException(
      value == null ? '"$key" is missing' : '"$key" has the wrong type',
    );
  }
}

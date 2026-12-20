// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:chemkova_core/chemkova_core.dart';

import 'recording_setup.dart';
import 'view.dart';
import 'warnings.dart';

/// The version [Session.encode] writes. Documents are embedded as in
/// `.chemkova` files, so this goes up whenever their format does, and
/// [Session.decode] must keep reading every earlier version.
///
/// Version 2 came with version 2 of `.chemkova` files, version 3 with
/// theirs, which holds texts beside the molecule, version 4 with theirs,
/// which holds arrows, version 5 with theirs, which holds partial bonds
/// and unwedged hashes, version 6 with theirs, which holds brackets, and
/// version 7 with theirs, which holds bent arrows and fishhooks, and
/// version 8 with theirs, which curves arrows by the angles at their ends,
/// and version 9 with theirs, which spells R¹ as R^1. From version 3 on,
/// each version embeds documents of the same version.
const sessionFormatVersion = 9;

/// What ChemKova reopens with: the drawing, its undo history and its file,
/// how warnings are shown, the part of the page in view, and what the
/// window's Presenting and Recording panel sets. Unsaved changes are kept
/// too, so closing ChemKova loses nothing.
final class Session {
  Session({
    required this.history,
    required this.historyIndex,
    required this.savedIndex,
    required this.path,
    required this.importedFrom,
    required this.baseName,
    required this.warningDisplay,
    this.view = const CanvasView(),
    this.groupDefinitions = const [],
    this.recording,
  }) {
    RangeError.checkValidIndex(historyIndex, history, 'historyIndex');
    if (savedIndex case final saved?) {
      RangeError.checkValidIndex(saved, history, 'savedIndex');
    }
  }

  /// Oldest first, as `Editor.history` gives it.
  final List<Document> history;
  final int historyIndex;

  /// The entry of [history] that matches the drawing's file, or null if none
  /// does, such as after undoing past a save and drawing something else.
  final int? savedIndex;

  final String? path;
  final String? importedFrom;
  final String baseName;
  final WarningDisplay warningDisplay;
  final CanvasView view;

  /// The definitions of custom groups its drawings carry, each label once,
  /// read only so a library that lost them can add them back.
  final List<GroupDefinition> groupDefinitions;

  /// Null for a session written before the panel, which takes what the
  /// settings held instead.
  final RecordingSetup? recording;

  /// An empty drawing with no file and nothing to undo or redo, as in a
  /// newly started ChemKova, so there is nothing worth reopening.
  bool get isBlank =>
      history.length == 1 &&
      history.single.isEmpty &&
      path == null &&
      importedFrom == null;

  // The names of WarningDisplay values are written into the session, so
  // renaming them resets the setting once.
  //
  // The session is written after every change with the whole undo history
  // in it, which grows with every step, so each drawing's JSON is kept
  // once it's written ([_encoded]) and only the new ones are worked out.
  String encode() {
    final before = jsonEncode({
      'format': 'chemkova-session',
      'version': sessionFormatVersion,
    });
    final after = jsonEncode({
      'historyIndex': historyIndex,
      'savedIndex': ?savedIndex,
      'path': ?path,
      'importedFrom': ?importedFrom,
      'baseName': baseName,
      'warnings': warningDisplay.name,
      // Older versions ignore it, so it needs no new version.
      'view': view.toJson(),
      // Older versions ignore it too.
      if (recording case final recording?) 'recording': recording.toJson(),
    });
    return '${before.substring(0, before.length - 1)},'
        '"history":[${history.map(_encoded).join(',')}],'
        '${after.substring(1)}';
  }

  /// [document] as JSON, kept for it. Drawings carry the definitions of
  /// the custom groups they use, so it's written afresh once those change.
  static String _encoded(Document document) {
    if (_documents[document] case (:final groups, :final json)
        when groups == groupsVersion) {
      return json;
    }
    final json = jsonEncode(chemKovaDocumentToJson(document));
    _documents[document] = (groups: groupsVersion, json: json);
    return json;
  }

  static final _documents = Expando<({int groups, String json})>();

  /// Throws a [FormatException] if [text] isn't a session, is damaged, or was
  /// written by a newer version of ChemKova.
  static Session decode(String text) {
    final Object? document;
    try {
      document = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Not a ChemKova session');
    }
    if (document is! Map<String, Object?> ||
        document['format'] != 'chemkova-session') {
      throw const FormatException('Not a ChemKova session');
    }
    final version = _field<int>(document, 'version');
    if (version > sessionFormatVersion) {
      throw FormatException(
        'It needs a newer version of ChemKova (session version $version)',
      );
    }
    if (version < 1) throw FormatException('Unknown session version $version');

    try {
      final entries = _field<List<Object?>>(document, 'history');
      final definitions = <String, GroupDefinition>{};
      if (version >= 3) {
        for (final entry in entries) {
          for (final definition in chemKovaGroupDefinitionsFromJson(
            entry,
            version: version,
          )) {
            definitions.putIfAbsent(definition.label, () => definition);
          }
        }
      }
      final historyIndex = _field<int>(document, 'historyIndex');
      final savedIndex = _field<int?>(document, 'savedIndex');
      // An undo step that can't be read is left out rather than losing
      // the drawing with it; only the drawing itself must be readable.
      final history = <Document>[];
      final kept = <int, int>{};
      for (final (i, entry) in entries.indexed) {
        try {
          history.add(
            // Before version 3, each entry was a molecule on its own.
            version < 3
                ? Document(
                    molecule: chemKovaMoleculeFromJson(entry, version: version),
                  )
                : chemKovaDocumentFromJson(entry, version: version),
          );
          kept[i] = history.length - 1;
        } on FormatException {
          if (i == historyIndex) rethrow;
        }
      }
      return Session(
        history: history,
        historyIndex:
            kept[historyIndex] ??
            (throw RangeError.index(historyIndex, entries, 'historyIndex')),
        savedIndex:
            savedIndex == null || savedIndex < 0 || savedIndex >= entries.length
            ? savedIndex
            : kept[savedIndex],
        path: _field<String?>(document, 'path'),
        importedFrom: _field<String?>(document, 'importedFrom'),
        baseName: _field<String>(document, 'baseName'),
        warningDisplay:
            WarningDisplay.values.asNameMap()[document['warnings']] ??
            WarningDisplay.compact,
        view: CanvasView.fromJson(document['view']),
        groupDefinitions: definitions.values.toList(),
        recording: document.containsKey('recording')
            ? RecordingSetup.fromJson(document['recording'])
            : null,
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

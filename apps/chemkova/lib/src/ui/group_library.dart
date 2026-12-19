// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:chemkova_core/chemkova_core.dart';

import '../editor/custom_groups.dart';
import 'file_names.dart';
import 'template_library.dart';

/// A group of the user's own, a `.chemkova` file in the library's Groups
/// folder.
final class CustomGroup {
  const CustomGroup({
    required this.path,
    required this.pathInGroups,
    required this.label,
    this.backwards,
    this.document,
    this.group,
    this.problem,
    this.importedFrom,
    this.note,
  });

  final String path;

  /// Where it lies inside the Groups folder, such as
  /// `Protecting/Fmoc.chemkova`.
  final String pathInGroups;

  /// As saved in the file, or its file name for one made by hand.
  final String label;
  final String? backwards;

  /// Null if the file can't be read.
  final Document? document;

  /// What the label reads as, or null when it can't be used, as [problem]
  /// says.
  final Abbreviation? group;
  final String? problem;

  /// The name of the drawing it was added from, until the Library dialog
  /// has shown it as new.
  final String? importedFrom;

  /// Why it isn't used, when that's no problem, such as a later ChemKova
  /// knowing the same group.
  final String? note;
}

/// Reads the Groups folder of a library, every `.chemkova` file at any
/// depth, as molfiles can't mark an attachment point.
final class GroupLibrary {
  static const folderName = 'Groups';

  static Directory groupsFolder(Directory library) =>
      Directory('${library.path}${Platform.pathSeparator}$folderName');

  final _read = <String, ({DateTime modified, String text})>{};

  /// The files of the last scan with when each was changed, and the groups
  /// they gave, which the next scan gives again while the files are the
  /// same, as every return to the window scans.
  List<(String, DateTime)>? _scanned;
  List<CustomGroup> _groups = const [];

  /// Whether the last [scan] found the files as the one before did, and so
  /// gave the same groups.
  bool get unchanged => _unchanged;
  var _unchanged = false;

  /// The groups in alphabetical order of their paths, ignoring case. A
  /// group whose label ChemKova reads already, or that an earlier file
  /// took, can't be used, nor can one without exactly one attachment point.
  Future<List<CustomGroup>> scan(Directory library) async {
    final folder = groupsFolder(library);
    final groups = <CustomGroup>[];
    final seen = <String>{};
    final labels = <String>[];
    if (await folder.exists()) {
      final files = await folder
          .list(recursive: true, followLinks: false)
          .where((entry) => entry is File && _isGroupFile(entry.path))
          .cast<File>()
          .toList();
      String inside(File file) => file.path
          .substring(folder.path.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
      files.sort(
        (a, b) => inside(a).toLowerCase().compareTo(inside(b).toLowerCase()),
      );
      final found = await _stamps(files);
      _unchanged = found != null && _sameStamps(found, _scanned);
      if (_unchanged) return _groups;
      _scanned = found;
      for (final file in files) {
        seen.add(file.path);
        final group = await _group(file, inside(file), labels);
        if (group.group != null) {
          labels.add(group.label);
          if (group.backwards case final backwards?) labels.add(backwards);
        }
        groups.add(group);
      }
    } else {
      _unchanged = false;
      _scanned = null;
    }
    _read.removeWhere((path, _) => !seen.contains(path));
    return _groups = groups;
  }

  /// When each of [files] was changed, or null if one can't be asked.
  static Future<List<(String, DateTime)>?> _stamps(List<File> files) async {
    try {
      return [for (final file in files) (file.path, await file.lastModified())];
    } on FileSystemException {
      return null;
    }
  }

  static bool _sameStamps(
    List<(String, DateTime)> found,
    List<(String, DateTime)>? before,
  ) {
    if (before == null || found.length != before.length) return false;
    for (var i = 0; i < found.length; i++) {
      if (found[i] != before[i]) return false;
    }
    return true;
  }

  static bool _isGroupFile(String path) =>
      path.toLowerCase().endsWith('.chemkova');

  Future<CustomGroup> _group(
    File file,
    String pathInGroups,
    List<String> taken,
  ) async {
    final name = pathInGroups.substring(pathInGroups.lastIndexOf('/') + 1);
    final stem = name.substring(0, name.lastIndexOf('.'));
    CustomGroup unusable(String problem, {GroupSpelling? spelling}) =>
        CustomGroup(
          path: file.path,
          pathInGroups: pathInGroups,
          label: spelling?.label ?? stem,
          backwards: spelling?.backwards,
          problem: problem,
        );
    final String text;
    try {
      final modified = await file.lastModified();
      text = switch (_read[file.path]) {
        final known? when known.modified == modified => known.text,
        _ => await file.readAsString(),
      };
      _read[file.path] = (modified: modified, text: text);
    } on FileSystemException catch (error) {
      return unusable(reasonOf(error));
    }
    final spelling =
        readChemKovaGroupSpelling(text) ?? (label: stem, backwards: null);
    final importedFrom = switch (_json(text)) {
      {_importedFromKey: final String from} => from,
      _ => null,
    };
    final Document document;
    try {
      document = readChemKovaFile(text);
    } on FormatException catch (error) {
      return unusable(error.message, spelling: spelling);
    }
    if (drawnGroupProblem(document.molecule) == null) {
      if (_builtInNow(file, pathInGroups, spelling, document, importedFrom)
          case final superseded?) {
        return superseded;
      }
    }
    final problem =
        drawnGroupProblem(document.molecule) ??
        groupLabelProblem(spelling.label, taken: taken) ??
        switch (spelling.backwards) {
          final backwards? when backwards != spelling.label =>
            groupLabelProblem(backwards, taken: [...taken, spelling.label]),
          _ => null,
        };
    return CustomGroup(
      path: file.path,
      pathInGroups: pathInGroups,
      label: spelling.label,
      backwards: spelling.backwards,
      document: document,
      group: problem == null
          ? drawnGroup(spelling.label, spelling.backwards, document.molecule)
          : null,
      problem: problem,
      importedFrom: importedFrom,
    );
  }

  /// A group whose label ChemKova reads as a built-in group, as a later
  /// version may add one, or a file made by hand may take one: one
  /// that's the same drops out quietly, with a grey note, and its file is
  /// kept, as it's the user's; one that differs says so in orange, and
  /// drawings with the user's, which carry its definition, ask what to do
  /// when they're opened. Null for any other label.
  static CustomGroup? _builtInNow(
    File file,
    String pathInGroups,
    GroupSpelling spelling,
    Document document,
    String? importedFrom,
  ) {
    final builtIn = findBuiltInAbbreviation(spelling.label);
    if (builtIn == null) return null;
    final label = spelling.label;
    final same = definesSame((
      label: label,
      backwards: spelling.backwards,
      drawing: document.molecule,
    ), builtIn);
    return CustomGroup(
      path: file.path,
      pathInGroups: pathInGroups,
      label: label,
      backwards: spelling.backwards,
      document: document,
      importedFrom: importedFrom,
      note: same
          ? 'ChemKova knows $label already, so this file isn\'t needed.'
          : null,
      problem: same
          ? null
          : 'ChemKova reads $label differently. Drawings with yours ask '
                'what to do when they\'re opened.',
    );
  }

  /// Written into a group's file beside its label while it's new.
  static const _importedFromKey = 'groupImportedFrom';

  static Object? _json(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  /// A file for a new group called [label] in the Groups folder, named
  /// after it, with a number added if that name is taken.
  static Future<File> newFile(Directory library, String label) async {
    final folder = groupsFolder(library).path;
    final separator = Platform.pathSeparator;
    final name = _fileStem(label);
    var file = File('$folder$separator$name.chemkova');
    for (var n = 2; await file.exists(); n++) {
      file = File('$folder$separator$name $n.chemkova');
    }
    return file;
  }

  /// [group]'s file name when it isn't named after its label, such as
  /// after renaming it in a file manager, which doesn't rename the group,
  /// as the label saved inside counts; null when it is.
  static String? otherFileName(CustomGroup group) {
    final separator = Platform.pathSeparator;
    final name = group.path.substring(group.path.lastIndexOf(separator) + 1);
    final stem = name.substring(0, name.lastIndexOf('.'));
    return stem == _fileStem(group.label) ? null : name;
  }

  static String _fileStem(String label) {
    final name = groupFileName(label);
    return TemplateLibrary.nameProblem(name) == null ? name : '$name group';
  }

  /// Writes [spelling] into [group]'s file, keeping its drawing, which must
  /// have been read. A file named after the old label is renamed after the
  /// new one, unless another file has that name.
  static Future<void> relabel(CustomGroup group, GroupSpelling spelling) async {
    final file = File(group.path);
    final separator = Platform.pathSeparator;
    final name = group.path.substring(group.path.lastIndexOf(separator) + 1);
    final stem = name.substring(0, name.lastIndexOf('.'));
    await writeWholeText(
      file.path,
      writeChemKovaFile(group.document!, group: spelling),
    );
    if (stem != _fileStem(group.label)) return;
    final renamed = File(
      '${file.parent.path}$separator${_fileStem(spelling.label)}.chemkova',
    );
    if (renamed.path == file.path) return;
    if (renamed.path.toLowerCase() != file.path.toLowerCase() &&
        await renamed.exists()) {
      return;
    }
    await file.rename(renamed.path);
  }

  static Future<void> delete(CustomGroup group) => File(group.path).delete();

  /// Writes [group], with its attachment point, as a `.chemkova` file at
  /// [file], its label beside the drawing, and the name of the drawing it
  /// was [importedFrom], if any.
  static Future<void> save(
    File file,
    Molecule group,
    GroupSpelling spelling, {
    String? importedFrom,
  }) async {
    var text = writeChemKovaFile(Document(molecule: group), group: spelling);
    if (importedFrom != null) {
      text = _withJson(text, (json) => json[_importedFromKey] = importedFrom);
    }
    await file.parent.create(recursive: true);
    await writeWholeText(file.path, text);
  }

  static String _withJson(
    String text,
    void Function(Map<String, Object?> json) change,
  ) {
    final json = jsonDecode(text) as Map<String, Object?>;
    change(json);
    return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
  }

  /// Adds the groups [definitions] define that the library doesn't know
  /// yet, such as those of a drawing opened or pasted, marked as coming
  /// from [source]. A definition whose label the library reads already is
  /// left out: as the same group it changes nothing, and otherwise the
  /// label keeps its meaning. So are those with a label ChemKova couldn't
  /// save, or a drawing that makes no group. Returns whether any was added.
  static Future<bool> import(
    Directory library,
    List<GroupDefinition> definitions,
    String source,
  ) async {
    var added = false;
    final taken = <String>[];
    for (final definition in definitions) {
      final labels = [definition.label, ?definition.backwards];
      if (labels.any(
            (label) =>
                findLibraryAbbreviation(label) != null ||
                tableSpellingIgnoringCase(label) != null,
          ) ||
          drawnGroupProblem(definition.drawing) != null ||
          groupLabelProblem(definition.label, taken: taken) != null ||
          (definition.backwards != null &&
              groupLabelProblem(
                    definition.backwards!,
                    taken: [...taken, definition.label],
                  ) !=
                  null)) {
        continue;
      }
      final file = await newFile(library, definition.label);
      await save(file, definition.drawing, (
        label: definition.label,
        backwards: definition.backwards,
      ), importedFrom: source);
      taken.addAll(labels);
      added = true;
    }
    return added;
  }

  /// Takes the mark of new groups off, once the Library dialog has shown
  /// them.
  static Future<void> markSeen(Iterable<CustomGroup> groups) async {
    for (final group in groups) {
      if (group.importedFrom == null) continue;
      final file = File(group.path);
      await writeWholeText(
        file.path,
        _withJson(
          await file.readAsString(),
          (json) => json.remove(_importedFromKey),
        ),
      );
    }
  }
}

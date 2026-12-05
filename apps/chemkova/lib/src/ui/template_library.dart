// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova_core/chemkova_core.dart'
    show Document, writeChemKovaFile;

import '../editor/drawing.dart' show SpanWidth;
import '../editor/file_format.dart';

/// A drawing in the library's Templates folder, placed as it was saved.
final class CustomTemplate {
  const CustomTemplate({
    required this.path,
    required this.name,
    required this.pathInSection,
    required this.pathInTemplates,
    this.document,
    this.error,
  });

  final String path;

  /// The file name without its extension.
  final String name;

  /// Where it lies inside its section's folder, such as `Acids/HCl.mol`, to
  /// tell apart files of the same name.
  final String pathInSection;

  /// Where it lies inside the Templates folder, such as
  /// `Reagents/Acids/HCl.mol`, which number keys name it by.
  final String pathInTemplates;

  /// Null if the file can't be read, as [error] says.
  final Document? document;
  final String? error;
}

/// The templates directly in the Templates folder, or in one of its
/// subfolders with every file below it, as subfolders deeper down only
/// keep files tidy and make no sections of their own.
final class TemplateSection {
  const TemplateSection(this.folderName, this.templates);

  /// Null for the Templates folder itself.
  final String? folderName;
  final List<CustomTemplate> templates;

  String get title => switch (folderName) {
    final name? => '$name – Custom',
    null => 'Custom',
  };

  /// For the setting that keeps sections closed.
  String get id => switch (folderName) {
    final name? => 'custom/$name',
    null => 'custom',
  };
}

/// Reads the Templates folder of a library, again only for files that
/// changed, as every window reads it each time it gets the focus.
final class TemplateLibrary {
  TemplateLibrary(this.widthOf);

  static const folderName = 'Templates';

  final SpanWidth widthOf;
  final _read = <String, ({DateTime modified, CustomTemplate template})>{};

  static Directory templatesFolder(Directory library) =>
      Directory('${library.path}${Platform.pathSeparator}$folderName');

  /// The subfolders of the Templates folder, which are sections of their
  /// own, in alphabetical order, or none if it doesn't exist yet.
  static Future<List<String>> subfolders(Directory library) async {
    final folder = templatesFolder(library);
    if (!await folder.exists()) return const [];
    final entries = await _sorted(folder.list(followLinks: false));
    return [
      for (final entry in entries.whereType<Directory>())
        _lastPart(entry.path),
    ];
  }

  /// Where a template called [name] goes, in [subfolder] of the Templates
  /// folder, or directly in it for null.
  static File fileFor(Directory library, String? subfolder, String name) {
    final separator = Platform.pathSeparator;
    final folder = templatesFolder(library).path;
    final inside = subfolder == null ? '' : '$subfolder$separator';
    return File('$folder$separator$inside$name.chemkova');
  }

  /// Writes [document] as a `.chemkova` file at [file], making its folders.
  /// Throws a [FileSystemException] if it can't.
  static Future<void> save(File file, Document document) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(writeChemKovaFile(document), flush: true);
  }

  /// Why [name] can't name a template's file or subfolder, or null if it
  /// can. Windows allows the fewest names, and a library on a network drive
  /// may be opened from Windows too, so its rules count everywhere.
  static String? nameProblem(String name) {
    if (name.trim().isEmpty) return 'Give it a name.';
    if (name.contains(_forbidden)) {
      return 'A name can\'t contain < > : " / \\ | ? or *.';
    }
    if (name != name.trim() || name.endsWith('.')) {
      return 'A name can\'t start or end with a space, or end with a dot.';
    }
    final stem = name.split('.').first.toUpperCase();
    if (_reserved.hasMatch(stem)) {
      return 'Windows doesn\'t allow $name as a name.';
    }
    return null;
  }

  static final _forbidden = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
  static final _reserved = RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$');

  /// The Custom section first, even when empty, then the subfolders' in
  /// alphabetical order. Files ChemKova can't open are left out. A folder
  /// that doesn't exist yet has no templates.
  Future<List<TemplateSection>> scan(Directory library) async {
    final folder = templatesFolder(library);
    final top = <CustomTemplate>[];
    final sections = <TemplateSection>[];
    final seen = <String>{};
    if (await folder.exists()) {
      final entries = await _sorted(folder.list(followLinks: false));
      for (final entry in entries) {
        if (entry is File) {
          if (await _template(entry, folder, folder, seen)
              case final template?) {
            top.add(template);
          }
        } else if (entry is Directory) {
          final templates = <CustomTemplate>[];
          await for (final file in _filesBelow(entry)) {
            if (await _template(file, entry, folder, seen)
                case final template?) {
              templates.add(template);
            }
          }
          if (templates.isNotEmpty) {
            sections.add(TemplateSection(_lastPart(entry.path), templates));
          }
        }
      }
    }
    _read.removeWhere((path, _) => !seen.contains(path));
    return [TemplateSection(null, top), ...sections];
  }

  /// Every file in [folder] and its subfolders, each folder's files before
  /// its subfolders', in alphabetical order.
  Stream<File> _filesBelow(Directory folder) async* {
    final entries = await _sorted(folder.list(followLinks: false));
    for (final entry in entries.whereType<File>()) {
      yield entry;
    }
    for (final entry in entries.whereType<Directory>()) {
      yield* _filesBelow(entry);
    }
  }

  static Future<List<FileSystemEntity>> _sorted(
    Stream<FileSystemEntity> entries,
  ) async {
    final list = await entries.toList();
    return list..sort(
      (a, b) => _lastPart(
        a.path,
      ).toLowerCase().compareTo(_lastPart(b.path).toLowerCase()),
    );
  }

  Future<CustomTemplate?> _template(
    File file,
    Directory section,
    Directory templates,
    Set<String> seen,
  ) async {
    final format = FileFormat.forPath(file.path);
    if (format == null) return null;
    seen.add(file.path);
    final DateTime modified;
    try {
      modified = await file.lastModified();
    } on FileSystemException {
      return null;
    }
    if (_read[file.path] case final known? when known.modified == modified) {
      return known.template;
    }
    final name = _lastPart(file.path);
    final (document, error) = await _document(file, format);
    final template = CustomTemplate(
      path: file.path,
      name: name.substring(0, name.lastIndexOf('.')),
      pathInSection: _inside(section, file),
      pathInTemplates: _inside(templates, file),
      document: document,
      error: error,
    );
    _read[file.path] = (modified: modified, template: template);
    return template;
  }

  /// Where [file] lies inside [folder], with `/` between folders.
  static String _inside(Directory folder, File file) => file.path
      .substring(folder.path.length + 1)
      .replaceAll(Platform.pathSeparator, '/');

  /// The custom template that [pathInTemplates] names, if it's still there.
  static CustomTemplate? find(
    List<TemplateSection> sections,
    String pathInTemplates,
  ) {
    for (final section in sections) {
      for (final template in section.templates) {
        if (template.pathInTemplates == pathInTemplates) return template;
      }
    }
    return null;
  }

  /// The drawing in [file], or why it can't be placed.
  Future<(Document?, String?)> _document(File file, FileFormat format) async {
    try {
      final document = format.read(
        await file.readAsString(),
        widthOf: widthOf,
      );
      return document.isEmpty
          ? (null, 'The drawing is empty.')
          : (document, null);
    } on FormatException catch (error) {
      return (null, error.message);
    } on FileSystemException catch (error) {
      return (null, (error.osError?.message ?? error.message).trim());
    }
  }

  static String _lastPart(String path) =>
      path.substring(path.lastIndexOf(Platform.pathSeparator) + 1);
}

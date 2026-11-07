import 'dart:io';

import 'package:covalence_core/covalence_core.dart' show Molecule;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../editor/editor.dart';
import '../editor/file_format.dart';
import 'drawing_canvas.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  static final _openTypes = [
    XTypeGroup(
      label: 'Covalence drawings and molfiles',
      extensions: [for (final format in FileFormat.values) format.extension],
    ),
    for (final format in FileFormat.values) _typeGroup(format),
  ];

  static XTypeGroup _typeGroup(FileFormat format) =>
      XTypeGroup(label: format.label, extensions: [format.extension]);

  final _editor = Editor();

  /// The `.covalence` file the drawing is saved in, or null until it has one.
  /// Opening another format leaves it null, so Save never overwrites a file
  /// in a format that loses information.
  String? _path;

  /// Names the drawing while it has no `.covalence` file, and suggests names
  /// for saving and exporting.
  String _baseName = 'Untitled';

  /// The file an unsaved drawing was opened from, in a format Covalence
  /// doesn't save, such as a molfile.
  String? _importedFrom;
  late Molecule _savedMolecule = _editor.molecule;

  /// Every edit creates a new immutable molecule, so any change since the last
  /// save shows up as a different object.
  bool get _hasUnsavedChanges => !identical(_editor.molecule, _savedMolecule);

  String get _fileName => switch ((_path, _importedFrom)) {
    (final path?, _) => _nameOf(path),
    (null, final imported?) => '$imported (imported, not saved)',
    (null, null) => '$_baseName.${FileFormat.covalence.extension}',
  };

  void _show(
    Molecule molecule, {
    String? path,
    String? importedFrom,
    required String baseName,
  }) {
    setState(() {
      _editor.load(molecule);
      _savedMolecule = molecule;
      _path = path;
      _importedFrom = importedFrom;
      _baseName = baseName;
    });
  }

  Future<void> _new() async {
    if (await _confirmDiscard()) _show(Molecule(), baseName: 'Untitled');
  }

  Future<void> _open() async {
    if (!await _confirmDiscard()) return;
    final file = await openFile(acceptedTypeGroups: _openTypes);
    if (file == null) return;
    final format = FileFormat.forPath(file.path);
    if (format == null) {
      _showMessage('Covalence can\'t open ${file.name}.');
      return;
    }
    try {
      _show(
        format.read(await file.readAsString()),
        path: format == FileFormat.covalence ? file.path : null,
        importedFrom: format == FileFormat.covalence ? null : file.name,
        baseName: _withoutExtension(file.name),
      );
    } on FormatException catch (error) {
      _showMessage('Couldn\'t open ${file.name}: ${error.message}');
    } on FileSystemException catch (error) {
      _showMessage('Couldn\'t open ${file.name}: ${error.message}');
    }
  }

  Future<void> _save() async {
    final path = _path;
    if (path == null) return _saveAs();
    await _saveTo(path);
  }

  Future<void> _saveAs() async {
    final path = await _askForPath(FileFormat.covalence, 'Save');
    if (path != null) await _saveTo(path);
  }

  Future<void> _saveTo(String path) async {
    final molecule = _editor.molecule;
    if (!await _write(path, FileFormat.covalence, molecule)) return;
    setState(() {
      _path = path;
      _importedFrom = null;
      _baseName = _withoutExtension(_nameOf(path));
      _savedMolecule = molecule;
    });
  }

  /// Writes a copy in another format. The drawing keeps its own file and
  /// unsaved changes, because exports can lose information.
  static final _exportFormats = [
    for (final format in FileFormat.values)
      if (format != FileFormat.covalence) format,
  ];

  Future<void> _exportAs() async {
    final format = await showDialog<FileFormat>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Export As'),
        children: [
          for (final format in _exportFormats)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, format),
              child: Text('${format.label} (.${format.extension})'),
            ),
        ],
      ),
    );
    if (format != null) await _export(format);
  }

  Future<void> _export(FileFormat format) async {
    final path = await _askForPath(format, 'Export');
    if (path == null) return;
    await _write(path, format, _editor.molecule);
  }

  Future<String?> _askForPath(FileFormat format, String confirmText) async {
    final location = await getSaveLocation(
      acceptedTypeGroups: [_typeGroup(format)],
      suggestedName: '$_baseName.${format.extension}',
      confirmButtonText: confirmText,
    );
    if (location == null) return null;
    final path = location.path;
    return FileFormat.forPath(path) == format
        ? path
        : '$path.${format.extension}';
  }

  Future<bool> _write(String path, FileFormat format, Molecule molecule) async {
    try {
      await File(path).writeAsString(format.write(molecule));
      return true;
    } on FileSystemException catch (error) {
      _showMessage('Couldn\'t write ${_nameOf(path)}: ${error.message}');
      return false;
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasUnsavedChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        content: Text('$_fileName has changes that haven\'t been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        _newShortcut: _new,
        _openShortcut: _open,
        _saveShortcut: _save,
        _saveAsShortcut: _saveAs,
        _exportShortcut: _exportAs,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Column(
            children: [
              _FileMenuBar(
                fileName: _fileName,
                hasUnsavedChanges: _hasUnsavedChanges,
                onNew: _new,
                onOpen: _open,
                onSave: _save,
                onSaveAs: _saveAs,
                onExportAs: _exportAs,
              ),
              const Divider(height: 1),
              Expanded(
                child: DrawingCanvas(
                  editor: _editor,
                  onChanged: () => setState(() {}),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// The menu only displays these; CallbackShortcuts in EditorScreen handles them.
const _newShortcut = SingleActivator(LogicalKeyboardKey.keyN, control: true);
const _openShortcut = SingleActivator(LogicalKeyboardKey.keyO, control: true);
const _saveShortcut = SingleActivator(LogicalKeyboardKey.keyS, control: true);
const _exportShortcut = SingleActivator(LogicalKeyboardKey.keyE, control: true);
const _saveAsShortcut = SingleActivator(
  LogicalKeyboardKey.keyS,
  control: true,
  shift: true,
);

class _FileMenuBar extends StatelessWidget {
  const _FileMenuBar({
    required this.fileName,
    required this.hasUnsavedChanges,
    required this.onNew,
    required this.onOpen,
    required this.onSave,
    required this.onSaveAs,
    required this.onExportAs,
  });

  final String fileName;
  final bool hasUnsavedChanges;
  final VoidCallback onNew;
  final VoidCallback onOpen;
  final VoidCallback onSave;
  final VoidCallback onSaveAs;
  final VoidCallback onExportAs;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: MenuBar(
            style: const MenuStyle(
              elevation: WidgetStatePropertyAll(0),
              backgroundColor: WidgetStatePropertyAll(Colors.transparent),
            ),
            children: [
              SubmenuButton(
                menuChildren: [
                  MenuItemButton(
                    shortcut: _newShortcut,
                    onPressed: onNew,
                    child: const Text('New'),
                  ),
                  MenuItemButton(
                    shortcut: _openShortcut,
                    onPressed: onOpen,
                    child: const Text('Open…'),
                  ),
                  const Divider(height: 1),
                  MenuItemButton(
                    shortcut: _saveShortcut,
                    onPressed: onSave,
                    child: const Text('Save'),
                  ),
                  MenuItemButton(
                    shortcut: _saveAsShortcut,
                    onPressed: onSaveAs,
                    child: const Text('Save As…'),
                  ),
                  const Divider(height: 1),
                  MenuItemButton(
                    shortcut: _exportShortcut,
                    onPressed: onExportAs,
                    child: const Text('Export As…'),
                  ),
                ],
                child: const Text('File'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(hasUnsavedChanges ? '$fileName •' : fileName),
        ),
      ],
    );
  }
}

String _nameOf(String path) => path.split(RegExp(r'[\\/]')).last;

String _withoutExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

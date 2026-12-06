// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova_core/chemkova_core.dart'
    show Document, GroupSpelling, drawnGroupProblem;
import 'package:material_ui/material_ui.dart';

import '../editor/number_keys.dart' show shownLabel;
import 'copyable_area.dart';
import 'group_library.dart';
import 'save_group_dialog.dart';
import 'template_library.dart';
import 'template_panel.dart';
import 'template_place_dialog.dart';
import 'theme.dart';

/// What Settings → Library… shows: the [library] folder, null when
/// ChemKova keeps no library on this system, its templates and its groups.
typedef LibraryView = ({
  Directory? library,
  bool usesDefault,
  bool readable,
  List<TemplateSection> sections,
  List<CustomGroup> groups,
});

/// Settings → Library…: the library folder, with a way to choose another,
/// and a tab each for the custom templates, to rename, move to another
/// section and delete, and the custom groups, to edit and delete, without
/// a file manager.
class LibraryDialog extends StatefulWidget {
  const LibraryDialog({
    super.key,
    required this.view,
    required this.canChangeFolder,
    required this.keyFor,
    required this.groupKeyFor,
    required this.onChangeFolder,
    required this.onUseDefaultFolder,
    required this.onTemplateMoved,
    required this.onGroupChanged,
    required this.onOpenFolder,
    required this.libraryRead,
    required this.shownLibrary,
  });

  final LibraryView view;
  final bool canChangeFolder;

  /// The number key that places a template, named by its path inside the
  /// Templates folder, if any.
  final int? Function(String pathInTemplates) keyFor;

  /// The number key that writes a group's label over an atom, if any.
  final int? Function(CustomGroup group) groupKeyFor;

  /// Each gives the library as it is afterwards. Choosing a folder keeps
  /// the dialog open, showing the new one, and so does cancelling it.
  final Future<LibraryView> Function() onChangeFolder;
  final Future<LibraryView> Function() onUseDefaultFolder;

  /// After the template at [oldPath] inside the Templates folder moved to
  /// [newPath], or was deleted for null, so number keys follow it.
  final Future<LibraryView> Function(String oldPath, String? newPath)
  onTemplateMoved;

  /// After [group] was given [spelling], or deleted for null, so number
  /// keys follow it.
  final Future<LibraryView> Function(
    CustomGroup group,
    GroupSpelling? spelling,
  )
  onGroupChanged;

  /// Opens the Templates or Groups folder, made if it's missing.
  final void Function(Directory folder) onOpenFolder;

  /// Notifies whenever the window reads the library, whatever made it,
  /// such as getting the focus back after files were changed in a file
  /// manager, so the dialog shows what the panel does, then taken from
  /// [shownLibrary], which reads nothing itself.
  final Listenable libraryRead;
  final Future<LibraryView> Function() shownLibrary;

  @override
  State<LibraryDialog> createState() => _LibraryDialogState();
}

class _LibraryDialogState extends State<LibraryDialog>
    with SingleTickerProviderStateMixin {
  late var _view = widget.view;
  late final _tabs = TabController(length: 2, vsync: this)
    ..addListener(() => setState(() {}));
  @override
  void initState() {
    super.initState();
    widget.libraryRead.addListener(_read);
  }

  void _read() => _show(widget.shownLibrary());

  @override
  void dispose() {
    widget.libraryRead.removeListener(_read);
    _tabs.dispose();
    super.dispose();
  }

  static const _subtle = Color(0xFF666666);

  Future<void> _show(Future<LibraryView> view) async {
    final shown = await view;
    if (mounted) setState(() => _view = shown);
  }

  Future<void> _change(
    CustomTemplate template,
    String failure,
    Future<String?> Function() change,
  ) async {
    final String? newPath;
    try {
      newPath = await change();
    } on FileSystemException catch (error) {
      await _showFileProblem(failure, error);
      return;
    }
    await _show(widget.onTemplateMoved(template.pathInTemplates, newPath));
  }

  Future<void> _showFileProblem(String failure, FileSystemException error) {
    final reason = (error.osError?.message ?? error.message).trim();
    return mounted ? _showProblem(failure, reason) : Future.value();
  }

  /// The labels of the groups besides [group], which it can't take.
  List<String> _takenBesides(CustomGroup group) => [
    for (final other in _view.groups)
      if (other != group && other.group != null) ...[
        other.label,
        ?other.backwards,
      ],
  ];

  Future<void> _edit(CustomGroup group) async {
    final spelling = await showDialog<GroupSpelling>(
      context: context,
      builder: (context) => SaveGroupDialog(
        title: 'Edit ${group.label}',
        action: 'Save',
        spelling: (label: group.label, backwards: group.backwards),
        taken: _takenBesides(group),
        note:
            'Drawings with the old label read it as unknown text once it '
            'changes.',
      ),
    );
    if (spelling == null) return;
    try {
      await GroupLibrary.relabel(group, spelling);
    } on FileSystemException catch (error) {
      await _showFileProblem('Couldn\'t change ${group.label}', error);
      return;
    }
    await _show(widget.onGroupChanged(group, spelling));
  }

  Future<void> _deleteGroup(CustomGroup group) async {
    final key = widget.groupKeyFor(group);
    final delete = await _confirmDelete(group.label, [
      'Its file is deleted for good: ${group.path}',
      'Drawings with it read ${group.label} as unknown text.',
      if (key != null) 'Key $key will write nothing over an atom.',
    ]);
    if (!delete) return;
    try {
      await GroupLibrary.delete(group);
    } on FileSystemException catch (error) {
      await _showFileProblem('Couldn\'t delete ${group.label}', error);
      return;
    }
    await _show(widget.onGroupChanged(group, null));
  }

  Future<bool> _confirmDelete(String name, List<String> consequences) async {
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: CopyableArea(child: Text('Delete $name?')),
        content: CopyableArea(child: Text(consequences.join('\n\n'))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return delete ?? false;
  }

  Future<void> _showProblem(String title, String reason) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: CopyableArea(child: Text(title)),
      content: CopyableArea(child: Text(reason)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  static String? _subfolderOf(CustomTemplate template) {
    final path = template.pathInTemplates;
    final slash = path.indexOf('/');
    return slash < 0 ? null : path.substring(0, slash);
  }

  Future<void> _rename(CustomTemplate template) async {
    final place = (name: template.name, subfolder: _subfolderOf(template));
    final chosen = await showDialog<TemplatePlace>(
      context: context,
      builder: (context) => TemplatePlaceDialog(
        title: 'Rename ${template.name}',
        action: 'Rename',
        place: place,
        unchanged: place,
      ),
    );
    if (chosen == null) return;
    await _change(
      template,
      'Couldn\'t rename ${template.name}',
      () => TemplateLibrary.rename(_library, template, chosen.name),
    );
  }

  Future<void> _move(CustomTemplate template) async {
    List<String> subfolders;
    try {
      subfolders = await TemplateLibrary.subfolders(_library);
    } on FileSystemException {
      subfolders = const [];
    }
    if (!mounted) return;
    final place = (name: template.name, subfolder: _subfolderOf(template));
    final chosen = await showDialog<TemplatePlace>(
      context: context,
      builder: (context) => TemplatePlaceDialog(
        title: 'Move ${template.name} to Section',
        action: 'Move',
        place: place,
        subfolders: subfolders,
        asksName: false,
        // One deeper down in its section's folder can still go to the top
        // of it.
        unchanged: template.pathInSection.contains('/') ? null : place,
      ),
    );
    if (chosen == null) return;
    await _change(
      template,
      'Couldn\'t move ${template.name}',
      () => TemplateLibrary.move(_library, template, chosen.subfolder),
    );
  }

  Future<void> _delete(CustomTemplate template) async {
    final key = widget.keyFor(template.pathInTemplates);
    final delete = await _confirmDelete(template.name, [
      'Its file is deleted for good: ${template.path}',
      if (key != null) 'Key $key will place nothing.',
    ]);
    if (!delete) return;
    await _change(template, 'Couldn\'t delete ${template.name}', () async {
      await TemplateLibrary.delete(_library, template);
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final library = _view.library;
    return AlertDialog(
      title: const Text('Library'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: library == null
                ? const [Text('ChemKova keeps no library on this system yet.')]
                : [
                    ..._folder(library),
                    if (_view.readable) ...[
                      const SizedBox(height: 12),
                      TabBar(
                        controller: _tabs,
                        tabs: const [
                          Tab(text: 'Templates'),
                          Tab(text: 'Groups'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...switch (_tabs.index) {
                        0 => _templates(library),
                        _ => _groups(library),
                      },
                    ],
                  ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  static Widget _heading(String title) =>
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600));

  /// The path with Change… and Use Default on its right, as every button
  /// that changes something in the dialog is on the right.
  List<Widget> _folder(Directory library) => [
    _heading('Folder'),
    const SizedBox(height: 2),
    const CopyableArea(
      child: Text(
        'The library holds your templates in its Templates folder and '
        'your groups in its Groups folder.',
        style: TextStyle(color: _subtle),
      ),
    ),
    const SizedBox(height: 4),
    Row(
      children: [
        Expanded(
          child: CopyableArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(library.path),
                if (!_view.readable) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'ChemKova can\'t read this folder, so there are no '
                    'custom templates or groups.',
                    style: TextStyle(color: warningText),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (!_view.usesDefault)
          TextButton(
            onPressed: () => _show(widget.onUseDefaultFolder()),
            child: const Text('Use Default'),
          ),
        if (widget.canChangeFolder)
          TextButton(
            onPressed: () => _show(widget.onChangeFolder()),
            child: const Text('Change…'),
          ),
      ],
    ),
  ];

  /// A tab's explanation, with Open Folder after it, which closes the
  /// Library, as the folder takes over.
  Widget _about(String text, Directory folder) => Row(
    children: [
      Expanded(
        child: CopyableArea(
          child: Text(text, style: const TextStyle(color: _subtle)),
        ),
      ),
      const SizedBox(width: 8),
      TextButton(
        onPressed: () {
          Navigator.pop(context);
          widget.onOpenFolder(folder);
        },
        child: const Text('Open Folder'),
      ),
    ],
  );

  List<Widget> _templates(Directory library) {
    final sections = [
      for (final section in _view.sections)
        if (section.templates.isNotEmpty) section,
    ];
    return [
      _about(
        sections.isEmpty
            ? 'No custom templates yet. Drawings saved with Save as '
                  'Template…, or put in the Templates folder, show up here.'
            : 'The custom templates in the Templates panel, by section.',
        TemplateLibrary.templatesFolder(library),
      ),
      for (final section in sections) ...[
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(
            section.title,
            style: const TextStyle(fontSize: 12, color: _subtle),
          ),
        ),
        for (final template in section.templates) _row(template),
      ],
    ];
  }

  List<Widget> _groups(Directory library) => [
    _about(
      _view.groups.isEmpty
          ? 'No custom groups yet. Parts of structures saved with Save as '
                'Group…, or drawings with one attachment point put in the '
                'Groups folder, show up here.'
          : 'Your own groups, read as labels like those ChemKova knows.',
      GroupLibrary.groupsFolder(library),
    ),
    const SizedBox(height: 8),
    for (final group in _view.groups) _groupRow(group),
  ];

  /// Only asked for while there is one, as templates are only listed then.
  Directory get _library => _view.library!;

  static final _rowButton = TextButton.styleFrom(
    visualDensity: VisualDensity.compact,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    minimumSize: Size.zero,
  );

  /// A picture, a name with a grey or orange line below it, the number key
  /// that places it, if any, and [buttons].
  static Widget _itemRow({
    required Document? document,
    required String name,
    required String? note,
    required bool problem,
    required int? key,
    required List<Widget> buttons,
    bool faded = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        _faded(
          faded,
          SizedBox(
            width: 80,
            height: 40,
            child: switch (document) {
              final document? => Padding(
                padding: const EdgeInsets.all(4),
                child: TemplatePicture(document),
              ),
              null => const Icon(
                Icons.broken_image_outlined,
                size: 20,
                color: _subtle,
              ),
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: CopyableArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _faded(
                  faded,
                  Text(name, overflow: TextOverflow.ellipsis),
                ),
                // Wrapped rather than cut short, as it says why a file
                // isn't used.
                if (note != null)
                  Text(
                    note,
                    style: TextStyle(
                      fontSize: 12,
                      color: problem ? warningText : _subtle,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (key != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('Key $key', style: const TextStyle(color: _subtle)),
          ),
        ...buttons,
      ],
    ),
  );

  /// Only the picture and the name, so the note stays readable and the
  /// buttons don't look greyed out, as they still work.
  static Widget _faded(bool faded, Widget child) =>
      faded ? Opacity(opacity: 0.5, child: child) : child;

  Widget _row(CustomTemplate template) => _itemRow(
    document: template.document,
    name: template.name,
    note:
        template.error ??
        (template.pathInSection.contains('/') ? template.pathInSection : null),
    problem: template.error != null,
    key: widget.keyFor(template.pathInTemplates),
    buttons: [
      TextButton(
        onPressed: () => _rename(template),
        style: _rowButton,
        child: const Text('Rename…'),
      ),
      TextButton(
        onPressed: () => _move(template),
        style: _rowButton,
        child: const Text('Move…'),
      ),
      TextButton(
        onPressed: () => _delete(template),
        style: _rowButton,
        child: const Text('Delete'),
      ),
    ],
  );

  /// Greyed out with what's wrong in orange when it can't be used. Edit…
  /// needs a drawing that makes a group, as it changes only the label.
  Widget _groupRow(CustomGroup group) {
    final editable =
        group.document != null &&
        drawnGroupProblem(group.document!.molecule) == null;
    final notes = [
      ?group.note,
      if (GroupLibrary.otherFileName(group) case final name?)
        'File name: $name',
      if (group.importedFrom case final from?) 'New, from $from',
      if (group.backwards case final backwards?)
        'Written backwards: ${shownLabel(backwards)}',
    ];
    return _itemRow(
      faded: group.group == null,
      document: group.document,
      name: shownLabel(group.label),
      note: group.problem ?? (notes.isEmpty ? null : notes.join(' · ')),
      problem: group.problem != null,
      key: group.group == null ? null : widget.groupKeyFor(group),
      buttons: [
        TextButton(
          onPressed: editable ? () => _edit(group) : null,
          style: _rowButton,
          child: const Text('Edit…'),
        ),
        TextButton(
          onPressed: () => _deleteGroup(group),
          style: _rowButton,
          child: const Text('Delete'),
        ),
      ],
    );
  }
}

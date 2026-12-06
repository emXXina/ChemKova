// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'copyable_area.dart';
import 'template_library.dart';
import 'template_panel.dart';
import 'template_place_dialog.dart';
import 'theme.dart';

/// What Settings → Library… shows: the Templates folder of [library],
/// null when ChemKova keeps no library on this system, and its templates.
typedef LibraryView = ({
  Directory? library,
  Directory? templates,
  bool usesDefault,
  bool readable,
  List<TemplateSection> sections,
});

/// Settings → Library…: where templates are read from, with a way to
/// choose another folder, and the custom templates by section, to rename,
/// move to another section and delete without a file manager.
class LibraryDialog extends StatefulWidget {
  const LibraryDialog({
    super.key,
    required this.view,
    required this.canChangeFolder,
    required this.keyFor,
    required this.onChangeFolder,
    required this.onUseDefaultFolder,
    required this.onTemplateMoved,
    required this.onOpenFolder,
  });

  final LibraryView view;
  final bool canChangeFolder;

  /// The number key that places a template, named by its path inside the
  /// Templates folder, if any.
  final int? Function(String pathInTemplates) keyFor;

  /// Each gives the library as it is afterwards. Choosing a folder keeps
  /// the dialog open, showing the new one, and so does cancelling it.
  final Future<LibraryView> Function() onChangeFolder;
  final Future<LibraryView> Function() onUseDefaultFolder;

  /// After the template at [oldPath] inside the Templates folder moved to
  /// [newPath], or was deleted for null, so number keys follow it.
  final Future<LibraryView> Function(String oldPath, String? newPath)
  onTemplateMoved;

  final VoidCallback onOpenFolder;

  @override
  State<LibraryDialog> createState() => _LibraryDialogState();
}

class _LibraryDialogState extends State<LibraryDialog> {
  late var _view = widget.view;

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
      final reason = (error.osError?.message ?? error.message).trim();
      if (mounted) await _showProblem(failure, reason);
      return;
    }
    await _show(widget.onTemplateMoved(template.pathInTemplates, newPath));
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
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: CopyableArea(child: Text('Delete ${template.name}?')),
        content: CopyableArea(
          child: Text(
            [
              'Its file is deleted for good: ${template.path}',
              if (key != null) 'Key $key will place nothing.',
            ].join('\n\n'),
          ),
        ),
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
    if (delete != true) return;
    await _change(template, 'Couldn\'t delete ${template.name}', () async {
      await TemplateLibrary.delete(_library, template);
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final templates = _view.templates;
    return AlertDialog(
      title: const Text('Library'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: templates == null
                ? const [Text('ChemKova keeps no library on this system yet.')]
                : [
                    ..._folder(templates),
                    if (_view.readable) ..._templates(),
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

  List<Widget> _folder(Directory templates) => [
    _heading('Folder'),
    const SizedBox(height: 2),
    CopyableArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Templates are .chemkova files and molfiles in this folder. Each '
            'subfolder is a section of its own in the Templates panel.',
            style: TextStyle(color: _subtle),
          ),
          const SizedBox(height: 8),
          Text(templates.path),
          if (!_view.readable) ...[
            const SizedBox(height: 8),
            const Text(
              'ChemKova can\'t read this folder, so the panel shows no '
              'custom templates.',
              style: TextStyle(color: warningText),
            ),
          ],
        ],
      ),
    ),
    const SizedBox(height: 4),
    Wrap(
      children: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            widget.onOpenFolder();
          },
          child: const Text('Open Folder'),
        ),
        if (widget.canChangeFolder)
          TextButton(
            onPressed: () => _show(widget.onChangeFolder()),
            child: const Text('Change…'),
          ),
        if (!_view.usesDefault)
          TextButton(
            onPressed: () => _show(widget.onUseDefaultFolder()),
            child: const Text('Use Default'),
          ),
      ],
    ),
  ];

  List<Widget> _templates() {
    final sections = [
      for (final section in _view.sections)
        if (section.templates.isNotEmpty) section,
    ];
    return [
      const SizedBox(height: 16),
      _heading('Templates'),
      const SizedBox(height: 2),
      CopyableArea(
        child: Text(
          sections.isEmpty
              ? 'No custom templates yet. Drawings saved with Save as '
                    'Template…, or put in the folder, show up here.'
              : 'The custom templates in the Templates panel, by section.',
          style: const TextStyle(color: _subtle),
        ),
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

  /// Only asked for while there is one, as templates are only listed then.
  Directory get _library => _view.library!;

  Widget _row(CustomTemplate template) {
    final style = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: Size.zero,
    );
    final key = widget.keyFor(template.pathInTemplates);
    final deeper = template.pathInSection.contains('/');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            height: 40,
            child: switch (template.document) {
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
          const SizedBox(width: 12),
          Expanded(
            child: CopyableArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(template.name, overflow: TextOverflow.ellipsis),
                  if (deeper || template.error != null)
                    Text(
                      template.error ?? template.pathInSection,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: template.error == null ? _subtle : warningText,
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
          TextButton(
            onPressed: () => _rename(template),
            style: style,
            child: const Text('Rename…'),
          ),
          TextButton(
            onPressed: () => _move(template),
            style: style,
            child: const Text('Move…'),
          ),
          TextButton(
            onPressed: () => _delete(template),
            style: style,
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

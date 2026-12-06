// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import 'copyable_area.dart';
import 'template_library.dart';

/// Where a template goes: its name, and the subfolder of its section, null
/// for Custom.
typedef TemplatePlace = ({String name, String? subfolder});

/// Asks where a template goes: its name, its section, or both. Save as
/// Template… asks both, and the Library's Rename… and Move to Section…
/// one each, keeping the other.
class TemplatePlaceDialog extends StatefulWidget {
  const TemplatePlaceDialog({
    super.key,
    required this.title,
    required this.action,
    required this.place,
    this.subfolders,
    this.asksName = true,
    this.unchanged,
  });

  final String title;
  final String action;

  /// Filled in at first; a subfolder that no longer exists gives Custom.
  final TemplatePlace place;

  /// The sections to offer, besides Custom and New Subfolder…, or null to
  /// keep the section.
  final List<String>? subfolders;
  final bool asksName;

  /// Where the template already is, so [action] is greyed out there.
  final TemplatePlace? unchanged;

  @override
  State<TemplatePlaceDialog> createState() => _TemplatePlaceDialogState();
}

class _TemplatePlaceDialogState extends State<TemplatePlaceDialog> {
  /// Stand-ins for Custom and New Subfolder… in the section list, which
  /// no folder can be called, as folder names can be neither empty nor hold
  /// control characters.
  static const _custom = '';
  static const _newSubfolder = '\u0000';

  late final _name = TextEditingController(text: widget.place.name)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.place.name.length,
    );
  final _newFolder = TextEditingController();
  late var _section = switch (widget.place.subfolder) {
    final subfolder? when widget.subfolders?.contains(subfolder) ?? false =>
      subfolder,
    _ => _custom,
  };

  @override
  void dispose() {
    _name.dispose();
    _newFolder.dispose();
    super.dispose();
  }

  bool get _asksSection => widget.subfolders != null;

  bool get _makesSubfolder => _section == _newSubfolder;

  TemplatePlace get _chosen => (
    name: widget.asksName ? _name.text : widget.place.name,
    subfolder: !_asksSection
        ? widget.place.subfolder
        : _makesSubfolder
        ? _newFolder.text
        : _section == _custom
        ? null
        : _section,
  );

  String? get _problem =>
      (widget.asksName ? TemplateLibrary.nameProblem(_name.text) : null) ??
      (_makesSubfolder ? TemplateLibrary.nameProblem(_newFolder.text) : null);

  bool get _canAct => _problem == null && _chosen != widget.unchanged;

  /// Only once something is typed, so an empty field doesn't start out
  /// with an error.
  String? get _shownProblem {
    if (widget.asksName && _name.text.isNotEmpty) {
      if (TemplateLibrary.nameProblem(_name.text) case final problem?) {
        return problem;
      }
    }
    if (_makesSubfolder && _newFolder.text.isNotEmpty) {
      return TemplateLibrary.nameProblem(_newFolder.text);
    }
    return null;
  }

  void _act() {
    if (_canAct) Navigator.pop<TemplatePlace>(context, _chosen);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.asksName)
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _act(),
              ),
            if (_asksSection) ...[
              if (widget.asksName) const SizedBox(height: 16),
              const Text('Section', style: TextStyle(fontSize: 12)),
              DropdownButton<String>(
                value: _section,
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: _custom,
                    child: Text('Custom'),
                  ),
                  for (final subfolder in widget.subfolders!)
                    DropdownMenuItem(
                      value: subfolder,
                      child: Text('$subfolder – Custom'),
                    ),
                  const DropdownMenuItem(
                    value: _newSubfolder,
                    child: Text('New Subfolder…'),
                  ),
                ],
                onChanged: (section) {
                  if (section != null) setState(() => _section = section);
                },
              ),
            ],
            if (_makesSubfolder)
              TextField(
                controller: _newFolder,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Subfolder',
                  helperText:
                      'Its section is called after it, as in '
                      'Reagents – Custom.',
                  helperMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _act(),
              ),
            if (_shownProblem case final problem?) ...[
              const SizedBox(height: 12),
              CopyableArea(
                child: Text(
                  problem,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _canAct ? _act : null,
          child: Text(widget.action),
        ),
      ],
    );
  }
}

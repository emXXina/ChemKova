// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart' show GroupSpelling;
import 'package:material_ui/material_ui.dart';

import '../editor/custom_groups.dart';
import '../editor/number_keys.dart' show shownLabel;
import 'copyable_area.dart';

/// Asks for a group's label and how it's written when its bond comes from
/// the right, showing both as they'll be drawn: for Save as Group…, and for
/// Edit… in the Library, which fills them in and greys out its action until
/// one changes.
class SaveGroupDialog extends StatefulWidget {
  const SaveGroupDialog({
    super.key,
    required this.taken,
    this.title = 'Save as Group',
    this.action = 'Save',
    this.spelling,
    this.note,
  });

  /// The labels of the user's other groups.
  final List<String> taken;
  final String title;
  final String action;
  final GroupSpelling? spelling;

  /// Shown above the fields.
  final String? note;

  @override
  State<SaveGroupDialog> createState() => _SaveGroupDialogState();
}

class _SaveGroupDialogState extends State<SaveGroupDialog> {
  late final _label = TextEditingController(text: widget.spelling?.label);
  late final _backwards = TextEditingController(
    text: widget.spelling?.backwards,
  );

  @override
  void dispose() {
    _label.dispose();
    _backwards.dispose();
    super.dispose();
  }

  String get _labelText => _label.text.trim();
  String get _backwardsText => _backwards.text.trim();

  String? get _labelProblem =>
      groupLabelProblem(_labelText, taken: widget.taken);

  String? get _backwardsProblem =>
      _backwardsText.isEmpty || _backwardsText == _labelText
      ? null
      : groupLabelProblem(_backwardsText, taken: [...widget.taken, _labelText]);

  String? get _problem =>
      _labelProblem ??
      _backwardsProblem ??
      (_chosen == widget.spelling ? 'Unchanged.' : null);

  GroupSpelling get _chosen => (
    label: _labelText,
    backwards: _backwardsText.isEmpty ? null : _backwardsText,
  );

  /// Only once something is typed, so an empty field doesn't start out
  /// with an error.
  String? get _shownProblem =>
      (_labelText.isEmpty ? null : _labelProblem) ?? _backwardsProblem;

  void _save() {
    if (_problem != null) return;
    Navigator.pop<GroupSpelling>(context, _chosen);
  }

  @override
  Widget build(BuildContext context) {
    final label = _labelText.isEmpty ? null : shownLabel(_labelText);
    final backwards = _backwardsText.isEmpty
        ? label
        : shownLabel(_backwardsText);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.note case final note?) ...[
              CopyableArea(child: Text(note)),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _label,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Label',
                helperText: 'As typed into an atom, such as Fmoc or CO2Bn.',
                helperMaxLines: 2,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _backwards,
              decoration: const InputDecoration(
                labelText: 'Written Backwards',
                helperText:
                    'For a bond from the right, such as BnO2C. Left '
                    'empty, the label ends at its atom.',
                helperMaxLines: 3,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            if (label != null) ...[
              const SizedBox(height: 16),
              CopyableArea(
                child: Text(
                  'Joined from the left: —$label\n'
                  'Joined from the right: $backwards—',
                ),
              ),
            ],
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
          onPressed: _problem == null ? _save : null,
          child: Text(widget.action),
        ),
      ],
    );
  }
}

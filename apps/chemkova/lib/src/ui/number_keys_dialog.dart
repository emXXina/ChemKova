// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../editor/custom_groups.dart';
import '../editor/number_keys.dart';
import '../editor/ring_template.dart';
import 'template_library.dart';
import 'template_panel.dart';
import 'theme.dart';

/// Settings → Number Keys…: what each number key places over empty canvas
/// or a bond, a template, and over an atom, a group. A change counts at
/// once, as the Settings panel's do, so it only needs Close.
class NumberKeysDialog extends StatefulWidget {
  const NumberKeysDialog({
    super.key,
    required this.canvasKeys,
    required this.atomKeys,
    required this.customSections,
    required this.customGroups,
    required this.onChanged,
  });

  final Map<int, String> canvasKeys;
  final Map<int, String> atomKeys;
  final List<TemplateSection> customSections;

  /// The labels of the user's own groups.
  final List<String> customGroups;
  final void Function(Map<int, String> canvasKeys, Map<int, String> atomKeys)
  onChanged;

  @override
  State<NumberKeysDialog> createState() => _NumberKeysDialogState();
}

class _NumberKeysDialogState extends State<NumberKeysDialog> {
  late var _canvasKeys = widget.canvasKeys;
  late var _atomKeys = widget.atomKeys;

  static const _subtle = Color(0xFF666666);

  void _change(Map<int, String> canvasKeys, Map<int, String> atomKeys) {
    setState(() {
      _canvasKeys = canvasKeys;
      _atomKeys = atomKeys;
    });
    widget.onChanged(canvasKeys, atomKeys);
  }

  /// [keys] with [key] placing [value], or nothing for null.
  static Map<int, String> _with(
    Map<int, String> keys,
    int key,
    String? value,
  ) => {
    for (final entry in keys.entries)
      if (entry.key != key) entry.key: entry.value,
    key: ?value,
  };

  Future<void> _chooseTemplate(int key) async {
    final id = await showDialog<String>(
      context: context,
      builder: (context) => _TemplatePicker(
        digit: key,
        customSections: widget.customSections,
      ),
    );
    if (id != null) _change(_with(_canvasKeys, key, id), _atomKeys);
  }

  Future<void> _chooseGroup(int key) async {
    final label = await showDialog<String>(
      context: context,
      builder: (context) =>
          _GroupPicker(digit: key, customGroups: widget.customGroups),
    );
    if (label != null) _change(_canvasKeys, _with(_atomKeys, key, label));
  }

  bool get _areDefaults =>
      _same(_canvasKeys, defaultCanvasKeys) &&
      _same(_atomKeys, defaultAtomKeys);

  static bool _same(Map<int, String> a, Map<int, String> b) =>
      a.length == b.length &&
      a.entries.every((entry) => b[entry.key] == entry.value);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Number Keys'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'A number key places what it\'s chosen for at the pointer, '
                'which depends on what\'s under it.',
              ),
              _section(
                'On Empty Canvas or a Bond',
                'Places a template.',
                [
                  for (final key in numberKeyOrder)
                    _row(
                      key,
                      _templateShown(_canvasKeys[key]),
                      onChoose: () => _chooseTemplate(key),
                      onClear: _canvasKeys.containsKey(key)
                          ? () => _change(
                              _with(_canvasKeys, key, null),
                              _atomKeys,
                            )
                          : null,
                    ),
                ],
              ),
              _section(
                'Over an Atom',
                'Writes a group as the atom\'s label.',
                [
                  for (final key in numberKeyOrder)
                    _row(
                      key,
                      _groupShown(_atomKeys[key]),
                      onChoose: () => _chooseGroup(key),
                      onClear: _atomKeys.containsKey(key)
                          ? () => _change(
                              _canvasKeys,
                              _with(_atomKeys, key, null),
                            )
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _areDefaults
              ? null
              : () => _change(defaultCanvasKeys, defaultAtomKeys),
          child: const Text('Reset to Defaults'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  static Widget _section(String title, String explanation, List<Widget> rows) =>
      Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(explanation, style: const TextStyle(color: _subtle)),
            const SizedBox(height: 6),
            ...rows,
          ],
        ),
      );

  Widget _row(
    int key,
    Widget shown, {
    required VoidCallback onChoose,
    required VoidCallback? onClear,
  }) => Row(
    children: [
      SizedBox(
        width: 28,
        child: Text(
          '$key',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      Expanded(child: _cell(shown, onChoose: onChoose, onClear: onClear)),
    ],
  );

  Widget _cell(
    Widget shown, {
    required VoidCallback onChoose,
    required VoidCallback? onClear,
  }) {
    final style = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: Size.zero,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: shown),
          TextButton(
            onPressed: onChoose,
            style: style,
            child: const Text('Choose…'),
          ),
          TextButton(
            onPressed: onClear,
            style: style,
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  Widget _nothing() =>
      const Text('Nothing', style: TextStyle(color: _subtle));

  Widget _templateShown(String? id) {
    if (id == null) return _nothing();
    if (ringTemplateOf(id) case final ring?) {
      return _named(RingPicture(ring, size: 24), ring.name);
    }
    if (customTemplatePath(id) case final path?) {
      final template = TemplateLibrary.find(widget.customSections, path);
      if (template?.document case final document?) {
        return _named(
          SizedBox(width: 48, height: 24, child: TemplatePicture(document)),
          template!.name,
        );
      }
      return Text(
        'File not found: $path',
        style: const TextStyle(color: warningText),
        overflow: TextOverflow.ellipsis,
      );
    }
    return _nothing();
  }

  Widget _groupShown(String? label) =>
      label == null ? _nothing() : Text(shownLabel(label));

  static Widget _named(Widget picture, String name) => Row(
    children: [
      picture,
      const SizedBox(width: 8),
      Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
    ],
  );
}

/// The templates as the panel shows them, as pictures with their names in
/// tooltips, to choose one for a number key.
class _TemplatePicker extends StatelessWidget {
  const _TemplatePicker({required this.digit, required this.customSections});

  final int digit;
  final List<TemplateSection> customSections;

  @override
  Widget build(BuildContext context) {
    final rings = [
      for (final unsaturated in [true, false])
        for (var size = 3; size <= 8; size++)
          RingTemplate(size, unsaturated: unsaturated),
    ];
    final conformations = [
      for (final boldFront in [false, true])
        for (final conformation in RingConformation.values)
          for (final mirrored in [false, if (!conformation.symmetric) true])
            RingTemplate.conformation(
              conformation,
              mirrored: mirrored,
              boldFront: boldFront,
            ),
    ];
    Widget ring(RingTemplate template) => _choice(
      context,
      templateId(template),
      template.name,
      const Size.square(40),
      RingPicture(template, size: 26),
    );
    return AlertDialog(
      title: Text('Template for Key $digit'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _heading('Rings'),
              Wrap(children: [for (final template in rings) ring(template)]),
              _heading('Conformations'),
              Wrap(
                children: [
                  for (final template in conformations) ring(template),
                ],
              ),
              for (final section in customSections)
                if (section.templates.any((it) => it.document != null)) ...[
                  _heading(section.title),
                  Wrap(
                    children: [
                      for (final template in section.templates)
                        if (template.document case final document?)
                          _choice(
                            context,
                            customTemplateId(template.pathInTemplates),
                            template.pathInSection.contains('/')
                                ? template.pathInSection
                                : template.name,
                            const Size(80, 40),
                            TemplatePicture(document),
                          ),
                    ],
                  ),
                ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  static Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Text(
      title,
      style: const TextStyle(fontSize: 12, color: Color(0xFF666666)),
    ),
  );

  static Widget _choice(
    BuildContext context,
    String id,
    String name,
    Size size,
    Widget picture,
  ) => Tooltip(
    message: name,
    waitDuration: const Duration(milliseconds: 500),
    child: Semantics(
      label: name,
      button: true,
      child: InkWell(
        onTap: () => Navigator.pop(context, id),
        borderRadius: BorderRadius.circular(4),
        child: SizedBox.fromSize(
          size: size,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Center(child: picture),
          ),
        ),
      ),
    ),
  );
}

/// Common groups to choose from for a number key over an atom, or any label
/// typed, as it would be typed into an atom.
class _GroupPicker extends StatefulWidget {
  const _GroupPicker({required this.digit, required this.customGroups});

  final int digit;
  final List<String> customGroups;

  @override
  State<_GroupPicker> createState() => _GroupPickerState();
}

class _GroupPickerState extends State<_GroupPicker> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _useTyped() {
    final label = _typed.text.trim();
    if (label.isNotEmpty) Navigator.pop(context, label);
  }

  static Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Text(
      title,
      style: const TextStyle(fontSize: 12, color: Color(0xFF666666)),
    ),
  );

  Widget _labels(List<String> labels) => Wrap(
    children: [
      for (final label in labels)
        TextButton(
          onPressed: () => Navigator.pop(context, label),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            minimumSize: const Size(56, 32),
          ),
          child: Text(shownLabel(label)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Group for Key ${widget.digit}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final section in builtInGroupSections) ...[
                _heading(section.title),
                _labels(section.labels),
              ],
              if (widget.customGroups.isNotEmpty) ...[
                _heading('Custom'),
                _labels(widget.customGroups),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _typed,
                decoration: const InputDecoration(
                  labelText: 'Another label',
                  helperText: 'As typed into an atom, such as SO2Ph or CH2OH.',
                  helperMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _useTyped(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _typed.text.trim().isEmpty ? null : _useTyped,
          child: const Text('Use Label'),
        ),
      ],
    );
  }
}

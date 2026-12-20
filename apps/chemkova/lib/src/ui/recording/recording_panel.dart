// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../editor/recording_setup.dart';
import '../../editor/settings.dart';
import '../choice_bar.dart';
import '../shortcut_keys.dart';

/// Finds the panel, for tests.
const recordingPanelKey = ValueKey('recording panel');

/// The Presenting and Recording panel, opened by the red dot: what this
/// window's takes and Apply Without Recording show. It lies over the canvas
/// without blocking it, so the drawing can be arranged while it's open, and
/// closes only on Esc, Record, its × or the red dot.
class RecordingPanel extends StatefulWidget {
  const RecordingPanel({
    super.key,
    required this.setup,
    required this.onChanged,
    required this.frames,
    required this.chosenFrame,
    required this.onFrameChosen,
    required this.applying,
    required this.onApplyingChanged,
    required this.onRecord,
    required this.onClose,
  });

  final RecordingSetup setup;
  final ValueChanged<RecordingSetup> onChanged;

  /// The drawing's frames, by id, with their names; Frame is greyed out
  /// without any.
  final List<(int, String)> frames;
  final int? chosenFrame;
  final ValueChanged<int> onFrameChosen;

  /// Whether Apply Without Recording is on.
  final bool applying;
  final ValueChanged<bool> onApplyingChanged;
  final VoidCallback onRecord;
  final VoidCallback onClose;

  static const width = 344.0;

  @override
  State<RecordingPanel> createState() => _RecordingPanelState();
}

class _RecordingPanelState extends State<RecordingPanel> {
  late final _line = TextEditingController(text: widget.setup.captionLine);
  late final _title = TextEditingController(text: widget.setup.title);

  @override
  void didUpdateWidget(RecordingPanel old) {
    super.didUpdateWidget(old);
    if (_line.text != widget.setup.captionLine) {
      _line.text = widget.setup.captionLine;
    }
    if (_title.text != widget.setup.title) _title.text = widget.setup.title;
  }

  @override
  void dispose() {
    _line.dispose();
    _title.dispose();
    super.dispose();
  }

  RecordingSetup get _setup => widget.setup;

  void _change(RecordingSetup setup) => widget.onChanged(setup);

  void _insertLineBreak() {
    final value = _title.value;
    final range = value.selection;
    if (!range.isValid) return;
    _title.value = TextEditingValue(
      text: '${range.textBefore(value.text)}\n${range.textAfter(value.text)}',
      selection: TextSelection.collapsed(offset: range.start + 1),
    );
    _change(_setup.copyWith(title: _title.text));
  }

  /// Enter leaves the title, as it's shown while typed, and Shift+Enter
  /// starts a new line, as in texts on the canvas. Handled before the text
  /// field, which on Windows would put in a line break of its own.
  KeyEventResult _titleKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent ||
        (key != LogicalKeyboardKey.enter &&
            key != LogicalKeyboardKey.numpadEnter)) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isShiftPressed) {
      _insertLineBreak();
    } else if (event is KeyDownEvent) {
      node.unfocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.labelLarge;
    const gap = SizedBox(height: 12);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
      },
      child: FocusTraversalGroup(
        child: Material(
          key: recordingPanelKey,
          elevation: 6,
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: RecordingPanel.width,
            // The title and the × stay in view while a low window scrolls
            // the fields.
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Presenting and Recording',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      // An icon without a name, as everyone knows it.
                      IconButton(
                        onPressed: widget.onClose,
                        tooltip: keyNames('Close (Esc)'),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _fields(heading, gap),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _fields(TextStyle? heading, Widget gap) => [
    SwitchListTile(
      value: widget.applying,
      onChanged: widget.onApplyingChanged,
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: const Text('Apply Without Recording'),
      subtitle: const Text('For lectures, or to arrange the drawing before a take'),
    ),
    const Divider(height: 16),
    Text('Shape', style: heading),
    const SizedBox(height: 6),
    ChoiceBar(
      choices: const [
        (RecordingArea.window, 'As It Is'),
        (RecordingArea.short, '9:16'),
        (RecordingArea.square, '1:1'),
        (RecordingArea.wide, '16:9'),
        (RecordingArea.frame, 'Frame'),
      ],
      chosen: _setup.area,
      enabled: (area) => area != RecordingArea.frame || widget.frames.isNotEmpty,
      onChosen: (area) => _change(_setup.copyWith(area: area)),
    ),
    if (_setup.area == RecordingArea.frame)
      for (final (id, name) in widget.frames)
        // Radio buttons drawn as such, as a menu's would overflow with a
        // long frame name.
        Semantics(
          selected: id == widget.chosenFrame,
          inMutuallyExclusiveGroup: true,
          child: ListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              id == widget.chosenFrame
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: id == widget.chosenFrame
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => widget.onFrameChosen(id),
          ),
        ),
    gap,
    TextField(
      controller: _line,
      decoration: const InputDecoration(
        labelText: 'Above the Title',
        isDense: true,
      ),
      onChanged: (line) => _change(_setup.copyWith(captionLine: line)),
    ),
    const SizedBox(height: 8),
    Focus(
      onKeyEvent: _titleKey,
      child: TextField(
        controller: _title,
        minLines: 1,
        maxLines: 4,
        keyboardType: TextInputType.multiline,
        decoration: const InputDecoration(
          labelText: 'Title',
          helperText: 'Shift+Enter starts a new line. Left empty, no caption '
              'shows.',
          helperMaxLines: 2,
          isDense: true,
        ),
        onChanged: (title) => _change(_setup.copyWith(title: title)),
      ),
    ),
    gap,
    Text('Key Caps Position', style: heading),
    const SizedBox(height: 6),
    // Outlined and at the panel's text size, as the bars are; a bare
    // dropdown showed its choice large and bold at the far right.
    DropdownButtonFormField<PresentationKeysPlace>(
      // Built anew for a setup changed elsewhere, as it reads its value once.
      key: ValueKey(_setup.keys),
      initialValue: _setup.keys,
      isDense: true,
      isExpanded: true,
      style: Theme.of(context).textTheme.bodyMedium,
      borderRadius: const BorderRadius.all(Radius.circular(6)),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        border: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
      ),
      onChanged: (keys) {
        if (keys != null) _change(_setup.copyWith(keys: keys));
      },
      items: const [
        DropdownMenuItem(value: PresentationKeysPlace.none, child: Text('Off')),
        DropdownMenuItem(value: PresentationKeysPlace.topLeft, child: Text('Top Left')),
        DropdownMenuItem(value: PresentationKeysPlace.middleLeft, child: Text('Middle Left')),
        DropdownMenuItem(value: PresentationKeysPlace.bottomLeft, child: Text('Bottom Left')),
        DropdownMenuItem(value: PresentationKeysPlace.topRight, child: Text('Top Right')),
        DropdownMenuItem(value: PresentationKeysPlace.middleRight, child: Text('Middle Right')),
        DropdownMenuItem(value: PresentationKeysPlace.bottomRight, child: Text('Bottom Right')),
      ],
    ),
    const SizedBox(height: 4),
    _check(
      'Pointer Halo',
      _setup.halo,
      (on) => _change(_setup.copyWith(halo: on)),
    ),
    gap,
    Text('Resolution', style: heading),
    const SizedBox(height: 6),
    ChoiceBar(
      choices: const [
        (RecordingResolution.p1080, '1080p'),
        (RecordingResolution.p1440, '1440p'),
        (RecordingResolution.p2160, '2160p (4K)'),
      ],
      chosen: _setup.resolution,
      onChosen: (resolution) =>
          _change(_setup.copyWith(resolution: resolution)),
    ),
    const SizedBox(height: 4),
    _check(
      'Hide the Templates Panel',
      _setup.hideTemplates,
      (on) => _change(_setup.copyWith(hideTemplates: on)),
    ),
    _check(
      'End Card',
      _setup.endCard,
      _setup.area == RecordingArea.short
          ? (on) => _change(_setup.copyWith(endCard: on))
          : null,
      unavailable: 'Only 9:16 recordings end on a card',
    ),
    const SizedBox(height: 16),
    Align(
      alignment: Alignment.centerRight,
      child: FilledButton(
        onPressed: widget.onRecord,
        child: const Text('Record'),
      ),
    ),
  ];

  /// [unavailable] says why it's greyed out, while it is.
  Widget _check(
    String name,
    bool value,
    ValueChanged<bool>? onChanged, {
    String? unavailable,
  }) => CheckboxListTile(
    value: value,
    onChanged: onChanged == null ? null : (on) => onChanged(on ?? false),
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: EdgeInsets.zero,
    dense: true,
    visualDensity: VisualDensity.compact,
    title: Text(name),
    subtitle: onChanged == null && unavailable != null
        ? Text(unavailable)
        : null,
  );
}

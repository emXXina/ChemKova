// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'presentation.dart';

/// Asks for presentation mode's caption, from Settings → Presentation
/// Caption… or a click on the caption. Pops the new caption, an empty one
/// for Clear, or nothing when cancelled.
class PresentationCaptionDialog extends StatefulWidget {
  const PresentationCaptionDialog({super.key, required this.caption});

  final PresentationCaption caption;

  @override
  State<PresentationCaptionDialog> createState() =>
      _PresentationCaptionDialogState();
}

class _PresentationCaptionDialogState extends State<PresentationCaptionDialog> {
  late final _line = TextEditingController(text: widget.caption.line);
  late final _title = TextEditingController(text: widget.caption.title);

  @override
  void dispose() {
    _line.dispose();
    _title.dispose();
    super.dispose();
  }

  void _apply() => Navigator.pop(
    context,
    PresentationCaption(line: _line.text.trim(), title: _title.text.trim()),
  );

  void _insertLineBreak() {
    final value = _title.value;
    final range = value.selection;
    if (!range.isValid) return;
    _title.value = TextEditingValue(
      text: '${range.textBefore(value.text)}\n${range.textAfter(value.text)}',
      selection: TextSelection.collapsed(offset: range.start + 1),
    );
  }

  /// Enter applies and Shift+Enter starts a new line, as in texts on the
  /// canvas. Handled before the text field, which on Windows would put in
  /// a line break of its own.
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
      _apply();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Presentation Caption'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _line,
            decoration: const InputDecoration(
              labelText: 'Above the Title',
              helperText: 'Optional.',
            ),
            onSubmitted: (_) => _apply(),
          ),
          const SizedBox(height: 12),
          Focus(
            onKeyEvent: _titleKey,
            child: TextField(
              controller: _title,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: 'Title',
                helperText:
                    'Shift+Enter starts a new line. Left empty, no caption '
                    'shows.',
                helperMaxLines: 2,
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () =>
            Navigator.pop(context, const PresentationCaption()),
        child: const Text('Clear'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _apply, child: const Text('Apply')),
    ],
  );
}

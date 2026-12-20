// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart' show TextRun, TextScript;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/drawing.dart';
import '../editor/text_format.dart';
import 'shortcut_keys.dart';

/// Holds a text object as it's typed: the field's text, which is never
/// changed for the user, with the bold, italic and small capitals of each
/// character beside it, so typing, deleting and pasting keep them. What
/// the drawing shows of it is [formatted].
class StyledTextController extends TextEditingController {
  /// The text as typed, all on the line.
  StyledText get typed =>
      _typed.text == text ? _typed : StyledText.plain(text);
  var _typed = StyledText.empty;

  /// What [typed] is drawn as (`StyledText.formatted`).
  StyledText get formatted {
    final typed = this.typed;
    if (!identical(typed, _formattedFrom)) {
      _formattedFrom = typed;
      _formatted = typed.formatted;
      _formattedRuns = _formatted.toRuns();
    }
    return _formatted;
  }

  /// [formatted] in runs, the same list while the typed text is the same,
  /// so the drawing made from it is kept between frames.
  List<TextRun> get formattedRuns {
    formatted;
    return _formattedRuns;
  }

  StyledText? _formattedFrom;
  var _formatted = StyledText.empty;
  var _formattedRuns = const <TextRun>[];

  /// Whether the text is as [load] got it, so applying it has nothing to
  /// change.
  bool get isUnchanged => typed.sameAs(_loaded);
  var _loaded = StyledText.empty;

  /// The bold, italic and small capitals chosen with a button or shortcut
  /// while nothing is selected, for what's typed next, until the caret
  /// moves. What's typed after it carries it on, as in a word processor.
  CharStyle? _typingStyle;

  /// Starts editing [typed], all of it selected, so typing replaces it.
  void load(StyledText typed) {
    _typingStyle = null;
    _typed = _loaded = typed;
    super.value = TextEditingValue(
      text: typed.text,
      selection: TextSelection(baseOffset: 0, extentOffset: typed.text.length),
    );
  }

  @override
  set value(TextEditingValue newValue) {
    if (newValue.text != _typed.text) {
      _typed = _typed.edited(
        newValue.text,
        typingStyle: _typingStyle,
        autoStyle: false,
      );
    } else if (newValue.selection != value.selection) {
      _typingStyle = null;
    }
    super.value = newValue;
  }

  bool get isBold => _has((style) => style.bold);

  bool get isItalic => _has((style) => style.italic);

  bool get isSmallCaps => _has((style) => style.smallCaps);

  /// With text selected, whether all of it has [test]; otherwise whether
  /// what's typed next would.
  bool _has(bool Function(CharStyle style) test) {
    final range = selection;
    if (!range.isValid) return false;
    if (range.isCollapsed) {
      return test(_typingStyle ?? typed.styleAt(range.start));
    }
    return typed.every(range.start, range.end, test);
  }

  void toggleBold() => _apply(bold: !isBold);

  void toggleItalic() => _apply(italic: !isItalic);

  void toggleSmallCaps() => _apply(smallCaps: !isSmallCaps);

  void _apply({bool? bold, bool? italic, bool? smallCaps}) {
    final range = selection;
    if (!range.isValid) return;
    if (range.isCollapsed) {
      _typingStyle = (_typingStyle ?? typed.styleAt(range.start)).copyWith(
        bold: bold,
        italic: italic,
        smallCaps: smallCaps,
      );
    } else {
      _typed = typed.withStyle(
        range.start,
        range.end,
        bold: bold,
        italic: italic,
        smallCaps: smallCaps,
      );
    }
    notifyListeners();
  }

  /// Whether the selection, or the caret, is all that's in the braces after
  /// a ^ for a superscript or a _ for a subscript, as [toggleScript]
  /// writes them.
  bool hasScript(TextScript script) => _isIn('${_marks[script]}{');

  /// Writes the selection as raised or lowered, as typing would: in braces
  /// after a ^ or _, as x^{ab}, or such braces at the caret to type in.
  /// Around what's all that's in such braces already, it takes them away.
  void toggleScript(TextScript script) => _toggleAround('${_marks[script]}{');

  static const _marks = {
    TextScript.superscript: '^',
    TextScript.subscript: '_',
  };

  /// Whether the selection is all that's in braces that turn formatting
  /// off, or with nothing selected the whole text is.
  bool get isAsTyped {
    final range = selection;
    if (range.isValid && !range.isCollapsed) return _isIn('{');
    return text.length > 1 &&
        text.startsWith('{') &&
        text.indexOf('}') == text.length - 1;
  }

  /// Turns formatting off for the selection, by writing it in braces, as
  /// {SN2}, or for the whole text with nothing selected; or on again where
  /// it's off, by taking the braces away.
  void toggleAsTyped() {
    final range = selection;
    if (range.isValid && !range.isCollapsed) {
      _toggleAround('{');
      return;
    }
    final caret = range.isValid ? range.start : text.length;
    if (isAsTyped) {
      value = TextEditingValue(
        text: text.substring(1, text.length - 1),
        selection: TextSelection.collapsed(
          offset: (caret - 1).clamp(0, text.length - 2),
        ),
      );
    } else {
      value = TextEditingValue(
        text: '{$text}',
        selection: TextSelection.collapsed(offset: caret + 1),
      );
    }
  }

  /// Whether [open] comes right before the selection and a closing brace
  /// right after it. A lone brace isn't the one after a ^ or _.
  bool _isIn(String open) {
    final range = selection;
    if (!range.isValid) return false;
    final before = range.textBefore(text);
    if (!before.endsWith(open) || !range.textAfter(text).startsWith('}')) {
      return false;
    }
    return open != '{' || !(before.endsWith('^{') || before.endsWith('_{'));
  }

  void _toggleAround(String open) {
    final range = selection;
    if (!range.isValid) return;
    final (before, inside, after) = (
      range.textBefore(text),
      range.textInside(text),
      range.textAfter(text),
    );
    if (_isIn(open)) {
      final start = before.length - open.length;
      value = TextEditingValue(
        text: before.substring(0, start) + inside + after.substring(1),
        selection: TextSelection(
          baseOffset: start,
          extentOffset: start + inside.length,
        ),
      );
    } else {
      final start = before.length + open.length;
      value = TextEditingValue(
        text: '$before$open$inside}$after',
        selection: TextSelection(
          baseOffset: start,
          extentOffset: start + inside.length,
        ),
      );
    }
  }

  /// Bold, italic and small capitals as the drawing shows them, small
  /// capitals a character each (`smallCapParts`), so offsets stay the
  /// field's.
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final fontSize = style?.fontSize ?? 14;
    return TextSpan(
      style: style,
      children: [
        for (final run in typed.toRuns())
          for (final (text, smallCap)
              in run.smallCaps ? smallCapParts(run.text) : [(run.text, false)])
            TextSpan(
              text: text,
              style: TextStyle(
                fontWeight: run.bold ? FontWeight.bold : FontWeight.normal,
                fontStyle: run.italic ? FontStyle.italic : FontStyle.normal,
                fontSize: smallCap
                    ? fontSize * LabelLayout.smallCapScale
                    : fontSize,
              ),
            ),
      ],
    );
  }

  /// Ctrl+B for bold, Ctrl+I for italic, Ctrl+Shift+Q for small capitals,
  /// and Ctrl+# and Ctrl++ for subscript and superscript, as in the German
  /// Word on Windows, with Command for Ctrl on a Mac. Returns whether
  /// [event] was one of them.
  ///
  /// With Ctrl held, Windows reports some keys by their place on an
  /// English keyboard rather than what they type, such as + as =, so # and
  /// + are matched by their place too: where the English \ and ] are.
  bool handleShortcut(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    if (!isPrimaryModifierPressed || keyboard.isAltPressed) return false;
    final key = event.logicalKey;
    final place = event.physicalKey;
    if (key == LogicalKeyboardKey.keyB) {
      toggleBold();
    } else if (key == LogicalKeyboardKey.keyI) {
      toggleItalic();
    } else if (key == LogicalKeyboardKey.keyQ && keyboard.isShiftPressed) {
      toggleSmallCaps();
    } else if (key == LogicalKeyboardKey.numberSign ||
        place == PhysicalKeyboardKey.backslash) {
      toggleScript(TextScript.subscript);
    } else if (key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd ||
        place == PhysicalKeyboardKey.bracketRight) {
      toggleScript(TextScript.superscript);
    } else {
      return false;
    }
    return true;
  }

  /// Puts a line break where the caret is, replacing what's selected, for
  /// Shift+Enter.
  void insertLineBreak() {
    final range = selection;
    if (!range.isValid) return;
    value = TextEditingValue(
      text: '${range.textBefore(text)}\n${range.textAfter(text)}',
      selection: TextSelection.collapsed(offset: range.start + 1),
    );
  }
}

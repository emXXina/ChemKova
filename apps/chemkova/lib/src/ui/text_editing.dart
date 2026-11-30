// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart' show TextScript;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/drawing.dart';
import '../editor/text_format.dart';

/// Holds a text object's styles beside the text being typed, so typing,
/// deleting and pasting keep them, and new characters are formatted as
/// [StyledText.edited] says. It draws bold and small characters as the
/// painter does, so the caret sits where the drawn text is; a text field
/// can't lower or raise them, so they stay on the line.
class StyledTextController extends TextEditingController {
  StyledText get styled =>
      _styled.text == text ? _styled : StyledText.plain(text);
  var _styled = StyledText.empty;

  /// The style chosen with a button or shortcut while nothing is selected,
  /// for what's typed next, until the caret moves or a word ends, so the
  /// chemistry formatting takes over again for the next word.
  CharStyle? _typingStyle;

  /// The text as typed before a word ending was written as a formula, and
  /// the caret after the word's end, so Backspace right after puts it
  /// back.
  ({StyledText typed, int caret})? _recased;

  /// Words put back as typed with Backspace, which stay that way while
  /// this text is edited.
  final _kept = <String>{};

  /// Starts editing [styled], all of it selected, so typing replaces it.
  void load(StyledText styled) {
    _typingStyle = null;
    _recased = null;
    _kept.clear();
    _styled = styled;
    super.value = TextEditingValue(
      text: styled.text,
      selection: TextSelection(baseOffset: 0, extentOffset: styled.text.length),
    );
  }

  /// A word typed in lower case that reads as a formula, such as ch3 or
  /// thf, is written as one once it ends, and Backspace right after puts it
  /// back as typed.
  @override
  set value(TextEditingValue newValue) {
    final recased = _recased;
    if (newValue.text != _styled.text) {
      _recased = null;
      final caret = newValue.selection.start;
      if (recased != null && _undoesRecasing(newValue, recased.caret)) {
        final typed = recased.typed.text;
        final restored =
            typed.substring(0, caret) + typed.substring(recased.caret);
        _styled = recased.typed.edited(restored);
        final (start, end) = _styled.wordAround(caret);
        _kept.add(_styled.text.substring(start, end));
        super.value = newValue.copyWith(text: restored);
        return;
      }
      var edited = _styled.edited(newValue.text, typingStyle: _typingStyle);
      if (newValue.text.length == _styled.text.length + 1 &&
          caret > 0 &&
          caret <= newValue.text.length &&
          StyledText.endsWord(newValue.text[caret - 1])) {
        if (edited.withFormulaCaseBefore(caret - 1, kept: _kept)
            case final cased?) {
          _recased = (typed: edited, caret: caret);
          edited = cased;
          newValue = newValue.copyWith(text: cased.text);
        }
      }
      if (newValue.text.length > _styled.text.length &&
          caret > 0 &&
          caret <= newValue.text.length &&
          _endsWord.hasMatch(newValue.text[caret - 1])) {
        _typingStyle = null;
      }
      _styled = edited;
    } else if (newValue.selection != value.selection) {
      _typingStyle = null;
      _recased = null;
    }
    super.value = newValue;
  }

  /// Whether [newValue] is Backspace on the word end typed before [caret].
  bool _undoesRecasing(TextEditingValue newValue, int caret) {
    final old = _styled.text;
    return newValue.selection.isCollapsed &&
        newValue.selection.start == caret - 1 &&
        newValue.text == old.substring(0, caret - 1) + old.substring(caret);
  }

  /// Writes the word at the caret as a formula, as a word end would, for
  /// when the text is applied right after it.
  void finishWord() {
    final range = selection;
    if (!range.isValid || !range.isCollapsed) return;
    final (_, end) = styled.wordAround(range.start);
    if (styled.withFormulaCaseBefore(end, kept: _kept) case final cased?) {
      _styled = cased;
      super.value = value.copyWith(text: cased.text);
    }
  }

  /// Writes the selected words, or the word at the caret, as formulas, in
  /// capitals and with subscripts and superscripts, for the Format as
  /// Formula button.
  void formatAsFormula() {
    final range = selection;
    if (!range.isValid) return;
    final formatted = styled.withFormulas(range.start, range.end);
    final (start, end) = formatted.wordAround(range.start);
    _kept.remove(text.substring(start, end));
    _typingStyle = null;
    _styled = formatted;
    super.value = value.copyWith(text: formatted.text);
  }

  static final _endsWord = RegExp(r'\s');

  bool get isBold => _has((style) => style.bold);

  bool hasScript(TextScript script) => _has((style) => style.script == script);

  /// With text selected, whether all of it has [test]; otherwise whether
  /// what's typed next would, before the chemistry rules.
  bool _has(bool Function(CharStyle style) test) {
    final range = selection;
    if (!range.isValid) return false;
    if (range.isCollapsed) {
      return test(_typingStyle ?? styled.styleAt(range.start));
    }
    return styled.every(range.start, range.end, test);
  }

  void toggleBold() => _apply(bold: !isBold);

  /// Makes the selection, or what's typed next, [script], or normal again
  /// when it's that already.
  void toggleScript(TextScript script) =>
      _apply(script: hasScript(script) ? TextScript.normal : script);

  void _apply({bool? bold, TextScript? script}) {
    final range = selection;
    if (!range.isValid) return;
    if (range.isCollapsed) {
      _typingStyle = (_typingStyle ?? styled.styleAt(range.start)).copyWith(
        bold: bold,
        script: script,
      );
    } else {
      _styled = styled.withStyle(
        range.start,
        range.end,
        bold: bold,
        script: script,
      );
    }
    notifyListeners();
  }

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
        for (final run in styled.toRuns())
          TextSpan(
            text: run.text,
            style: TextStyle(
              fontWeight: run.bold ? FontWeight.bold : FontWeight.normal,
              fontSize: run.script == TextScript.normal
                  ? fontSize
                  : fontSize * LabelLayout.subscriptScale,
            ),
          ),
      ],
    );
  }

  /// Ctrl+B for bold, and Ctrl+# and Ctrl++ for subscript and superscript,
  /// as in the German Word on Windows. Returns whether [event] was one of
  /// them.
  ///
  /// With Ctrl held, Windows reports some keys by their place on an
  /// English keyboard rather than what they type, such as + as =, so # and
  /// + are matched by their place too: where the English \ and ] are.
  bool handleShortcut(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed || keyboard.isAltPressed) return false;
    final key = event.logicalKey;
    final place = event.physicalKey;
    if (key == LogicalKeyboardKey.keyB) {
      toggleBold();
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

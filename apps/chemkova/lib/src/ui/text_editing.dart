// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart' show TextRun, TextScript;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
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

  /// The text as typed before a word ending was written as a formula or
  /// given dashes, with the caret after the word's end in it and in the
  /// text shown, which two hyphens joined into an em dash shorten, so
  /// Backspace right after puts it back.
  ({StyledText typed, int typedCaret, int caret})? _recased;

  /// Words put back as typed with Backspace, which stay that way while
  /// this text is edited.
  final _kept = <String>{};

  /// Whether typing formats formulas, as the text's Turn Off
  /// Auto-Formatting button sets.
  bool get autoFormat => _autoFormat;
  var _autoFormat = true;

  /// Starts editing [styled], all of it selected, so typing replaces it.
  void load(StyledText styled, {bool autoFormat = true}) {
    _typingStyle = null;
    _recased = null;
    _kept.clear();
    _autoFormat = autoFormat;
    _styled = styled;
    super.value = TextEditingValue(
      text: styled.text,
      selection: TextSelection(baseOffset: 0, extentOffset: styled.text.length),
    );
  }

  /// [styled] as it's shown while it's typed: with the word at the caret
  /// in the capitals it gets once it ends, as soon as it reads as a
  /// formula, as labels show theirs. It's only shown, so the word is
  /// still as typed until it ends, and Backspace can put it back then.
  StyledText get shown {
    final styled = this.styled;
    final range = selection;
    if (!_autoFormat || !range.isValid || !range.isCollapsed) return styled;
    final (_, end) = styled.wordAround(range.start);
    return styled.withFormulaCaseBefore(end, kept: _kept) ?? styled;
  }

  /// A word typed in lower case that reads as a formula, such as ch3 or
  /// thf, is written as one once it ends, or once the caret leaves it,
  /// and its hyphens as dashes once it ends, and Backspace right after a
  /// word end puts it back as typed. A LaTeX command for a Greek letter,
  /// such as \alpha, becomes the letter as soon as its name is typed.
  @override
  set value(TextEditingValue newValue) {
    final recased = _recased;
    if (newValue.text != _styled.text) {
      _recased = null;
      final typedText = newValue.text;
      final caret = newValue.selection.start;
      if (recased != null && _undoesRecasing(newValue, recased.caret)) {
        final typed = recased.typed.text;
        final typedCaret = recased.typedCaret - 1;
        final restored =
            typed.substring(0, typedCaret) +
            typed.substring(recased.typedCaret);
        _styled = recased.typed.edited(restored);
        final (start, end) = _styled.wordAround(typedCaret);
        _kept.add(_styled.text.substring(start, end));
        super.value = newValue.copyWith(
          text: restored,
          selection: TextSelection.collapsed(offset: typedCaret),
        );
        return;
      }
      var edited = _styled.edited(
        newValue.text,
        typingStyle: _typingStyle,
        autoStyle: _autoFormat,
      );
      final typedOne =
          _autoFormat &&
          newValue.text.length == _styled.text.length + 1 &&
          newValue.selection.isCollapsed &&
          caret > 0 &&
          caret <= newValue.text.length;
      final greek = typedOne ? edited.withGreekLetterBefore(caret) : null;
      if (greek != null) {
        newValue = newValue.copyWith(
          text: greek.text,
          selection: TextSelection.collapsed(
            offset: caret - edited.text.length + greek.text.length,
          ),
        );
        edited = greek;
      } else if (typedOne && StyledText.endsWord(newValue.text[caret - 1])) {
        if (edited.withWordFinishedBefore(caret - 1, kept: _kept)
            case final finished?) {
          final shown = caret - edited.text.length + finished.text.length;
          _recased = (typed: edited, typedCaret: caret, caret: shown);
          edited = finished;
          newValue = newValue.copyWith(
            text: finished.text,
            selection: TextSelection.collapsed(offset: shown),
          );
        }
      }
      if (typedText.length > _styled.text.length &&
          caret > 0 &&
          caret <= typedText.length &&
          _endsWord.hasMatch(typedText[caret - 1])) {
        _typingStyle = null;
      }
      _styled = edited;
    } else if (newValue.selection != value.selection) {
      _typingStyle = null;
      _recased = null;
      if (_casedOnLeaving(newValue.selection) case final cased?) {
        _styled = cased;
        newValue = newValue.copyWith(text: cased.text);
      }
    }
    super.value = newValue;
  }

  /// The text with the word the caret was in written as a formula, when
  /// [selection] leaves it, as the word was shown so while the caret was
  /// in it; or null.
  StyledText? _casedOnLeaving(TextSelection selection) {
    final old = value.selection;
    if (!_autoFormat || !old.isValid || !old.isCollapsed) return null;
    final (start, end) = _styled.wordAround(old.start);
    if (selection.isCollapsed &&
        selection.start >= start &&
        selection.start <= end) {
      return null;
    }
    return _styled.withFormulaCaseBefore(end, kept: _kept);
  }

  /// Whether [newValue] is Backspace on the word end typed before [caret].
  bool _undoesRecasing(TextEditingValue newValue, int caret) {
    final old = _styled.text;
    return newValue.selection.isCollapsed &&
        newValue.selection.start == caret - 1 &&
        newValue.text == old.substring(0, caret - 1) + old.substring(caret);
  }

  /// Writes the word at the caret as a word end would, for when the text
  /// is applied right after it.
  void finishWord() {
    final range = selection;
    if (!_autoFormat || !range.isValid || !range.isCollapsed) return;
    final (_, end) = styled.wordAround(range.start);
    if (styled.withWordFinishedBefore(end, kept: _kept) case final finished?) {
      _styled = finished;
      super.value = value.copyWith(
        text: finished.text,
        selection: _shortenedBy(range, text.length - finished.text.length),
      );
    }
  }

  /// Writes the selected words, or the word at the caret, as formulas, in
  /// capitals, with subscripts and superscripts and with dashes, for the
  /// Format as Formula button.
  void formatAsFormula() {
    final range = selection;
    if (!range.isValid) return;
    final formatted = styled.withFormulas(range.start, range.end);
    final (start, end) = formatted.wordAround(range.start);
    _kept.remove(text.substring(start, end));
    _typingStyle = null;
    _styled = formatted;
    super.value = value.copyWith(
      text: formatted.text,
      selection: _shortenedBy(range, text.length - formatted.text.length),
    );
  }

  /// [range] in the text after two hyphens in it became an em dash
  /// [shortened] times.
  static TextSelection _shortenedBy(TextSelection range, int shortened) {
    if (shortened == 0) return range;
    final end = range.end < shortened ? 0 : range.end - shortened;
    return TextSelection(
      baseOffset: range.start < end ? range.start : end,
      extentOffset: end,
    );
  }

  /// Turns formatting formulas while typing off, so what's typed stays as
  /// it is, or on again. What's formatted already stays.
  void toggleAutoFormat() {
    _autoFormat = !_autoFormat;
    _recased = null;
    notifyListeners();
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
    TextStyle styleOf(TextRun run, {double? letterSpacing}) => TextStyle(
      fontWeight: run.bold ? FontWeight.bold : FontWeight.normal,
      fontSize: run.script == TextScript.normal
          ? fontSize
          : fontSize * LabelLayout.subscriptScale,
      letterSpacing: letterSpacing,
    );
    return TextSpan(
      style: style,
      children: [
        for (final run in shown.toRuns())
          if (run.script == TextScript.superscript)
            for (final (part, before) in _partsAfter(run.text))
              TextSpan(
                text: part,
                style: styleOf(
                  run,
                  letterSpacing: textSigns.contains(part)
                      ? _signSpacing(
                          part,
                          textSignRoom(before),
                          styleOf(run),
                          style,
                        )
                      : null,
                ),
              )
          else
            TextSpan(text: run.text, style: styleOf(run)),
      ],
    );
  }

  /// Widens a superscript sign to the room the painter draws it in, as an
  /// atom's charge (`withSignRoom`), so the caret stays on the drawn text.
  /// The sign is measured at the field's own size, as glyphs don't grow
  /// exactly with the font size on Windows, and the field is a few pixels
  /// off when it's measured in points and scaled.
  static double _signSpacing(
    String sign,
    double signRoom,
    TextStyle run,
    TextStyle? field,
  ) {
    final style = (field ?? const TextStyle()).merge(run);
    final fontSize = style.fontSize!;
    final key = (sign, fontSize, style.fontWeight, style.fontFamily);
    final room =
        signRoom *
        fontSize /
        (AcsStyle.fontSize * LabelLayout.subscriptScale);
    if (_signWidths[key] case final width?) return room - width;
    if (_signWidths.length >= 256) _signWidths.clear();
    final painter = TextPainter(
      text: TextSpan(text: sign, style: style.copyWith(letterSpacing: 0)),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter
        .getOffsetForCaret(TextPosition(offset: sign.length), Rect.zero)
        .dx;
    painter.dispose();
    return room - (_signWidths[key] = width);
  }

  /// [signParts] of [text], each with the text before it.
  static Iterable<(String, String)> _partsAfter(String text) sync* {
    var before = '';
    for (final part in signParts(text)) {
      yield (part, before);
      before += part;
    }
  }

  static final _signWidths = <(String, double, FontWeight?, String?), double>{};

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

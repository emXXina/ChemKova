// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart' show TextRun, TextScript;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/drawing.dart';
import '../editor/text_format.dart';
import 'shortcut_keys.dart';

/// Holds a text object's styles beside the text being typed, so typing,
/// deleting and pasting keep them, and new characters are formatted as
/// [StyledText.edited] says. It draws bold, italic, small capitals and
/// small characters as the painter does, so the caret sits where the drawn text is; a text field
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
  /// word end puts it back as typed. A LaTeX command for a symbol, such as
  /// \alpha or \ddagger, becomes the symbol as soon as its name is typed.
  @override
  set value(TextEditingValue newValue) {
    // The field sets the value again unchanged, which keeps the row.
    if (newValue.text != value.text || newValue.selection != value.selection) {
      _caretScript = null;
    }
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
      final symbol = typedOne ? edited.withSymbolBefore(caret) : null;
      if (symbol != null) {
        newValue = newValue.copyWith(
          text: symbol.text,
          selection: TextSelection.collapsed(
            offset: caret - edited.text.length + symbol.text.length,
          ),
        );
        edited = symbol;
      } else if (typedOne && edited.endsWordAt(caret - 1)) {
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

  /// The row the caret stands in where a subscript and a superscript are
  /// stacked, as the same offset can be in both (`textCaret`), or null
  /// where the character before it decides. The arrow keys and clicks on
  /// such a pair set it, and what's typed there takes the row's style. Any
  /// other change of the text or caret clears it.
  TextScript? get caretScript => _caretScript;
  TextScript? _caretScript;

  /// Steps the caret right, or left when [forward] is false, to the next
  /// of [StyledText.caretStops], so a subscript and a superscript stacked
  /// on each other are walked as they're seen: the superscript first, then
  /// the subscript, then on after them. Returns whether it did, leaving
  /// steps that don't touch such a pair to the field.
  bool stepCaret({required bool forward}) {
    final range = selection;
    if (!range.isValid || !range.isCollapsed) return false;
    final at = range.start;
    final styled = this.styled;
    final stops = styled.caretStops();
    var index = stops.indexOf((at, _caretScript));
    if (index < 0) {
      final before = at > 0 ? styled.styles[at - 1].script : null;
      index = stops.indexOf((at, before));
    }
    if (index < 0) index = stops.indexWhere((stop) => stop.$1 == at);
    final target = index + (forward ? 1 : -1);
    if (index < 0 || target < 0 || target >= stops.length) return false;
    final (offset, script) = stops[target];
    if (script == null && stops[index].$2 == null) return false;
    placeCaret(offset, script: script);
    return true;
  }

  /// Puts the caret at [offset], in the row [script] where a subscript and
  /// a superscript are stacked, as a click on one does.
  void placeCaret(int offset, {TextScript? script}) {
    value = value.copyWith(selection: TextSelection.collapsed(offset: offset));
    if (script != null) {
      _caretScript = script;
      _typingStyle = styled.styleAt(offset).copyWith(script: script);
    }
    notifyListeners();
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

  bool get isItalic => _has((style) => style.italic);

  bool get isSmallCaps => _has((style) => style.smallCaps);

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

  void toggleItalic() => _apply(italic: !isItalic);

  void toggleSmallCaps() => _apply(smallCaps: !isSmallCaps);

  /// Makes the selection, or what's typed next, [script], or normal again
  /// when it's that already.
  void toggleScript(TextScript script) =>
      _apply(script: hasScript(script) ? TextScript.normal : script);

  void _apply({
    bool? bold,
    bool? italic,
    bool? smallCaps,
    TextScript? script,
  }) {
    final range = selection;
    if (!range.isValid) return;
    if (range.isCollapsed) {
      _typingStyle = (_typingStyle ?? styled.styleAt(range.start)).copyWith(
        bold: bold,
        italic: italic,
        smallCaps: smallCaps,
        script: script,
      );
    } else {
      _styled = styled.withStyle(
        range.start,
        range.end,
        bold: bold,
        italic: italic,
        smallCaps: smallCaps,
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
    TextStyle styleOf(
      TextRun run, {
      bool smallCap = false,
      double? letterSpacing,
    }) => TextStyle(
      fontWeight: run.bold ? FontWeight.bold : FontWeight.normal,
      fontStyle: run.italic ? FontStyle.italic : FontStyle.normal,
      fontSize:
          (run.script == TextScript.normal
              ? fontSize
              : fontSize * LabelLayout.subscriptScale) *
          (smallCap ? LabelLayout.smallCapScale : 1),
      letterSpacing: letterSpacing,
    );
    // Small capitals as the drawing makes them up (`smallCapParts`): a
    // character each, so offsets stay the field's.
    final pieces = <_Piece>[
      for (final run in shown.toRuns())
        for (final (text, smallCap)
            in run.smallCaps ? smallCapParts(run.text) : [(run.text, false)])
          if (run.script == TextScript.superscript)
            for (final (part, before) in _partsAfter(text))
              _Piece(
                part,
                run.script,
                styleOf(
                  run,
                  smallCap: smallCap,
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
            _Piece(text, run.script, styleOf(run, smallCap: smallCap)),
    ];
    return TextSpan(style: style, children: _stacked(pieces, style));
  }

  /// [pieces] as spans, with a subscript and a superscript right after
  /// each other stacked as the drawing stacks them (`textLineLayout`): the
  /// first one's last character steps back by its width, and the second
  /// one's last on to the end of the wider of the two, so clicks and
  /// selections land on the drawn text.
  static List<TextSpan> _stacked(List<_Piece> pieces, TextStyle? field) {
    final spans = <TextSpan>[];
    var i = 0;
    while (i < pieces.length) {
      final script = pieces[i].script;
      if (script == TextScript.normal) {
        spans.add(pieces[i].span);
        i++;
        continue;
      }
      var firstEnd = i;
      while (firstEnd < pieces.length && pieces[firstEnd].script == script) {
        firstEnd++;
      }
      var secondEnd = firstEnd;
      while (secondEnd < pieces.length &&
          pieces[secondEnd].script != script &&
          pieces[secondEnd].script != TextScript.normal) {
        secondEnd++;
      }
      final first = pieces.sublist(i, firstEnd);
      final second = pieces.sublist(firstEnd, secondEnd);
      if (second.isEmpty) {
        spans.addAll(first.map((piece) => piece.span));
      } else {
        final firstWidth = _width(first, field);
        final secondWidth = _width(second, field);
        spans
          ..addAll(_withLastSpaced(first, -firstWidth))
          ..addAll(
            _withLastSpaced(second, math.max(0, firstWidth - secondWidth)),
          );
      }
      i = secondEnd;
    }
    return spans;
  }

  /// [pieces] as spans, with [extra] room after the last character.
  static Iterable<TextSpan> _withLastSpaced(
    List<_Piece> pieces,
    double extra,
  ) sync* {
    for (final piece in pieces.take(pieces.length - 1)) {
      yield piece.span;
    }
    final last = pieces.last;
    final text = last.text;
    if (text.length > 1) {
      yield TextSpan(
        text: text.substring(0, text.length - 1),
        style: last.style,
      );
    }
    yield TextSpan(
      text: text.substring(text.length - 1),
      style: last.style.copyWith(
        letterSpacing: (last.style.letterSpacing ?? 0) + extra,
      ),
    );
  }

  static double _width(List<_Piece> pieces, TextStyle? field) {
    final painter = TextPainter(
      text: TextSpan(
        style: field,
        children: [for (final piece in pieces) piece.span],
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter
        .getOffsetForCaret(
          TextPosition(
            offset: pieces.fold(0, (sum, piece) => sum + piece.text.length),
          ),
          Rect.zero,
        )
        .dx;
    painter.dispose();
    return width;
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
    final key = (
      sign,
      fontSize,
      style.fontWeight,
      style.fontStyle,
      style.fontFamily,
    );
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

  static final _signWidths =
      <(String, double, FontWeight?, FontStyle?, String?), double>{};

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

/// Part of a text as the field shows it, with its script.
class _Piece {
  const _Piece(this.text, this.script, this.style);

  final String text;
  final TextScript script;
  final TextStyle style;

  TextSpan get span => TextSpan(text: text, style: style);
}

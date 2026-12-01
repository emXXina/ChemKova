// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'text_formula.dart';

/// How one character of a text object is drawn.
final class CharStyle {
  const CharStyle({this.bold = false, this.script = TextScript.normal});

  final bool bold;
  final TextScript script;

  static const plain = CharStyle();

  CharStyle copyWith({bool? bold, TextScript? script}) =>
      CharStyle(bold: bold ?? this.bold, script: script ?? this.script);

  @override
  bool operator ==(Object other) =>
      other is CharStyle && other.bold == bold && other.script == script;

  @override
  int get hashCode => Object.hash(bold, script);
}

/// A text object's text with a style for each UTF-16 code unit, as text
/// fields count them, while it's typed.
final class StyledText {
  StyledText(this.text, List<CharStyle> styles)
    : styles = List.unmodifiable(styles) {
    if (styles.length != text.length) {
      throw ArgumentError('Expected a style for each character');
    }
  }

  StyledText.plain(String text)
    : this(text, List.filled(text.length, CharStyle.plain));

  factory StyledText.fromRuns(List<TextRun> runs) =>
      StyledText(runs.map((run) => run.text).join(), [
        for (final run in runs)
          for (var i = 0; i < run.text.length; i++)
            CharStyle(bold: run.bold, script: run.script),
      ]);

  static final empty = StyledText('', const []);

  final String text;
  final List<CharStyle> styles;

  /// Adjacent characters in the same style join into one run. Line breaks
  /// are never subscripts or superscripts, so they don't split runs.
  List<TextRun> toRuns() {
    final runs = <TextRun>[];
    var start = 0;
    CharStyle? style;
    void close(int end) {
      if (end > start && style != null) {
        runs.add(
          TextRun(
            text.substring(start, end),
            bold: style.bold,
            script: style.script,
          ),
        );
      }
      start = end;
    }

    for (var i = 0; i < text.length; i++) {
      if (styles[i] != style) {
        close(i);
        style = styles[i];
      }
    }
    close(text.length);
    return runs;
  }

  /// This text changed to [newText], as a text field reports typing,
  /// deleting and pasting. What stays keeps its style; what's new gets
  /// [typingStyle] if given, as after the Subscript button with nothing
  /// selected, and otherwise [autoStyled]'s chemistry formatting. Typing
  /// over a selection at the start, with nothing before it to carry bold
  /// on from, takes it from what it replaces, so a bold compound number
  /// typed over stays bold. Without [autoStyle], new characters are only
  /// bold where the text around them is, as in a word processor, and on
  /// the line.
  StyledText edited(
    String newText, {
    CharStyle? typingStyle,
    bool autoStyle = true,
  }) {
    var prefix = 0;
    final shorter = newText.length < text.length ? newText.length : text.length;
    while (prefix < shorter && newText[prefix] == text[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < shorter - prefix &&
        newText[newText.length - 1 - suffix] ==
            text[text.length - 1 - suffix]) {
      suffix++;
    }
    final inserted = newText.substring(prefix, newText.length - suffix);
    var result = StyledText(
      text.substring(0, prefix) + text.substring(text.length - suffix),
      [...styles.take(prefix), ...styles.skip(text.length - suffix)],
    );
    final replacedBold = prefix == 0 && text.length - suffix > 0
        ? styles.first.bold
        : null;
    final style =
        typingStyle ??
        (autoStyle
            ? null
            : CharStyle(bold: replacedBold ?? result.styleAt(prefix).bold));
    for (var i = 0; i < inserted.length; i++) {
      result = style == null
          ? result.autoStyled(prefix + i, inserted[i])
          : result._inserted(prefix + i, inserted[i], style);
      if (i == 0 && style == null && replacedBold != null) {
        result = result._restyled({
          prefix: result.styles[prefix].copyWith(bold: replacedBold),
        });
      }
    }
    return result;
  }

  StyledText _inserted(int at, String char, CharStyle style) => StyledText(
    text.substring(0, at) + char + text.substring(at),
    [...styles.take(at), style, ...styles.skip(at)],
  );

  StyledText _restyled(Map<int, CharStyle> changes) => StyledText(text, [
    for (final (i, style) in styles.indexed) changes[i] ?? style,
  ]);

  /// [char] inserted at [at], formatted as chemists write formulas: digits
  /// after a letter or bracket are subscripts, as in K₂CO₃ or Pd(PPh₃)₄,
  /// and a sign after one is a superscript, which takes the digits before
  /// it along, as in Cu²⁺. A letter right after such a minus makes it a
  /// hyphen again, as in n-BuLi or H₂O-THF. Bold carries on from the
  /// character before, as in word processors, and so do subscripts and
  /// superscripts set by hand on letters, as in S_N. Digits after an R on
  /// its own are superscripts, as in R¹ = Me, since R groups come up far
  /// more often in texts than formulas such as R₂NH.
  StyledText autoStyled(int at, String char) {
    final previous = at > 0 ? text[at - 1] : null;
    final before = at > 0 ? styles[at - 1] : null;
    final bold = before?.bold ?? (at < text.length && styles[at].bold);
    final script = _isDigit(char) && _afterLoneR(at)
        ? TextScript.superscript
        : _scriptAfter(previous, before, char);
    var result = _inserted(at, char, CharStyle(bold: bold, script: script));
    if (script == TextScript.superscript && _isSign(char)) {
      result = result._restyled({
        for (final i in result._digitsBefore(at, TextScript.subscript))
          i: result.styles[i].copyWith(script: TextScript.superscript),
      });
    }
    if (_isLetter(char) &&
        previous != null &&
        _isMinus(previous) &&
        before!.script == TextScript.superscript) {
      result = result._restyled({
        at - 1: before.copyWith(script: TextScript.normal),
        for (final i in result._digitsBefore(at - 1, TextScript.superscript))
          i: result.styles[i].copyWith(script: TextScript.subscript),
      });
    }
    return result;
  }

  static TextScript _scriptAfter(
    String? previous,
    CharStyle? before,
    String char,
  ) {
    if (previous == null || before == null) return TextScript.normal;
    final afterFormula =
        _isLetter(previous) ||
        _closingBrackets.contains(previous) ||
        (_isDigit(previous) && before.script == TextScript.subscript);
    if (_isDigit(char)) {
      return afterFormula ? TextScript.subscript : TextScript.normal;
    }
    if (_isSign(char)) {
      return afterFormula ||
              (_isSign(previous) && before.script == TextScript.superscript)
          ? TextScript.superscript
          : TextScript.normal;
    }
    if (_isLineBreak(char) || char == ' ') return TextScript.normal;
    return _isDigit(previous) || _isSign(previous)
        ? TextScript.normal
        : before.script;
  }

  /// Whether [at] comes right after an R on its own, perhaps with raised
  /// digits after it, as in R¹ or R¹², rather than after an R in a word.
  bool _afterLoneR(int at) {
    var start = at;
    while (start > 0 &&
        _isDigit(text[start - 1]) &&
        styles[start - 1].script == TextScript.superscript) {
      start--;
    }
    if (start == 0 || text[start - 1] != 'R') return false;
    return start == 1 ||
        !(_isLetter(text[start - 2]) || _isDigit(text[start - 2]));
  }

  /// The digits in [script] right before [end], if a letter or bracket
  /// comes before them, so they belong to a formula.
  Iterable<int> _digitsBefore(int end, TextScript script) {
    var start = end;
    while (start > 0 &&
        _isDigit(text[start - 1]) &&
        styles[start - 1].script == script) {
      start--;
    }
    if (start == end || start == 0) return const [];
    final lead = text[start - 1];
    if (!_isLetter(lead) && !_closingBrackets.contains(lead)) return const [];
    return [for (var i = start; i < end; i++) i];
  }

  /// [start] to [end] with [bold] or [script] set, such as from the buttons
  /// while that part is selected. Line breaks stay normal.
  StyledText withStyle(int start, int end, {bool? bold, TextScript? script}) =>
      _restyled({
        for (var i = start; i < end; i++)
          i: styles[i].copyWith(
            bold: bold,
            script: _isLineBreak(text[i]) ? TextScript.normal : script,
          ),
      });

  /// Whether every character from [start] to [end] has [test], ignoring line
  /// breaks; false when there are none.
  bool every(int start, int end, bool Function(CharStyle style) test) {
    var any = false;
    for (var i = start; i < end; i++) {
      if (_isLineBreak(text[i])) continue;
      if (!test(styles[i])) return false;
      any = true;
    }
    return any;
  }

  /// The style typing at [at] continues, without the chemistry rules:
  /// that of the character before it, or after it at the start.
  CharStyle styleAt(int at) {
    if (at > 0 && !_isLineBreak(text[at - 1])) return styles[at - 1];
    if (at < text.length && !_isLineBreak(text[at])) return styles[at];
    return CharStyle.plain;
  }

  /// Whether [char] ends a word, which then may be written as a formula.
  static bool endsWord(String char) => _wordEnds.contains(char) || char == ' ';

  static const _wordEnds = {'\n', '\r', '\t', ',', ';', ':', '.', '!', '?'};

  /// The start and end of the word around [at], which is empty between
  /// two word ends.
  (int, int) wordAround(int at) {
    var start = at;
    while (start > 0 && !endsWord(text[start - 1])) {
      start--;
    }
    var end = at;
    while (end < text.length && !endsWord(text[end])) {
      end++;
    }
    return (start, end);
  }

  /// This text with the word that ends at [end] written as the formula it
  /// was typed in lower case for, as [autoFormulaCase] reads it, such as
  /// CH3 for ch3; or null to leave it. A word in [kept], which the user
  /// put back as typed, stays, and so does one whose subscripts or
  /// superscripts were set by hand.
  StyledText? withFormulaCaseBefore(int end, {Set<String> kept = const {}}) {
    final (start, _) = wordAround(end);
    final word = text.substring(start, end);
    if (kept.contains(word)) return null;
    final cased = autoFormulaCase(word);
    if (cased == null || cased.length != word.length) return null;
    final asTyped = _typedAlone(word);
    for (var i = 0; i < word.length; i++) {
      if (styles[start + i].script != asTyped.styles[i].script) return null;
    }
    return StyledText(
      text.substring(0, start) + cased + text.substring(end),
      styles,
    );
  }

  /// This text with every word from [start] to [end] written as a formula,
  /// as the Format as Formula button asks: in capitals where it reads as
  /// one, as [formulaWordCase] says, and with subscripts and superscripts
  /// where typing it would put them. Bold stays.
  StyledText withFormulas(int start, int end) {
    var result = this;
    var at = start;
    while (true) {
      final (wordStart, wordEnd) = result.wordAround(at);
      if (wordEnd > wordStart) {
        final word = result.text.substring(wordStart, wordEnd);
        final cased = formulaWordCase(word) ?? word;
        if (cased.length == word.length) {
          final fresh = _typedAlone(cased);
          result = StyledText(
            result.text.substring(0, wordStart) +
                cased +
                result.text.substring(wordEnd),
            [
              ...result.styles.take(wordStart),
              for (var i = 0; i < cased.length; i++)
                result.styles[wordStart + i].copyWith(
                  script: fresh.styles[i].script,
                ),
              ...result.styles.skip(wordEnd),
            ],
          );
        }
      }
      at = wordEnd + 1;
      if (at > end || at > result.text.length) return result;
    }
  }

  /// [word] typed on its own, styled as typing it would.
  static StyledText _typedAlone(String word) {
    var styled = StyledText.empty;
    for (var i = 0; i < word.length; i++) {
      styled = styled.autoStyled(i, word[i]);
    }
    return styled;
  }

  static const _closingBrackets = {')', ']', '}'};

  static bool _isLineBreak(String char) => char == '\n' || char == '\r';

  static bool _isDigit(String char) =>
      char.codeUnitAt(0) >= 0x30 && char.codeUnitAt(0) <= 0x39;

  static bool _isMinus(String char) => char == '-' || char == '−';

  static bool _isSign(String char) => char == '+' || _isMinus(char);

  /// Latin and Greek letters, as in Ph, OMe or μ.
  static bool _isLetter(String char) =>
      char.toLowerCase() != char.toUpperCase();
}

/// Whether [runs] hold nothing but spaces and line breaks, so the text
/// object would show nothing.
bool isBlankText(List<TextRun> runs) =>
    runs.every((run) => run.text.trim().isEmpty);

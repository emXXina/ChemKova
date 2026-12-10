// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'latex_symbols.dart';
import 'text_formula.dart';

/// How one character of a text object is drawn.
final class CharStyle {
  const CharStyle({
    this.bold = false,
    this.italic = false,
    this.smallCaps = false,
    this.script = TextScript.normal,
  });

  final bool bold;
  final bool italic;
  final bool smallCaps;
  final TextScript script;

  static const plain = CharStyle();

  CharStyle copyWith({
    bool? bold,
    bool? italic,
    bool? smallCaps,
    TextScript? script,
  }) => CharStyle(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    smallCaps: smallCaps ?? this.smallCaps,
    script: script ?? this.script,
  );

  /// This style's bold, italic and small capitals, which carry on to what's
  /// typed after it, on the line.
  CharStyle get face =>
      CharStyle(bold: bold, italic: italic, smallCaps: smallCaps);

  @override
  bool operator ==(Object other) =>
      other is CharStyle &&
      other.bold == bold &&
      other.italic == italic &&
      other.smallCaps == smallCaps &&
      other.script == script;

  @override
  int get hashCode => Object.hash(bold, italic, smallCaps, script);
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
            CharStyle(
              bold: run.bold,
              italic: run.italic,
              smallCaps: run.smallCaps,
              script: run.script,
            ),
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
            italic: style.italic,
            smallCaps: style.smallCaps,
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
  /// over a selection at the start, with nothing before it to carry bold,
  /// italic or small capitals on from, takes them from what it replaces, so
  /// a bold compound number typed over stays bold. Without [autoStyle], new
  /// characters are only bold, italic or in small capitals where the text
  /// around them is, as in a word processor, and on the line.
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
    final replacedFace = prefix == 0 && text.length - suffix > 0
        ? styles.first.face
        : null;
    final style =
        typingStyle ??
        (autoStyle ? null : replacedFace ?? result.styleAt(prefix).face);
    for (var i = 0; i < inserted.length; i++) {
      result = style == null
          ? result.autoStyled(prefix + i, inserted[i])
          : result._inserted(prefix + i, inserted[i], style);
      if (i == 0 && style == null && replacedFace != null) {
        result = result._restyled({
          prefix: replacedFace.copyWith(script: result.styles[prefix].script),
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
  /// hyphen again, as in n-BuLi or H₂O-THF, and so does a digit, as in C-1
  /// or E-2-butene, as a charge's count comes before its sign, as in O²⁻.
  /// It takes the minuses right before it along, so two hyphens between
  /// words stay on the line, for [withDashesBefore] to join into an em
  /// dash. Bold, italic and small capitals carry on from the character
  /// before, as in word processors, and so do subscripts and superscripts set by hand on
  /// letters, as in S_N. Digits after an R on its own are superscripts, as
  /// in R¹ = Me, since R groups come up far more often in texts than
  /// formulas such as R₂NH.
  StyledText autoStyled(int at, String char) {
    final previous = at > 0 ? text[at - 1] : null;
    final before = at > 0 ? styles[at - 1] : null;
    final face =
        before?.face ??
        (at < text.length ? styles[at].face : CharStyle.plain);
    final script = _isDigit(char) && _afterLoneR(at)
        ? TextScript.superscript
        : _scriptAfter(previous, before, char);
    var result = _inserted(at, char, face.copyWith(script: script));
    if (script == TextScript.superscript && _isSign(char)) {
      result = result._restyled({
        for (final i in result._digitsBefore(at, TextScript.subscript))
          i: result.styles[i].copyWith(script: TextScript.superscript),
      });
    }
    if ((_isLetter(char) || _isDigit(char)) &&
        previous != null &&
        _isMinus(previous) &&
        before!.script == TextScript.superscript) {
      var first = at - 1;
      while (first > 0 &&
          _isMinus(text[first - 1]) &&
          styles[first - 1].script == TextScript.superscript) {
        first--;
      }
      result = result._restyled({
        for (var i = first; i < at; i++)
          i: result.styles[i].copyWith(script: TextScript.normal),
        for (final i in result._digitsBefore(first, TextScript.superscript))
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

  /// [start] to [end] with [bold], [italic], [smallCaps] or [script] set,
  /// such as from the buttons while that part is selected. Line breaks stay
  /// normal.
  StyledText withStyle(
    int start,
    int end, {
    bool? bold,
    bool? italic,
    bool? smallCaps,
    TextScript? script,
  }) => _restyled({
    for (var i = start; i < end; i++)
      i: styles[i].copyWith(
        bold: bold,
        italic: italic,
        smallCaps: smallCaps,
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

  /// Whether a subscript and a superscript meet at [at], so the drawing
  /// stacks the one after it on the one before (`textLineLayout`): of more
  /// scripts in a row, the second of each pair from the left.
  bool stacksAt(int at) {
    if (at <= 0 || at >= text.length) return false;
    final before = styles[at - 1].script;
    final after = styles[at].script;
    if (before == TextScript.normal ||
        after == TextScript.normal ||
        before == after) {
      return false;
    }
    var groups = 1;
    for (var i = at - 1; i > 0; i--) {
      final script = styles[i - 1].script;
      if (script == TextScript.normal) break;
      if (script != styles[i].script) groups++;
    }
    return groups.isOdd;
  }

  /// The places the caret stops at, as the arrow keys walk it from the
  /// start to the end, each an offset with the row it stands in where a
  /// subscript and a superscript are stacked ([stacksAt]), or null where
  /// the character before it decides. Such a pair is walked as it's seen,
  /// whichever was typed first: from before it into the superscript, along
  /// it, down to the subscript's start, along it, and on to the line after
  /// the pair ([TextScript.normal]), so the same offset can come up in
  /// more than one row.
  List<(int, TextScript?)> caretStops() {
    final stops = <(int, TextScript?)>[];
    void add(int offset, TextScript? script) {
      if (stops.isNotEmpty && stops.last.$1 == offset && script == null) {
        return;
      }
      stops.add((offset, script));
    }

    var at = 0;
    while (at <= text.length) {
      final script = at < text.length ? styles[at].script : TextScript.normal;
      final startsGroup =
          script != TextScript.normal &&
          (at == 0 || styles[at - 1].script != script);
      var second = at;
      while (second < text.length && styles[second].script == script) {
        second++;
      }
      if (!startsGroup || !stacksAt(second)) {
        add(at, null);
        at++;
        continue;
      }
      final secondScript = styles[second].script;
      var end = second;
      while (end < text.length && styles[end].script == secondScript) {
        end++;
      }
      final (upper, lower) = script == TextScript.superscript
          ? ((at, second), (second, end))
          : ((second, end), (at, second));
      add(at, null);
      for (var i = upper.$1; i <= upper.$2; i++) {
        stops.add((i, TextScript.superscript));
      }
      for (var i = lower.$1; i <= lower.$2; i++) {
        stops.add((i, TextScript.subscript));
      }
      stops.add((end, TextScript.normal));
      at = end;
    }
    return stops;
  }

  /// Whether the character at [at] ends a word, as [endsWord] says, unless
  /// it's in braces after a ^ or _ that aren't closed yet, as the period of
  /// e_{solv.}, or punctuation in a subscript or superscript, which the
  /// braces leave once their word has ended.
  bool endsWordAt(int at) {
    final char = text[at];
    if (!endsWord(char)) return false;
    if (_isLineBreak(char) || char == ' ' || char == '\t') return true;
    return styles[at].script == TextScript.normal && !_inOpenBraces(at);
  }

  /// Whether [at] comes after a { right after a ^ or _ on its line, with no
  /// } between them.
  bool _inOpenBraces(int at) {
    for (var i = at - 1; i > 0 && !_isLineBreak(text[i]); i--) {
      if (text[i] == '}') return false;
      if (text[i] == '{' && (text[i - 1] == '^' || text[i - 1] == '_')) {
        return true;
      }
    }
    return false;
  }

  /// The start and end of the word around [at], which is empty between
  /// two word ends.
  (int, int) wordAround(int at) {
    var start = at;
    while (start > 0 && !endsWordAt(start - 1)) {
      start--;
    }
    var end = at;
    while (end < text.length && !endsWordAt(end)) {
      end++;
    }
    return (start, end);
  }

  /// This text with the LaTeX command for a symbol that ends at [end], such
  /// as \alpha, written as that symbol, α, in the backslash's style, as
  /// [symbolCommandBefore] reads it; or null when none ends there.
  StyledText? withSymbolBefore(int end) {
    final command = symbolCommandBefore(text, end);
    if (command == null) return null;
    final (:start, :symbol) = command;
    return StyledText(
      text.substring(0, start) + symbol + text.substring(end),
      [...styles.take(start + 1), ...styles.skip(end)],
    );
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

  /// This text with the word that ends at [end] written as it's meant,
  /// once it ends: as a formula, as [withFormulaCaseBefore] says, with its
  /// hyphens as the dashes [withDashesBefore] makes of them, or as a
  /// fraction, as [withFractionBefore] makes 3/2 into ³⁄₂; or null to
  /// leave it. A word in [kept], which the user put back as typed, stays.
  /// Two hyphens become one em dash, so the text may get shorter.
  StyledText? withWordFinishedBefore(int end, {Set<String> kept = const {}}) {
    final (start, _) = wordAround(end);
    if (kept.contains(text.substring(start, end))) return null;
    final raised = withScriptMarkersBefore(end) ?? this;
    final raisedEnd = end - text.length + raised.text.length;
    final fraction = raised.withFractionBefore(raisedEnd) ?? raised;
    final cased = fraction.withFormulaCaseBefore(raisedEnd) ?? fraction;
    final dashed = cased.withDashesBefore(raisedEnd) ?? cased;
    return identical(dashed, this) ? null : dashed;
  }

  /// This text with the word that ends at [end] written as a fraction, its
  /// numerator raised and its denominator lowered either side of a fraction
  /// slash (U+2044), as 3/2 becomes ³⁄₂, when it starts its line and is
  /// two whole numbers on the line either side of a slash, as a
  /// coefficient such as the 1/2 of 1/2 O₂ is; or null. Fractions further
  /// into a line, such as the ratio of hexane/EtOAc 10/1, stay as typed.
  StyledText? withFractionBefore(int end) {
    final (start, _) = wordAround(end);
    if (start > 0 && !_isLineBreak(text[start - 1])) return null;
    final match = _fraction.firstMatch(text.substring(start, end));
    if (match == null) return null;
    for (var i = start; i < end; i++) {
      if (styles[i].script != TextScript.normal) return null;
    }
    final slash = start + match.group(1)!.length;
    return StyledText(
      '${text.substring(0, slash)}\u2044${text.substring(slash + 1)}',
      [
        ...styles.take(start),
        for (var i = start; i < slash; i++)
          styles[i].copyWith(script: TextScript.superscript),
        styles[slash],
        for (var i = slash + 1; i < end; i++)
          styles[i].copyWith(script: TextScript.subscript),
        ...styles.skip(end),
      ],
    );
  }

  static final _fraction = RegExp(r'^(\d+)/\d+$');

  /// This text with each ^ and _ in the word that ends at [end] raising or
  /// lowering what comes after it, as LaTeX writes superscripts and
  /// subscripts: one letter, as in x_i, digits and signs, as in Cu^2+ or
  /// 10^-3, without signs that a letter follows, as in R^1-R^2, which are
  /// hyphens, or what's in braces, as in x^{ab}. The markers and braces go,
  /// so the text gets shorter; or null when there are none. A marker with
  /// nothing of these after it stays.
  StyledText? withScriptMarkersBefore(int end) {
    final (start, _) = wordAround(end);
    var result = this;
    var stop = end;
    for (var i = start; i < stop; i++) {
      final script = switch (result.text[i]) {
        '^' => TextScript.superscript,
        '_' => TextScript.subscript,
        _ => null,
      };
      if (script == null) continue;
      final scripted = result._scriptedAfter(i + 1, stop);
      if (scripted == null) continue;
      final (from, until, after) = scripted;
      result = StyledText(
        result.text.substring(0, i) +
            result.text.substring(from, until) +
            result.text.substring(after),
        [
          ...result.styles.take(i),
          for (var j = from; j < until; j++)
            result.styles[j].copyWith(script: script),
          ...result.styles.skip(after),
        ],
      );
      stop -= after - i - (until - from);
      i += until - from - 1;
    }
    return identical(result, this) ? null : result;
  }

  /// Where what a ^ or _ right before [at] raises or lowers starts and
  /// ends, and where the text after it, past a closing brace, goes on,
  /// within a word that ends at [end]; or null when nothing is.
  (int, int, int)? _scriptedAfter(int at, int end) {
    if (at >= end) return null;
    final first = text[at];
    if (first == '{') {
      final close = text.indexOf('}', at);
      if (close < 0 || close >= end || close == at + 1) return null;
      return (at + 1, close, close + 1);
    }
    if (_isLetter(first)) return (at, at + 1, at + 1);
    var until = at;
    while (until < end && (_isDigit(text[until]) || _isSign(text[until]))) {
      until++;
    }
    if (until < end && _isLetter(text[until])) {
      while (until > at && _isSign(text[until - 1])) {
        until--;
      }
    }
    return until == at ? null : (at, until, until);
  }

  /// This text with the hyphens of the word that ends at [end] written as
  /// the dashes they stand for, or null when they all stay hyphens:
  ///
  /// - a minus sign for a raised one, a charge or an exponent's sign, as
  ///   in Cl⁻ or 10⁻³, as IUPAC asks; before a number, as in −78 °C; and
  ///   on its own at the start of a line, as in − NAD⁺ on an arrow, where
  ///   it says what comes out, as + says what goes in;
  /// - an en dash between numbers, for ranges, as in 0–5 °C, between
  ///   spaces, as a dash in a sentence, as Word sets it and German writes
  ///   it, and between two people's names, as in Diels–Alder;
  /// - an em dash between formulas of element symbols, showing a bond, as
  ///   in C—H, CH₃—CH₂—OH or (CH₃)₃C—Br, and for two hyphens.
  ///
  /// The others stay hyphens, as in n-BuLi, 2-methyl, (S)-2-butanol,
  /// N-Boc, Boc-Gly-OH or H₂O-THF.
  StyledText? withDashesBefore(int end) {
    final (start, _) = wordAround(end);
    final dashed = _withDashes(start, end);
    return identical(dashed, this) ? null : dashed;
  }

  StyledText _withDashes(int start, int end) {
    var result = this;
    var stop = end;
    for (var i = start; i < stop; i++) {
      if (result.text[i] == '-' &&
          result.styles[i].script == TextScript.superscript) {
        result = StyledText(
          result.text.replaceRange(i, i + 1, minus),
          result.styles,
        );
      }
      if (!result._isHyphen(i)) continue;
      if (i + 1 < stop && result._isHyphen(i + 1)) {
        result = StyledText(result.text.replaceRange(i, i + 2, emDash), [
          ...result.styles.take(i + 1),
          ...result.styles.skip(i + 2),
        ]);
        stop--;
      } else if (result._dashFor(i, start, stop) case final dash?) {
        result = StyledText(
          result.text.replaceRange(i, i + 1, dash),
          result.styles,
        );
      }
    }
    return result;
  }

  static const minus = '−';
  static const enDash = '–';
  static const emDash = '—';

  bool _isHyphen(int at) =>
      text[at] == '-' && styles[at].script == TextScript.normal;

  bool _isPlainDigit(int at) =>
      _isDigit(text[at]) && styles[at].script == TextScript.normal;

  /// The dash the hyphen at [at], in the word from [start] to [end], stands
  /// for, if not a hyphen.
  String? _dashFor(int at, int start, int end) {
    if (start == at && end == at + 1) {
      if (end == text.length || text[end] != ' ') return null;
      if (at == 0 || _isLineBreak(text[at - 1])) return minus;
      return text[at - 1] == ' ' ? enDash : null;
    }
    if (at + 1 < end && _isPlainDigit(at + 1)) {
      if (at == start || _beforeNegative.contains(text[at - 1])) return minus;
      if (_isPlainDigit(at - 1)) return enDash;
    }
    final (before, after) = (_partBefore(at, start), _partAfter(at, end));
    if (before == null || after == null) return null;
    if (_isElementFormula(before, at) && _isElementFormula(at + 1, after)) {
      return emDash;
    }
    return _isName(before, at) && _isName(at + 1, after) ? enDash : null;
  }

  /// What a minus sign may follow, as in (−78 °C) or ΔG=−5.
  static const _beforeNegative = {'(', '[', '{', '=', '<', '>', '≤', '≥', '≈'};

  /// Where the part of a word that ends at the hyphen at [at] starts, as in
  /// (CH₃)₃C—Br or Diels–Alder, or null when something else comes before
  /// it, such as a count in front, as in 2H₂O-THF. Brackets around the
  /// part, as in (C—H), stay out of it.
  int? _partBefore(int at, int start) {
    var from = at;
    while (from > start && _inPart(from - 1)) {
      from--;
    }
    if (from > start && !_joins.contains(text[from - 1])) return null;
    while (from < at &&
        _openingBrackets.contains(text[from]) &&
        _bracketDepth(from, at) > 0) {
      from++;
    }
    return from;
  }

  /// Where the part of a word that starts after the hyphen at [at] ends,
  /// as [_partBefore] finds it.
  int? _partAfter(int at, int end) {
    var to = at + 1;
    while (to < end && _inPart(to)) {
      to++;
    }
    if (to < end && !_joins.contains(text[to])) return null;
    while (to > at + 1 &&
        _closingBrackets.contains(text[to - 1]) &&
        _bracketDepth(at + 1, to) < 0) {
      to--;
    }
    return to;
  }

  /// What joins the parts of a chain, as in CH₃—CH₂—OH or
  /// Horner–Wadsworth–Emmons.
  static const _joins = {'-', enDash, emDash};

  bool _inPart(int at) =>
      _isLetter(text[at]) ||
      _openingBrackets.contains(text[at]) ||
      _closingBrackets.contains(text[at]) ||
      (_isDigit(text[at]) && styles[at].script == TextScript.subscript);

  /// Brackets opened from [from] to [to] and not closed, less those closed
  /// and not opened.
  int _bracketDepth(int from, int to) {
    var depth = 0;
    for (var i = from; i < to; i++) {
      if (_openingBrackets.contains(text[i])) depth++;
      if (_closingBrackets.contains(text[i])) depth--;
    }
    return depth;
  }

  /// Whether [from] to [to] is a formula of element symbols, with counts
  /// and brackets, which a bond can join, as in C, CH₃ or C(CH₃)₃.
  /// Formulas with groups such as Me or THF are mixtures and names more
  /// often, as in H₂O-THF or N-Boc.
  bool _isElementFormula(int from, int to) {
    if (from == to) return false;
    var depth = 0;
    for (var i = from; i < to; i++) {
      final char = text[i];
      if (_isUpper(char)) {
        final two =
            i + 1 < to && _isLetter(text[i + 1]) && !_isUpper(text[i + 1]);
        final symbol = text.substring(i, two ? i + 2 : i + 1);
        if (ChemicalElement.tryParse(symbol) == null) return false;
        if (two) i++;
      } else if (_isDigit(char)) {
        if (i == from) return false;
        final previous = text[i - 1];
        if (styles[i].script != TextScript.subscript ||
            !(_isLetter(previous) ||
                _isDigit(previous) ||
                _closingBrackets.contains(previous))) {
          return false;
        }
      } else if (_openingBrackets.contains(char)) {
        depth++;
      } else if (_closingBrackets.contains(char)) {
        if (--depth < 0) return false;
      } else {
        return false;
      }
    }
    return depth == 0;
  }

  /// Whether [from] to [to] is a name, a capital and at least three small
  /// letters, as in Diels–Alder or Friedel–Crafts, which join two people's
  /// names with an en dash. Shorter ones are left out, as peptides join
  /// amino acids with hyphens, as in Boc-Gly-OH.
  bool _isName(int from, int to) {
    if (to - from < 4 || !_isUpper(text[from])) return false;
    for (var i = from + 1; i < to; i++) {
      if (!_isLetter(text[i]) || _isUpper(text[i])) return false;
    }
    return true;
  }

  static bool _isUpper(String char) =>
      _isLetter(char) && char == char.toUpperCase();

  /// [word] typed on its own, styled as typing it would.
  static StyledText _typedAlone(String word) {
    var styled = StyledText.empty;
    for (var i = 0; i < word.length; i++) {
      styled = styled.autoStyled(i, word[i]);
    }
    return styled;
  }

  static const _openingBrackets = {'(', '[', '{'};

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

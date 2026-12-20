// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'atom_label.dart';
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
  /// after a letter or bracket are subscripts, as in K₂CO₃, Pd(PPh₃)₄ or
  /// R₂NH, and a plus after one is a superscript. It takes the digits
  /// before it along where an atom's label would read them as the charge's
  /// ([readLabel]), after a lone element symbol or a bracket, as in Cu²⁺
  /// or [Fe(CN)₆]⁴⁻, while a formula keeps its count, as in NH₄⁺. A minus
  /// is never raised, as it's a hyphen as
  /// often as a charge, as in Ein- und Ausgang, Right-click or n-BuLi, and
  /// a hyphen raised by mistake disrupts more than ^- costs, which raises a
  /// charge on purpose, as in Cl^- or SO4^{2-} ([withScriptMarkersBefore]).
  /// Bold, italic and small capitals carry on from the character before,
  /// as in word processors, and so do subscripts and superscripts set by
  /// hand on letters, as in S_N.
  StyledText autoStyled(int at, String char) {
    final previous = at > 0 ? text[at - 1] : null;
    final before = at > 0 ? styles[at - 1] : null;
    final face =
        before?.face ??
        (at < text.length ? styles[at].face : CharStyle.plain);
    final script = _scriptAfter(previous, before, char);
    final result = _inserted(at, char, face.copyWith(script: script));
    if (script != TextScript.superscript || char != '+') return result;
    final digits = result._digitsBefore(at, TextScript.subscript).toList();
    if (digits.isEmpty || !result._isChargeCount(digits.first, at)) {
      return result;
    }
    return result._restyled({
      for (final i in digits)
        i: result.styles[i].copyWith(script: TextScript.superscript),
    });
  }

  /// Whether the digits from [from] to the sign at [sign] say how many
  /// charges there are, as in Cu2+, rather than how many of what's before
  /// them, as in NH4+.
  bool _isChargeCount(int from, int sign) {
    if (_closingBrackets.contains(text[from - 1])) return true;
    var start = from;
    while (start > 0 && _isLetter(text[start - 1])) {
      start--;
    }
    if (start > 0 &&
        (_isDigit(text[start - 1]) ||
            _closingBrackets.contains(text[start - 1]))) {
      return false;
    }
    return readLabel(text.substring(start, sign + 1)).charge.abs() > 1;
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
    if (char == '+') {
      return afterFormula ||
              (previous == '+' && before.script == TextScript.superscript)
          ? TextScript.superscript
          : TextScript.normal;
    }
    if (_isLineBreak(char) || char == ' ') return TextScript.normal;
    return _isDigit(previous) || _isSign(previous)
        ? TextScript.normal
        : before.script;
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

  /// What this text, as it was typed, is drawn as: every word written as
  /// [withWordFinishedBefore] and [autoStyled] say, and LaTeX's commands
  /// for symbols as their symbols, so K₂CO₃ for k2co3 and x with a raised
  /// ab for x^{ab}. It's what an atom's label makes of the same text
  /// wherever the two can agree (`test/editor/typed_text_test.dart`).
  ///
  /// Braces turn this off for what's in them, which is drawn as typed, on
  /// the line, without the braces, as {SN2}, unless they come right after a
  /// ^ or _, where they say what's raised or lowered. Raised or lowered
  /// text that stays as typed takes two pairs, as in x^{{ab}}. Braces that
  /// aren't closed yet run to the end. What's either side of such a part is
  /// formatted on its own.
  StyledText get formatted {
    if (text.isEmpty) return this;
    final parts = <StyledText>[];
    for (final (:from, :until, :asTyped) in _typedParts()) {
      final part = StyledText(
        text.substring(from, until),
        styles.sublist(from, until),
      );
      parts.add(
        asTyped == null
            ? part._formattedAlone()
            : StyledText(part.text, [
                for (final (i, style) in part.styles.indexed)
                  style.face.copyWith(
                    script: _isLineBreak(part.text[i])
                        ? TextScript.normal
                        : asTyped,
                  ),
              ]),
      );
    }
    return StyledText(parts.map((part) => part.text).join(), [
      for (final part in parts) ...part.styles,
    ]);
  }

  /// This text in the parts [formatted] reads it in: those to format, with
  /// a null script, and those in braces that turn formatting off, without
  /// the braces and any ^ or _ before them, with the script they're drawn
  /// in.
  List<({int from, int until, TextScript? asTyped})> _typedParts() {
    final parts = <({int from, int until, TextScript? asTyped})>[];
    var start = 0;
    var i = 0;
    void asTyped(int mark, int from, int until, int next, TextScript script) {
      if (mark > start) parts.add((from: start, until: mark, asTyped: null));
      if (until > from) parts.add((from: from, until: until, asTyped: script));
      start = i = next;
    }

    while (i < text.length) {
      final script = switch (text[i]) {
        '^' => TextScript.superscript,
        '_' => TextScript.subscript,
        _ => null,
      };
      if (script != null) {
        if (text.startsWith('{{', i + 1)) {
          final close = text.indexOf('}}', i + 3);
          // Not closed yet, they run to the end, or to one brace there.
          final until = close >= 0
              ? close
              : text.endsWith('}')
              ? text.length - 1
              : text.length;
          if (until >= i + 3) {
            asTyped(i, i + 3, until, close >= 0 ? close + 2 : text.length, script);
            continue;
          }
        }
        if (i + 1 < text.length && text[i + 1] == '{') {
          // What these braces raise or lower ends with its line.
          var close = i + 2;
          while (close < text.length &&
              text[close] != '}' &&
              !_isLineBreak(text[close])) {
            close++;
          }
          i = close < text.length && text[close] == '}' ? close + 1 : close;
          continue;
        }
      } else if (text[i] == '{') {
        final close = text.indexOf('}', i + 1);
        final until = close < 0 ? text.length : close;
        asTyped(i, i + 1, until, close < 0 ? until : until + 1, TextScript.normal);
        continue;
      }
      i++;
    }
    if (start < text.length) {
      parts.add((from: start, until: text.length, asTyped: null));
    }
    return parts;
  }

  /// This text, typed with nothing in braces that turn formatting off, as
  /// it's drawn: typed again from its start, each character styled as
  /// [autoStyled] says, in its own bold, italic or small capitals, and each
  /// word finished where it ends.
  StyledText _formattedAlone() {
    final typed = _withSymbols();
    var result = StyledText.empty;
    for (var i = 0; i < typed.text.length; i++) {
      final at = result.text.length;
      final styled = result.autoStyled(at, typed.text[i]);
      result = styled._restyled({
        at: typed.styles[i].face.copyWith(script: styled.styles[at].script),
      });
      if (result.endsWordAt(at)) {
        result = result.withWordFinishedBefore(at) ?? result;
      }
    }
    return result.withWordFinishedBefore(result.text.length) ?? result;
  }

  /// This text with every LaTeX command for a symbol written as that
  /// symbol, in its backslash's style, as [withSymbolCommands] does.
  StyledText _withSymbols() {
    if (!text.contains(r'\')) return this;
    final written = StringBuffer();
    final kept = <CharStyle>[];
    var i = 0;
    while (i < text.length) {
      final name = text[i] == r'\'
          ? latexSymbols.keys
                .where((name) => text.startsWith(name, i + 1))
                .firstOrNull
          : null;
      final symbol = name == null ? text[i] : latexSymbols[name]!;
      written.write(symbol);
      kept.addAll(List.filled(symbol.length, styles[i]));
      i += name == null ? 1 : 1 + name.length;
    }
    return StyledText(written.toString(), kept);
  }

  /// A text that [formatted] draws as [runs], for one that didn't keep how
  /// it was typed. Going through it from its start, each part in one
  /// script, a word or part of one, is taken as it is where that's drawn
  /// the same, as K2CO3; or else with a ^ or _ before what's raised or
  /// lowered, as R^1 or Cu^{2+}; or else in braces, which turn formatting
  /// off, as the 2 of S_N{2}. Where the parts together still aren't drawn
  /// as [runs], all of it is in braces, as [typedAsDrawn] writes it.
  static StyledText typedFor(List<TextRun> runs) {
    final drawn = StyledText.fromRuns(runs);
    var typed = StyledText.empty;
    var from = 0;
    while (from < drawn.text.length) {
      final script = drawn.styles[from].script;
      var until = from + 1;
      if (!_isGap(drawn.text[from])) {
        while (until < drawn.text.length &&
            drawn.styles[until].script == script &&
            !_isGap(drawn.text[until])) {
          until++;
        }
      }
      final part = drawn._part(from, until);
      final soFar = drawn._part(0, until);
      typed = part
          ._waysToType()
          .map(typed._followedBy)
          .firstWhere(
            (way) => way.formatted.sameAs(soFar),
            orElse: () => typed._followedBy(part._onTheLine()),
          );
      from = until;
    }
    return typed.formatted.sameAs(drawn)
        ? typed
        : StyledText.fromRuns(typedAsDrawn(runs));
  }

  static bool _isGap(String char) => char == ' ' || _isLineBreak(char);

  /// This part of a text, all in one script, in the ways it could be typed
  /// to be drawn so, the plainest first.
  Iterable<StyledText> _waysToType() sync* {
    final plain = _onTheLine();
    yield plain;
    final face = styles.first.face;
    StyledText around(String open, String close) => StyledText(
      open + text + close,
      [
        ...List.filled(open.length, face),
        ...plain.styles,
        ...List.filled(close.length, styles.last.face),
      ],
    );
    final mark = switch (styles.first.script) {
      TextScript.normal => null,
      TextScript.superscript => '^',
      TextScript.subscript => '_',
    };
    if (mark == null) {
      yield around('{', '}');
      return;
    }
    if (text.length == 1 || _digitsOnly.hasMatch(text)) yield around(mark, '');
    yield around('$mark{', '}');
    yield around('$mark{{', '}}');
  }

  StyledText _followedBy(StyledText other) =>
      StyledText(text + other.text, [...styles, ...other.styles]);

  bool sameAs(StyledText other) {
    if (other.text != text) return false;
    for (var i = 0; i < styles.length; i++) {
      if (styles[i] != other.styles[i]) return false;
    }
    return true;
  }

  StyledText _part(int from, int until) =>
      StyledText(text.substring(from, until), styles.sublist(from, until));

  StyledText _onTheLine() =>
      StyledText(text, [for (final style in styles) style.face]);

  static final _digitsOnly = RegExp(r'^\d+$');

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

  /// Whether the character at [at] ends a word, as [endsWord] says, unless
  /// it's in braces after a ^ or _, as the period of e_{solv.} or the
  /// space of x^{a b}, or punctuation in a subscript or superscript, which
  /// the braces leave once their word has ended. A line break always does.
  bool endsWordAt(int at) {
    final char = text[at];
    if (!endsWord(char)) return false;
    if (_isLineBreak(char)) return true;
    if (_inOpenBraces(at)) return false;
    return char == ' ' || char == '\t' || styles[at].script == TextScript.normal;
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

  /// This text with the word that ends at [end] written as the formula it
  /// was typed in lower case for, as [autoFormulaCase] reads it, such as
  /// CH3 for ch3; or null to leave it. A word whose subscripts or
  /// superscripts aren't those typing it gives stays too.
  StyledText? withFormulaCaseBefore(int end) {
    final (start, _) = wordAround(end);
    final word = text.substring(start, end);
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

  /// This text with the word that ends at [end] written as it's meant:
  /// with what its ^ and _ raise and lower ([withScriptMarkersBefore]),
  /// a mass number raised ([withMassNumberBefore]), as a fraction, as
  /// [withFractionBefore] makes 3/2 into ³⁄₂, as a formula, as
  /// [withFormulaCaseBefore] says, and with its hyphens as the dashes
  /// [withDashesBefore] makes of them; or null to leave it.
  /// Two hyphens become one em dash, so the text may get shorter.
  StyledText? withWordFinishedBefore(int end) {
    final marked = withScriptMarkersBefore(end) ?? this;
    final raisedEnd = end - text.length + marked.text.length;
    final raised = marked.withMassNumberBefore(raisedEnd) ?? marked;
    final fraction = raised.withFractionBefore(raisedEnd) ?? raised;
    final cased = fraction.withFormulaCaseBefore(raisedEnd) ?? fraction;
    final dashed = cased.withDashesBefore(raisedEnd) ?? cased;
    return identical(dashed, this) ? null : dashed;
  }

  /// This text with the mass number the word that ends at [end] starts
  /// with raised, as 13C is ¹³C, as on an atom: digits before an element
  /// that could have that mass, written with its capital, so 2h stays two
  /// hours. Hydrogen's count only where the word is the atom alone, as in
  /// 2H or 3H, as the 2 of 2H2O is how many waters far more often than
  /// deuterium; or null.
  StyledText? withMassNumberBefore(int end) {
    final (start, _) = wordAround(end);
    var from = start;
    while (from < end && _openingBrackets.contains(text[from])) {
      from++;
    }
    var symbol = from;
    while (symbol < end && _isPlainDigit(symbol)) {
      symbol++;
    }
    if (symbol == from || symbol == end || !_isUpper(text[symbol])) return null;
    var until = symbol;
    while (until < end && (_isLetter(text[until]) || _isDigit(text[until]))) {
      until++;
    }
    final massNumber = writtenNumber(text.substring(from, symbol));
    final two =
        symbol + 1 < end &&
        _isLetter(text[symbol + 1]) &&
        !_isUpper(text[symbol + 1]) &&
        ChemicalElement.tryParse(text.substring(symbol, symbol + 2)) != null;
    final element = ChemicalElement.tryParse(
      text.substring(symbol, two ? symbol + 2 : symbol + 1),
    );
    if (massNumber == null || element == null) return null;
    final isIsotope = element.symbol == 'H'
        ? parseAtomLabel(text.substring(from, until))?.isotope != null
        : element.hasPlausibleMassNumber(massNumber);
    if (!isIsotope) return null;
    return _restyled({
      for (var i = from; i < symbol; i++)
        i: styles[i].copyWith(script: TextScript.superscript),
    });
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
  /// hyphens, or what's in braces, as in x^{ab}. A brace that isn't closed
  /// yet runs to the end of the word, which is the end of its line
  /// ([endsWordAt]), as it runs to the end of an atom's label, so what's
  /// typed in it reads the same before the closing brace as after it. The
  /// markers and braces go, so the text gets shorter; or null when there
  /// are none. A marker with nothing of these after it stays.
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
      if (close == at + 1) return null;
      if (close < 0 || close >= end) {
        return at + 1 < end ? (at + 1, end, end) : null;
      }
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
  ///   in Cl⁻ or 10⁻³ from Cl^- or 10^-3, as IUPAC asks; before a number,
  ///   as in −78 °C; and
  ///   on its own at the start of a line, as in − NAD⁺ on an arrow, where
  ///   it says what comes out, as + says what goes in, or as the whole
  ///   text, as a lone + is a plus;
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
      // The whole text, as a lone + is a plus: a reaction minus, or the
      // charge at a bracket's corner.
      if (at == 0 && end == text.length) return minus;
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

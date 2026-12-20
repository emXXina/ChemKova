// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'latex_symbols.dart';
import 'text_formula.dart';

/// A mass number, the symbol and its hydrogens, as in 13CH3.
final _labelPattern = RegExp(r'^(\d*)([A-Z][a-z]?)(?:H(\d*))?$');

/// Hydrogens first, as labels are drawn when their bonds are on the right.
/// The symbol must start with a capital, so "Ho" stays holmium. The digits
/// between are the hydrogens' count, or end in a mass number, as in H218O.
final _hydrogensFirstPattern = RegExp(r'^H(\d*)([A-Z][a-z]?)$');

/// Hydrogen's isotopes by the letters they're written as.
const _hydrogenIsotopes = {'D': 2, 'T': 3};

/// Labels that name a group or an element, with each reading's name.
/// Chemists drawing structures mean acetyl, propyl, tosyl and aryl far more
/// often than actinium, praseodymium, tennessine and argon, so typed like
/// this, even in lower case, they're groups, and the atom's popup switches
/// between the two.
const ambiguousLabels = {
  'Ac': (group: 'Acetyl', element: 'Actinium'),
  'Pr': (group: 'Propyl', element: 'Praseodymium'),
  'Ts': (group: 'Tosyl', element: 'Tennessine'),
  'Ar': (group: 'Aryl', element: 'Argon'),
};

/// Reads a typed atom label: an element symbol, optionally followed by its
/// hydrogens, such as "O", "Cl" or "NH2", or preceded by them, such as "HO"
/// or "H2N". The first letter may be lower case. A mass number before the
/// symbol gives the atom as that [isotope], as in "13C", "18OH" or "H218O",
/// and D and T are deuterium and tritium, hydrogen with isotope 2 or 3, as
/// are "2H" and "3H".
/// [hydrogens] is null when the label names none, and [hydrogensFirst] says
/// whether they come before the symbol. Returns null for anything else,
/// including "CO", whose capital O can't belong to the symbol, and Ac, Pr,
/// Ts and Ar, which are groups.
({ChemicalElement element, int? hydrogens, bool hydrogensFirst, int? isotope})?
parseAtomLabel(String text) {
  final parts = _labelParts(text);
  if (parts == null) return null;
  final hydrogens = parts.hydrogens;
  final count = hydrogens == null || hydrogens.isEmpty
      ? 1
      : writtenNumber(hydrogens);
  if (count == null) return null;
  return (
    element: parts.element,
    hydrogens: hydrogens == null ? null : count,
    hydrogensFirst: parts.hydrogensFirst,
    isotope: parts.isotope,
  );
}

/// [text] as [parseAtomLabel] takes it apart, with the hydrogens' count as
/// written, or null for anything that isn't a single atom's label.
({
  ChemicalElement element,
  String? hydrogens,
  bool hydrogensFirst,
  int? isotope,
})?
_labelParts(String text) {
  final normalised = capitaliseFirstLetter(text.trim());
  if (normalised.isEmpty || ambiguousLabels.containsKey(normalised)) {
    return null;
  }
  if (_labelPattern.firstMatch(normalised) case final match?) {
    final (massNumber, symbol, hydrogens) = (match[1]!, match[2]!, match[3]);
    final read = _symbolRead(symbol, massNumber);
    if (read == null) return null;
    return (
      element: read.element,
      hydrogens: hydrogens,
      hydrogensFirst: false,
      isotope: read.isotope,
    );
  }
  if (_hydrogensFirstPattern.firstMatch(normalised) case final match?) {
    final (digits, symbol) = (match[1]!, match[2]!);
    // The fewest digits that leave a mass number the element could have
    // are the count, so H218O is H₂ and ¹⁸O, while H2O has two hydrogens.
    for (var split = 0; split <= digits.length; split++) {
      final read = _symbolRead(symbol, digits.substring(split));
      if (read == null) continue;
      return (
        element: read.element,
        hydrogens: digits.substring(0, split),
        hydrogensFirst: true,
        isotope: read.isotope,
      );
    }
  }
  return null;
}

/// [symbol] as an element with the isotope [massNumber] gives, D and T as
/// hydrogen's, or null where it's no element or no isotope it could have.
({ChemicalElement element, int? isotope})? _symbolRead(
  String symbol,
  String massNumber,
) {
  if (_hydrogenIsotopes[symbol] case final isotope?) {
    return massNumber.isEmpty
        ? (element: ChemicalElement.parse('H'), isotope: isotope)
        : null;
  }
  final element = ChemicalElement.tryParse(symbol);
  if (element == null) return null;
  if (massNumber.isEmpty) return (element: element, isotope: null);
  final isotope = writtenNumber(massNumber);
  return isotope != null && element.hasPlausibleMassNumber(isotope)
      ? (element: element, isotope: isotope)
      : null;
}

/// [text] with its first letter in capitals, after any mass number, so
/// "13c" is "13C" as "c" is "C".
String capitaliseFirstLetter(String text) {
  final at = _afterLeadingDigits(text);
  return at == text.length
      ? text
      : text.replaceRange(at, at + 1, text[at].toUpperCase());
}

/// Where [text] goes on after the digits it starts with, a mass number, or
/// its length when it has nothing after them.
int _afterLeadingDigits(String text) {
  var at = 0;
  while (at < text.length && _isDigit(text[at])) {
    at++;
  }
  return at;
}

/// The label two letter keys pressed quickly over an atom make, read as
/// the label field reads them typed in lower case, such as Na for n and a,
/// OH for o and h, or Ph for p and h; or null when that's no element, with
/// or without hydrogens, and no group or placeholder ChemKova knows. So
/// keys never make a condensed formula such as CC, and a key pressed twice
/// keeps its element, where h and h would read as HH.
String? keyedLabel(String first, String second) {
  final letters = (first + second).toLowerCase();
  if (letters.length != 2 || letters[0] == letters[1]) return null;
  if (!_isLetter(letters[0]) || !_isLetter(letters[1])) return null;
  final reading = _labelReading(letters, 0);
  if (reading == null) return null;
  final label = reading[0].toUpperCase() + reading.substring(1);
  final known =
      parseAtomLabel(label) != null ||
      ambiguousLabels.containsKey(label) ||
      tableSpellingIgnoringCase(letters) != null ||
      placeholderLabelIgnoringCase(letters) != null;
  return known ? label : null;
}

/// A placeholder typed as it's drawn: R, X, Ar or R with primes, perhaps
/// with a raised number for R, as in R^1 or R^12, and a count on the line
/// or lowered, before the number or lowered after it, as in R2, R_2, R2^2
/// or R^2_2. So digits after R are a count, as after any other label.
final _typedPlaceholder = RegExp(
  r"^(R(?:'{1,3}|′|″|‴)?|X|Ar|L)"
  r'(?:\^(?:(\d+)|\{(\d+)\}))?'
  r'(?:(?<!\d)(\d+)|_(?:(\d+)|\{(\d+)\}))?'
  r'(?:\^(?:(\d+)|\{(\d+)\}))?$',
);

/// The alias a placeholder typed as [text] is kept as, such as R_2 for R2,
/// R^1 for R^{1}, R^2_2 for R2^2, or R for R1, as a count of 1 isn't
/// written; null when [text] names no placeholder (see
/// [findPlaceholders]).
String? typedPlaceholderLabel(String text) {
  if (findPlaceholders(text) case (:final placeholder, :final count)?) {
    return count > 1 ? '${placeholder.label}_$count' : placeholder.label;
  }
  final match = _typedPlaceholder.firstMatch(text);
  if (match == null) return null;
  final before = match[2] ?? match[3];
  final after = match[7] ?? match[8];
  if (before != null && after != null) return null;
  final number = before ?? after;
  final base = match[1]!;
  if (number != null && base != 'R') return null;
  final placeholder = findPlaceholder(
    number == null ? base : '$base^{$number}',
  );
  if (placeholder == null) return null;
  final digits = match[4] ?? match[5] ?? match[6];
  if (digits == null) return placeholder.label;
  if (digits.startsWith('0')) return null;
  final count = writtenNumber(digits);
  if (count == null) return null;
  return count > 1 ? '${placeholder.label}_$count' : placeholder.label;
}

/// [typedPlaceholderLabel] for [text] typed in any case, such as R_2 for
/// "r2", X for "x" or Ar for "ar".
String? placeholderLabelIgnoringCase(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  return typedPlaceholderLabel(_withCapitalFirst(trimmed));
}

/// [text] in the case a placeholder is typed in, if it names one in any
/// case, as long as [text], so "r^1" is R^1 and "ar2" Ar2.
String? _placeholderCase(String text) {
  if (text.isEmpty) return null;
  final cased = _withCapitalFirst(text);
  return typedPlaceholderLabel(cased) != null ? cased : null;
}

String _withCapitalFirst(String text) =>
    text[0].toUpperCase() + text.substring(1);

/// A count before or after the sign, as in Fe2+ or Fe+2, or repeated signs,
/// as in O--. "−" is the proper minus sign, which some keyboards type.
final _chargeSuffix = RegExp(r'(?:(\d+)([+\-−])|([+\-−])(\d+)|(\++|[\-−]+))$');

final _symbolPattern = RegExp(r'^\d*([A-Za-z][a-z]?)$');

/// Splits the charge off the end of a typed label, such as "Fe2+" into "Fe"
/// and 2. The charge is 0 when the text ends without one.
/// A count before the sign is the charge's only after a lone element symbol;
/// otherwise it's part of the text, as in NH4+ or CF3+.
({String rest, int charge}) splitCharge(String text) {
  final trimmed = text.trim();
  final match = _chargeSuffix.firstMatch(trimmed);
  if (match == null) return (rest: trimmed, charge: 0);
  final before = trimmed.substring(0, match.start).trim();
  if (match[5] case final signs?) {
    final count = signs.length;
    return (rest: before, charge: signs[0] == '+' ? count : -count);
  }
  if (match[1] case final digits? when !_isSymbol(before)) {
    final sign = match[2]!;
    return (rest: '$before$digits', charge: sign == '+' ? 1 : -1);
  }
  final sign = match[2] ?? match[3]!;
  final count = writtenNumber(match[1] ?? match[4]!);
  if (count == null) return (rest: trimmed, charge: 0);
  return (rest: before, charge: sign == '+' ? count : -count);
}

/// A typed label split as [splitCharge] does, with [rest] in the case it's
/// meant in, as [labelCase] reads it, such as "CH4" for "ch4" or "Ch4",
/// "OMe" for "ome" or "CH2OH" for "CH2oh". There a count before the sign
/// belongs to the label when that gives it a reading, as in "nh4+" or
/// "co2-", although "nh" and "co" alone are element symbols.
///
/// ^ and _ that change nothing go, so CH_3 is CH3, a methyl, while
/// placeholders are spelled as [typedPlaceholderLabel] keeps them, so R2,
/// two R groups as CH3 is three hydrogens, is R_2, and R^2, the placeholder
/// R², keeps its ^ (see [labelScripts]).
///
/// LaTeX's commands for symbols are read as their symbols, so \mu-Cl is
/// μ-Cl. A label with a part in braces that turn formatting off (see
/// [labelCharScripts]) is free text, kept with its braces, and its charge
/// split off: what's in them stays as typed, and each part outside them is
/// read on its own, as a text reads the words beside such braces, so
/// k2 {co} is K2 {co}.
({String rest, int charge}) readLabel(String text) {
  if (hasAsTypedParts(text)) return splitCharge(_readOutsideBraces(text));
  final read = _readTyped(withSymbolCommands(text));
  return (rest: _withoutNeedlessScripts(read.rest), charge: read.charge);
}

/// [text] with LaTeX's commands as their symbols and in the case it's
/// meant in ([labelCase]), except in braces that turn formatting off.
String _readOutsideBraces(String text) {
  final asTyped = _scan(text).asTyped;
  final read = StringBuffer();
  var from = 0;
  while (from < text.length) {
    var until = from + 1;
    while (until < text.length && asTyped[until] == asTyped[from]) {
      until++;
    }
    final part = text.substring(from, until);
    read.write(asTyped[from] ? part : _casedBetweenSpaces(part));
    from = until;
  }
  return read.toString();
}

/// [part] of a label, with LaTeX's commands as their symbols, in the case
/// [labelCase] reads it in, keeping the spaces around it.
String _casedBetweenSpaces(String part) {
  final symbols = withSymbolCommands(part);
  final trimmed = symbols.trim();
  if (trimmed.isEmpty) return symbols;
  final start = symbols.indexOf(trimmed);
  // A ^ or _ at its end raises or lowers the braces after it, so the part
  // is read with something raised, as x^{ab} is, which keeps its small x.
  const raised = '{0}';
  final marked = trimmed.endsWith('^') || trimmed.endsWith('_');
  final cased = labelCase(marked ? '$trimmed$raised' : trimmed, 0);
  final read = !marked
      ? cased
      : cased.endsWith(raised)
      ? cased.substring(0, cased.length - raised.length)
      : trimmed;
  return symbols.substring(0, start) +
      read +
      symbols.substring(start + trimmed.length);
}

/// [readLabel] with the label's ^ and _ as typed, so it lines up with
/// [text].
({String rest, int charge}) _readTyped(String text) {
  final typed = splitCharge(text);
  final trimmed = text.trim();
  if (_countBeforeSign.firstMatch(trimmed) case final match?
      when typed.rest.length == match.start) {
    final rest = trimmed.substring(0, match.end - 1);
    final charge = match[1] == '+' ? 1 : -1;
    final cased = labelCase(rest, charge);
    if (cased.substring(1) != rest.substring(1)) {
      return (rest: cased, charge: charge);
    }
  }
  return (rest: labelCase(typed.rest, typed.charge), charge: typed.charge);
}

final _countBeforeSign = RegExp(r'\d+([+\-−])$');

/// [rest] in the case it's meant in, if it has no capitals after its first
/// letter. Element symbols win, so "cl" stays chlorine and "co" cobalt, as
/// with a lower-case first letter, except those chemists rarely mean typed
/// all in lower case, so "nh" is NH while "Nh" stays nihonium. Then come
/// groups in ChemKova's table, so "boc" is Boc rather than the formula BOC.
/// Other labels take the reading as an element with its hydrogens, a
/// condensed formula or a molecule of its own with the fewest small
/// letters, counting none for those of common elements such as Si or Cl,
/// then with the fewest capitals, and then with its small letters as late
/// as can be. So "co2me" is CO2Me rather than Co2Me, "sime3" SiMe3 rather
/// than SIMe3, and "cl2" Cl2. The small letters of Ph, Ts, Bn, tBu and
/// iPr count as none too, so "phco" is PhCO and "ph3p" Ph3P, while "ph3"
/// stays PH3, and a label that starts with tBu, iPr or another branched
/// alkyl keeps its small first letter, as "tbuoco" is tBuOCO. Placeholders
/// come
/// first, so "r^1" is R^1, "r2" R2 and "ar" Ar, read as aryl as "ac" is
/// acetyl.
///
/// Text with no such reading is read as a formula in a text would be, so
/// "b2h6" is B2H6 and "fe(co)5" Fe(CO)5, though they stay free text. A label
/// may start with a bracket, so "(ch3)2co" is (CH3)2CO. Otherwise its
/// longest start of two letters or more that has a reading keeps that
/// reading's case, with the rest as typed, so a label doesn't fall back to
/// lower case while it's typed, as "co2m" on the way to "co2me" shows
/// CO2m. Text with neither, such as rt, stays as typed.
///
/// Capitals after the first letter are kept, and a label that has a reading
/// with them stays as typed, so "CH2Ph" keeps its Ph. Otherwise its small
/// letters are read as above, so "CH2oh", typed on in lower case after
/// capitals, is CH2OH, except those that make an element
/// symbol with the capital before them, so "CoCl" keeps its cobalt, unless
/// only raising them names a group in ChemKova's table, so "OTbs" is OTBS
/// while "CoCl" doesn't become the formula COCl. Such labels skip the
/// longest start's reading, so free text such as "pKa" stays as typed.
String labelCase(String rest, int charge) {
  if (rest.contains(_scriptMarks)) {
    if (_placeholderCase(rest) case final placeholder?) return placeholder;
    final plain = rest.replaceAll(_scriptMarks, '');
    final cased = plain.isEmpty ? plain : labelCase(plain, charge);
    if (cased.length != plain.length) return rest;
    var next = 0;
    return [
      for (final char in rest.split(''))
        _scriptMarks.hasMatch(char) ? char : cased[next++],
    ].join();
  }
  // A mass number, as the 13 of 13ch3, leaves the rest read as without it.
  final letterAt = _afterLeadingDigits(rest);
  if (letterAt > 0 && letterAt < rest.length) {
    return rest.substring(0, letterAt) +
        labelCase(rest.substring(letterAt), charge);
  }
  // A leading bracket is read as well, as in (ch3)2co.
  if (rest.isEmpty || !(_isLetter(rest[0]) || rest[0] == '(')) return rest;
  final mixed = !_smallAfterFirst(rest);
  if (mixed && _hasReading(rest, charge)) return rest;
  String? keeping(String? reading) =>
      reading != null && _keepsTyped(rest, reading) ? reading : null;
  if (keeping(_labelReading(rest, charge)) case final reading?) {
    return reading;
  }
  if (keeping(autoFormulaCase(rest.toLowerCase())) case final formula?) {
    return formula;
  }
  if (mixed) {
    final known = tableSpellingIgnoringCase(rest, charge: charge);
    return known != null && _keepsTyped(rest, known, symbols: false)
        ? known
        : rest;
  }
  for (var end = rest.length - 1; end >= 2; end--) {
    final start = rest.substring(0, end);
    final reading =
        _labelReading(start, 0) ?? autoFormulaCase(start.toLowerCase());
    if (reading != null) {
      return reading[0].toUpperCase() +
          reading.substring(1) +
          rest.substring(end);
    }
  }
  return rest;
}

/// [rest] in the case [labelCase] reads it in as a label, or null when it
/// reads as none. An element symbol stays as typed. Kept while the groups
/// stay the same, as each key of a label with no reading asks again for
/// every start typed before it.
String? _labelReading(String rest, int charge) {
  if (_readingsVersion != groupsVersion || _readings.length > 500) {
    _readings.clear();
    _readingsVersion = groupsVersion;
  }
  return _readings.putIfAbsent((rest, charge), () => _readLabel(rest, charge));
}

final _readings = <(String, int), String?>{};
var _readingsVersion = -1;

String? _readLabel(String rest, int charge) {
  if (_placeholderCase(rest) case final placeholder?) return placeholder;
  final capitalised = rest[0].toUpperCase() + rest.substring(1);
  if (ambiguousLabels.containsKey(capitalised)) return capitalised;
  if (parseAtomLabel(capitalised) case final label?
      when rest[0] != rest[0].toLowerCase() ||
          !_rarelyMeant.contains(label.element.symbol)) {
    return rest;
  }
  if (tableSpellingIgnoringCase(rest, charge: charge) case final known?) {
    return known;
  }
  final onPurpose = _typedOnPurpose(rest);
  final choices = [
    for (var i = 1; i < rest.length; i++)
      if (_isSmall(rest[i]) &&
          _isLetter(rest[i - 1]) &&
          !onPurpose.contains(i))
        i,
  ];
  if (choices.length > _maxSmallLetterChoices) return null;
  // With [lead] as the label's first letters, spelled as it is.
  String? reading(String lead) {
    final free = [
      for (final i in choices)
        if (i >= lead.length) i,
    ];
    String? best;
    (int, int, int, List<int>)? bestRank;
    for (var mask = 0; mask < 1 << free.length; mask++) {
      final small = {
        for (var bit = 0; bit < free.length; bit++)
          if (mask & (1 << bit) != 0) free[bit],
      };
      final candidate =
          lead +
          String.fromCharCodes([
            for (var i = lead.length; i < rest.length; i++)
              (small.contains(i) ? rest[i] : rest[i].toUpperCase()).codeUnitAt(
                0,
              ),
          ]);
      final rank = _rank(candidate, small);
      if (bestRank != null && !_ranksBefore(rank, bestRank)) continue;
      if (parseAtomLabel(candidate) != null ||
          findAbbreviation(candidate, charge: charge) != null) {
        (best, bestRank) = (candidate, rank);
      }
    }
    return best;
  }

  // A branched alkyl typed first keeps its small letter, so "tbuoco" is
  // tBuOCO rather than a tritium's TBuOCO.
  if (_smallFirstGroups[rest.length > 3 ? rest.substring(0, 3) : '']
      case final lead?) {
    if (reading(lead) case final found?) return found;
  }
  return reading(rest[0].toUpperCase());
}

/// Groups whose names start with a small letter, by how they're typed in
/// lower case.
const _smallFirstGroups = {
  'tbu': 'tBu',
  'ibu': 'iBu',
  'sbu': 'sBu',
  'nbu': 'nBu',
  'ipr': 'iPr',
  'npr': 'nPr',
};

/// Elements whose symbols typed in lower case more likely mean letters of a
/// formula: nihonium for NH, copernicium for CN, nobelium for NO and
/// holmium for HO.
const _rarelyMeant = {'Nh', 'Cn', 'No', 'Ho'};

/// Two-letter elements common in structures, whose small letters cost
/// nothing in [labelCase]'s readings, and in formulas in texts. Co, Cs and
/// Os are left out, so co2, cs2 and cos stay CO2, CS2 and COS.
const commonElements = {
  'Li', 'Na', 'Mg', 'Al', 'Si', 'Cl', 'Br', 'Se', 'Sn', 'Zn', 'Cu', 'Fe', //
  'Ni', 'Pd', 'Pt', 'Ag', 'Au', 'Hg', 'Ti', 'Ca', 'Ba', 'Mn', 'Cr', 'Ru', //
  'Rh', 'Ir', 'Mo', 'Ce', 'Ga', 'Ge', 'Pb', 'Sb', 'La', 'Sm',
};

/// Letters after a letter that may stay small, at most, so a long label
/// typed in lower case doesn't try thousands of readings on every key.
const _maxSmallLetterChoices = 10;

bool _smallAfterFirst(String text) =>
    text.isNotEmpty && text.substring(1) == text.substring(1).toLowerCase();

bool _isLetter(String char) => char.toLowerCase() != char.toUpperCase();

bool _isSmall(String char) => _isLetter(char) && char == char.toLowerCase();

bool _hasReading(String rest, int charge) =>
    parseAtomLabel(rest) != null ||
    ambiguousLabels.containsKey(rest) ||
    typedPlaceholderLabel(rest) != null ||
    findAbbreviation(rest, charge: charge) != null;

/// Whether [reading] keeps the letters of [typed] that [_typedOnPurpose]
/// finds.
bool _keepsTyped(String typed, String reading, {bool symbols = true}) =>
    reading.length == typed.length &&
    _typedOnPurpose(
      typed,
      symbols: symbols,
    ).every((i) => reading[i] == typed[i]);

/// The places of the capitals after the first letter, and with [symbols],
/// in text with such capitals, of small letters that make an element symbol
/// with the capital before them, as the o of CoCl.
Set<int> _typedOnPurpose(String typed, {bool symbols = true}) {
  final capitals = {
    for (var i = 1; i < typed.length; i++)
      if (_isLetter(typed[i]) && !_isSmall(typed[i])) i,
  };
  if (capitals.isEmpty || !symbols) return capitals;
  return {
    ...capitals,
    for (var i = 1; i < typed.length; i++)
      if (_isSmall(typed[i]) &&
          (i == 1 || capitals.contains(i - 1)) &&
          !_isSmall(typed[i - 1]) &&
          ChemicalElement.tryParse(typed.substring(i - 1, i + 1)) != null)
        i,
  };
}

/// The small letters outside common elements, the capitals, and the small
/// letters' places from last to first.
(int, int, int, List<int>) _rank(String candidate, Set<int> small) {
  // The small letters of groups that chemists mean cost nothing either,
  // so "phco" is PhCO rather than a carbonyl on a PH, "tscl" TsCl,
  // "bnbr" BnBr and "cootbu" COOtBu.
  final costly = small.where((i) {
    final pair = candidate.substring(i - 1, i + 1);
    return !_groupPairs.contains(pair) &&
        !commonElements.contains(pair) &&
        !candidate.startsWith('tBu', i) &&
        !candidate.startsWith('iPr', i);
  }).length;
  final capitals = [
    for (var i = 0; i < candidate.length; i++)
      if (_isLetter(candidate[i]) && !small.contains(i)) i,
  ].length;
  // Among equals, a group's letters win, so "tsnh" is TsNH, not TSnH.
  final ungrouped = small
      .where((i) => !_groupPairs.contains(candidate.substring(i - 1, i + 1)))
      .length;
  return (costly, capitals, ungrouped, small.toList()..sort((a, b) => b - a));
}

/// Groups whose two letters would each be an element's symbol as capitals.
const _groupPairs = {'Ph', 'Ts', 'Bn'};

bool _ranksBefore((int, int, int, List<int>) a, (int, int, int, List<int>) b) {
  if (a.$1 != b.$1) return a.$1 < b.$1;
  if (a.$2 != b.$2) return a.$2 < b.$2;
  if (a.$3 != b.$3) return a.$3 < b.$3;
  for (var i = 0; i < a.$4.length && i < b.$4.length; i++) {
    if (a.$4[i] != b.$4[i]) return a.$4[i] > b.$4[i];
  }
  return false;
}

/// Whether [text] is a lone element symbol, with a mass number before it
/// or not, as in Fe, 13C or D, after which a count goes before the sign of
/// a charge, as in Fe2+.
bool _isSymbol(String text) {
  final match = _symbolPattern.firstMatch(text);
  if (match == null) return false;
  final symbol = capitaliseFirstLetter(match[1]!);
  return _hydrogenIsotopes.containsKey(symbol) ||
      ChemicalElement.tryParse(symbol) != null;
}

/// [text] with [charge] after it, as typed in a label, such as "NH4+",
/// "Fe2+" or "O-". A count goes before the sign only after a lone element
/// symbol, as [splitCharge] reads it, so "CH2+2" keeps its hydrogens.
String withCharge(String text, int charge) {
  final sign = charge > 0 ? '+' : '-';
  return switch (charge.abs()) {
    0 => text,
    1 => '$text$sign',
    final count when _isSymbol(text) => '$text$count$sign',
    final count => '$text$sign$count',
  };
}

/// The ^ and _ that raise and lower parts of free text, and the braces
/// around such parts, which [labelCase] reads labels without.
final _scriptMarks = RegExp(r'[\^_{}]');

/// [label] without the ^ and _ that change nothing: a _ before digits,
/// which are subscripts anyway, as in CH_3, unless that would make another
/// placeholder, as R2_2 would be R22, and the ^ before a mass number,
/// as in ^13C or ^{13}CH3, which is raised anyway. Placeholders are kept as
/// [typedPlaceholderLabel] spells them, so R2 is R_2, two R groups, and
/// R2^2 is R^2_2, two R² groups. Labels that keep other marks stay as
/// typed.
String _withoutNeedlessScripts(String label) {
  if (typedPlaceholderLabel(label) case final placeholder?) {
    return placeholder;
  }
  if (!label.contains(_scriptMarks)) return label;
  var plain = label.replaceAllMapped(
    _loweredDigits,
    (match) => match[1] ?? match[2]!,
  );
  if (_raisedMassNumber.firstMatch(plain) case final match?) {
    final unmarked = (match[1] ?? match[2]!) + plain.substring(match.end);
    if (parseAtomLabel(unmarked) != null ||
        findAbbreviation(unmarked) != null) {
      plain = unmarked;
    }
  }
  return plain.contains(_scriptMarks) || typedPlaceholderLabel(plain) != null
      ? label
      : plain;
}

final _raisedMassNumber = RegExp(r'^\^(?:(\d+)|\{(\d+)\})(?=[A-Za-z])');
final _loweredDigits = RegExp(r'_(?:(\d+)|\{(\d+)\})');

/// Free text on an atom in pieces, each with how it's drawn, as
/// [labelCharScripts] reads it.
List<(String, TextScript)> labelScripts(String label) {
  final pieces = <(String, TextScript)>[];
  for (final (i, script) in labelCharScripts(label).indexed) {
    if (script == null) continue;
    if (pieces.isNotEmpty && pieces.last.$2 == script) {
      pieces.last = (pieces.last.$1 + label[i], script);
    } else {
      pieces.add((label[i], script));
    }
  }
  return pieces;
}

/// How each character of free text on an atom is drawn, or null for the
/// ^ and _ that aren't, and their braces. They raise or lower what comes
/// after them, as in texts: digits, as in R_2 or NR^1R^2, one letter, or
/// what's in braces, as in R^{12}. A mark with none of these after it
/// stays. Other digits are subscripts, as they're almost always counts, as
/// in CF3.
///
/// Braces anywhere else turn formatting off for what's in them, which is
/// drawn as typed, on the line, without the braces: the 2 of {SN2} is no
/// subscript, and its ^ and _ are drawn. Only their place tells the two
/// kinds apart, so raised text that's as typed takes two pairs, as in
/// x^{{ab}}. Braces of either kind that aren't closed yet run to the end
/// of the label, so what's typed in them reads the same before the closing
/// brace as after it.
List<TextScript?> labelCharScripts(String label) => _scan(label).scripts;

/// Whether [label] has a part in braces that turn formatting off, as
/// [labelCharScripts] reads them.
bool hasAsTypedParts(String label) =>
    label.contains('{') && _scan(label).asTyped.contains(true);

/// [labelCharScripts], and which characters are in braces that turn
/// formatting off, the braces themselves included.
({List<TextScript?> scripts, List<bool> asTyped}) _scan(String label) {
  final scripts = <TextScript?>[];
  final asTyped = <bool>[];
  void add(int count, TextScript? script, {bool typed = false}) {
    for (var j = 0; j < count; j++) {
      scripts.add(script);
      asTyped.add(typed);
    }
  }

  var i = 0;
  while (i < label.length) {
    final script = switch (label[i]) {
      '^' => TextScript.superscript,
      '_' => TextScript.subscript,
      _ => null,
    };
    if (script != null) {
      if (label.startsWith('{{', i + 1)) {
        final close = label.indexOf('}}', i + 3);
        // Not closed yet, they run to the end, or to one brace there.
        final until = close >= 0
            ? close
            : label.endsWith('}')
            ? label.length - 1
            : label.length;
        if (until >= i + 3) {
          add(1, null);
          add(2, null, typed: true);
          add(until - i - 3, script, typed: true);
          final closing = close >= 0 ? 2 : label.length - until;
          add(closing, null, typed: true);
          i = until + closing;
          continue;
        }
      }
      if (_scriptedAfter(label, i + 1) case (final from, final until)) {
        final braced = label[from - 1] == '{';
        final closed = braced && until < label.length;
        add(braced ? 2 : 1, null);
        add(until - from, script);
        if (closed) add(1, null);
        i = closed ? until + 1 : until;
        continue;
      }
    }
    // A brace after a ^ or _ that raised or lowered nothing, as in a_{},
    // is drawn with it.
    final afterMark = i > 0 && (label[i - 1] == '^' || label[i - 1] == '_');
    if (label[i] == '{' && !afterMark) {
      // Not closed yet, it runs to the end, as after a ^ or _.
      final close = label.indexOf('}', i + 1);
      final until = close < 0 ? label.length : close;
      add(1, null, typed: true);
      add(until - i - 1, TextScript.normal, typed: true);
      if (close >= 0) add(1, null, typed: true);
      i = close < 0 ? until : until + 1;
      continue;
    }
    add(1, _isDigit(label[i]) ? TextScript.subscript : TextScript.normal);
    i++;
  }
  return (scripts: scripts, asTyped: asTyped);
}

/// Where what a ^ or _ right before [at] raises or lowers starts and ends,
/// or null when nothing is. A brace that isn't closed yet runs to the end,
/// so the 0 of L_nPd^{(0 is raised as soon as it's typed, rather than
/// lowered as a count until the brace closes.
(int, int)? _scriptedAfter(String label, int at) {
  if (at >= label.length) return null;
  if (label[at] == '{') {
    final close = label.indexOf('}', at);
    if (close < 0) return at + 1 < label.length ? (at + 1, label.length) : null;
    return close > at + 1 ? (at + 1, close) : null;
  }
  if (_isLetter(label[at])) return (at, at + 1);
  var until = at;
  while (until < label.length && _isDigit(label[until])) {
    until++;
  }
  return until > at ? (at, until) : null;
}

bool _isDigit(String char) =>
    char.codeUnitAt(0) >= 0x30 && char.codeUnitAt(0) <= 0x39;

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'text_formula.dart';

final _labelPattern = RegExp(r'^([A-Z][a-z]?)(?:H(\d*))?$');

/// Hydrogens first, as labels are drawn when their bonds are on the right.
/// The symbol must start with a capital, so "Ho" stays holmium.
final _hydrogensFirstPattern = RegExp(r'^H(\d*)([A-Z][a-z]?)$');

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
/// or "H2N". The first letter may be lower case.
/// [hydrogens] is null when the label names none. Returns null for anything
/// else, including "CO", whose capital O can't belong to the symbol, and
/// Ac, Pr, Ts and Ar, which are groups.
({ChemicalElement element, int? hydrogens})? parseAtomLabel(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final normalised = trimmed[0].toUpperCase() + trimmed.substring(1);
  if (ambiguousLabels.containsKey(normalised)) return null;
  final String symbol;
  final String? hydrogens;
  if (_labelPattern.firstMatch(normalised) case final match?) {
    (symbol, hydrogens) = (match[1]!, match[2]);
  } else if (_hydrogensFirstPattern.firstMatch(normalised) case final match?) {
    (symbol, hydrogens) = (match[2]!, match[1]);
  } else {
    return null;
  }
  final element = ChemicalElement.tryParse(symbol);
  if (element == null) return null;
  return (
    element: element,
    hydrogens: hydrogens == null
        ? null
        : hydrogens.isEmpty
        ? 1
        : int.parse(hydrogens),
  );
}

/// The hydrogen count written in a typed label, such as 1 in "BH1", 0 in
/// "NH0" or 2 in "H2N", or null when it writes none, as in "NH" or "COOH".
int? writtenHydrogenCount(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final normalised = trimmed[0].toUpperCase() + trimmed.substring(1);
  final digits =
      _labelPattern.firstMatch(normalised)?[2] ??
      _hydrogensFirstPattern.firstMatch(normalised)?[1];
  return digits == null || digits.isEmpty ? null : int.parse(digits);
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
      placeholderSpellingIgnoringCase(letters) != null;
  return known ? label : null;
}

/// A count before or after the sign, as in Fe2+ or Fe+2, or repeated signs,
/// as in O--. "−" is the proper minus sign, which some keyboards type.
final _chargeSuffix = RegExp(r'(?:(\d+)([+\-−])|([+\-−])(\d+)|(\++|[\-−]+))$');

final _symbolPattern = RegExp(r'^[A-Za-z][a-z]?$');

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
  final count = int.parse(match[1] ?? match[4]!);
  return (rest: before, charge: sign == '+' ? count : -count);
}

/// A typed label split as [splitCharge] does, with [rest] in the case it's
/// meant in, as [labelCase] reads it, such as "CH4" for "ch4" or "Ch4",
/// "OMe" for "ome" or "CH2OH" for "CH2oh". There a count before the sign
/// belongs to the label when that gives it a reading, as in "nh4+" or
/// "co2-", although "nh" and "co" alone are element symbols.
({String rest, int charge}) readLabel(String text) {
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

/// Where the charge at the end of [text] starts, as [readLabel] reads it,
/// with any spaces before it, or null for text without a charge. The label
/// field hides it, as the charge is drawn apart from the label.
int? chargeStart(String text) {
  final read = readLabel(text);
  if (read.charge == 0) return null;
  final start = text.length - text.trimLeft().length + read.rest.length;
  return start < text.length ? start : null;
}

/// [text] with its label in the case it's drawn in, as [readLabel] reads it,
/// such as "CH2O" for "ch2o" or "Cl" for "cl". It's as long as [text], so
/// the label field can lay out the drawn letters' widths around its caret.
String typedInDrawnCase(String text) {
  var rest = readLabel(text).rest;
  final start = text.length - text.trimLeft().length;
  final end = start + rest.length;
  if (rest.isEmpty ||
      end > text.length ||
      text.substring(start, end).toLowerCase() != rest.toLowerCase()) {
    return text;
  }
  if (parseAtomLabel(rest) != null) {
    rest = rest[0].toUpperCase() + rest.substring(1);
  }
  return text.replaceRange(start, end, rest);
}

/// [rest] in the case it's meant in, if it has no capitals after its first
/// letter. Element symbols win, so "cl" stays chlorine and "co" cobalt, as
/// with a lower-case first letter, except those chemists rarely mean typed
/// all in lower case, so "nh" is NH while "Nh" stays nihonium. Then come
/// groups in ChemKova's table, so "boc" is Boc rather than the formula BOC.
/// Other labels take the reading as an element with its hydrogens or a
/// condensed formula with the fewest small letters, counting none for those
/// of common elements such as Si or Cl, then with the fewest capitals, and
/// then with its small letters as late as can be. So "co2me" is CO2Me rather
/// than Co2Me, and "sime3" SiMe3 rather than SIMe3. Placeholders come
/// first, so "r1" is R1 and "ar" Ar, read as aryl as "ac" is acetyl.
///
/// Text with no such reading is read as a formula in a text would be, so
/// "et3n" is Et3N and "h2" H2, though they stay free text. Otherwise its
/// longest start of two letters or more that has a reading keeps that
/// reading's case, with the rest as typed, so a label doesn't fall back to
/// lower case while it's typed, as "co2m" on the way to "co2me" shows
/// CO2m. Text with neither, such as rt, stays as typed.
///
/// Capitals after the first letter are kept, and a label that has a reading
/// with them stays as typed, so "CH2Ph" keeps its Ph. Otherwise its small
/// letters are read as above, so "CH2oh", typed after the CH of the CH4 a
/// label field opened with, is CH2OH, except those that make an element
/// symbol with the capital before them, so "CoCl" keeps its cobalt, unless
/// only raising them names a group in ChemKova's table, so "OTbs" is OTBS
/// while "CoCl" doesn't become the formula COCl. Such labels skip the
/// longest start's reading, so free text such as "pKa" stays as typed.
String labelCase(String rest, int charge) {
  if (rest.isEmpty || !_isLetter(rest[0])) return rest;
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
/// reads as none. An element symbol stays as typed.
String? _labelReading(String rest, int charge) {
  if (placeholderSpellingIgnoringCase(rest) case final placeholder?) {
    return placeholder;
  }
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
  String? best;
  (int, int, List<int>)? bestRank;
  for (var mask = 0; mask < 1 << choices.length; mask++) {
    final small = {
      for (var bit = 0; bit < choices.length; bit++)
        if (mask & (1 << bit) != 0) choices[bit],
    };
    final candidate = String.fromCharCodes([
      for (var i = 0; i < rest.length; i++)
        (small.contains(i) ? rest[i] : rest[i].toUpperCase()).codeUnitAt(0),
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
    placeholderSpellingIgnoringCase(rest) == rest ||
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
(int, int, List<int>) _rank(String candidate, Set<int> small) {
  final costly = small
      .where((i) => !commonElements.contains(candidate.substring(i - 1, i + 1)))
      .length;
  final capitals = [
    for (var i = 0; i < candidate.length; i++)
      if (_isLetter(candidate[i]) && !small.contains(i)) i,
  ].length;
  return (costly, capitals, small.toList()..sort((a, b) => b - a));
}

bool _ranksBefore((int, int, List<int>) a, (int, int, List<int>) b) {
  if (a.$1 != b.$1) return a.$1 < b.$1;
  if (a.$2 != b.$2) return a.$2 < b.$2;
  for (var i = 0; i < a.$3.length && i < b.$3.length; i++) {
    if (a.$3[i] != b.$3[i]) return a.$3[i] > b.$3[i];
  }
  return false;
}

bool _isSymbol(String text) =>
    _symbolPattern.hasMatch(text) &&
    ChemicalElement.tryParse(text[0].toUpperCase() + text.substring(1)) != null;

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

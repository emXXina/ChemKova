// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

final _labelPattern = RegExp(r'^([A-Z][a-z]?)(?:H(\d*))?$');

/// Hydrogens first, as labels are drawn when their bonds are on the right.
/// The symbol must start with a capital, so "Ho" stays holmium.
final _hydrogensFirstPattern = RegExp(r'^H(\d*)([A-Z][a-z]?)$');

/// Labels that name a group or an element, with each reading's name.
/// Chemists drawing structures mean acetyl, propyl and tosyl far more often
/// than actinium, praseodymium and tennessine, so typed exactly like this
/// they're groups, and the atom's popup switches between the two.
const ambiguousLabels = {
  'Ac': (group: 'Acetyl', element: 'Actinium'),
  'Pr': (group: 'Propyl', element: 'Praseodymium'),
  'Ts': (group: 'Tosyl', element: 'Tennessine'),
};

/// Reads a typed atom label: an element symbol, optionally followed by its
/// hydrogens, such as "O", "Cl" or "NH2", or preceded by them, such as "HO"
/// or "H2N". The first letter may be lower case.
/// [hydrogens] is null when the label names none. Returns null for anything
/// else, including "CO", whose capital O can't belong to the symbol, and
/// Ac, Pr and Ts, which are groups.
({ChemicalElement element, int? hydrogens})? parseAtomLabel(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || ambiguousLabels.containsKey(trimmed)) return null;
  final normalised = trimmed[0].toUpperCase() + trimmed.substring(1);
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

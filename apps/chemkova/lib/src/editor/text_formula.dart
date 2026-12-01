// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'atom_label.dart';

/// Reagents, solvents and other words chemists write in conditions that
/// read as no formula, or as the wrong one, matched whole and ignoring case.
/// Words that are words too, such as TEA, TEMPO or NaH (German for near),
/// are left out, and so are pH, Co and No, which mean more than one thing.
const reagentWords = [
  'THF', 'DMF', 'DCM', 'DMSO', 'DMAP', 'DME', 'DMA', 'NMP', 'HMPA', //
  'TMEDA', 'MeCN', 'MeOH', 'EtOH', 'iPrOH', 'tBuOH', 'EtOAc', 'AcOH', //
  'HCOOH', 'TFA', 'TFAA', 'TfOH', 'TsOH', 'PTSA', 'HCl', 'HBr', 'HF', //
  'HI', 'NaOH', 'KOH', 'LiOH', 'CsOH', 'NaCl', 'KCl', 'LiCl', 'KF', 'CsF', //
  'KI', 'NaI', 'Cs2CO3', 'OsO4', 'LAH', 'LDA', 'LiHMDS', 'NaHMDS', //
  'KHMDS', 'DIBAL', 'DIBAL-H', 'n-BuLi', 'nBuLi', 's-BuLi', 'sBuLi', //
  't-BuLi', 'tBuLi', 't-BuOK', 'tBuOK', 'KOtBu', 'NaOtBu', 'iPr2NEt', //
  'DIPEA', 'DBU', 'DABCO', 'Py', 'mCPBA', 'NBS', 'NIS', 'NCS', 'TBAF', //
  'TMSCl', 'TBSCl', 'TMSOTf', 'TBSOTf', 'DCC', 'EDC', 'HATU', 'AIBN', //
  'DDQ', 'PCC', 'NMO', 'DMP', 'IBX', 'Pd/C', 'D2O', 'CDCl3', 'CD2Cl2', //
  'CD3OD', 'CD3CN', 'C6D6', 'DMSO-d6', 'SN1', 'SN2', 'SNAr',
];

final _reagents = {for (final word in reagentWords) word.toLowerCase(): word};

/// Ligands written in small letters inside formulas, as in Pd2(dba)3,
/// Ni(cod)2 or Cu(acac)2.
const _ligands = {'dba', 'cod', 'acac', 'dppf', 'dppe', 'dppp', 'bpy', 'phen'};

/// [word] with the capitals it's meant with, when typed all in lower case,
/// or null to leave it. It's a formula when it has a count after a letter
/// or bracket, as in ch3, k2co3 or zn(oac)2, which plain words almost never
/// have, and reads completely as one without rare elements; or it's one of
/// [reagentWords], such as thf or n-buli. Parts joined by a hyphen, dash or
/// slash, as in h2o-thf, are read on their own, and a charge or brackets
/// around the word stay as they are. A part that reads as no formula but
/// starts with one keeps that start's case, with the rest as typed, so a
/// word doesn't fall back to lower case while it's typed, as "co2m" on the
/// way to "co2me" is CO2m.
String? autoFormulaCase(String word) {
  if (word.isEmpty || word != word.toLowerCase()) return null;
  String? cased(String part) => _digitAfterFormula.hasMatch(part)
      ? _formulaCase(part, onlyCommon: true)
      : null;
  final result = _cased(word, (part) {
    if (cased(part) case final whole?) return whole;
    for (var end = part.length - 1; end >= 2; end--) {
      if (cased(part.substring(0, end)) case final start?) {
        return start + part.substring(end);
      }
    }
    return null;
  });
  return result == word ? null : result;
}

/// [word] written as a formula, whatever its case, as the Format as
/// Formula button in a text's popup asks: such as "CO" for "co", "PPh3"
/// for "pph3" or "THF" for "thf". Parts that read as no formula stay as they are, and
/// null means none did.
String? formulaWordCase(String word) {
  final result = _cased(word.toLowerCase(), _formulaCase);
  return result == word.toLowerCase() ? null : result;
}

/// [word], in lower case, with [cased] applied to each part that isn't one
/// of [reagentWords].
String _cased(String word, String? Function(String part) cased) {
  final (lead, core, trail) = _peeled(word);
  if (core.isEmpty) return word;
  if (_reagents[core] case final known?) return '$lead$known$trail';
  final parts = core.split(_partSeparator);
  final separators = [
    for (final match in _partSeparator.allMatches(core)) match[0]!,
  ];
  final joined = StringBuffer();
  for (final (i, part) in parts.indexed) {
    if (i > 0) joined.write(separators[i - 1]);
    joined.write(_reagents[part] ?? cased(part) ?? part);
  }
  return '$lead$joined$trail';
}

final _partSeparator = RegExp(r'[-/·–—]');

final _digitAfterFormula = RegExp(r'[a-z)\]][0-9]');

/// [word] split into brackets that don't belong to it, as in "(thf", the
/// word itself, and a charge and such brackets after it, as in "cu2+" or
/// "h2o)".
(String, String, String) _peeled(String word) {
  var start = 0;
  var end = word.length;
  int count(String char) => word.substring(start, end).split(char).length - 1;
  while (start < end &&
      _closing.containsKey(word[start]) &&
      count(word[start]) > count(_closing[word[start]]!)) {
    start++;
  }
  while (end > start && '+-−'.contains(word[end - 1])) {
    end--;
  }
  while (end > start &&
      _opening.containsKey(word[end - 1]) &&
      count(word[end - 1]) > count(_opening[word[end - 1]]!)) {
    end--;
  }
  return (
    word.substring(0, start),
    word.substring(start, end),
    word.substring(end),
  );
}

const _closing = {'(': ')', '[': ']', '{': '}'};
const _opening = {')': '(', ']': '[', '}': '{'};

/// [text], in lower case, written as a formula, or null when it reads as
/// none. A formula is element symbols, groups ChemKova knows and ligands
/// such as dba, with counts after them and brackets, and may start with a
/// count, as in 5h2o. With [onlyCommon], readings with a two-letter element
/// that isn't common, such as Te or Cd, don't count.
///
/// Of the readings, it takes the one with the fewest small letters, not
/// counting those of groups, ligands or common elements such as Si or Cl,
/// then with the fewest capitals, then with the fewest small letters in
/// groups, then with its small letters as late as can be. So "co2" is CO2
/// rather than cobalt, "pph3" PPh3 rather than PPH3, and "caco3" CaCO3
/// rather than C–Ac–O3.
String? _formulaCase(String text, {bool onlyCommon = false}) {
  final first = _firstLetter(text);
  if (first == text.length || !_isLetter(text[first])) return null;
  final choices = [
    for (var i = first + 1; i < text.length; i++)
      if (_isLetter(text[i])) i,
  ];
  if (choices.length > _maxChoices) return null;
  String? best;
  _Rank? bestRank;
  for (var mask = 0; mask < 1 << choices.length; mask++) {
    final small = {
      for (var bit = 0; bit < choices.length; bit++)
        if (mask & (1 << bit) != 0) choices[bit],
    };
    final candidate = String.fromCharCodes([
      for (var i = 0; i < text.length; i++)
        (small.contains(i) ? text[i] : text[i].toUpperCase()).codeUnitAt(0),
    ]);
    final cost = _cost(candidate);
    if (cost == null || (onlyCommon && cost.$1 > 0)) continue;
    final rank = (
      cost.$1,
      choices.length - small.length,
      cost.$2,
      small.toList()..sort((a, b) => b - a),
    );
    if (bestRank == null || _ranksBefore(rank, bestRank)) {
      (best, bestRank) = (candidate, rank);
    }
  }
  return best;
}

typedef _Rank = (int, int, int, List<int>);

/// Letters that may be small, at most, so a long word doesn't try
/// thousands of readings.
const _maxChoices = 12;

int _firstLetter(String text) {
  var i = 0;
  while (i < text.length && _isDigit(text[i])) {
    i++;
  }
  return i;
}

/// The cheapest way to read [candidate] as a formula, as the small letters
/// outside groups, ligands and common elements, then the small letters in
/// groups; or null if it can't be read as one.
(int, int)? _cost(String candidate) {
  if (!_bracketsBalanced(candidate)) return null;
  final start = _firstLetter(candidate);
  final best = List<(int, int)?>.filled(candidate.length + 1, null);
  // Whether a reading up to there ends with something a count may follow.
  final countable = List<bool>.filled(candidate.length + 1, false);
  best[start] = (0, 0);
  void reach(int at, (int, int) cost, {required bool canCount}) {
    final known = best[at];
    if (known == null ||
        cost.$1 < known.$1 ||
        (cost.$1 == known.$1 && cost.$2 < known.$2)) {
      best[at] = cost;
    }
    if (canCount) countable[at] = true;
  }

  for (var i = start; i < candidate.length; i++) {
    final cost = best[i];
    if (cost == null) continue;
    final char = candidate[i];
    if (_closing.containsKey(char)) reach(i + 1, cost, canCount: false);
    if (_opening.containsKey(char)) reach(i + 1, cost, canCount: true);
    if (_isDigit(char) && countable[i]) {
      var end = i;
      while (end < candidate.length && _isDigit(candidate[end])) {
        end++;
      }
      reach(end, cost, canCount: false);
    }
    if (_isUpper(char) && ChemicalElement.tryParse(char) != null) {
      reach(i + 1, cost, canCount: true);
    }
    if (i + 2 <= candidate.length) {
      final symbol = candidate.substring(i, i + 2);
      if (_isUpper(symbol[0]) &&
          _isLower(symbol[1]) &&
          ChemicalElement.tryParse(symbol) != null) {
        final rare = commonElements.contains(symbol) ? 0 : 1;
        reach(i + 2, (cost.$1 + rare, cost.$2), canCount: true);
      }
    }
    for (var end = i + 2; end <= candidate.length; end++) {
      if (end - i > _longestGroup) break;
      final part = candidate.substring(i, end);
      if (_ligands.contains(part)) reach(end, cost, canCount: true);
      if (tableSpellingIgnoringCase(part) == part) {
        final small = part.split('').where(_isLower).length;
        reach(end, (cost.$1, cost.$2 + small), canCount: true);
      }
    }
  }
  return best[candidate.length];
}

const _longestGroup = 6;

bool _bracketsBalanced(String text) {
  final open = <String>[];
  for (final char in text.split('')) {
    if (_closing.containsKey(char)) open.add(char);
    if (_opening[char] case final opening?) {
      if (open.isEmpty || open.removeLast() != opening) return false;
    }
  }
  return open.isEmpty;
}

bool _ranksBefore(_Rank a, _Rank b) {
  if (a.$1 != b.$1) return a.$1 < b.$1;
  if (a.$2 != b.$2) return a.$2 < b.$2;
  if (a.$3 != b.$3) return a.$3 < b.$3;
  for (var i = 0; i < a.$4.length && i < b.$4.length; i++) {
    if (a.$4[i] != b.$4[i]) return a.$4[i] > b.$4[i];
  }
  return false;
}

bool _isLetter(String char) => char.toLowerCase() != char.toUpperCase();

bool _isUpper(String char) => _isLetter(char) && char == char.toUpperCase();

bool _isLower(String char) => _isLetter(char) && char == char.toLowerCase();

bool _isDigit(String char) =>
    char.codeUnitAt(0) >= 0x30 && char.codeUnitAt(0) <= 0x39;

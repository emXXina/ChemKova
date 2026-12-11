// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

final class ChemicalElement {
  const ChemicalElement._(this.symbol, this.atomicNumber);

  final String symbol;
  final int atomicNumber;

  static final Map<String, ChemicalElement> _bySymbol = {
    for (var i = 0; i < _symbols.length; i++)
      _symbols[i]: ChemicalElement._(_symbols[i], i + 1),
  };

  /// [symbol] is case-sensitive, so "CO" is not "Co".
  static ChemicalElement? tryParse(String symbol) => _bySymbol[symbol];

  /// [symbol] is case-sensitive, so "CO" is not "Co".
  static ChemicalElement parse(String symbol) =>
      _bySymbol[symbol] ??
      (throw ArgumentError.value(symbol, 'symbol', 'Unknown element'));

  @override
  String toString() => symbol;

  /// Whether [massNumber] could be one of this element's isotopes: at
  /// least its atomic number, and not far beyond its heaviest known one.
  /// Loose on purpose, so that a count typed before a symbol, as the 2
  /// before the O of H₂O read backwards, isn't taken for a mass number,
  /// while any isotope a chemist might label is.
  bool hasPlausibleMassNumber(int massNumber) =>
      massNumber >= atomicNumber && massNumber <= 3 * atomicNumber + 2;
}

const List<String> _symbols = [
  'H', 'He', 'Li', 'Be', 'B', 'C', 'N', 'O', 'F', 'Ne', //
  'Na', 'Mg', 'Al', 'Si', 'P', 'S', 'Cl', 'Ar', 'K', 'Ca', //
  'Sc', 'Ti', 'V', 'Cr', 'Mn', 'Fe', 'Co', 'Ni', 'Cu', 'Zn', //
  'Ga', 'Ge', 'As', 'Se', 'Br', 'Kr', 'Rb', 'Sr', 'Y', 'Zr', //
  'Nb', 'Mo', 'Tc', 'Ru', 'Rh', 'Pd', 'Ag', 'Cd', 'In', 'Sn', //
  'Sb', 'Te', 'I', 'Xe', 'Cs', 'Ba', 'La', 'Ce', 'Pr', 'Nd', //
  'Pm', 'Sm', 'Eu', 'Gd', 'Tb', 'Dy', 'Ho', 'Er', 'Tm', 'Yb', //
  'Lu', 'Hf', 'Ta', 'W', 'Re', 'Os', 'Ir', 'Pt', 'Au', 'Hg', //
  'Tl', 'Pb', 'Bi', 'Po', 'At', 'Rn', 'Fr', 'Ra', 'Ac', 'Th', //
  'Pa', 'U', 'Np', 'Pu', 'Am', 'Cm', 'Bk', 'Cf', 'Es', 'Fm', //
  'Md', 'No', 'Lr', 'Rf', 'Db', 'Sg', 'Bh', 'Hs', 'Mt', 'Ds', //
  'Rg', 'Cn', 'Nh', 'Fl', 'Mc', 'Lv', 'Ts', 'Og', //
];

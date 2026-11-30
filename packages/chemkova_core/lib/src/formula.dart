// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'abbreviations.dart';
import 'chemical_element.dart';
import 'molecule.dart';
import 'placeholders.dart';

/// A structure's molecular formula with its molar mass, as written under
/// it in a scheme.
final class MolecularFormula {
  const MolecularFormula._(
    this.parts,
    this.charge,
    this.molarMass,
    this.otherLabels,
    this.hasIsotopes,
    this.withoutWeight,
  );

  /// Symbols with their counts in Hill order: C, then H, then the others
  /// alphabetically, or all alphabetically without carbon. Labels that
  /// aren't elements or known groups, such as R, come last as written.
  final List<(String, int)> parts;

  final int charge;

  /// In g/mol from standard atomic weights, or null when [otherLabels],
  /// [hasIsotopes] or [withoutWeight] leave it unknown. Electrons gained
  /// or lost by a charge are left out, as they're too light to show.
  final double? molarMass;

  /// Labels that are neither elements nor groups ChemKova knows, such as R
  /// or free text, which have no mass.
  final List<String> otherLabels;

  /// Whether atoms are given as one isotope, whose mass the standard
  /// atomic weights don't give.
  final bool hasIsotopes;

  /// Elements without a standard atomic weight, as they have no stable
  /// isotopes, such as technetium.
  final List<ChemicalElement> withoutWeight;

  @override
  String toString() => [
    for (final (symbol, count) in parts) count == 1 ? symbol : '$symbol$count',
    switch (charge) {
      0 => '',
      1 => '+',
      -1 => '-',
      > 0 => '$charge+',
      _ => '${-charge}-',
    },
  ].join();
}

/// The formula of the structure made of [atomIds], with known groups such
/// as OMe counted as their atoms, as SMILES writes them, and hydrogens
/// filled in where the valence leaves room, as SMILES does. Attachment
/// points stand for a bond, not an atom, so they're left out.
MolecularFormula molecularFormula(Molecule molecule, Iterable<int> atomIds) {
  final ids = atomIds.toSet();
  final expanded = expandAbbreviations(
    Molecule(
      atoms: {for (final id in ids) id: molecule.atoms[id]!},
      bonds: {
        for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
          if (ids.contains(bond.begin) && ids.contains(bond.end)) id: bond,
      },
    ),
  );

  final elements = <ChemicalElement, int>{};
  final others = <String, int>{};
  var hydrogens = 0;
  var charge = 0;
  var hasIsotopes = false;
  for (final MapEntry(key: id, value: atom) in expanded.atoms.entries) {
    charge += atom.charge;
    if (isAttachmentPoint(atom)) continue;
    if (atom.alias case final alias?) {
      others.update(alias, (count) => count + 1, ifAbsent: () => 1);
      hydrogens += atom.explicitHydrogens ?? 0;
      continue;
    }
    elements.update(atom.element, (count) => count + 1, ifAbsent: () => 1);
    hydrogens += expanded.hydrogenCount(id);
    if (atom.isotope != null) hasIsotopes = true;
  }
  if (hydrogens > 0) {
    elements.update(
      ChemicalElement.parse('H'),
      (count) => count + hydrogens,
      ifAbsent: () => hydrogens,
    );
  }

  final symbols = elements.keys.map((element) => element.symbol).toList();
  final hasCarbon = symbols.contains('C');
  int hillRank(String symbol) => !hasCarbon
      ? 0
      : switch (symbol) {
          'C' => 0,
          'H' => 1,
          _ => 2,
        };
  symbols.sort((a, b) {
    final byRank = hillRank(a).compareTo(hillRank(b));
    return byRank != 0 ? byRank : a.compareTo(b);
  });
  final counts = {
    for (final MapEntry(key: element, value: count) in elements.entries)
      element.symbol: count,
  };

  final withoutWeight = [
    for (final element in elements.keys)
      if (standardAtomicWeight(element) == null) element,
  ];
  final molarMass = others.isEmpty && !hasIsotopes && withoutWeight.isEmpty
      ? elements.entries.fold(
          0.0,
          (sum, entry) => sum + standardAtomicWeight(entry.key)! * entry.value,
        )
      : null;
  final otherLabels = others.keys.toList()..sort();
  return MolecularFormula._(
    [
      for (final symbol in symbols) (symbol, counts[symbol]!),
      for (final label in otherLabels) (label, others[label]!),
    ],
    charge,
    molarMass,
    otherLabels,
    hasIsotopes,
    withoutWeight,
  );
}

/// In g/mol, or null for elements without stable isotopes, which have
/// none.
double? standardAtomicWeight(ChemicalElement element) =>
    _standardAtomicWeights[element.symbol];

/// IUPAC's standard atomic weights, with its conventional values for the
/// elements it gives as an interval, such as 1.008 for hydrogen, as
/// chemists' tables and molar masses in papers use them.
const Map<String, double> _standardAtomicWeights = {
  'H': 1.008, 'He': 4.002602, 'Li': 6.94, 'Be': 9.0121831, //
  'B': 10.81, 'C': 12.011, 'N': 14.007, 'O': 15.999, //
  'F': 18.998403163, 'Ne': 20.1797, 'Na': 22.98976928, 'Mg': 24.305, //
  'Al': 26.9815384, 'Si': 28.085, 'P': 30.973761998, 'S': 32.06, //
  'Cl': 35.45, 'Ar': 39.95, 'K': 39.0983, 'Ca': 40.078, //
  'Sc': 44.955907, 'Ti': 47.867, 'V': 50.9415, 'Cr': 51.9961, //
  'Mn': 54.938043, 'Fe': 55.845, 'Co': 58.933194, 'Ni': 58.6934, //
  'Cu': 63.546, 'Zn': 65.38, 'Ga': 69.723, 'Ge': 72.630, //
  'As': 74.921595, 'Se': 78.971, 'Br': 79.904, 'Kr': 83.798, //
  'Rb': 85.4678, 'Sr': 87.62, 'Y': 88.905838, 'Zr': 91.224, //
  'Nb': 92.90637, 'Mo': 95.95, 'Ru': 101.07, 'Rh': 102.90549, //
  'Pd': 106.42, 'Ag': 107.8682, 'Cd': 112.414, 'In': 114.818, //
  'Sn': 118.710, 'Sb': 121.760, 'Te': 127.60, 'I': 126.90447, //
  'Xe': 131.293, 'Cs': 132.90545196, 'Ba': 137.327, 'La': 138.90547, //
  'Ce': 140.116, 'Pr': 140.90766, 'Nd': 144.242, 'Sm': 150.36, //
  'Eu': 151.964, 'Gd': 157.25, 'Tb': 158.925354, 'Dy': 162.500, //
  'Ho': 164.930329, 'Er': 167.259, 'Tm': 168.934219, 'Yb': 173.045, //
  'Lu': 174.9668, 'Hf': 178.49, 'Ta': 180.94788, 'W': 183.84, //
  'Re': 186.207, 'Os': 190.23, 'Ir': 192.217, 'Pt': 195.084, //
  'Au': 196.966570, 'Hg': 200.592, 'Tl': 204.38, 'Pb': 207.2, //
  'Bi': 208.98040, 'Th': 232.0377, 'Pa': 231.03588, 'U': 238.02891, //
};

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'abbreviations.dart';
import 'chemical_element.dart';
import 'molecule.dart';
import 'placeholders.dart';

/// One part of a formula: an element's symbol with its count, as the
/// natural mixture of isotopes, or as the one isotope whose mass number
/// [isotope] gives, written raised before the symbol, as ¹³C. Deuterium and
/// tritium are written D and T instead, with no mass number.
typedef FormulaPart = ({String symbol, int? isotope, int count});

/// A structure's molecular formula with its molar mass, as written under
/// it in a scheme.
final class MolecularFormula {
  const MolecularFormula._(
    this.parts,
    this.charge,
    this.molarMass,
    this.otherLabels,
    this.unknownIsotopes,
    this.withoutWeight,
  );

  /// Symbols with their counts in Hill order: C, then H, then the others
  /// alphabetically, or all alphabetically without carbon. An element's
  /// isotopes come before it, by mass number, as ¹³CC₂H₈, since a raised
  /// mass number right after a count would be stacked on it in a text,
  /// while D and T come after H, as the letters they are. Labels that
  /// aren't elements or known groups, such as R, come last as written.
  final List<FormulaPart> parts;

  final int charge;

  /// In g/mol from standard atomic weights, and isotopes' atomic masses
  /// for atoms given as one isotope, or null when [otherLabels],
  /// [unknownIsotopes] or [withoutWeight] leave it unknown. Electrons
  /// gained or lost by a charge are left out, as they're too light to show.
  final double? molarMass;

  /// Labels that are neither elements nor groups ChemKova knows, such as R
  /// or free text, which have no mass.
  final List<String> otherLabels;

  /// Isotopes whose mass ChemKova's table doesn't hold, each as its
  /// element and mass number.
  final List<(ChemicalElement, int)> unknownIsotopes;

  /// Elements without a standard atomic weight, as they have no stable
  /// isotopes, such as technetium.
  final List<ChemicalElement> withoutWeight;

  @override
  String toString() => [
    for (final (:symbol, :isotope, :count) in parts)
      '${isotope ?? ''}$symbol${count == 1 ? '' : count}',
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

  final hydrogen = ChemicalElement.parse('H');
  final counts = <(ChemicalElement, int?), int>{};
  final others = <String, int>{};
  var hydrogens = 0;
  var charge = 0;
  for (final MapEntry(key: id, value: atom) in expanded.atoms.entries) {
    charge += atom.charge;
    if (isAttachmentPoint(atom)) continue;
    // A metal counts as its element, its ligands as a label beside it.
    if (placeholderOf(atom)?.element case final element?) {
      counts.update((element, null), (count) => count + 1, ifAbsent: () => 1);
      if (placeholderOf(atom)!.ligandLabel case final ligands?) {
        others.update(ligands, (count) => count + 1, ifAbsent: () => 1);
      }
      continue;
    }
    if (atom.alias case final alias?) {
      others.update(alias, (count) => count + 1, ifAbsent: () => 1);
      hydrogens += atom.explicitHydrogens ?? 0;
      continue;
    }
    counts.update(
      (atom.element, atom.isotope),
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    hydrogens += expanded.hydrogenCount(id);
  }
  if (hydrogens > 0) {
    counts.update(
      (hydrogen, null),
      (count) => count + hydrogens,
      ifAbsent: () => hydrogens,
    );
  }

  final hasCarbon = counts.keys.any((key) => key.$1.symbol == 'C');
  int hillRank(String symbol) => !hasCarbon
      ? 0
      : switch (symbol) {
          'C' => 0,
          'H' => 1,
          _ => 2,
        };
  final keys = counts.keys.toList()
    ..sort((a, b) {
      final byRank = hillRank(a.$1.symbol).compareTo(hillRank(b.$1.symbol));
      if (byRank != 0) return byRank;
      final bySymbol = a.$1.symbol.compareTo(b.$1.symbol);
      if (bySymbol != 0) return bySymbol;
      return _isotopeOrder(a).compareTo(_isotopeOrder(b));
    });

  final withoutWeight = <ChemicalElement>[];
  final unknownIsotopes = <(ChemicalElement, int)>[];
  var mass = 0.0;
  for (final MapEntry(key: (element, isotope), value: count)
      in counts.entries) {
    final weight = isotope == null
        ? standardAtomicWeight(element)
        : isotopeMass(element, isotope);
    if (weight == null) {
      if (isotope == null) {
        withoutWeight.add(element);
      } else {
        unknownIsotopes.add((element, isotope));
      }
    } else {
      mass += weight * count;
    }
  }
  final molarMass =
      others.isEmpty && unknownIsotopes.isEmpty && withoutWeight.isEmpty
      ? mass
      : null;
  final otherLabels = others.keys.toList()..sort();
  return MolecularFormula._(
    [
      for (final key in keys)
        switch (key) {
          (final element, 2) when element == hydrogen => (
            symbol: 'D',
            isotope: null,
            count: counts[key]!,
          ),
          (final element, 3) when element == hydrogen => (
            symbol: 'T',
            isotope: null,
            count: counts[key]!,
          ),
          (final element, final isotope) => (
            symbol: element.symbol,
            isotope: isotope,
            count: counts[key]!,
          ),
        },
      for (final label in otherLabels)
        (symbol: label, isotope: null, count: others[label]!),
    ],
    charge,
    molarMass,
    otherLabels,
    unknownIsotopes,
    withoutWeight,
  );
}

/// Where an isotope goes among its element's entries: D and T after H,
/// other isotopes before the natural mixture, by mass number.
int _isotopeOrder((ChemicalElement, int?) key) => switch (key) {
  (final element, final isotope?) when element.symbol == 'H' => isotope,
  (_, final isotope?) => isotope,
  (final element, null) => element.symbol == 'H' ? 0 : 1 << 20,
};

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

/// The atomic mass of [element]'s isotope with [massNumber] in g/mol, or
/// null for one the table doesn't hold.
double? isotopeMass(ChemicalElement element, int massNumber) =>
    _isotopeMasses[element.symbol]?[massNumber];

/// Atomic masses of the isotopes chemists label with or measure: the
/// NMR-active and tracer nuclides, and each element's common ones, from
/// the Atomic Mass Evaluation (AME2020), to the five decimals a molar mass
/// rounded to two needs, checked against NIST's Atomic Weights and
/// Isotopic Compositions on 2026-12-11. Hydrogen's are D and T in formulas.
const Map<String, Map<int, double>> _isotopeMasses = {
  'H': {1: 1.00783, 2: 2.01410, 3: 3.01605},
  'He': {3: 3.01603, 4: 4.00260},
  'Li': {6: 6.01512, 7: 7.01600},
  'Be': {9: 9.01218},
  'B': {10: 10.01294, 11: 11.00931},
  'C': {12: 12.00000, 13: 13.00335, 14: 14.00324},
  'N': {14: 14.00307, 15: 15.00011},
  'O': {16: 15.99491, 17: 16.99913, 18: 17.99916},
  'F': {18: 18.00094, 19: 18.99840},
  'Ne': {20: 19.99244, 22: 21.99139},
  'Na': {22: 21.99444, 23: 22.98977},
  'Mg': {24: 23.98504, 25: 24.98584, 26: 25.98259},
  'Al': {27: 26.98154},
  'Si': {28: 27.97693, 29: 28.97649, 30: 29.97377},
  'P': {31: 30.97376, 32: 31.97391},
  'S': {
    32: 31.97207,
    33: 32.97146,
    34: 33.96787,
    35: 34.96903,
    36: 35.96708,
  },
  'Cl': {35: 34.96885, 36: 35.96831, 37: 36.96590},
  'Ar': {40: 39.96238},
  'K': {39: 38.96371, 40: 39.96400, 41: 40.96183},
  'Ca': {40: 39.96259, 43: 42.95877, 44: 43.95548},
  'Sc': {45: 44.95591},
  'Ti': {47: 46.95176, 48: 47.94794, 49: 48.94787},
  'V': {51: 50.94396},
  'Cr': {52: 51.94051, 53: 52.94065},
  'Mn': {55: 54.93804},
  'Fe': {54: 53.93961, 56: 55.93494, 57: 56.93539, 58: 57.93327},
  'Co': {59: 58.93319, 60: 59.93382},
  'Ni': {58: 57.93534, 60: 59.93079},
  'Cu': {63: 62.92960, 64: 63.92976, 65: 64.92779},
  'Zn': {64: 63.92914, 66: 65.92603, 67: 66.92713, 68: 67.92484},
  'Ga': {67: 66.92820, 68: 67.92798, 69: 68.92557, 71: 70.92470},
  'Ge': {73: 72.92346, 74: 73.92118},
  'As': {75: 74.92159},
  'Se': {
    74: 73.92248,
    76: 75.91921,
    77: 76.91991,
    78: 77.91731,
    80: 79.91652,
  },
  'Br': {79: 78.91834, 81: 80.91629},
  'Kr': {84: 83.91150},
  'Rb': {85: 84.91179, 87: 86.90918},
  'Sr': {86: 85.90926, 87: 86.90888, 88: 87.90561, 90: 89.90773},
  'Y': {89: 88.90584, 90: 89.90714},
  'Zr': {89: 88.90888, 90: 89.90470},
  'Nb': {93: 92.90637},
  'Mo': {95: 94.90584, 98: 97.90540, 99: 98.90771},
  'Tc': {99: 98.90625},
  'Ru': {101: 100.90558, 102: 101.90434},
  'Rh': {103: 102.90550},
  'Pd': {105: 104.90508, 106: 105.90348},
  'Ag': {107: 106.90509, 109: 108.90476},
  'Cd': {111: 110.90418, 112: 111.90276, 113: 112.90441, 114: 113.90337},
  'In': {111: 110.90511, 113: 112.90406, 115: 114.90388},
  'Sn': {117: 116.90295, 119: 118.90331, 120: 119.90220},
  'Sb': {121: 120.90381, 123: 122.90421},
  'Te': {125: 124.90443, 128: 127.90446, 130: 129.90622},
  'I': {
    123: 122.90559,
    125: 124.90463,
    127: 126.90447,
    129: 128.90498,
    131: 130.90613,
  },
  'Xe': {129: 128.90478, 131: 130.90508, 132: 131.90416},
  'Cs': {133: 132.90545, 137: 136.90709},
  'Ba': {137: 136.90583, 138: 137.90525},
  'La': {139: 138.90636},
  'Ce': {140: 139.90544},
  'Eu': {151: 150.91986, 153: 152.92124},
  'Gd': {155: 154.92263, 157: 156.92397},
  'Tb': {159: 158.92535},
  'Lu': {175: 174.94078, 177: 176.94376},
  'Hf': {178: 177.94371},
  'Ta': {181: 180.94800},
  'W': {182: 181.94820, 183: 182.95022, 184: 183.95093, 186: 185.95436},
  'Re': {185: 184.95295, 186: 185.95499, 187: 186.95575, 188: 187.95811},
  'Os': {187: 186.95575, 189: 188.95814, 192: 191.96148},
  'Ir': {191: 190.96059, 193: 192.96292},
  'Pt': {194: 193.96268, 195: 194.96479, 196: 195.96495},
  'Au': {197: 196.96657, 198: 197.96824},
  'Hg': {199: 198.96828, 200: 199.96833, 201: 200.97030, 202: 201.97064},
  'Tl': {203: 202.97234, 205: 204.97443},
  'Pb': {204: 203.97304, 206: 205.97447, 207: 206.97590, 208: 207.97665},
  'Bi': {209: 208.98040},
  'Ra': {223: 223.01850, 226: 226.02541},
  'Ac': {225: 225.02323, 227: 227.02775},
  'Th': {232: 232.03806},
  'U': {233: 233.03964, 235: 235.04393, 238: 238.05079},
  'Pu': {239: 239.05216},
};

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'chemical_element.dart';

/// Metals, noble gases and hydrogen itself are left out on purpose: drawing
/// "Fe" or "Na" must never add hydrogens that the user did not draw.
const Map<String, int> _valenceElectrons = {
  'B': 3, 'C': 4, 'N': 5, 'O': 6, 'F': 7, //
  'Si': 4, 'P': 5, 'S': 6, 'Cl': 7, //
  'Ge': 4, 'As': 5, 'Se': 6, 'Br': 7, //
  'Sb': 5, 'Te': 6, 'I': 7, //
};

/// A charged atom behaves like its isoelectronic neighbour, so N+ behaves like
/// C and O- behaves like F. Only elements past the second period can expand
/// their octet. An empty list means the element has no valence model.
List<int> _hydrogenFillValences(ChemicalElement element, int charge) {
  final electrons = _valenceElectrons[element.symbol];
  if (electrons == null) return const [];

  final effective = electrons - charge;
  if (effective <= 0 || effective >= 8) return const [0];

  final canExpand = element.atomicNumber > 10;
  return switch (effective) {
    5 => canExpand ? const [3, 5] : const [3],
    6 => canExpand ? const [2, 4, 6] : const [2],
    7 => const [1],
    _ => [effective],
  };
}

int implicitHydrogenCount(
  ChemicalElement element, {
  required int bondOrderSum,
  int charge = 0,
  int radicalElectrons = 0,
}) {
  final used = bondOrderSum + radicalElectrons;
  for (final valence in _hydrogenFillValences(element, charge)) {
    if (valence >= used) return valence - used;
  }
  return 0;
}

/// The numbers of bonds an element usually forms with this charge, counting
/// hydrogens and double bonds twice, smallest first. Empty if the element has
/// no valence model.
List<int> typicalValences(ChemicalElement element, int charge) {
  // Hydrogen has no fill valences, so a drawn H never gains hydrogens, but it
  // still forms only one bond. H+ and H- form none.
  if (element.atomicNumber == 1) return charge == 0 ? const [1] : const [0];
  final fill = _hydrogenFillValences(element, charge);
  // Hypervalent halogens such as perchlorate are valid, but hydrogens never
  // fill those higher states, so they are not listed in the fill table.
  if (fill.length == 1 && fill.single == 1 && element.atomicNumber > 10) {
    return const [1, 3, 5, 7];
  }
  return fill;
}

/// Null if the element has no valence model.
int? maximumValence(ChemicalElement element, int charge) {
  final valences = typicalValences(element, charge);
  return valences.isEmpty ? null : valences.last;
}

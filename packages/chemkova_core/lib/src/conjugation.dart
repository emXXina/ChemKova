// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'molecule.dart';
import 'placeholders.dart';

/// Larger rings are rare and slow to search for; [18]annulene, the largest
/// aromatic ring chemists usually draw, fits easily.
const _maxRingSize = 24;

/// For each bond, the shortest ring through it, as its atoms in order round
/// it, each ring once. Fused rings each show up through a bond of their own,
/// as both of naphthalene's do. Partial bonds close no rings.
List<List<int>> findRings(Molecule molecule) {
  final rings = <List<int>>[];
  final seen = <String>{};
  for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
    if (bond.order.isPartial) continue;
    final path = _shortestPath(molecule, bond.begin, bond.end, id);
    if (path == null) continue;
    if (seen.add(_ringKey(path))) rings.add(path);
  }
  return rings;
}

String _ringKey(List<int> ring) => ([...ring]..sort()).join(',');

List<int>? _shortestPath(Molecule molecule, int from, int to, int skipped) {
  final previous = <int, int>{from: from};
  var frontier = [from];
  for (var depth = 1; depth < _maxRingSize && frontier.isNotEmpty; depth++) {
    final next = <int>[];
    for (final atomId in frontier) {
      for (final bondId in molecule.bondIdsOf(atomId)) {
        final bond = molecule.bonds[bondId]!;
        if (bondId == skipped || bond.order.isPartial) continue;
        final other = bond.otherAtom(atomId);
        if (previous.containsKey(other)) continue;
        previous[other] = atomId;
        if (other == to) {
          final path = [to];
          while (path.last != from) {
            path.add(previous[path.last]!);
          }
          return path;
        }
        next.add(other);
      }
    }
    frontier = next;
  }
  return null;
}

/// The bonds of [ring], in order round it, from its first atom to its
/// second.
List<int> ringBonds(Molecule molecule, List<int> ring) => [
  for (var i = 0; i < ring.length; i++)
    _bondBetween(molecule, ring[i], ring[(i + 1) % ring.length])!,
];

int? _bondBetween(Molecule molecule, int a, int b) {
  for (final id in molecule.bondIdsOf(a)) {
    if (molecule.bonds[id]!.otherAtom(a) == b) return id;
  }
  return null;
}

/// The rings of [molecule] that are aromatic by Hückel's rule, with 4n + 2
/// π electrons, counted from the Kekulé structure as drawn:
///
/// - an atom in a double bond of the ring system gives 1, as each carbon of
///   benzene or the nitrogen of pyridine;
/// - an atom with a lone pair and no double bond gives 2, as the NH of
///   pyrrole, the O of furan, the S of thiophene or the carbanion of the
///   cyclopentadienyl anion;
/// - an atom with an empty p orbital gives 0, as the carbocation of the
///   tropylium ion or a boron with three bonds;
/// - an atom with a double bond out of the ring to O, N or S gives 0, as the
///   C=O carbons of 2-pyridone, uracil or tropone, which pull its electrons
///   out of the ring, as RDKit counts them.
///
/// Any other atom, such as a CH₂, or a C=C out of the ring as in fulvene,
/// makes its ring non-aromatic. Fused rings count the double bonds they
/// share for both, so naphthalene's rings are both aromatic; two fused rings
/// that aren't aromatic alone are both aromatic if their outline is, as in
/// azulene. Rings with triple or partial bonds, aliases or R groups aren't
/// aromatic.
///
/// With [missingCharges], a ring is aromatic too if it would be with a +
/// or − on its uncharged carbons that have one π electron, carbon radicals
/// and carbons whose fixed hydrogens leave them a bond short, as the C₅H₅
/// ring of ferrocene, which is drawn without the charge of C₅H₅⁻. Drawings
/// use this, so such a ring keeps its circle while a warning asks for the
/// charge ([chargesMissing]); SMILES doesn't, and writes it in Kekulé form.
List<List<int>> aromaticRings(
  Molecule molecule, {
  bool missingCharges = false,
}) {
  var candidates = [
    for (final ring in findRings(molecule))
      if (_mayBeAromatic(molecule, ring)) ring,
  ];
  Map<int, int?> electrons;
  // Dropping a ring can change what its neighbours' atoms count, as a double
  // bond into it then points out of the ring system, so repeat until none
  // is dropped.
  while (true) {
    final systemBonds = {
      for (final ring in candidates) ...ringBonds(molecule, ring),
    };
    electrons = {
      for (final ring in candidates)
        for (final id in ring)
          id: _piElectrons(
            molecule,
            id,
            systemBonds,
            missingCharges: missingCharges,
          ),
    };
    final kept = [
      for (final ring in candidates)
        if (ring.every((id) => electrons[id] != null)) ring,
    ];
    if (kept.length == candidates.length) break;
    candidates = kept;
  }

  // Each atom missing a charge gives 0 or 2 instead of its 1.
  bool huckel(Iterable<int> atoms) {
    final count = atoms.fold(0, (sum, id) => sum + electrons[id]!);
    final open = missingCharges
        ? atoms.where((id) => _missesCharge(molecule, id)).length
        : 0;
    for (var k = 0; k <= open; k++) {
      final total = count - open + 2 * k;
      if (total >= 2 && (total - 2) % 4 == 0) return true;
    }
    return false;
  }

  final aromatic = <int>{
    for (var i = 0; i < candidates.length; i++)
      if (huckel(candidates[i])) i,
  };
  for (var i = 0; i < candidates.length; i++) {
    for (var j = i + 1; j < candidates.length; j++) {
      if (aromatic.contains(i) || aromatic.contains(j)) continue;
      final shared = ringBonds(
        molecule,
        candidates[i],
      ).toSet().intersection(ringBonds(molecule, candidates[j]).toSet());
      if (shared.isEmpty) continue;
      if (huckel({...candidates[i], ...candidates[j]})) {
        aromatic.addAll([i, j]);
      }
    }
  }
  return [
    for (var i = 0; i < candidates.length; i++)
      if (aromatic.contains(i)) candidates[i],
  ];
}

bool _mayBeAromatic(Molecule molecule, List<int> ring) =>
    ringBonds(molecule, ring).every((id) {
      final order = molecule.bonds[id]!.order;
      return order == BondOrder.single || order == BondOrder.double;
    }) &&
    ring.every((id) => _isPlainElement(molecule.atoms[id]!));

bool _isPlainElement(Atom atom) =>
    atom.alias == null &&
    placeholderOf(atom) == null &&
    !isAttachmentPoint(atom);

const _aromaticElements = {'B', 'C', 'N', 'O', 'P', 'S', 'As', 'Se'};

/// Exocyclic double bonds to these take the ring atom's π electron out of
/// the ring, leaving it an empty p orbital, as in 2-pyridone.
const _electronegative = {'N', 'O', 'S', 'Se'};

/// The π electrons [atomId] gives a ring whose system has [systemBonds], or
/// null if it can't be part of an aromatic ring. With [missingCharges], 1
/// for a carbon a bond short, as [aromaticRings] counts it.
int? _piElectrons(
  Molecule molecule,
  int atomId,
  Set<int> systemBonds, {
  bool missingCharges = false,
}) {
  final atom = molecule.atoms[atomId]!;
  final symbol = atom.element.symbol;
  if (!_aromaticElements.contains(symbol)) return null;
  int? doubleBond;
  var connections =
      molecule.hydrogenCount(atomId) +
      molecule.transitionStateValence(atomId);
  for (final id in molecule.bondIdsOf(atomId)) {
    final order = molecule.bonds[id]!.order;
    if (order.isPartial) continue;
    connections++;
    if (order == BondOrder.triple) return null;
    if (order == BondOrder.double) {
      if (doubleBond != null) return null;
      doubleBond = id;
    }
  }
  if (doubleBond != null) {
    if (systemBonds.contains(doubleBond)) return 1;
    final partner = molecule
        .atoms[molecule.bonds[doubleBond]!.otherAtom(atomId)]!
        .element
        .symbol;
    return _electronegative.contains(partner) ? 0 : null;
  }
  if (missingCharges && _isShortCarbon(atom, connections)) return 1;
  return _lonePairOrEmpty(atom, connections);
}

/// Whether [atomId] is an uncharged carbon with one π electron and no
/// double bond, a radical or a bond short, which a + or − would give an
/// empty p orbital or a lone pair.
bool _missesCharge(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  if (atom.element.symbol != 'C' || atom.charge != 0) return false;
  var connections =
      molecule.hydrogenCount(atomId) +
      molecule.transitionStateValence(atomId);
  for (final id in molecule.bondIdsOf(atomId)) {
    final order = molecule.bonds[id]!.order;
    if (order.isPartial) continue;
    if (order != BondOrder.single) return false;
    connections++;
  }
  return connections == 3 &&
      (atom.radical == Radical.doublet || _isShortCarbon(atom, connections));
}

/// An uncharged carbon without a radical whose fixed hydrogens leave it
/// three connections, a bond short: a radical in all but name.
bool _isShortCarbon(Atom atom, int connections) =>
    atom.element.symbol == 'C' &&
    atom.charge == 0 &&
    atom.radical == Radical.none &&
    connections == 3;

/// The atoms of rings drawn with a circle that are aromatic only with a
/// charge on them (see [aromaticRings]), each with the charge its ring
/// needs there: 1 or −1, or 0 where the ring has several such atoms, which
/// could share it out in more than one way.
Map<int, int> chargesMissing(Molecule molecule) {
  final strict = {for (final ring in aromaticRings(molecule)) _ringKey(ring)};
  final result = <int, int>{};
  for (final ring in circledRings(molecule, missingCharges: true)) {
    if (strict.contains(_ringKey(ring))) continue;
    final open = [
      for (final id in ring)
        if (_missesCharge(molecule, id)) id,
    ];
    if (open.length != 1) {
      for (final id in open) {
        result[id] = 0;
      }
      continue;
    }
    final systemBonds = ringBonds(molecule, ring).toSet();
    final others = ring
        .where((id) => id != open.single)
        .fold(
          0,
          (sum, id) => sum + (_piElectrons(molecule, id, systemBonds) ?? 0),
        );
    // A lone pair's 2 electrons make 4n + 2 when the others make 4n.
    result[open.single] = others % 4 == 0 ? -1 : 1;
  }
  return result;
}

/// For an atom without double bonds: 2 for a lone pair it can share with a
/// π system, as an amine's, an ether's or an alkoxide's, 0 for an empty p
/// orbital, 1 for a carbon radical, null for neither, as for a CH₂ or an
/// ammonium nitrogen.
int? _lonePairOrEmpty(Atom atom, int connections) {
  final charge = atom.charge;
  final symbol = atom.element.symbol;
  if (atom.radical == Radical.doublet) {
    return symbol == 'C' && charge == 0 && connections == 3 ? 1 : null;
  }
  if (atom.radical != Radical.none) return null;
  return switch (symbol) {
    'C' when connections == 3 => switch (charge) {
      1 => 0,
      -1 => 2,
      _ => null,
    },
    'N' || 'P' || 'As'
        when (charge == 0 && connections == 3) ||
            (charge == -1 && connections == 2) =>
      2,
    'O' || 'S' || 'Se' when charge == 0 && connections == 2 => 2,
    'O' || 'S' || 'Se' when charge == -1 && connections == 1 => 2,
    'B' when charge == 0 && connections == 3 => 0,
    _ => null,
  };
}

/// The groups of bonds over which π electrons spread, each at least two
/// bonds, such as butadiene's three, the allyl cation's two, an enolate's
/// O–C=C, a carboxylate's or nitro group's two N–O or C–O bonds, or a whole
/// aromatic ring with what's conjugated with it.
///
/// A bond belongs to one if it's single or double and joins two atoms with
/// a p orbital, at least one of them in a double bond. Atoms with a p
/// orbital are those in a double bond, carbocations, carbanions and carbon
/// radicals with three neighbours, marked or a bond short with fixed
/// hydrogens, boron with three, and atoms with a lone
/// pair that can share it: N, P, O and S, neutral or negative, and not
/// already filled up, as the N of an ammonium ion is. Triple bonds are left
/// out, as their delocalisation is rarely drawn.
List<Set<int>> conjugatedSystems(Molecule molecule) {
  final hasDouble = <int>{};
  final hasP = <int>{};
  for (final MapEntry(key: id, value: atom) in molecule.atoms.entries) {
    if (!_isPlainElement(atom)) continue;
    var doubles = 0;
    var connections =
        molecule.hydrogenCount(id) + molecule.transitionStateValence(id);
    var triple = false;
    for (final bondId in molecule.bondIdsOf(id)) {
      final order = molecule.bonds[bondId]!.order;
      if (order.isPartial) continue;
      connections++;
      if (order == BondOrder.double) doubles++;
      if (order == BondOrder.triple) triple = true;
    }
    if (triple) continue;
    if (doubles > 0) {
      hasDouble.add(id);
      hasP.add(id);
    } else if (_lonePairOrEmpty(atom, connections) != null ||
        _isShortCarbon(atom, connections)) {
      hasP.add(id);
    }
  }

  final parent = <int, int>{};
  int root(int bondId) {
    var at = bondId;
    while (parent[at] != at) {
      at = parent[at]!;
    }
    return at;
  }

  for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
    if (bond.order != BondOrder.single && bond.order != BondOrder.double) {
      continue;
    }
    if (!hasP.contains(bond.begin) || !hasP.contains(bond.end)) continue;
    if (!hasDouble.contains(bond.begin) && !hasDouble.contains(bond.end)) {
      continue;
    }
    parent[id] = id;
  }
  for (final id in parent.keys.toList()) {
    final bond = molecule.bonds[id]!;
    for (final atomId in [bond.begin, bond.end]) {
      for (final other in molecule.bondIdsOf(atomId)) {
        if (other == id || !parent.containsKey(other)) continue;
        final a = root(id);
        final b = root(other);
        if (a != b) parent[a] = b;
      }
    }
  }
  final systems = <int, Set<int>>{};
  for (final id in parent.keys) {
    systems.putIfAbsent(root(id), () => {}).add(id);
  }
  return [
    for (final system in systems.values)
      if (system.length >= 2) system,
  ];
}

/// The aromatic rings drawn with a circle: those of [aromaticRings] whose
/// bonds are all [Bond.delocalised], with [missingCharges] as there.
List<List<int>> circledRings(
  Molecule molecule, {
  bool missingCharges = false,
}) => [
  for (final ring in aromaticRings(molecule, missingCharges: missingCharges))
    if (ringBonds(
      molecule,
      ring,
    ).every((id) => molecule.bonds[id]!.delocalised))
      ring,
];

/// The bonds of [conjugatedSystems], which can be drawn delocalised.
Set<int> conjugatedBonds(Molecule molecule) => {
  for (final system in conjugatedSystems(molecule)) ...system,
};

/// The [Bond.delocalised] bonds that are still in a conjugated system, so
/// they can be drawn delocalised. Others, such as after an atom of the
/// system became a CH₂, are drawn as their order says.
Set<int> delocalisedBonds(Molecule molecule) {
  if (!molecule.bonds.values.any((bond) => bond.delocalised)) return const {};
  final conjugated = conjugatedBonds(molecule);
  return {
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      if (bond.delocalised && conjugated.contains(id)) id,
  };
}

/// [molecule] without the [Bond.delocalised] marks [delocalisedBonds]
/// leaves out, or [molecule] itself if there are none, so an edit that
/// changes nothing keeps it identical.
Molecule withValidDelocalisation(Molecule molecule) {
  final valid = delocalisedBonds(molecule);
  var result = molecule;
  for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
    if (bond.delocalised && !valid.contains(id)) {
      result = result.replaceBond(id, bond.withDelocalised(false));
    }
  }
  return result;
}

/// [molecule] with those of [bondIds] that are in a conjugated system marked
/// [Bond.delocalised], and only those, as each bond is drawn delocalised
/// only when that was chosen for it. [molecule] itself if none changes.
Molecule delocalise(Molecule molecule, Iterable<int> bondIds) {
  final conjugated = conjugatedBonds(molecule);
  var result = molecule;
  for (final id in bondIds) {
    final bond = result.bonds[id];
    if (bond == null || bond.delocalised || !conjugated.contains(id)) {
      continue;
    }
    result = result.replaceBond(id, bond.withDelocalised(true));
  }
  return result;
}

/// [molecule] with [bondIds] drawn as their orders say again.
Molecule localise(Molecule molecule, Iterable<int> bondIds) {
  var result = molecule;
  for (final id in bondIds) {
    final bond = result.bonds[id];
    if (bond == null || !bond.delocalised) continue;
    result = result.replaceBond(id, bond.withDelocalised(false));
  }
  return result;
}

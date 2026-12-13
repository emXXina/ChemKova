// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'molecule.dart';

/// [molecule] as stereo analysis and exchange formats read it, with the ids
/// it has:
///
/// - without partial bonds, which aren't covalent bonds, the atoms of a
///   transition-state bond keeping the hydrogens they're drawn with, which
///   it kept from filling up;
/// - with double and triple bonds that have dashed lines, forming or
///   breaking in a transition state, lowered to their solid lines, or left
///   out where all are dashed, their atoms keeping their hydrogens likewise;
/// - with each unwedged hash in a ring made plain, as it's a back edge of
///   the ring drawn in perspective, showing only depth, with both atoms
///   behind the page, as IUPAC's 2006 recommendations (ST-0.3) note it's
///   used, though they advise against it (ST-3.3);
/// - with each other unwedged hash turned into a hash from the stereocentre
///   it describes, where its other end has at most one other neighbour.
///   IUPAC accepts unwedged hashes as stereo bonds only there (ST-0.3), as
///   the end with more neighbours is then clearly the stereocentre. Others
///   stay as they are, and stereo analysis leaves them out.
Molecule resolveDrawnBonds(Molecule molecule) {
  var resolved = molecule;
  for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
    final dashed = bond.order.value - bond.solidLines;
    if (dashed > 0 && bond.solidLines == 0) {
      resolved = resolved.removeBond(id);
    } else if (dashed > 0) {
      resolved = resolved.replaceBond(
        id,
        Bond(
          bond.begin,
          bond.end,
          order: bond.solidLines == 2 ? BondOrder.double : BondOrder.single,
          doubleBondSide: bond.doubleBondSide,
        ),
      );
    } else if (bond.order.isPartial) {
      resolved = resolved.removeBond(id);
      if (bond.order != BondOrder.transitionState) continue;
    } else {
      continue;
    }
    for (final atomId in [bond.begin, bond.end]) {
      final atom = resolved.atoms[atomId]!;
      if (atom.explicitHydrogens != null || atom.alias != null) continue;
      resolved = resolved.replaceAtom(
        atomId,
        atom.withExplicitHydrogens(molecule.hydrogenCount(atomId)),
      );
    }
  }
  final hashes = {
    for (final MapEntry(key: id, value: bond) in resolved.bonds.entries)
      if (bond.order == BondOrder.single &&
          bond.stereo == BondStereo.unwedgedHash)
        id: bond,
  };
  for (final MapEntry(key: id, value: bond) in hashes.entries) {
    if (_inRing(resolved, id)) {
      resolved = resolved.replaceBond(id, Bond(bond.begin, bond.end));
      continue;
    }
    final beginCount = resolved.bondIdsOf(bond.begin).length;
    final endCount = resolved.bondIdsOf(bond.end).length;
    final (centre, far) = switch ((beginCount, endCount)) {
      (_, <= 2) => (bond.begin, bond.end),
      (<= 2, _) => (bond.end, bond.begin),
      _ => (null, null),
    };
    if (centre == null || far == null) continue;
    resolved = resolved.replaceBond(
      id,
      Bond(centre, far, stereo: BondStereo.hash),
    );
  }
  return resolved;
}

/// Whether bond [bondId]'s atoms are joined some other way too.
bool _inRing(Molecule molecule, int bondId) {
  final bond = molecule.bonds[bondId]!;
  final seen = {bond.begin};
  final queue = [bond.begin];
  while (queue.isNotEmpty) {
    final atomId = queue.removeLast();
    for (final id in molecule.bondIdsOf(atomId)) {
      if (id == bondId) continue;
      final other = molecule.bonds[id]!.otherAtom(atomId);
      if (other == bond.end) return true;
      if (seen.add(other)) queue.add(other);
    }
  }
  return false;
}

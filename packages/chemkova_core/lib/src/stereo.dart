// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'drawn_bonds.dart';
import 'molecule.dart';
import 'placeholders.dart';

final class TetrahedralCentre {
  const TetrahedralCentre(this.neighbours, {required this.isCounterClockwise});

  /// Four entries, where null stands for an implicit hydrogen or lone pair.
  final List<int?> neighbours;

  /// Whether the last three run counterclockwise when seen from the first.
  final bool isCounterClockwise;
}

/// Why the wedges and hashes starting at an atom don't make it a
/// stereocentre.
enum StereoProblem {
  /// A wavy bond starts there too, saying the arrangement is unknown.
  wavyBond,

  /// The atom can't hold a fixed tetrahedral arrangement, such as a carbon
  /// with fewer than three neighbours or a double bond, or a neutral
  /// nitrogen, which inverts quickly.
  notTetrahedral,

  /// Its bonds are drawn too close to a straight line to show which way
  /// they point.
  flat,

  /// The wedges and hashes can't all fit one tetrahedron.
  contradictoryMarks,

  /// Two neighbours are the same, and no other mark could make them differ.
  identicalNeighbours,

  /// An unwedged hash starts there, whose ends both have more neighbours,
  /// so either could be the stereocentre it describes.
  ambiguousHash,
}

final class MoleculeStereo {
  const MoleculeStereo(
    this.centres,
    this._beginToEndRises,
    this._bonds, {
    this.ignoredCentres = const {},
  });

  final Map<int, TetrahedralCentre> centres;

  /// Atoms where wedges or hashes start but which aren't stereocentres, so
  /// those marks are left out.
  final Map<int, StereoProblem> ignoredCentres;
  final Map<int, bool> _beginToEndRises;
  final Map<int, Bond> _bonds;

  /// Whether the bond rises when walked away from [from], in the frame of the
  /// neighbouring double bond. Null if it carries no direction.
  bool? bondRises(int bondId, {required int from}) {
    final rises = _beginToEndRises[bondId];
    if (rises == null) return null;
    return _bonds[bondId]!.begin == from ? rises : !rises;
  }
}

/// Reads the stereochemistry a 2D drawing defines. Covers tetrahedral centres
/// and double bonds, but not allenes, atropisomers or square-planar metals.
///
/// A wedge on an atom whose neighbours are identical means nothing and is left
/// out, unless another stereo mark in the same fragment could make those
/// neighbours differ, as in cis-1,4-dimethylcyclohexane or meso compounds.
///
/// A rare limit remains: an all-cis conjugated macrocycle can need directions
/// that contradict each other, and the double bond that can't fit is left out.
///
/// Partial bonds don't count, and unwedged hashes are read as
/// [resolveDrawnBonds] reads them.
MoleculeStereo analyzeStereo(Molecule molecule) =>
    _StereoAnalyzer(resolveDrawnBonds(molecule)).analyze();

const _collinearTolerance = 0.05;
const _smallestRingWithStereoDoubleBond = 8;

const _fourSingleBondCentres = {'C', 'Si', 'Ge', 'Sn'};
const _lonePairCentres = {'P', 'As', 'S', 'Se'};

final class _DoubleBondCandidate {
  _DoubleBondCandidate(this.bondId, this.substituents, this.isDependent);

  final int bondId;

  /// Single bond id, the double-bond atom it starts from, and which side of the
  /// double bond it leaves on.
  final List<(int, int, bool)> substituents;
  final bool isDependent;
}

final class _StereoAnalyzer {
  _StereoAnalyzer(this._molecule);

  final Molecule _molecule;
  late final Map<int, int> _classes = _symmetryClasses();
  late final Map<int, int> _fragments = _findFragments();
  final _problems = <int, StereoProblem>{};

  MoleculeStereo analyze() {
    final centres = <int, TetrahedralCentre>{};
    final dependentCentres = <int>{};
    for (final atomId in _molecule.atoms.keys) {
      final centre = _centreAt(atomId);
      if (centre == null) continue;
      centres[atomId] = centre;
      if (_hasIdenticalNeighbours(centre.neighbours.whereType<int>())) {
        dependentCentres.add(atomId);
      }
    }
    for (final bond in _molecule.bonds.values) {
      if (bond.stereo == BondStereo.unwedgedHash &&
          !centres.containsKey(bond.begin)) {
        _problems.putIfAbsent(bond.begin, () => StereoProblem.ambiguousHash);
      }
    }
    final candidates = [
      for (final bondId in _molecule.bonds.keys) ?_doubleBondCandidate(bondId),
    ];

    final markCounts = <int, int>{};
    void count(int atomId) =>
        markCounts.update(_fragments[atomId]!, (n) => n + 1, ifAbsent: () => 1);
    centres.keys.forEach(count);
    for (final candidate in candidates) {
      count(_molecule.bonds[candidate.bondId]!.begin);
    }

    centres.removeWhere((atomId, _) {
      final remove =
          dependentCentres.contains(atomId) &&
          markCounts[_fragments[atomId]]! < 2;
      if (remove) _problems[atomId] = StereoProblem.identicalNeighbours;
      return remove;
    });
    candidates.removeWhere(
      (candidate) =>
          candidate.isDependent &&
          markCounts[_fragments[_molecule.bonds[candidate.bondId]!.begin]]! < 2,
    );

    return MoleculeStereo(
      centres,
      _assignBondDirections(candidates),
      _molecule.bonds,
      ignoredCentres: Map.unmodifiable(_problems),
    );
  }

  TetrahedralCentre? _centreAt(int atomId) {
    final bondIds = _molecule.bondIdsOf(atomId);
    final bonds = [for (final id in bondIds) _molecule.bonds[id]!];

    // The narrow end of a stereo bond marks the centre it describes.
    bool startsHere(Bond bond) => bond.begin == atomId;
    bool isWedgeOrHash(Bond bond) =>
        bond.stereo == BondStereo.wedge || bond.stereo == BondStereo.hash;
    if (!bonds.any((bond) => startsHere(bond) && isWedgeOrHash(bond))) {
      return null;
    }
    StereoProblem? problem;
    if (bonds.any(
      (bond) => startsHere(bond) && bond.stereo == BondStereo.wavy,
    )) {
      problem = StereoProblem.wavyBond;
    } else if (!_canBeTetrahedral(atomId, bonds)) {
      problem = StereoProblem.notTetrahedral;
    }
    if (problem != null) {
      _problems[atomId] = problem;
      return null;
    }

    final centre = _molecule.atoms[atomId]!.position;
    final neighbours = <int>[];
    final vectors = <List<double>>[];
    for (final bond in bonds) {
      final other = bond.otherAtom(atomId);
      final direction = _unitVector(centre, _molecule.atoms[other]!.position);
      if (direction == null) {
        _problems[atomId] = StereoProblem.flat;
        return null;
      }
      final depth = !startsHere(bond)
          ? 0.0
          : switch (bond.stereo) {
              BondStereo.wedge => 1.0,
              BondStereo.hash => -1.0,
              _ => 0.0,
            };
      neighbours.add(other);
      vectors.add([direction.x, direction.y, depth]);
    }

    final double volume;
    if (vectors.length == 3) {
      volume = _determinant(vectors[0], vectors[1], vectors[2]);
    } else {
      final last = vectors[3];
      volume = _determinant(
        _subtract(vectors[0], last),
        _subtract(vectors[1], last),
        _subtract(vectors[2], last),
      );
      if (_contradictsTetrahedron(vectors)) {
        _problems[atomId] = StereoProblem.contradictoryMarks;
        return null;
      }
    }
    if (volume.abs() < _collinearTolerance) {
      _problems[atomId] = StereoProblem.flat;
      return null;
    }

    return TetrahedralCentre(
      vectors.length == 3 ? [...neighbours, null] : neighbours,
      isCounterClockwise: volume > 0,
    );
  }

  /// Seen from above, a tetrahedron's four bonds alternate front and back around
  /// the atom. Plain bonds can be either, so a drawing only contradicts this if
  /// its wedges and hashes can't fit that pattern, such as a wedge and a hash on
  /// opposite bonds. Leaving the mark out is safer than a confident wrong one.
  bool _contradictsTetrahedron(List<List<double>> vectors) {
    double angle(List<double> v) => math.atan2(v[1], v[0]);
    final depths = [
      for (final v in [
        ...vectors,
      ]..sort((a, b) => angle(a).compareTo(angle(b))))
        v[2],
    ];

    double? frontOfEvenPositions;
    for (var i = 0; i < depths.length; i++) {
      if (depths[i] == 0) continue;
      final expected = i.isEven ? depths[i] : -depths[i];
      if (frontOfEvenPositions != null && frontOfEvenPositions != expected) {
        return true;
      }
      frontOfEvenPositions = expected;
    }
    return false;
  }

  bool _canBeTetrahedral(int atomId, List<Bond> bonds) {
    final atom = _molecule.atoms[atomId]!;
    final symbol = atom.element.symbol;
    final hydrogens = _molecule.hydrogenCount(atomId);
    final groups = bonds.length + hydrogens;
    if (bonds.length < 3 || groups > 4) return false;
    if (bonds.any((bond) => bond.order == BondOrder.triple)) return false;

    final allSingle = bonds.every((bond) => bond.order == BondOrder.single);
    if (_lonePairCentres.contains(symbol)) return true;
    if (!allSingle || groups != 4) return false;
    return _fourSingleBondCentres.contains(symbol) ||
        (symbol == 'N' && atom.charge == 1) ||
        (symbol == 'B' && atom.charge == -1);
  }

  bool _hasIdenticalNeighbours(Iterable<int> neighbours) {
    final classes = neighbours.map((id) => _classes[id]!).toList();
    return classes.toSet().length < classes.length;
  }

  _DoubleBondCandidate? _doubleBondCandidate(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    if (bond.order != BondOrder.double || bond.stereo != BondStereo.none) {
      return null;
    }
    if (_isInSmallRing(bondId)) return null;

    final begin = _molecule.atoms[bond.begin]!.position;
    final axis = _unitVector(begin, _molecule.atoms[bond.end]!.position);
    if (axis == null) return null;

    final substituents = <(int, int, bool)>[];
    var isDependent = false;
    for (final endAtom in [bond.begin, bond.end]) {
      final singles = [
        for (final id in _molecule.bondIdsOf(endAtom))
          if (id != bondId) id,
      ];
      if (singles.isEmpty || singles.length > 2) return null;

      final sides = <bool>[];
      final others = <int>[];
      for (final singleId in singles) {
        final single = _molecule.bonds[singleId]!;
        if (single.order != BondOrder.single ||
            single.stereo == BondStereo.wavy) {
          return null;
        }
        final other = single.otherAtom(endAtom);
        final direction = _unitVector(
          _molecule.atoms[endAtom]!.position,
          _molecule.atoms[other]!.position,
        );
        if (direction == null) return null;
        final cross = axis.x * direction.y - axis.y * direction.x;
        if (cross.abs() < _collinearTolerance) return null;
        sides.add(cross > 0);
        others.add(other);
        substituents.add((singleId, endAtom, cross > 0));
      }
      if (sides.length == 2 && sides[0] == sides[1]) return null;
      if (_hasIdenticalNeighbours(others)) isDependent = true;
    }
    return _DoubleBondCandidate(bondId, substituents, isDependent);
  }

  bool _isInSmallRing(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    final distances = <int, int>{bond.begin: 0};
    final queue = [bond.begin];
    for (var i = 0; i < queue.length; i++) {
      final atomId = queue[i];
      final distance = distances[atomId]!;
      // Reaching the far end from here would close a ring of distance + 2.
      if (distance + 2 >= _smallestRingWithStereoDoubleBond) break;
      for (final id in _molecule.bondIdsOf(atomId)) {
        if (id == bondId) continue;
        final other = _molecule.bonds[id]!.otherAtom(atomId);
        if (other == bond.end) return true;
        if (distances.containsKey(other)) continue;
        distances[other] = distance + 1;
        queue.add(other);
      }
    }
    return false;
  }

  /// Conjugated double bonds share single bonds, and a shared bond has only one
  /// direction. Walking outwards through shared bonds means each double bond
  /// takes its orientation from one already placed, so chains never conflict.
  Map<int, bool> _assignBondDirections(List<_DoubleBondCandidate> candidates) {
    final bySingleBond = <int, List<_DoubleBondCandidate>>{};
    for (final candidate in candidates) {
      for (final (singleId, _, _) in candidate.substituents) {
        (bySingleBond[singleId] ??= []).add(candidate);
      }
    }

    final directions = <int, bool>{};
    final placed = <_DoubleBondCandidate>{};
    for (final start in candidates) {
      if (!placed.add(start)) continue;
      final queue = [start];
      for (var i = 0; i < queue.length; i++) {
        final candidate = queue[i];
        _placeDoubleBond(candidate, directions);
        for (final (singleId, _, _) in candidate.substituents) {
          for (final next in bySingleBond[singleId]!) {
            if (placed.add(next)) queue.add(next);
          }
        }
      }
    }
    return directions;
  }

  void _placeDoubleBond(
    _DoubleBondCandidate candidate,
    Map<int, bool> directions,
  ) {
    bool beginToEnd(int singleId, int endAtom, bool rises) =>
        _molecule.bonds[singleId]!.begin == endAtom ? rises : !rises;

    bool? flip;
    for (final (singleId, endAtom, side) in candidate.substituents) {
      final known = directions[singleId];
      if (known == null) continue;
      final needsFlip = beginToEnd(singleId, endAtom, side) != known;
      if (flip != null && flip != needsFlip) return;
      flip = needsFlip;
    }
    final isFlipped = flip ?? false;
    for (final (singleId, endAtom, side) in candidate.substituents) {
      directions[singleId] = beginToEnd(
        singleId,
        endAtom,
        isFlipped ? !side : side,
      );
    }
  }

  /// Atoms share a class if nothing in the structure tells them apart.
  Map<int, int> _symmetryClasses() {
    Map<int, int> rank(Map<int, String> signatures) {
      final ranks = <String, int>{};
      return {
        for (final MapEntry(:key, :value) in signatures.entries)
          key: ranks.putIfAbsent(value, () => ranks.length),
      };
    }

    var classes = rank({
      for (final MapEntry(key: id, value: atom) in _molecule.atoms.entries)
        id:
            '${atom.element.symbol},${atom.charge},${atom.isotope},'
            '${atom.radical.name},${_molecule.hydrogenCount(id)},'
            '${placeholderOf(atom)?.label ?? isAttachmentPoint(atom)}',
    });
    while (true) {
      final refined = rank({
        for (final id in _molecule.atoms.keys)
          id: () {
            final neighbours = [
              for (final bondId in _molecule.bondIdsOf(id))
                '${_molecule.bonds[bondId]!.order.value}:'
                    '${classes[_molecule.bonds[bondId]!.otherAtom(id)]}',
            ]..sort();
            return '${classes[id]}|${neighbours.join(',')}';
          }(),
      });
      final isStable =
          refined.values.toSet().length == classes.values.toSet().length;
      classes = refined;
      if (isStable) return classes;
    }
  }

  Map<int, int> _findFragments() {
    final fragments = <int, int>{};
    for (final start in _molecule.atoms.keys) {
      if (fragments.containsKey(start)) continue;
      fragments[start] = start;
      final stack = [start];
      while (stack.isNotEmpty) {
        final atomId = stack.removeLast();
        for (final bondId in _molecule.bondIdsOf(atomId)) {
          final other = _molecule.bonds[bondId]!.otherAtom(atomId);
          if (fragments.containsKey(other)) continue;
          fragments[other] = start;
          stack.add(other);
        }
      }
    }
    return fragments;
  }
}

Point2? _unitVector(Point2 from, Point2 to) {
  final dx = to.x - from.x;
  final dy = to.y - from.y;
  final length = math.sqrt(dx * dx + dy * dy);
  if (length == 0) return null;
  return Point2(dx / length, dy / length);
}

List<double> _subtract(List<double> a, List<double> b) => [
  a[0] - b[0],
  a[1] - b[1],
  a[2] - b[2],
];

double _determinant(List<double> a, List<double> b, List<double> c) =>
    a[0] * (b[1] * c[2] - b[2] * c[1]) -
    a[1] * (b[0] * c[2] - b[2] * c[0]) +
    a[2] * (b[0] * c[1] - b[1] * c[0]);

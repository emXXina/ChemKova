// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'abbreviations.dart';
import 'drawn_bonds.dart';
import 'molecule.dart';
import 'stereo.dart';

/// Whether the structure made of [atomsA] in [a] and the one made of
/// [atomsB] in [b] are the same compound, however they're drawn: turned,
/// moved, with their atoms in another order, with known groups such as OMe
/// written out or not, and with benzene rings in either Kekulé form. Stereo
/// counts as SMILES reads it, so enantiomers and cis and trans isomers
/// differ.
///
/// Only six-membered rings of alternating single and double bonds count as
/// aromatic, so fused rings such as naphthalene drawn in two Kekulé forms
/// whose rings don't both alternate are taken for different compounds.
bool sameStructure(
  Molecule a,
  Iterable<int> atomsA,
  Molecule b,
  Iterable<int> atomsB,
) {
  final first = _Prepared(a, atomsA);
  final second = _Prepared(b, atomsB);
  if (first.atomIds.length != second.atomIds.length ||
      first.molecule.bonds.length != second.molecule.bonds.length) {
    return false;
  }
  return _Matcher(first, second).match();
}

final class _Prepared {
  _Prepared(Molecule source, Iterable<int> atomIds) {
    final ids = atomIds.toSet();
    final part = Molecule(
      atoms: {for (final id in ids) id: source.atoms[id]!},
      bonds: {
        for (final MapEntry(key: id, value: bond) in source.bonds.entries)
          if (ids.contains(bond.begin) && ids.contains(bond.end)) id: bond,
      },
    );
    molecule = resolveDrawnBonds(expandAbbreviations(part));
    stereo = analyzeStereo(molecule);
    this.atomIds = molecule.atoms.keys.toList()..sort();
    final aromatic = _alternatingSixRingBonds(molecule);
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
      final label = aromatic.contains(id) ? 'aromatic' : bond.order.name;
      (_neighbours[bond.begin] ??= {})[bond.end] = (id, label);
      (_neighbours[bond.end] ??= {})[bond.begin] = (id, label);
    }
  }

  late final Molecule molecule;
  late final MoleculeStereo stereo;
  late final List<int> atomIds;

  /// For each atom, its neighbours with the bond to each and the bond's
  /// label for matching.
  final _neighbours = <int, Map<int, (int, String)>>{};

  Map<int, (int, String)> neighboursOf(int atomId) =>
      _neighbours[atomId] ?? const {};

  String invariant(int atomId) {
    final atom = molecule.atoms[atomId]!;
    return [
      atom.alias ?? atom.element.symbol,
      atom.charge,
      atom.isotope,
      atom.radical.name,
      molecule.hydrogenCount(atomId),
      neighboursOf(atomId).length,
    ].join('|');
  }
}

/// The bonds in six-membered rings whose single and double bonds alternate,
/// as in benzene, which are the same however its double bonds are drawn.
Set<int> _alternatingSixRingBonds(Molecule molecule) {
  final found = <int>{};
  void walk(int start, List<int> atoms, List<int> bonds) {
    final current = atoms.last;
    final wanted = bonds.length.isEven ? BondOrder.double : BondOrder.single;
    for (final bondId in molecule.bondIdsOf(current)) {
      final bond = molecule.bonds[bondId]!;
      if (bond.order != wanted) continue;
      final next = bond.otherAtom(current);
      if (bonds.length == 5) {
        if (next == start) found.addAll([...bonds, bondId]);
        continue;
      }
      if (atoms.contains(next)) continue;
      walk(start, [...atoms, next], [...bonds, bondId]);
    }
  }

  for (final atomId in molecule.atoms.keys) {
    walk(atomId, [atomId], []);
  }
  return found;
}

final class _Matcher {
  _Matcher(this._a, this._b);

  final _Prepared _a;
  final _Prepared _b;
  final _mapping = <int, int>{};
  final _used = <int>{};
  late final Map<int, int> _classA;
  late final Map<int, int> _classB;
  late final List<int> _order;

  /// Highly symmetric structures can be mapped onto each other in very
  /// many ways, each of which a stereo mismatch makes try again; past this
  /// many steps they're taken to differ.
  static const _maxSteps = 200000;
  var _steps = 0;

  bool match() {
    if (!_refineClasses()) return false;
    _order = _matchingOrder();
    return _extend(0);
  }

  /// Gives atoms of both structures shared classes from what they are and,
  /// round by round, from their neighbours' classes, until the classes stop
  /// splitting. False when the structures' classes don't pair up.
  bool _refineClasses() {
    var classA = {for (final id in _a.atomIds) id: _a.invariant(id)};
    var classB = {for (final id in _b.atomIds) id: _b.invariant(id)};
    var (numbersA, numbersB, count) = _numbered(classA, classB);
    while (true) {
      String signature(_Prepared side, Map<int, int> numbers, int id) {
        final around = [
          for (final MapEntry(key: other, value: (_, label))
              in side.neighboursOf(id).entries)
            '$label:${numbers[other]}',
        ]..sort();
        return '${numbers[id]}/${around.join(',')}';
      }

      classA = {for (final id in _a.atomIds) id: signature(_a, numbersA, id)};
      classB = {for (final id in _b.atomIds) id: signature(_b, numbersB, id)};
      final (nextA, nextB, nextCount) = _numbered(classA, classB);
      numbersA = nextA;
      numbersB = nextB;
      if (nextCount == count) break;
      count = nextCount;
    }
    _classA = numbersA;
    _classB = numbersB;
    final countsA = <int, int>{};
    final countsB = <int, int>{};
    for (final value in numbersA.values) {
      countsA.update(value, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final value in numbersB.values) {
      countsB.update(value, (n) => n + 1, ifAbsent: () => 1);
    }
    if (countsA.length != countsB.length) return false;
    for (final MapEntry(key: value, value: n) in countsA.entries) {
      if (countsB[value] != n) return false;
    }
    return true;
  }

  static (Map<int, int>, Map<int, int>, int) _numbered(
    Map<int, String> a,
    Map<int, String> b,
  ) {
    final names = {...a.values, ...b.values}.toList()..sort();
    final numbers = {for (final (i, name) in names.indexed) name: i};
    return (
      {for (final MapEntry(:key, :value) in a.entries) key: numbers[value]!},
      {for (final MapEntry(:key, :value) in b.entries) key: numbers[value]!},
      names.length,
    );
  }

  /// Atoms of the first structure in an order where each one after the
  /// first of its part has a neighbour before it, so bonds prune the
  /// search early, starting each part at an atom of its rarest class.
  List<int> _matchingOrder() {
    final classSizes = <int, int>{};
    for (final value in _classA.values) {
      classSizes.update(value, (n) => n + 1, ifAbsent: () => 1);
    }
    final remaining = [..._a.atomIds]
      ..sort((x, y) {
        final bySize = classSizes[_classA[x]]!.compareTo(
          classSizes[_classA[y]]!,
        );
        return bySize != 0 ? bySize : x.compareTo(y);
      });
    final order = <int>[];
    final placed = <int>{};
    for (final start in remaining) {
      if (!placed.add(start)) continue;
      order.add(start);
      for (var i = order.length - 1; i < order.length; i++) {
        for (final next in _a.neighboursOf(order[i]).keys) {
          if (placed.add(next)) order.add(next);
        }
      }
    }
    return order;
  }

  bool _extend(int index) {
    if (++_steps > _maxSteps) return false;
    if (index == _order.length) return _sameStereo();
    final atom = _order[index];
    final wanted = _classA[atom];
    final bonds = _a.neighboursOf(atom);
    for (final candidate in _b.atomIds) {
      if (_used.contains(candidate) || _classB[candidate] != wanted) continue;
      final candidateBonds = _b.neighboursOf(candidate);
      var fits = true;
      for (final MapEntry(key: other, value: (_, label)) in bonds.entries) {
        final mapped = _mapping[other];
        if (mapped == null) continue;
        if (candidateBonds[mapped]?.$2 != label) {
          fits = false;
          break;
        }
      }
      if (!fits) continue;
      _mapping[atom] = candidate;
      _used.add(candidate);
      if (_extend(index + 1)) return true;
      _mapping.remove(atom);
      _used.remove(candidate);
      if (_steps > _maxSteps) return false;
    }
    return false;
  }

  bool _sameStereo() {
    final centresA = _a.stereo.centres;
    final centresB = _b.stereo.centres;
    if (centresA.length != centresB.length) return false;
    for (final MapEntry(key: atom, value: centre) in centresA.entries) {
      final other = centresB[_mapping[atom]];
      if (other == null) return false;
      final mapped = [
        for (final id in centre.neighbours) id == null ? null : _mapping[id],
      ];
      final odd = _isOddPermutation(mapped, other.neighbours);
      if (odd == null) return false;
      if (centre.isCounterClockwise != (other.isCounterClockwise != odd)) {
        return false;
      }
    }

    for (final MapEntry(key: bondId, value: bond)
        in _a.molecule.bonds.entries) {
      if (bond.order != BondOrder.double) continue;
      final (begin, end) = (bond.begin, bond.end);
      final mappedBegin = _mapping[begin]!;
      final mappedEnd = _mapping[end]!;
      for (final MapEntry(key: fromBegin, value: (bondBegin, _))
          in _a.neighboursOf(begin).entries) {
        if (bondBegin == bondId) continue;
        for (final MapEntry(key: fromEnd, value: (bondEnd, _))
            in _a.neighboursOf(end).entries) {
          if (bondEnd == bondId) continue;
          final risesA = _a.stereo.bondRises(bondBegin, from: begin);
          final risesA2 = _a.stereo.bondRises(bondEnd, from: end);
          final otherBegin = _b.neighboursOf(mappedBegin)[_mapping[fromBegin]]!;
          final otherEnd = _b.neighboursOf(mappedEnd)[_mapping[fromEnd]]!;
          final risesB = _b.stereo.bondRises(otherBegin.$1, from: mappedBegin);
          final risesB2 = _b.stereo.bondRises(otherEnd.$1, from: mappedEnd);
          if ((risesA == null) != (risesB == null) ||
              (risesA2 == null) != (risesB2 == null)) {
            return false;
          }
          if (risesA != null &&
              risesA2 != null &&
              (risesA == risesA2) != (risesB == risesB2)) {
            return false;
          }
        }
      }
    }
    return true;
  }

  /// Whether [order] is an odd permutation of [reference], or null when it
  /// isn't one at all.
  static bool? _isOddPermutation(List<int?> order, List<int?> reference) {
    if (order.length != reference.length) return null;
    final positions = <int>[];
    for (final id in order) {
      final at = reference.indexOf(id);
      if (at < 0 || positions.contains(at)) return null;
      positions.add(at);
    }
    var odd = false;
    for (var i = 0; i < positions.length; i++) {
      for (var j = i + 1; j < positions.length; j++) {
        if (positions[i] > positions[j]) odd = !odd;
      }
    }
    return odd;
  }
}

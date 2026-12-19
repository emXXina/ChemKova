// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

/// Keeps what's worked out from a molecule or a document, such as its
/// atoms' boxes, its warnings or its layout, for as long as that lives,
/// because every frame asks for the same ones again while the pointer
/// moves. Molecules and documents never change, so what's kept stays right
/// until something outside them changes what labels read as: the groups in
/// use ([groupsVersion]) or a setting ([labelsChanged]). Then everything
/// kept is worked out afresh.
///
/// Whatever else a value depends on, such as the metrics, goes into its
/// key. Values are shared between callers, so lists and sets kept here must
/// not be changed.
final class LayoutCache<O extends Object, K extends Object, V> {
  final _kept = Expando<({int version, Map<K, V> values})>();

  /// The value for [key] of [owner], from [compute] the first time.
  V of(O owner, K key, V Function() compute) {
    final version = _labelsVersion + groupsVersion;
    var kept = _kept[owner];
    if (kept == null || kept.version != version) {
      kept = _kept[owner] = (version: version, values: {});
    }
    final values = kept.values;
    if (values[key] case final value?) return value;
    if (values.containsKey(key)) return values[key] as V;
    return values[key] = compute();
  }
}

/// Keeps what's worked out for an atom or a bond from its structure alone,
/// the atoms bonded to each other, for as long as that structure stays as
/// it is: every other structure of a drawing while one is dragged, which
/// makes a new molecule with every frame. Only for values that nothing
/// outside the structure changes, which tests check now and then
/// ([checksKeptStructures]).
final class StructureCache<K extends Object, V> {
  /// [same] says whether a value kept is the one worked out again.
  StructureCache({required this.same});

  final bool Function(V kept, V fresh) same;
  final _kept = LayoutCache<Object, K, V>();
  var _asked = 0;

  /// The value for [key] of the structure [atomId] of [molecule] is in,
  /// from [compute] the first time.
  V of(Molecule molecule, int atomId, K key, V Function() compute) {
    var fresh = false;
    final value = _kept.of(structureKey(molecule, atomId), key, () {
      fresh = true;
      return compute();
    });
    assert(
      fresh ||
          !checksKeptStructures ||
          _asked++ % 16 != 0 ||
          same(value, compute()),
      'What was kept for $key of atom $atomId is not what its structure '
      'gives now: $value, now ${compute()}',
    );
    return value;
  }
}

/// Whether two points are the same place, for [StructureCache]'s check.
bool samePlace(Point2 a, Point2 b) => a.x == b.x && a.y == b.y;

/// Whether debug builds work a value kept by a [StructureCache] out again
/// every so often, to see that it still holds.
var checksKeptStructures = true;

/// One object for each structure, the same one for as long as its atoms
/// and bonds are the very same objects under the same ids, whichever
/// molecule they're in.
Object structureKey(Molecule molecule, int atomId) =>
    (_structureKeys[molecule] ??= _structureKeysOf(molecule))[atomId] ??
    molecule;

final _structureKeys = Expando<Map<int, Object>>();

/// The last structure seen with an atom as the first of its atoms.
final _structures = Expando<_Structure>();

final class _Structure {
  _Structure(this.atomIds, this.atoms, this.bondIds, this.bonds);

  final List<int> atomIds;
  final List<Atom> atoms;
  final List<int> bondIds;
  final List<Bond> bonds;

  bool isSame(_Structure other) {
    if (atoms.length != other.atoms.length ||
        bonds.length != other.bonds.length) {
      return false;
    }
    for (var i = 0; i < atoms.length; i++) {
      if (atomIds[i] != other.atomIds[i] ||
          !identical(atoms[i], other.atoms[i])) {
        return false;
      }
    }
    for (var i = 0; i < bonds.length; i++) {
      if (bondIds[i] != other.bondIds[i] ||
          !identical(bonds[i], other.bonds[i])) {
        return false;
      }
    }
    return true;
  }
}

Map<int, Object> _structureKeysOf(Molecule molecule) {
  final keys = <int, Object>{};
  for (final MapEntry(key: first, value: firstAtom)
      in molecule.atoms.entries) {
    if (keys.containsKey(first)) continue;
    final atomIds = [first];
    final seen = {first};
    final bondIds = <int>[];
    // In the order the search finds them, which is the same again for the
    // same atoms and bonds.
    for (var i = 0; i < atomIds.length; i++) {
      for (final bondId in molecule.bondIdsOf(atomIds[i])) {
        final other = molecule.bonds[bondId]!.otherAtom(atomIds[i]);
        if (seen.add(other)) atomIds.add(other);
        if (atomIds[i] <= other) bondIds.add(bondId);
      }
    }
    var structure = _Structure(
      atomIds,
      [for (final id in atomIds) molecule.atoms[id]!],
      bondIds,
      [for (final id in bondIds) molecule.bonds[id]!],
    );
    if (_structures[firstAtom] case final kept? when kept.isSame(structure)) {
      structure = kept;
    } else {
      _structures[firstAtom] = structure;
    }
    for (final id in atomIds) {
      keys[id] = structure;
    }
  }
  return keys;
}

var _labelsVersion = 0;

/// Says that a setting labels depend on has changed, so nothing kept in a
/// [LayoutCache] is used any more.
void labelsChanged() => _labelsVersion++;

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/layout_cache.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final carbon = ChemicalElement.parse('C');

  /// Two structures: atoms 0 and 1 bonded, and atom 2 alone.
  Molecule twoStructures() {
    var molecule = Molecule();
    final ids = <int>[];
    for (final x in [0.0, 1.5, 6.0]) {
      final int id;
      (molecule, id) = molecule.addAtom(Atom(carbon, position: Point2(x, 0)));
      ids.add(id);
    }
    (molecule, _) = molecule.addBond(Bond(ids[0], ids[1]));
    return molecule;
  }

  Molecule moved(Molecule molecule, int id, Point2 to) => molecule.replaceAtoms(
    {id: Atom(carbon, position: to)},
  );

  test('keeps a value while the atom\'s structure stays as it is', () {
    addTearDown(() => checksKeptStructures = true);
    checksKeptStructures = false;
    final cache = StructureCache<String, int>(same: (a, b) => a == b);
    final molecule = twoStructures();
    final ids = molecule.atoms.keys.toList();
    var computed = 0;
    int ask(Molecule molecule, int id) =>
        cache.of(molecule, id, 'key', () => ++computed);

    expect(ask(molecule, ids[0]), 1);
    expect(ask(molecule, ids[1]), 1, reason: 'the same structure');
    expect(ask(molecule, ids[2]), 2, reason: 'another structure');

    final otherMoved = moved(molecule, ids[2], const Point2(9, 0));
    expect(ask(otherMoved, ids[0]), 1, reason: 'only the other one moved');
    expect(ask(otherMoved, ids[2]), 3);

    final ownMoved = moved(molecule, ids[1], const Point2(1.5, 1));
    expect(ask(ownMoved, ids[0]), 4, reason: 'its neighbour moved');
    expect(ask(ownMoved, ids[2]), 2);

    final (joined, _) = molecule.addBond(Bond(ids[1], ids[2]));
    expect(ask(joined, ids[0]), 5, reason: 'a bond joined the two');
    expect(ask(molecule, ids[0]), 1, reason: 'the first molecule is as it was');
  });

  test('says when a kept value no longer holds', () {
    final cache = StructureCache<String, int>(same: (a, b) => a == b);
    final molecule = twoStructures();
    final id = molecule.atoms.keys.first;
    var value = 1;
    cache.of(molecule, id, 'key', () => value);
    value = 2;
    expect(
      () => cache.of(molecule, id, 'key', () => value),
      throwsA(isA<AssertionError>()),
    );
  });
}

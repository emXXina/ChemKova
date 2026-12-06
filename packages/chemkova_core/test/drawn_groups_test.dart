// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

final carbon = ChemicalElement.parse('C');
final oxygen = ChemicalElement.parse('O');

/// A methyl carbon at the origin with [label] on its right.
Molecule methylWith(String label) => Molecule(
  atoms: {
    0: Atom(carbon),
    1: Atom(carbon, position: const Point2(1.5, 0), alias: label),
  },
  bonds: {0: const Bond(0, 1)},
);

Point2 around(Point2 centre, double degrees) => Point2(
  centre.x + 1.5 * math.cos(degrees * math.pi / 180),
  centre.y + 1.5 * math.sin(degrees * math.pi / 180),
);

/// Decalin with an attachment point on a corner next to the fused bond,
/// as two hexagons side by side.
Molecule decalinGroup() {
  const a = Point2(0, 0);
  final b = Point2(1.5 * math.sqrt(3), 0);
  final atoms = <int, Atom>{
    for (var k = 0; k < 6; k++)
      k: Atom(carbon, position: around(a, 30.0 + 60 * k)),
    6: Atom(carbon, position: around(b, 90)),
    7: Atom(carbon, position: around(b, 30)),
    8: Atom(carbon, position: around(b, -30)),
    9: Atom(carbon, position: around(b, -90)),
    10: Atom(
      carbon,
      position: Point2(3 * math.cos(150 * math.pi / 180), 1.5),
      alias: attachmentPointAlias,
    ),
  };
  final pairs = [
    for (var k = 0; k < 6; k++) (k, (k + 1) % 6),
    (0, 6), (6, 7), (7, 8), (8, 9), (9, 5), (2, 10), //
  ];
  return Molecule(
    atoms: atoms,
    bonds: {for (final (i, (x, y)) in pairs.indexed) i: Bond(x, y)},
  );
}

/// Butan-2-ol's carbinol carbon bonded through, with a wedge to its ethyl.
Molecule butanolGroup() => Molecule(
  atoms: {
    0: Atom(carbon, position: const Point2(-1.5, 0), alias: '*'),
    1: Atom(carbon),
    2: Atom(carbon, position: const Point2(0.75, 1.299)),
    3: Atom(carbon, position: const Point2(2.25, 1.299)),
    4: Atom(oxygen, position: const Point2(0.75, -1.299)),
  },
  bonds: {
    0: const Bond(0, 1),
    1: const Bond(1, 2, stereo: BondStereo.wedge),
    2: const Bond(2, 3),
    3: const Bond(1, 4),
  },
);

/// [group] with its attachment point a methyl carbon, the compound it makes
/// on a methyl.
Molecule onMethyl(Molecule group) {
  var result = group;
  for (final MapEntry(key: id, value: atom) in group.atoms.entries) {
    if (isAttachmentPoint(atom)) {
      result = result.replaceAtom(id, Atom(carbon, position: atom.position));
    }
  }
  return result;
}

void main() {
  tearDown(() {
    useDrawnGroups(const []);
    useDrawingGroups(const []);
  });

  test('a group needs exactly one attachment point with one bond', () {
    expect(drawnGroupProblem(decalinGroup()), isNull);
    expect(drawnGroupProblem(onMethyl(decalinGroup())), contains('no'));
    final twice = decalinGroup().replaceAtom(
      0,
      Atom(carbon, position: around(const Point2(0, 0), 30), alias: '*'),
    );
    expect(drawnGroupProblem(twice), contains('2 attachment points'));
  });

  test('drawn groups are read as labels, after the table', () {
    useDrawnGroups([
      drawnGroup('Dec', 'ceD', decalinGroup()),
      drawnGroup('Me', null, decalinGroup()),
    ]);

    expect(findAbbreviation('Dec')!.isDrawn, isTrue);
    expect(findAbbreviation('ceD')!.name, 'Dec');
    expect(findBuiltInAbbreviation('Dec'), isNull);
    expect(tableSpellingIgnoringCase('dec'), 'Dec');
    expect(builtInSpellingIgnoringCase('dec'), isNull);
    expect(findAbbreviation('Me')!.isDrawn, isFalse);
    expect(findAbbreviation('Dec', charge: 1), isNull);

    useDrawnGroups(const []);
    expect(findAbbreviation('Dec'), isNull);
  });

  test('without a backwards spelling the label isn\'t turned round', () {
    final group = drawnGroup('Dec', null, decalinGroup());

    expect(group.reversed, 'Dec');
    expect(group.reversedLead, isNull);
    expect(group.bonds, 1);
  });

  test('expanding places fused rings as drawn', () {
    useDrawnGroups([drawnGroup('Dec', null, decalinGroup())]);

    final expanded = expandAbbreviations(methylWith('Dec'));

    expect(expanded.atoms.length, 11);
    expect(expanded.bonds.length, 12);
    for (final bond in expanded.bonds.values) {
      final from = expanded.atoms[bond.begin]!.position;
      final to = expanded.atoms[bond.end]!.position;
      expect(
        math.sqrt(math.pow(to.x - from.x, 2) + math.pow(to.y - from.y, 2)),
        closeTo(1.5, 1e-6),
      );
    }
    final reference = onMethyl(decalinGroup());
    expect(
      sameStructure(
        expanded,
        expanded.atoms.keys,
        reference,
        reference.atoms.keys,
      ),
      isTrue,
    );
  });

  test('expanding keeps the stereocentres as drawn', () {
    useDrawnGroups([drawnGroup('Bol', null, butanolGroup())]);

    final expanded = expandAbbreviations(methylWith('Bol'));
    final reference = onMethyl(butanolGroup());
    final mirrored = reference.replaceBond(
      1,
      const Bond(1, 2, stereo: BondStereo.hash),
    );

    expect(
      sameStructure(
        expanded,
        expanded.atoms.keys,
        reference,
        reference.atoms.keys,
      ),
      isTrue,
    );
    expect(
      sameStructure(
        expanded,
        expanded.atoms.keys,
        mirrored,
        mirrored.atoms.keys,
      ),
      isFalse,
    );
  });

  test('a group file keeps its label beside the drawing', () {
    final document = Document(molecule: decalinGroup());
    final text = writeChemKovaFile(
      document,
      group: (label: 'CO2Bn', backwards: 'BnO2C'),
    );

    expect(readChemKovaGroupSpelling(text), (
      label: 'CO2Bn',
      backwards: 'BnO2C',
    ));
    expect(readChemKovaFile(text).molecule.atoms.length, 11);
    expect(readChemKovaGroupSpelling(writeChemKovaFile(document)), isNull);
    expect(
      readChemKovaGroupSpelling(
        writeChemKovaFile(document, group: (label: 'Dec', backwards: null)),
      ),
      (label: 'Dec', backwards: null),
    );
  });

  test('a drawing carries the definitions of the drawn groups it uses', () {
    useDrawnGroups([drawnGroup('Dec', 'ceD', decalinGroup())]);
    final (molecule, _) = methylWith(
      'Dec',
    ).addAtom(Atom(carbon, position: const Point2(5, 5), alias: 'ceD'));

    final text = writeChemKovaFile(Document(molecule: molecule));
    useDrawnGroups(const []);
    final definitions = readChemKovaGroupDefinitions(text);

    expect(definitions, hasLength(1));
    expect(definitions.single.label, 'Dec');
    expect(definitions.single.backwards, 'ceD');
    expect(drawnGroupProblem(definitions.single.drawing), isNull);
    expect(readChemKovaFile(text).molecule.atoms, hasLength(3));
    final plain = writeChemKovaFile(Document(molecule: molecule));
    expect(readChemKovaGroupDefinitions(plain), isEmpty);
    expect(readChemKovaGroupDefinitions('not json'), isEmpty);
  });

  test('a drawing\'s own definition makes its label read as nothing', () {
    useDrawnGroups([drawnGroup('Dec', null, decalinGroup())]);
    final theirs = (
      label: 'Dec',
      backwards: 'ceD',
      drawing: butanolGroup(),
    );
    useDrawingGroups([theirs]);

    expect(findAbbreviation('Dec'), isNull);
    expect(findAbbreviation('ceD'), isNull);
    expect(findLibraryAbbreviation('Dec'), isNotNull);
    expect(drawingGroupFor('ceD'), theirs);
    expect(drawingGroups, [theirs]);
    expect(expandAbbreviations(methylWith('Dec')).atoms, hasLength(2));

    final text = writeChemKovaFile(Document(molecule: methylWith('Dec')));
    final carried = readChemKovaGroupDefinitions(text).single;
    expect(carried.backwards, 'ceD');
    expect(carried.drawing.atoms, hasLength(5));

    final drawnOut = expandAbbreviation(
      methylWith('Dec'),
      1,
      as: drawnGroup(theirs.label, theirs.backwards, theirs.drawing),
    )!;
    expect(drawnOut.atoms, hasLength(5));

    useDrawingGroups(const []);
    expect(findAbbreviation('Dec')!.isDrawn, isTrue);
  });
}

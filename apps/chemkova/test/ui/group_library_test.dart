// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova/src/ui/group_library.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory library;
  final separator = Platform.pathSeparator;
  final carbon = ChemicalElement.parse('C');

  setUp(() async {
    library = await Directory.systemTemp.createTemp('chemkova_groups');
  });

  tearDown(() => library.delete(recursive: true));

  /// Ethyl, bonded through its CH₂ to an attachment point.
  final ethyl = Molecule(
    atoms: {
      0: Atom(carbon, alias: attachmentPointAlias),
      1: Atom(carbon, position: const Point2(1.5, 0)),
      2: Atom(carbon, position: const Point2(2.25, 1.299)),
    },
    bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
  );

  Future<void> write(String path, String text) async {
    final file = File(
      '${GroupLibrary.groupsFolder(library).path}$separator'
      '${path.replaceAll('/', separator)}',
    );
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  test('saves a group with its label beside the drawing', () async {
    final file = await GroupLibrary.newFile(library, 'CO2/Et');
    await GroupLibrary.save(file, ethyl, (label: 'Qet', backwards: 'teQ'));
    final again = await GroupLibrary.newFile(library, 'CO2/Et');

    final groups = await GroupLibrary().scan(library);

    expect(file.path, endsWith('CO2_Et.chemkova'));
    expect(again.path, endsWith('CO2_Et 2.chemkova'));
    expect(groups.single.label, 'Qet');
    expect(groups.single.backwards, 'teQ');
    expect(groups.single.problem, isNull);
    expect(groups.single.group!.reversed, 'teQ');
  });

  test('scanning again gives the same groups while no file changed', () async {
    await write('Qyx.chemkova', writeChemKovaFile(Document(molecule: ethyl)));
    final reader = GroupLibrary();

    final first = await reader.scan(library);
    expect(reader.unchanged, isFalse);
    final second = await reader.scan(library);
    expect(reader.unchanged, isTrue);
    expect(second, same(first));

    await write('Qzz.chemkova', writeChemKovaFile(Document(molecule: ethyl)));
    final third = await reader.scan(library);
    expect(reader.unchanged, isFalse);
    expect([for (final group in third) group.label], ['Qyx', 'Qzz']);
  });

  test('a file made by hand takes its file name as its label', () async {
    await write(
      'Protecting/Qyx.chemkova',
      writeChemKovaFile(Document(molecule: ethyl)),
    );

    final group = (await GroupLibrary().scan(library)).single;

    expect(group.label, 'Qyx');
    expect(group.pathInGroups, 'Protecting/Qyx.chemkova');
    expect(group.group, isNotNull);
    expect(GroupLibrary.otherFileName(group), isNull);
  });

  test('a new label renames a file named after the old one', () async {
    final file = await GroupLibrary.newFile(library, 'Qet');
    await GroupLibrary.save(file, ethyl, (label: 'Qet', backwards: null));
    await write(
      'Hand made.chemkova',
      writeChemKovaFile(
        Document(molecule: ethyl),
        group: (label: 'Qyx', backwards: null),
      ),
    );
    final reader = GroupLibrary();
    var groups = await reader.scan(library);

    await GroupLibrary.relabel(groups[1], (label: 'Qaz', backwards: 'zaQ'));
    await GroupLibrary.relabel(groups[0], (label: 'Qyy', backwards: null));
    groups = await reader.scan(library);

    expect(
      [for (final group in groups) group.pathInGroups],
      ['Hand made.chemkova', 'Qaz.chemkova'],
    );
    expect([for (final group in groups) group.label], ['Qyy', 'Qaz']);
    expect(groups[1].backwards, 'zaQ');
    expect(GroupLibrary.otherFileName(groups[0]), 'Hand made.chemkova');
    expect(GroupLibrary.otherFileName(groups[1]), isNull);

    await GroupLibrary.delete(groups[0]);
    expect(await reader.scan(library), hasLength(1));
  });

  test('groups that can\'t be used say why', () async {
    final noPoint = ethyl.replaceAtom(0, Atom(carbon));
    await write('A.chemkova', writeChemKovaFile(Document(molecule: noPoint)));
    await write(
      'B.chemkova',
      writeChemKovaFile(
        Document(molecule: ethyl),
        group: (label: 'OMe', backwards: null),
      ),
    );
    await write(
      'C.chemkova',
      writeChemKovaFile(
        Document(molecule: ethyl),
        group: (label: 'Zed', backwards: null),
      ),
    );
    await write(
      'D.chemkova',
      writeChemKovaFile(
        Document(molecule: ethyl),
        group: (label: 'zed', backwards: null),
      ),
    );
    await write('E.chemkova', 'not json');
    await write('F.mol', writeMolfile(ethyl));

    final groups = await GroupLibrary().scan(library);

    expect([for (final group in groups) group.label], [
      'A',
      'OMe',
      'Zed',
      'zed',
      'E',
    ]);
    expect(groups[0].problem, contains('attachment point'));
    expect(groups[1].problem, contains('reads OMe differently'));
    expect(groups[2].problem, isNull);
    expect(groups[3].problem, contains('Another'));
    expect(groups[4].problem, isNotNull);
  });

  test('a drawing\'s unknown groups are added, marked new', () async {
    useDrawnGroups([drawnGroup('Qet', null, ethyl)]);
    addTearDown(() => useDrawnGroups(const []));
    final (withAtom, _) = ethyl.addAtom(
      Atom(carbon, position: const Point2(3.75, 1.299)),
    );
    final (propyl, _) = withAtom.addBond(const Bond(2, 3));

    final added = await GroupLibrary.import(library, [
      (label: 'Qet', backwards: null, drawing: ethyl),
      (label: 'OMe', backwards: null, drawing: ethyl),
      (label: 'Qpr', backwards: 'rpQ', drawing: propyl),
      (label: 'Qpr', backwards: null, drawing: ethyl),
      (label: 'Qno', backwards: null, drawing: ethyl.removeAtom(0)),
    ], 'Ester.chemkova');
    var groups = await GroupLibrary().scan(library);

    expect(added, isTrue);
    expect([for (final group in groups) group.label], ['Qpr']);
    expect(groups.single.backwards, 'rpQ');
    expect(groups.single.importedFrom, 'Ester.chemkova');
    expect(groups.single.group, isNotNull);

    await GroupLibrary.markSeen(groups);
    groups = await GroupLibrary().scan(library);
    expect(groups.single.importedFrom, isNull);
    expect(groups.single.backwards, 'rpQ');
  });

  test('a label ChemKova now reads as built-in drops out', () async {
    // Benzyl: the attachment point, the CH2, then a Kekulé benzene ring.
    final benzyl = Molecule(
      atoms: {
        0: Atom(carbon, alias: attachmentPointAlias),
        for (var i = 1; i <= 7; i++)
          i: Atom(carbon, position: Point2(1.5 * i, i.isEven ? 1.0 : 0.0)),
      },
      bonds: {
        0: const Bond(0, 1),
        1: const Bond(1, 2),
        for (var i = 2; i <= 7; i++)
          i: Bond(
            i,
            i == 7 ? 2 : i + 1,
            order: i.isEven ? BondOrder.double : BondOrder.single,
          ),
      },
    );
    for (final (name, drawing) in [('Same', benzyl), ('Other', ethyl)]) {
      await write(
        '$name.chemkova',
        writeChemKovaFile(
          Document(molecule: drawing),
          group: (label: 'Bn', backwards: null),
        ),
      );
    }

    final groups = await GroupLibrary().scan(library);

    expect([for (final group in groups) group.pathInGroups], [
      'Other.chemkova',
      'Same.chemkova',
    ]);
    expect(groups[0].problem, contains('reads Bn differently'));
    expect(groups[0].group, isNull);
    expect(groups[1].problem, isNull);
    expect(groups[1].note, contains('knows Bn already'));
    expect(groups[1].group, isNull);
  });
}

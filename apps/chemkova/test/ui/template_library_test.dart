// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/ui/template_library.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory library;
  late String templates;
  final separator = Platform.pathSeparator;

  setUp(() async {
    library = await Directory.systemTemp.createTemp('chemkova_library');
    templates = '${library.path}$separator${TemplateLibrary.folderName}';
  });

  tearDown(() => library.delete(recursive: true));

  final (methane, _) = Molecule().addAtom(Atom(ChemicalElement.parse('C')));
  final drawing = writeChemKovaFile(Document(molecule: methane));

  Future<void> write(String path, String text) async {
    final file = File('$templates$separator${path.replaceAll('/', separator)}');
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  /// Each section's title and then its templates, as lists, since records
  /// compare lists inside them by identity.
  List<List<String>> named(List<TemplateSection> sections) => [
    for (final section in sections)
      [section.title, for (final t in section.templates) t.pathInSection],
  ];

  test('an empty or missing folder has an empty Custom section', () async {
    final sections = await TemplateLibrary(estimateSpanWidth).scan(library);

    expect(named(sections), [
      ['Custom'],
    ]);
    expect(sections.single.id, 'custom');
  });

  test('subfolders are sections, with every file below them', () async {
    await write('Benzene.chemkova', drawing);
    await write('Reagents/b.mol', writeMolfile(methane));
    await write('Reagents/Acids/a.chemkova', drawing);
    await write('Reagents/notes.txt', 'not a drawing');
    await write('Empty/Deeper/readme.txt', 'nothing to place');

    final sections = await TemplateLibrary(estimateSpanWidth).scan(library);

    expect(named(sections), [
      ['Custom', 'Benzene.chemkova'],
      ['Reagents – Custom', 'b.mol', 'Acids/a.chemkova'],
    ]);
    expect(sections.last.id, 'custom/Reagents');
    expect(sections.last.templates.first.name, 'b');
    expect(
      sections.last.templates.last.pathInTemplates,
      'Reagents/Acids/a.chemkova',
    );
    expect(
      TemplateLibrary.find(sections, 'Reagents/Acids/a.chemkova'),
      same(sections.last.templates.last),
    );
    expect(TemplateLibrary.find(sections, 'Acids/a.chemkova'), isNull);
    expect(sections.last.templates.first.document, isNotNull);
  });

  test('a file that can\'t be read says why', () async {
    await write('Broken.chemkova', 'not json');

    final template = (await TemplateLibrary(
      estimateSpanWidth,
    ).scan(library)).first.templates.single;

    expect(template.document, isNull);
    expect(template.error, isNotNull);
  });

  test('reads a file again only once it changed', () async {
    await write('Methane.chemkova', drawing);
    final reader = TemplateLibrary(estimateSpanWidth);

    final first = (await reader.scan(library)).first.templates.single;
    final again = (await reader.scan(library)).first.templates.single;
    await write('Methane.chemkova', 'changed');
    await File(first.path).setLastModified(DateTime(2001));
    final changed = (await reader.scan(library)).first.templates.single;

    expect(again, same(first));
    expect(changed.document, isNull);
  });

  test('saves a template where the panel shows it', () async {
    await write('Reagents/Old.chemkova', drawing);

    final file = TemplateLibrary.fileFor(library, 'Reagents', 'Methane');
    await TemplateLibrary.save(file, Document(molecule: methane));
    await TemplateLibrary.save(
      TemplateLibrary.fileFor(library, 'Solvents', 'Water'),
      Document(molecule: methane),
    );
    final sections = await TemplateLibrary(estimateSpanWidth).scan(library);

    expect(await TemplateLibrary.subfolders(library), ['Reagents', 'Solvents']);
    expect(named(sections), [
      ['Custom'],
      ['Reagents – Custom', 'Methane.chemkova', 'Old.chemkova'],
      ['Solvents – Custom', 'Water.chemkova'],
    ]);
  });

  test('renames, moves and deletes templates', () async {
    await write('Benzene.chemkova', drawing);
    await write('Reagents/Acids/HCl.mol', writeMolfile(methane));
    await write('Reagents/Boc.chemkova', drawing);
    final reader = TemplateLibrary(estimateSpanWidth);
    CustomTemplate at(List<TemplateSection> sections, String path) =>
        TemplateLibrary.find(sections, path)!;

    var sections = await reader.scan(library);
    expect(
      await TemplateLibrary.rename(
        library,
        at(sections, 'Reagents/Acids/HCl.mol'),
        'Hydrogen chloride',
      ),
      'Reagents/Acids/Hydrogen chloride.mol',
    );
    sections = await reader.scan(library);
    expect(
      await TemplateLibrary.move(
        library,
        at(sections, 'Reagents/Acids/Hydrogen chloride.mol'),
        null,
      ),
      'Hydrogen chloride.mol',
    );
    sections = await reader.scan(library);
    expect(
      await TemplateLibrary.move(
        library,
        at(sections, 'Benzene.chemkova'),
        'Rings',
      ),
      'Rings/Benzene.chemkova',
    );
    sections = await reader.scan(library);

    expect(named(sections), [
      ['Custom', 'Hydrogen chloride.mol'],
      ['Reagents – Custom', 'Boc.chemkova'],
      ['Rings – Custom', 'Benzene.chemkova'],
    ]);
    expect(
      await Directory(
        '$templates${separator}Reagents${separator}Acids',
      ).exists(),
      isFalse,
    );

    await TemplateLibrary.delete(
      library,
      at(sections, 'Rings/Benzene.chemkova'),
    );
    sections = await reader.scan(library);

    expect(await TemplateLibrary.subfolders(library), ['Reagents']);
    expect(named(sections), [
      ['Custom', 'Hydrogen chloride.mol'],
      ['Reagents – Custom', 'Boc.chemkova'],
    ]);
  });

  test('renaming or moving onto another file is refused', () async {
    await write('A.chemkova', drawing);
    await write('B.chemkova', drawing);
    await write('Reagents/A.chemkova', drawing);
    final sections = await TemplateLibrary(estimateSpanWidth).scan(library);
    final a = TemplateLibrary.find(sections, 'A.chemkova')!;

    await expectLater(
      TemplateLibrary.rename(library, a, 'B'),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      TemplateLibrary.move(library, a, 'Reagents'),
      throwsA(isA<FileSystemException>()),
    );
    expect(await File(a.path).exists(), isTrue);
    expect(await TemplateLibrary.rename(library, a, 'a'), 'a.chemkova');
  });

  test('choosing a Templates folder chooses its library', () async {
    final chosen = Directory(templates);
    await chosen.create();

    expect((await TemplateLibrary.libraryFor(chosen)).path, library.path);
    expect((await TemplateLibrary.libraryFor(library)).path, library.path);

    await TemplateLibrary.templatesFolder(chosen).create();

    expect((await TemplateLibrary.libraryFor(chosen)).path, chosen.path);
  });

  test('a template keeps the group definitions it carries', () async {
    final carbon = ChemicalElement.parse('C');
    final group = Molecule(
      atoms: {
        0: Atom(carbon, alias: attachmentPointAlias),
        1: Atom(carbon, position: const Point2(1.5, 0)),
      },
      bonds: {0: const Bond(0, 1)},
    );
    useDrawnGroups([drawnGroup('Qme', null, group)]);
    final labelled = Molecule(atoms: {0: Atom(carbon, alias: 'Qme')});
    await write(
      'Reagents/Labelled.chemkova',
      writeChemKovaFile(Document(molecule: labelled)),
    );
    useDrawnGroups(const []);

    final template = (await TemplateLibrary(
      estimateSpanWidth,
    ).scan(library)).last.templates.single;

    expect([for (final it in template.definitions) it.label], ['Qme']);
    expect(template.fileName, 'Labelled.chemkova');
  });

  test('a missing folder has no subfolders', () async {
    expect(await TemplateLibrary.subfolders(library), isEmpty);
  });

  test('names that Windows can\'t give a file are refused', () {
    for (final name in ['Boc-Gly', 'CO2Me (protected)', 'α-D-glucose']) {
      expect(TemplateLibrary.nameProblem(name), isNull, reason: name);
    }
    for (final name in [
      '',
      '   ',
      'A/B',
      'what?',
      'a:b',
      ' leading',
      'trailing.',
      'CON',
      'nul.txt',
      'com1',
    ]) {
      expect(TemplateLibrary.nameProblem(name), isNotNull, reason: name);
    }
  });
}

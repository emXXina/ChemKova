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

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova/src/ui/file_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('chemkova'));
  tearDown(() => folder.deleteSync(recursive: true));

  List<String> names() => [
    for (final entry in folder.listSync()) entry.uri.pathSegments.last,
  ];

  test('gives a file written over another case\'s the name chosen', () async {
    File('${folder.path}/TEst.pdf').writeAsStringSync('old');
    final path = '${folder.path}/Test.pdf';
    File(path).writeAsStringSync('new');

    await writtenWithChosenName(path);

    // Where case counts, as on Linux, both files are there, each with its
    // own name.
    expect(names(), contains('Test.pdf'));
    expect(File(path).readAsStringSync(), 'new');
  });

  test('leaves a file with the name chosen as it is', () async {
    final path = '${folder.path}/Test.pdf';
    File(path).writeAsStringSync('new');

    await writtenWithChosenName(path);

    expect(names(), ['Test.pdf']);
  });

  test('names a file there, as the folder has it', () async {
    File('${folder.path}/TEst.pdf').writeAsStringSync('old');

    expect(await existingFileName('${folder.path}/TEst.pdf'), 'TEst.pdf');
    expect(await existingFileName('${folder.path}/Other.pdf'), isNull);
    // TEst.pdf where case is ignored, as on Windows; none where it counts.
    expect(
      await existingFileName('${folder.path}/Test.pdf'),
      anyOf('TEst.pdf', isNull),
    );
  });
}

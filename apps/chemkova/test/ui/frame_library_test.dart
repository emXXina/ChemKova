// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova/src/editor/frames.dart';
import 'package:chemkova/src/ui/frame_library.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory library;
  final separator = Platform.pathSeparator;

  setUp(() async {
    library = await Directory.systemTemp.createTemp('chemkova_frames');
  });

  tearDown(() => library.delete(recursive: true));

  Future<void> write(String path, String text) async {
    final file = File(
      '${FrameLibrary.framesFolder(library).path}$separator'
      '${path.replaceAll('/', separator)}',
    );
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  test('a saved frame comes back by its file name, with its size, margins, '
      'cut and unit', () async {
    final preset = (
      name: 'Thesis',
      width: 595.28,
      height: 841.89,
      margins: const FrameMargins(left: 85, top: 72, right: 60, bottom: 72),
      cutAtTextArea: true,
      unit: FrameUnit.cm,
    );
    final file = FrameLibrary.fileFor(library, 'Thesis');
    await FrameLibrary.save(file, preset);

    final frames = await FrameLibrary().scan(library);

    expect(file.path, endsWith('Frames${separator}Thesis.chemkova'));
    expect(frames.single.name, 'Thesis');
    expect(frames.single.pathInFrames, 'Thesis.chemkova');
    expect(frames.single.problem, isNull);
    expect(frames.single.preset, preset);
  });

  test('files are read at any depth in alphabetical order, and a file '
      'without one frame says so', () async {
    await write(
      'Posters/Big.chemkova',
      writeChemKovaFile(
        Document(
          frames: {
            0: FramePresets.at(FramePresets.a4Page, const Point2(0, 0)),
            1: FramePresets.at(FramePresets.a4Page, const Point2(700, 0)),
          },
        ),
      ),
    );
    await write('a card.chemkova', writeChemKovaFile(Document()));
    await write('Notes.txt', 'not a frame');
    await write('broken.chemkova', '{');

    final frames = await FrameLibrary().scan(library);

    expect(
      [for (final frame in frames) frame.name],
      ['a card', 'broken', 'Big'],
    );
    expect(frames[0].problem, 'The file holds no frame.');
    expect(frames[1].problem, isNotNull);
    expect(frames[2].problem, 'The file holds 2 frames; a saved frame is one.');
    expect(frames[2].pathInFrames, 'Posters/Big.chemkova');
    expect([for (final frame in frames) frame.preset], everyElement(isNull));
  });

  test('renaming keeps the folder and refuses a taken name; deleting '
      'removes the file', () async {
    await FrameLibrary.save(
      FrameLibrary.fileFor(library, 'One'),
      FramePresets.a4InWord,
    );
    await FrameLibrary.save(
      FrameLibrary.fileFor(library, 'Two'),
      FramePresets.a4Page,
    );
    final reader = FrameLibrary();
    var frames = await reader.scan(library);

    await expectLater(
      FrameLibrary.rename(frames[0], 'Two'),
      throwsA(isA<FileSystemException>()),
    );
    await FrameLibrary.rename(frames[0], 'Three');
    frames = await reader.scan(library);
    expect([for (final frame in frames) frame.name], ['Three', 'Two']);
    expect(frames[0].preset!.name, 'Three');
    expect(frames[0].preset!.margins, FrameMargins.all(72));

    await FrameLibrary.delete(frames[1]);
    frames = await reader.scan(library);
    expect([for (final frame in frames) frame.name], ['Three']);
  });

  test('describes a frame in words', () {
    expect(
      frameDescription(FramePresets.a4InWord),
      'A4 · 210 × 297 mm · margins 25.4 mm · cut at the text area',
    );
    expect(
      frameDescription(FramePresets.a4Page),
      'A4 · 210 × 297 mm · no margins',
    );
    expect(
      frameDescription((
        name: 'Slide',
        width: 540,
        height: 960,
        margins: const FrameMargins(left: 72, top: 36, right: 72, bottom: 54),
        cutAtTextArea: false,
        unit: FrameUnit.pt,
      )),
      'Slide 16:9 landscape · 540 × 960 pt · margins 72 / 36 / 72 / 54 pt '
          '(left / top / right / bottom) · cut at the page edge',
    );
  });
}

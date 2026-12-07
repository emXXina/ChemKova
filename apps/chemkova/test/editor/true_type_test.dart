// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/export_fonts.dart';
import 'package:chemkova/src/editor/pdf_export.dart';
import 'package:chemkova/src/editor/svg_export.dart';
import 'package:chemkova/src/editor/true_type.dart';
import 'package:chemkova_core/chemkova_core.dart' show Point2;
import 'package:flutter_test/flutter_test.dart';

/// Arial as Windows and Debian's ttf-mscorefonts-installer keep it, as no
/// font ships with the tests.
final arialPath = [
  r'C:\Windows\Fonts\arial.ttf',
  '/usr/share/fonts/truetype/msttcorefonts/arial.ttf',
].where((path) => File(path).existsSync()).firstOrNull;

const noArial = 'Arial isn\'t installed';

void main() {
  late final TrueTypeFont arial;
  setUpAll(() {
    if (arialPath case final path?) {
      arial = TrueTypeFont.parse(File(path).readAsBytesSync());
    }
  });

  test('refuses what isn\'t a TrueType font', () {
    expect(
      () => TrueTypeFont.parse(Uint8List.fromList(utf8.encode('%PDF-1.4'))),
      throwsFormatException,
    );
    expect(
      () => TrueTypeFont.parse(Uint8List.fromList([0, 1, 0, 0, 0])),
      throwsFormatException,
    );
  });

  test('reads Arial\'s glyphs, widths and name', () {
    expect(arial.unitsPerEm, 2048);
    expect(arial.postScriptName, 'ArialMT');
    expect(arial.advanceOf(arial.glyphOf(0x43)), 1479); // C, 722/1000 em.
    expect(arial.glyphOf(0x3B1), isNot(0)); // α
    expect(arial.glyphOf(0x21CC), 0); // ⇌
    expect(arial.allowsEmbedding, isTrue);
  }, skip: arialPath == null ? noArial : null);

  test('keeps the glyphs used, numbered as before', () {
    final c = arial.glyphOf(0x43);
    final subset = TrueTypeFont.parse(arial.subset([c]));

    expect(subset.glyphCount, arial.glyphCount);
    expect(subset.glyphOf(0x43), c);
    expect(subset.advanceOf(c), arial.advanceOf(c));
    final size = File(arialPath!).lengthSync();
    expect(subset.subset([c]).length, lessThan(size ~/ 4));
  }, skip: arialPath == null ? noArial : null);

  test('PDFs embed it and read back their text', () {
    double widthOf(LabelSpan span) => span.text.runes.fold(
      0.0,
      (width, rune) =>
          width +
          arial.advanceOf(arial.glyphOf(rune)) *
              spanFontSize(span) /
              arial.unitsPerEm,
    );
    const label = LabelOp(Point2(0, 0), [LabelSpan('Cα ⇌')]);
    final fonts = ExportFonts(styles: [arial, null, null, null]);
    final text = latin1.decode(writePdf([label], widthOf, fonts: fonts));

    expect(text, matches(RegExp(r'/BaseFont /[A-Z]{6}\+ArialMT')));
    expect(text, contains('/FontFile2'));
    final c = arial.glyphOf(0x43).toRadixString(16).padLeft(4, '0');
    expect(text, contains('BT /E1 10 Tf'));
    expect(text, contains('<$c> <0043>'));
    expect(pdfWarning([label], widthOf, fonts: fonts), contains('⇌'));
    expect(
      pdfWarning(
        [const LabelOp(Point2(0, 0), [LabelSpan('Cα')])],
        widthOf,
        fonts: fonts,
      ),
      isNull,
    );
  }, skip: arialPath == null ? noArial : null);

  group('a fallback font', () {
    double widthOf(LabelSpan span) => span.text.length * 6.0;
    // Arial stands in for a fallback font, such as Segoe UI Symbol, as
    // none ships with the tests. Without a main font found, Windows'
    // Western European characters are the main font's, which α isn't.
    ExportFonts withFallback({bool fakeBold = false}) => ExportFonts(
      fallbacks: [
        [FallbackFont(arial, fakeBold: fakeBold)],
        [],
        [],
        [],
      ],
    );

    test('draws each character the main font lacks on its own', () {
      final runs = fontRuns(
        const LabelSpan('Cαα-D'),
        10,
        widthOf,
        withFallback(),
      );

      expect([for (final run in runs) run.text], ['C', 'α', 'α', '-D']);
      expect([for (final run in runs) run.fallback != null], [
        false,
        true,
        true,
        false,
      ]);
      expect([for (final run in runs) run.left], [10, 16, 22, 28]);
    });

    test('gives a glyph\'s outline in points, y down', () {
      final contours = glyphOutline(
        FallbackFont(arial),
        0x49, // I, a single rectangle.
        10,
        100,
        50,
      );

      final points = [
        contours.single.start,
        for (final segment in contours.single.segments) segment.to,
      ];
      expect(points.every((point) => point.y <= 50 && point.y > 42), isTrue);
      expect(points.every((point) => point.x > 100 && point.x < 103), isTrue);
      expect(
        contours.single.segments.every((segment) => segment.control == null),
        isTrue,
      );
    });

    test('SVGs draw it as a path, thickened for a made-up bold', () {
      const label = LabelOp(Point2(0, 0), [LabelSpan('Cα')]);
      final svg = writeSvg([label], widthOf, fonts: withFallback());
      expect(svg, contains('<path d="M'));
      expect(svg, contains('>C</tspan>'));
      expect(svg, isNot(contains('α')));

      final bold = writeSvg(
        [label],
        widthOf,
        fonts: withFallback(fakeBold: true),
      );
      expect(bold, contains('stroke-width="0.41"'));
    });

    test('PDFs embed it, slanted and stroked where made up', () {
      const label = LabelOp(Point2(0, 0), [LabelSpan('α')]);
      final pdf = latin1.decode(
        writePdf([label], widthOf, fonts: withFallback(fakeBold: true)),
      );

      expect(pdf, contains('q 0 G 2 Tr 0.41 w BT /E1 10 Tf 1 0 0 1 '));
      expect(pdf, contains('/BaseFont /Helvetica'));
    });
  }, skip: arialPath == null ? noArial : null);
}

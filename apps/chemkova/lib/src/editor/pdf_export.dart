// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:chemkova_core/chemkova_core.dart' show Point2;

import 'drawing.dart';
import 'export_fonts.dart';
import 'export_layout.dart';
import 'true_type.dart';
import 'view.dart';

/// A PDF of [drawing], one page cropped to it and sized in points, so it
/// keeps the ACS sizes when placed in a document or printed.
/// Highlights and warnings are left out.
///
/// Labels are in [fonts], embedded with only the letters used, so they look
/// and sit exactly as on screen, where [widthOf] measures them: Arial, and
/// for what it lacks, such as ⇌, the font the screen falls back on, each
/// such character placed on its own where the screen puts it, so another
/// font's widths don't shift what follows (see [fontRuns]). A fallback
/// font without the style asked for is slanted or thickened, as the screen
/// makes it up.
///
/// Styles without a font found use Helvetica, Helvetica-Bold,
/// Helvetica-Oblique or Helvetica-BoldOblique, which every PDF reader has
/// built in, whose letters are as wide as Arial's, and the built-in Symbol
/// font for Greek letters and signs, upright, as it has no other styles.
///
/// The page is transparent unless [whiteBackground]: readers show it white,
/// but documents it's placed in show through.
///
/// Cut at [cutAt], the frames' cutting edges, it has a page per box, each
/// the box's size, showing only what lies inside it; the fonts are shared.
Uint8List writePdf(
  List<DrawOp> drawing,
  SpanWidth widthOf, {
  bool whiteBackground = false,
  ExportFonts fonts = ExportFonts.none,
  List<PageBox>? cutAt,
}) {
  final layouts = cutAt == null || cutAt.isEmpty
      ? [ExportLayout(drawing, widthOf)]
      : [for (final box in cutAt) ExportLayout(drawing, widthOf, cutAt: box)];
  // Each embedded font, numbered in the order first used, with the glyphs
  // drawn from it and a character each stands for, so text copied from the
  // PDF reads as it should.
  final embedded = <TrueTypeFont, Map<int, int>>{};
  String embeddedName(TrueTypeFont font) {
    embedded.putIfAbsent(font, () => {});
    return 'E${embedded.keys.toList().indexOf(font) + 1}';
  }

  final streams = [
    for (final layout in layouts)
      latin1.encode(
        _pageContent(
          layout,
          widthOf,
          fonts,
          embeddedName,
          embedded,
          whiteBackground: whiteBackground,
        ),
      ),
  ];
  final fontsUsed = embedded.keys.toList();
  // A page and its content stream each, after the catalogue and the page
  // tree; then the five built-in fonts, then five objects per embedded font.
  final pages = layouts.length;
  int pageObject(int page) => 3 + 2 * page;
  int contentObject(int page) => 4 + 2 * page;
  final firstFontObject = 3 + 2 * pages;
  final symbolObject = firstFontObject + 4;
  int firstObjectOf(TrueTypeFont font) =>
      firstFontObject + 5 + 5 * fontsUsed.indexOf(font);

  final pdf = BytesBuilder(copy: false);
  final offsets = <int>[];
  void write(String text) => pdf.add(latin1.encode(text));
  void object(String body, [List<int>? streamBytes]) {
    offsets.add(pdf.length);
    write('${offsets.length} 0 obj\n$body\n');
    if (streamBytes != null) {
      write('stream\n');
      pdf.add(streamBytes);
      write('\nendstream\n');
    }
    write('endobj\n');
  }

  // A comment with bytes above 127 tells tools that the file is binary.
  write('%PDF-1.4\n%âãÏÓ\n');
  object('<< /Type /Catalog /Pages 2 0 R >>');
  object(
    '<< /Type /Pages /Kids ['
    '${[for (var i = 0; i < pages; i++) '${pageObject(i)} 0 R'].join(' ')}] '
    '/Count $pages >>',
  );
  final fontNames = [
    for (var i = 0; i < 4; i++) ' /F${i + 1} ${firstFontObject + i} 0 R',
    ' /F$_symbolFont $symbolObject 0 R',
    for (final (i, font) in fontsUsed.indexed)
      ' /E${i + 1} ${firstObjectOf(font)} 0 R',
  ].join();
  for (final (i, layout) in layouts.indexed) {
    object(
      '<< /Type /Page /Parent 2 0 R '
      '/MediaBox [0 0 ${formatPoints(layout.width)} '
      '${formatPoints(layout.height)}] '
      '/Resources << /Font <<$fontNames >> >> '
      '/Contents ${contentObject(i)} 0 R >>',
    );
    object('<< /Length ${streams[i].length} >>', streams[i]);
  }
  for (final font in [
    'Helvetica',
    'Helvetica-Bold',
    'Helvetica-Oblique',
    'Helvetica-BoldOblique',
  ]) {
    object(
      '<< /Type /Font /Subtype /Type1 /BaseFont /$font '
      '/Encoding << /Type /Encoding /BaseEncoding /WinAnsiEncoding '
      '/Differences [$minusCode /minus] >> >>',
    );
  }
  // Symbol keeps its own encoding, which [_symbolCodes] follows.
  object('<< /Type /Font /Subtype /Type1 /BaseFont /Symbol >>');
  for (final (i, font) in fontsUsed.indexed) {
    final glyphs = embedded[font]!;
    final first = firstObjectOf(font);
    final name = '${_subsetTag(i, glyphs.keys)}+'
        '${font.postScriptName ?? 'Arial'}';
    String scaled(int units) => formatPoints(units * 1000 / font.unitsPerEm);
    final file = font.subset(glyphs.keys);
    final toUnicode = latin1.encode(_toUnicode(glyphs));
    final box = font.boundingBox;
    final widths = [
      for (final glyph in glyphs.keys.toList()..sort())
        '$glyph [${scaled(font.advanceOf(glyph))}]',
    ].join(' ');
    // Identity-H writes each glyph's number as its two-byte code, and
    // the CIDFont's glyphs are numbered as the font's.
    object(
      '<< /Type /Font /Subtype /Type0 /BaseFont /$name '
      '/Encoding /Identity-H /DescendantFonts [${first + 1} 0 R] '
      '/ToUnicode ${first + 4} 0 R >>',
    );
    object(
      '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /$name '
      '/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) '
      '/Supplement 0 >> /FontDescriptor ${first + 2} 0 R '
      '/W [$widths] '
      '/CIDToGIDMap /Identity >>',
    );
    // Flags: nonsymbolic, so its own character map would be read, and
    // italic for italic fonts.
    object(
      '<< /Type /FontDescriptor /FontName /$name '
      '/Flags ${32 + (font.italicAngle != 0 ? 64 : 0)} '
      '/FontBBox [${scaled(box.xMin)} ${scaled(box.yMin)} '
      '${scaled(box.xMax)} ${scaled(box.yMax)}] '
      '/ItalicAngle ${formatPoints(font.italicAngle)} '
      '/Ascent ${scaled(font.ascent)} /Descent ${scaled(font.descent)} '
      '/CapHeight ${scaled(font.capHeight)} '
      '/StemV 80 /FontFile2 ${first + 3} 0 R >>',
    );
    object('<< /Length ${file.length} /Length1 ${file.length} >>', file);
    object('<< /Length ${toUnicode.length} >>', toUnicode);
  }

  final xref = pdf.length;
  // Each entry must be exactly 20 bytes, including its line break.
  write('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  write(
    'trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return pdf.takeBytes();
}

/// One page's content stream: [layout] drawn with its top left corner at
/// the page's, on white if [whiteBackground]. Fallback and Arial glyphs are
/// counted into [embedded] under the names [embeddedName] gives their fonts,
/// which pages share.
String _pageContent(
  ExportLayout layout,
  SpanWidth widthOf,
  ExportFonts fonts,
  String Function(TrueTypeFont) embeddedName,
  Map<TrueTypeFont, Map<int, int>> embedded, {
  required bool whiteBackground,
}) {
  // PDF's y axis points up, from the bottom of the page.
  String x(double points) => formatPoints(points - layout.left);
  String y(double points) => formatPoints(layout.bottom - points);

  final content = StringBuffer();
  if (whiteBackground) {
    // Filled white, then back to black for the labels.
    content.writeln(
      '1 g 0 0 ${formatPoints(layout.width)} ${formatPoints(layout.height)} '
      're f 0 g',
    );
  }
  final lines = layout.ops.whereType<LineOp>();
  final circles = layout.ops.whereType<CircleOp>();
  if (lines.isNotEmpty || circles.isNotEmpty) {
    content.writeln('0 G 1 J 1 j'); // Black, with round caps and joins.
    for (final line in lines) {
      content.writeln(
        '${formatPoints(line.width)} w '
        '${x(line.from.x)} ${y(line.from.y)} m '
        '${x(line.to.x)} ${y(line.to.y)} l S',
      );
    }
    for (final circle in circles) {
      content.writeln(
        '${formatPoints(circle.width)} w ${_circle(circle, x, y)}',
      );
    }
  }
  for (final polygon in layout.ops.whereType<PolygonOp>()) {
    final points = polygon.points;
    content.writeln(
      '${x(points.first.x)} ${y(points.first.y)} m '
      '${[for (final p in points.skip(1)) '${x(p.x)} ${y(p.y)} l'].join(' ')} '
      'h f',
    );
  }
  for (final label in layout.ops.whereType<LabelOp>()) {
    final lefts = spanLefts(label, [
      for (final span in label.spans) widthOf(span),
    ], widthOf: widthOf);
    for (final (i, span) in label.spans.indexed) {
      final size = formatPoints(spanFontSize(span));
      final baseline = y(spanBaseline(label, span));
      final main = fonts.mainFont(span);
      void show(String name, String left, String string) => content.writeln(
        'BT /$name $size Tf $left $baseline Td $string Tj ET',
      );
      for (final run in fontRuns(
        span,
        lefts[i],
        widthOf,
        fonts,
      )) {
        if (run.fallback case final fallback?) {
          final font = fallback.font;
          final name = embeddedName(font);
          final string = _glyphString(run.text, font, embedded[font]!);
          final slant = fallback.fakeItalic
              ? formatPoints(fakeItalicSlant)
              : '0';
          // Thickened by stroking the outline too, in its own graphics
          // state, so the line width and mode don't carry on.
          final bold = fallback.fakeBold
              ? '2 Tr ${formatPoints(fakeBoldWidth(spanFontSize(span)))} w '
              : '';
          content.writeln(
            'q 0 G $bold'
            'BT /$name $size Tf 1 0 $slant 1 ${x(run.left)} $baseline Tm '
            '$string Tj ET Q',
          );
        } else if (main != null) {
          final name = embeddedName(main);
          final string = _glyphString(run.text, main, embedded[main]!);
          show(name, x(run.left), string);
        } else {
          var start = 0;
          for (final (:text, :face) in _helveticaRuns(run.text)) {
            final before = run.text.substring(0, start);
            final left = before.isEmpty
                ? run.left
                : run.left + widthOf(span.withText(before));
            if (face == _Face.symbol) {
              show('F$_symbolFont', x(left), '(${_symbolString(text)})');
            } else {
              show('F${fontStyleOf(span) + 1}', x(left), '(${_pdfString(text)})');
            }
            start += text.length;
          }
        }
      }
    }
  }
  return content.toString();
}

/// PDF has no circles, so this draws four Bézier curves, each a quarter
/// circle, with control points [_kappa] of the radius from the ends.
String _circle(
  CircleOp circle,
  String Function(double) x,
  String Function(double) y,
) {
  final Point2(x: cx, y: cy) = circle.centre;
  final r = circle.radius;
  final k = _kappa * r;
  String point(double px, double py) => '${x(px)} ${y(py)}';
  return [
    '${point(cx + r, cy)} m',
    '${point(cx + r, cy + k)} ${point(cx + k, cy + r)} ${point(cx, cy + r)} c',
    '${point(cx - k, cy + r)} ${point(cx - r, cy + k)} ${point(cx - r, cy)} c',
    '${point(cx - r, cy - k)} ${point(cx - k, cy - r)} ${point(cx, cy - r)} c',
    '${point(cx + k, cy - r)} ${point(cx + r, cy - k)} ${point(cx + r, cy)} c',
    'S',
  ].join(' ');
}

/// 4/3 (√2 − 1), the usual constant for drawing circles with Bézier curves.
const _kappa = 0.5522847498;

/// Six capitals naming a subset of a font, as PDF asks, the same for the
/// same glyphs, so exporting a drawing twice gives the same file.
String _subsetTag(int style, Iterable<int> glyphs) {
  var hash = style + 1;
  for (final glyph in glyphs.toList()..sort()) {
    hash = (hash * 31 + glyph) % 308915776; // 26⁶
  }
  return String.fromCharCodes([
    for (var i = 0; i < 6; i++, hash ~/= 26) 0x41 + hash % 26,
  ]);
}

/// The glyphs of [text] in [font] as a PDF hex string of their two-byte
/// numbers, adding each to [used] with its character. A character the font
/// lacks is drawn as "?" ([charactersMissingFromPdf]).
String _glyphString(String text, TrueTypeFont font, Map<int, int> used) {
  final codes = StringBuffer('<');
  for (final rune in text.runes) {
    var glyph = font.glyphOf(rune);
    var char = rune;
    if (glyph == 0) {
      char = 0x3F;
      glyph = font.glyphOf(char);
    }
    used.putIfAbsent(glyph, () => char);
    codes.write(glyph.toRadixString(16).padLeft(4, '0'));
  }
  return '$codes>';
}

/// A CMap telling readers which character each glyph in [glyphs] stands
/// for, so copying and searching the PDF's text works.
String _toUnicode(Map<int, int> glyphs) {
  String hex(int value) => value.toRadixString(16).padLeft(4, '0');
  String utf16(int rune) => [
    for (final unit in String.fromCharCode(rune).codeUnits) hex(unit),
  ].join();
  final entries = glyphs.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  final blocks = StringBuffer();
  // At most 100 entries to a block, as the CMap format allows.
  for (var i = 0; i < entries.length; i += 100) {
    final block = entries.skip(i).take(100).toList();
    blocks.writeln('${block.length} beginbfchar');
    for (final MapEntry(key: glyph, value: rune) in block) {
      blocks.writeln('<${hex(glyph)}> <${utf16(rune)}>');
    }
    blocks.writeln('endbfchar');
  }
  return '/CIDInit /ProcSet findresource begin\n'
      '12 dict begin\n'
      'begincmap\n'
      '/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> '
      'def\n'
      '/CMapName /Adobe-Identity-UCS def\n'
      '/CMapType 2 def\n'
      '1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n'
      '$blocks'
      'endcmap\n'
      'CMapName currentdict /CMap defineresource pop\n'
      'end\n'
      'end\n';
}

/// The font number of Symbol, after Helvetica's four styles.
const _symbolFont = 5;

/// Characters Helvetica lacks, by their code in the Symbol font's own
/// encoding. LaTeX's \varrho, ϱ, is drawn as ρ, as Symbol has no ϱ.
const _symbolCodes = {
  'Α': 0x41,
  'Β': 0x42,
  'Χ': 0x43,
  'Δ': 0x44,
  'Ε': 0x45,
  'Φ': 0x46,
  'Γ': 0x47,
  'Η': 0x48,
  'Ι': 0x49,
  'Κ': 0x4B,
  'Λ': 0x4C,
  'Μ': 0x4D,
  'Ν': 0x4E,
  'Ο': 0x4F,
  'Π': 0x50,
  'Θ': 0x51,
  'Ρ': 0x52,
  'Σ': 0x53,
  'Τ': 0x54,
  'Υ': 0x55,
  'ς': 0x56,
  'Ω': 0x57,
  'Ξ': 0x58,
  'Ψ': 0x59,
  'Ζ': 0x5A,
  'α': 0x61,
  'β': 0x62,
  'χ': 0x63,
  'δ': 0x64,
  'ε': 0x65,
  'φ': 0x66,
  'γ': 0x67,
  'η': 0x68,
  'ι': 0x69,
  'ϕ': 0x6A,
  'κ': 0x6B,
  'λ': 0x6C,
  'ν': 0x6E,
  'ο': 0x6F,
  'π': 0x70,
  'θ': 0x71,
  'ρ': 0x72,
  'ϱ': 0x72,
  'σ': 0x73,
  'τ': 0x74,
  'υ': 0x75,
  'ϖ': 0x76,
  'ω': 0x77,
  'ξ': 0x78,
  'ψ': 0x79,
  'ζ': 0x7A,
  'ϑ': 0x4A,
  'ϒ': 0xA1,
  '∆': 0x44,
  'Ω': 0x57,
  '≅': 0x40,
  '∴': 0x5C,
  '⊥': 0x5E,
  '∼': 0x7E,
  '′': 0xA2,
  '≤': 0xA3,
  '∞': 0xA5,
  '↔': 0xAB,
  '←': 0xAC,
  '↑': 0xAD,
  '→': 0xAE,
  '↓': 0xAF,
  '″': 0xB2,
  '≥': 0xB3,
  '∝': 0xB5,
  '∂': 0xB6,
  '≠': 0xB9,
  '≡': 0xBA,
  '≈': 0xBB,
  '↵': 0xBF,
  '⊗': 0xC4,
  '⊕': 0xC5,
  '∅': 0xC6,
  '∩': 0xC7,
  '∪': 0xC8,
  '⊃': 0xC9,
  '⊇': 0xCA,
  '⊂': 0xCC,
  '⊆': 0xCD,
  '∈': 0xCE,
  '∉': 0xCF,
  '∠': 0xD0,
  '∇': 0xD1,
  '∏': 0xD5,
  '√': 0xD6,
  '⋅': 0xD7,
  '∧': 0xD9,
  '∨': 0xDA,
  '⇔': 0xDB,
  '⇐': 0xDC,
  '⇑': 0xDD,
  '⇒': 0xDE,
  '⇓': 0xDF,
  '◊': 0xE0,
  '∑': 0xE5,
  '∫': 0xF2,
};

enum _Face { helvetica, symbol }

/// [text] cut where it changes between Helvetica and Symbol, with each
/// Symbol character on its own, so each is placed where Arial's would be.
/// Characters neither has stay with Helvetica, which writes them as "?".
List<({String text, _Face face})> _helveticaRuns(String text) {
  final runs = <({String text, _Face face})>[];
  final run = StringBuffer();
  var face = _Face.helvetica;
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final next = !inWinAnsi(rune) && _symbolCodes.containsKey(char)
        ? _Face.symbol
        : _Face.helvetica;
    if ((next == _Face.symbol || next != face) && run.isNotEmpty) {
      runs.add((text: run.toString(), face: face));
      run.clear();
    }
    face = next;
    run.write(char);
  }
  if (run.isNotEmpty) runs.add((text: run.toString(), face: face));
  return runs;
}

/// The characters in [drawing]'s labels and texts that no font in [fonts]
/// has, nor Helvetica and Symbol where it has no Arial, in the order they
/// first appear: PDFs write them as "?", and SVGs and EMFs leave them to
/// the fonts of the computer showing them. Texts are read as exports write
/// them, split into labels by [ExportLayout], which needs [widthOf].
List<String> charactersMissingFromPdf(
  List<DrawOp> drawing,
  SpanWidth widthOf, {
  ExportFonts fonts = ExportFonts.none,
}) => {
  for (final label in ExportLayout(drawing, widthOf).ops.whereType<LabelOp>())
    for (final span in label.spans)
      for (final rune in span.text.runes)
        if (rune >= 0x20 &&
            !fonts.hasInMain(rune, span) &&
            fonts.fallbackFor(rune, span) == null &&
            (fonts.mainFont(span) != null ||
                !_symbolCodes.containsKey(String.fromCharCode(rune))))
          String.fromCharCode(rune),
}.toList();

/// That exports can't draw the characters no font found has, for Export As,
/// or null when there are none.
String? pdfWarning(
  List<DrawOp> drawing,
  SpanWidth widthOf, {
  ExportFonts fonts = ExportFonts.none,
}) {
  final missing = charactersMissingFromPdf(drawing, widthOf, fonts: fonts);
  if (missing.isEmpty) return null;
  final one = missing.length == 1;
  final listed = one
      ? missing.single
      : '${missing.sublist(0, missing.length - 1).join(' ')} and '
            '${missing.last}';
  return 'None of the fonts ChemKova can embed has $listed, so PDFs write '
      '${one ? 'it' : 'them'} as "?", and SVGs and copied images show '
      '${one ? 'it' : 'them'} only on computers with a font for '
      '${one ? 'it' : 'them'}.';
}

/// A PDF string in WinAnsiEncoding, which matches Latin-1 for letters and
/// digits. Characters it lacks become "?" ([charactersMissingFromPdf]).
String _pdfString(String text) {
  final escaped = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    if (char == r'\' || char == '(' || char == ')') {
      escaped.write('\\$char');
    } else if (rune >= 0x20 && rune < 0x7F || rune >= 0xA0 && rune <= 0xFF) {
      escaped.write(char);
    } else if (winAnsiExtras[char] case final code?) {
      escaped.write('\\${code.toRadixString(8)}');
    } else {
      escaped.write('?');
    }
  }
  return escaped.toString();
}

/// A PDF string of [text]'s characters in the Symbol font's encoding, each
/// as an octal escape, as some of their codes are ( ) or \.
String _symbolString(String text) => [
  for (final rune in text.runes)
    '\\${_symbolCodes[String.fromCharCode(rune)]!.toRadixString(8)}',
].join();

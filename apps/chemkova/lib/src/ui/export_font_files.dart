// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import '../editor/acs_style.dart';
import '../editor/export_fonts.dart';
import '../editor/true_type.dart';

/// Reads the fonts exports draw with, set by `main`. Tests leave it unset,
/// so they read no files and export with no fonts.
Future<ExportFonts> Function()? exportFontLoader;

Future<ExportFonts>? _exportFonts;

/// The fonts exports draw with, read once, when first needed. Without a
/// loader, a new future each time, as one kept from an earlier test would
/// complete in that test's fake time, which doesn't run any more.
Future<ExportFonts> exportFonts() => switch (exportFontLoader) {
  final load? => _exportFonts ??= load(),
  null => Future.value(ExportFonts.none),
};

/// Reads Arial from the computer, or a font with its widths, such as
/// Liberation Sans, and the fonts the screen falls back on for what it
/// lacks (`AcsStyle.fontFamilyFallback`), each style on its own. ChemKova
/// doesn't ship them: exports embed the user's own copy, as word
/// processors do when saving a PDF, and only where the font's embedding
/// permissions allow it.
Future<ExportFonts> loadExportFonts() async {
  final read = <String, TrueTypeFont?>{};
  Future<TrueTypeFont?> find(
    List<String> names, [
    bool Function(TrueTypeFont font)? accept,
  ]) async {
    for (final name in names) {
      for (final folder in _folders()) {
        final path = '$folder${Platform.pathSeparator}$name';
        final font = read.containsKey(path)
            ? read[path]
            : read[path] = await _read(path);
        if (font != null && (accept?.call(font) ?? true)) return font;
      }
    }
    return null;
  }

  final styles = [
    for (var style = 0; style < 4; style++)
      await find([
        for (final family in _arialFamilies) ...?_files[family]?[style],
      ], _hasArialWidths),
  ];

  final fallbacks = <List<FallbackFont>>[];
  for (var style = 0; style < 4; style++) {
    final bold = style.isOdd;
    final italic = style >= 2;
    final chain = <FallbackFont>[];
    for (final family in AcsStyle.fontFamilyFallback) {
      final files = _files[family];
      if (files == null) continue;
      // The style asked for, or the nearest one there is, with what's
      // missing made up, as the screen does.
      for (final (fileStyle, fakeBold, fakeItalic) in [
        (style, false, false),
        if (bold && italic) (1, false, true),
        if (bold && italic) (2, true, false),
        if (style != 0) (0, bold, italic),
      ]) {
        if (await find(files[fileStyle]) case final font?) {
          chain.add(
            FallbackFont(font, fakeBold: fakeBold, fakeItalic: fakeItalic),
          );
          break;
        }
      }
    }
    fallbacks.add(chain);
  }
  return ExportFonts(styles: styles, fallbacks: fallbacks);
}

/// Arial, then the fonts with its widths, as the screen tries them.
const _arialFamilies = ['Arial', 'Liberation Sans', 'Arimo'];

/// The files of each family, regular, bold, italic and bold italic, as
/// Windows, macOS and Linux distributions name them, none for a style the
/// family doesn't have.
const Map<String, List<List<String>>> _files = {
  'Arial': [
    ['arial.ttf', 'Arial.ttf'],
    ['arialbd.ttf', 'Arial Bold.ttf'],
    ['ariali.ttf', 'Arial Italic.ttf'],
    ['arialbi.ttf', 'Arial Bold Italic.ttf'],
  ],
  'Liberation Sans': [
    ['LiberationSans-Regular.ttf'],
    ['LiberationSans-Bold.ttf'],
    ['LiberationSans-Italic.ttf'],
    ['LiberationSans-BoldItalic.ttf'],
  ],
  'Arimo': [
    ['Arimo-Regular.ttf'],
    ['Arimo-Bold.ttf'],
    ['Arimo-Italic.ttf'],
    ['Arimo-BoldItalic.ttf'],
  ],
  'Segoe UI Symbol': [
    ['seguisym.ttf'],
    [],
    [],
    [],
  ],
  'Segoe UI': [
    ['segoeui.ttf'],
    ['segoeuib.ttf'],
    ['segoeuii.ttf'],
    ['segoeuiz.ttf'],
  ],
  'DejaVu Sans': [
    ['DejaVuSans.ttf'],
    ['DejaVuSans-Bold.ttf'],
    ['DejaVuSans-Oblique.ttf'],
    ['DejaVuSans-BoldOblique.ttf'],
  ],
  'Apple Symbols': [
    ['Apple Symbols.ttf'],
    [],
    [],
    [],
  ],
};

/// Where Windows, macOS and Linux distributions keep fonts.
List<String> _folders() {
  final home = Platform.environment['HOME'];
  return [
    if (Platform.isWindows) ...[
      '${Platform.environment['WINDIR'] ?? r'C:\Windows'}\\Fonts',
      // Fonts installed for one user only.
      if (Platform.environment['LOCALAPPDATA'] case final local?)
        '$local\\Microsoft\\Windows\\Fonts',
    ],
    if (Platform.isMacOS) ...[
      '/System/Library/Fonts',
      '/System/Library/Fonts/Supplemental',
      '/Library/Fonts',
      if (home != null) '$home/Library/Fonts',
    ],
    if (Platform.isLinux) ...[
      // Debian and Ubuntu, Arial from ttf-mscorefonts-installer first.
      '/usr/share/fonts/truetype/msttcorefonts',
      '/usr/share/fonts/truetype/liberation',
      '/usr/share/fonts/truetype/liberation2',
      '/usr/share/fonts/truetype/croscore',
      '/usr/share/fonts/truetype/dejavu',
      // Fedora and RHEL, older and newer.
      '/usr/share/fonts/liberation-sans',
      '/usr/share/fonts/liberation-sans-fonts',
      '/usr/share/fonts/dejavu',
      '/usr/share/fonts/dejavu-sans-fonts',
      '/usr/share/fonts/google-croscore',
      // Arch.
      '/usr/share/fonts/TTF',
      '/usr/share/fonts/liberation',
      '/usr/local/share/fonts',
      if (home != null) ...['$home/.local/share/fonts', '$home/.fonts'],
    ],
  ];
}

/// The font at [path], or null where there's none, it can't be read, or
/// its license doesn't allow embedding it.
Future<TrueTypeFont?> _read(String path) async {
  final file = File(path);
  try {
    if (!await file.exists()) return null;
    final font = TrueTypeFont.parse(await file.readAsBytes());
    return font.allowsEmbedding ? font : null;
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  }
}

/// Arial's widths of characters labels often have, in thousandths of the
/// font size, as `label_font.dart` checks the screen's font against: only
/// those the same in every style, as bold letters such as l are wider.
const _arialWidths = {'C': 722, 'H': 722, 'O': 778, '1': 556};

/// So a file with Arial's name but other widths isn't used, as labels
/// are placed by Arial's widths.
bool _hasArialWidths(TrueTypeFont font) => _arialWidths.entries.every((
  entry,
) {
  final glyph = font.glyphOf(entry.key.codeUnitAt(0));
  if (glyph == 0) return false;
  final width = font.advanceOf(glyph) * 1000 / font.unitsPerEm;
  return (width - entry.value).abs() <= entry.value * 0.015;
});

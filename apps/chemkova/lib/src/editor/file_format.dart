// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'drawing.dart';
import 'renderer.dart';

/// The file types ChemKova opens and saves, chosen by file extension.
enum FileFormat {
  chemkova('ChemKova drawing', 'chemkova'),
  molfile('Molfile', 'mol');

  const FileFormat(this.label, this.extension);

  final String label;
  final String extension;

  /// Null for files ChemKova can't open.
  static FileFormat? forPath(String path) {
    final lowerCase = path.toLowerCase();
    for (final format in values) {
      if (lowerCase.endsWith('.${format.extension}')) return format;
    }
    return null;
  }

  /// Molfiles hold only the molecule, without texts and arrows. Groups such
  /// as OMe go in as their atoms, marked as superatoms so other programs
  /// show the label, and other free text as an alias of the atom's element.
  /// [widthOf] measures labels, which links in a chain, such as CO2, start
  /// their onward bond after.
  String write(
    Document document, {
    SpanWidth widthOf = estimateSpanWidth,
  }) => switch (this) {
    chemkova => writeChemKovaFile(document),
    molfile => () {
      final (molecule, superatoms) = expandAbbreviationsToSuperatoms(
        document.molecule,
        onwardOffset: onwardOffsets(document.molecule, widthOf),
      );
      return writeMolfile(molecule, superatoms: superatoms);
    }(),
  };

  /// Throws a [FormatException] if [text] can't be read in this format.
  Document read(String text) => switch (this) {
    chemkova => readChemKovaFile(text),
    molfile => Document(molecule: readMolfile(text)),
  };
}

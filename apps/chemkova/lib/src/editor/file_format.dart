// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'drawing.dart';
import 'legend.dart';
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

  /// Molfiles hold only the molecule, without texts and arrows, or the
  /// fragments of R-group definitions, whose placeholders defined one way
  /// are filled in ([fillInDefinitions]). Groups such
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
      final structure = fillInDefinitions(document, widthOf).molecule;
      final (molecule, superatoms) = expandAbbreviationsToSuperatoms(
        structure,
        onwardOffset: onwardOffsets(structure, widthOf),
      );
      return writeMolfile(molecule, superatoms: superatoms);
    }(),
  };

  /// Throws a [FormatException] if [text] can't be read in this format.
  /// An RGfile, which ChemDraw also saves as .mol, gives the structure with
  /// its definitions written below it, whose texts [widthOf] measures.
  Document read(String text, {SpanWidth widthOf = estimateSpanWidth}) =>
      switch (this) {
        chemkova => readChemKovaFile(text),
        molfile when isRGroupFile(text) => documentFromRGroupFile(
          readRGroupFile(text),
          widthOf,
        ),
        molfile => Document(molecule: readMolfile(text)),
      };
}

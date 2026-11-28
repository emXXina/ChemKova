import 'package:covalence_core/covalence_core.dart';

import 'drawing.dart';
import 'renderer.dart';

/// The file types Covalence opens and saves, chosen by file extension.
enum FileFormat {
  covalence('Covalence drawing', 'covalence'),
  molfile('Molfile', 'mol');

  const FileFormat(this.label, this.extension);

  final String label;
  final String extension;

  /// Null for files Covalence can't open.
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
    covalence => writeCovalenceFile(document),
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
    covalence => readCovalenceFile(text),
    molfile => Document(molecule: readMolfile(text)),
  };
}

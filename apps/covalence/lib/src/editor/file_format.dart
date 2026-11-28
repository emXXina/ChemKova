import 'package:covalence_core/covalence_core.dart';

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

  /// Molfiles hold only the molecule, without the texts.
  String write(Document document) => switch (this) {
    covalence => writeCovalenceFile(document),
    molfile => writeMolfile(document.molecule),
  };

  /// Throws a [FormatException] if [text] can't be read in this format.
  Document read(String text) => switch (this) {
    covalence => readCovalenceFile(text),
    molfile => Document(molecule: readMolfile(text)),
  };
}

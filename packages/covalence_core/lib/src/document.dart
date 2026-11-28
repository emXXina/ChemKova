import 'molecule.dart';

enum TextScript { normal, subscript, superscript }

/// Part of a [TextItem] in one style. Its text may hold line breaks.
final class TextRun {
  const TextRun(
    this.text, {
    this.bold = false,
    this.script = TextScript.normal,
  });

  final String text;
  final bool bold;
  final TextScript script;

  bool hasStyleOf(TextRun other) =>
      bold == other.bold && script == other.script;
}

/// Free text on the page, such as reagents, conditions or a compound number,
/// not bound to any atom. Its lines are centred on [position].
final class TextItem {
  TextItem(List<TextRun> runs, {required this.position})
    : runs = List.unmodifiable(runs);

  final List<TextRun> runs;

  /// The middle of the first line, at half the height of its capitals, as
  /// an atom label is centred on its atom. In molfile coordinates, like
  /// atoms, so it moves and turns with them.
  final Point2 position;

  String get text => runs.map((run) => run.text).join();

  TextItem movedTo(Point2 position) => TextItem(runs, position: position);
}

/// Everything drawn: the structures and the text around them. Immutable like
/// [Molecule], and text ids are never reused within an edit history either.
final class Document {
  Document({Molecule? molecule, Map<int, TextItem> texts = const {}})
    : this._(molecule ?? Molecule(), texts, null);

  Document._(this.molecule, Map<int, TextItem> texts, int? nextTextId)
    : texts = Map.unmodifiable(texts),
      _nextTextId =
          nextTextId ??
          texts.keys.fold(-1, (highest, id) => id > highest ? id : highest) + 1;

  final Molecule molecule;
  final Map<int, TextItem> texts;
  final int _nextTextId;

  bool get isEmpty => molecule.atoms.isEmpty && texts.isEmpty;

  /// This document itself when [molecule] is its own, so an edit that
  /// changes nothing keeps the document identical.
  Document withMolecule(Molecule molecule) => identical(molecule, this.molecule)
      ? this
      : Document._(molecule, texts, _nextTextId);

  (Document, int) addText(TextItem text) {
    final id = _nextTextId;
    return (Document._(molecule, {...texts, id: text}, id + 1), id);
  }

  Document replaceText(int id, TextItem text) {
    if (!texts.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'No such text');
    }
    return Document._(molecule, {...texts, id: text}, _nextTextId);
  }

  Document removeText(int id) {
    if (!texts.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'No such text');
    }
    return Document._(molecule, {...texts}..remove(id), _nextTextId);
  }
}

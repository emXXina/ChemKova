// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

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

/// Text on the page, such as reagents, conditions or a compound number.
/// Its lines are centred on [position].
final class TextItem {
  TextItem(
    List<TextRun> runs, {
    required this.position,
    this.captionOf,
    this.onArrow,
    bool showsFormula = false,
  }) : runs = List.unmodifiable(runs),
       showsFormula = showsFormula && captionOf != null;

  final List<TextRun> runs;

  /// The middle of the first line, at half the height of its capitals, as
  /// an atom label is centred on its atom. In molfile coordinates, like
  /// atoms, so it moves and turns with them.
  final Point2 position;

  /// An atom of the structure this text is a caption of, such as its
  /// compound number, or null for free text. Any atom of it will do, as
  /// for groups, so atoms drawn onto the structure later count too.
  final int? captionOf;

  /// The arrow this text is written on, such as its reagents, conditions
  /// or yield, or null. A text is a caption or on an arrow, never both.
  final int? onArrow;

  /// Whether this caption shows its structure's molecular formula and
  /// molar mass, which an editor keeps in [runs] as the structure changes.
  /// Only captions can.
  final bool showsFormula;

  String get text => runs.map((run) => run.text).join();

  TextItem movedTo(Point2 position) => TextItem(
    runs,
    position: position,
    captionOf: captionOf,
    onArrow: onArrow,
    showsFormula: showsFormula,
  );

  /// With [runs], showing the formula still unless [showsFormula] is
  /// false, as for runs typed in its place.
  TextItem withRuns(List<TextRun> runs, {bool? showsFormula}) => TextItem(
    runs,
    position: position,
    captionOf: captionOf,
    onArrow: onArrow,
    showsFormula: showsFormula ?? this.showsFormula,
  );

  /// A caption of the structure of [atomId], off any arrow, or free for
  /// null. A formula stays one while it's a caption.
  TextItem captioning(int? atomId) => TextItem(
    runs,
    position: position,
    captionOf: atomId,
    showsFormula: showsFormula,
  );

  /// Written on arrow [arrowId], no caption, or free for null.
  TextItem writtenOn(int? arrowId) =>
      TextItem(runs, position: position, onArrow: arrowId);
}

/// The kinds of straight arrows in reaction schemes.
enum ArrowKind {
  /// →, from starting materials to products.
  reaction,

  /// ⇌, two half-headed arrows for a reaction that goes both ways.
  equilibrium,

  /// ↔, between resonance structures of one molecule.
  resonance,

  /// ⇒, an open arrow from a target back to what it can be made from.
  retrosynthesis,
}

/// A straight arrow from [tail] to [head], in molfile coordinates like
/// atoms, so it moves and turns with them.
final class Arrow {
  const Arrow(
    this.tail,
    this.head, {
    this.kind = ArrowKind.reaction,
    this.fromAtom,
    this.toAtom,
  });

  final Point2 tail;
  final Point2 head;
  final ArrowKind kind;

  /// An atom of the structure before the arrow, at its tail, such as a
  /// starting material, or null when it joins none there. Any atom of it
  /// will do, as for captions, so atoms drawn onto it later count too.
  final int? fromAtom;

  /// An atom of the structure after the arrow, at its head, such as a
  /// product, or null.
  final int? toAtom;

  /// With what it joins kept.
  Arrow copyWith({Point2? tail, Point2? head, ArrowKind? kind}) => Arrow(
    tail ?? this.tail,
    head ?? this.head,
    kind: kind ?? this.kind,
    fromAtom: fromAtom,
    toAtom: toAtom,
  );

  /// Joining the structures of [fromAtom] and [toAtom], or none at an end
  /// for null.
  Arrow joining(int? fromAtom, int? toAtom) =>
      Arrow(tail, head, kind: kind, fromAtom: fromAtom, toAtom: toAtom);
}

/// Items joined to move and align as one, such as an ion pair. A structure
/// belongs to it when any of its atoms is in [atoms], so atoms added to the
/// structure later belong too, and ids of items since deleted are ignored.
final class ItemGroup {
  ItemGroup({
    Set<int> atoms = const {},
    Set<int> texts = const {},
    Set<int> arrows = const {},
  }) : atoms = Set.unmodifiable(atoms),
       texts = Set.unmodifiable(texts),
       arrows = Set.unmodifiable(arrows);

  final Set<int> atoms;
  final Set<int> texts;
  final Set<int> arrows;
}

/// Everything drawn: the structures, the text around them and the arrows
/// between them. Immutable like [Molecule], and text and arrow ids are never
/// reused within an edit history either.
final class Document {
  Document({
    Molecule? molecule,
    Map<int, TextItem> texts = const {},
    Map<int, Arrow> arrows = const {},
    List<ItemGroup> groups = const [],
  }) : this._(molecule ?? Molecule(), texts, arrows, groups, null, null);

  Document._(
    this.molecule,
    Map<int, TextItem> texts,
    Map<int, Arrow> arrows,
    List<ItemGroup> groups,
    int? nextTextId,
    int? nextArrowId,
  ) : texts = Map.unmodifiable(texts),
      arrows = Map.unmodifiable(arrows),
      groups = List.unmodifiable(groups),
      _nextTextId = nextTextId ?? _nextId(texts.keys),
      _nextArrowId = nextArrowId ?? _nextId(arrows.keys);

  static int _nextId(Iterable<int> ids) =>
      ids.fold(-1, (highest, id) => id > highest ? id : highest) + 1;

  final Molecule molecule;
  final Map<int, TextItem> texts;
  final Map<int, Arrow> arrows;
  final List<ItemGroup> groups;
  final int _nextTextId;
  final int _nextArrowId;

  bool get isEmpty => molecule.atoms.isEmpty && texts.isEmpty && arrows.isEmpty;

  Document _copy({
    Molecule? molecule,
    Map<int, TextItem>? texts,
    Map<int, Arrow>? arrows,
    List<ItemGroup>? groups,
    int? nextTextId,
    int? nextArrowId,
  }) => Document._(
    molecule ?? this.molecule,
    texts ?? this.texts,
    arrows ?? this.arrows,
    groups ?? this.groups,
    nextTextId ?? _nextTextId,
    nextArrowId ?? _nextArrowId,
  );

  /// This document itself when [molecule] is its own, so an edit that
  /// changes nothing keeps the document identical.
  Document withMolecule(Molecule molecule) =>
      identical(molecule, this.molecule) ? this : _copy(molecule: molecule);

  Document withGroups(List<ItemGroup> groups) => _copy(groups: groups);

  (Document, int) addText(TextItem text) {
    final id = _nextTextId;
    return (_copy(texts: {...texts, id: text}, nextTextId: id + 1), id);
  }

  Document replaceText(int id, TextItem text) {
    _require(texts, id, 'text');
    return _copy(texts: {...texts, id: text});
  }

  Document removeText(int id) {
    _require(texts, id, 'text');
    return _copy(texts: {...texts}..remove(id));
  }

  (Document, int) addArrow(Arrow arrow) {
    final id = _nextArrowId;
    return (_copy(arrows: {...arrows, id: arrow}, nextArrowId: id + 1), id);
  }

  Document replaceArrow(int id, Arrow arrow) {
    _require(arrows, id, 'arrow');
    return _copy(arrows: {...arrows, id: arrow});
  }

  Document removeArrow(int id) {
    _require(arrows, id, 'arrow');
    return _copy(arrows: {...arrows}..remove(id));
  }

  static void _require(Map<int, Object> items, int id, String what) {
    if (!items.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'No such $what');
    }
  }
}

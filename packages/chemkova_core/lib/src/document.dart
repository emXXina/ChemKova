// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'molecule.dart';

enum TextScript { normal, subscript, superscript }

/// Part of a [TextItem] in one style. Its text may hold line breaks.
final class TextRun {
  const TextRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.smallCaps = false,
    this.script = TextScript.normal,
  });

  final String text;
  final bool bold;
  final bool italic;

  /// Small letters drawn as small capitals (Kapitälchen), as in ᴅ-glucose.
  final bool smallCaps;

  final TextScript script;

  bool hasStyleOf(TextRun other) =>
      bold == other.bold &&
      italic == other.italic &&
      smallCaps == other.smallCaps &&
      script == other.script;
}

/// An item a reaction plus stands between or an arrow joins: a structure,
/// by any of its atoms, as for captions, or a text.
final class ItemRef {
  const ItemRef.atom(int this.atomId) : textId = null;
  const ItemRef.text(int this.textId) : atomId = null;

  final int? atomId;
  final int? textId;

  @override
  bool operator ==(Object other) =>
      other is ItemRef &&
      other.atomId == atomId &&
      other.textId == textId;

  @override
  int get hashCode => Object.hash(atomId, textId);
}

/// Text on the page, such as reagents, conditions or a compound number.
/// Its lines are centred on [position].
final class TextItem {
  TextItem(
    List<TextRun> runs, {
    required this.position,
    this.captionOf,
    this.onArrow,
    this.onBracket,
    this.numberOf,
    this.plusAfter,
    this.plusBefore,
    bool showsFormula = false,
    this.autoFormat = true,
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
  /// or yield, or null. A text belongs to one structure, arrow, bracket or
  /// text at most.
  final int? onArrow;

  /// The bracket this text stands at, after its top or bottom corner, such
  /// as a charge or the n of a repeating unit, or null.
  final int? onBracket;

  /// The text this is the compound number of, such as NADH written on an
  /// arrow, or null. Such a number stands under its text.
  final int? numberOf;

  /// For a reaction plus, the item it comes after, as A in A + B, or null.
  final ItemRef? plusAfter;

  /// For a reaction plus, the item it comes before, as B in A + B, or null.
  final ItemRef? plusBefore;

  /// Whether this caption shows its structure's molecular formula and
  /// molar mass, which an editor keeps in [runs] as the structure changes.
  /// Only captions can.
  final bool showsFormula;

  /// Whether typing in this text formats formulas as chemists write them,
  /// with counts lowered and words such as ch3 in capitals. Each text can
  /// turn it off, for text that isn't chemistry.
  final bool autoFormat;

  String get text => runs.map((run) => run.text).join();

  TextItem movedTo(Point2 position) => TextItem(
    runs,
    position: position,
    captionOf: captionOf,
    onArrow: onArrow,
    onBracket: onBracket,
    numberOf: numberOf,
    plusAfter: plusAfter,
    plusBefore: plusBefore,
    showsFormula: showsFormula,
    autoFormat: autoFormat,
  );

  /// With [runs], showing the formula still unless [showsFormula] is
  /// false, as for runs typed in its place, and with [autoFormat] if given.
  TextItem withRuns(
    List<TextRun> runs, {
    bool? showsFormula,
    bool? autoFormat,
  }) => TextItem(
    runs,
    position: position,
    captionOf: captionOf,
    onArrow: onArrow,
    onBracket: onBracket,
    numberOf: numberOf,
    plusAfter: plusAfter,
    plusBefore: plusBefore,
    showsFormula: showsFormula ?? this.showsFormula,
    autoFormat: autoFormat ?? this.autoFormat,
  );

  /// A caption of the structure of [atomId], off any arrow or bracket, or
  /// free for null. A formula stays one while it's a caption.
  TextItem captioning(int? atomId) => TextItem(
    runs,
    position: position,
    captionOf: atomId,
    showsFormula: showsFormula,
    autoFormat: autoFormat,
  );

  /// Written on arrow [arrowId], no caption, or free for null.
  TextItem writtenOn(int? arrowId) => TextItem(
    runs,
    position: position,
    onArrow: arrowId,
    autoFormat: autoFormat,
  );

  /// At a corner of bracket [bracketId], no caption, or free for null.
  TextItem atBracket(int? bracketId) => TextItem(
    runs,
    position: position,
    onBracket: bracketId,
    autoFormat: autoFormat,
  );

  /// The compound number of text [textId], or free for null.
  TextItem numbering(int? textId) => TextItem(
    runs,
    position: position,
    numberOf: textId,
    autoFormat: autoFormat,
  );

  /// A reaction plus between [after] and [before], or beside one of them,
  /// or free for two nulls.
  TextItem joiningPlus(ItemRef? after, ItemRef? before) =>
      TextItem(
        runs,
        position: position,
        plusAfter: after,
        plusBefore: before,
        autoFormat: autoFormat,
      );
}

/// The kinds of arrows in reaction schemes and mechanisms.
enum ArrowKind {
  /// →, from starting materials to products.
  reaction,

  /// ⇌, two half-headed arrows for a reaction that goes both ways.
  equilibrium,

  /// ↔, between resonance structures of one molecule.
  resonance,

  /// ⇒, an open arrow from a target back to what it can be made from.
  retrosynthesis,

  /// ⇀, a fishhook with one barb, for one electron moving in a mechanism.
  fishhook,
}

/// An arrow from [tail] to [head], in molfile coordinates like atoms, so it
/// moves and turns with them: straight, or curved when [tailAngle] or
/// [headAngle] isn't 0, such as an electron-pushing arrow in a mechanism.
final class Arrow {
  const Arrow(
    this.tail,
    this.head, {
    this.kind = ArrowKind.reaction,
    this.tailAngle = 0,
    this.headAngle = 0,
    this.from,
    this.to,
  });

  /// A single arc of a circle whose direction turns by [bend] radians from
  /// tail to head, anticlockwise for more than 0, so it bulges to the right
  /// of the way it points.
  const Arrow.arc(
    this.tail,
    this.head, {
    this.kind = ArrowKind.reaction,
    required double bend,
    this.from,
    this.to,
  }) : tailAngle = -bend / 2,
       headAngle = bend / 2;

  final Point2 tail;
  final Point2 head;
  final ArrowKind kind;

  /// The way the arrow leaves its tail, in radians anticlockwise from the
  /// line from tail to head, and less than half a turn either way. Angles
  /// from that line rather than directions keep the shape when the arrow is
  /// moved, turned, scaled or stretched, and a reflection only flips their
  /// signs. Equal and opposite angles make one arc of a circle.
  final double tailAngle;

  /// The way the arrow arrives at its head, as [tailAngle].
  final double headAngle;

  bool get isStraight => tailAngle == 0 && headAngle == 0;

  /// The item before the arrow, at its tail, such as a starting material,
  /// or null when it joins none there. A structure's atom may be any of
  /// it, as for captions, so atoms drawn onto it later count too.
  final ItemRef? from;

  /// The item after the arrow, at its head, such as a product, or null.
  final ItemRef? to;

  int? get fromAtom => from?.atomId;
  int? get toAtom => to?.atomId;

  /// With what it joins kept.
  Arrow copyWith({
    Point2? tail,
    Point2? head,
    ArrowKind? kind,
    double? tailAngle,
    double? headAngle,
  }) => Arrow(
    tail ?? this.tail,
    head ?? this.head,
    kind: kind ?? this.kind,
    tailAngle: tailAngle ?? this.tailAngle,
    headAngle: headAngle ?? this.headAngle,
    from: from,
    to: to,
  );

  /// Joining [from] and [to], or nothing at an end for null.
  Arrow joining(ItemRef? from, ItemRef? to) => Arrow(
    tail,
    head,
    kind: kind,
    tailAngle: tailAngle,
    headAngle: headAngle,
    from: from,
    to: to,
  );
}

/// The shapes of [Bracket]s.
enum BracketKind {
  /// ( ), such as around a group repeated in a formula.
  round,

  /// [ ], around resonance structures, a complex ion or a transition
  /// state, and a polymer's repeating unit.
  square,

  /// { }, such as around a set of items to say what they have in common.
  curly,
}

/// A pair of brackets around items, drawn around the box of what they
/// enclose, so they follow it as it moves and changes. A structure belongs
/// when any of its atoms is in [atoms], as for groups, unless the bracket
/// encloses only some atoms, such as a polymer's repeating unit.
final class Bracket {
  Bracket({
    this.kind = BracketKind.square,
    Set<int> atoms = const {},
    Set<int> texts = const {},
    Set<int> arrows = const {},
    this.wholeStructures = true,
  }) : atoms = Set.unmodifiable(atoms),
       texts = Set.unmodifiable(texts),
       arrows = Set.unmodifiable(arrows);

  final BracketKind kind;
  final Set<int> atoms;
  final Set<int> texts;
  final Set<int> arrows;

  /// Whether each atom stands for its whole structure, so atoms drawn onto
  /// it later are enclosed too, or only [atoms] themselves are.
  final bool wholeStructures;

  Bracket copyWith({
    BracketKind? kind,
    Set<int>? atoms,
    Set<int>? texts,
    Set<int>? arrows,
  }) => Bracket(
    kind: kind ?? this.kind,
    atoms: atoms ?? this.atoms,
    texts: texts ?? this.texts,
    arrows: arrows ?? this.arrows,
    wholeStructures: wholeStructures,
  );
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
/// between them, and brackets around them. Immutable like [Molecule], and
/// text, arrow and bracket ids are never reused within an edit history
/// either.
final class Document {
  Document({
    Molecule? molecule,
    Map<int, TextItem> texts = const {},
    Map<int, Arrow> arrows = const {},
    List<ItemGroup> groups = const [],
    Map<int, Bracket> brackets = const {},
  }) : this._(
         molecule ?? Molecule(),
         texts,
         arrows,
         groups,
         brackets,
         null,
         null,
         null,
       );

  Document._(
    this.molecule,
    Map<int, TextItem> texts,
    Map<int, Arrow> arrows,
    List<ItemGroup> groups,
    Map<int, Bracket> brackets,
    int? nextTextId,
    int? nextArrowId,
    int? nextBracketId,
  ) : texts = Map.unmodifiable(texts),
      arrows = Map.unmodifiable(arrows),
      groups = List.unmodifiable(groups),
      brackets = Map.unmodifiable(brackets),
      _nextTextId = nextTextId ?? _nextId(texts.keys),
      _nextArrowId = nextArrowId ?? _nextId(arrows.keys),
      _nextBracketId = nextBracketId ?? _nextId(brackets.keys);

  static int _nextId(Iterable<int> ids) =>
      ids.fold(-1, (highest, id) => id > highest ? id : highest) + 1;

  final Molecule molecule;
  final Map<int, TextItem> texts;
  final Map<int, Arrow> arrows;
  final List<ItemGroup> groups;
  final Map<int, Bracket> brackets;
  final int _nextTextId;
  final int _nextArrowId;
  final int _nextBracketId;

  bool get isEmpty =>
      molecule.atoms.isEmpty &&
      texts.isEmpty &&
      arrows.isEmpty &&
      brackets.isEmpty;

  Document _copy({
    Molecule? molecule,
    Map<int, TextItem>? texts,
    Map<int, Arrow>? arrows,
    List<ItemGroup>? groups,
    Map<int, Bracket>? brackets,
    int? nextTextId,
    int? nextArrowId,
    int? nextBracketId,
  }) => Document._(
    molecule ?? this.molecule,
    texts ?? this.texts,
    arrows ?? this.arrows,
    groups ?? this.groups,
    brackets ?? this.brackets,
    nextTextId ?? _nextTextId,
    nextArrowId ?? _nextArrowId,
    nextBracketId ?? _nextBracketId,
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

  (Document, int) addBracket(Bracket bracket) {
    final id = _nextBracketId;
    return (
      _copy(brackets: {...brackets, id: bracket}, nextBracketId: id + 1),
      id,
    );
  }

  Document replaceBracket(int id, Bracket bracket) {
    _require(brackets, id, 'bracket');
    return _copy(brackets: {...brackets, id: bracket});
  }

  Document removeBracket(int id) {
    _require(brackets, id, 'bracket');
    return _copy(brackets: {...brackets}..remove(id));
  }

  static void _require(Map<int, Object> items, int id, String what) {
    if (!items.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'No such $what');
    }
  }
}

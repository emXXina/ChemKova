// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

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

/// [runs] as they'd be typed to be drawn just as they are, with nothing
/// formatted: in braces, which turn formatting off, as {SN2}, and for
/// raised or lowered runs in two pairs after a ^ or _, as ^{{2}}. For texts
/// saved with auto-formatting off, before braces did that.
List<TextRun> typedAsDrawn(List<TextRun> runs) => [
  for (final run in runs)
    if (run.text.isNotEmpty)
      TextRun(
        switch (run.script) {
          TextScript.normal => '{${run.text}}',
          TextScript.superscript => '^{{${run.text}}}',
          TextScript.subscript => '_{{${run.text}}}',
        },
        bold: run.bold,
        italic: run.italic,
        smallCaps: run.smallCaps,
      ),
];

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
    this.levelWith,
    this.coefficientOf,
    this.onArrow,
    this.onBracket,
    this.numberOf,
    this.plusAfter,
    this.plusBefore,
    bool showsFormula = false,
    List<TextRun>? typed,
  }) : runs = List.unmodifiable(runs),
       typed = typed == null ? null : List.unmodifiable(typed),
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

  /// For a caption, another structure's caption it stands level with, as
  /// the user lined them up by hand, or null to leave its line to the
  /// layout. An editor drops it once the two can't share a line.
  final int? levelWith;

  /// What this text is the coefficient of, such as the 2 of 2 H₂O, standing
  /// before it: a structure, by any of its atoms, as for [captionOf], or a
  /// text; or null.
  final ItemRef? coefficientOf;

  /// The arrow this text is written on, such as its reagents, conditions
  /// or yield, or null. A text belongs to one structure, as its caption or
  /// its coefficient, arrow, bracket or text at most.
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

  /// The text as it was typed, which [runs] are the formatted reading of,
  /// such as k2co3 for K₂CO₃ or x^{ab} for a raised ab, so it can be
  /// typed on; its runs are bold, italic or in small capitals, and all on
  /// the line. Null for a text that wasn't typed, or was before texts kept
  /// this, which an editor then works out from [runs].
  final List<TextRun>? typed;

  String get text => runs.map((run) => run.text).join();

  TextItem movedTo(Point2 position) => TextItem(
    runs,
    position: position,
    captionOf: captionOf,
    levelWith: levelWith,
    coefficientOf: coefficientOf,
    onArrow: onArrow,
    onBracket: onBracket,
    numberOf: numberOf,
    plusAfter: plusAfter,
    plusBefore: plusBefore,
    showsFormula: showsFormula,
    typed: typed,
  );

  /// With [runs], showing the formula still unless [showsFormula] is
  /// false, as for runs typed in its place, which were typed as [typed],
  /// or weren't typed for null.
  TextItem withRuns(
    List<TextRun> runs, {
    bool? showsFormula,
    List<TextRun>? typed,
  }) => TextItem(
    runs,
    position: position,
    captionOf: captionOf,
    levelWith: levelWith,
    coefficientOf: coefficientOf,
    onArrow: onArrow,
    onBracket: onBracket,
    numberOf: numberOf,
    plusAfter: plusAfter,
    plusBefore: plusBefore,
    showsFormula: showsFormula ?? this.showsFormula,
    typed: typed,
  );

  /// Level with caption [textId], or with no caption in particular for
  /// null.
  TextItem levelingWith(int? textId) => TextItem(
    runs,
    position: position,
    captionOf: captionOf,
    levelWith: textId,
    showsFormula: showsFormula,
    typed: typed,
  );

  /// A caption of the structure of [atomId], off any arrow or bracket, or
  /// free for null, level with no caption in particular. A formula stays
  /// one while it's a caption.
  TextItem captioning(int? atomId) => TextItem(
    runs,
    position: position,
    captionOf: atomId,
    showsFormula: showsFormula,
    typed: typed,
  );

  /// The coefficient of [item], or free for null.
  TextItem coefficientFor(ItemRef? item) => TextItem(
    runs,
    position: position,
    coefficientOf: item,
    typed: typed,
  );

  /// Written on arrow [arrowId], no caption, or free for null.
  TextItem writtenOn(int? arrowId) => TextItem(
    runs,
    position: position,
    onArrow: arrowId,
    typed: typed,
  );

  /// At a corner of bracket [bracketId], no caption, or free for null.
  TextItem atBracket(int? bracketId) => TextItem(
    runs,
    position: position,
    onBracket: bracketId,
    typed: typed,
  );

  /// The compound number of text [textId], or free for null.
  TextItem numbering(int? textId) => TextItem(
    runs,
    position: position,
    numberOf: textId,
    typed: typed,
  );

  /// A reaction plus between [after] and [before], or beside one of them,
  /// or free for two nulls.
  TextItem joiningPlus(ItemRef? after, ItemRef? before) =>
      TextItem(
        runs,
        position: position,
        plusAfter: after,
        plusBefore: before,
        typed: typed,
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

/// The kinds of [ArrowPart].
enum ArrowPartKind {
  /// An atom, where an arrow's electrons end up as a lone pair or a
  /// charge, or which they leave from a lone pair not drawn.
  atom,

  /// A bond, which an arrow's electrons leave, breaking it or shifting a
  /// π bond, or come to, raising its order.
  bond,

  /// An atom's electron pair or one of its radical's electrons.
  electron,

  /// An atom's charge, standing in for a lone pair not drawn, as on HO⁻.
  charge,

  /// Between two atoms, where a new bond forms.
  newBond,
}

/// A part of a structure that an end of an electron-pushing arrow is
/// anchored to, so it follows that part.
final class ArrowPart {
  const ArrowPart.atom(int this.atomId)
    : kind = ArrowPartKind.atom,
      bondId = null,
      index = null,
      otherAtomId = null;

  const ArrowPart.bond(int this.bondId)
    : kind = ArrowPartKind.bond,
      atomId = null,
      index = null,
      otherAtomId = null;

  /// Mark [index] of atom [atomId]: its electron pairs in their order,
  /// then its radical's electrons, as they're drawn.
  const ArrowPart.electron(int this.atomId, int this.index)
    : kind = ArrowPartKind.electron,
      bondId = null,
      otherAtomId = null;

  const ArrowPart.charge(int this.atomId)
    : kind = ArrowPartKind.charge,
      bondId = null,
      index = null,
      otherAtomId = null;

  /// Between [atomId], usually the atom the arrow's electrons come from,
  /// and [otherAtomId].
  const ArrowPart.newBond(int this.atomId, int this.otherAtomId)
    : kind = ArrowPartKind.newBond,
      bondId = null,
      index = null;

  final ArrowPartKind kind;
  final int? atomId;
  final int? bondId;
  final int? index;
  final int? otherAtomId;

  @override
  bool operator ==(Object other) =>
      other is ArrowPart &&
      other.kind == kind &&
      other.atomId == atomId &&
      other.bondId == bondId &&
      other.index == index &&
      other.otherAtomId == otherAtomId;

  @override
  int get hashCode => Object.hash(kind, atomId, bondId, index, otherAtomId);
}

/// A point added on a curved arrow, which its curve passes through, with
/// a tangent of its own. Everything is relative to the line from the
/// arrow's tail to its head, as fractions of its length and angles from
/// it, so the shape keeps when the arrow is moved, turned, scaled or
/// stretched, and a reflection only flips [across] and [angle].
final class ArrowPoint {
  const ArrowPoint({
    required this.along,
    required this.across,
    required this.angle,
    required this.backReach,
    required this.forwardReach,
  });

  /// How far along the line from tail to head, from 0 at the tail to 1 at
  /// the head.
  final double along;

  /// How far to the left of that line, anticlockwise in molfile
  /// coordinates, or to the right for less than 0.
  final double across;

  /// The way the curve runs through it, in radians anticlockwise from the
  /// line from tail to head.
  final double angle;

  /// How far its tangent reaches back towards the tail and on towards the
  /// head, which pulls the curve along it on that side. The tangent has
  /// one direction, so the curve stays smooth through it.
  final double backReach;
  final double forwardReach;

  ArrowPoint copyWith({
    double? along,
    double? across,
    double? angle,
    double? backReach,
    double? forwardReach,
  }) => ArrowPoint(
    along: along ?? this.along,
    across: across ?? this.across,
    angle: angle ?? this.angle,
    backReach: backReach ?? this.backReach,
    forwardReach: forwardReach ?? this.forwardReach,
  );

  /// Mirrored across the line from tail to head.
  ArrowPoint get reflected => copyWith(across: -across, angle: -angle);

  @override
  bool operator ==(Object other) =>
      other is ArrowPoint &&
      other.along == along &&
      other.across == across &&
      other.angle == angle &&
      other.backReach == backReach &&
      other.forwardReach == forwardReach;

  @override
  int get hashCode =>
      Object.hash(along, across, angle, backReach, forwardReach);
}

/// A branch of a reaction arrow, as a substrate comes into a catalytic
/// cycle or a product leaves it: cubic Bézier pieces between a junction
/// on the arrow's curve, where it runs along the curve, and a free end,
/// one, and one more for each point added on it.
/// Its free end and the way the branch runs there are kept relative to
/// the curve at the junction, and its [points] relative to the line
/// between its ends, so the branch keeps its shape when the arrow is
/// moved, turned or stretched, or the junction slides round an arc, and a
/// reflection only flips [across], [angle] and the points' sides.
final class ArrowBranch {
  const ArrowBranch({
    this.junction = 0.5,
    required this.along,
    required this.across,
    required this.angle,
    this.reach,
    this.junctionReach,
    this.points = const [],
    this.joins,
  });

  /// How far along the arrow's curve the junction is, from 0 at the tail
  /// to 1 at the head, measured along the curve.
  final double junction;

  /// Where the free end is from the junction, in molfile coordinates:
  /// [along] the way the curve runs there, and [across] it to the left,
  /// anticlockwise, or to the right for less than 0.
  final double along;
  final double across;

  /// The way the branch runs at its free end, out of it for a branch
  /// coming in and into it for one going out, in radians anticlockwise
  /// from the way the curve runs at the junction.
  final double angle;

  /// How far its tangent at the free end reaches, as a fraction of the
  /// line from the junction to the free end, or null for as far as makes
  /// it an arc ([defaultArrowReach]).
  final double? reach;

  /// How far its tangent at the junction reaches, as [reach] does, or null
  /// for as far as makes it an arc.
  final double? junctionReach;

  /// Points added on it, as on an arrow ([Arrow.points]), in the way the
  /// reaction runs along it, relative to the line from its first end to
  /// its last: from the junction to the free end for the branch going out,
  /// and from the free end to the junction for the one coming in.
  final List<ArrowPoint> points;

  /// The item at its free end, the product leaving or the substrate coming
  /// in, or null. A structure by any of its atoms, as for an arrow's ends.
  /// It stands where the branch puts it, as reagents stand on their arrow.
  final ItemRef? joins;

  ArrowBranch copyWith({
    double? junction,
    double? along,
    double? across,
    double? angle,
    double? Function()? reach,
    double? Function()? junctionReach,
    List<ArrowPoint>? points,
  }) => ArrowBranch(
    junction: junction ?? this.junction,
    along: along ?? this.along,
    across: across ?? this.across,
    angle: angle ?? this.angle,
    reach: reach == null ? this.reach : reach(),
    junctionReach: junctionReach == null
        ? this.junctionReach
        : junctionReach(),
    points: points ?? this.points,
    joins: joins,
  );

  /// Joining [joins] at its free end, or nothing for null.
  ArrowBranch joining(ItemRef? joins) => ArrowBranch(
    junction: junction,
    along: along,
    across: across,
    angle: angle,
    reach: reach,
    junctionReach: junctionReach,
    points: points,
    joins: joins,
  );

  /// Mirrored across the arrow's curve.
  ArrowBranch get reflected => copyWith(
    across: -across,
    angle: -angle,
    points: [for (final point in points) point.reflected],
  );

  @override
  bool operator ==(Object other) =>
      other is ArrowBranch &&
      other.junction == junction &&
      other.along == along &&
      other.across == across &&
      other.angle == angle &&
      other.reach == reach &&
      other.junctionReach == junctionReach &&
      _samePoints(other.points, points) &&
      other.joins == joins;

  static bool _samePoints(List<ArrowPoint> a, List<ArrowPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    junction,
    along,
    across,
    angle,
    reach,
    junctionReach,
    Object.hashAll(points),
    joins,
  );
}

/// An arrow from [tail] to [head], in molfile coordinates like atoms, so it
/// moves and turns with them: straight, or a curve of cubic Bézier pieces,
/// such as an electron-pushing arrow in a mechanism, tangent at each end to
/// [tailAngle] and [headAngle] for [tailReach] and [headReach], and
/// through [points].
final class Arrow {
  const Arrow(
    this.tail,
    this.head, {
    this.kind = ArrowKind.reaction,
    this.tailAngle = 0,
    this.headAngle = 0,
    this.tailReach,
    this.headReach,
    this.points = const [],
    this.fromItems = const [],
    this.toItems = const [],
    this.tailPart,
    this.headPart,
    this.tailTurn = 0,
    this.headTurn = 0,
    this.tailStretch = 1,
    this.headStretch = 1,
    this.otherSide = false,
    this.otherBarb = false,
    this.reagents = const {},
    this.branchOut,
    this.branchIn,
  });

  /// As close as one Bézier piece comes to an arc of a circle whose
  /// direction turns by [bend] radians from tail to head, anticlockwise for
  /// more than 0, so it bulges to the right of the way it points.
  const Arrow.arc(
    this.tail,
    this.head, {
    this.kind = ArrowKind.reaction,
    required double bend,
    this.fromItems = const [],
    this.toItems = const [],
  }) : tailAngle = -bend / 2,
       headAngle = bend / 2,
       tailReach = null,
       headReach = null,
       points = const [],
       tailPart = null,
       headPart = null,
       tailTurn = 0,
       headTurn = 0,
       tailStretch = 1,
       headStretch = 1,
       otherSide = false,
       otherBarb = false,
       reagents = const {},
       branchOut = null,
       branchIn = null;

  final Point2 tail;
  final Point2 head;
  final ArrowKind kind;

  /// The way the arrow leaves its tail, in radians anticlockwise from the
  /// line from tail to head, and less than half a turn either way. Angles
  /// from that line rather than directions keep the shape when the arrow is
  /// moved, turned, scaled or stretched, and a reflection only flips their
  /// signs. Equal and opposite angles make a curve as close to one arc of a
  /// circle as a Bézier piece comes.
  final double tailAngle;

  /// The way the arrow arrives at its head, as [tailAngle].
  final double headAngle;

  /// How far its tangent at the tail reaches along [tailAngle], as a
  /// fraction of the line from tail to head, which pulls the curve along
  /// it, or null for as far as makes the curve an arc
  /// ([defaultArrowReach]).
  final double? tailReach;

  /// The same at its head.
  final double? headReach;

  /// Points added on the curve, from tail to head.
  final List<ArrowPoint> points;

  bool get isStraight => tailAngle == 0 && headAngle == 0 && points.isEmpty;

  /// The items before the arrow, at its tail, such as a starting material,
  /// or several that react together, such as an ion pair drawn apart,
  /// which the arrow then leaves as one. Empty when it joins none there.
  /// A structure's atom may be any of it, as for captions, so atoms drawn
  /// onto it later count too.
  final List<ItemRef> fromItems;

  /// The items after the arrow, at its head, such as a product, as
  /// [fromItems].
  final List<ItemRef> toItems;

  /// The first item at its tail, or null when it joins none there.
  ItemRef? get from => fromItems.isEmpty ? null : fromItems.first;

  /// The first item at its head, or null.
  ItemRef? get to => toItems.isEmpty ? null : toItems.first;

  /// The part of a structure its tail is anchored to, such as a lone pair
  /// pushing electrons, or null. An end joins a whole item ([from]) or is
  /// anchored to a part, not both.
  final ArrowPart? tailPart;

  /// The part of a structure its head is anchored to, such as the atom the
  /// electrons go to, or null.
  final ArrowPart? headPart;

  /// While it's anchored, how far the way it leaves its tail is turned from
  /// where the layout points it, in radians anticlockwise, so a curve
  /// shaped by hand keeps following its parts.
  final double tailTurn;

  /// The same for the way it arrives at its head.
  final double headTurn;

  /// While it's anchored, how much longer than the layout makes it its
  /// tangent at the tail reaches.
  final double tailStretch;

  /// The same for its tangent at the head.
  final double headStretch;

  /// While it's anchored, whether it curves round the other side from the
  /// one the layout picks, such as to the right of a C=O instead of the
  /// left.
  final bool otherSide;

  /// Whether a fishhook's barb is on the other side from where it's drawn
  /// by default, outside its curve or on the left of a straight one.
  final bool otherBarb;

  bool get isAnchored => tailPart != null || headPart != null;

  /// The structures written on this arrow as reagents, such as H₂O added
  /// or removed along it, each by one of its atoms, as captions hold
  /// theirs, so atoms drawn onto it later count too. They stand beside
  /// the arrow with its texts, and a + or − text before one is its sign.
  final Set<int> reagents;

  /// Its branch leaving the curve for a product, with a head at its free
  /// end, or null. Only reaction arrows have branches.
  final ArrowBranch? branchOut;

  /// Its branch joining the curve from a substrate, or null.
  final ArrowBranch? branchIn;

  bool get isBranched => branchOut != null || branchIn != null;

  int? get fromAtom => from?.atomId;
  int? get toAtom => to?.atomId;

  /// With what it joins, its reagents and what it's anchored to kept.
  /// [tailReach] and [headReach] change only when given, as null means the
  /// default.
  Arrow copyWith({
    Point2? tail,
    Point2? head,
    ArrowKind? kind,
    double? tailAngle,
    double? headAngle,
    double? Function()? tailReach,
    double? Function()? headReach,
    List<ArrowPoint>? points,
    double? tailTurn,
    double? headTurn,
    double? tailStretch,
    double? headStretch,
    bool? otherSide,
    bool? otherBarb,
    ArrowBranch? Function()? branchOut,
    ArrowBranch? Function()? branchIn,
  }) => Arrow(
    tail ?? this.tail,
    head ?? this.head,
    kind: kind ?? this.kind,
    tailAngle: tailAngle ?? this.tailAngle,
    headAngle: headAngle ?? this.headAngle,
    tailReach: tailReach == null ? this.tailReach : tailReach(),
    headReach: headReach == null ? this.headReach : headReach(),
    points: points ?? this.points,
    fromItems: fromItems,
    toItems: toItems,
    tailPart: tailPart,
    headPart: headPart,
    tailTurn: tailTurn ?? this.tailTurn,
    headTurn: headTurn ?? this.headTurn,
    tailStretch: tailStretch ?? this.tailStretch,
    headStretch: headStretch ?? this.headStretch,
    otherSide: otherSide ?? this.otherSide,
    otherBarb: otherBarb ?? this.otherBarb,
    reagents: reagents,
    branchOut: branchOut == null ? this.branchOut : branchOut(),
    branchIn: branchIn == null ? this.branchIn : branchIn(),
  );

  /// Mirrored across the line from tail to head, as a reflection of the
  /// whole drawing leaves it. A curve's barb stays outside it, while a
  /// straight one's goes to the other side.
  Arrow get reflectedShape => copyWith(
    otherBarb: isStraight && !isAnchored ? !otherBarb : otherBarb,
    tailAngle: -tailAngle,
    headAngle: -headAngle,
    points: [for (final point in points) point.reflected],
    tailTurn: -tailTurn,
    headTurn: -headTurn,
    branchOut: () => branchOut?.reflected,
    branchIn: () => branchIn?.reflected,
  );

  /// Joining [from] and [to] alone, or nothing at an end for null, its
  /// parts and reagents kept.
  Arrow joining(ItemRef? from, ItemRef? to) => joiningItems(
    from == null ? const [] : [from],
    to == null ? const [] : [to],
  );

  /// Joining [fromItems] at its tail and [toItems] at its head, or nothing
  /// at an end for an empty list, its parts and reagents kept.
  Arrow joiningItems(List<ItemRef> fromItems, List<ItemRef> toItems) => Arrow(
    tail,
    head,
    kind: kind,
    tailAngle: tailAngle,
    headAngle: headAngle,
    tailReach: tailReach,
    headReach: headReach,
    points: points,
    fromItems: fromItems,
    toItems: toItems,
    tailPart: tailPart,
    headPart: headPart,
    tailTurn: tailTurn,
    headTurn: headTurn,
    tailStretch: tailStretch,
    headStretch: headStretch,
    otherSide: otherSide,
    otherBarb: otherBarb,
    reagents: reagents,
    branchOut: branchOut,
    branchIn: branchIn,
  );

  /// Anchored to [tailPart] and [headPart], or to nothing at an end for
  /// null, keeping what it joins. Once it's anchored to nothing, the turns
  /// and stretches the layout's shape was adjusted by go, as does
  /// [otherSide], and its shape is its own.
  Arrow anchoring(ArrowPart? tailPart, ArrowPart? headPart) {
    final anchored = tailPart != null || headPart != null;
    return Arrow(
      tail,
      head,
      kind: kind,
      tailAngle: tailAngle,
      headAngle: headAngle,
      tailReach: tailReach,
      headReach: headReach,
      points: points,
      fromItems: fromItems,
      toItems: toItems,
      tailPart: tailPart,
      headPart: headPart,
      tailTurn: anchored ? tailTurn : 0,
      headTurn: anchored ? headTurn : 0,
      tailStretch: anchored ? tailStretch : 1,
      headStretch: anchored ? headStretch : 1,
      otherSide: anchored && otherSide,
      otherBarb: otherBarb,
      reagents: reagents,
      branchOut: branchOut,
      branchIn: branchIn,
    );
  }

  /// With [reagents] written on it instead, what it joins and is anchored
  /// to kept.
  Arrow withReagents(Set<int> reagents) => Arrow(
    tail,
    head,
    kind: kind,
    tailAngle: tailAngle,
    headAngle: headAngle,
    tailReach: tailReach,
    headReach: headReach,
    points: points,
    fromItems: fromItems,
    toItems: toItems,
    tailPart: tailPart,
    headPart: headPart,
    tailTurn: tailTurn,
    headTurn: headTurn,
    tailStretch: tailStretch,
    headStretch: headStretch,
    otherSide: otherSide,
    otherBarb: otherBarb,
    reagents: reagents,
    branchOut: branchOut,
    branchIn: branchIn,
  );
}

/// How far a tangent at an arrow's end reaches, as a fraction of the line
/// between its ends, for a curve leaving or arriving [angle] radians off
/// that line, by default: as far as makes one Bézier piece closest to an
/// arc of a circle when the angles at its ends mirror each other, a third
/// of the line for a straight one, and at most 4 lines for an angle near a
/// half turn.
double defaultArrowReach(double angle) {
  final half = math.cos(angle / 2);
  return math.min(4, 1 / (3 * half * half));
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

/// The margins of a [Frame], in points, which set its text area off from
/// its page edge.
final class FrameMargins {
  const FrameMargins({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  const FrameMargins.all(double margin)
    : this(left: margin, top: margin, right: margin, bottom: margin);

  static const none = FrameMargins.all(0);

  final double left;
  final double top;
  final double right;
  final double bottom;

  bool get isNone => left == 0 && top == 0 && right == 0 && bottom == 0;

  @override
  bool operator ==(Object other) =>
      other is FrameMargins &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);
}

/// The unit a frame's sizes are shown and typed in. They're kept in
/// points whatever the unit.
enum FrameUnit {
  mm(pointsPer: 72 / 25.4, symbol: 'mm', decimals: 1),
  cm(pointsPer: 72 / 2.54, symbol: 'cm', decimals: 2),
  inch(pointsPer: 72, symbol: 'in', decimals: 2),
  pt(pointsPer: 1, symbol: 'pt', decimals: 1);

  const FrameUnit({
    required this.pointsPer,
    required this.symbol,
    required this.decimals,
  });

  final double pointsPer;
  final String symbol;

  /// How many decimals a length is shown with, at most.
  final int decimals;

  double toPoints(double value) => value * pointsPer;

  double fromPoints(double points) => points / pointsPer;

  /// [points] in this unit, with up to [decimals] decimals and no trailing
  /// zeros, such as 210 or 25.4.
  String format(double points) {
    final text = fromPoints(points).toStringAsFixed(decimals);
    if (!text.contains('.')) return text;
    final trimmed = text.replaceFirst(RegExp(r'\.?0+$'), '');
    return trimmed == '-0' ? '0' : trimmed;
  }
}

/// A page on the canvas, to lay a drawing out against and to cut exports
/// at: the page edge, or the text area its [margins] leave inside it,
/// as a word processor's margins do. [topLeft] is in molfile coordinates
/// like texts, so the frame moves and turns with the drawing; [width],
/// [height] and the margins are in points, as page sizes are given in them,
/// and shown in [unit].
final class Frame {
  Frame({
    required this.topLeft,
    required this.width,
    required this.height,
    this.margins = FrameMargins.none,
    this.cutAtTextArea = false,
    this.name,
    this.unit = FrameUnit.mm,
  }) {
    if (!(width > 0 && height > 0)) {
      throw ArgumentError('A frame needs a width and a height');
    }
    if (!(margins.left >= 0 &&
        margins.top >= 0 &&
        margins.right >= 0 &&
        margins.bottom >= 0 &&
        textWidth > 0 &&
        textHeight > 0)) {
      throw ArgumentError('A frame\'s margins must leave room inside');
    }
  }

  final Point2 topLeft;
  final double width;
  final double height;
  final FrameMargins margins;

  /// Whether exports cut at the text area rather than the page edge.
  final bool cutAtTextArea;

  /// What it's called, such as "A4 in Word", shown at its corner.
  final String? name;

  final FrameUnit unit;

  double get textWidth => width - margins.left - margins.right;

  double get textHeight => height - margins.top - margins.bottom;

  Frame copyWith({
    Point2? topLeft,
    double? width,
    double? height,
    FrameMargins? margins,
    bool? cutAtTextArea,
    String? name,
    bool clearName = false,
    FrameUnit? unit,
  }) => Frame(
    topLeft: topLeft ?? this.topLeft,
    width: width ?? this.width,
    height: height ?? this.height,
    margins: margins ?? this.margins,
    cutAtTextArea: cutAtTextArea ?? this.cutAtTextArea,
    name: clearName ? null : name ?? this.name,
    unit: unit ?? this.unit,
  );

  @override
  bool operator ==(Object other) =>
      other is Frame &&
      other.topLeft == topLeft &&
      other.width == width &&
      other.height == height &&
      other.margins == margins &&
      other.cutAtTextArea == cutAtTextArea &&
      other.name == name &&
      other.unit == unit;

  @override
  int get hashCode =>
      Object.hash(topLeft, width, height, margins, cutAtTextArea, name, unit);
}

/// Everything drawn: the structures, the text around them and the arrows
/// between them, brackets around them and frames to lay them out in.
/// Immutable like [Molecule], and text, arrow, bracket and frame ids are
/// never reused within an edit history either.
final class Document {
  Document({
    Molecule? molecule,
    Map<int, TextItem> texts = const {},
    Map<int, Arrow> arrows = const {},
    List<ItemGroup> groups = const [],
    Map<int, Bracket> brackets = const {},
    Map<int, Frame> frames = const {},
  }) : this._(
         molecule ?? Molecule(),
         Map.unmodifiable(texts),
         Map.unmodifiable(arrows),
         List.unmodifiable(groups),
         Map.unmodifiable(brackets),
         Map.unmodifiable(frames),
         _nextId(texts.keys),
         _nextId(arrows.keys),
         _nextId(brackets.keys),
         _nextId(frames.keys),
       );

  /// Takes its maps and list as they are, so they must be ones that can't
  /// be changed.
  Document._(
    this.molecule,
    this.texts,
    this.arrows,
    this.groups,
    this.brackets,
    this.frames,
    this._nextTextId,
    this._nextArrowId,
    this._nextBracketId,
    this._nextFrameId,
  );

  static int _nextId(Iterable<int> ids) =>
      ids.fold(-1, (highest, id) => id > highest ? id : highest) + 1;

  final Molecule molecule;
  final Map<int, TextItem> texts;
  final Map<int, Arrow> arrows;
  final List<ItemGroup> groups;
  final Map<int, Bracket> brackets;
  final Map<int, Frame> frames;
  final int _nextTextId;
  final int _nextArrowId;
  final int _nextBracketId;
  final int _nextFrameId;

  bool get isEmpty =>
      molecule.atoms.isEmpty &&
      texts.isEmpty &&
      arrows.isEmpty &&
      brackets.isEmpty &&
      frames.isEmpty;

  Document _copy({
    Molecule? molecule,
    Map<int, TextItem>? texts,
    Map<int, Arrow>? arrows,
    List<ItemGroup>? groups,
    Map<int, Bracket>? brackets,
    Map<int, Frame>? frames,
    int? nextTextId,
    int? nextArrowId,
    int? nextBracketId,
    int? nextFrameId,
  }) => Document._(
    molecule ?? this.molecule,
    // What stays is taken over as it is, the same map, rather than copied
    // with every edit of something else.
    texts == null ? this.texts : Map.unmodifiable(texts),
    arrows == null ? this.arrows : Map.unmodifiable(arrows),
    groups == null ? this.groups : List.unmodifiable(groups),
    brackets == null ? this.brackets : Map.unmodifiable(brackets),
    frames == null ? this.frames : Map.unmodifiable(frames),
    nextTextId ?? _nextTextId,
    nextArrowId ?? _nextArrowId,
    nextBracketId ?? _nextBracketId,
    nextFrameId ?? _nextFrameId,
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

  (Document, int) addFrame(Frame frame) {
    final id = _nextFrameId;
    return (_copy(frames: {...frames, id: frame}, nextFrameId: id + 1), id);
  }

  Document replaceFrame(int id, Frame frame) {
    _require(frames, id, 'frame');
    if (frames[id] == frame) return this;
    return _copy(frames: {...frames, id: frame});
  }

  Document removeFrame(int id) {
    _require(frames, id, 'frame');
    return _copy(frames: {...frames}..remove(id));
  }

  static void _require(Map<int, Object> items, int id, String what) {
    if (!items.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'No such $what');
    }
  }
}

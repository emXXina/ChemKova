// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'attached_texts.dart';
import 'brackets.dart';
import 'coefficients.dart';
import 'coordinates.dart';
import 'geometry.dart';
import 'label_metrics.dart';
import 'reaction_plus.dart';
import 'reagents.dart';
import 'renderer.dart';

/// How far from a reaction plus or an arrow's end a structure or text
/// still joins it, the same for both, as they're both what joins the items
/// of a reaction.
const joinReach = 3 * AcsStyle.bondLength;

/// How far from a plus or a new arrow the two items it stands between may
/// be, twice [joinReach], as standing between them says what's meant even
/// across a wider space.
const betweenReach = 2 * joinReach;

/// How near a step of 45° a plus or an arrow beside a single item must
/// be to snap to it, so one placed a little off level stands level, while
/// any other angle stays as put.
const sideSnap = 10 * math.pi / 180;

/// How far beside the line of a step of 45° a plus or an arrow placed
/// or dropped beside a single item may be and still snap to it, as close
/// to an atom a small slip is a large angle.
const sideSnapOffset = AcsStyle.bondLength / 3;

/// [v]'s direction, a unit vector, the side a plus or an arrow beside a
/// single item stands on: across, down or at 45° within [sideSnap] of
/// one, or as it is. With [placed], for where one is put rather than laid
/// out, also within [sideSnapOffset] of that step's line, which layout
/// can't use, as it stands one nearer its item and would then snap it.
Point2 sideDirection(Point2 v, {bool placed = false}) {
  const step = math.pi / 4;
  final snapped = (v.angle / step).round() * step;
  final off = (v.angle - snapped).abs();
  return off <= sideSnap ||
          (placed && v.length * math.sin(off) <= sideSnapOffset)
      ? unitAt(snapped)
      : v.unit;
}

/// How an arrow placed at [at] beside a single item drawn in [box] lines
/// up with it when [at] is level with the box, left or right of it, or
/// straight above or below it: across or down whatever part of the item is
/// nearest, as reactions are drawn in rows and columns, and the nearest
/// part, such as a group at a corner of a structure, would slant it. With
/// whether the item comes first. Null off its corners or inside it.
({Point2 direction, bool before})? squareBeside(Box box, Point2 at) {
  final (a, c) = (box.topLeft, box.bottomRight);
  final level = at.y >= a.y && at.y <= c.y;
  final column = at.x >= a.x && at.x <= c.x;
  if (level == column) return null;
  return level
      ? (direction: const Point2(1, 0), before: at.x > c.x)
      : (direction: const Point2(0, 1), before: at.y > c.y);
}

/// Whether text [id] can be joined by a reaction plus or an arrow: free
/// text, not a caption, a coefficient, a text on an arrow or a number,
/// which belong to something else, nor a plus or minus.
bool canJoin(int id, TextItem text) =>
    !isSignText(text) &&
    text.captionOf == null &&
    text.coefficientOf == null &&
    text.onArrow == null &&
    text.onBracket == null &&
    text.numberOf == null;

/// Whether text [id] can be joined by an arrow's end: what [canJoin]
/// takes, and a reaction plus too, as an arrow leaving the + between two
/// starting materials says they react together. A reagent's sign belongs
/// to its reagent.
bool canJoinByArrow(Document document, int id, TextItem text) =>
    canJoin(id, text) ||
    (isReactionPlus(text) && !isReagentSign(document, text));

/// An item a plus may stand beside or an arrow join, with its box on the
/// page, its letters' box and its middle. The box is everything drawn:
/// labels, charges, stacked hydrogens, and the brackets around a structure
/// with their corner texts ([structureBounds]). The letters' box is the
/// letters alone, without charges or subscripts' drop, and a text's first
/// line's, as an atom label's, and the middle is its middle, so Na, Na⁺,
/// CH₄ and e⁻ with solv. below it stand level. Several items an arrow's
/// end joins as one ([joinedItems]) have the boxes around all of theirs.
typedef JoinedItem = ({ItemRef ref, Box box, Box letters, Point2 middle});

JoinedItem structureItem(
  Document document,
  int atomId,
  LabelMetrics metrics,
) {
  final molecule = document.molecule;
  final atoms = structureOf(molecule, atomId);
  final letters = structureBox(
    molecule,
    atoms,
    metrics,
    withCharges: false,
    withSubscripts: false,
  );
  return (
    ref: ItemRef.atom(atoms.reduce(math.min)),
    box: structureBounds(document, atoms, metrics),
    letters: letters,
    middle: (letters.topLeft + letters.bottomRight) * 0.5,
  );
}

/// The box of [text]'s first line of letters on the page: as wide as the
/// text, one font size high and centred on its anchor, without
/// subscripts' drop or the room above for a charge, so its middle is the
/// line rows and Align's Middle run through, and lower lines hang below
/// it.
(Point2, Point2) textRowBox(int id, TextItem text, LabelMetrics metrics) {
  final (topLeft, bottomRight) = metrics.textBox(id, text);
  final anchor = modelToPage(text.position);
  const half = AcsStyle.fontSize / 2;
  return (
    Point2(topLeft.x, anchor.y - half),
    Point2(bottomRight.x, anchor.y + half),
  );
}

/// Text [id] as an item, its box taking in its coefficients, as the 2 of
/// 2 NADH.
JoinedItem textItem(
  Document document,
  int id,
  TextItem text,
  LabelMetrics metrics,
) {
  final (rowTopLeft, rowBottomRight) = textRowBox(id, text, metrics);
  return (
    ref: ItemRef.text(id),
    box: textBoundsWithCoefficients(document, id, text, metrics),
    letters: (topLeft: rowTopLeft, bottomRight: rowBottomRight),
    middle: (rowTopLeft + rowBottomRight) * 0.5,
  );
}

/// The items [refs] stand for in [document] as one, as an arrow's end
/// joins them, such as an ion pair drawn apart: those still there
/// ([joinedItem]), each once, with the first's ref, the box around all of
/// theirs and the middle of the box around their letters, so the arrow
/// runs through the middle of them all. Null when none is left.
JoinedItem? joinedItems(
  Document document,
  List<ItemRef> refs,
  LabelMetrics metrics,
) {
  final items = <JoinedItem>[];
  for (final ref in refs) {
    final item = joinedItem(document, ref, metrics);
    if (item == null || items.any((other) => other.ref == item.ref)) continue;
    items.add(item);
  }
  if (items.isEmpty) return null;
  if (items.length == 1) return items.first;
  final box = items.map((item) => item.box).reduce(_around);
  final letters = items.map((item) => item.letters).reduce(_around);
  return (
    ref: items.first.ref,
    box: box,
    letters: letters,
    middle: (letters.topLeft + letters.bottomRight) * 0.5,
  );
}

Box _around(Box a, Box b) => (
  topLeft: Point2(
    math.min(a.topLeft.x, b.topLeft.x),
    math.min(a.topLeft.y, b.topLeft.y),
  ),
  bottomRight: Point2(
    math.max(a.bottomRight.x, b.bottomRight.x),
    math.max(a.bottomRight.y, b.bottomRight.y),
  ),
);

/// The item [ref] stands for in [document], or null when it's gone, is a
/// structure written on an arrow as a reagent, which belongs to the arrow,
/// or is a text that can't be joined. A reaction plus is one, as only
/// arrows join pluses ([canJoinByArrow]).
JoinedItem? joinedItem(Document document, ItemRef? ref, LabelMetrics metrics) {
  if (ref == null) return null;
  if (ref.atomId case final atomId?) {
    return document.molecule.atoms.containsKey(atomId) &&
            !isReagent(document, atomId)
        ? structureItem(document, atomId, metrics)
        : null;
  }
  final id = ref.textId!;
  return switch (document.texts[id]) {
    final text? when canJoinByArrow(document, id, text) => textItem(
      document,
      id,
      text,
      metrics,
    ),
    _ => null,
  };
}

/// Whether text [id] is an item: one [canJoin] takes, or with [withPluses],
/// for an arrow's ends, one [canJoinByArrow] takes.
bool _isItem(Document document, int id, TextItem text, bool withPluses) =>
    withPluses ? canJoinByArrow(document, id, text) : canJoin(id, text);

/// Every structure and every text that can be joined in [document], but
/// for structures of [skippedAtoms], structures written on arrows as
/// reagents and texts [skippedTexts]. Reaction pluses only [withPluses],
/// for an arrow's ends.
List<JoinedItem> joinableItems(
  Document document,
  LabelMetrics metrics, {
  Set<int> skippedAtoms = const {},
  Set<int> skippedTexts = const {},
  bool withPluses = false,
}) {
  final molecule = document.molecule;
  final items = <JoinedItem>[];
  final seen = <int>{...skippedAtoms, ...reagentAtoms(document)};
  for (final atomId in molecule.atoms.keys) {
    if (seen.contains(atomId)) continue;
    final atoms = structureOf(document.molecule, atomId);
    seen.addAll(atoms);
    if (atoms.any(skippedAtoms.contains)) continue;
    items.add(structureItem(document, atomId, metrics));
  }
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (!skippedTexts.contains(id) &&
        _isItem(document, id, text, withPluses)) {
      items.add(textItem(document, id, text, metrics));
    }
  }
  return items;
}

/// The items among [movingAtoms], structures moved whole, and texts that
/// can be joined among [movingTexts]. Structures of [skippedAtoms] and
/// structures written on arrows are left out, and reaction pluses but
/// [withPluses], for an arrow's ends.
List<JoinedItem> movingItems(
  Document document,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  LabelMetrics metrics, {
  Set<int> skippedAtoms = const {},
  bool withPluses = false,
}) {
  final items = <JoinedItem>[];
  final seen = <int>{...skippedAtoms, ...reagentAtoms(document)};
  for (final atomId in movingAtoms) {
    if (seen.contains(atomId)) continue;
    final atoms = structureOf(document.molecule, atomId);
    seen.addAll(atoms);
    if (atoms.any(skippedAtoms.contains)) continue;
    if (atoms.every(movingAtoms.contains)) {
      items.add(structureItem(document, atomId, metrics));
    }
  }
  for (final id in movingTexts) {
    if (document.texts[id] case final text?
        when _isItem(document, id, text, withPluses)) {
      items.add(textItem(document, id, text, metrics));
    }
  }
  return items;
}

/// Whether [ref] moves along with [movingAtoms] and [movingTexts]: true for
/// a structure moved whole or a text among them, false for one not moved
/// at all, and null for a structure moved in part, which changes shape.
bool? movesWith(
  Document document,
  ItemRef ref,
  Set<int> movingAtoms,
  Set<int> movingTexts,
) {
  if (ref.textId case final textId?) return movingTexts.contains(textId);
  final atoms = structureOf(document.molecule, ref.atomId!);
  if (atoms.every(movingAtoms.contains)) return true;
  return atoms.any(movingAtoms.contains) ? null : false;
}

/// [movesWith] for the items an arrow's end joins as one: true when they
/// all move, false when none does, and null for anything between, which
/// changes their shape as one. Null too for no items.
bool? itemsMoveWith(
  Document document,
  List<ItemRef> refs,
  Set<int> movingAtoms,
  Set<int> movingTexts,
) {
  final moves = {
    for (final ref in refs) movesWith(document, ref, movingAtoms, movingTexts),
  };
  return moves.length == 1 ? moves.first : null;
}

/// Whether [a] and [b] are the same item: the same text, or atoms of the
/// same structure.
bool sameItem(Document document, ItemRef? a, ItemRef? b) {
  if (a == null || b == null) return false;
  if (a.atomId == null || b.atomId == null) return a == b;
  return document.molecule.atoms.containsKey(a.atomId) &&
      structureOf(document.molecule, a.atomId!).contains(b.atomId);
}

/// Whether [refs] hold the item [ref].
bool holdsItem(Document document, List<ItemRef> refs, ItemRef? ref) =>
    refs.any((other) => sameItem(document, other, ref));

/// Whether [a] and [b] hold the same items, each by any of its atoms, in
/// any order.
bool sameItems(Document document, List<ItemRef> a, List<ItemRef> b) =>
    a.every((ref) => holdsItem(document, b, ref)) &&
    b.every((ref) => holdsItem(document, a, ref));

/// The items [refs] in [document] after a change from [before], as
/// [liveItem] finds each, those gone left out, each once.
List<ItemRef> liveItems(
  Document before,
  Document document,
  List<ItemRef> refs,
) {
  final live = <ItemRef>[];
  for (final ref in refs) {
    final item = liveItem(before, document, ref);
    if (item != null && !holdsItem(document, live, item)) live.add(item);
  }
  return live;
}

/// [ref] in [document] after a change from [before]: a structure whose
/// atom is gone by another atom of it in [before], and null once none of
/// it is left, the structure is written on an arrow as a reagent, or a
/// text is gone or can no longer be joined, by anything for a reaction
/// plus, which only arrows join.
ItemRef? liveItem(Document before, Document document, ItemRef? ref) {
  if (ref == null) return null;
  if (ref.textId case final textId?) {
    return switch (document.texts[textId]) {
      final text? when canJoinByArrow(document, textId, text) => ref,
      _ => null,
    };
  }
  final molecule = document.molecule;
  final atomId = ref.atomId!;
  int? atom;
  if (molecule.atoms.containsKey(atomId)) {
    atom = atomId;
  } else if (before.molecule.atoms.containsKey(atomId)) {
    final left = structureOf(
      before.molecule,
      atomId,
    ).where(molecule.atoms.containsKey);
    if (left.isNotEmpty) atom = left.reduce(math.min);
  }
  if (atom == null || isReagent(document, atom)) return null;
  return ItemRef.atom(atom);
}

/// How far from [from], inside [box], a ray in direction [d], a unit
/// vector, leaves it.
double exitDistance(Box box, Point2 from, Point2 d) {
  var distance = double.infinity;
  if (d.x.abs() > 1e-9) {
    final edge = d.x > 0 ? box.bottomRight.x : box.topLeft.x;
    distance = math.min(distance, (edge - from.x) / d.x);
  }
  if (d.y.abs() > 1e-9) {
    final edge = d.y > 0 ? box.bottomRight.y : box.topLeft.y;
    distance = math.min(distance, (edge - from.y) / d.y);
  }
  return math.max(0, distance);
}

/// An item near a point: how near its drawn parts come to it, where, and
/// the atom there, which a plus or an arrow beside it stands by, or the
/// text itself.
typedef Nearby = ({
  JoinedItem item,
  Point2 point,
  double distance,
  ItemRef anchor,
});

/// The point of the segment from [a] to [b] nearest [at].
Point2 _nearestOnSegment(Point2 at, Point2 a, Point2 b) {
  final ab = b - a;
  final length = ab.dot(ab);
  if (length < 1e-12) return a;
  final t = math.max(0.0, math.min(1.0, (at - a).dot(ab) / length));
  return a + ab * t;
}

Point2 _nearestInBox(Point2 at, Box box) => Point2(
  math.max(box.topLeft.x, math.min(box.bottomRight.x, at.x)),
  math.max(box.topLeft.y, math.min(box.bottomRight.y, at.y)),
);

/// Where [item]'s drawn parts come nearest to [at]: a text's box, or a
/// structure's atoms, with their labels and charges, and bonds, however
/// large or slanting it is, as its box can reach far from anything drawn.
Nearby nearbyPart(
  Document document,
  JoinedItem item,
  Point2 at,
  LabelMetrics metrics,
) {
  if (item.ref.textId != null) {
    final point = _nearestInBox(at, item.box);
    return (
      item: item,
      point: point,
      distance: point.distanceTo(at),
      anchor: item.ref,
    );
  }
  final molecule = document.molecule;
  var best = (point: at, distance: double.infinity, atom: item.ref.atomId!);
  void take(Point2 point, int atom) {
    final distance = point.distanceTo(at);
    if (distance < best.distance) {
      best = (point: point, distance: distance, atom: atom);
    }
  }

  final atoms = structureOf(molecule, item.ref.atomId!);
  for (final id in atoms) {
    final atom = molecule.atoms[id]!;
    final position = modelToPage(atom.position);
    take(
      atomLabel(molecule, id) != null || atom.charge != 0
          ? _nearestInBox(at, atomBox(molecule, id, metrics))
          : position,
      id,
    );
    for (final bondId in molecule.bondIdsOf(id)) {
      final bond = molecule.bonds[bondId]!;
      if (bond.begin != id) continue;
      final end = modelToPage(molecule.atoms[bond.end]!.position);
      final point = _nearestOnSegment(at, position, end);
      take(
        point,
        point.distanceTo(position) <= point.distanceTo(end) ? id : bond.end,
      );
    }
  }
  for (final box in boxesAround(document, atoms, metrics)) {
    final point = _nearestInBox(at, box);
    take(point, _nearestAtom(molecule, atoms, point));
  }
  return (
    item: item,
    point: best.point,
    distance: best.distance,
    anchor: ItemRef.atom(best.atom),
  );
}

/// The structures and free texts whose drawn parts come no further than
/// [betweenReach] from [at], but not onto it, as a plus or an arrow there
/// would join them. Structures of [skippedAtoms] and texts [skippedTexts]
/// are left out, and reaction pluses but [withPluses], for an arrow.
List<Nearby> itemsNear(
  Document document,
  Point2 at,
  LabelMetrics metrics, {
  Set<int> skippedAtoms = const {},
  Set<int> skippedTexts = const {},
  bool withPluses = false,
}) => [
  for (final item in joinableItems(
    document,
    metrics,
    skippedAtoms: skippedAtoms,
    skippedTexts: skippedTexts,
    withPluses: withPluses,
  ))
    if (nearbyPart(document, item, at, metrics) case final near
        when near.distance > 1e-9 && near.distance <= betweenReach)
      near,
];

/// Whether [from] comes before [to] in reading order: left of it or, where
/// they stand more above each other, above it.
bool readsBefore(Point2 from, Point2 to) {
  final v = to - from;
  return v.x.abs() >= v.y.abs() ? v.x > 0 : v.y > 0;
}

/// How far from opposite the nearest part of one item around a point the
/// other may be drawn for the point to stand between them, so a plus or an
/// arrow placed by eye between a slanting pair joins it, and how far off
/// the line of an arrow's free end an item may be drawn to join it.
const betweenTolerance = math.pi / 6;

/// The segments [item] is drawn with, each with the atom at either end,
/// or the text: a text's box edges, or a structure's bonds, its atoms, as
/// points, and the edges of their labels and charges.
Iterable<(Point2, Point2, ItemRef, ItemRef)> _partsOf(
  Document document,
  JoinedItem item,
  LabelMetrics metrics,
) sync* {
  Iterable<(Point2, Point2, ItemRef, ItemRef)> edges(Box box, ItemRef ref) {
    final (a, c) = (box.topLeft, box.bottomRight);
    final (b, d) = (Point2(c.x, a.y), Point2(a.x, c.y));
    return [
      (a, b, ref, ref),
      (b, c, ref, ref),
      (c, d, ref, ref),
      (d, a, ref, ref),
    ];
  }

  if (item.ref.textId != null) {
    yield* edges(item.box, item.ref);
    return;
  }
  final molecule = document.molecule;
  final atoms = structureOf(molecule, item.ref.atomId!);
  for (final id in atoms) {
    final atom = molecule.atoms[id]!;
    final position = modelToPage(atom.position);
    final ref = ItemRef.atom(id);
    if (atomLabel(molecule, id) != null || atom.charge != 0) {
      yield* edges(atomBox(molecule, id, metrics), ref);
    } else {
      yield (position, position, ref, ref);
    }
    for (final bondId in molecule.bondIdsOf(id)) {
      final bond = molecule.bonds[bondId]!;
      if (bond.begin != id) continue;
      yield (
        position,
        modelToPage(molecule.atoms[bond.end]!.position),
        ref,
        ItemRef.atom(bond.end),
      );
    }
  }
  for (final box in boxesAround(document, atoms, metrics)) {
    final (a, c) = (box.topLeft, box.bottomRight);
    final (b, d) = (Point2(c.x, a.y), Point2(a.x, c.y));
    for (final (p, q) in [(a, b), (b, c), (c, d), (d, a)]) {
      yield (
        p,
        q,
        ItemRef.atom(_nearestAtom(molecule, atoms, p)),
        ItemRef.atom(_nearestAtom(molecule, atoms, q)),
      );
    }
  }
}

/// The atom of [atoms] whose spot is nearest [point].
int _nearestAtom(Molecule molecule, Set<int> atoms, Point2 point) {
  late int nearest;
  var distance = double.infinity;
  for (final id in atoms) {
    final apart = modelToPage(molecule.atoms[id]!.position).distanceTo(point);
    if (apart < distance) {
      distance = apart;
      nearest = id;
    }
  }
  return nearest;
}

/// The point of the segment from [a] to [b] nearest [at] within
/// [tolerance] of direction [d] from it, or null when none is.
Point2? _nearestInWedge(
  Point2 at,
  Point2 d,
  double tolerance,
  Point2 a,
  Point2 b,
) {
  final (c, s) = (math.cos(tolerance), math.sin(tolerance));
  final left = Point2(d.x * c - d.y * s, d.x * s + d.y * c);
  final right = Point2(d.x * c + d.y * s, -d.x * s + d.y * c);
  var (t0, t1) = (0.0, 1.0);
  for (final inward in [Point2(left.y, -left.x), Point2(-right.y, right.x)]) {
    final (fa, fb) = (inward.dot(a - at), inward.dot(b - at));
    if (fa < 0 && fb < 0) return null;
    if (fa < 0) t0 = math.max(t0, fa / (fa - fb));
    if (fb < 0) t1 = math.min(t1, fa / (fa - fb));
  }
  if (t0 > t1) return null;
  final ab = b - a;
  return _nearestOnSegment(at, a + ab * t0, a + ab * t1);
}

/// Where [item]'s drawn parts come nearest [at] within [tolerance] of
/// direction [d], a unit vector, from it, no further than [reach], with
/// the atom there, as for [nearbyPart], or null when none do.
Nearby? nearbyAhead(
  Document document,
  JoinedItem item,
  Point2 at,
  Point2 d,
  LabelMetrics metrics, {
  double reach = betweenReach,
  double tolerance = betweenTolerance,
}) {
  final box = item.box;
  if (_nearestInBox(at, box).distanceTo(at) > reach) return null;
  Nearby? nearest;
  for (final (a, b, refA, refB) in _partsOf(document, item, metrics)) {
    final point = _nearestInWedge(at, d, tolerance, a, b);
    if (point == null) continue;
    final distance = point.distanceTo(at);
    if (distance > reach || (nearest != null && distance >= nearest.distance)) {
      continue;
    }
    nearest = (
      item: item,
      point: point,
      distance: distance,
      anchor: point.distanceTo(a) <= point.distanceTo(b) ? refA : refB,
    );
  }
  return nearest;
}

/// Whether [box] reaches within [tolerance] of direction [d] from [at], no
/// further than [reach]: where parts of an item drawn in it could be
/// [nearbyAhead].
bool boxReachesAhead(
  Box box,
  Point2 at,
  Point2 d, {
  required double reach,
  required double tolerance,
}) {
  final corners = [
    box.topLeft,
    Point2(box.bottomRight.x, box.topLeft.y),
    box.bottomRight,
    Point2(box.topLeft.x, box.bottomRight.y),
  ];
  for (var i = 0; i < 4; i++) {
    final point = _nearestInWedge(
      at,
      d,
      tolerance,
      corners[i],
      corners[(i + 1) % 4],
    );
    if (point != null && point.distanceTo(at) <= reach) return true;
  }
  return false;
}

/// How far beside a line something drawn may lie and still lie across
/// it, for an arrow's line running through an item.
const acrossWidth = AcsStyle.bondLength / 4;

/// Whether [item]'s drawn parts lie across the segment from [a] to [b],
/// within [acrossWidth] of it, as an item an arrow is drawn through does.
bool liesAcross(
  Document document,
  JoinedItem item,
  Point2 a,
  Point2 b,
  LabelMetrics metrics,
) {
  final box = item.box;
  if (_nearestInBox(a, box).distanceTo(a) > a.distanceTo(b) + acrossWidth) {
    return false;
  }
  bool inside(Point2 p) =>
      p.x >= box.topLeft.x &&
      p.x <= box.bottomRight.x &&
      p.y >= box.topLeft.y &&
      p.y <= box.bottomRight.y;
  if (item.ref.textId != null && (inside(a) || inside(b))) return true;
  for (final (p, q, _, _) in _partsOf(document, item, metrics)) {
    if (_segmentsApart(a, b, p, q) <= acrossWidth) return true;
  }
  return false;
}

/// How far apart the segments from [a] to [b] and from [p] to [q] come.
double _segmentsApart(Point2 a, Point2 b, Point2 p, Point2 q) {
  final ab = b - a;
  final pq = q - p;
  final denominator = ab.cross(pq);
  if (denominator.abs() > 1e-12) {
    final t = (p - a).cross(pq) / denominator;
    final u = (p - a).cross(ab) / denominator;
    if (t >= 0 && t <= 1 && u >= 0 && u <= 1) return 0;
  }
  return [
    _nearestOnSegment(p, a, b).distanceTo(p),
    _nearestOnSegment(q, a, b).distanceTo(q),
    _nearestOnSegment(a, p, q).distanceTo(a),
    _nearestOnSegment(b, p, q).distanceTo(b),
  ].reduce(math.min);
}

/// The two of [near] that [at] stands between, in reading order by their
/// middles: one is drawn within [betweenTolerance] of straight away from
/// where the other comes nearest, as a bent or slanting structure may come
/// nearest off to the side, the pair coming nearest in all. Two reaction
/// pluses with nothing else of [near] drawn between [at] and either win
/// over nearer items, as an arrow dropped between the pluses of two rows,
/// A + B over C + D, means the pluses rather than the structures beside
/// it. Null when no two are.
(Nearby, Nearby)? pairAround(
  Document document,
  List<Nearby> near,
  Point2 at,
  LabelMetrics metrics,
) {
  (Nearby, Nearby)? pair;
  var nearest = double.infinity;
  var ofPluses = false;
  bool isPlus(Nearby n) => switch (document.texts[n.item.ref.textId]) {
    final text? => isReactionPlus(text),
    null => false,
  };
  bool clear(Nearby one, Nearby other) => !near.any(
    (n) =>
        n.item.ref != one.item.ref &&
        n.item.ref != other.item.ref &&
        (liesAcross(document, n.item, at, one.point, metrics) ||
            liesAcross(document, n.item, at, other.point, metrics)),
  );
  for (final (i, a) in near.indexed) {
    for (final b in near.skip(i + 1)) {
      for (final (one, other) in [(a, b), (b, a)]) {
        final pluses = isPlus(one) && isPlus(other);
        if (ofPluses && !pluses) continue;
        final beats = pluses && !ofPluses;
        if (!beats && one.distance + other.distance >= nearest) continue;
        final away = (at - one.point).unit;
        final ahead = nearbyAhead(document, other.item, at, away, metrics);
        if (ahead == null ||
            (!beats && one.distance + ahead.distance >= nearest) ||
            (pluses && !clear(one, ahead))) {
          continue;
        }
        ofPluses = pluses;
        nearest = one.distance + ahead.distance;
        pair = readsBefore(a.item.middle, b.item.middle) ? (a, b) : (b, a);
      }
    }
  }
  return pair;
}

/// The nearest of [near] whose drawn parts come no further than [reach]
/// from where they were found, in any direction, or null.
Nearby? nearestAround(List<Nearby> near, {double reach = joinReach}) {
  Nearby? nearest;
  for (final item in near) {
    if (item.distance <= reach &&
        (nearest == null || item.distance < nearest.distance)) {
      nearest = item;
    }
  }
  return nearest;
}

/// The point a plus beside [ref] alone stands by: its atom, any of the
/// structure's, or a text's middle. A labelled atom's is its label's
/// middle across, without its charge, as CH₄ is drawn from the middle of
/// its C, at the atom's height, level with the label's letters.
/// Null when it's gone.
Point2? anchorOf(Document document, ItemRef? ref, LabelMetrics metrics) {
  if (ref == null) return null;
  if (ref.atomId case final atomId?) {
    final molecule = document.molecule;
    final atom = molecule.atoms[atomId];
    if (atom == null) return null;
    final position = modelToPage(atom.position);
    if (atomLabel(molecule, atomId) == null) return position;
    final (:topLeft, :bottomRight) = atomBox(
      molecule,
      atomId,
      metrics,
      withCharges: false,
    );
    return Point2((topLeft.x + bottomRight.x) / 2, position.y);
  }
  return joinedItem(document, ref, metrics)?.middle;
}

/// How far a line from [from] in direction [d], a unit vector, runs until
/// it leaves [box], or null when it misses it.
double? boxExit(Box box, Point2 from, Point2 d) {
  var near = 0.0;
  var far = double.infinity;
  for (final (start, low, high, step) in [
    (from.x, box.topLeft.x, box.bottomRight.x, d.x),
    (from.y, box.topLeft.y, box.bottomRight.y, d.y),
  ]) {
    if (step.abs() < 1e-9) {
      if (start < low || start > high) return null;
      continue;
    }
    final (a, b) = ((low - start) / step, (high - start) / step);
    near = math.max(near, math.min(a, b));
    far = math.min(far, math.max(a, b));
  }
  return far >= near ? far : null;
}

/// The line a plus beside [ref] alone stands on, from where towards
/// where: level with the item's middle while [at] is in the level band
/// through it, within [sideSnapOffset] up or down and more across than
/// away, as a row reads, so it sits at mid-height beside a tall ring though
/// no atom is there, where the line between two items would run.
/// Else from the atom it stands by, or a text's middle ([anchorOf]),
/// across, down or at 45° near one ([sideDirection], with [placed] for
/// where one is put rather than laid out). Null when [ref] is gone or
/// [at] is right on the anchor.
({Point2 anchor, Point2 direction})? besideLine(
  Document document,
  ItemRef? ref,
  Point2 at,
  LabelMetrics metrics, {
  bool placed = false,
}) {
  final item = joinedItem(document, ref, metrics);
  if (item == null) return null;
  if (item.ref.atomId != null) {
    final away = at - item.middle;
    if (away.length > 1e-9 &&
        away.x.abs() >= away.y.abs() &&
        away.y.abs() <= sideSnapOffset) {
      return (
        anchor: item.middle,
        direction: Point2(away.x >= 0 ? 1 : -1, 0),
      );
    }
  }
  final anchor = anchorOf(document, ref, metrics)!;
  final away = at - anchor;
  if (away.length < 1e-9) return null;
  return (anchor: anchor, direction: sideDirection(away, placed: placed));
}

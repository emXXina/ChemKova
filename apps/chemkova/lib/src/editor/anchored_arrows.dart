// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'attached_texts.dart';
import 'charge_layout.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'electron_layout.dart';
import 'geometry.dart';
import 'joined_arrows.dart';
import 'joined_items.dart';
import 'label_metrics.dart';
import 'layout_cache.dart';
import 'renderer.dart';

/// An anchored arrow's ends on the page, the ways it leaves and arrives,
/// clockwise from the line between them as seen, and how far its tangents
/// reach, as fractions of that line, or null for the default.
typedef _Shape = ({
  Point2 tail,
  Point2 head,
  double tailAngle,
  double headAngle,
  double? tailReach,
  double? headReach,
});

/// Sizes for arrows anchored to parts of structures, in points.
abstract final class AnchoredArrowLayout {
  /// An end dropped within this of a part, its atom's label, its mark or
  /// its bond's line, anchors to it.
  static const reach = 0.3 * AcsStyle.bondLength;

  /// Between an end and the middle of the electron pair or radical electron
  /// it's at, or the edge of the charge. A mark is small, so an end as close
  /// as [gap] swallows a radical's dot; it stays a dot's width clear instead.
  static const markGap = 3 * ElectronLayout.dotRadius;

  /// Between an end and the label of the atom it's at, or the atom itself
  /// when it's drawn without one, where the bonds meet.
  static const atomGap = gap;
  static const bareAtomGap = 0.1 * AcsStyle.bondLength;

  /// Between an end at a bond and the bond's outermost line on that side,
  /// such as a double bond's second line.
  static const bondGap = gap;

  /// How close an end comes to what it's at. Halved from 1.5 on 11 December
  /// 2026 with the smaller heads, so an arrow sits by its part rather than
  /// pointing at it from a distance.
  static const gap = 0.75;

  /// How far off the line between two atoms the head of an arrow forming a
  /// bond between them sits.
  static const newBondOffset = 0.15 * AcsStyle.bondLength;

  /// Twice how far an end without a way of its own, at an atom, a charge
  /// or nothing, turns from the line between the ends when it doesn't come
  /// in straight, so two such ends make a curve turning by this, as
  /// mechanism arrows are drawn.
  static const bend = 2 * math.pi / 3;

  /// How far the tangents at the tail and head of an arrow from a bond onto
  /// one of its own atoms reach, so it swings out wide, as textbooks draw a
  /// C=O breaking onto its oxygen. The head's is longer, so the curve is
  /// nearly straight where the head sits and the head points into the atom.
  static const ownAtomTailReach = 0.8 * AcsStyle.bondLength;
  static const ownAtomHeadReach = 1.1 * AcsStyle.bondLength;

  /// How far at most the tangents of a curve shaped by ChemKova reach, so a
  /// long one leaving a mark the other way hooks round near its end instead
  /// of looping out wide, and its handles stay near its ends.
  static const maxReach = AcsStyle.bondLength;

  /// Atoms and bonds' middles closer than this to a curve crowd it, so
  /// ChemKova curves it the other way where that's clearer.
  static const crowding = 0.5 * AcsStyle.bondLength;

  /// How far an end's tangent reaches when it leaves or arrives turned back
  /// behind itself, so an arrow from a lone pair facing away from where it
  /// goes hooks round close to the pair. The reach shrinks to this from
  /// [maxReach] as an end turns from square to the line between the ends
  /// to [hookTurn] from it, and grows back to [maxReach] as it turns on to
  /// a half turn, where the curve doubles back past the mark and needs the
  /// room.
  static const hookReach = 0.35 * AcsStyle.bondLength;
  static const hookTurn = 3 * math.pi / 4;

  /// An end turned back further than this makes the curve a U-turn, whose
  /// width is the other end's tangent, so that one grows to [uTurnReach],
  /// beyond [maxReach], as this end turns on to a half turn: an arrow from
  /// a lone pair below an O to the bond above it then swings clear of the
  /// O and the pair rather than folding back along them.
  static const uTurn = 5 * math.pi / 6;
  static const uTurnReach = 1.25 * AcsStyle.bondLength;

  /// How far an end may turn from the line between the ends before it
  /// counts as turned back behind itself, which ChemKova avoids where it
  /// can: a little beyond square, so an end square to a bond nearly across
  /// that line isn't counted on one side and not the other.
  static const hookedBeyond = math.pi / 2 + math.pi / 18;

  /// How far at least the tangent of a straight end reaches, one arriving
  /// at an atom along the line between the ends, so the arrow runs straight
  /// into the atom for a stretch and its head points into it; a third of
  /// that line when that's longer.
  static const straightReach = 0.8 * AcsStyle.bondLength;

  /// How far off level or upright a straight end's way may be for ChemKova
  /// to put it there, so a head onto an atom nearly straight below the pair
  /// it leaves arrives exactly upright.
  static const axisSnap = math.pi / 12;

  /// How far from the part it starts at a mechanism arrow placed with A
  /// puts its free head.
  static const newArrowReach = 1.2 * AcsStyle.bondLength;

  /// How far a mechanism arrow placed with A from an electron pair, radical
  /// electron or charge turns from the way out of the mark, so it curves.
  static const newArrowTurn = math.pi / 3;
}

/// A mechanism arrow from [tail], a bond, electron pair, radical electron,
/// charge or atom, for the A key: a fishhook from a radical's electron,
/// which moves alone, or else a full-headed arrow, its head free
/// [AnchoredArrowLayout.newArrowReach] from the part, out from a mark, or
/// from an atom along [atomOut], the way a bond added there would go,
/// turned by [AnchoredArrowLayout.newArrowTurn], or square to a bond, to
/// the side where atoms and bonds leave it more room, so it curves there
/// and can be dragged on to where the electrons go. Null when the part is
/// gone.
Arrow? mechanismArrowFrom(
  Document document,
  ArrowPart tail,
  LabelMetrics metrics, {
  Point2? atomOut,
}) {
  final spot = _spotOf(document, tail, metrics);
  if (spot == null) return null;
  final molecule = document.molecule;
  final List<Point2> ways;
  if (_partWays(document, tail, spot, tail: true) case final square?
      when tail.kind == ArrowPartKind.bond) {
    ways = square;
  } else {
    final out = spot.out ?? atomOut ?? const Point2(1, -1).unit;
    const turn = AnchoredArrowLayout.newArrowTurn;
    ways = [_turned(out, turn), _turned(out, -turn)];
  }
  final obstacles = _crowders(molecule, const {});
  double room(Point2 head) => obstacles.fold(
    double.infinity,
    (nearest, obstacle) => math.min(nearest, head.distanceTo(obstacle)),
  );
  Point2? best;
  for (final way in ways) {
    final head = spot.at + way * AnchoredArrowLayout.newArrowReach;
    if (best == null || room(head) > room(best) + 1e-9) best = head;
  }
  final pairs = tail.kind == ArrowPartKind.electron
      ? molecule.atoms[tail.atomId]!.electronPairs.length
      : null;
  final arrow = Arrow(
    pageToModel(spot.at),
    pageToModel(best!),
    kind: pairs != null && tail.index! >= pairs
        ? ArrowKind.fishhook
        : ArrowKind.reaction,
  ).anchoring(tail, null);
  return anchoredShape(document, arrow, metrics) ?? arrow;
}

/// The atoms and bonds' middles of [molecule] on the page that crowd a
/// curve near them, leaving out the atoms in [own] and the bonds between
/// them.
List<Point2> _crowders(Molecule molecule, Set<int> own) => [
  for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
    if (!own.contains(id)) modelToPage(atom.position),
  for (final bond in molecule.bonds.values)
    if (!own.contains(bond.begin) || !own.contains(bond.end))
      modelToPage(
        (molecule.atoms[bond.begin]!.position +
                molecule.atoms[bond.end]!.position) *
            0.5,
      ),
];

/// Where a part is on the page, and for an electron pair, radical electron
/// or charge the way out from its atom to it.
typedef _Spot = ({Point2 at, Point2? out});

/// Where [part] is in [document] on the page, and for an electron pair,
/// radical electron or charge the way out from its atom to it, or null
/// when it's gone.
_Spot? _spotOf(
  Document document,
  ArrowPart part,
  LabelMetrics metrics,
) {
  final molecule = document.molecule;
  Point2? atom(int? id) => switch (molecule.atoms[id]) {
    final atom? => modelToPage(atom.position),
    null => null,
  };
  switch (part.kind) {
    case ArrowPartKind.atom:
      final at = atom(part.atomId);
      return at == null ? null : (at: at, out: null);
    case ArrowPartKind.bond:
      if (!molecule.bonds.containsKey(part.bondId)) return null;
      // The middle of the line as drawn, short of its atoms' labels.
      final (from, to) = visibleBondEnds(
        molecule,
        part.bondId!,
        metrics.widthOf,
      );
      return (at: (from + to) * 0.5, out: null);
    case ArrowPartKind.newBond:
      final (a, b) = (atom(part.atomId), atom(part.otherAtomId));
      if (a == null || b == null || part.atomId == part.otherAtomId) {
        return null;
      }
      return (at: (a + b) * 0.5, out: null);
    case ArrowPartKind.electron:
      final at = atom(part.atomId);
      if (at == null) return null;
      final shapes = _markShapesOf(molecule, part.atomId!, metrics);
      if (part.index! >= shapes.length) return null;
      final shape = shapes[part.index!];
      return (at: shape.centre, out: unitAt(shape.direction));
    case ArrowPartKind.charge:
      final at = atom(part.atomId);
      if (at == null) return null;
      final charge = marksOf(molecule, part.atomId!, metrics).charge;
      if (charge == null) return null;
      final centre = chargeShape(charge, metrics.widthOf).centre;
      final out = centre - at;
      return (at: centre, out: out.length == 0 ? null : out.unit);
  }
}

/// The charge, electron pairs and radical electrons of [atomId] in
/// [molecule], as drawn.
({ChargeOp? charge, ElectronMarksOp? marks}) marksOf(
  Molecule molecule,
  int atomId,
  LabelMetrics metrics,
) {
  final label = atomLabel(molecule, atomId);
  final charge = chargeOf(
    molecule,
    atomId,
    label,
    circled: metrics.circledCharges,
    electronPairLines: metrics.electronPairLines,
  );
  return (
    charge: charge,
    marks: electronMarksOf(
      molecule,
      atomId,
      label,
      charge: charge,
      lines: metrics.electronPairLines,
    ),
  );
}

/// The electron pairs and radical electrons of [atomId] in [molecule], as
/// drawn, in their order.
List<ElectronMarkShape> _markShapesOf(
  Molecule molecule,
  int atomId,
  LabelMetrics metrics,
) => _markShapes.of(
  molecule,
  atomId,
  (atomId, metrics),
  () => switch (marksOf(molecule, atomId, metrics).marks) {
    final marks? => electronMarkShapes(marks, metrics.widthOf),
    null => const [],
  },
);

final _markShapes = StructureCache<(int, LabelMetrics), List<ElectronMarkShape>>(
  same: (kept, fresh) {
    if (kept.length != fresh.length) return false;
    for (var i = 0; i < kept.length; i++) {
      if (!samePlace(kept[i].centre, fresh[i].centre) ||
          kept[i].direction != fresh[i].direction) {
        return false;
      }
    }
    return true;
  },
);

/// The atoms [part] is about, which a curve near them isn't crowded by.
Set<int> _atomsOf(Molecule molecule, ArrowPart part) => switch (part.kind) {
  ArrowPartKind.bond => switch (molecule.bonds[part.bondId]) {
    final bond? => {bond.begin, bond.end},
    null => const {},
  },
  _ => {?part.atomId, ?part.otherAtomId},
};

/// The atoms of the structures [arrow]'s parts belong to, which dragging
/// the arrow moves.
Set<int> anchoredAtoms(Molecule molecule, Arrow arrow) => {
  for (final part in [?arrow.tailPart, ?arrow.headPart])
    ..._atomsOf(molecule, part).where(molecule.atoms.containsKey),
};

/// The part of a structure in [document] an end of an arrow dropped at
/// [position] anchors to, or null when none is within
/// [AnchoredArrowLayout.reach]: the nearest of the atoms, measured from
/// their labels, the bonds, measured from their lines, the electron pairs,
/// radical electrons and charges, measured from their marks, and for a
/// [head], the middle of the line from an atom of [tailPart] to another
/// atom, where a bond would form. Either end dropped on a charge, an
/// electron pair or a radical electron anchors to that mark, a head as a
/// tail does, as a bond's electrons become that pair. Atoms in [skipped],
/// such as the legend's fragments, and their bonds anchor nothing.
ArrowPart? arrowPartAt(
  Document document,
  Point2 position,
  LabelMetrics metrics, {
  required bool head,
  ArrowPart? tailPart,
  Set<int> skipped = const {},
}) {
  const reach = AnchoredArrowLayout.reach;
  final molecule = document.molecule;
  ArrowPart? nearest;
  var nearestDistance = reach;
  void consider(ArrowPart part, double distance) {
    if (distance <= nearestDistance) {
      nearest = part;
      nearestDistance = distance;
    }
  }

  double toBox(Point2 topLeft, Point2 bottomRight) {
    final dx = math.max(
      0.0,
      math.max(topLeft.x - position.x, position.x - bottomRight.x),
    );
    final dy = math.max(
      0.0,
      math.max(topLeft.y - position.y, position.y - bottomRight.y),
    );
    return math.sqrt(dx * dx + dy * dy);
  }

  for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
    if (skipped.contains(bond.begin) || skipped.contains(bond.end)) continue;
    final from = modelToPage(molecule.atoms[bond.begin]!.position);
    final to = modelToPage(molecule.atoms[bond.end]!.position);
    consider(ArrowPart.bond(id), distanceToSegment(position, from, to));
  }
  if (head && tailPart != null) {
    final sources = _atomsOf(molecule, tailPart);
    for (final source in sources) {
      final from = molecule.atoms[source];
      if (from == null) continue;
      // Already bonded atoms have a bond there to anchor to instead.
      final bonded = {
        for (final bond in molecule.bonds.values)
          if (bond.begin == source)
            bond.end
          else if (bond.end == source)
            bond.begin,
      };
      for (final MapEntry(key: id, value: atom) in molecule.atoms.entries) {
        if (sources.contains(id) ||
            bonded.contains(id) ||
            skipped.contains(id)) {
          continue;
        }
        final middle = modelToPage((from.position + atom.position) * 0.5);
        consider(ArrowPart.newBond(source, id), position.distanceTo(middle));
      }
    }
  }
  for (final id in molecule.atoms.keys) {
    if (skipped.contains(id)) continue;
    final box = atomBox(molecule, id, metrics, withCharges: false);
    consider(ArrowPart.atom(id), toBox(box.topLeft, box.bottomRight));
    final (:charge, :marks) = marksOf(molecule, id, metrics);
    if (charge != null) {
      final shape = chargeShape(charge, metrics.widthOf);
      consider(ArrowPart.charge(id), toBox(shape.topLeft, shape.bottomRight));
    }
    if (marks == null) continue;
    for (final (index, shape)
        in _markShapesOf(molecule, id, metrics).indexed) {
      consider(
        ArrowPart.electron(id, index),
        toBox(shape.topLeft, shape.bottomRight),
      );
    }
  }
  return nearest;
}

/// [document] with arrows whose parts are gone, such as a deleted atom,
/// an electron pair taken away or a charge cleared, no longer anchored at
/// that end, which stays where it is.
Document withLiveArrowParts(Document document, LabelMetrics metrics) {
  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    if (!arrow.isAnchored) continue;
    ArrowPart? live(ArrowPart? part) =>
        part != null && _spotOf(document, part, metrics) != null ? part : null;
    final (tail, head) = (live(arrow.tailPart), live(arrow.headPart));
    if (tail == arrow.tailPart && head == arrow.headPart) continue;
    result = result.replaceArrow(id, arrow.anchoring(tail, head));
  }
  return result;
}

/// [document] with every arrow anchored to parts of structures placed and
/// shaped by them ([anchoredShape]). An end anchored to nothing stays where
/// it is; arrows anchored to a structure that's moved are moved with it.
/// Each is shaped in the document as the ones before it left it, as it
/// keeps clear of them, and those crowding another are then drawn smaller
/// ([_withRoom]). The document itself when that changes nothing, and each
/// arrow itself where it stays as it was.
Document laidOutAnchoredArrows(Document document, LabelMetrics metrics) {
  var shaped = document;
  for (final id in document.arrows.keys.toList()..sort()) {
    final arrow = document.arrows[id]!;
    if (!arrow.isAnchored) continue;
    // An arrow shaped as it is already stays the one it was, as it does
    // with every frame for most arrows, so what's kept for it still holds.
    if (anchoredShape(shaped, arrow, metrics, id: id) case final placed?
        when !_shapedAlike(placed, arrow)) {
      shaped = shaped.replaceArrow(id, placed);
    }
  }
  final roomy = _withRoom(shaped, metrics);
  var result = document;
  for (final MapEntry(key: id, value: arrow) in roomy.arrows.entries) {
    if (!_sameShape(arrow, document.arrows[id]!)) {
      result = result.replaceArrow(id, arrow);
    }
  }
  return result;
}

/// Whether [placed], [arrow] as [anchoredShape] shaped it, is no other
/// than [arrow], to the last digit.
bool _shapedAlike(Arrow placed, Arrow arrow) =>
    placed.tail.x == arrow.tail.x &&
    placed.tail.y == arrow.tail.y &&
    placed.head.x == arrow.head.x &&
    placed.head.y == arrow.head.y &&
    placed.tailAngle == arrow.tailAngle &&
    placed.headAngle == arrow.headAngle &&
    placed.tailReach == arrow.tailReach &&
    placed.headReach == arrow.headReach;

bool _sameShape(Arrow a, Arrow b) {
  bool same(double? x, double? y) =>
      x == y || x != null && y != null && (x - y).abs() < 1e-12;
  return identical(a, b) ||
      modelToPage(a.tail).distanceTo(modelToPage(b.tail)) < 1e-9 &&
          modelToPage(a.head).distanceTo(modelToPage(b.head)) < 1e-9 &&
          same(a.tailAngle, b.tailAngle) &&
          same(a.headAngle, b.headAngle) &&
          same(a.tailReach, b.tailReach) &&
          same(a.headReach, b.headReach);
}

/// How close two arrows may come before the anchored ones among them are
/// drawn smaller, in points, how much smaller at most, as a share of their
/// tangents, and in what steps.
const _arrowRoom = 2.5;
const _smallestShare = 0.7;
const _shareStep = 0.05;

/// [document] with each anchored arrow ChemKova shapes alone that comes
/// within [_arrowRoom] of another arrow drawn smaller, its tangents shorter
/// by [_shareStep] at a time down to [_smallestShare], until it keeps that
/// room, so two arrows curving into the same corner, such as into the V of
/// an ester's C–O–C, give each other room. Each is judged against the
/// others as the layout shaped them, taking those it crowds that are
/// shrunk too as shrunk as much, so two crowding each other shrink alike,
/// whichever comes first. It shrinks no further than it can without
/// running through more labels and bonds than before.
Document _withRoom(Document document, LabelMetrics metrics) {
  bool shrinks(Arrow arrow) =>
      arrow.isAnchored &&
      arrow.points.isEmpty &&
      arrow.tailTurn == 0 &&
      arrow.headTurn == 0 &&
      arrow.tailStretch == 1 &&
      arrow.headStretch == 1;
  final shrinking = {
    for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
      if (shrinks(arrow)) id,
  };
  if (shrinking.isEmpty || document.arrows.length < 2) return document;
  Arrow smaller(Arrow arrow, double share) => arrow.copyWith(
    tailReach: () =>
        (arrow.tailReach ?? defaultArrowReach(arrow.tailAngle)) * share,
    headReach: () =>
        (arrow.headReach ?? defaultArrowReach(arrow.headAngle)) * share,
  );
  final samples = {
    for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
      id: _sampled(arrow),
  };
  final molecule = document.molecule;
  var result = document;
  for (final id in shrinking.toList()..sort()) {
    final arrow = document.arrows[id]!;
    final crowded = [
      for (final other in document.arrows.keys)
        if (other != id && _gap(samples[id]!, samples[other]!) < _arrowRoom)
          other,
    ];
    if (crowded.isEmpty) continue;
    final own = {
      for (final part in [?arrow.tailPart, ?arrow.headPart])
        ..._atomsOf(molecule, part),
    };
    final through = _crossingsOf(document, own, metrics);
    final before = through(ArrowPath(arrow));
    double? share;
    for (
      var next = 1 - _shareStep;
      next >= _smallestShare - 1e-9;
      next -= _shareStep
    ) {
      final path = ArrowPath(smaller(arrow, next));
      if (through(path) > before) break;
      share = next;
      final mine = _sample(path, arrow.kind);
      final roomy = crowded.every(
        (other) =>
            _gap(
              mine,
              shrinking.contains(other)
                  ? _sampled(smaller(document.arrows[other]!, next))
                  : samples[other]!,
            ) >=
            _arrowRoom,
      );
      if (roomy) break;
    }
    if (share != null) result = result.replaceArrow(id, smaller(arrow, share));
  }
  return result;
}

/// An arrow's line as points on the page, [_sampleStep] apart, the same
/// from either end, with how close to each counts as running through the
/// arrow, as near its head its width counts, the largest of those
/// ([reach]), and the box round the points.
typedef _Sampled = ({
  List<Point2> points,
  List<double> radii,
  double reach,
  _Region bounds,
});

_Sampled _sample(ArrowPath path, ArrowKind kind) {
  const head = ArrowLayout.headLength;
  final double line = switch (kind) {
    ArrowKind.equilibrium || ArrowKind.retrosynthesis =>
      ArrowLayout.lineGap / 2 + AcsStyle.lineWidth,
    _ => AcsStyle.lineWidth / 2,
  };
  final steps = _stepsAlong(path.length);
  final points = <Point2>[];
  final radii = <double>[];
  final bounds = _Region();
  var reach = line;
  for (var i = 0; i <= steps; i++) {
    final s = path.length * i / steps;
    final point = path.at(s);
    final radius = path.length - s < head
        ? math.max(line, ArrowLayout.headHalfWidth)
        : line;
    points.add(point);
    radii.add(radius);
    bounds.add(point);
    reach = math.max(reach, radius);
  }
  return (points: points, radii: radii, reach: reach, bounds: bounds);
}

/// [arrow]'s line sampled, kept for the arrow, as every arrow after it is
/// shaped clear of it and [_withRoom] measures each against all others.
_Sampled _sampled(Arrow arrow) =>
    _sampledArrows[arrow] ??= _sample(ArrowPath(arrow), arrow.kind);

final _sampledArrows = Expando<_Sampled>();

/// A box on the page that grows to hold what's added to it, for leaving
/// out what lies too far from a curve to matter before each of its points
/// is tested.
final class _Region {
  var left = double.infinity;
  var top = double.infinity;
  var right = double.negativeInfinity;
  var bottom = double.negativeInfinity;

  void add(Point2 point) {
    left = math.min(left, point.x);
    top = math.min(top, point.y);
    right = math.max(right, point.x);
    bottom = math.max(bottom, point.y);
  }

  void include(_Region other) {
    left = math.min(left, other.left);
    top = math.min(top, other.top);
    right = math.max(right, other.right);
    bottom = math.max(bottom, other.bottom);
  }

  /// Whether [box], grown by [by] on every side, reaches into it.
  bool reachesBox(Box box, [double by = 0]) =>
      box.bottomRight.x + by >= left &&
      box.topLeft.x - by <= right &&
      box.bottomRight.y + by >= top &&
      box.topLeft.y - by <= bottom;

  /// Whether anything [within] of [line] can lie in it.
  bool reachesLine((Point2, Point2) line, double within) =>
      math.max(line.$1.x, line.$2.x) + within >= left &&
      math.min(line.$1.x, line.$2.x) - within <= right &&
      math.max(line.$1.y, line.$2.y) + within >= top &&
      math.min(line.$1.y, line.$2.y) - within <= bottom;

  bool reachesPoint(Point2 point, double within) =>
      point.x + within >= left &&
      point.x - within <= right &&
      point.y + within >= top &&
      point.y - within <= bottom;

  bool get isEmpty => left > right || top > bottom;

  _Region grownBy(double by) => _Region()
    ..left = left - by
    ..top = top - by
    ..right = right + by
    ..bottom = bottom + by;

  _Region movedBy(Point2 by) => _Region()
    ..left = left + by.x
    ..top = top + by.y
    ..right = right + by.x
    ..bottom = bottom + by.y;

  bool reachesRegion(_Region other, double within) =>
      other.right + within >= left &&
      other.left - within <= right &&
      other.bottom + within >= top &&
      other.top - within <= bottom;
}

/// How close two sampled curves come, or infinity when the boxes round
/// them, each grown by [_arrowRoom], lie apart.
double _gap(_Sampled a, _Sampled b) {
  if (!a.bounds.reachesRegion(b.bounds, 2 * _arrowRoom)) {
    return double.infinity;
  }
  var nearest = double.infinity;
  for (final p in a.points) {
    for (final q in b.points) {
      nearest = math.min(nearest, p.distanceTo(q));
    }
  }
  return nearest;
}

/// What an arrow can run through or be crowded by in a molecule, in the
/// order of its atoms and bonds: each atom's label box without its charge
/// and its place, and each bond's ends, visible line and middle, on the
/// page. Kept for the molecule, as every anchored arrow is judged against
/// them, and sorted into squares of the page, so an arrow looks only at
/// what's near it however large the drawing is.
final class _Drawn {
  _Drawn(Molecule molecule, LabelMetrics metrics)
    : atoms = [...molecule.atoms.keys],
      boxes = [
        for (final id in molecule.atoms.keys)
          atomBox(molecule, id, metrics, withCharges: false),
      ],
      places = [
        for (final atom in molecule.atoms.values) modelToPage(atom.position),
      ],
      bonds = [
        for (final bond in molecule.bonds.values) (bond.begin, bond.end),
      ],
      lines = [
        for (final id in molecule.bonds.keys)
          visibleBondEnds(molecule, id, metrics.widthOf),
      ],
      middles = [
        for (final bond in molecule.bonds.values)
          modelToPage(
            (molecule.atoms[bond.begin]!.position +
                    molecule.atoms[bond.end]!.position) *
                0.5,
          ),
      ] {
    for (final (i, box) in boxes.indexed) {
      final around = _Region()
        ..add(box.topLeft)
        ..add(box.bottomRight)
        ..add(places[i]);
      _squaresOf(around.grownBy(_furthest), (square) {
        (_atomsIn[square] ??= []).add(i);
      });
    }
    for (final (i, (from, to)) in lines.indexed) {
      final around = _Region()
        ..add(from)
        ..add(to)
        ..add(middles[i]);
      _squaresOf(around.grownBy(_furthest), (square) {
        (_bondsIn[square] ??= []).add(i);
      });
    }
  }

  final List<int> atoms;
  final List<Box> boxes;
  final List<Point2> places;
  final List<(int, int)> bonds;
  final List<(Point2, Point2)> lines;
  final List<Point2> middles;
  final _atomsIn = <int, List<int>>{};
  final _bondsIn = <int, List<int>>{};

  /// The furthest from a curve anything here counts, in points: an atom
  /// or a bond's middle crowding it.
  static const _furthest = AnchoredArrowLayout.crowding;
  static const _square = 4 * AcsStyle.bondLength;
  static const _most = 0x7fff;

  static int _squareAt(double at) =>
      (at / _square).floor().clamp(-_most, _most) + _most;

  static void _squaresOf(_Region region, void Function(int) each) {
    final (left, right) = (_squareAt(region.left), _squareAt(region.right));
    final (top, bottom) = (_squareAt(region.top), _squareAt(region.bottom));
    for (var x = left; x <= right; x++) {
      for (var y = top; y <= bottom; y++) {
        each(x << 16 | y);
      }
    }
  }

  List<int> _near(_Region region, Map<int, List<int>> squares, int all) {
    if (region.isEmpty) return const [];
    final across =
        (_squareAt(region.right) - _squareAt(region.left) + 1) *
        (_squareAt(region.bottom) - _squareAt(region.top) + 1);
    if (across > squares.length) return [for (var i = 0; i < all; i++) i];
    final found = <int>{};
    _squaresOf(region, (square) {
      if (squares[square] case final here?) found.addAll(here);
    });
    return found.toList()..sort();
  }

  /// Which atoms and which bonds, by their place in the lists and in that
  /// order, can count for a curve lying in [region]: all those no further
  /// from it than [_furthest], and some more.
  List<int> atomsNear(_Region region) => _near(region, _atomsIn, atoms.length);
  List<int> bondsNear(_Region region) => _near(region, _bondsIn, bonds.length);
}

_Drawn _drawnOf(Molecule molecule, LabelMetrics metrics) =>
    _drawn.of(molecule, metrics, () => _Drawn(molecule, metrics));

final _drawn = LayoutCache<Molecule, LabelMetrics, _Drawn>();

bool _inAny(List<Box> boxes, Point2 point) {
  for (final (:topLeft, :bottomRight) in boxes) {
    if (point.x >= topLeft.x &&
        point.x <= bottomRight.x &&
        point.y >= topLeft.y &&
        point.y <= bottomRight.y) {
      return true;
    }
  }
  return false;
}

bool _nearAny(List<(Point2, Point2)> lines, Point2 point, double within) {
  for (final (from, to) in lines) {
    if (distanceToSegment(point, from, to) < within) return true;
  }
  return false;
}

/// How many points along a curve, away from its ends, lie in the label of
/// an atom of [document] other than those in [own], or on a bond's line.
int Function(ArrowPath) _crossingsOf(
  Document document,
  Set<int> own,
  LabelMetrics metrics,
) {
  final drawn = _drawnOf(document.molecule, metrics);
  const lineReach = AcsStyle.lineWidth / 2 + _crossingMargin;
  return (path) {
    final steps = _stepsAlong(path.length);
    final points = <Point2>[];
    final region = _Region();
    for (var i = 0; i <= steps; i++) {
      final s = path.length * i / steps;
      if (s < _endClearance || path.length - s < _endClearance) continue;
      final point = path.at(s);
      points.add(point);
      region.add(point);
    }
    final boxes = [
      for (final (i, id) in drawn.atoms.indexed)
        if (!own.contains(id) && region.reachesBox(drawn.boxes[i]))
          drawn.boxes[i],
    ];
    final lines = [
      for (final line in drawn.lines)
        if (region.reachesLine(line, lineReach)) line,
    ];
    var crossings = 0;
    for (final point in points) {
      if (_inAny(boxes, point) || _nearAny(lines, point, lineReach)) {
        crossings++;
      }
    }
    return crossings;
  };
}

/// [arrow], anchored to parts of [document]'s structures, with its ends at
/// them and the curve ChemKova gives it, turned by [Arrow.tailTurn] and
/// [Arrow.headTurn], or with [turned] false, ChemKova's alone. Null when
/// its parts are gone.
///
/// Its tail sits just beyond an electron pair or radical electron it
/// starts at, leaving along that mark's direction, out from its atom; just
/// clear of a charge, on the side it leaves towards; just off a bond's
/// middle on that side; or just beyond an atom's symbol, clear of the
/// hydrogens beside it. Its head sits just short of an atom's symbol,
/// arriving from the side it comes from, or at the symbol's corner where
/// hydrogens are in the way, pointing into it (see [_beyondAtom]); just off
/// a bond's middle on that side; near the middle of the line between two
/// atoms, a little off it towards where it comes from; just beyond an
/// electron pair or radical electron, arriving along its direction; or
/// just clear of a charge.
///
/// Each end goes the way its own part gives, whatever the other end does
/// ([_EndWay]): along an electron pair or radical electron, as the
/// electrons leave the atom that way, or square to a bond or to the line a
/// new bond forms along, either way. An end at an atom, which has no way
/// of its own, comes in straight, along the line between the ends, level
/// or upright when it's nearly so, or where that runs through a label or
/// across a bond, turned half [AnchoredArrowLayout.bend] from that line;
/// one at a charge or at nothing is turned so, as arrows at charges curve
/// in mechanisms. With no way of its own at either end, as from a charge
/// onto an atom, both take these ways, but never both come in straight, as
/// a mechanism arrow is never a straight line, and the tail bends rather
/// than the head, so the arrowhead sits on a straight run. Of the curves
/// that gives, ChemKova takes the clearest ([_clearest]), or with
/// [Arrow.otherSide] the clearest of the other side, keeping clear of the
/// other arrows that come before it ([_arrowsBefore]); [id] is the arrow's
/// own, or null for one not in [document] yet.
Arrow? anchoredShape(
  Document document,
  Arrow arrow,
  LabelMetrics metrics, {
  bool turned = true,
  int? id,
}) {
  final molecule = document.molecule;
  final tailPart = arrow.tailPart;
  final headPart = arrow.headPart;
  final tailSpot = tailPart == null
      ? null
      : _spotOf(document, tailPart, metrics);
  final headSpot = headPart == null
      ? null
      : _spotOf(document, headPart, metrics);
  if (tailSpot == null && headSpot == null) return null;
  final oldTail = modelToPage(arrow.tail);
  final oldHead = modelToPage(arrow.head);
  // An end anchored to nothing that joins a whole item, such as a structure
  // the electrons go to, stands the reaction's gap clear of it, as a
  // reaction arrow's end does, so it follows that item.
  final joinedTail = tailPart == null
      ? joinedItems(document, arrow.fromItems, metrics)
      : null;
  final joinedHead = headPart == null
      ? joinedItems(document, arrow.toItems, metrics)
      : null;
  final gap = switch (joinedTail ?? joinedHead) {
    final item? => reactionGap(document, metrics)(item.ref),
    null => 0.0,
  };
  Point2? tailBeside(Point2 leaving) => joinedTail == null
      ? null
      : joinedEndAt(document, arrow.fromItems, leaving, metrics, gap);
  Point2? headBeside(Point2 arriving) => joinedHead == null
      ? null
      : joinedEndAt(document, arrow.toItems, arriving * -1, metrics, gap);
  final tailOwn = _partWays(document, tailPart, tailSpot, tail: true);
  final headOwn = _partWays(document, headPart, headSpot, tail: false);

  // The ends depend on the ways the curve leaves and arrives, which depend
  // on the line between them, so rounds go on until the ends stay put, and
  // the angles match the line between them as placed.
  _Shape? settled((double, double) Function(Point2 d, double length) anglesOn) {
    var tail = tailSpot?.at ?? joinedTail?.middle ?? oldTail;
    var head = headSpot?.at ?? joinedHead?.middle ?? oldHead;
    var (tailAngle, headAngle) = (0.0, 0.0);
    for (var i = 0; i < _settleRounds; i++) {
      final chord = head - tail;
      if (chord.length < 1e-9) return null;
      final d = chord.unit;
      (tailAngle, headAngle) = anglesOn(d, chord.length);
      final placedTail = tailSpot == null
          ? null
          : _endAt(
              document,
              tailPart!,
              tailSpot,
              _turned(d, tailAngle),
              metrics,
            );
      final placedHead = headSpot == null
          ? null
          : _endAt(
              document,
              headPart!,
              headSpot,
              _turned(d, headAngle) * -1,
              metrics,
            );
      // An end moved round its atom's symbol, clear of the hydrogens
      // beside it, leaves or arrives the way it was moved, so it still
      // points at the symbol.
      if (placedTail?.way case final way?) {
        tailAngle = _clamped(_signedAngle(d, way));
      }
      if (placedHead?.way case final way?) {
        headAngle = _clamped(_signedAngle(d, way * -1));
      }
      final tailAt =
          placedTail?.at ?? tailBeside(_turned(d, tailAngle)) ?? oldTail;
      final headAt =
          placedHead?.at ?? headBeside(_turned(d, headAngle)) ?? oldHead;
      final stays = _settledAt(tail, tailAt) && _settledAt(head, headAt);
      (tail, head) = (tailAt, headAt);
      if (stays) break;
    }
    return (
      tail: tail,
      head: head,
      tailAngle: tailAngle,
      headAngle: headAngle,
      tailReach: null,
      headReach: null,
    );
  }

  // Each end its own way, an end without one found from the other's. How
  // far an end turns back is judged against the line between the parts,
  // the same for every candidate, as the ends sit differently round their
  // parts from one candidate to the next, which turns the line between
  // them. Without a [group], Other Side switches between the sides of that
  // line the curve bulges to.
  final between =
      (headSpot?.at ?? joinedHead?.middle ?? oldHead) -
      (tailSpot?.at ?? joinedTail?.middle ?? oldTail);
  _Candidate along(_EndWay tailWay, _EndWay headWay, int? group) {
    final shape = settled((d, _) {
      if (tailWay.fixed != null) {
        final tailAngle = tailWay.angleOn(d, 0);
        return (tailAngle, headWay.angleOn(d, tailAngle));
      }
      final headAngle = headWay.angleOn(d, 0);
      return (tailWay.angleOn(d, headAngle), headAngle);
    });
    if (shape == null) return (shape: null, group: group ?? 0, turning: 0);
    final length = shape.tail.distanceTo(shape.head);
    final d = (shape.head - shape.tail).unit;
    int hooked(double angle) {
      if (between.length < 1e-9) return 0;
      final turn = _signedAngle(between.unit, _turned(d, angle)).abs();
      return turn > AnchoredArrowLayout.hookedBeyond ? 4 : 0;
    }

    // A C with the other end's way before an S, before the arc that
    // mirrors it, so an S or an arc comes only where the C runs through
    // something, and a bend at the tail before the same bend at the head,
    // so the arrowhead sits on a straight run where one end can. A bend at
    // the head after a straight tail costs more than bending both, as a
    // straight leg kinking into the arrowhead, such as from an atom onto a
    // charge, reads worse than an even curve. With the other end straight,
    // or its way along the line between the ends, a C and an S are the
    // same shape mirrored, so both count as the C and the clearer side
    // wins.
    int bent(
      _EndWay way,
      _EndWay otherWay,
      double other, {
      required bool head,
    }) {
      if (way.fixed != null || way.straight) return 0;
      final sameEitherWay =
          otherWay.straight || other.abs() < ArrowSnapping.straight;
      final bend = way.mirrored
          ? 6
          : way.bendSign > 0 || sameEitherWay
          ? 2
          : 4;
      return bend + (head ? (otherWay.straight ? 5 : 1) : 0);
    }

    final tailReach = _uTurnReach(
      _reachOf(tailWay, shape.tailAngle, length),
      shape.headAngle,
    );
    final headReach = _uTurnReach(
      _reachOf(headWay, shape.headAngle, length),
      shape.tailAngle,
    );
    final path = ArrowPath.between(
      shape.tail,
      shape.head,
      tailAngle: shape.tailAngle,
      headAngle: shape.headAngle,
      tailReach: tailReach / length,
      headReach: headReach / length,
    );
    return (
      shape: (
        tail: shape.tail,
        head: shape.head,
        tailAngle: shape.tailAngle,
        headAngle: shape.headAngle,
        tailReach: tailReach / length,
        headReach: headReach / length,
      ),
      group: group ?? (d.cross(path.middle - shape.tail) < 0 ? 0 : 1),
      turning:
          hooked(shape.tailAngle) +
          hooked(shape.headAngle) +
          bent(tailWay, headWay, shape.headAngle, head: false) +
          bent(headWay, tailWay, shape.tailAngle, head: true),
    );
  }

  // A bond breaking onto one of its own atoms, such as a C=O onto its
  // oxygen, is drawn leaving the bond's side and arriving at the atom from
  // that side, and the same arrow reversed, from the atom into its own
  // bond, as Reverse makes of it, keeps that curve run the other way.
  final ownAtom = switch ((tailPart, headPart)) {
    (
      ArrowPart(kind: ArrowPartKind.bond) && final bond,
      ArrowPart(kind: ArrowPartKind.atom, :final atomId?),
    )
        when tailSpot != null &&
            headSpot != null &&
            _atomsOf(molecule, bond).contains(atomId) =>
      (bond: bond, atomId: atomId, middle: tailSpot.at, reversed: false),
    (
      ArrowPart(kind: ArrowPartKind.atom, :final atomId?),
      ArrowPart(kind: ArrowPartKind.bond) && final bond,
    )
        when tailSpot != null &&
            headSpot != null &&
            _atomsOf(molecule, bond).contains(atomId) =>
      (bond: bond, atomId: atomId, middle: headSpot.at, reversed: true),
    _ => null,
  };
  _Shape? ownAtomShape(double side) {
    final own = ownAtom!;
    final shape = _ontoOwnAtom(
      document,
      own.bond,
      own.atomId,
      own.middle,
      side,
      metrics,
    );
    return shape != null && own.reversed ? _reversed(shape) : shape;
  }

  final List<_Candidate> candidates;
  if (ownAtom != null) {
    candidates = [
      (shape: ownAtomShape(1), group: 0, turning: 0),
      (shape: ownAtomShape(-1), group: 1, turning: 0),
    ];
  } else {
    final tailWays =
        tailOwn?.map(_EndWay.fixed).toList() ?? _freeWays(tailPart);
    final headWays =
        headOwn?.map(_EndWay.fixed).toList() ?? _freeWays(headPart);
    // Other Side takes the other way of the first end with two of its own,
    // or with none at either end the other side the curve bulges to. A
    // mechanism arrow is never a straight line, so with no way of its own
    // at either end they don't both come in straight.
    final byTail = (tailOwn?.length ?? 0) > 1;
    final byHead = !byTail && (headOwn?.length ?? 0) > 1;
    final bothFree = tailOwn == null && headOwn == null;
    candidates = [
      for (final (i, tailWay) in tailWays.indexed)
        for (final (j, headWay) in headWays.indexed)
          if (!(bothFree && tailWay.straight && headWay.straight))
            along(
              tailWay,
              headWay,
              byTail
                  ? i
                  : byHead
                  ? j
                  : bothFree
                  ? null
                  : 0,
            ),
    ];
  }
  final shaped = _clearest(
    document,
    arrow,
    candidates,
    metrics,
    other: arrow.otherSide,
    widen: ownAtom == null,
    arrows: _arrowsBefore(document, id),
    id: id,
  );
  if (shaped == null) return null;
  final ownChordDirection = (shaped.head - shaped.tail).unit;
  // The ways the curve leaves the tail and arrives at the head on the page,
  // ChemKova's own turned by the arrow's turns, which are kept as ways on
  // the page rather than angles from the line between the ends, so turning
  // one end leaves the other's way as it is. Angles on the page are
  // clockwise, the arrow's anticlockwise.
  final tailTurned = turned && arrow.tailTurn != 0;
  final headTurned = turned && arrow.headTurn != 0;
  var leaving = _turned(
    ownChordDirection,
    shaped.tailAngle - (tailTurned ? arrow.tailTurn : 0),
  );
  var arriving = _turned(
    ownChordDirection,
    shaped.headAngle - (headTurned ? arrow.headTurn : 0),
  );
  var (tail, head) = (shaped.tail, shaped.head);
  var (tailAngle, headAngle) = (-shaped.tailAngle, -shaped.headAngle);
  if (tailTurned || headTurned) {
    // A turned end moves round its part to where it now leaves or arrives,
    // so it still points at it. The angles are measured from the line
    // between the ends as placed, and kept within an end's limit, which
    // turns a way nearly back along that line onto the limit, so the ends
    // are placed again until the ways stay as they are.
    for (var i = 0; i < _settleRounds; i++) {
      var (tailAt, headAt) = (tail, head);
      if (tailSpot != null) {
        tailAt = _endAt(
          document,
          tailPart!,
          tailSpot,
          leaving,
          metrics,
          round: !tailTurned,
        ).at;
      } else if (tailBeside(leaving) case final beside?) {
        tailAt = beside;
      }
      if (headSpot != null) {
        headAt = _endAt(
          document,
          headPart!,
          headSpot,
          arriving * -1,
          metrics,
          round: !headTurned,
        ).at;
      } else if (headBeside(arriving) case final beside?) {
        headAt = beside;
      }
      (tail, head) = (tailAt, headAt);
      final chord = head - tail;
      if (chord.length < 1e-9) break;
      final d = chord.unit;
      tailAngle = _clamped(-_signedAngle(d, leaving));
      headAngle = _clamped(-_signedAngle(d, arriving));
      final (leavingNow, arrivingNow) = (
        _turned(d, -tailAngle),
        _turned(d, -headAngle),
      );
      final settled =
          _settledAt(leaving, leavingNow) && _settledAt(arriving, arrivingNow);
      (leaving, arriving) = (leavingNow, arrivingNow);
      if (settled) break;
    }
  }
  final ownChord = shaped.tail.distanceTo(shaped.head);
  final chord = tail.distanceTo(head);
  // A turned end, or one moved round its part, keeps the length of
  // ChemKova's tangent, so it's only left to the default when that's the
  // same for the angle and ends it has.
  double? reach(double? own, double ownAngle, double angle, double stretch) {
    final length = own != null
        ? own * ownChord
        : math.min(
            defaultArrowReach(ownAngle) * ownChord,
            AnchoredArrowLayout.maxReach,
          );
    final share = length * stretch / chord;
    return (share - defaultArrowReach(angle)).abs() < 1e-9 ? null : share;
  }

  return arrow.copyWith(
    tail: pageToModel(tail),
    head: pageToModel(head),
    tailAngle: tailAngle,
    headAngle: headAngle,
    tailReach: () => reach(
      shaped.tailReach,
      shaped.tailAngle,
      tailAngle,
      turned ? arrow.tailStretch : 1,
    ),
    headReach: () => reach(
      shaped.headReach,
      shaped.headAngle,
      headAngle,
      turned ? arrow.headStretch : 1,
    ),
  );
}

/// How many rounds at most place an arrow's ends, each from the line
/// between them as the round before left them, and how little an end, or
/// the unit vector of a way, may move for the rounds to stop. Each round of
/// ChemKova's own curve brings the ends closer by about the ratio of how
/// far an end moves round its part to the length of the arrow, so a short
/// arrow takes the most; a turned end is placed once from its way, unless
/// its limit turns the way.
const _settleRounds = 20;
const _settledWithin = 1e-9;

bool _settledAt(Point2 before, Point2 after) =>
    before.distanceTo(after) < _settledWithin;

/// Whether Other Side changes [arrow], anchored to parts of [document]'s
/// structures: whether the clearest curve of the other side
/// ([anchoredShape] with [Arrow.otherSide] the other way) is another curve.
/// It isn't for an arrow from an electron pair or radical electron to an
/// atom, a charge or nothing, which always leaves along its mark and comes
/// in straight or bent to the clearer side.
bool hasOtherSide(
  Document document,
  Arrow arrow,
  LabelMetrics metrics, {
  int? id,
}) {
  final own = anchoredShape(document, arrow, metrics, id: id);
  final other = anchoredShape(
    document,
    arrow.copyWith(otherSide: !arrow.otherSide),
    metrics,
    id: id,
  );
  if (own == null || other == null) return false;
  return !_settledAt(modelToPage(own.tail), modelToPage(other.tail)) ||
      !_settledAt(modelToPage(own.head), modelToPage(other.head)) ||
      (own.tailAngle - other.tailAngle).abs() > _settledWithin ||
      (own.headAngle - other.headAngle).abs() > _settledWithin;
}

/// [shape] run the other way, its head where its tail was: the angles
/// from the line between the ends, which turns round with the curve, stay
/// and swap ends, as do the reaches.
_Shape _reversed(_Shape shape) => (
  tail: shape.head,
  head: shape.tail,
  tailAngle: shape.headAngle,
  headAngle: shape.tailAngle,
  tailReach: shape.headReach,
  headReach: shape.tailReach,
);

/// [arrow], anchored to parts of [document]'s structures, with the tangent
/// at its [tail] or else its head turned and stretched from ChemKova's own
/// curve ([Arrow.tailTurn] and [Arrow.tailStretch], or the head's) so the
/// shaping handle at the far end of that tangent follows [target] on the
/// page, both ends staying at their parts. The handle turns about what the
/// end sits on ([_focusOf]), as the end moves round it to where the
/// tangent now leaves or arrives, so the way from there to [target], or
/// back from [target] for a head, is the way the tangent points, and the
/// end lands on it. With [snaps], that way snaps at a bond, a new bond or
/// an electron mark to the part's own way ([_alongWays]), the one that
/// matters there, and elsewhere level or upright ([_onAxis]), and otherwise
/// back to ChemKova's own within [ArrowSnapping.arc] of it, where the turn
/// is none again, and the stretch back to none within
/// [ArrowSnapping.reach]. The turn is how far the way is turned from
/// ChemKova's own way, so the other end's way stays as it is. Turned beyond
/// [maxAnchoredArrowAngle] from the line between the ends as placed, the
/// way stays at the limit it came from, as [lastShaped], the shape the
/// drag's last event gave, was turned. Null when the parts are gone.
Arrow? anchoredEndShaped(
  Document document,
  Arrow arrow,
  LabelMetrics metrics, {
  required bool tail,
  required Point2 target,
  required bool snaps,
  Arrow? lastShaped,
  int? id,
}) {
  final own = anchoredShape(document, arrow, metrics, turned: false, id: id);
  if (own == null) return null;
  final ownChord = modelToPage(own.head) - modelToPage(own.tail);
  if (ownChord.length < 1e-9) return null;
  final part = tail ? arrow.tailPart : arrow.headPart;
  final spot = part == null ? null : _spotOf(document, part, metrics);
  final focus = part != null && spot != null
      ? _focusOf(document, part, spot, target)
      : joinedItems(
              document,
              tail ? arrow.fromItems : arrow.toItems,
              metrics,
            )?.middle ??
            modelToPage(tail ? arrow.tail : arrow.head);
  final towards = tail ? target - focus : focus - target;
  if (towards.length < 1e-9) return arrow;
  var way = towards.unit;
  // Angles on the page are clockwise, the arrow's anticlockwise.
  final ownAngle = tail ? own.tailAngle : own.headAngle;
  final ownWay = _turned(ownChord.unit, -ownAngle);
  // Snapped square, along a mark, level or upright, it goes back to
  // ChemKova's own way only where that lies exactly there.
  var ownSnap = 1e-9;
  if (snaps) {
    final snapped = switch (_partWays(document, part, spot, tail: tail)) {
      final ways? => _alongWays(ways, way),
      null => _onAxis(way),
    };
    if (snapped != null) {
      way = snapped;
    } else {
      ownSnap = ArrowSnapping.arc;
    }
  }
  final toOwn = _signedAngle(way, ownWay).abs() < ownSnap;
  if (toOwn) way = ownWay;
  var placed =
      anchoredShape(document, lastShaped ?? arrow, metrics, id: id) ?? arrow;
  final current = tail ? placed.tailAngle : placed.headAngle;
  var shaped = arrow;
  double? lastTurn;
  // The end is placed by its way, so a round settles the line between the
  // ends, unless the way lies beyond the limit from that line and is turned
  // onto the limit, which moves the end and the line a little, so the rounds
  // go on until the limit stays where it is.
  final wanted = way;
  for (var round = 0; round < _settleRounds; round++) {
    final chord = modelToPage(placed.head) - modelToPage(placed.tail);
    if (chord.length < 1e-9) break;
    final angle = -_signedAngle(chord.unit, wanted);
    way = angle.abs() > maxAnchoredArrowAngle
        ? _turned(
            chord.unit,
            current < 0 ? maxAnchoredArrowAngle : -maxAnchoredArrowAngle,
          )
        : wanted;
    // A file's reader takes turns under half a turn only.
    final turn = toOwn
        ? 0.0
        : (-_signedAngle(ownWay, way)).clamp(
            -math.pi * (1 - 1e-12),
            math.pi * (1 - 1e-12),
          );
    shaped = tail
        ? arrow.copyWith(tailTurn: turn)
        : arrow.copyWith(headTurn: turn);
    if (lastTurn != null && (turn - lastTurn).abs() < 1e-9) break;
    lastTurn = turn;
    placed = anchoredShape(document, shaped, metrics, id: id) ?? shaped;
  }
  final end = modelToPage(tail ? placed.tail : placed.head);
  // Measured against ChemKova's tangent, as long as it is, as the end may
  // sit elsewhere round its part.
  final ownLength =
      ((tail ? own.tailReach : own.headReach) ?? defaultArrowReach(ownAngle)) *
      ownChord.length;
  var stretch = ownLength < 1e-9 ? 1.0 : target.distanceTo(end) / ownLength;
  if (snaps && (stretch - 1).abs() < ArrowSnapping.reach) stretch = 1;
  return tail
      ? shaped.copyWith(tailStretch: stretch)
      : shaped.copyWith(headStretch: stretch);
}

/// What the shaping handle of an end anchored to [part], at [spot], turns
/// about, which the end lies on the way out from, wherever its tangent
/// points, so the way from there to [target] on the page, where the handle
/// is dragged, is the tangent's: an atom's middle ([_beyondAtom]) or a
/// charge's ([_beyondCharge]); the end itself at an electron pair or
/// radical electron, which never moves; beside a bond's middle on the side
/// [target] lies, where the end sits whichever way it leaves or arrives to
/// that side ([_besideBond]); or off the middle of a new bond's line on
/// that side ([_besideNewBond]).
Point2 _focusOf(
  Document document,
  ArrowPart part,
  _Spot spot,
  Point2 target,
) => switch (part.kind) {
  ArrowPartKind.electron =>
    spot.at + (spot.out ?? const Point2(0, -1)) * AnchoredArrowLayout.markGap,
  ArrowPartKind.bond => _besideBond(document, part, spot.at, target - spot.at),
  ArrowPartKind.newBond => _besideNewBond(
    document,
    part,
    spot.at,
    spot.at - target,
  ),
  _ => spot.at,
};

/// [way], the way a tangent at an end points on the page, snapped to the
/// one of its part's own [ways] ([_partWays]) within [ArrowSnapping.part]
/// of it, or else null. Level or upright means nothing beside a slanted
/// bond, so these ends snap to nothing else.
Point2? _alongWays(List<Point2> ways, Point2 way) {
  for (final own in ways) {
    if (_signedAngle(way, own).abs() < ArrowSnapping.part) return own;
  }
  return null;
}

/// The ways of its own an end anchored to [part], at [spot], goes, as the
/// directions a [tail] leaves or a head arrives along on the page: square
/// to a bond, either way, as electrons leave and arrive at a bond's middle,
/// square to the line between the two atoms a new bond forms between,
/// which is the bond's direction once it's there, or along an electron
/// pair or radical electron, out from the atom for a tail and into the
/// mark for a head, as the electrons leave the atom that way. Null for an
/// atom, a charge or nothing, which have none, and for a part that's gone.
List<Point2>? _partWays(
  Document document,
  ArrowPart? part,
  _Spot? spot, {
  required bool tail,
}) {
  if (part == null) return null;
  final molecule = document.molecule;
  Point2? atom(int? id) => switch (molecule.atoms[id]) {
    final atom? => modelToPage(atom.position),
    null => null,
  };
  List<Point2>? squareTo(Point2? from, Point2? to) {
    if (from == null || to == null || from.distanceTo(to) < 1e-9) return null;
    final normal = (to - from).unit.perpendicular;
    return [normal, normal * -1];
  }

  switch (part.kind) {
    case ArrowPartKind.bond:
      final bond = molecule.bonds[part.bondId];
      if (bond == null) return null;
      return squareTo(atom(bond.begin), atom(bond.end));
    case ArrowPartKind.newBond:
      return squareTo(atom(part.atomId), atom(part.otherAtomId));
    case ArrowPartKind.electron:
      final out = spot?.out;
      return out == null ? null : [tail ? out : out * -1];
    default:
      return null;
  }
}

/// [way] turned onto the nearest of level and upright on the page, if it's
/// [within] that of it, or else null.
Point2? _onAxis(Point2 way, {double within = ArrowSnapping.axis}) {
  const quarter = math.pi / 2;
  final axis = (way.angle / quarter).round() * quarter;
  return (way.angle - axis).abs() < within ? unitAt(axis) : null;
}

/// The curve from beside a bond's [middle] onto its atom [atomId], on the
/// bond's [side], as textbooks draw a C=O breaking onto its oxygen: it
/// leaves square to the bond and arrives at the atom from that side, square
/// to the bond, pointing into it, its tangents reaching
/// [AnchoredArrowLayout.ownAtomTailReach] and
/// [AnchoredArrowLayout.ownAtomHeadReach], so it swings out wide between
/// them.
_Shape? _ontoOwnAtom(
  Document document,
  ArrowPart bond,
  int atomId,
  Point2 middle,
  double side,
  LabelMetrics metrics,
) {
  final atom = modelToPage(document.molecule.atoms[atomId]!.position);
  final towards = atom - middle;
  if (towards.length == 0) return null;
  final out = towards.unit.perpendicular * side;
  final tail = _besideBond(document, bond, middle, out);
  final (at: head, :way) = _beyondAtom(document, atomId, out, metrics);
  final d = head - tail;
  if (d.length == 0) return null;
  return (
    tail: tail,
    head: head,
    tailAngle: _clamped(_signedAngle(d.unit, out)),
    headAngle: _clamped(_signedAngle(d.unit, (way ?? out) * -1)),
    tailReach: AnchoredArrowLayout.ownAtomTailReach / d.length,
    headReach: AnchoredArrowLayout.ownAtomHeadReach / d.length,
  );
}

/// An end of an arrow at its part, and, when it was moved round its atom's
/// symbol clear of the hydrogens beside it, the way out from the atom to
/// it, which the arrow leaves or arrives along instead (see [_beyondAtom]).
typedef _End = ({Point2 at, Point2? way});

/// Where an end anchored at [part], at [spot], sits, with the arrow going
/// [out] from the part there: the way a tail leaves, or the way a head
/// arrives turned round, so both ends sit the same way round their parts.
_End _endAt(
  Document document,
  ArrowPart part,
  _Spot spot,
  Point2 out,
  LabelMetrics metrics, {
  bool round = true,
}) => switch (part.kind) {
  ArrowPartKind.electron => (
    at: spot.at + (spot.out ?? out) * AnchoredArrowLayout.markGap,
    way: null,
  ),
  ArrowPartKind.charge => (
    at: _beyondCharge(document, part.atomId!, spot.at, out, metrics),
    way: null,
  ),
  ArrowPartKind.bond => (
    at: _besideBond(document, part, spot.at, out),
    way: null,
  ),
  ArrowPartKind.newBond => (
    at: _besideNewBond(document, part, spot.at, out * -1),
    way: null,
  ),
  _ => _beyondAtom(document, part.atomId!, out, metrics, round: round),
};

/// [centre], the sign of [atomId]'s charge, moved [way] to
/// [AnchoredArrowLayout.markGap] beyond the sign, its circle or its count.
Point2 _beyondCharge(
  Document document,
  int atomId,
  Point2 centre,
  Point2 way,
  LabelMetrics metrics,
) {
  final charge = marksOf(document.molecule, atomId, metrics).charge;
  var reach = 0.0;
  if (charge != null && charge.charge.abs() > 1) {
    final shape = chargeShape(charge, metrics.widthOf);
    double exit(double from, double low, double high, double along) =>
        along > 1e-9
        ? (high - from) / along
        : along < -1e-9
        ? (low - from) / along
        : double.infinity;
    reach = math.max(
      0,
      math.min(
        exit(centre.x, shape.topLeft.x, shape.bottomRight.x, way.x),
        exit(centre.y, shape.topLeft.y, shape.bottomRight.y, way.y),
      ),
    );
  } else if (charge != null) {
    reach = charge.circled
        ? ChargeLayout.circleRadius
        : ChargeLayout.signHalfSize;
  }
  return centre + way * (reach + AnchoredArrowLayout.markGap);
}

/// [middle] of bond [part]'s line moved to its side [towards] points to,
/// [AnchoredArrowLayout.bondGap] beyond its outermost line there.
Point2 _besideBond(
  Document document,
  ArrowPart part,
  Point2 middle,
  Point2 towards,
) {
  final bond = document.molecule.bonds[part.bondId]!;
  final along =
      modelToPage(document.molecule.atoms[bond.end]!.position) -
      modelToPage(document.molecule.atoms[bond.begin]!.position);
  if (along.length == 0) return middle;
  final normal = along.unit.perpendicular;
  final side = normal.dot(towards) < 0 ? -1 : 1;
  final reach = _bondReach(document.molecule, part.bondId!, side);
  return middle + normal * (side * (reach + AnchoredArrowLayout.bondGap));
}

/// How far bond [bondId]'s lines reach from the line between its atoms to
/// its [side], as [drawnDoubleBondSide] signs them, to the outer edge of
/// the outermost one.
double _bondReach(Molecule molecule, int bondId, int side) {
  const halfLine = AcsStyle.lineWidth / 2;
  const spacing = AcsStyle.bondSpacing;
  final bond = molecule.bonds[bondId]!;
  // A delocalised bond's curve runs a bond spacing beside it, as a double
  // bond's second line does.
  if (bond.delocalised && delocalisedBonds(molecule).contains(bondId)) {
    return spacing + halfLine;
  }
  return switch (bond) {
    Bond(order: BondOrder.triple) => spacing + halfLine,
    Bond(order: BondOrder.double) => switch (drawnDoubleBondSide(
      molecule,
      bondId,
    )) {
      null => spacing / 2 + halfLine,
      DoubleBondSide.left => side < 0 ? spacing + halfLine : halfLine,
      DoubleBondSide.right => side > 0 ? spacing + halfLine : halfLine,
    },
    Bond(
      stereo: BondStereo.wedge ||
          BondStereo.hash ||
          BondStereo.unwedgedHash ||
          BondStereo.wavy ||
          BondStereo.bold ||
          BondStereo.perspective,
    ) =>
      AcsStyle.boldWidth / 2,
    _ => halfLine,
  };
}

/// [middle] of the line between [part]'s two atoms moved
/// [AnchoredArrowLayout.newBondOffset] to the side [arriving] comes from.
Point2 _besideNewBond(
  Document document,
  ArrowPart part,
  Point2 middle,
  Point2 arriving,
) {
  final molecule = document.molecule;
  final along =
      modelToPage(molecule.atoms[part.otherAtomId]!.position) -
      modelToPage(molecule.atoms[part.atomId]!.position);
  if (along.length == 0) return middle;
  var normal = along.unit.perpendicular;
  if (normal.dot(arriving) > 0) normal = normal * -1;
  return middle + normal * AnchoredArrowLayout.newBondOffset;
}

/// Just beyond atom [atomId]'s element symbol, or the atom itself without
/// a label, in direction [out]. The end sits at the symbol rather than the
/// hydrogens or count beside it, so an arrow onto the O of OH₂ lands on
/// the O. Where a ray out from the atom would leave the symbol through
/// them, as to the right at OH₂, the end sits at the symbol's corner on
/// that side instead, the one nearer [out], and [way] is the way out from
/// the atom to it, for the arrow to leave or arrive along; otherwise [way]
/// is null, as [out] is that way. With [round] false, as for an end turned
/// by hand, which keeps pointing the way it was turned, it sits where [out]
/// leaves the whole label instead. Where [out] runs through one of the
/// atom's electron marks or its charge, it sits beyond that ([_beyondMark]).
_End _beyondAtom(
  Document document,
  int atomId,
  Point2 out,
  LabelMetrics metrics, {
  bool round = true,
}) {
  final molecule = document.molecule;
  final centre = modelToPage(molecule.atoms[atomId]!.position);
  if (_beyondMark(document, atomId, centre, out, metrics) case final end?) {
    return end;
  }
  final label = atomLabel(molecule, atomId);
  if (label == null) {
    return (at: centre + out * AnchoredArrowLayout.bareAtomGap, way: null);
  }
  final widths = [for (final span in label.spans) metrics.widthOf(span)];
  final lefts = spanLefts(label, widths, widthOf: metrics.widthOf);
  // A label centred as a whole has no symbol on the atom, so the arrow
  // ends at the label's box.
  final left = label.centred ? lefts.first : lefts[label.leadIndex];
  final right = label.centred
      ? 2 * label.anchor.x - left
      : left + widths[label.leadIndex];
  const halfCap = LabelLayout.capHeight * AcsStyle.fontSize / 2;
  final top = label.anchor.y - halfCap;
  final bottom = label.anchor.y + halfCap;
  // The symbol's sides the label's other letters stand against: its
  // hydrogens and their count beside it, or stacked above or below it.
  final stacked = stackedHydrogens(molecule, atomId);
  final covered = (
    left: !label.centred && label.leadIndex > 0,
    right: !label.centred && label.leadIndex < label.spans.length - 1,
    top: stacked != null && stacked.anchor.y < label.anchor.y,
    bottom: stacked != null && stacked.anchor.y > label.anchor.y,
  );
  // How far from the centre a ray in direction [out] reaches an edge.
  double reach(double before, double after, double d) =>
      d == 0 ? double.infinity : (d > 0 ? after : before) / d.abs();
  final toSide = reach(centre.x - left, right - centre.x, out.x);
  final toTopOrBottom = reach(centre.y - top, bottom - centre.y, out.y);
  final throughSide = toSide < toTopOrBottom;
  final exitCovered = throughSide
      ? (out.x > 0 ? covered.right : covered.left)
      : (out.y > 0 ? covered.bottom : covered.top);
  if (!exitCovered) {
    final toEdge = math.min(toSide, toTopOrBottom);
    return (
      at: centre + out * (toEdge + AnchoredArrowLayout.atomGap),
      way: null,
    );
  }
  if (!round) {
    final box = atomBox(molecule, atomId, metrics, withCharges: false);
    final toEdge = math.min(
      reach(centre.x - box.topLeft.x, box.bottomRight.x - centre.x, out.x),
      reach(centre.y - box.topLeft.y, box.bottomRight.y - centre.y, out.y),
    );
    return (
      at: centre + out * (toEdge + AnchoredArrowLayout.atomGap),
      way: null,
    );
  }
  // The corners of the covered edge, preferring one whose other side is
  // free, then the one nearer the way out.
  final corners = throughSide
      ? [
          (Point2(out.x > 0 ? right : left, top), covered.top),
          (Point2(out.x > 0 ? right : left, bottom), covered.bottom),
        ]
      : [
          (Point2(left, out.y > 0 ? bottom : top), covered.left),
          (Point2(right, out.y > 0 ? bottom : top), covered.right),
        ];
  Point2? best;
  var bestScore = double.negativeInfinity;
  for (final (corner, coveredToo) in corners) {
    final way = corner - centre;
    if (way.length == 0) continue;
    final score = way.unit.dot(out) - (coveredToo ? 2 : 0);
    if (score > bestScore) {
      best = corner;
      bestScore = score;
    }
  }
  if (best == null) {
    return (at: centre + out * AnchoredArrowLayout.atomGap, way: null);
  }
  final way = (best - centre).unit;
  return (at: best + way * AnchoredArrowLayout.atomGap, way: way);
}

/// A curve ChemKova might give an arrow: its [shape], the [group] of
/// curves Other Side switches between, such as the two ways square to a
/// bond, and how much its ends turn beyond what their parts ask,
/// [turning]: 4 for each end turned back behind itself, beyond
/// [AnchoredArrowLayout.hookedBeyond] from the line between its parts, and
/// for each end without a way of its own that doesn't come in straight 2
/// for a C with the other end, 4 for an S and 6 for an arc, and 1 more at
/// the head, so the arrowhead gets the straight run where one end can, or
/// 5 more at the head after a straight tail, so the tail bends too rather
/// than a straight leg kinking into the arrowhead.
typedef _Candidate = ({_Shape? shape, int group, int turning});

/// How close to a label's box or a bond's line a curve counts as running
/// through it, in points, how far into the box of an atom the arrow is
/// anchored at it must run to count, as a curve leaving a lone pair runs
/// close by its atom's letters, how far from the curve's ends that's
/// judged, as the ends sit by their parts, and how far apart the curve is
/// sampled.
const _crossingMargin = 0.5;
const _ownMargin = -1.0;
const _endClearance = 2.0;
const _sampleStep = 1.0;

/// How many steps a curve of [length] is sampled in: [_sampleStep] apart,
/// but never more than [_mostSamples], so an arrow to something far off the
/// page, as a damaged file or a slip of the hand leaves one, takes no
/// longer to place than a long one. It's judged more coarsely for it.
int _stepsAlong(double length) => length.isFinite
    ? (length / _sampleStep).ceil().clamp(1, _mostSamples)
    : 1;

const _mostSamples = 600;

/// Points along the other arrows of [document] that an anchored arrow,
/// [id], or a new one with null, keeps clear of, each with how close to it
/// counts as running through that arrow: those not anchored, which are
/// laid out before anchored ones, and anchored ones with a lower id, which
/// are shaped before it, so two arrows never each move for the other and
/// swap sides on every layout. Near an arrow's head its width counts.
List<_Sampled> _arrowsBefore(Document document, int? id) => [
  for (final MapEntry(key: otherId, value: other) in document.arrows.entries)
    if (otherId != id && !(other.isAnchored && id != null && otherId > id))
      _sampled(other),
];

/// How far a curve widened to loop round a structure keeps from the labels,
/// texts and bonds it goes round, in points.
const _wideClearance = 0.2 * AcsStyle.bondLength;

/// Of the [candidates] for [arrow]'s curve, the clearest: the one running
/// through the fewest labels and bonds, then turning the least
/// ([_Candidate.turning]), then the one fewer atoms and bonds crowd,
/// leaving out the atoms the arrow is anchored at, or with both as clear,
/// the one whose middle lies further from the middle of its structures;
/// with [other], the clearest of the other groups. With [widen], where
/// every candidate runs through something, the least widened of them that
/// loops clear instead. Candidates as clear as each other keep the first,
/// as round a symmetric structure, rather than rounding errors picking
/// one, which change as the structure is dragged. [id] is the arrow's own
/// in [document], if it's there yet.
_Shape? _clearest(
  Document document,
  Arrow arrow,
  List<_Candidate> candidates,
  LabelMetrics metrics, {
  required bool other,
  bool widen = false,
  List<_Sampled> arrows = const [],
  int? id,
}) {
  final molecule = document.molecule;
  final parts = [?arrow.tailPart, ?arrow.headPart];
  final own = {for (final part in parts) ..._atomsOf(molecule, part)};
  final atAtoms = {
    for (final part in parts)
      if (part.kind == ArrowPartKind.atom) part.atomId!,
  };
  final drawn = _drawnOf(molecule, metrics);
  // Texts count as labels do, so an arrow onto a reagent written on an
  // arrow comes in clear of the + before it.
  final texts = _textBoxes.of(document.texts, metrics, () => [
    for (final MapEntry(key: id, value: text) in document.texts.entries)
      if (metrics.textBox(id, text) case (final topLeft, final bottomRight))
        (topLeft: topLeft, bottomRight: bottomRight),
  ]);
  final structure = <int>{};
  for (final id in own) {
    if (molecule.atoms.containsKey(id) && !structure.contains(id)) {
      structure.addAll(structureOf(molecule, id));
    }
  }
  final centre = structure.isEmpty
      ? null
      : structure
                .map((id) => modelToPage(molecule.atoms[id]!.position))
                .reduce((a, b) => a + b) *
            (1 / structure.length);

  const halfLine = AcsStyle.lineWidth / 2;
  const lineReach = halfLine + _crossingMargin;
  // Other arrows are sampled a step apart, so half a step more keeps a
  // curve crossing between two samples from slipping through.
  const arrowReach = halfLine + _crossingMargin + _sampleStep / 2;

  // What the curves are judged against, as far as it reaches into
  // [within]. A curve widened to loop round a structure keeps well
  // clear of what it goes round ([_Surroundings.aroundBoxes] and
  // [_Surroundings.aroundLines]), other than the atoms it's anchored at
  // and their bonds, which it starts and ends by.
  _Surroundings surroundings(_Region within) {
    Box grown(Box box, double by) => (
      topLeft: box.topLeft - Point2(by, by),
      bottomRight: box.bottomRight + Point2(by, by),
    );
    final found = _Surroundings();
    final atomsNear = drawn.atomsNear(within);
    final bondsNear = drawn.bondsNear(within);
    for (final i in atomsNear) {
      final id = drawn.atoms[i];
      if (atAtoms.contains(id)) continue;
      final box = drawn.boxes[i];
      final isOwn = own.contains(id);
      final margin = isOwn ? _ownMargin : _crossingMargin;
      if (within.reachesBox(box, margin)) found.boxes.add(grown(box, margin));
      if (widen && !isOwn && within.reachesBox(box, _wideClearance)) {
        found.aroundBoxes.add(grown(box, _wideClearance));
      }
    }
    for (final box in texts) {
      if (within.reachesBox(box, _crossingMargin)) {
        found.boxes.add(grown(box, _crossingMargin));
      }
      if (widen && within.reachesBox(box, _wideClearance)) {
        found.aroundBoxes.add(grown(box, _wideClearance));
      }
    }
    for (final i in bondsNear) {
      final (begin, end) = drawn.bonds[i];
      final line = drawn.lines[i];
      if (within.reachesLine(line, lineReach)) found.lines.add(line);
      if (widen &&
          !own.contains(begin) &&
          !own.contains(end) &&
          !atAtoms.contains(begin) &&
          !atAtoms.contains(end) &&
          within.reachesLine(line, _wideClearance)) {
        found.aroundLines.add(line);
      }
    }
    const crowding = AnchoredArrowLayout.crowding;
    for (final i in atomsNear) {
      if (own.contains(drawn.atoms[i])) continue;
      final place = drawn.places[i];
      if (within.reachesPoint(place, crowding)) found.crowders.add(place);
    }
    for (final i in bondsNear) {
      final (begin, end) = drawn.bonds[i];
      if (own.contains(begin) && own.contains(end)) continue;
      final middle = drawn.middles[i];
      if (within.reachesPoint(middle, crowding)) found.crowders.add(middle);
    }
    for (final sampled in arrows) {
      if (!within.reachesRegion(
        sampled.bounds,
        arrowReach + sampled.reach + 1e-9,
      )) {
        continue;
      }
      for (final (i, at) in sampled.points.indexed) {
        final radius = sampled.radii[i];
        if (within.reachesPoint(at, arrowReach + radius + 1e-9)) {
          found.arrows.add((at: at, radius: radius));
        }
      }
    }
    return found;
  }

  // How far a candidate's tangents reach at [step]: its own for 0, then
  // each of [_wideReaches].
  double reachAt(int step, double own) =>
      step == 0 ? own : _wideReaches[step - 1];

  // A candidate with its tangents reaching as far as at [tailStep] and
  // [headStep], where that's further than its own.
  _Shape widened(_Shape shape, int tailStep, int headStep) {
    final length = shape.tail.distanceTo(shape.head);
    final ownTail =
        (shape.tailReach ?? defaultArrowReach(shape.tailAngle)) * length;
    final ownHead =
        (shape.headReach ?? defaultArrowReach(shape.headAngle)) * length;
    final tailReach = reachAt(tailStep, ownTail);
    final headReach = reachAt(headStep, ownHead);
    return (
      tail: shape.tail,
      head: shape.head,
      tailAngle: shape.tailAngle,
      headAngle: shape.headAngle,
      tailReach: math.max(tailReach, ownTail) / length,
      headReach: math.max(headReach, ownHead) / length,
    );
  }

  // Shaping an arrow again where nothing near it has changed, as for all
  // the others while one structure is dragged, gives the curve it got
  // before: the same candidates judged against the same surroundings,
  // within the box all the curves tried then ran in. Moved as a whole,
  // arrow and surroundings alike, as when a selection is dragged, it's the
  // same again, so what's kept is which candidate won and how far it was
  // widened, and the curve is made from this call's candidate. Each arrow
  // keeps its own, by its [id], as the steps of a scheme are often the
  // same but for what's around them.
  final origin = candidates
      .map((candidate) => candidate.shape?.tail)
      .nonNulls
      .firstOrNull;
  final key = Object.hash(
    id,
    _Clearing.hashOf(candidates, origin, other: other, widen: widen),
  );
  if (keepsClearedCurves && origin != null) {
    if (_clearings[key] case final kept?) {
      final moved = origin - kept.origin;
      if (kept.isFor(candidates, centre, moved, other: other, widen: widen) &&
          kept.surroundings.sameAs(
            surroundings(kept.reached.movedBy(moved)),
            moved,
          )) {
        final winner = kept.winner;
        if (winner == null) return null;
        final shape = candidates[winner.index].shape!;
        return switch (winner.steps) {
          null => shape,
          (final tailStep, final headStep) => widened(
            shape,
            tailStep,
            headStep,
          ),
        };
      }
    }
  }
  // Every curve lies among its ends and the ends of its tangents, so
  // nothing further from the candidates' ends than their longest tangent
  // can count, which leaves most of a large drawing out from the start.
  final within = _Region();
  var longest = widen ? _wideReaches.reduce(math.max) : 0.0;
  for (final candidate in candidates) {
    if (candidate.shape case final shape?) {
      within
        ..add(shape.tail)
        ..add(shape.head);
      final length = shape.tail.distanceTo(shape.head);
      longest = math.max(
        longest,
        math.max(
              shape.tailReach ?? defaultArrowReach(shape.tailAngle),
              shape.headReach ?? defaultArrowReach(shape.headAngle),
            ) *
            length,
      );
    }
  }
  final all = surroundings(within.grownBy(longest + 1e-6));
  final reached = _Region();
  _Shape? keeping(_Scored? best) {
    if (origin != null) {
      if (_clearings.length >= _Clearing.most) _clearings.clear();
      _clearings[key] = _Clearing(
        candidates,
        centre,
        origin,
        other: other,
        widen: widen,
        reached: reached,
        surroundings: surroundings(reached),
        winner: best == null ? null : (index: best.index, steps: best.steps),
      );
    }
    return best?.candidate.shape;
  }

  // A widened curve counts only where it runs clear, so [wide] stops at
  // its first crossing, with no crowding worked out.
  (int, double) scored(_Shape shape, {bool wide = false}) {
    final path = ArrowPath.between(
      shape.tail,
      shape.head,
      tailAngle: shape.tailAngle,
      headAngle: shape.headAngle,
      tailReach: shape.tailReach,
      headReach: shape.headReach,
    );
    // Sampled the same from either end, so an arrow and its reverse score
    // the same.
    final steps = _stepsAlong(path.length);
    // Only what lies within reach of the box round the curve's ends and
    // its tangents' ends, which it runs among, can count, which leaves
    // out most of what's around before each point is tested.
    final region = _Region();
    path.controls.forEach(region.add);
    reached.include(region);
    final boxes = all.boxes.where(region.reachesBox).toList();
    final lines = [
      for (final line in all.lines)
        if (region.reachesLine(line, lineReach)) line,
    ];
    final arrowsNear = [
      for (final arrow in all.arrows)
        if (region.reachesPoint(arrow.at, arrowReach + arrow.radius + 1e-9))
          arrow,
    ];
    final aroundBoxes = wide
        ? all.aroundBoxes.where(region.reachesBox).toList()
        : const <Box>[];
    final aroundLines = wide
        ? [
            for (final line in all.aroundLines)
              if (region.reachesLine(line, _wideClearance)) line,
          ]
        : const <(Point2, Point2)>[];
    final crowders = [
      for (final crowder in all.crowders)
        if (region.reachesPoint(crowder, AnchoredArrowLayout.crowding))
          crowder,
    ];

    bool through(Point2 point) {
      if (_inAny(boxes, point) || _nearAny(lines, point, lineReach)) {
        return true;
      }
      for (final (:at, :radius) in arrowsNear) {
        if (point.distanceTo(at) <
            halfLine + radius + _crossingMargin + _sampleStep / 2) {
          return true;
        }
      }
      return false;
    }

    bool near(Point2 point) =>
        _inAny(aroundBoxes, point) ||
        _nearAny(aroundLines, point, _wideClearance);

    var crossings = 0;
    var crowding = 0.0;
    for (var i = 0; i <= steps; i++) {
      final s = path.length * i / steps;
      final point = path.at(s);
      if (s >= _endClearance &&
          path.length - s >= _endClearance &&
          (through(point) || wide && near(point))) {
        if (wide) return (1, 0);
        crossings++;
      }
      for (final crowder in crowders) {
        final near = AnchoredArrowLayout.crowding - point.distanceTo(crowder);
        if (near > 0) crowding += near * near;
      }
    }
    // A little for bulging towards the middle of the structures, so with
    // nothing in the way it bulges away from them.
    if (centre != null) crowding -= 1e-3 * path.middle.distanceTo(centre);
    return (crossings, crowding);
  }

  final scores = <_Scored>[
    for (final (index, candidate) in candidates.indexed)
      if (candidate.shape case final shape?)
        (
          candidate: candidate,
          score: scored(shape),
          widening: 0.0,
          index: index,
          steps: null,
        ),
  ];
  bool clearer(_Scored a, _Scored b) {
    final (aCrossings, aCrowding) = a.score;
    final (bCrossings, bCrowding) = b.score;
    if (aCrossings != bCrossings) return aCrossings < bCrossings;
    if ((a.widening - b.widening).abs() > 1e-9) {
      return a.widening < b.widening;
    }
    if (a.candidate.turning != b.candidate.turning) {
      return a.candidate.turning < b.candidate.turning;
    }
    return aCrowding < bCrowding - 1e-9;
  }

  _Scored? clearestOf(Iterable<_Scored> entries) {
    _Scored? best;
    for (final entry in entries) {
      if (best == null || clearer(entry, best)) best = entry;
    }
    return best;
  }

  var best = clearestOf(scores);
  if (best == null) return keeping(null);
  // Where every curve runs through something, such as from a lone pair
  // facing away from where the electrons go, across its own structure,
  // the same ways with longer tangents may loop round it; only those that
  // run clear are kept, the least widened first.
  if (widen && best.score.$1 > 0) {
    final wide = <_Scored>[];
    // The clearest of [wide] so far, as [clearestOf] finds it.
    _Scored? leastWide;
    bool lessWide(double widening, _Scored than) =>
        (widening - than.widening).abs() <= 1e-9 ||
        widening < than.widening;
    for (final entry in [...scores]) {
      final shape = entry.candidate.shape!;
      final length = shape.tail.distanceTo(shape.head);
      if (length < 1e-9) continue;
      final ownTail =
          (shape.tailReach ?? defaultArrowReach(shape.tailAngle)) * length;
      final ownHead =
          (shape.headReach ?? defaultArrowReach(shape.headAngle)) * length;
      for (var tailStep = 0; tailStep <= _wideReaches.length; tailStep++) {
        for (var headStep = 0; headStep <= _wideReaches.length; headStep++) {
          final tailReach = reachAt(tailStep, ownTail);
          final headReach = reachAt(headStep, ownHead);
          if (tailReach <= ownTail && headReach <= ownHead) continue;
          final widening =
              math.max(tailReach - ownTail, 0.0) +
              math.max(headReach - ownHead, 0.0);
          // One widened this much more than the clearest so far can't
          // take its place, so it needn't be tried. With [other], the
          // other groups' curves are all needed.
          if (!other && leastWide != null && !lessWide(widening, leastWide)) {
            continue;
          }
          final wider = widened(shape, tailStep, headStep);
          final score = scored(wider, wide: true);
          if (score.$1 > 0) continue;
          wide.add((
            candidate: (
              shape: wider,
              group: entry.candidate.group,
              turning: entry.candidate.turning,
            ),
            score: score,
            widening: widening,
            index: entry.index,
            steps: (tailStep, headStep),
          ));
          if (leastWide == null || clearer(wide.last, leastWide)) {
            leastWide = wide.last;
          }
        }
      }
    }
    scores.addAll(wide);
    best = leastWide ?? best;
  }
  if (other) {
    final group = best.candidate.group;
    best =
        clearestOf(scores.where((entry) => entry.candidate.group != group)) ??
        best;
  }
  return keeping(best);
}

/// Whether [_clearest] gives the curve it found before where nothing has
/// changed. Tests turn it off to check that it finds the same either way.
var keepsClearedCurves = true;

final _clearings = <int, _Clearing>{};

/// What [_clearest] judges curves against, in the order it goes through
/// them: label and text boxes and bond lines to run through, each grown by
/// its margin, those a widened curve keeps clear of, the points that crowd
/// a curve, and points along other arrows.
final class _Surroundings {
  final boxes = <Box>[];
  final lines = <(Point2, Point2)>[];
  final aroundBoxes = <Box>[];
  final aroundLines = <(Point2, Point2)>[];
  final crowders = <Point2>[];
  final arrows = <({Point2 at, double radius})>[];

  /// Whether [moved] is this, everything [by] further on.
  bool sameAs(_Surroundings moved, Point2 by) {
    bool boxes(List<Box> a, List<Box> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_movedBy(a[i].topLeft, b[i].topLeft, by) ||
            !_movedBy(a[i].bottomRight, b[i].bottomRight, by)) {
          return false;
        }
      }
      return true;
    }

    bool lines(List<(Point2, Point2)> a, List<(Point2, Point2)> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_movedBy(a[i].$1, b[i].$1, by) ||
            !_movedBy(a[i].$2, b[i].$2, by)) {
          return false;
        }
      }
      return true;
    }

    if (crowders.length != moved.crowders.length ||
        arrows.length != moved.arrows.length) {
      return false;
    }
    for (var i = 0; i < crowders.length; i++) {
      if (!_movedBy(crowders[i], moved.crowders[i], by)) return false;
    }
    for (var i = 0; i < arrows.length; i++) {
      if (!_movedBy(arrows[i].at, moved.arrows[i].at, by) ||
          arrows[i].radius != moved.arrows[i].radius) {
        return false;
      }
    }
    return boxes(this.boxes, moved.boxes) &&
        lines(this.lines, moved.lines) &&
        boxes(aroundBoxes, moved.aroundBoxes) &&
        lines(aroundLines, moved.aroundLines);
  }
}

/// How far two numbers may differ and still count as the same, in points,
/// radians or shares: far more than sums round by when a drawing moves,
/// and far less than anything drawn.
const _sameWithin = 1e-9;

bool _same(double? a, double? b) =>
    a == null ? b == null : b != null && (a - b).abs() <= _sameWithin;

/// Whether [moved] is [point], [by] further on.
bool _movedBy(Point2? point, Point2? moved, Point2 by) => point == null
    ? moved == null
    : moved != null &&
          _same(point.x + by.x, moved.x) &&
          _same(point.y + by.y, moved.y);

/// What [_clearest] found, with all it found it from: the candidates, the
/// middle of the arrow's structures, the box every curve it tried lay in
/// ([reached]) and the [surroundings] reaching into that box, all placed
/// by the first candidate's tail ([origin]). Nothing further away was
/// looked at, so the same again gives the same.
final class _Clearing {
  _Clearing(
    this.candidates,
    this.centre,
    this.origin, {
    required this.other,
    required this.widen,
    required this.reached,
    required this.surroundings,
    required this.winner,
  });

  /// How many are kept before they're dropped to start afresh, as dragging
  /// a structure leaves one behind for each of its arrows with every step.
  static const most = 4096;

  final List<_Candidate> candidates;
  final Point2? centre;
  final Point2 origin;
  final bool other;
  final bool widen;
  final _Region reached;
  final _Surroundings surroundings;

  /// Which candidate won, and the steps its tangents were made to reach
  /// to if it was widened ([_Scored.steps]), or null where there was none.
  final ({int index, (int, int)? steps})? winner;

  /// The same for candidates that are the same but for where they are, as
  /// far as rounding allows: numbers are rounded to a millionth, so two a
  /// hair apart on either side of a step differ, and are worked out
  /// afresh.
  static int hashOf(
    List<_Candidate> candidates,
    Point2? origin, {
    required bool other,
    required bool widen,
  }) {
    int rounded(double? value) => value == null ? -1 : (value * 1e6).round();
    return Object.hashAll([
      other,
      widen,
      for (final candidate in candidates) ...[
        candidate.group,
        candidate.turning,
        if (candidate.shape case final shape?) ...[
          rounded(shape.tail.x - origin!.x),
          rounded(shape.tail.y - origin.y),
          rounded(shape.head.x - origin.x),
          rounded(shape.head.y - origin.y),
          rounded(shape.tailAngle),
          rounded(shape.headAngle),
          rounded(shape.tailReach),
          rounded(shape.headReach),
        ],
      ],
    ]);
  }

  /// Whether [candidates] and [centre] are those this was found from,
  /// [moved] further on.
  bool isFor(
    List<_Candidate> candidates,
    Point2? centre,
    Point2 moved, {
    required bool other,
    required bool widen,
  }) {
    if (other != this.other ||
        widen != this.widen ||
        candidates.length != this.candidates.length ||
        !_movedBy(this.centre, centre, moved)) {
      return false;
    }
    for (final (i, candidate) in candidates.indexed) {
      final kept = this.candidates[i];
      if (candidate.group != kept.group || candidate.turning != kept.turning) {
        return false;
      }
      final (shape, keptShape) = (candidate.shape, kept.shape);
      if (shape == null || keptShape == null) {
        if (shape != null || keptShape != null) return false;
        continue;
      }
      if (!_movedBy(keptShape.tail, shape.tail, moved) ||
          !_movedBy(keptShape.head, shape.head, moved) ||
          !_same(keptShape.tailAngle, shape.tailAngle) ||
          !_same(keptShape.headAngle, shape.headAngle) ||
          !_same(keptShape.tailReach, shape.tailReach) ||
          !_same(keptShape.headReach, shape.headReach)) {
        return false;
      }
    }
    return true;
  }
}

final _textBoxes = LayoutCache<Map<int, TextItem>, LabelMetrics, List<Box>>();

/// A candidate with its crossings of labels and bonds and its crowding,
/// and how much longer, in points, its tangents reach than ChemKova's own
/// for its ways; which of the candidates it is, or was widened from, and
/// to which steps of [_wideReaches] its tangents were made to reach then,
/// counted from 1, with 0 for its own reach.
typedef _Scored = ({
  _Candidate candidate,
  (int, double) score,
  double widening,
  int index,
  (int, int)? steps,
});

/// How far the tangents of an arrow running through something may reach
/// instead, in points, so it loops round what's in the way.
const _wideReaches = [
  1.5 * AcsStyle.bondLength,
  2 * AcsStyle.bondLength,
  3 * AcsStyle.bondLength,
  4 * AcsStyle.bondLength,
];

/// A way an end may leave or arrive, as the direction it travels on the
/// page there.
final class _EndWay {
  /// Its part's own way: along an electron pair or radical electron, or
  /// square to a bond or to the line a new bond forms along, either way.
  const _EndWay.fixed(Point2 this.fixed)
    : straight = false,
      bendSign = 0,
      mirrored = false;

  /// Straight along the line between the ends, put level or upright when
  /// within [AnchoredArrowLayout.axisSnap] of it, for an end at an atom,
  /// so the head points right into it.
  const _EndWay.straight()
    : fixed = null,
      straight = true,
      bendSign = 0,
      mirrored = false;

  /// Turned half [AnchoredArrowLayout.bend] from that line, to make a C
  /// with the other end's way ([bendSign] 1) or an S (−1).
  const _EndWay.bent(this.bendSign)
    : fixed = null,
      straight = false,
      mirrored = false;

  /// Mirroring the other end's angle, which makes the curve an arc.
  const _EndWay.mirrored()
    : fixed = null,
      straight = false,
      bendSign = 0,
      mirrored = true;

  final Point2? fixed;
  final bool straight;
  final int bendSign;
  final bool mirrored;

  /// The angle from [d], the line between the ends, clockwise on the page,
  /// given the [other] end's angle where this one follows from it.
  double angleOn(Point2 d, double other) {
    if (fixed case final way?) return _clamped(_signedAngle(d, way));
    if (straight) {
      final way = _onAxis(d, within: AnchoredArrowLayout.axisSnap) ?? d;
      return _signedAngle(d, way);
    }
    if (mirrored) return -other;
    final otherSign = other < 0 ? -1 : 1;
    return -otherSign * bendSign * AnchoredArrowLayout.bend / 2;
  }
}

/// The ways an end without one of its own may go, at an atom or a charge
/// ([part]) or at nothing: straight into an atom, else bent into a C with
/// the other end, an S, or an arc.
List<_EndWay> _freeWays(ArrowPart? part) => [
  if (part?.kind == ArrowPartKind.atom) const _EndWay.straight(),
  const _EndWay.bent(1),
  const _EndWay.bent(-1),
  const _EndWay.mirrored(),
];

/// How far the tangent of an end going [way], at [angle] from the line
/// between the ends, [length] long, reaches, in points. A straight end
/// reaches [AnchoredArrowLayout.straightReach], or the third of the line
/// that keeps a straight arrow straight when that's longer, within
/// [AnchoredArrowLayout.maxReach] and well short of the other end. Any
/// other reaches as far as makes an arc, within [maxReach], shrinking from
/// there to [AnchoredArrowLayout.hookReach] as it turns from square to the
/// line to [AnchoredArrowLayout.hookTurn] from it, so it hooks round close
/// to its end, and growing back to [maxReach] as it turns on to a half
/// turn, where the curve doubles back and needs the room.
double _reachOf(_EndWay way, double angle, double length) {
  if (way.straight) {
    return math.min(
      math.max(length / 3, AnchoredArrowLayout.straightReach),
      math.min(AnchoredArrowLayout.maxReach, 0.6 * length),
    );
  }
  const square = math.pi / 2;
  final turn = angle.abs();
  final arc = math.min(
    defaultArrowReach(math.min(turn, square)) * length,
    AnchoredArrowLayout.maxReach,
  );
  if (turn <= square) return arc;
  const hookTurn = AnchoredArrowLayout.hookTurn;
  final hook = math.min(AnchoredArrowLayout.hookReach, arc);
  if (turn <= hookTurn) {
    return arc + (hook - arc) * ((turn - square) / (hookTurn - square));
  }
  final back = (turn - hookTurn) / (math.pi - hookTurn);
  return hook + (AnchoredArrowLayout.maxReach - hook) * back;
}

/// [reach], an end's tangent in points, lengthened towards
/// [AnchoredArrowLayout.uTurnReach] as the other end, at [otherAngle] from
/// the line between the ends, turns back beyond [AnchoredArrowLayout.uTurn]
/// towards a half turn, which makes the curve a U-turn as wide as this
/// tangent reaches.
double _uTurnReach(double reach, double otherAngle) {
  const uTurn = AnchoredArrowLayout.uTurn;
  final back = ((otherAngle.abs() - uTurn) / (math.pi - uTurn)).clamp(
    0.0,
    1.0,
  );
  return math.max(
    reach,
    reach + (AnchoredArrowLayout.uTurnReach - reach) * back,
  );
}

/// Where an end leaving or arriving at [atomId], at [centre], along [out]
/// sits when [out] runs through one of its electron pairs, radical
/// electrons or its charge, within the head's half width, which the head
/// would cover otherwise: beyond the mark, as an end anchored to it sits,
/// with [way] the mark's direction for the arrow to leave or arrive along,
/// so a head onto a radical's atom from its dot's side points into the dot;
/// or [AnchoredArrowLayout.markGap] clear of the charge. Null when [out]
/// misses them.
_End? _beyondMark(
  Document document,
  int atomId,
  Point2 centre,
  Point2 out,
  LabelMetrics metrics,
) {
  final marks = marksOf(document.molecule, atomId, metrics);
  const headHalf = ArrowLayout.headHalfWidth * ArrowLayout.mechanismHeadScale;
  bool through(Point2 topLeft, Point2 bottomRight) {
    final middle = (topLeft + bottomRight) * 0.5;
    final m = middle - centre;
    if (m.dot(out) <= 0) return false;
    final half =
        math.max(bottomRight.x - topLeft.x, bottomRight.y - topLeft.y) / 2;
    return out.cross(m).abs() < half + headHalf;
  }

  if (marks.marks != null) {
    for (final shape in _markShapesOf(document.molecule, atomId, metrics)) {
      if (through(shape.topLeft, shape.bottomRight)) {
        final way = unitAt(shape.direction);
        return (
          at: shape.centre + way * AnchoredArrowLayout.markGap,
          way: way,
        );
      }
    }
  }
  if (marks.charge case final charge?) {
    final shape = chargeShape(charge, metrics.widthOf);
    if (through(shape.topLeft, shape.bottomRight)) {
      return (
        at: _beyondCharge(document, atomId, shape.centre, out, metrics),
        way: null,
      );
    }
  }
  return null;
}

/// [d] turned [angle] radians clockwise on the page.
Point2 _turned(Point2 d, double angle) => unitAt(d.angle + angle);

/// From [a] to [b], clockwise on the page, between −π and π.
double _signedAngle(Point2 a, Point2 b) =>
    math.atan2(a.cross(b), a.dot(b));

double _clamped(double angle) =>
    angle.clamp(-maxAnchoredArrowAngle, maxAnchoredArrowAngle);

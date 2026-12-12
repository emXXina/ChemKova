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

  /// How far a curve shaped by ChemKova turns from tail to head, as
  /// mechanism arrows are drawn, unless an end leaves an electron pair or
  /// radical electron along its direction.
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

  /// How far at least a curve shaped by ChemKova bulges out from the line
  /// between its ends, so a short one loops out far enough to be seen and
  /// to leave room for its handles.
  static const minBulge = 0.45 * AcsStyle.bondLength;

  /// Atoms and bonds' middles closer than this to a curve crowd it, so
  /// ChemKova curves it the other way where that's clearer.
  static const crowding = 0.5 * AcsStyle.bondLength;

  /// How far from the part it starts at a mechanism arrow placed with A
  /// puts its free head.
  static const newArrowReach = 1.2 * AcsStyle.bondLength;

  /// How far a mechanism arrow placed with A from an electron pair, radical
  /// electron or charge turns from the way out of the mark, so it curves.
  static const newArrowTurn = math.pi / 3;
}

/// A mechanism arrow from [tail], a bond, electron pair, radical electron
/// or charge, for the A key: a fishhook from a radical's electron, which
/// moves alone, or else a full-headed arrow, its head free
/// [AnchoredArrowLayout.newArrowReach] from the part, out from a mark
/// turned by [AnchoredArrowLayout.newArrowTurn] or square to a bond, to
/// the side where atoms and bonds leave it more room, so it can be dragged
/// on to where the electrons go. Null when the part is gone.
Arrow? mechanismArrowFrom(
  Document document,
  ArrowPart tail,
  LabelMetrics metrics,
) {
  final spot = _spotOf(document, tail, metrics);
  if (spot == null) return null;
  final molecule = document.molecule;
  final List<Point2> ways;
  if (tail.kind == ArrowPartKind.bond) {
    final bond = molecule.bonds[tail.bondId]!;
    final along =
        modelToPage(molecule.atoms[bond.end]!.position) -
        modelToPage(molecule.atoms[bond.begin]!.position);
    if (along.length == 0) return null;
    final normal = along.unit.perpendicular;
    ways = [normal, normal * -1];
  } else {
    final out = spot.out ?? const Point2(1, -1).unit;
    const turn = AnchoredArrowLayout.newArrowTurn;
    ways = [_turned(out, turn), _turned(out, -turn)];
  }
  final obstacles = [
    for (final atom in molecule.atoms.values) modelToPage(atom.position),
    for (final bond in molecule.bonds.values)
      modelToPage(
        (molecule.atoms[bond.begin]!.position +
                molecule.atoms[bond.end]!.position) *
            0.5,
      ),
  ];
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

/// Where [part] is in [document] on the page, and for an electron pair,
/// radical electron or charge the way out from its atom to it, or null
/// when it's gone.
({Point2 at, Point2? out})? _spotOf(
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
      final marks = marksOf(molecule, part.atomId!, metrics).marks;
      if (marks == null) return null;
      final shapes = electronMarkShapes(marks, metrics.widthOf);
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
/// atom, where a bond would form. Electrons arrive at an atom, so a head
/// dropped on a mark or a charge anchors to its atom. Atoms in [skipped],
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
      consider(
        head ? ArrowPart.atom(id) : ArrowPart.charge(id),
        toBox(shape.topLeft, shape.bottomRight),
      );
    }
    if (marks == null) continue;
    for (final (index, shape)
        in electronMarkShapes(marks, metrics.widthOf).indexed) {
      consider(
        head ? ArrowPart.atom(id) : ArrowPart.electron(id, index),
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
Document laidOutAnchoredArrows(Document document, LabelMetrics metrics) {
  var result = document;
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    if (!arrow.isAnchored) continue;
    final shaped = anchoredShape(document, arrow, metrics);
    if (shaped == null ||
        (modelToPage(shaped.tail).distanceTo(modelToPage(arrow.tail)) <
                1e-9 &&
            modelToPage(shaped.head).distanceTo(modelToPage(arrow.head)) <
                1e-9 &&
            (shaped.tailAngle - arrow.tailAngle).abs() < 1e-12 &&
            (shaped.headAngle - arrow.headAngle).abs() < 1e-12 &&
            shaped.tailReach == arrow.tailReach &&
            shaped.headReach == arrow.headReach)) {
      continue;
    }
    result = result.replaceArrow(id, shaped);
  }
  return result;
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
/// electron pair or radical electron, arriving along its direction, as a
/// reversed arrow from one does; or just clear of a charge. A curve
/// leaving or arriving at an electron pair or radical electron is the arc
/// that mark's direction gives, as the electrons leave the atom that way;
/// a charge has no such direction, as it only sits where there's room.
/// Otherwise it turns by [AnchoredArrowLayout.bend], or
/// more to bulge out at least [AnchoredArrowLayout.minBulge], the way
/// [Arrow.otherSide] doesn't pick if it's set, or else the
/// way that keeps it clearer of other atoms and bonds, or else bulges away
/// from the middle of its structures.
Arrow? anchoredShape(
  Document document,
  Arrow arrow,
  LabelMetrics metrics, {
  bool turned = true,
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
  final fixedOut = switch (tailPart?.kind) {
    ArrowPartKind.electron => tailSpot?.out,
    _ => null,
  };
  // A head at an electron mark, as a reversed arrow from one has, arrives
  // along the mark's direction, as a tail leaves it.
  final fixedIn = switch (headPart?.kind) {
    ArrowPartKind.electron => headSpot?.out,
    _ => null,
  };

  _Shape? shape(double side) {
    var tail = tailSpot?.at ?? joinedTail?.middle ?? oldTail;
    var head = headSpot?.at ?? joinedHead?.middle ?? oldHead;
    var (tailAngle, headAngle) = (0.0, 0.0);
    // The ends depend on the way the curve leaves and arrives, which
    // depends on the line between them, so rounds go on until the ends
    // stay put, and the angles match the line between them as placed.
    for (var i = 0; i < _settleRounds; i++) {
      final chord = head - tail;
      if (chord.length < 1e-9) return null;
      final d = chord.unit;
      if (fixedOut != null || fixedIn != null) {
        tailAngle = fixedOut == null
            ? -_clamped(_signedAngle(d, fixedIn! * -1))
            : _clamped(_signedAngle(d, fixedOut));
        headAngle = fixedIn == null
            ? -tailAngle
            : _clamped(_signedAngle(d, fixedIn * -1));
      } else {
        // Short ones, such as a C=O breaking onto its oxygen, loop out far
        // enough to be seen and shaped, round the atom.
        final bend = math.min(
          2 * maxArrowAngle,
          math.max(
            AnchoredArrowLayout.bend,
            4 *
                math.atan(
                  2 * AnchoredArrowLayout.minBulge / chord.length,
                ),
          ),
        );
        tailAngle = -side * bend / 2;
        headAngle = side * bend / 2;
      }
      final placedTail = tailSpot == null
          ? null
          : _tailAt(
              document,
              tailPart!,
              tailSpot,
              _turned(d, tailAngle),
              metrics,
            );
      final placedHead = headSpot == null
          ? null
          : _headAt(
              document,
              headPart!,
              headSpot,
              _turned(d, headAngle),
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
      final settled = _settledAt(tail, tailAt) && _settledAt(head, headAt);
      (tail, head) = (tailAt, headAt);
      if (settled) break;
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

  final own = {
    if (tailPart != null) ..._atomsOf(molecule, tailPart),
    if (headPart != null) ..._atomsOf(molecule, headPart),
  };
  // A bond breaking onto one of its own atoms, such as a C=O onto its
  // oxygen, is drawn leaving the bond's side and arriving at the atom from
  // that side.
  final ontoOwnAtom =
      tailPart?.kind == ArrowPartKind.bond &&
      headPart?.kind == ArrowPartKind.atom &&
      tailSpot != null &&
      headSpot != null &&
      _atomsOf(molecule, tailPart!).contains(headPart!.atomId);
  _Shape? onto(double side) => _ontoOwnAtom(
    document,
    tailPart!,
    headPart!.atomId!,
    tailSpot!.at,
    side,
    metrics,
  );
  final shaped = ontoOwnAtom
      ? _clearer(molecule, own, onto(1), onto(-1), other: arrow.otherSide)
      : fixedOut != null || fixedIn != null
      ? shape(1)
      : _clearer(
          molecule,
          own,
          shape(1),
          shape(-1),
          other: arrow.otherSide,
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
        tailAt = _tailAt(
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
        headAt = _headAt(
          document,
          headPart!,
          headSpot,
          arriving,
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
    final whole = defaultArrowReach(ownAngle) * ownChord;
    if (own == null &&
        whole <= AnchoredArrowLayout.maxReach &&
        stretch == 1 &&
        ownAngle.abs() == angle.abs() &&
        chord == ownChord) {
      return null;
    }
    final length = own != null
        ? own * ownChord
        : math.min(whole, AnchoredArrowLayout.maxReach);
    return length * stretch / chord;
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

/// [arrow], anchored to parts of [document]'s structures, with the tangent
/// at its [tail] or else its head turned and stretched from ChemKova's own
/// curve ([Arrow.tailTurn] and [Arrow.tailStretch], or the head's) so the
/// shaping handle at the far end of that tangent follows [target] on the
/// page, both ends staying at their parts. The handle turns about what the
/// end sits on ([_focusOf]), as the end moves round it to where the
/// tangent now leaves or arrives, so the way from there to [target], or
/// back from [target] for a head, is the way the tangent points, and the
/// end lands on it. With [snaps], that way snaps at a bond, a new bond or
/// an electron mark to the part's own way ([_alongPart]), the one that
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
}) {
  final own = anchoredShape(document, arrow, metrics, turned: false);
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
    final hasOwnWay = switch (part?.kind) {
      ArrowPartKind.bond ||
      ArrowPartKind.newBond ||
      ArrowPartKind.electron => true,
      _ => false,
    };
    final snapped = hasOwnWay
        ? _alongPart(document, part!, spot, way, tail: tail)
        : _onAxis(way);
    if (snapped != null) {
      way = snapped;
    } else {
      ownSnap = ArrowSnapping.arc;
    }
  }
  final toOwn = _signedAngle(way, ownWay).abs() < ownSnap;
  if (toOwn) way = ownWay;
  var placed = anchoredShape(document, lastShaped ?? arrow, metrics) ?? arrow;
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
    final turn = toOwn ? 0.0 : -_signedAngle(ownWay, way);
    shaped = tail
        ? arrow.copyWith(tailTurn: turn)
        : arrow.copyWith(headTurn: turn);
    if (lastTurn != null && (turn - lastTurn).abs() < 1e-9) break;
    lastTurn = turn;
    placed = anchoredShape(document, shaped, metrics) ?? shaped;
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
  ({Point2 at, Point2? out}) spot,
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

/// [way], the way a tangent at an end anchored to [part], at [spot], points
/// on the page, snapped to the part's own way when within
/// [ArrowSnapping.part] of it, or else null: square to a bond, either way,
/// as electrons leave and arrive at a bond's middle, square to the line
/// between the two atoms a new bond forms between, which is the bond's
/// direction once it's there, or along an electron pair or radical
/// electron, out from the atom for a [tail] and into the mark for a head,
/// as the electrons leave the atom that way. Level or upright means nothing
/// beside a slanted bond, so these ends snap to nothing else.
Point2? _alongPart(
  Document document,
  ArrowPart part,
  ({Point2 at, Point2? out})? spot,
  Point2 way, {
  required bool tail,
}) {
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

  final List<Point2> ways;
  switch (part.kind) {
    case ArrowPartKind.bond:
      final bond = molecule.bonds[part.bondId];
      if (bond == null) return null;
      final square = squareTo(atom(bond.begin), atom(bond.end));
      if (square == null) return null;
      ways = square;
    case ArrowPartKind.newBond:
      final square = squareTo(atom(part.atomId), atom(part.otherAtomId));
      if (square == null) return null;
      ways = square;
    case ArrowPartKind.electron:
      final out = spot?.out;
      if (out == null) return null;
      ways = [tail ? out : out * -1];
    default:
      return null;
  }
  for (final own in ways) {
    if (_signedAngle(way, own).abs() < ArrowSnapping.part) return own;
  }
  return null;
}

/// [way] turned onto the nearest of level and upright on the page, if it's
/// within [ArrowSnapping.axis] of it, or else null.
Point2? _onAxis(Point2 way) {
  const quarter = math.pi / 2;
  final axis = (way.angle / quarter).round() * quarter;
  return (way.angle - axis).abs() < ArrowSnapping.axis ? unitAt(axis) : null;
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

/// Where an arrow anchored at [part], at [spot], starts, leaving along
/// [leaving].
_End _tailAt(
  Document document,
  ArrowPart part,
  ({Point2 at, Point2? out}) spot,
  Point2 leaving,
  LabelMetrics metrics, {
  bool round = true,
}) => switch (part.kind) {
  ArrowPartKind.electron => (
    at: spot.at + (spot.out ?? leaving) * AnchoredArrowLayout.markGap,
    way: null,
  ),
  ArrowPartKind.charge => (
    at: _beyondCharge(document, part.atomId!, spot.at, leaving, metrics),
    way: null,
  ),
  ArrowPartKind.bond => (
    at: _besideBond(document, part, spot.at, leaving),
    way: null,
  ),
  _ => _beyondAtom(document, part.atomId!, leaving, metrics, round: round),
};

/// Where an arrow anchored at [part], at [spot], ends, arriving along
/// [arriving].
_End _headAt(
  Document document,
  ArrowPart part,
  ({Point2 at, Point2? out}) spot,
  Point2 arriving,
  LabelMetrics metrics, {
  bool round = true,
}) => switch (part.kind) {
  ArrowPartKind.electron => (
    at: spot.at + (spot.out ?? arriving * -1) * AnchoredArrowLayout.markGap,
    way: null,
  ),
  ArrowPartKind.charge => (
    at: _beyondCharge(document, part.atomId!, spot.at, arriving * -1, metrics),
    way: null,
  ),
  ArrowPartKind.bond => (
    at: _besideBond(document, part, spot.at, arriving * -1),
    way: null,
  ),
  ArrowPartKind.newBond => (
    at: _besideNewBond(document, part, spot.at, arriving),
    way: null,
  ),
  _ => _beyondAtom(
    document,
    part.atomId!,
    arriving * -1,
    metrics,
    round: round,
  ),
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
  final left = spanLefts(label, widths)[label.leadIndex];
  final right = left + widths[label.leadIndex];
  const halfCap = LabelLayout.capHeight * AcsStyle.fontSize / 2;
  final top = label.anchor.y - halfCap;
  final bottom = label.anchor.y + halfCap;
  // The symbol's sides the label's other letters stand against: its
  // hydrogens and their count beside it, or stacked above or below it.
  final stacked = stackedHydrogens(molecule, atomId);
  final covered = (
    left: label.leadIndex > 0,
    right: label.leadIndex < label.spans.length - 1,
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

/// Of the curves from [first] and [second], the one fewer atoms and bonds
/// crowd, leaving out the atoms the arrow is anchored at, [own], or with
/// both as clear, the one whose middle lies further from the middle of
/// its structures, or with [other], the one that isn't.
_Shape? _clearer(
  Molecule molecule,
  Set<int> own,
  _Shape? first,
  _Shape? second, {
  bool other = false,
}) {
  if (first == null || second == null) return first ?? second;
  final obstacles = [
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
  final structure = <int>{};
  for (final id in own) {
    if (molecule.atoms.containsKey(id)) {
      structure.addAll(structureOf(molecule, id));
    }
  }
  final centre = structure.isEmpty
      ? null
      : structure
                .map((id) => modelToPage(molecule.atoms[id]!.position))
                .reduce((a, b) => a + b) *
            (1 / structure.length);
  double crowding(_Shape shape) {
    final path = ArrowPath.between(
      shape.tail,
      shape.head,
      tailAngle: shape.tailAngle,
      headAngle: shape.headAngle,
      tailReach: shape.tailReach,
      headReach: shape.headReach,
    );
    var sum = 0.0;
    for (final point in path.points(0, path.length)) {
      for (final obstacle in obstacles) {
        final near = AnchoredArrowLayout.crowding - point.distanceTo(obstacle);
        if (near > 0) sum += near * near;
      }
    }
    // A little for bulging towards the middle of the structures, so with
    // nothing in the way it bulges away from them.
    if (centre != null) sum -= 1e-3 * path.middle.distanceTo(centre);
    return sum;
  }

  // Both sides as clear, as round a symmetric structure, it keeps the first,
  // rather than rounding errors picking a side, which change as the
  // structure is dragged.
  final secondIsClearer = crowding(second) < crowding(first) - 1e-9;
  return secondIsClearer != other ? second : first;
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

  if (marks.marks case final electrons?) {
    for (final shape in electronMarkShapes(electrons, metrics.widthOf)) {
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

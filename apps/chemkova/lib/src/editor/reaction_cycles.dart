// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:collection';
import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'attached_texts.dart';
import 'coordinates.dart';
import 'geometry.dart';
import 'joined_arrows.dart';
import 'joined_items.dart';
import 'label_metrics.dart';

abstract final class ReactionCycleLayout {
  /// How far inside a cycle's arrows and members its band reaches, where
  /// the pointer opens its popup.
  static const band = AcsStyle.bondLength;

  /// The shortest an arc of a cycle made round gets between what it joins,
  /// so it reads as an arrow rather than a head.
  static const minArc = 2 * AcsStyle.bondLength;

  /// How near its place on a circle each of a cycle's other members has to
  /// be for a member dragged near it to snap onto that circle.
  static const roundTolerance = 0.1 * AcsStyle.bondLength;
}

/// Structures and texts joined by arrows leading from one to the next and
/// back to the first, all pointing the same way round. Nothing of it is
/// stored: it's read from the arrows, as rings are from bonds.
final class ReactionCycle {
  const ReactionCycle(this.members, this.arrows);

  /// In the order its arrows lead, a structure by its lowest atom id.
  final List<ItemRef> members;

  /// Arrow `arrows[i]` leads from `members[i]` to the member after it.
  final List<int> arrows;

  int get length => members.length;

  @override
  bool operator ==(Object other) =>
      other is ReactionCycle &&
      other.arrows.length == arrows.length &&
      other.arrows.toSet().containsAll(arrows);

  @override
  int get hashCode => Object.hashAllUnordered(arrows);
}

/// The item [ref] stands for as one key: a structure by its lowest atom
/// id, so arrows joining it by different atoms meet, or null when gone.
ItemRef? _memberKey(Document document, ItemRef? ref) {
  if (ref == null) return null;
  if (ref.atomId case final atomId?) {
    if (!document.molecule.atoms.containsKey(atomId)) return null;
    final structure = structureOf(document.molecule, atomId);
    return ItemRef.atom(structure.reduce(math.min));
  }
  return document.texts.containsKey(ref.textId) ? ref : null;
}

/// The cycles in [document]: for each arrow that can lead round one, the
/// shortest way back from its head to its tail, as the smallest rings are
/// read from bonds. Reaction arrows lead from tail to head, and
/// equilibrium arrows either way; the other kinds, arrows anchored to
/// parts of structures and those joining nothing at an end lead nowhere.
/// Each cycle once, starting at its arrow with the lowest id.
List<ReactionCycle> reactionCycles(Document document) {
  final edges = <ItemRef, List<(ItemRef, int)>>{};
  void lead(ItemRef from, ItemRef to, int id) =>
      (edges[from] ??= []).add((to, id));
  for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
    if (arrow.isAnchored) continue;
    final from = _memberKey(document, arrow.from);
    final to = _memberKey(document, arrow.to);
    if (from == null || to == null || from == to) continue;
    switch (arrow.kind) {
      case ArrowKind.reaction:
        lead(from, to, id);
      case ArrowKind.equilibrium:
        lead(from, to, id);
        lead(to, from, id);
      case ArrowKind.resonance ||
          ArrowKind.retrosynthesis ||
          ArrowKind.fishhook:
        break;
    }
  }

  final cycles = <ReactionCycle>{};
  final ids = document.arrows.keys.toList()..sort();
  for (final id in ids) {
    for (final MapEntry(key: from, value: leads) in edges.entries) {
      for (final (to, arrowId) in leads) {
        if (arrowId != id) continue;
        if (_shortestWay(edges, to, from, id) case final way?) {
          final members = [from, to, ...way.members];
          final arrows = [id, ...way.arrows];
          cycles.add(_startingAtLowest(members, arrows));
        }
      }
    }
  }
  return cycles.toList();
}

/// The shortest way from [start] to [goal] along [edges] without arrow
/// [skipped]: the members after [start] up to before [goal], and the
/// arrows taken, or null when there's none.
({List<ItemRef> members, List<int> arrows})? _shortestWay(
  Map<ItemRef, List<(ItemRef, int)>> edges,
  ItemRef start,
  ItemRef goal,
  int skipped,
) {
  final cameFrom = <ItemRef, (ItemRef, int)>{};
  final queue = Queue.of([start]);
  final seen = {start};
  while (queue.isNotEmpty) {
    final at = queue.removeFirst();
    for (final (next, arrowId) in edges[at] ?? const <(ItemRef, int)>[]) {
      if (arrowId == skipped || !seen.add(next)) continue;
      cameFrom[next] = (at, arrowId);
      if (next == goal) {
        final members = <ItemRef>[];
        final arrows = <int>[];
        var step = goal;
        while (step != start) {
          final (before, arrow) = cameFrom[step]!;
          arrows.add(arrow);
          if (before != start) members.add(before);
          step = before;
        }
        return (
          members: members.reversed.toList(),
          arrows: arrows.reversed.toList(),
        );
      }
      queue.add(next);
    }
  }
  return null;
}

ReactionCycle _startingAtLowest(List<ItemRef> members, List<int> arrows) {
  var first = 0;
  for (var i = 1; i < arrows.length; i++) {
    if (arrows[i] < arrows[first]) first = i;
  }
  return ReactionCycle(
    [...members.skip(first), ...members.take(first)],
    [...arrows.skip(first), ...arrows.take(first)],
  );
}

/// The loop round [cycle] on the page: each member's middle, then its
/// arrow's line to the next, or null when a member or arrow is gone.
List<Point2>? _loop(
  Document document,
  ReactionCycle cycle,
  LabelMetrics metrics,
) {
  final loop = <Point2>[];
  for (var i = 0; i < cycle.length; i++) {
    final member = joinedItem(document, cycle.members[i], metrics);
    final arrow = document.arrows[cycle.arrows[i]];
    if (member == null || arrow == null) return null;
    final path = ArrowPath(arrow);
    loop
      ..add(member.middle)
      ..addAll(path.points(0, path.length));
  }
  return loop;
}

bool _inside(List<Point2> loop, Point2 point) {
  var inside = false;
  for (var i = 0, j = loop.length - 1; i < loop.length; j = i++) {
    final (a, b) = (loop[i], loop[j]);
    if ((a.y > point.y) != (b.y > point.y) &&
        point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x) {
      inside = !inside;
    }
  }
  return inside;
}

double _area(List<Point2> loop) {
  var sum = 0.0;
  for (var i = 0; i < loop.length; i++) {
    sum += loop[i].cross(loop[(i + 1) % loop.length]);
  }
  return sum / 2;
}

/// The cycle of [cycles] whose band [point] on the page is in: inside the
/// loop of its arrows and members, within [ReactionCycleLayout.band] of an
/// arrow's line or a member's box. The middle, where a catalyst's name may
/// go, and the outside, where reagents go, are left to the canvas. The
/// smallest when cycles share an edge.
ReactionCycle? cycleWithBandAt(
  Document document,
  List<ReactionCycle> cycles,
  Point2 point,
  LabelMetrics metrics,
) {
  ReactionCycle? found;
  var foundArea = double.infinity;
  for (final cycle in cycles) {
    final loop = _loop(document, cycle, metrics);
    if (loop == null || !_inside(loop, point)) continue;
    if (!_nearEdge(document, cycle, point, metrics)) continue;
    final area = _area(loop).abs();
    if (area < foundArea) (found, foundArea) = (cycle, area);
  }
  return found;
}

bool _nearEdge(
  Document document,
  ReactionCycle cycle,
  Point2 point,
  LabelMetrics metrics,
) {
  const reach = ReactionCycleLayout.band;
  for (final id in cycle.arrows) {
    final path = ArrowPath(document.arrows[id]!);
    final points = path.points(0, path.length);
    for (var i = 1; i < points.length; i++) {
      if (distanceToSegment(point, points[i - 1], points[i]) <= reach) {
        return true;
      }
    }
  }
  for (final ref in cycle.members) {
    final (:topLeft, :bottomRight) = joinedItem(document, ref, metrics)!.box;
    final dx = math.max(
      0.0,
      math.max(topLeft.x - point.x, point.x - bottomRight.x),
    );
    final dy = math.max(
      0.0,
      math.max(topLeft.y - point.y, point.y - bottomRight.y),
    );
    if (math.sqrt(dx * dx + dy * dy) <= reach) return true;
  }
  return false;
}

/// Where Make Round puts [cycle]'s members, by their middles on the page,
/// and the sweep of each arc between them: evenly on a circle round their
/// middle, in the order of the arrows, turning the way they already run
/// round, clockwise as seen when they don't, turned as little as the
/// spacing lets, as large as they stand apart, and large enough that
/// each arc is at least [ReactionCycleLayout.minArc] long between what it
/// joins, or [radius] when given, if that's large enough, as its handle
/// sets it. Null when a member is gone.
({List<Point2> middles, double sweep})? roundPlacement(
  Document document,
  ReactionCycle cycle,
  LabelMetrics metrics, {
  double? radius,
}) {
  final n = cycle.length;
  final items = [
    for (final ref in cycle.members) joinedItem(document, ref, metrics),
  ];
  if (items.any((item) => item == null)) return null;
  final middles = [for (final item in items) item!.middle];
  final centre = middles.reduce((a, b) => a + b) * (1 / n);

  var turn = _area(middles);
  if (turn.abs() < 1e-9) {
    // Two members, or in a line: the way their arrows bulge.
    turn = 0;
    for (final id in cycle.arrows) {
      final arrow = document.arrows[id]!;
      // Their angles are anticlockwise as seen.
      turn += arrow.tailAngle - arrow.headAngle;
    }
  }
  // Clockwise as seen on the page, with y down.
  final way = turn < 0 ? -1.0 : 1.0;
  final step = way * 2 * math.pi / n;

  final halfSizes = [
    for (final item in items)
      (item!.box.bottomRight.x -
              item.box.topLeft.x +
              item.box.bottomRight.y -
              item.box.topLeft.y) /
          4,
  ];
  final gapOf = reactionGap(document, metrics);
  var needed = 0.0;
  for (var i = 0; i < n; i++) {
    final room =
        halfSizes[i] +
        halfSizes[(i + 1) % n] +
        gapOf(cycle.members[i]) +
        gapOf(cycle.members[(i + 1) % n]) +
        ReactionCycleLayout.minArc;
    needed = math.max(needed, room / step.abs());
  }
  final spread =
      middles
          .map((middle) => middle.distanceTo(centre))
          .reduce((a, b) => a + b) /
      n;
  final placedRadius = math.max(radius ?? spread, needed);

  // The turn that moves them least: the mean of each one's angle less its
  // place in the order.
  var (sx, sy) = (0.0, 0.0);
  for (var i = 0; i < n; i++) {
    final offset = middles[i] - centre;
    if (offset.length < 1e-9) continue;
    final angle = offset.angle - i * step;
    sx += math.cos(angle);
    sy += math.sin(angle);
  }
  final start = sx == 0 && sy == 0 ? -math.pi / 2 : math.atan2(sy, sx);
  return (
    middles: [
      for (var i = 0; i < n; i++)
        centre + unitAt(start + i * step) * placedRadius,
    ],
    sweep: step,
  );
}

/// How far to shift the items moving, once [placed], in molfile
/// coordinates, so that a member of a cycle, a structure among
/// [movingAtoms] moved whole or a text among [movingTexts], whose other
/// members stay and stand evenly spaced on a circle, as Make Round leaves
/// them, lies on that circle, and in its own place on it, evenly spaced
/// from the others: one snap onto the circle, along it, and one onto the
/// line out from its middle through that place, so they combine. Every
/// such shift within [distance], with the arrows of the cycles they keep
/// round, whose own steps of 15° would pull the member off its circle.
({List<LineSnap> snaps, Set<int> arrows}) roundCycleShift(
  Document document,
  Point2 Function(Point2) placed,
  Set<int> movingAtoms,
  Set<int> movingTexts,
  double distance,
  LabelMetrics metrics,
) {
  final snaps = <LineSnap>[];
  final arrows = <int>{};
  if (document.arrows.length < 2) return (snaps: snaps, arrows: arrows);
  final origin = pageToModel(const Point2(0, 0));
  Point2 toModel(Point2 v) => pageToModel(v) - origin;
  for (final cycle in reactionCycles(document)) {
    if (cycle.length < 3) continue;
    int? moved;
    var others = true;
    for (final (i, ref) in cycle.members.indexed) {
      switch (movesWith(document.molecule, ref, movingAtoms, movingTexts)) {
        case true when moved == null:
          moved = i;
        case false:
          break;
        default:
          others = false;
      }
    }
    if (moved == null || !others) continue;
    final middles = [
      for (final ref in cycle.members) joinedItem(document, ref, metrics),
    ];
    if (middles.any((item) => item == null)) continue;
    final at = modelToPage(placed(pageToModel(middles[moved]!.middle)));
    final place = _evenPlace(
      [for (final item in middles) item!.middle],
      moved,
      at,
    );
    if (place == null) continue;
    final (centre, radius, slot) = place;
    final out = at - centre;
    if (out.length < 1e-9) continue;
    final onCircle = toModel(centre + out.unit * radius - at);
    if (onCircle.length >= distance) continue;
    final u = (slot - centre).unit;
    final spaced = toModel(centre + u * out.dot(u) - at);
    if (out.dot(u) > 0 && spaced.length < distance) {
      // Near its place the circle is its tangent there, which crosses the
      // line out through the place right on it, where the tangent through
      // the member would cross it a little off the circle.
      final tangent = u.perpendicular;
      snaps
        ..add((
          shift: toModel(u * (slot - at).dot(u)),
          along: toModel(tangent).unit,
        ))
        ..add((shift: spaced, along: toModel(u).unit));
    } else {
      snaps.add((shift: onCircle, along: toModel(out.perpendicular).unit));
    }
    arrows.addAll(cycle.arrows);
  }
  return (snaps: snaps, arrows: arrows);
}

/// The circle that [middles] other than the one at [moved] stand evenly
/// spaced on, in their order round it, with the place on it of the one at
/// [moved], as its middle, radius and that place: of the two ways round,
/// the one placing it nearer [at]. Null when they don't stand so.
(Point2, double, Point2)? _evenPlace(
  List<Point2> middles,
  int moved,
  Point2 at,
) {
  final n = middles.length;
  final others = [
    for (var i = 0; i < n; i++)
      if (i != moved) i,
  ];
  final (a, b) = (others[0], others[1]);
  (Point2, double, Point2)? best;
  for (final way in const [1.0, -1.0]) {
    final step = way * 2 * math.pi / n;
    // The middle c turning a's middle onto b's by (b - a) steps, as complex
    // numbers: c = (B - wA) / (1 - w).
    final turn = (b - a) * step;
    final (cos, sin) = (math.cos(turn), math.sin(turn));
    final (pa, pb) = (middles[a], middles[b]);
    final wa = Point2(cos * pa.x - sin * pa.y, sin * pa.x + cos * pa.y);
    final top = pb - wa;
    final bottom = Point2(1 - cos, -sin);
    final d = bottom.dot(bottom);
    if (d < 1e-12) continue;
    final centre = Point2(
      (top.x * bottom.x + top.y * bottom.y) / d,
      (top.y * bottom.x - top.x * bottom.y) / d,
    );
    final radius = pa.distanceTo(centre);
    if (radius < 1e-9) continue;
    final start = (pa - centre).angle - a * step;
    Point2 placeOf(int i) => centre + unitAt(start + i * step) * radius;
    if (others.any(
      (i) =>
          placeOf(i).distanceTo(middles[i]) >
          ReactionCycleLayout.roundTolerance,
    )) {
      continue;
    }
    final slot = placeOf(moved);
    if (best == null || slot.distanceTo(at) < best.$3.distanceTo(at)) {
      best = (centre, radius, slot);
    }
  }
  return best;
}

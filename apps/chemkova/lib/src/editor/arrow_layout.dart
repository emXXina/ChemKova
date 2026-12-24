// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';

/// Sizes of arrows in points. ACS settings don't size arrows, so they
/// follow ChemDraw's look: a thin line with a filled head whose back is
/// swept in.
abstract final class ArrowLayout {
  /// As placed from the Templates panel, with room for reagents above.
  static const defaultLength = 3 * AcsStyle.bondLength;

  /// Ends dragged closer than this, along the arrow's line, stop there, so
  /// the head stays clear.
  static const minLength = AcsStyle.bondLength;

  /// How far beside each end, square to its curve, its shaping handle sits
  /// while the arrow's popup is open, so it's clear of the arrow and its
  /// end handles.
  static const shapeHandleReach = 0.6 * AcsStyle.bondLength;

  /// How far along a branch from its junction the junction's handle sits,
  /// so a branch going out and one coming in at one junction each have
  /// their own.
  static const junctionHandleReach = 0.4 * AcsStyle.bondLength;

  /// How far a new branch's free end lies from its junction, so the
  /// branch reads as a short sweep off the arrow.
  static const branchLength = 1.25 * AcsStyle.bondLength;

  /// How far a new branch turns from its junction to its free end, as
  /// substrates and products sweep in and out of catalytic cycles.
  static const branchTurn = math.pi / 3;

  /// A reaction arrow's head. An arrow anchored to parts of structures,
  /// pushing electrons, has one [mechanismHeadScale] the size, so it sits
  /// among a structure's bonds without covering them, as textbooks draw
  /// mechanism arrows lighter than reaction arrows ([arrowHeadScale]).
  static const headLength = 6.0;
  static const headHalfWidth = 2.0;

  /// How far the middle of the head's back is swept in towards its tip.
  static const headNotch = 1.2;

  /// How much smaller a mechanism arrow's head is than a reaction arrow's,
  /// in each direction.
  static const mechanismHeadScale = 2 / 3;

  /// Between the two lines of equilibrium and retrosynthesis arrows.
  static const lineGap = 2.6;

  /// The open head of a retrosynthesis arrow reaches this far past its
  /// lines.
  static const openHeadOverhang = 2.2;
}

/// The furthest an arrow's direction leaves the line between its ends, in
/// radians either way: enough to loop round an atom, as one round a C=O
/// pushing electrons onto the O.
const maxArrowAngle = 0.875 * math.pi;

/// The furthest the direction of an arrow anchored to parts of structures
/// leaves the line between its ends: nearly back along it, so one from a
/// lone pair below an O can leave straight down along the pair while its
/// head lies almost straight above, as its tangents reach no further than
/// a bond length, where a free arrow's would loop far out.
const maxAnchoredArrowAngle = 0.97 * math.pi;

/// How near a shaping handle has to bring a tangent to a direction or a
/// length for it to snap there, unless snapping is off, as with Shift.
abstract final class ArrowSnapping {
  /// To level or upright on the page.
  static const axis = math.pi / 36;

  /// An end's tangent to the line between the ends, so the end is straight
  /// on it.
  static const straight = math.pi / 18;

  /// An end's tangent to the other end's angle mirrored, making the curve
  /// an arc, and an anchored end's to ChemKova's own direction, so its turn
  /// is none again.
  static const arc = math.pi / 30;

  /// An anchored end's tangent to its part's own direction: square to a
  /// bond, or along an electron pair or radical electron.
  static const part = math.pi / 18;

  /// A tangent's reach to the default, to ChemKova's own or to the other
  /// side's of a point, as a fraction of it.
  static const reach = 0.1;
}

/// How large [arrow]'s head is beside a reaction arrow's: smaller for a
/// mechanism arrow, one anchored to parts of structures at either end.
double arrowHeadScale(Arrow arrow) =>
    arrow.isAnchored ? ArrowLayout.mechanismHeadScale : 1;

/// The control points of [arrow]'s curve in molfile coordinates: its tail,
/// then for each cubic Bézier piece its two controls and the point it ends
/// at, the last its head. A piece ends at each point added on the arrow.
List<Point2> arrowControls(Arrow arrow) {
  final chord = arrow.head - arrow.tail;
  final length = chord.length;
  if (length == 0) return [arrow.tail, arrow.tail, arrow.head, arrow.head];
  final u = chord * (1 / length);
  // Anticlockwise in molfile coordinates, as the arrow's angles are.
  final n = Point2(-u.y, u.x);
  Point2 along(double angle) => u * math.cos(angle) + n * math.sin(angle);
  final controls = [
    arrow.tail,
    arrow.tail +
        along(arrow.tailAngle) *
            ((arrow.tailReach ?? defaultArrowReach(arrow.tailAngle)) * length),
  ];
  for (final point in arrow.points) {
    final at =
        arrow.tail + u * (point.along * length) + n * (point.across * length);
    final d = along(point.angle);
    controls.addAll([
      at - d * (point.backReach * length),
      at,
      at + d * (point.forwardReach * length),
    ]);
  }
  controls.addAll([
    arrow.head -
        along(arrow.headAngle) *
            ((arrow.headReach ?? defaultArrowReach(arrow.headAngle)) * length),
    arrow.head,
  ]);
  return controls;
}

/// Where the points on [arrow] lie along it, as shares of its turn from
/// tail to head, when it's one arc of a circle, as Make Round and the arc
/// snap leave it and as Add Point and sliding a point keep it: its ends'
/// angles equal and opposite, and its points and tangents where
/// [arcWithPointsAt] puts them. Null for any other curve, and for a
/// straight arrow.
List<double>? arcPointShares(Arrow arrow) {
  if (arrow.headAngle.abs() <= 1e-6 ||
      (arrow.tailAngle + arrow.headAngle).abs() > 1e-9) {
    return null;
  }
  final bend = arrow.headAngle - arrow.tailAngle;
  final shares = [
    for (final point in arrow.points) (point.angle - arrow.tailAngle) / bend,
  ];
  for (var i = 0; i < shares.length; i++) {
    if (shares[i] <= (i == 0 ? 0 : shares[i - 1]) || shares[i] >= 1) {
      return null;
    }
  }
  final arc = arcWithPointsAt(arrow, shares);
  bool near(double a, double b) => (a - b).abs() < 1e-7;
  bool sameReach(double? a, double? b, double angle) => near(
    a ?? defaultArrowReach(angle),
    b ?? defaultArrowReach(angle),
  );
  if (!sameReach(arrow.tailReach, arc.tailReach, arrow.tailAngle) ||
      !sameReach(arrow.headReach, arc.headReach, arrow.headAngle)) {
    return null;
  }
  for (var i = 0; i < shares.length; i++) {
    final (point, want) = (arrow.points[i], arc.points[i]);
    if (!near(point.along, want.along) ||
        !near(point.across, want.across) ||
        !near(point.backReach, want.backReach) ||
        !near(point.forwardReach, want.forwardReach)) {
      return null;
    }
  }
  return shares;
}

/// [arrow] pointing the other way along the same curve: its tail where its
/// head was, joining what its head joined, and the other way round, its
/// branch going out coming in instead, as a product leaving becomes a
/// substrate coming in, and the other way round, the branches keeping
/// their shapes. An end anchored to an electron pair, radical electron or
/// charge stays at that mark, the head arriving along it as the tail left
/// it, so the curve stays as it was. A head where a bond forms becomes the
/// tail at the atom its electrons came from, as no tail leaves from there.
Arrow reversedArrow(Arrow arrow) {
  // Running the other way, both the curve's direction and the line from
  // tail to head turn round, so angles from that line stay and sides swap.
  ArrowPoint flipped(ArrowPoint point) => ArrowPoint(
    along: 1 - point.along,
    across: -point.across,
    angle: point.angle,
    backReach: point.forwardReach,
    forwardReach: point.backReach,
  );
  ArrowBranch? turned(ArrowBranch? branch) => branch == null
      ? null
      : ArrowBranch(
          junction: 1 - branch.junction,
          along: -branch.along,
          across: -branch.across,
          angle: branch.angle,
          reach: branch.reach,
          junctionReach: branch.junctionReach,
          points: [for (final point in branch.points.reversed) flipped(point)],
          joins: branch.joins,
        );
  final tailPart = switch (arrow.headPart) {
    ArrowPart(kind: ArrowPartKind.newBond, :final atomId?) =>
      ArrowPart.atom(atomId),
    final part => part,
  };
  return Arrow(
    arrow.head,
    arrow.tail,
    kind: arrow.kind,
    tailAngle: arrow.headAngle,
    headAngle: arrow.tailAngle,
    tailReach: arrow.headReach,
    headReach: arrow.tailReach,
    points: [for (final point in arrow.points.reversed) flipped(point)],
    fromItems: arrow.toItems,
    toItems: arrow.fromItems,
    tailPart: tailPart,
    headPart: arrow.tailPart,
    tailTurn: arrow.headTurn,
    headTurn: arrow.tailTurn,
    tailStretch: arrow.headStretch,
    headStretch: arrow.tailStretch,
    otherSide: arrow.otherSide,
    otherBarb: arrow.otherBarb,
    reagents: arrow.reagents,
    branchOut: turned(arrow.branchIn),
    branchIn: turned(arrow.branchOut),
  );
}

/// [arrow], an arc ([arcPointShares]), with its points at [shares] of its
/// turn from tail to head, in order, each piece between them one arc
/// again, so the curve stays as it is.
Arrow arcWithPointsAt(Arrow arrow, List<double> shares) {
  final start = arrow.tailAngle;
  final bend = arrow.headAngle - start;
  final half = math.sin(bend / 2);
  // A piece's chord is a share of the whole arc's, as sines of their half
  // turns.
  double reach(double from, double to) {
    final turn = bend * (to - from);
    return defaultArrowReach(turn / 2) * math.sin(turn / 2) / half;
  }

  final ends = [0.0, ...shares, 1.0];
  return arrow.copyWith(
    tailReach: () => shares.isEmpty ? null : reach(0, ends[1]),
    headReach: () => shares.isEmpty ? null : reach(ends[ends.length - 2], 1),
    points: [
      for (var i = 1; i + 1 < ends.length; i++)
        ArrowPoint(
          along:
              (math.sin(start + bend * ends[i]) - math.sin(start)) / (2 * half),
          across:
              (math.cos(start) - math.cos(start + bend * ends[i])) / (2 * half),
          angle: start + bend * ends[i],
          backReach: reach(ends[i - 1], ends[i]),
          forwardReach: reach(ends[i], ends[i + 1]),
        ),
    ],
  );
}

/// The line of an arrow on the page, from [tail] to [head]: cubic Bézier
/// pieces, one, or one more for each point added on it, which is straight
/// when its controls lie on the line between its ends. Distances along it
/// are in points from the tail.
final class ArrowPath {
  /// [arrow]'s line, with its head's length.
  factory ArrowPath(Arrow arrow) => ArrowPath._(
    [for (final point in arrowControls(arrow)) modelToPage(point)],
    headLength: ArrowLayout.headLength * arrowHeadScale(arrow),
  );

  /// One piece from [tail] to [head], leaving and arriving [tailAngle] and
  /// [headAngle] clockwise from the line between them, as seen on the page,
  /// its tangents reaching [tailReach] and [headReach] of that line, or by
  /// default as far as makes it closest to an arc ([defaultArrowReach]).
  factory ArrowPath.between(
    Point2 tail,
    Point2 head, {
    double tailAngle = 0,
    double headAngle = 0,
    double? tailReach,
    double? headReach,
  }) {
    final chord = head - tail;
    final length = chord.length;
    if (length == 0) return ArrowPath._([tail, tail, head, head]);
    final leaving = unitAt(chord.angle + tailAngle);
    final arriving = unitAt(chord.angle + headAngle);
    return ArrowPath._([
      tail,
      tail + leaving * ((tailReach ?? defaultArrowReach(tailAngle)) * length),
      head - arriving * ((headReach ?? defaultArrowReach(headAngle)) * length),
      head,
    ]);
  }

  ArrowPath._(this.controls, {this.headLength = ArrowLayout.headLength}) {
    var distance = 0.0;
    var previous = controls.first;
    _samples.add((piece: 0, t: 0, distance: 0));
    for (var piece = 0; piece < _pieces; piece++) {
      for (var i = 1; i <= _samplesPerPiece; i++) {
        final t = i / _samplesPerPiece;
        final point = _point(piece, t);
        distance += point.distanceTo(previous);
        previous = point;
        _samples.add((piece: piece, t: t, distance: distance));
      }
    }
  }

  /// The tail, then each piece's two controls and the point it ends at, on
  /// the page.
  final List<Point2> controls;

  /// How long the head at its end is, which it points along and turns
  /// into ([endAt], [turnAtHead]).
  final double headLength;
  final _samples = <({int piece, double t, double distance})>[];

  Point2 get tail => controls.first;
  Point2 get head => controls.last;
  int get _pieces => (controls.length - 1) ~/ 3;

  bool get isStraight {
    final chord = head - tail;
    if (chord.length == 0) return true;
    final d = chord.unit;
    return controls.every((point) => d.cross(point - tail).abs() < 1e-9);
  }

  late final double length = _samples.last.distance;

  /// How far along it its tail, each point added on it and its head are.
  List<double> get nodeDistances => [
    0,
    for (final sample in _samples)
      if (sample.t == 1) sample.distance,
  ];

  Point2 _point(int piece, double t) {
    final first = 3 * piece;
    final a = controls[first];
    final b = controls[first + 1];
    final c = controls[first + 2];
    final d = controls[first + 3];
    final s = 1 - t;
    final (ka, kb, kc, kd) = (s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t);
    return Point2(
      a.x * ka + b.x * kb + c.x * kc + d.x * kd,
      a.y * ka + b.y * kb + c.y * kc + d.y * kd,
    );
  }

  Point2 _derivative(int piece, double t) {
    final first = 3 * piece;
    final a = controls[first];
    final b = controls[first + 1];
    final c = controls[first + 2];
    final d = controls[first + 3];
    final s = 1 - t;
    return (b - a) * (3 * s * s) +
        (c - b) * (6 * s * t) +
        (d - c) * (3 * t * t);
  }

  /// The piece and its parameter at [distance] along the line.
  (int, double) _locate(double distance) {
    if (distance <= 0) return (0, 0);
    if (distance >= length) return (_pieces - 1, 1);
    var (low, high) = (0, _samples.length - 1);
    while (high - low > 1) {
      final mid = (low + high) ~/ 2;
      if (_samples[mid].distance < distance) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final (before, after) = (_samples[low], _samples[high]);
    final span = after.distance - before.distance;
    final f = span == 0 ? 0.0 : (distance - before.distance) / span;
    final startT = before.piece == after.piece ? before.t : 0.0;
    return (after.piece, startT + (after.t - startT) * f);
  }

  /// [controls] with a point added [distance] along the line, splitting
  /// its piece there without changing the line (de Casteljau's split), and
  /// which point it is, from 0 for the first after the tail.
  (List<Point2>, int) splitAt(double distance) {
    final (piece, t) = _locate(distance);
    final [a, b, c, d] = controls.sublist(3 * piece, 3 * piece + 4);
    Point2 lerp(Point2 p, Point2 q) => p + (q - p) * t;
    final (ab, bc, cd) = (lerp(a, b), lerp(b, c), lerp(c, d));
    final (abc, bcd) = (lerp(ab, bc), lerp(bc, cd));
    return (
      [
        ...controls.sublist(0, 3 * piece + 1),
        ab,
        abc,
        lerp(abc, bcd),
        bcd,
        cd,
        ...controls.sublist(3 * piece + 3),
      ],
      piece,
    );
  }

  /// The ends exactly, so heads sit on them however the sums round.
  Point2 at(double distance) {
    if (distance <= 0) return tail;
    if (distance >= length) return head;
    final (piece, t) = _locate(distance);
    return _point(piece, t);
  }

  /// The way it points at [distance], as a unit vector.
  Point2 directionAt(double distance) {
    final (piece, t) = _locate(distance);
    final d = _derivative(piece, t);
    if (d.length > 1e-9) return d.unit;
    // A control on its end leaves no tangent there; the curve still leaves
    // towards the next control.
    final near = _point(piece, t < 0.5 ? t + 1e-3 : t - 1e-3);
    final here = _point(piece, t);
    final step = t < 0.5 ? near - here : here - near;
    if (step.length > 1e-12) return step.unit;
    final chord = head - tail;
    return chord.length == 0 ? const Point2(1, 0) : chord.unit;
  }

  /// A quarter turn to the left of [directionAt], which is up for an arrow
  /// pointing right.
  Point2 leftAt(double distance) {
    final d = directionAt(distance);
    return Point2(d.y, -d.x);
  }

  Point2 get middle => at(length / 2);

  /// How far [middle] lies from the middle of the line between the ends,
  /// to the left of the way the arrow points, or right for less than 0.
  double get bulge {
    final chord = head - tail;
    if (isStraight || chord.length == 0) return 0;
    final d = chord.unit;
    return (middle - (tail + head) * 0.5).dot(Point2(d.y, -d.x));
  }

  /// Which way it turns over the last head length into its head: more
  /// than 0 for clockwise as seen, less for anticlockwise, 0 when straight.
  double get turnAtHead {
    final reach = math.min(headLength, length);
    return directionAt(length - reach).cross(directionAt(length));
  }

  /// The same over the first head length out of its tail.
  double get turnAtTail {
    final reach = math.min(headLength, length);
    return directionAt(0).cross(directionAt(reach));
  }

  /// Points along it from [from] to [to], close enough that straight pieces
  /// between them look smooth, as a bracket's curves are drawn, shifted
  /// [offset] to its left, or only those two for a straight arrow.
  List<Point2> points(double from, double to, {double offset = 0}) {
    if (isStraight) return [_shifted(from, offset), _shifted(to, offset)];
    final reversed = from > to;
    final (low, high) = reversed ? (to, from) : (from, to);
    final distances = [
      low,
      for (final sample in _samples)
        if (sample.distance > low && sample.distance < high) sample.distance,
      high,
    ];
    final ordered = reversed ? distances.reversed : distances;
    return [for (final distance in ordered) _shifted(distance, offset)];
  }

  Point2 _shifted(double distance, double offset) =>
      offset == 0 ? at(distance) : at(distance) + leftAt(distance) * offset;

  /// The tip of the end at [distance], 0 or [length], shifted [offset] to
  /// the left, and the way into it along the last head length, which a
  /// head points along so it sits on a curve as it does on a straight line.
  (Point2, Point2) endAt(double distance, {double offset = 0}) {
    final tip = _shifted(distance, offset);
    final reach = math.min(headLength, length);
    final from = _shifted(distance == 0 ? reach : length - reach, offset);
    if (tip.distanceTo(from) < 1e-9) {
      final d = directionAt(distance);
      return (tip, distance == 0 ? d * -1 : d);
    }
    return (tip, (tip - from).unit);
  }

  static const _samplesPerPiece = 48;
}

/// Where [branch] of an arrow whose line is [main] lies on the page: its
/// [junction] on that line and the unit [direction] the line runs there,
/// its free [end], and the unit direction the branch runs at the free end
/// ([endDirection]), into it for a branch going out and out of it for one
/// coming in.
({Point2 junction, Point2 direction, Point2 end, Point2 endDirection})
branchFrame(ArrowPath main, ArrowBranch branch) {
  final distance = branch.junction.clamp(0.0, 1.0) * main.length;
  final junction = main.at(distance);
  final d = main.directionAt(distance);
  // To the left as seen, as anticlockwise is in molfile coordinates.
  final left = Point2(d.y, -d.x);
  final scale = modelToPage(const Point2(1, 0)).x;
  // Anticlockwise as seen is the other way round in page coordinates.
  final (c, s) = (math.cos(branch.angle), math.sin(branch.angle));
  return (
    junction: junction,
    direction: d,
    end: junction + (d * branch.along + left * branch.across) * scale,
    endDirection: Point2(d.x * c + d.y * s, d.y * c - d.x * s),
  );
}

/// Whether [branch] of an arrow whose line is [main], going [out] or
/// coming in, is one arc: turning as far at its free end as at its
/// junction, with its tangents' reach and no points of its own.
bool isArcBranch(ArrowPath main, ArrowBranch branch, {required bool out}) {
  if (branch.reach != null ||
      branch.junctionReach != null ||
      branch.points.isNotEmpty) {
    return false;
  }
  final frame = branchFrame(main, branch);
  final runs = out ? frame.end - frame.junction : frame.junction - frame.end;
  double pageAngle(Point2 from, Point2 to) =>
      math.atan2(from.cross(to), from.dot(to));
  return (pageAngle(runs, frame.endDirection) +
              pageAngle(runs, frame.direction))
          .abs() <
      1e-6;
}

/// [branch] of an arrow whose line is [main], going [out] or coming in,
/// with its free end at [end] on the page and its shape kept: an arc stays
/// an arc, and any other branch keeps its angle at the free end from the
/// line between its ends, up to [maxArrowAngle]. Its points go along, as
/// they're kept relative to that line. [branch] itself when [end] is its
/// junction.
ArrowBranch branchEndingAt(
  ArrowPath main,
  ArrowBranch branch,
  Point2 end, {
  required bool out,
}) {
  final frame = branchFrame(main, branch);
  final d = frame.direction;
  double pageAngle(Point2 from, Point2 to) =>
      math.atan2(from.cross(to), from.dot(to));
  // Angles from the line between its ends, in the way it runs.
  final before = out
      ? frame.end - frame.junction
      : frame.junction - frame.end;
  final after = out ? end - frame.junction : frame.junction - end;
  if (after.length < 1e-9) return branch;
  final atEnd = pageAngle(before, frame.endDirection);
  final arc = isArcBranch(main, branch, out: out);
  final endAngle = (arc ? -pageAngle(after, d) : atEnd).clamp(
    -maxArrowAngle,
    maxArrowAngle,
  );
  final u = after.unit;
  final (c, s) = (math.cos(endAngle), math.sin(endAngle));
  final runs = Point2(u.x * c - u.y * s, u.x * s + u.y * c);
  final left = Point2(d.y, -d.x);
  final scale = modelToPage(const Point2(1, 0)).x;
  return branch.copyWith(
    along: (end - frame.junction).dot(d) / scale,
    across: (end - frame.junction).dot(left) / scale,
    angle: -pageAngle(d, runs),
  );
}

/// [branch]'s line on the page, of an arrow whose line is [main], in the
/// way the reaction runs along it: from the junction to the free end for
/// a branch going [out], else from the free end to the junction. At the
/// junction it runs along [main], and its tangents reach as far as make
/// one piece an arc, unless [ArrowBranch.junctionReach] or
/// [ArrowBranch.reach] say otherwise, with a piece more for each point
/// added on it.
ArrowPath branchPath(
  ArrowPath main,
  ArrowBranch branch, {
  required bool out,
}) => ArrowPath._(
  branchControls(main, branch, out: out),
  headLength: main.headLength,
);

/// The controls of [branch]'s line on the page ([branchPath]), as
/// [ArrowPath.controls] lists them.
List<Point2> branchControls(
  ArrowPath main,
  ArrowBranch branch, {
  required bool out,
}) {
  final (:junction, :direction, :end, :endDirection) = branchFrame(
    main,
    branch,
  );
  final (from, to) = out ? (junction, end) : (end, junction);
  final chord = to - from;
  final length = chord.length;
  if (length == 0) return [from, from, to, to];
  double angleFrom(Point2 v) => math.atan2(chord.cross(v), chord.dot(v));
  final junctionReach =
      (branch.junctionReach ?? defaultArrowReach(angleFrom(direction))) *
      length;
  final endReach =
      (branch.reach ?? defaultArrowReach(angleFrom(endDirection))) * length;
  final u = chord.unit;
  // To the left as seen, as anticlockwise is in molfile coordinates.
  final left = Point2(u.y, -u.x);
  Point2 along(double angle) => u * math.cos(angle) + left * math.sin(angle);
  return [
    from,
    if (out)
      junction + direction * junctionReach
    else
      end + endDirection * endReach,
    for (final point in branch.points) ...() {
      final at =
          from + u * (point.along * length) + left * (point.across * length);
      final d = along(point.angle);
      return [
        at - d * (point.backReach * length),
        at,
        at + d * (point.forwardReach * length),
      ];
    }(),
    if (out)
      end - endDirection * endReach
    else
      junction - direction * junctionReach,
    to,
  ];
}

/// [branch] of an arrow whose line is [main] reshaped to [controls] on
/// the page, as [branchControls] lists them, with its ends where they
/// are: the reaches of its tangents at both ends, the way it runs at its
/// free end and its points. The way it runs at the junction stays along
/// [main].
ArrowBranch branchWithControls(
  ArrowPath main,
  ArrowBranch branch,
  List<Point2> controls, {
  required bool out,
}) {
  final frame = branchFrame(main, branch);
  final (from, to) = (controls.first, controls.last);
  final chord = to - from;
  final length = chord.length;
  if (length == 0) return branch;
  final u = chord.unit;
  final left = Point2(u.y, -u.x);
  double angleOf(Point2 v) => math.atan2(v.dot(left), v.dot(u));
  final last = controls.length - 1;
  final (atJunction, atEnd) = out
      ? (controls[1] - from, to - controls[last - 1])
      : (to - controls[last - 1], controls[1] - from);
  final d = frame.direction;
  // Clockwise as seen for more than 0, as y points down on the page.
  final endAngle = atEnd.length == 0
      ? branch.angle
      : -math.atan2(d.cross(atEnd), d.dot(atEnd));
  // Reaches that make an arc stay the default, so files leave them out.
  double? reachOf(Point2 tangent) {
    final reach = tangent.length / length;
    return (reach - defaultArrowReach(angleOf(tangent))).abs() < 1e-9
        ? null
        : reach;
  }

  return branch.copyWith(
    angle: endAngle,
    reach: () => reachOf(atEnd),
    junctionReach: () => reachOf(atJunction),
    points: [
      for (var i = 3; i < last; i += 3)
        () {
          final at = controls[i] - from;
          final back = controls[i] - controls[i - 1];
          final forward = controls[i + 1] - controls[i];
          return ArrowPoint(
            along: at.dot(u) / length,
            across: at.dot(left) / length,
            angle: angleOf(forward.length > 0 ? forward : back),
            backReach: back.length / length,
            forwardReach: forward.length / length,
          );
        }(),
    ],
  );
}

/// [arrow]'s branches with their lines on the page, the one going out
/// first, for a reaction arrow, which alone has them.
List<({bool out, ArrowBranch branch, ArrowPath path})> arrowBranches(
  Arrow arrow, [
  ArrowPath? main,
]) {
  if (arrow.kind != ArrowKind.reaction || !arrow.isBranched) return const [];
  final line = main ?? ArrowPath(arrow);
  return [
    if (arrow.branchOut case final branch?)
      (out: true, branch: branch, path: branchPath(line, branch, out: true)),
    if (arrow.branchIn case final branch?)
      (out: false, branch: branch, path: branchPath(line, branch, out: false)),
  ];
}

/// A new branch for [arrow], going [out] or coming in, at the middle of its
/// curve, sweeping [ArrowLayout.branchTurn] off it as an arc
/// [ArrowLayout.branchLength] long: on the side its other branch is on, or
/// else outside its bulge, or to its left when it's straight, which Other
/// Side mirrors.
ArrowBranch newArrowBranch(Arrow arrow, {required bool out}) {
  final other = out ? arrow.branchIn : arrow.branchOut;
  final bulge = ArrowPath(arrow).bulge;
  final side = other != null && other.across != 0
      ? other.across.sign
      : bulge < 0
      ? -1.0
      : 1.0;
  final length = pageToModel(const Point2(ArrowLayout.branchLength, 0)).x;
  // An arc turning by branchTurn leaves its chord at half that.
  const half = ArrowLayout.branchTurn / 2;
  return ArrowBranch(
    along: (out ? 1 : -1) * length * math.cos(half),
    across: side * length * math.sin(half),
    angle: (out ? 1 : -1) * side * ArrowLayout.branchTurn,
  );
}

/// [arrow] as lines and filled shapes on the page, so every export draws it
/// as the screen does. A bent one's curves are short straight lines, which
/// round caps join smoothly.
List<DrawOp> arrowOps(Arrow arrow) {
  final path = ArrowPath(arrow);
  final end = path.length;
  if (end == 0) return const [];
  const width = AcsStyle.lineWidth;
  final scale = arrowHeadScale(arrow);
  final length = ArrowLayout.headLength * scale;
  final half = ArrowLayout.headHalfWidth * scale;
  final notch = ArrowLayout.headNotch * scale;

  Point2 back(Point2 tip, Point2 d) => tip - d * (length - notch);
  Point2 leftOf(Point2 d) => Point2(d.y, -d.x);

  PolygonOp fullHead(Point2 tip, Point2 d) => PolygonOp([
    tip,
    tip - d * length + leftOf(d) * half,
    back(tip, d),
    tip - d * length - leftOf(d) * half,
  ]);

  // One barb, on the [outward] side, as on the two arrows of ⇌.
  PolygonOp halfHead(Point2 tip, Point2 d, Point2 outward) =>
      PolygonOp([tip, tip - d * length + outward * half, back(tip, d)]);

  List<LineOp> along(
    double from,
    double to, {
    double offset = 0,
    Point2? start,
    Point2? stop,
  }) => _linesAlong(path, from, to, offset: offset, start: start, stop: stop);

  final (tip, d) = path.endAt(end);
  switch (arrow.kind) {
    case ArrowKind.reaction:
      return [
        ...along(0, end - (length - notch), stop: back(tip, d)),
        fullHead(tip, d),
        for (final (:out, branch: _, path: line) in arrowBranches(arrow, path))
          ..._branchOps(
            line,
            out: out,
            back: back,
            head: fullHead,
            headDepth: length - notch,
          ),
      ];
    case ArrowKind.fishhook:
      // The barb on the outside of a curve, where it's clear of the line,
      // and on the left of a straight one, as on the upper line of ⇌,
      // unless it's been put on the other side.
      final outward =
          leftOf(d) *
          ((path.turnAtHead < 0) != arrow.otherBarb ? -1 : 1);
      return [
        ...along(0, end - (length - notch), stop: back(tip, d)),
        halfHead(tip, d, outward),
      ];
    case ArrowKind.resonance:
      final (tailTip, r) = path.endAt(0);
      return [
        ...along(
          length - notch,
          end - (length - notch),
          start: back(tailTip, r),
          stop: back(tip, d),
        ),
        fullHead(tip, d),
        fullHead(tailTip, r),
      ];
    case ArrowKind.equilibrium:
      const gap = ArrowLayout.lineGap / 2;
      final (upperTip, upper) = path.endAt(end, offset: gap);
      final (lowerTip, lower) = path.endAt(0, offset: -gap);
      // Stopping half a line width short, so the round caps end at the tips.
      return [
        ...along(0, end, offset: gap, stop: upperTip - upper * (width / 2)),
        halfHead(upperTip, upper, path.leftAt(end)),
        ...along(end, 0, offset: -gap, stop: lowerTip - lower * (width / 2)),
        halfHead(lowerTip, lower, path.leftAt(0) * -1),
      ];
    case ArrowKind.retrosynthesis:
      const gap = ArrowLayout.lineGap / 2;
      const spread = gap + ArrowLayout.openHeadOverhang;
      // Where the head's arms are as far apart as the lines.
      final meet = length * gap / spread;
      return [
        for (final side in [1.0, -1.0]) ...[
          ...along(
            0,
            end - meet,
            offset: gap * side,
            stop: tip - d * meet + leftOf(d) * (gap * side),
          ),
          LineOp(tip, tip - d * length + leftOf(d) * (spread * side)),
        ],
      ];
  }
}

/// A branch along [line], with a [head] at its free end if it goes [out],
/// its line stopping at the head's [back], [headDepth] short of the tip.
List<DrawOp> _branchOps(
  ArrowPath line, {
  required bool out,
  required Point2 Function(Point2 tip, Point2 d) back,
  required PolygonOp Function(Point2 tip, Point2 d) head,
  required double headDepth,
}) {
  if (!out) return _linesAlong(line, 0, line.length);
  final (tip, d) = line.endAt(line.length);
  return [
    ..._linesAlong(line, 0, line.length - headDepth, stop: back(tip, d)),
    head(tip, d),
  ];
}

/// Along [path] from [from] to [to], [offset] to its left, starting and
/// ending exactly at [start] and [stop] where they're given, such as at the
/// back of a head.
List<LineOp> _linesAlong(
  ArrowPath path,
  double from,
  double to, {
  double offset = 0,
  Point2? start,
  Point2? stop,
}) {
  final points = path.points(from, to, offset: offset);
  if (start != null) points.first = start;
  if (stop != null) points.last = stop;
  return [
    for (var i = 0; i + 1 < points.length; i++)
      LineOp(points[i], points[i + 1]),
  ];
}

/// How far [kind]'s lines and heads reach to either side of its axis.
double arrowHalfWidth(ArrowKind kind) => switch (kind) {
  ArrowKind.reaction ||
  ArrowKind.resonance ||
  ArrowKind.fishhook => ArrowLayout.headHalfWidth,
  ArrowKind.equilibrium => ArrowLayout.lineGap / 2 + ArrowLayout.headHalfWidth,
  ArrowKind.retrosynthesis =>
    ArrowLayout.lineGap / 2 + ArrowLayout.openHeadOverhang,
};

/// The band behind [arrow] for highlighting and selecting it, as wide as
/// the arrow with the usual room around it.
double arrowBandWidth(Arrow arrow) =>
    2 * (arrowHalfWidth(arrow.kind) + HighlightLayout.padding);

/// Bands behind [arrow]'s line, for highlighting it.
List<BondHighlightOp> arrowHighlight(Arrow arrow) => [
  for (final (from, to) in arrowPieces(arrow))
    BondHighlightOp(from, to, arrowBandWidth(arrow)),
];

/// [arrow]'s line and its branches' on the page as straight pieces, one for
/// a straight line, for its band and for finding it under the pointer.
List<(Point2, Point2)> arrowPieces(Arrow arrow) {
  final path = ArrowPath(arrow);
  final pieces = <(Point2, Point2)>[];
  for (final line in [
    path,
    for (final branch in arrowBranches(arrow, path)) branch.path,
  ]) {
    final points = line.points(0, line.length);
    for (var i = 0; i + 1 < points.length; i++) {
      pieces.add((points[i], points[i + 1]));
    }
  }
  return pieces;
}

/// The box around [arrow] on the page.
(Point2, Point2) arrowBounds(Arrow arrow) {
  final path = ArrowPath(arrow);
  final reach = arrowHalfWidth(arrow.kind);
  var (left, top) = (double.infinity, double.infinity);
  var (right, bottom) = (double.negativeInfinity, double.negativeInfinity);
  for (final point in [
    ...path.points(0, path.length),
    for (final (out: _, branch: _, path: line) in arrowBranches(arrow, path))
      ...line.points(0, line.length),
  ]) {
    left = math.min(left, point.x);
    top = math.min(top, point.y);
    right = math.max(right, point.x);
    bottom = math.max(bottom, point.y);
  }
  return (
    Point2(left - reach, top - reach),
    Point2(right + reach, bottom + reach),
  );
}

/// The arrow a text typed as nothing but -> (→), <- (←), <-> (↔), <=> (⇌),
/// => (⇒) or <= (⇐) stands for, as a lone + is a reaction plus, with
/// whether it points back, or null for any other text. Auto-formatting
/// may have made its - a minus.
({ArrowKind kind, bool back})? typedArrow(List<TextRun> runs) =>
    switch (runs.map((run) => run.text).join().trim().replaceAll('−', '-')) {
      '->' => (kind: ArrowKind.reaction, back: false),
      '<-' => (kind: ArrowKind.reaction, back: true),
      '<->' => (kind: ArrowKind.resonance, back: false),
      '<=>' => (kind: ArrowKind.equilibrium, back: false),
      '=>' => (kind: ArrowKind.retrosynthesis, back: false),
      '<=' => (kind: ArrowKind.retrosynthesis, back: true),
      _ => null,
    };

/// An end of an arrow, whose handle stretches it, or the free end of its
/// branch going out or coming in, whose handle moves that end.
enum ArrowEnd {
  tail,
  head,
  branchOut,
  branchIn;

  bool get isBranch => this == branchOut || this == branchIn;
}

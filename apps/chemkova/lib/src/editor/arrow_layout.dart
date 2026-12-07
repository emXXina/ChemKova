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

  /// How far out along a curve's direction at each end its shaping handle
  /// sits, at most, while the arrow's popup is open, off the curve so it
  /// isn't hidden by it.
  static const shapeHandleReach = 0.6 * AcsStyle.bondLength;

  /// A shaping handle dragged within this of the line between the ends
  /// leaves that end straight on it.
  static const straightSnap = 0.2 * AcsStyle.bondLength;

  static const headLength = 6.0;
  static const headHalfWidth = 2.0;

  /// How far the middle of the head's back is swept in towards its tip.
  static const headNotch = 1.2;

  /// Between the two lines of equilibrium and retrosynthesis arrows.
  static const lineGap = 2.6;

  /// The open head of a retrosynthesis arrow reaches this far past its
  /// lines.
  static const openHeadOverhang = 2.2;
}

/// The bend the popup of a curved arrow shows its kinds with: an arch
/// over the line between their ends, as electron-pushing arrows are drawn.
const curvedArrowBend = -2 * math.pi / 3;

/// The furthest an arrow's direction leaves the line between its ends, in
/// radians either way, so one arc turns by at most twice this, a little
/// under a full turn: enough to loop round an atom, as one round a C=O
/// pushing electrons onto the O, without its circle growing huge.
const maxArrowAngle = 0.875 * math.pi;

/// The line of an arrow on the page, from [tail] to [head]: straight, or
/// two arcs of circles joined smoothly (a biarc), leaving the tail and
/// arriving at the head the ways its angles give. Equal and opposite angles
/// make one arc. Distances along it are in points from the tail.
final class ArrowPath {
  /// [arrow]'s line. Angles anticlockwise in molfile coordinates are
  /// clockwise on the page.
  factory ArrowPath(Arrow arrow) => ArrowPath.between(
    modelToPage(arrow.tail),
    modelToPage(arrow.head),
    tailAngle: -arrow.tailAngle,
    headAngle: -arrow.headAngle,
  );

  /// From [tail] to [head], leaving and arriving [tailAngle] and
  /// [headAngle] clockwise from the line between them, as seen on the page.
  factory ArrowPath.between(
    Point2 tail,
    Point2 head, {
    double tailAngle = 0,
    double headAngle = 0,
  }) {
    final chord = head - tail;
    if (chord.length == 0 ||
        (tailAngle.abs() < 1e-9 && headAngle.abs() < 1e-9)) {
      return ArrowPath._(tail, head, [_Arc(tail, head, 0)]);
    }
    final leaving = unitAt(chord.angle + tailAngle);
    final arriving = unitAt(chord.angle + headAngle);
    // Both arcs' tangents are the same length out from their ends, which
    // fixes where they meet: halfway between the tangents' far ends.
    final along = chord.dot(leaving + arriving);
    final squared = chord.dot(chord);
    final spread = 2 * (1 - leaving.dot(arriving)) * squared;
    final reach = squared / (along + math.sqrt(along * along + spread));
    final joint = reach.isFinite && reach > 0
        ? (tail + leaving * reach + head - arriving * reach) * 0.5
        : (tail + head) * 0.5;
    return ArrowPath._(tail, head, [
      _Arc.leaving(tail, leaving, joint),
      _Arc.arriving(joint, head, arriving),
    ]);
  }

  ArrowPath._(this.tail, this.head, this._arcs);

  final Point2 tail;
  final Point2 head;
  final List<_Arc> _arcs;

  bool get isStraight => _arcs.every((arc) => arc.turn == 0);

  /// How far its direction turns along the arc into its head, positive
  /// for clockwise as seen.
  double get turnAtHead => _arcs.last.turn;

  late final double length = _arcs.fold(0.0, (sum, arc) => sum + arc.length);

  /// The arc at [distance] and how far along it that is.
  (_Arc, double) _arcAt(double distance) {
    var start = 0.0;
    for (final arc in _arcs) {
      if (distance <= start + arc.length || identical(arc, _arcs.last)) {
        return (arc, distance - start);
      }
      start += arc.length;
    }
    throw StateError('An arrow path has arcs');
  }

  /// The ends exactly, so heads sit on them however the sums round.
  Point2 at(double distance) {
    if (distance == 0) return tail;
    if (distance == length) return head;
    final (arc, along) = _arcAt(distance);
    return arc.at(along);
  }

  /// The way it points at [distance], as a unit vector.
  Point2 directionAt(double distance) {
    final (arc, along) = _arcAt(distance);
    return arc.directionAt(along);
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

  /// Points along it from [from] to [to], close enough that straight pieces
  /// between them look smooth, as a bracket's curves are drawn, shifted
  /// [offset] to its left.
  List<Point2> points(double from, double to, {double offset = 0}) => [
    for (final distance in _distances(from, to)) _shifted(distance, offset),
  ];

  /// Distances from [from] to [to], at most [_pieceTurn] of a turn apart
  /// and with every joint between arcs among them.
  List<double> _distances(double from, double to) {
    if (from > to) return _distances(to, from).reversed.toList();
    final distances = [from];
    var start = 0.0;
    for (final arc in _arcs) {
      final end = start + arc.length;
      final (a, b) = (math.max(from, start), math.min(to, end));
      if (b > a) {
        final count = math.max(
          1,
          (arc.turn.abs() * (b - a) / arc.length / _pieceTurn).ceil(),
        );
        for (var i = 1; i <= count; i++) {
          distances.add(a + (b - a) * i / count);
        }
      }
      start = end;
    }
    if (distances.length == 1) distances.add(to);
    distances.last = to;
    return distances;
  }

  Point2 _shifted(double distance, double offset) =>
      offset == 0 ? at(distance) : at(distance) + leftAt(distance) * offset;

  /// The tip of the end at [distance], 0 or [length], shifted [offset] to
  /// the left, and the way into it along the last head length, which a
  /// head points along so it sits on a curve as it does on a straight line.
  (Point2, Point2) endAt(double distance, {double offset = 0}) {
    final tip = _shifted(distance, offset);
    final reach = math.min(ArrowLayout.headLength, length);
    final from = _shifted(distance == 0 ? reach : length - reach, offset);
    if (tip.distanceTo(from) < 1e-9) {
      final d = directionAt(distance);
      return (tip, distance == 0 ? d * -1 : d);
    }
    return (tip, (tip - from).unit);
  }

  /// Each straight piece is at most this much of a turn.
  static const _pieceTurn = math.pi / 36;
}

/// One arc of an [ArrowPath], from [start] to [end], whose direction turns
/// by [turn] radians, positive for clockwise as seen, or a straight line
/// for 0.
final class _Arc {
  factory _Arc(Point2 start, Point2 end, double turn) {
    final chord = end - start;
    final kept = turn.clamp(-2 * maxArrowAngle, 2 * maxArrowAngle);
    if (kept.abs() < 1e-9 || chord.length == 0) {
      return _Arc._(start, end, 0, start, 0, 0, chord.length);
    }
    // The centre lies on the side it turns towards, which for a clockwise
    // turn on the page is a quarter turn clockwise from the chord.
    final centre =
        (start + end) * 0.5 +
        chord.unit.perpendicular * (chord.length / 2 / math.tan(kept / 2));
    final radius = start.distanceTo(centre);
    return _Arc._(
      start,
      end,
      kept,
      centre,
      radius,
      (start - centre).angle,
      radius * kept.abs(),
    );
  }

  /// From [start], leaving it along [direction], to [end].
  factory _Arc.leaving(Point2 start, Point2 direction, Point2 end) {
    final chord = end - start;
    return _Arc(
      start,
      end,
      2 * math.atan2(direction.cross(chord), direction.dot(chord)),
    );
  }

  /// From [start] to [end], arriving there along [direction].
  factory _Arc.arriving(Point2 start, Point2 end, Point2 direction) {
    final chord = end - start;
    return _Arc(
      start,
      end,
      2 * math.atan2(chord.cross(direction), chord.dot(direction)),
    );
  }

  _Arc._(
    this.start,
    this.end,
    this.turn,
    this._centre,
    this._radius,
    this._startAngle,
    this.length,
  );

  final Point2 start;
  final Point2 end;
  final double turn;
  final Point2 _centre;
  final double _radius;
  final double _startAngle;
  final double length;

  Point2 at(double distance) {
    if (turn == 0) {
      return length == 0 ? start : start + (end - start) * (distance / length);
    }
    return _centre + unitAt(_startAngle + turn * distance / length) * _radius;
  }

  Point2 directionAt(double distance) {
    if (turn == 0) {
      return length == 0 ? const Point2(1, 0) : (end - start).unit;
    }
    return unitAt(
      _startAngle + turn * distance / length + turn.sign * math.pi / 2,
    );
  }
}

/// [arrow] as lines and filled shapes on the page, so every export draws it
/// as the screen does. A bent one's curves are short straight lines, which
/// round caps join smoothly.
List<DrawOp> arrowOps(Arrow arrow) {
  final path = ArrowPath(arrow);
  final end = path.length;
  if (end == 0) return const [];
  const width = AcsStyle.lineWidth;
  const length = ArrowLayout.headLength;
  const half = ArrowLayout.headHalfWidth;
  const notch = ArrowLayout.headNotch;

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

  // Along the line from [from] to [to], [offset] to its left, starting and
  // ending exactly at [start] and [stop] where they're given, such as at the
  // back of a head.
  List<LineOp> along(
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

  final (tip, d) = path.endAt(end);
  switch (arrow.kind) {
    case ArrowKind.reaction:
      return [
        ...along(0, end - (length - notch), stop: back(tip, d)),
        fullHead(tip, d),
      ];
    case ArrowKind.fishhook:
      // The barb on the outside of a curve, where it's clear of the line,
      // and on the left of a straight one, as on the upper line of ⇌.
      final outward = leftOf(d) * (path.turnAtHead < 0 ? -1 : 1);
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
      const meet = length * gap / spread;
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

/// [arrow]'s line on the page as straight pieces, one for a straight arrow,
/// for its band and for finding it under the pointer.
List<(Point2, Point2)> arrowPieces(Arrow arrow) {
  final path = ArrowPath(arrow);
  final points = path.points(0, path.length);
  return [
    for (var i = 0; i + 1 < points.length; i++) (points[i], points[i + 1]),
  ];
}

/// The box around [arrow] on the page.
(Point2, Point2) arrowBounds(Arrow arrow) {
  final path = ArrowPath(arrow);
  final reach = arrowHalfWidth(arrow.kind);
  var (left, top) = (double.infinity, double.infinity);
  var (right, bottom) = (double.negativeInfinity, double.negativeInfinity);
  for (final point in path.points(0, path.length)) {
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

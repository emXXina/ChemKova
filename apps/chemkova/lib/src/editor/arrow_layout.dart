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

  /// Arrows this long along their line, or longer, get a handle at their
  /// middle that bends them. Shorter ones leave room between their end
  /// handles to grab and move them.
  static const bendableLength = 2 * AcsStyle.bondLength;

  /// A middle handle dragged within this of the line between the ends
  /// straightens the arrow.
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

/// The bend the popup of a bent arrow shows its kinds with: an arch over
/// the line between their ends, as electron-pushing arrows are drawn.
const curvedArrowBend = -2 * math.pi / 3;

/// The longest bend, in radians either way, a little under a full turn, so
/// an arrow can loop around an atom, as one round a C=O pushing electrons
/// onto the O, without its circle growing huge.
const maxArrowBend = 1.75 * math.pi;

/// The line of an arrow on the page, from [tail] to [head]: straight, or an
/// arc of a circle whose direction turns by [bend] radians on the page,
/// positive for clockwise as seen, as y points down. Distances along it are
/// in points from the tail.
final class ArrowPath {
  /// [arrow]'s line. A bend that's anticlockwise in molfile coordinates is
  /// clockwise on the page.
  factory ArrowPath(Arrow arrow) => ArrowPath.between(
    modelToPage(arrow.tail),
    modelToPage(arrow.head),
    -arrow.bend,
  );

  factory ArrowPath.between(Point2 tail, Point2 head, double bend) {
    final chord = head - tail;
    if (bend.abs() < 1e-9 || chord.length == 0) {
      return ArrowPath._(tail, head, 0, tail, 0, 0);
    }
    // The centre lies on the side the arrow turns towards, which for a
    // clockwise turn on the page is a quarter turn clockwise from the chord.
    final centre =
        (tail + head) * 0.5 +
        chord.unit.perpendicular * (chord.length / 2 / math.tan(bend / 2));
    return ArrowPath._(
      tail,
      head,
      bend,
      centre,
      tail.distanceTo(centre),
      (tail - centre).angle,
    );
  }

  ArrowPath._(
    this.tail,
    this.head,
    this.bend,
    this._centre,
    this._radius,
    this._startAngle,
  );

  final Point2 tail;
  final Point2 head;
  final double bend;
  final Point2 _centre;
  final double _radius;
  final double _startAngle;

  bool get isStraight => bend == 0;

  late final double length = isStraight
      ? tail.distanceTo(head)
      : _radius * bend.abs();

  /// The ends exactly, so heads sit on them however the sums round.
  Point2 at(double distance) {
    if (distance == 0) return tail;
    if (distance == length) return head;
    if (isStraight) {
      return length == 0 ? tail : tail + (head - tail) * (distance / length);
    }
    return _centre + unitAt(_startAngle + bend * distance / length) * _radius;
  }

  /// The way it points at [distance], as a unit vector.
  Point2 directionAt(double distance) {
    if (isStraight) {
      return length == 0 ? const Point2(1, 0) : (head - tail).unit;
    }
    return unitAt(
      _startAngle + bend * distance / length + bend.sign * math.pi / 2,
    );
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
  List<Point2> points(double from, double to, {double offset = 0}) {
    final turn = isStraight ? 0.0 : bend.abs() * (to - from).abs() / length;
    final count = math.max(1, (turn / _pieceTurn).ceil());
    return [
      for (var i = 0; i <= count; i++)
        _shifted(from + (to - from) * i / count, offset),
    ];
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
      final outward = leftOf(d) * (path.bend < 0 ? -1 : 1);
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

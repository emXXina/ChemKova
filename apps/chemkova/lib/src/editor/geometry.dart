// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

extension Point2Math on Point2 {
  Point2 operator +(Point2 other) => Point2(x + other.x, y + other.y);
  Point2 operator -(Point2 other) => Point2(x - other.x, y - other.y);
  Point2 operator *(double factor) => Point2(x * factor, y * factor);

  double get length => math.sqrt(x * x + y * y);
  double get angle => math.atan2(y, x);
  Point2 get unit => this * (1 / length);

  /// Turned a quarter turn from the x axis towards the y axis.
  Point2 get perpendicular => Point2(-y, x);

  double distanceTo(Point2 other) {
    final (dx, dy) = (x - other.x, y - other.y);
    return math.sqrt(dx * dx + dy * dy);
  }
  double dot(Point2 other) => x * other.x + y * other.y;
  double cross(Point2 other) => x * other.y - y * other.x;
}

Point2 unitAt(double angle) => Point2(math.cos(angle), math.sin(angle));

/// A shift that puts something on a line, with the line's direction
/// [along], so snaps onto lines that cross can be combined.
typedef LineSnap = ({Point2 shift, Point2 along});

/// The nearest of [snaps], carried along its line onto the line of the
/// other snap that crosses it nearest, no further than [distance] along
/// it, so a structure lies on both, as one with an arrow down from it and
/// another coming from the left does. Null when there are none.
Point2? combinedSnap(Iterable<LineSnap> snaps, double distance) {
  LineSnap? first;
  for (final snap in snaps) {
    if (first == null || snap.shift.length < first.shift.length) first = snap;
  }
  if (first == null) return null;
  Point2? best;
  var nearest = distance;
  for (final (:shift, :along) in snaps) {
    final crossing = first.along.cross(along);
    if (crossing.abs() < 1e-6) continue;
    // How far along the first line its shifted point is from the other.
    final t = (shift - first.shift).cross(along) / crossing;
    if (t.abs() <= nearest) {
      nearest = t.abs();
      best = first.shift + first.along * t;
    }
  }
  return best ?? first.shift;
}

/// Written out in numbers rather than with points, as layouts ask it for
/// every point along every curve they try.
double distanceToSegment(Point2 point, Point2 a, Point2 b) {
  final (abX, abY) = (b.x - a.x, b.y - a.y);
  final along =
      ((point.x - a.x) * abX + (point.y - a.y) * abY) / (abX * abX + abY * abY);
  final t = math.max(0.0, math.min(1.0, along));
  final (dx, dy) = (point.x - (a.x + abX * t), point.y - (a.y + abY * t));
  return math.sqrt(dx * dx + dy * dy);
}

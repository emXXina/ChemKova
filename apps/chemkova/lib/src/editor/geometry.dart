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

  double distanceTo(Point2 other) => (this - other).length;
  double dot(Point2 other) => x * other.x + y * other.y;
  double cross(Point2 other) => x * other.y - y * other.x;
}

Point2 unitAt(double angle) => Point2(math.cos(angle), math.sin(angle));

double distanceToSegment(Point2 point, Point2 a, Point2 b) {
  final ab = b - a;
  final t = math.max(0.0, math.min(1.0, (point - a).dot(ab) / ab.dot(ab)));
  return point.distanceTo(a + ab * t);
}

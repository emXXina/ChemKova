// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'coordinates.dart';
import 'geometry.dart';

// Shared by templates being placed and selections being dragged, so both
// snap onto the drawing alike.

/// How close, in molfile coordinates, a template's corner or a dragged
/// selection's atom has to come to an atom of the drawing to snap onto it,
/// so bonds keep their usual lengths and angles.
const snapDistance = 0.5 * modelBondLength;

/// Close enough to count as the same place: a template's corner or a
/// dropped atom this close to an atom merges with it.
const mergeDistance = 0.3 * modelBondLength;

/// The atom of [molecule] nearest to [position] within [maxDistance],
/// leaving out [excluding].
int? atomNear(
  Molecule molecule,
  Point2 position, {
  Iterable<int> excluding = const [],
  double maxDistance = mergeDistance,
}) {
  int? nearest;
  var nearestDistance = maxDistance;
  for (final MapEntry(key: id, value: atom) in molecule.atoms.entries) {
    if (excluding.contains(id)) continue;
    final distance = atom.position.distanceTo(position);
    if (distance <= nearestDistance) {
      nearest = id;
      nearestDistance = distance;
    }
  }
  return nearest;
}

/// How far to shift [points], such as a template's corners or a dragged
/// selection's atoms, so the one nearest to an atom of [molecule] other than
/// [excluding], within [snapDistance], lands on it. Null when none comes
/// that near.
Point2? snapShift(
  Molecule molecule,
  Iterable<Point2> points, {
  Iterable<int> excluding = const [],
}) {
  Point2? shift;
  var nearest = snapDistance;
  for (final point in points) {
    final id = atomNear(
      molecule,
      point,
      excluding: excluding,
      maxDistance: nearest,
    );
    if (id == null) continue;
    final position = molecule.atoms[id]!.position;
    nearest = position.distanceTo(point);
    shift = position - point;
  }
  return shift;
}

/// How far, on the page, to shift [box] as little as possible to bring it
/// inside [area], the page in view. Its top left wins when it's larger than
/// that.
Point2 shiftIntoView(
  ({Point2 topLeft, Point2 bottomRight}) box,
  ({Point2 topLeft, Point2 bottomRight}) area,
) {
  double shift(double low, double high, double min, double max) =>
      low < min ? min - low : (high > max ? max - high : 0);
  return Point2(
    shift(box.topLeft.x, box.bottomRight.x, area.topLeft.x, area.bottomRight.x),
    shift(box.topLeft.y, box.bottomRight.y, area.topLeft.y, area.bottomRight.y),
  );
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/charge_layout.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('gives up on a direction that is no number', () {
    for (final direction in [double.nan, double.infinity]) {
      final centre = clearCentreAt(
        const Point2(0, 0),
        direction,
        (centre) => centre.distanceTo(const Point2(0, 0)) >= 5,
      );
      expect(centre.x.isNaN, isTrue);
    }
  });

  test('finds the nearest clear place in a direction', () {
    final centre = clearCentreAt(
      const Point2(0, 0),
      0,
      (centre) => centre.distanceTo(const Point2(0, 0)) >= 5,
    );
    expect(centre.x, closeTo(5, 1e-6));
    expect(centre.y, closeTo(0, 1e-6));
  });
}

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

  /// Ends dragged closer than this stop there, so the head stays clear.
  static const minLength = AcsStyle.bondLength;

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

/// [arrow] as lines and filled shapes on the page, so every export draws it
/// as the screen does.
List<DrawOp> arrowOps(Arrow arrow) {
  final tail = modelToPage(arrow.tail);
  final head = modelToPage(arrow.head);
  final along = head - tail;
  if (along.length == 0) return const [];
  final d = along * (1 / along.length);
  // To the left of the arrow's direction on the page, which is up for one
  // pointing right.
  final n = Point2(d.y, -d.x);
  const width = AcsStyle.lineWidth;
  const length = ArrowLayout.headLength;
  const half = ArrowLayout.headHalfWidth;
  const notch = ArrowLayout.headNotch;

  Point2 back(Point2 tip, Point2 d) => tip - d * (length - notch);

  PolygonOp fullHead(Point2 tip, Point2 d, Point2 n) => PolygonOp([
    tip,
    tip - d * length + n * half,
    back(tip, d),
    tip - d * length - n * half,
  ]);

  // One barb, on the outer side, as on the two arrows of ⇌.
  PolygonOp halfHead(Point2 tip, Point2 d, Point2 outward) =>
      PolygonOp([tip, tip - d * length + outward * half, back(tip, d)]);

  switch (arrow.kind) {
    case ArrowKind.reaction:
      return [LineOp(tail, back(head, d)), fullHead(head, d, n)];
    case ArrowKind.resonance:
      final r = d * -1;
      return [
        LineOp(back(tail, r), back(head, d)),
        fullHead(head, d, n),
        fullHead(tail, r, n),
      ];
    case ArrowKind.equilibrium:
      final offset = n * (ArrowLayout.lineGap / 2);
      final r = d * -1;
      // Stopping half a line width short, so the round caps end at the tips.
      return [
        LineOp(tail + offset, head + offset - d * (width / 2)),
        halfHead(head + offset, d, n),
        LineOp(head - offset, tail - offset - r * (width / 2)),
        halfHead(tail - offset, r, n * -1),
      ];
    case ArrowKind.retrosynthesis:
      const gap = ArrowLayout.lineGap / 2;
      const spread = gap + ArrowLayout.openHeadOverhang;
      // Where the head's arms are as far apart as the lines.
      const meet = length * gap / spread;
      return [
        for (final side in [1.0, -1.0]) ...[
          LineOp(tail + n * (gap * side), head - d * meet + n * (gap * side)),
          LineOp(head, head - d * length + n * (spread * side)),
        ],
      ];
  }
}

/// How far [kind]'s lines and heads reach to either side of its axis.
double arrowHalfWidth(ArrowKind kind) => switch (kind) {
  ArrowKind.reaction || ArrowKind.resonance => ArrowLayout.headHalfWidth,
  ArrowKind.equilibrium => ArrowLayout.lineGap / 2 + ArrowLayout.headHalfWidth,
  ArrowKind.retrosynthesis =>
    ArrowLayout.lineGap / 2 + ArrowLayout.openHeadOverhang,
};

/// The band behind [arrow] for highlighting and selecting it, as wide as
/// the arrow with the usual room around it.
double arrowBandWidth(Arrow arrow) =>
    2 * (arrowHalfWidth(arrow.kind) + HighlightLayout.padding);

/// The box around [arrow] on the page.
(Point2, Point2) arrowBounds(Arrow arrow) {
  final tail = modelToPage(arrow.tail);
  final head = modelToPage(arrow.head);
  final reach = arrowHalfWidth(arrow.kind);
  return (
    Point2(math.min(tail.x, head.x) - reach, math.min(tail.y, head.y) - reach),
    Point2(math.max(tail.x, head.x) + reach, math.max(tail.y, head.y) + reach),
  );
}

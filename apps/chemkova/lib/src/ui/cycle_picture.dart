// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart' show Arrow, Point2;
import 'package:material_ui/material_ui.dart';

import '../editor/arrow_layout.dart';
import '../editor/coordinates.dart';
import '../editor/drawing.dart';
import '../editor/geometry.dart';
import 'drawing_painter.dart';

/// Make Round's picture in a cycle's popup: three reaction arrows as arcs
/// round a circle, clockwise, with room between them where the structures
/// go, drawn as the drawing draws arcs.
class CyclePicture extends StatelessWidget {
  const CyclePicture({super.key});

  static const size = 22.0;

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _CyclePainter()),
  );
}

class _CyclePainter extends CustomPainter {
  const _CyclePainter();

  /// In points, small, so the heads are large beside the arcs.
  static const _radius = 11.0;
  static const _lineWidth = 1.2;

  /// Of each third of the circle, the part left at each end for a
  /// structure.
  static const _room = 0.22;

  @override
  void paint(Canvas canvas, Size size) {
    const third = 2 * math.pi / 3;
    final arrows = [
      for (var i = 0; i < 3; i++)
        _arc(-math.pi / 2 + i * third + _room, third - 2 * _room),
    ];
    final scale = size.width / (2 * _radius + 3);
    final ops = [
      for (final arrow in arrows)
        for (final op in arrowOps(arrow))
          if (op is LineOp)
            LineOp(op.from, op.to, width: _lineWidth / scale)
          else
            op,
    ];
    final half = size.width / scale / 2;
    DrawingPainter(
      ops,
      scale,
      origin: Point2(-half, -half),
    ).paint(canvas, size);
  }

  /// The arc from [start] round by [sweep], clockwise as seen, on the
  /// circle round the origin of the page. An arrow's angles are
  /// anticlockwise as seen, so they're the other way round.
  static Arrow _arc(double start, double sweep) => Arrow(
    pageToModel(unitAt(start) * _radius),
    pageToModel(unitAt(start + sweep) * _radius),
    tailAngle: sweep / 2,
    headAngle: -sweep / 2,
  );

  @override
  bool shouldRepaint(_CyclePainter oldDelegate) => false;
}

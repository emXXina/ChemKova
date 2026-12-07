// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart' show Arrow, ArrowKind, Point2;
import 'package:material_ui/material_ui.dart';

import '../editor/arrow_layout.dart';
import '../editor/coordinates.dart';
import '../editor/drawing.dart';
import 'drawing_painter.dart';

String arrowName(ArrowKind kind) => switch (kind) {
  ArrowKind.reaction => 'Reaction arrow',
  ArrowKind.equilibrium => 'Equilibrium arrow',
  ArrowKind.resonance => 'Resonance arrow',
  ArrowKind.retrosynthesis => 'Retrosynthesis arrow',
  ArrowKind.fishhook => 'Fishhook arrow',
};

/// An arrow drawn as it will be placed, with lines thick enough to see at
/// this size, an arc turning by [bend] as [Arrow.arc]'s, as the popup of a
/// curved arrow shows its kinds.
class ArrowPicture extends StatelessWidget {
  const ArrowPicture(
    this.kind, {
    super.key,
    this.bend = 0,
    required this.width,
  });

  final ArrowKind kind;
  final double bend;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width / 2,
    child: CustomPaint(painter: _ArrowPainter(kind, bend)),
  );
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.kind, this.bend);

  final ArrowKind kind;
  final double bend;

  /// In points, short, so the head is large beside it.
  static const _length = 24.0;
  static const _lineWidth = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / (_length + 2);
    final arrow = Arrow.arc(
      pageToModel(const Point2(0, 0)),
      pageToModel(const Point2(_length, 0)),
      kind: kind,
      bend: bend,
    );
    final (topLeft, bottomRight) = arrowBounds(arrow);
    final ops = [
      for (final op in arrowOps(arrow))
        if (op is LineOp)
          LineOp(op.from, op.to, width: _lineWidth / scale)
        else
          op,
    ];
    DrawingPainter(
      ops,
      scale,
      // A curve's box centred, as it reaches out to one side.
      origin: Point2(
        -1,
        (topLeft.y + bottomRight.y) / 2 - size.height / scale / 2,
      ),
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) =>
      kind != oldDelegate.kind || bend != oldDelegate.bend;
}

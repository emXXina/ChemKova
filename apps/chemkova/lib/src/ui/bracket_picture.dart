// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/brackets.dart';
import '../editor/drawing.dart';
import 'bond_picture.dart';
import 'drawing_painter.dart';

/// A pair of brackets of [kind] drawn as the canvas draws them, the size of
/// the bond popup's pictures.
class BracketPicture extends StatelessWidget {
  const BracketPicture(this.kind, {super.key});

  final BracketKind kind;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: BondPicture.size,
    child: CustomPaint(painter: _BracketPainter(kind)),
  );
}

class _BracketPainter extends CustomPainter {
  _BracketPainter(this.kind);

  final BracketKind kind;

  /// In points, narrow, so the brackets' shapes are large beside it.
  static const _width = 16.0;
  static const _height = 13.0;

  /// In pixels, thicker than ACS proportions would make lines at this size.
  static const _lineWidth = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width - 2) / (_width + 2);
    final ops = [
      for (final line in bracketOps(kind, (
        topLeft: const Point2(0, 0),
        bottomRight: const Point2(_width, _height),
      )))
        LineOp(line.from, line.to, width: _lineWidth / scale),
    ];
    DrawingPainter(
      ops,
      scale,
      origin: Point2(
        -(size.width / scale - _width) / 2,
        -(size.height / scale - _height) / 2,
      ),
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_BracketPainter oldDelegate) => kind != oldDelegate.kind;
}

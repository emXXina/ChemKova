// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/brackets.dart';
import '../editor/drawing.dart';
import 'bond_picture.dart';
import 'drawing_painter.dart';

/// A pair of brackets of [kind] drawn as the canvas draws them, the size of
/// the bond popup's pictures, with [mark] at the top corner, such as the ‡
/// of a transition state or the sign of a charge.
class BracketPicture extends StatelessWidget {
  const BracketPicture(this.kind, {super.key, this.mark});

  final BracketKind kind;
  final String? mark;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: BondPicture.size,
    child: CustomPaint(painter: _BracketPainter(kind, mark)),
  );
}

class _BracketPainter extends CustomPainter {
  _BracketPainter(this.kind, this.markText);

  final BracketKind kind;
  final String? markText;

  /// In points, narrow, so the brackets' shapes are large beside it.
  static const _width = 16.0;
  static const _height = 13.0;

  /// In pixels, thicker than ACS proportions would make lines at this size.
  static const _lineWidth = 1.2;

  /// In pixels, for the mark.
  static const _fontSize = 11.0;

  @override
  void paint(Canvas canvas, Size size) {
    final mark = markText != null
        ? (TextPainter(
            text: TextSpan(
              text: markText,
              style: const TextStyle(
                color: Colors.black,
                fontFamily: AcsStyle.fontFamily,
                fontFamilyFallback: AcsStyle.fontFamilyFallback,
                fontSize: _fontSize,
                height: 1,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout())
        : null;
    final markWidth = mark == null ? 0.0 : mark.width + 1;
    final scale = (size.width - 2 - markWidth) / (_width + 2);
    final left = (size.width - _width * scale - markWidth) / 2;
    final top = (size.height - _height * scale) / 2;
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
      origin: Point2(-left / scale, -top / scale),
    ).paint(canvas, size);
    if (mark != null) {
      mark.paint(
        canvas,
        Offset(left + _width * scale + 1, math.max(0, top - mark.height / 2)),
      );
      mark.dispose();
    }
  }

  @override
  bool shouldRepaint(_BracketPainter oldDelegate) =>
      kind != oldDelegate.kind || markText != oldDelegate.markText;
}

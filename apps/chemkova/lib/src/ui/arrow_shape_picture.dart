// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import 'bond_picture.dart';
import 'theme.dart';

/// Add Point's picture in the arrow popup: a curve with a point's square on
/// it, as the canvas draws points, and a plus, at the size of the popup's
/// other pictures.
class AddPointPicture extends StatelessWidget {
  const AddPointPicture({super.key});

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: BondPicture.size,
    child: const CustomPaint(painter: _Painter()),
  );
}

class _Painter extends CustomPainter {
  const _Painter();

  static final _line = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final (w, h) = (size.width, size.height);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.12, h * 0.85)
        ..cubicTo(w * 0.25, h * 0.05, w * 0.75, h * 0.05, w * 0.88, h * 0.85),
      _line,
    );
    final square = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.27),
      width: 4.5,
      height: 4.5,
    );
    final plus = Offset(w * 0.86, h * 0.22);
    const across = Offset(3, 0);
    const down = Offset(0, 3);
    canvas
      ..drawRect(square, Paint()..color = Colors.white)
      ..drawRect(
        square,
        Paint()
          ..color = selectionEdge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      )
      ..drawLine(plus - across, plus + across, _line)
      ..drawLine(plus - down, plus + down, _line);
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}

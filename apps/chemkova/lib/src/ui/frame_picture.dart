// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart' show FrameMargins;
import 'package:material_ui/material_ui.dart';

import 'bond_picture.dart';
import 'drawing_painter.dart';

/// A page of a frame's proportions, the size of the bond popup's pictures,
/// with its text area inside: the edge exports cut at solid, the other
/// dashed, as the canvas draws frames.
class FramePicture extends StatelessWidget {
  const FramePicture({
    super.key,
    required this.width,
    required this.height,
    this.margins = FrameMargins.none,
    this.cutAtTextArea = false,
  });

  final double width;
  final double height;
  final FrameMargins margins;
  final bool cutAtTextArea;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: Size(BondPicture.size.width, 20),
    child: CustomPaint(painter: _FramePainter(this)),
  );
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.picture);

  final FramePicture picture;

  static final _line = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;

  /// In pixels.
  static const _guideDash = 2.5;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = ((size.height - 2) / picture.height).clamp(
      0.0,
      (size.width - 2) / picture.width,
    );
    final page = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: picture.width * scale,
      height: picture.height * scale,
    );
    final margins = picture.margins;
    final text = Rect.fromLTRB(
      page.left + margins.left * scale,
      page.top + margins.top * scale,
      page.right - margins.right * scale,
      page.bottom - margins.bottom * scale,
    );
    if (!margins.isNone) {
      canvas.drawPath(
        DrawingPainter.dashedRect(
          picture.cutAtTextArea ? page : text,
          _guideDash,
        ),
        _line,
      );
    }
    canvas.drawRect(picture.cutAtTextArea ? text : page, _line);
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) =>
      picture.width != oldDelegate.picture.width ||
      picture.height != oldDelegate.picture.height ||
      picture.margins != oldDelegate.picture.margins ||
      picture.cutAtTextArea != oldDelegate.picture.cutAtTextArea;
}

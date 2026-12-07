// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import 'bond_picture.dart';

/// What the electron pair and radical buttons make: the atom's element with
/// a pair above it, as two dots, or as a line when Settings → Electron
/// Pairs as Lines draws them so, or with a radical's [single] dot, as the
/// bond popup shows bonds.
class ElectronMarkPicture extends StatelessWidget {
  const ElectronMarkPicture(
    this.symbol, {
    super.key,
    this.lines = false,
    this.single = false,
  });

  final String symbol;
  final bool lines;
  final bool single;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: BondPicture.size,
    child: CustomPaint(painter: _ElectronMarkPainter(symbol, lines, single)),
  );
}

class _ElectronMarkPainter extends CustomPainter {
  _ElectronMarkPainter(this.symbol, this.lines, this.single);

  final String symbol;
  final bool lines;
  final bool single;

  /// In logical pixels, leaving room for the pair above the letters.
  static const _fontSize = 12.0;
  static const _dotRadius = 1.2;
  static const _dotSpacing = 4.0;
  static const _lineHalfLength = 3.5;
  static const _lineWidth = 1.3;

  @override
  void paint(Canvas canvas, Size size) {
    final text = TextPainter(
      text: TextSpan(
        text: symbol,
        style: const TextStyle(
          color: Colors.black,
          fontFamily: AcsStyle.fontFamily,
          fontFamilyFallback: AcsStyle.fontFamilyFallback,
          fontSize: _fontSize,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final x = size.width / 2;
    text.paint(
      canvas,
      Offset(x - text.width / 2, size.height - text.height),
    );
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = _lineWidth
      ..strokeCap = StrokeCap.round;
    const y = _dotRadius + 1;
    if (single) {
      canvas.drawCircle(Offset(x, y), _dotRadius, paint);
    } else if (lines) {
      canvas.drawLine(
        Offset(x - _lineHalfLength, y),
        Offset(x + _lineHalfLength, y),
        paint,
      );
    } else {
      canvas.drawCircle(Offset(x - _dotSpacing / 2, y), _dotRadius, paint);
      canvas.drawCircle(Offset(x + _dotSpacing / 2, y), _dotRadius, paint);
    }
  }

  @override
  bool shouldRepaint(_ElectronMarkPainter old) =>
      old.symbol != symbol || old.lines != lines || old.single != single;
}

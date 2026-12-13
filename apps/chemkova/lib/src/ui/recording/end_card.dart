// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// The icon's colours, as in `design/icon/chemkova.svg`.
const _iconGreen = Color(0xFF1F8A5B);
const _iconInk = Color(0xFF16222C);
const _iconEdge = Color(0xFFD9D6CE);
const _white = Color(0xFFFFFFFF);

const endCardTagline = 'Free · open source · Windows, macOS, Linux';
const endCardAddress = 'chemkova.com';

/// How long the finished drawing shows on its own before the card, on top
/// of the hold every take ends with, so it's seen for a moment.
const endCardDelay = Duration(seconds: 1);

/// How long the card takes to fade in, and how long it shows in all.
const endCardFade = Duration(milliseconds: 400);
const endCardDuration = Duration(seconds: 2);

/// Paints the end card of Shorts over a picture [size] large, as the owner's
/// own card for Shorts has it: a white band across the lower third, fading
/// out at its top and bottom, with the icon above "ChemKova", what it is and
/// its address, all centred, sized by the picture's width. The drawing stays
/// clear above it. [opacity] fades it in.
void paintEndCard(Canvas canvas, Size size, {double opacity = 1}) {
  final unit = size.width;
  TextPainter text(
    String value,
    double fontSize,
    Color color,
    FontWeight weight,
  ) => TextPainter(
    text: TextSpan(
      text: value,
      style: TextStyle(
        fontFamily: 'Arial',
        fontSize: fontSize,
        fontWeight: weight,
        color: color,
        height: 1.15,
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: size.width * 0.94);

  final lines = [
    (text('ChemKova', unit * 0.083, _iconInk, FontWeight.bold), unit * 0.004),
    (
      text(
        endCardTagline,
        unit * 0.034,
        const Color(0xFF4A5560),
        FontWeight.normal,
      ),
      unit * 0.008,
    ),
    (text(endCardAddress, unit * 0.078, _iconGreen, FontWeight.bold), 0.0),
  ];
  final icon = unit * 0.14;
  final iconGap = unit * 0.022;
  final content = lines.fold(
    icon + iconGap,
    (sum, line) => sum + line.$1.height + line.$2,
  );
  final fade = unit * 0.054;
  final centre = size.height * 0.648;
  final solid = Rect.fromLTRB(
    0,
    centre - content / 2,
    size.width,
    centre + content / 2,
  );

  canvas.saveLayer(
    Offset.zero & size,
    Paint()..color = _white.withValues(alpha: opacity),
  );
  final clear = _white.withValues(alpha: 0);
  canvas
    ..drawRect(solid, Paint()..color = _white)
    ..drawRect(
      Rect.fromLTRB(0, solid.top - fade, size.width, solid.top),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, solid.top - fade),
          Offset(0, solid.top),
          [clear, _white],
        ),
    )
    ..drawRect(
      Rect.fromLTRB(0, solid.bottom, size.width, solid.bottom + fade),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, solid.bottom),
          Offset(0, solid.bottom + fade),
          [_white, clear],
        ),
    );

  var top = solid.top;
  _paintIcon(canvas, Rect.fromLTWH((size.width - icon) / 2, top, icon, icon));
  top += icon + iconGap;
  for (final (painter, gap) in lines) {
    painter.paint(canvas, Offset((size.width - painter.width) / 2, top));
    top += painter.height + gap;
    painter.dispose();
  }
  canvas.restore();
}

/// `design/icon/chemkova.svg`, drawn into [rect], whose 100 units it maps.
void _paintIcon(Canvas canvas, Rect rect) {
  canvas
    ..save()
    ..translate(rect.left, rect.top)
    ..scale(rect.width / 100);
  final tile = RRect.fromLTRBR(2, 2, 98, 98, const Radius.circular(22));
  canvas
    ..drawRRect(tile, Paint()..color = _white)
    ..drawRRect(
      tile,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = _iconEdge,
    )
    ..drawPath(
      Path()
        ..moveTo(26, 52.6)
        ..cubicTo(24, 25, 46.5, 12.3, 60.1, 28.4)
        ..cubicTo(69.3, 37.6, 73.9, 50.3, 77.3, 65.2)
        ..lineTo(83.6, 36.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _iconInk,
    )
    ..drawCircle(const Offset(25.5, 73), 8, Paint()..color = _iconGreen)
    ..restore();
}

/// [last] with the end card over it at [opacity], as a new picture; [last]
/// is kept.
ui.Image endCardOver(ui.Image last, {double opacity = 1}) {
  final recorder = ui.PictureRecorder();
  final size = Size(last.width.toDouble(), last.height.toDouble());
  final canvas = Canvas(recorder)..drawImage(last, Offset.zero, Paint());
  paintEndCard(canvas, size, opacity: opacity);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(last.width, last.height);
  picture.dispose();
  return image;
}

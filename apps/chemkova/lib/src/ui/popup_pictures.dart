// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/drawing.dart';

/// ⟵|⟶: a bar where the mirror is, with an arrow out to either side.
class MirrorIconPainter extends CustomPainter {
  const MirrorIconPainter();

  static final _line = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  static final _head = Paint()..color = Colors.black;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final half = size.width / 2;
    canvas.drawLine(
      centre - Offset(0, half * 0.8),
      centre + Offset(0, half * 0.8),
      _line,
    );
    for (final direction in const [-1.0, 1.0]) {
      final tip = centre + Offset(direction * half, 0);
      final back = Offset(direction * half * 0.4, 0);
      canvas
        ..drawLine(
          centre + Offset(direction * half * 0.25, 0),
          tip - back * 0.5,
          _line,
        )
        ..drawPath(
          Path()..addPolygon([
            tip,
            tip - back + Offset(0, -half * 0.3),
            tip - back + Offset(0, half * 0.3),
          ], true),
          _head,
        );
    }
  }

  @override
  bool shouldRepaint(MirrorIconPainter oldDelegate) => false;
}

/// A dashed rectangle with a pointer arrow at its lower right corner.
class SelectIconPainter extends CustomPainter {
  const SelectIconPainter();

  static final _line = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  static final _fill = Paint()..color = Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final box = Rect.fromLTWH(s * 0.08, s * 0.08, s * 0.64, s * 0.64);
    final dash = s * 0.12;
    for (final (from, to) in [
      (box.topLeft, box.topRight),
      (box.topRight, box.bottomRight),
      (box.bottomRight, box.bottomLeft),
      (box.bottomLeft, box.topLeft),
    ]) {
      final length = (to - from).distance;
      final step = (to - from) / length;
      for (var at = 0.0; at < length; at += 2 * dash) {
        canvas.drawLine(
          from + step * at,
          from + step * math.min(at + dash, length),
          _line,
        );
      }
    }
    final tip = Offset(s * 0.5, s * 0.5);
    final pointer = Path()..addPolygon([
      tip,
      tip + Offset(0, s * 0.46),
      tip + Offset(s * 0.13, s * 0.34),
      tip + Offset(s * 0.34, s * 0.34),
    ], true);
    canvas
      ..drawPath(pointer, _fill)
      ..drawPath(pointer, _line);
  }

  @override
  bool shouldRepaint(SelectIconPainter oldDelegate) => false;
}

/// A short zigzag chain with what Add Number or Add Formula puts under
/// it: a bold 1, a bold I for a Roman number, or propane's formula, C₃H₈.
class CaptionPicture extends StatelessWidget {
  const CaptionPicture.number({super.key}) : formula = false, roman = false;

  const CaptionPicture.romanNumber({super.key})
    : formula = false,
      roman = true;

  const CaptionPicture.formula({super.key}) : formula = true, roman = false;

  final bool formula;

  final bool roman;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(26, 22),
    painter: CaptionPainter(formula: formula, roman: roman),
  );
}

class CaptionPainter extends CustomPainter {
  const CaptionPainter({required this.formula, this.roman = false});

  final bool formula;

  final bool roman;

  static final _line = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.3
    ..strokeJoin = StrokeJoin.round;

  /// In logical pixels, the caption under a chain this small.
  static const _fontSize = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    const halfWidth = 7.0;
    const rise = 4.5;
    final middle = size.width / 2;
    canvas.drawPath(
      Path()
        ..moveTo(middle - 2 * halfWidth, 1 + rise)
        ..lineTo(middle - halfWidth, 1)
        ..lineTo(middle, 1 + rise)
        ..lineTo(middle + halfWidth, 1)
        ..lineTo(middle + 2 * halfWidth, 1 + rise),
      _line,
    );
    final parts = formula
        ? const [('C', false), ('3', true), ('H', false), ('8', true)]
        : [(roman ? 'I' : '1', false)];
    final painters = [
      for (final (text, script) in parts)
        (
          TextPainter(
            text: TextSpan(
              text: text,
              style: TextStyle(
                color: Colors.black,
                fontFamily: AcsStyle.fontFamily,
                fontFamilyFallback: AcsStyle.fontFamilyFallback,
                fontSize: script
                    ? _fontSize * LabelLayout.subscriptScale
                    : _fontSize,
                fontWeight: formula ? FontWeight.normal : FontWeight.bold,
                height: 1,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout(),
          script,
        ),
    ];
    final width = painters.fold(0.0, (sum, part) => sum + part.$1.width);
    // Each part's baseline on the caption's, subscripts dropped below it.
    const baseline = 19.0;
    var x = middle - width / 2;
    for (final (painter, script) in painters) {
      final ascent = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      final drop = script ? _fontSize * LabelLayout.subscriptDrop : 0.0;
      painter.paint(canvas, Offset(x, baseline + drop - ascent));
      x += painter.width;
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(CaptionPainter oldDelegate) =>
      formula != oldDelegate.formula || roman != oldDelegate.roman;
}

/// What Save as Template… or Save as Group… keeps: a ring, as the
/// Templates panel shows its templates, or a group's label, Boc, with a
/// round + at its lower right for adding it there.
class SavePicture extends StatelessWidget {
  const SavePicture({super.key, required this.group});

  final bool group;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(26, 20),
    painter: SavePainter(group: group),
  );
}

class SavePainter extends CustomPainter {
  const SavePainter({required this.group});

  final bool group;

  static final _line = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.3
    ..strokeJoin = StrokeJoin.round;
  static final _badge = Paint()..color = Colors.black;
  static final _cross = Paint()
    ..color = Colors.white
    ..strokeWidth = 1.4;

  @override
  void paint(Canvas canvas, Size size) {
    const centre = Offset(10, 10);
    if (group) {
      final painter = TextPainter(
        text: const TextSpan(
          text: 'Boc',
          style: TextStyle(
            color: Colors.black,
            fontFamily: AcsStyle.fontFamily,
            fontFamilyFallback: AcsStyle.fontFamilyFallback,
            fontSize: 11,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        centre - Offset(painter.width / 2, painter.height / 2),
      );
      painter.dispose();
    } else {
      const radius = 8.0;
      canvas.drawPath(
        Path()..addPolygon([
          for (var i = 0; i < 6; i++)
            centre +
                Offset.fromDirection(math.pi / 6 + i * math.pi / 3, radius),
        ], true),
        _line,
      );
    }
    const badge = Offset(21, 15);
    const arm = 2.6;
    canvas
      ..drawCircle(badge, 4.6, _badge)
      ..drawLine(
        badge - const Offset(arm, 0),
        badge + const Offset(arm, 0),
        _cross,
      )
      ..drawLine(
        badge - const Offset(0, arm),
        badge + const Offset(0, arm),
        _cross,
      );
  }

  @override
  bool shouldRepaint(SavePainter oldDelegate) => group != oldDelegate.group;
}

/// Two grey blocks, the items, in one frame with handles at its corners,
/// as drawing programs show a group, or each in a frame of its own.
class GroupIconPainter extends CustomPainter {
  const GroupIconPainter({required this.grouped});

  final bool grouped;

  static final _frame = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  static final _handle = Paint()..color = Colors.black;
  static final _block = Paint()..color = const Color(0xFF8A8A8A);

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 20;
    canvas
      ..save()
      ..scale(unit);
    const blocks = [
      Rect.fromLTRB(3.5, 3.5, 9, 9),
      Rect.fromLTRB(11, 11, 16.5, 16.5),
    ];
    for (final block in blocks) {
      canvas.drawRect(block, _block);
    }
    final frames = grouped
        ? const [Rect.fromLTRB(1.5, 1.5, 18.5, 18.5)]
        : [for (final block in blocks) block.inflate(2)];
    for (final frame in frames) {
      canvas.drawRect(frame, _frame);
      for (final corner in [
        frame.topLeft,
        frame.topRight,
        frame.bottomLeft,
        frame.bottomRight,
      ]) {
        canvas.drawRect(
          Rect.fromCenter(center: corner, width: 2.6, height: 2.6),
          _handle,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(GroupIconPainter oldDelegate) =>
      grouped != oldDelegate.grouped;
}

/// What a picture in the selection popup's second row shows.
enum ArrangePicture { left, centre, right, top, middle, bottom, across, down }

/// Grey bars of different lengths lined up against a black line, on the
/// left, through the middle or on the right, for aligning, or for
/// distributing, a grey block between two black lines, the outermost items
/// that stay, with small double arrows showing the gaps made equal. The
/// top, middle, bottom and down pictures are the others mirrored across
/// the diagonal, so their bars stand up.
class ArrangeIconPainter extends CustomPainter {
  const ArrangeIconPainter(this.picture);

  final ArrangePicture picture;

  static final _line = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  static final _bar = Paint()..color = const Color(0xFF8A8A8A);
  static final _arrowLine = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9;
  static final _head = Paint()..color = Colors.black;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 20;
    final standing = switch (picture) {
      ArrangePicture.top ||
      ArrangePicture.middle ||
      ArrangePicture.bottom ||
      ArrangePicture.down => true,
      _ => false,
    };
    canvas.save();
    if (standing) {
      canvas.transform(
        Float64List.fromList([0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
      );
    }
    canvas.scale(unit);
    Rect bar(double from, double to, double middle, double thickness) =>
        Rect.fromLTRB(from, middle - thickness / 2, to, middle + thickness / 2);
    switch (picture) {
      case ArrangePicture.across || ArrangePicture.down:
        canvas
          ..drawLine(const Offset(1.75, 1), const Offset(1.75, 19), _line)
          ..drawLine(const Offset(18.25, 1), const Offset(18.25, 19), _line)
          ..drawRect(const Rect.fromLTRB(8, 3, 12, 17), _bar);
        for (final (from, to) in const [(2.7, 7.3), (12.7, 17.3)]) {
          _gapArrow(canvas, from, to);
        }
      default:
        final lineAt = switch (picture) {
          ArrangePicture.left || ArrangePicture.top => 1.75,
          ArrangePicture.right || ArrangePicture.bottom => 18.25,
          _ => 10.0,
        };
        for (final (middle, length) in const [
          (4.5, 13.0),
          (10.0, 7.0),
          (15.5, 10.0),
        ]) {
          final (from, to) = switch (lineAt) {
            < 5 => (lineAt + 1, lineAt + 1 + length),
            > 15 => (lineAt - 1 - length, lineAt - 1),
            _ => (10 - length / 2, 10 + length / 2),
          };
          canvas.drawRect(bar(from, to, middle, 3.5), _bar);
        }
        canvas.drawLine(Offset(lineAt, 1), Offset(lineAt, 19), _line);
    }
    canvas.restore();
  }

  /// A small double arrow across a gap at the picture's middle height,
  /// from [from] to [to].
  static void _gapArrow(Canvas canvas, double from, double to) {
    const head = 0.9;
    const y = 10.0;
    canvas.drawLine(Offset(from + head, y), Offset(to - head, y), _arrowLine);
    for (final (tip, back) in [
      (from, from + 1.6 * head),
      (to, to - 1.6 * head),
    ]) {
      canvas.drawPath(
        Path()..addPolygon([
          Offset(tip, y),
          Offset(back, y - 1.4 * head),
          Offset(back, y + 1.4 * head),
        ], true),
        _head,
      );
    }
  }

  @override
  bool shouldRepaint(ArrangeIconPainter oldDelegate) =>
      picture != oldDelegate.picture;
}

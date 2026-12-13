// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../theme.dart' show chemKovaGreen;

/// The pointer's shapes videos draw, as the system pointer itself isn't
/// part of the window's picture.
enum RecordedCursor {
  arrow,
  hand,
  text,
  move,
  crosshair,
  resizeLeftRight,
  resizeUpDown;

  /// The shape for a system pointer's kind, or null for none, as while
  /// typing hides it.
  static RecordedCursor? ofKind(String kind) => switch (kind) {
    'none' => null,
    'click' => hand,
    'text' || 'verticalText' => text,
    'move' || 'allScroll' || 'grab' || 'grabbing' => move,
    'precise' || 'cell' => crosshair,
    'resizeLeftRight' ||
    'resizeColumn' ||
    'resizeLeft' ||
    'resizeRight' => resizeLeftRight,
    'resizeUpDown' || 'resizeRow' || 'resizeUp' || 'resizeDown' => resizeUpDown,
    _ => arrow,
  };
}

/// Where the mouse pointer was in a frame, in the window's logical pixels.
final class RecordedPointer {
  const RecordedPointer(this.position, this.cursor);

  final Offset position;
  final RecordedCursor cursor;

  @override
  bool operator ==(Object other) =>
      other is RecordedPointer &&
      other.position == position &&
      other.cursor == cursor;

  @override
  int get hashCode => Object.hash(position, cursor);
}

/// The shape of the pointer at [position] in [view], in window
/// coordinates, as the system shows it: the first cursor under it that
/// doesn't defer to what's below, found by the same hit test as Flutter's
/// own `MouseTracker`, whose choice is only readable in debug builds.
RecordedCursor? cursorAt(RenderView view, Offset position) {
  final result = HitTestResult();
  RendererBinding.instance.hitTestInView(
    result,
    position,
    view.flutterView.viewId,
  );
  for (final entry in result.path) {
    final Object target = entry.target;
    if (target is! MouseTrackerAnnotation || !target.validForMouseTracker) {
      continue;
    }
    final cursor = target.cursor;
    if (cursor == MouseCursor.defer) continue;
    if (cursor is SystemMouseCursor) return RecordedCursor.ofKind(cursor.kind);
    return RecordedCursor.arrow;
  }
  return RecordedCursor.arrow;
}

/// How much larger than Windows' default pointers videos draw theirs, so
/// they're easy to follow on a phone.
const recordedPointerSize = 1.5;

/// Draws [pointer] on [canvas], whose pixels are [scale] times the
/// window's logical ones, in ChemKova's own style rather than the system's,
/// so every video shows the same pointer, whoever recorded it on whichever
/// system: ChemKova's green outlined in white, with a faint dark edge
/// around it, so it shows on white paper and dark menus alike.
void paintRecordedPointer(
  Canvas canvas,
  RecordedPointer pointer,
  double scale,
) {
  canvas
    ..save()
    ..translate(pointer.position.dx * scale, pointer.position.dy * scale)
    ..scale(scale * recordedPointerSize);
  final (path, filled) = _shape(pointer.cursor);
  Paint stroke(double width, Color color) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width
    ..color = color;
  const edge = Color(0x59000000);
  const white = Color(0xFFFFFFFF);
  if (filled) {
    // A green body in a white rim, as the arrow and the hand are.
    canvas
      ..drawPath(path, stroke(3.4, edge))
      ..drawPath(path, stroke(2, white))
      ..drawPath(path, Paint()..color = chemKovaGreen);
  } else {
    // Green lines in a white rim.
    canvas
      ..drawPath(path, stroke(4.6, edge))
      ..drawPath(path, stroke(3.4, white))
      ..drawPath(path, stroke(1.6, chemKovaGreen));
  }
  canvas.restore();
}

/// Each shape around its hot spot at the origin, as large as Windows'
/// pointers at 100%, before [recordedPointerSize].
(Path, bool) _shape(RecordedCursor cursor) => switch (cursor) {
  RecordedCursor.arrow => (_arrow, true),
  RecordedCursor.hand => (_hand, true),
  RecordedCursor.text => (_text, false),
  RecordedCursor.move => (_fourWays, false),
  RecordedCursor.crosshair => (_crosshair, false),
  RecordedCursor.resizeLeftRight => (_doubleArrow(horizontal: true), false),
  RecordedCursor.resizeUpDown => (_doubleArrow(horizontal: false), false),
};

final _arrow = Path()
  ..moveTo(0, 0)
  ..lineTo(0, 17)
  ..lineTo(4, 13)
  ..lineTo(7, 20)
  ..lineTo(10, 19)
  ..lineTo(7, 12.5)
  ..lineTo(12, 12.5)
  ..close();

/// A hand pointing up with its index finger, the tip at the hot spot.
final Path _hand = () {
  RRect round(double left, double top, double right, double bottom, double r) =>
      RRect.fromLTRBR(left, top, right, bottom, Radius.circular(r));
  final thumb = Path()..addRRect(round(-2, -1, 2, 8, 2));
  final parts = Path()
    ..addRRect(round(-2, 0, 2, 14, 2))
    ..addRRect(round(2, 7, 6, 15, 2))
    ..addRRect(round(6, 8, 10, 16, 2))
    ..addRRect(round(-6, 10, 13, 22, 4))
    ..addRRect(round(10, 9.5, 13.5, 16, 1.75))
    ..addPath(
      thumb,
      Offset.zero,
      matrix4: (Matrix4.translationValues(
        -6,
        13,
        0,
      )..rotateZ(-math.pi / 4)).storage,
    );
  // One outline around the overlapping pieces, rather than each its own.
  return Path.combine(PathOperation.union, parts, Path());
}();

final _text = Path()
  ..moveTo(-3, -8)
  ..quadraticBezierTo(0, -8, 0, -6)
  ..quadraticBezierTo(0, -8, 3, -8)
  ..moveTo(0, -6)
  ..lineTo(0, 6)
  ..moveTo(-3, 8)
  ..quadraticBezierTo(0, 8, 0, 6)
  ..quadraticBezierTo(0, 8, 3, 8);

final _crosshair = Path()
  ..moveTo(-9, 0)
  ..lineTo(9, 0)
  ..moveTo(0, -9)
  ..lineTo(0, 9);

Path _arrowLine(Offset from, Offset to) {
  final direction = (to - from) / (to - from).distance;
  final side = Offset(-direction.dy, direction.dx);
  final back = to - direction * 3.5;
  return Path()
    ..moveTo(from.dx, from.dy)
    ..lineTo(to.dx, to.dy)
    ..moveTo(back.dx + side.dx * 3.5, back.dy + side.dy * 3.5)
    ..lineTo(to.dx, to.dy)
    ..lineTo(back.dx - side.dx * 3.5, back.dy - side.dy * 3.5);
}

final _fourWays = Path()
  ..addPath(_arrowLine(Offset.zero, const Offset(10, 0)), Offset.zero)
  ..addPath(_arrowLine(Offset.zero, const Offset(-10, 0)), Offset.zero)
  ..addPath(_arrowLine(Offset.zero, const Offset(0, 10)), Offset.zero)
  ..addPath(_arrowLine(Offset.zero, const Offset(0, -10)), Offset.zero);

Path _doubleArrow({required bool horizontal}) {
  const end = 10.0;
  final there = horizontal ? const Offset(end, 0) : const Offset(0, end);
  return Path()
    ..addPath(_arrowLine(Offset.zero, there), Offset.zero)
    ..addPath(_arrowLine(Offset.zero, -there), Offset.zero);
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:chemkova_core/chemkova_core.dart' show Point2;

import 'acs_style.dart';
import 'drawing.dart';
import 'export_fonts.dart';
import 'export_layout.dart';
import 'view.dart';

/// An Enhanced Metafile (EMF) of [drawing], the vector format Windows
/// programs such as Word and PowerPoint paste. It's sized in points like the
/// page, so it keeps the ACS sizes. Highlights and warnings are left out.
///
/// Records follow Microsoft's [MS-EMF] specification. Coordinates are in
/// hundredths of a millimetre, the unit of the image's frame: the header
/// describes a reference device with one pixel per 0.01 mm, so the default
/// mapping needs no scaling records.
///
/// Labels are text in Arial. Characters Arial lacks, such as ⇌, are drawn
/// as filled outlines of the glyphs the screen falls back on in [fonts]
/// (see [fontRuns]), as programs showing the image may fall back on
/// another font, or none.
///
/// It's transparent unless [whiteBackground]. Cut at [cutAt], a frame's
/// cutting edge, it's that box, with the drawing clipped to it.
Uint8List writeEmf(
  List<DrawOp> drawing,
  SpanWidth widthOf, {
  bool whiteBackground = false,
  ExportFonts fonts = ExportFonts.none,
  PageBox? cutAt,
}) {
  final layout = ExportLayout(drawing, widthOf, cutAt: cutAt);
  int x(double points) => ((points - layout.left) * _unitsPerPoint).round();
  int y(double points) => ((points - layout.top) * _unitsPerPoint).round();
  int length(double points) => (points * _unitsPerPoint).round();

  final records = _Records();
  final handles = <Object, int>{};
  int handleFor(Object key, void Function(int handle) create) =>
      handles.putIfAbsent(key, () {
        final handle = handles.length + 1;
        create(handle);
        return handle;
      });

  records
    ..add(_setBkMode, [_transparent])
    ..add(_setTextAlign, [_baselineLeft])
    ..add(_setTextColor, [_black]);
  if (layout.cut != null) {
    // The clip's right and bottom edges are left out, like a rectangle's.
    records.add(_intersectClipRect, [
      0,
      0,
      length(layout.width) + 1,
      length(layout.height) + 1,
    ]);
  }
  if (whiteBackground) {
    // GDI leaves out a rectangle's right and bottom edges, so it reaches one
    // unit further to cover the frame.
    records
      ..add(_selectObject, [_stockWhiteBrush])
      ..add(_selectObject, [_stockNullPen])
      ..add(_rectangle, [
        0,
        0,
        length(layout.width) + 1,
        length(layout.height) + 1,
      ]);
  }

  int? selectedPen;
  int? selectedBrush;
  int? selectedFont;
  var windingFill = false;
  int blackBrush() {
    final brush = handleFor(
      'brush',
      (handle) => records.add(_createBrushIndirect, [
        handle, _solidBrush, _black, 0, // No hatch.
      ]),
    );
    if (brush != selectedBrush) {
      records.add(_selectObject, [brush]);
      selectedBrush = brush;
    }
    return brush;
  }

  void selectPen(int width) {
    final pen = handleFor(
      ('pen', width),
      (handle) => records.add(_extCreatePen, [
        handle, 0, 0, 0, 0, // ihPen, then no brush bitmap.
        _geometricRoundPen, width, _solidBrush, _black, 0, 0,
      ]),
    );
    if (pen != selectedPen) {
      records.add(_selectObject, [pen]);
      selectedPen = pen;
    }
  }

  /// A glyph from a fallback font as a filled path, its outline stroked
  /// too where the screen makes up its bold. Its contours may turn either
  /// way, so it's filled by winding, as TrueType fills them.
  void glyph(
    FallbackFont fallback,
    int rune,
    double size,
    double left,
    double baseline,
  ) {
    final contours = glyphOutline(fallback, rune, size, left, baseline);
    if (contours.isEmpty) return;
    if (!windingFill) {
      records.add(_setPolyFillMode, [_winding]);
      windingFill = true;
    }
    blackBrush();
    if (fallback.fakeBold) {
      selectPen(length(fakeBoldWidth(size)));
    } else {
      records.add(_selectObject, [_stockNullPen]);
      selectedPen = null;
    }
    final xs = <int>[];
    final ys = <int>[];
    (int, int) at(Point2 p) {
      final point = (x(p.x), y(p.y));
      xs.add(point.$1);
      ys.add(point.$2);
      return point;
    }

    records.add(_beginPath, []);
    for (final contour in contours) {
      var current = contour.start;
      final (startX, startY) = at(current);
      records.add(_moveToEx, [startX, startY]);
      for (final (:control, :to) in contour.segments) {
        if (control == null) {
          final (toX, toY) = at(to);
          records.add(_lineTo, [toX, toY]);
        } else {
          // A quadratic curve as the cubic one EMF draws.
          Point2 towards(Point2 from) => Point2(
            from.x + 2 / 3 * (control.x - from.x),
            from.y + 2 / 3 * (control.y - from.y),
          );
          final points = [at(towards(current)), at(towards(to)), at(to)];
          records.add(_polyBezierTo, [
            ...[xs.reduce(math.min), ys.reduce(math.min)],
            ...[xs.reduce(math.max), ys.reduce(math.max)],
            3,
            for (final (px, py) in points) ...[px, py],
          ]);
        }
        current = to;
      }
      records.add(_closeFigure, []);
    }
    records
      ..add(_endPath, [])
      ..add(fallback.fakeBold ? _strokeAndFillPath : _fillPath, [
        xs.reduce(math.min),
        ys.reduce(math.min),
        xs.reduce(math.max),
        ys.reduce(math.max),
      ]);
  }

  for (final op in layout.ops) {
    switch (op) {
      case LineOp(:final from, :final to, :final width):
        final pen = handleFor(
          ('pen', length(width)),
          (handle) => records.add(_extCreatePen, [
            handle, 0, 0, 0, 0, // ihPen, then no brush bitmap.
            _geometricRoundPen, length(width), _solidBrush, _black, 0, 0,
          ]),
        );
        if (pen != selectedPen) {
          records.add(_selectObject, [pen]);
          selectedPen = pen;
        }
        records
          ..add(_moveToEx, [x(from.x), y(from.y)])
          ..add(_lineTo, [x(to.x), y(to.y)]);
      case CircleOp(:final centre, :final radius, :final width):
        final pen = handleFor(
          ('pen', length(width)),
          (handle) => records.add(_extCreatePen, [
            handle, 0, 0, 0, 0, // ihPen, then no brush bitmap.
            _geometricRoundPen, length(width), _solidBrush, _black, 0, 0,
          ]),
        );
        if (pen != selectedPen) {
          records.add(_selectObject, [pen]);
          selectedPen = pen;
        }
        // Unfilled, so the circle shows only its outline.
        records.add(_selectObject, [_stockNullBrush]);
        selectedBrush = null;
        records.add(_ellipse, [
          x(centre.x - radius),
          y(centre.y - radius),
          x(centre.x + radius),
          y(centre.y + radius),
        ]);
      case PolygonOp(:final points):
        blackBrush();
        // Without an outline, which would make the shape a line width wider.
        records.add(_selectObject, [_stockNullPen]);
        selectedPen = null;
        final xs = [for (final p in points) x(p.x)];
        final ys = [for (final p in points) y(p.y)];
        records.add(_polygon, [
          ...[xs.reduce(math.min), ys.reduce(math.min)],
          ...[xs.reduce(math.max), ys.reduce(math.max)],
          points.length,
          for (var i = 0; i < points.length; i++) ...[xs[i], ys[i]],
        ]);
      case LabelOp(:final spans):
        final lefts = spanLefts(op, [for (final span in spans) widthOf(span)]);
        for (final (i, span) in spans.indexed) {
          final size = length(spanFontSize(span));
          final baseline = spanBaseline(op, span);
            for (final run in fontRuns(
            span,
            lefts[i],
            widthOf,
            fonts,
            )) {
            if (run.fallback case final fallback?) {
              final rune = run.text.runes.single;
              glyph(fallback, rune, spanFontSize(span), run.left, baseline);
              continue;
            }
            final font = handleFor(
              ('font', size, span.bold, span.italic),
              (handle) => records.addBytes(_extCreateFontIndirectW, [
                ..._int32s([handle]),
                ..._logFont(size, bold: span.bold, italic: span.italic),
              ]),
            );
            if (font != selectedFont) {
              records.add(_selectObject, [font]);
              selectedFont = font;
            }
            records.addBytes(
              _extTextOutW,
              _textOut(x(run.left), y(baseline), [
                for (final char in run.text.split(''))
                  length(widthOf(span.withText(char))),
              ], run.text),
            );
          }
        }
      default:
    }
  }

  final width = length(layout.width);
  final height = length(layout.height);
  return records.finish(width: width, height: height, handles: handles.length);
}

/// 0.01 mm per unit, and 25.4 mm per 72 points.
const _unitsPerPoint = 2540 / 72;

const _polygon = 3;
const _intersectClipRect = 30;
const _polyBezierTo = 5;
const _setPolyFillMode = 19;
const _beginPath = 59;
const _endPath = 60;
const _closeFigure = 61;
const _fillPath = 62;
const _strokeAndFillPath = 63;
const _setBkMode = 18;
const _setTextAlign = 22;
const _setTextColor = 24;
const _moveToEx = 27;
const _selectObject = 37;
const _createBrushIndirect = 39;
const _ellipse = 42;
const _rectangle = 43;
const _lineTo = 54;
const _extCreateFontIndirectW = 82;
const _extTextOutW = 84;
const _extCreatePen = 95;

/// Stock objects, which records select by these indexes without creating
/// them.
const _stockWhiteBrush = 0x80000000;
const _stockNullBrush = 0x80000005;
const _stockNullPen = 0x80000008;

const _transparent = 1;
const _winding = 2;
const _baselineLeft = 24;
const _black = 0;

/// PS_GEOMETRIC with a solid line, round caps and round joins, which are all
/// zero.
const _geometricRoundPen = 0x10000;
const _solidBrush = 0;

/// GM_ADVANCED, in which text records ignore their scale factors.
const _advancedGraphicsMode = 2;

/// A LogFontPanose object: the LOGFONTW that names Arial at [size] units, and
/// the fields after it, left empty, which some readers expect.
List<int> _logFont(int size, {bool bold = false, bool italic = false}) {
  final logFont = ByteData(320)
    ..setInt32(0, -size, Endian.little) // Negative: the em height, not cells.
    ..setInt32(16, bold ? 700 : 400, Endian.little) // FW_BOLD or FW_NORMAL
    ..setUint8(20, italic ? 1 : 0) // lfItalic
    ..setUint8(23, 1); // DEFAULT_CHARSET
  for (final (i, unit) in AcsStyle.fontFamily.codeUnits.indexed) {
    logFont.setUint16(28 + 2 * i, unit, Endian.little);
  }
  return logFont.buffer.asUint8List();
}

/// An EMR_EXTTEXTOUTW record's contents after its type and size, with the
/// advance of each character, so letters sit where the screen draws them.
List<int> _textOut(int x, int baseline, List<int> advances, String text) {
  final units = text.codeUnits;
  const stringOffset = 76;
  final stringBytes = (2 * units.length + 3) & ~3;
  final advanceOffset = stringOffset + stringBytes;
  final body = ByteData(advanceOffset - 8 + 4 * units.length)
    // rclBounds stays empty, which readers ignore.
    ..setInt32(16, _advancedGraphicsMode, Endian.little)
    ..setInt32(28, x, Endian.little)
    ..setInt32(32, baseline, Endian.little)
    ..setUint32(36, units.length, Endian.little)
    ..setUint32(40, stringOffset, Endian.little)
    // fOptions and the clipping rectangle stay empty.
    ..setUint32(64, advanceOffset, Endian.little);
  for (final (i, unit) in units.indexed) {
    body.setUint16(stringOffset - 8 + 2 * i, unit, Endian.little);
  }
  for (final (i, advance) in advances.indexed) {
    body.setInt32(advanceOffset - 8 + 4 * i, advance, Endian.little);
  }
  return body.buffer.asUint8List();
}

/// Signed or not, as stock object indexes such as 0x80000000 don't fit an
/// int32.
List<int> _int32s(List<int> values) {
  final data = ByteData(4 * values.length);
  for (final (i, value) in values.indexed) {
    data.setUint32(4 * i, value & 0xFFFFFFFF, Endian.little);
  }
  return data.buffer.asUint8List();
}

final class _Records {
  final _body = BytesBuilder(copy: false);
  var _count = 0;

  void add(int type, List<int> values) => addBytes(type, _int32s(values));

  /// Every record is a type and its size in bytes, then [contents], whose
  /// length must be a multiple of 4.
  void addBytes(int type, List<int> contents) {
    assert(contents.length % 4 == 0);
    _body
      ..add(_int32s([type, 8 + contents.length]))
      ..add(contents);
    _count++;
  }

  Uint8List finish({
    required int width,
    required int height,
    required int handles,
  }) {
    add(_eof, [0, 16, 20]); // No palette, then the record's own size.
    const headerSize = 108;
    final header = ByteData(headerSize);
    void set(int offset, int value) =>
        header.setInt32(offset, value, Endian.little);
    set(0, _header);
    set(4, headerSize);
    // rclBounds in device pixels and rclFrame in 0.01 mm, which are the
    // same here; both include their right and bottom edges.
    for (final offset in [8, 24]) {
      set(offset + 8, width - 1);
      set(offset + 12, height - 1);
    }
    set(40, 0x464D4520); // " EMF"
    set(44, 0x10000);
    set(48, headerSize + _body.length);
    set(52, _count + 1);
    header.setUint16(56, handles + 1, Endian.little); // Index 0 is reserved.
    // An A4 reference device with one pixel per 0.01 mm.
    set(72, 21000);
    set(76, 29700);
    set(80, 210);
    set(84, 297);
    set(100, 210000);
    set(104, 297000);
    return (BytesBuilder(copy: false)
          ..add(header.buffer.asUint8List())
          ..add(_body.takeBytes()))
        .takeBytes();
  }

  static const _header = 1;
  static const _eof = 14;
}

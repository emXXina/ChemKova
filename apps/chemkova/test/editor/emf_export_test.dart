// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/emf_export.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every character is 6 points wide at full size.
double widthOf(LabelSpan span) =>
    span.text.length * 6 * spanFontSize(span) / 10;

typedef Record = ({int type, ByteData data});

/// Splits an EMF into its records, checking that their sizes add up.
List<Record> recordsOf(Uint8List emf) {
  final bytes = ByteData.sublistView(emf);
  final records = <Record>[];
  var offset = 0;
  while (offset < emf.length) {
    final type = bytes.getUint32(offset, Endian.little);
    final size = bytes.getUint32(offset + 4, Endian.little);
    expect(size % 4, 0);
    records.add((
      type: type,
      data: ByteData.sublistView(emf, offset, offset + size),
    ));
    offset += size;
  }
  expect(offset, emf.length);
  return records;
}

int int32(Record record, int offset) =>
    record.data.getInt32(offset, Endian.little);

const header = 1;
const eof = 14;
const moveTo = 27;
const lineTo = 54;
const createFont = 82;
const textOut = 84;
const intersectClipRect = 30;
const createPen = 95;

void main() {
  test('has a header that matches the records', () {
    final emf = writeEmf([
      const LineOp(Point2(0, 0), Point2(14.4, 0)),
    ], widthOf);
    final records = recordsOf(emf);

    final first = records.first;
    expect(first.type, header);
    expect(int32(first, 40), 0x464D4520);
    expect(int32(first, 48), emf.length);
    expect(int32(first, 52), records.length);
    expect(first.data.getUint16(56, Endian.little), 2); // The pen and index 0.
    expect(records.last.type, eof);
  });

  test('is sized in hundredths of a millimetre', () {
    final records = recordsOf(
      writeEmf([const LineOp(Point2(0, 0), Point2(72, 0))], widthOf),
    );

    // 72 points of line, its round caps and a 2 pt margin on both sides are
    // 76.6 points, which is 27.02 mm.
    final frame = records.first;
    expect(int32(frame, 24 + 8), 2702 - 1);
    final move = records.singleWhere((record) => record.type == moveTo);
    final line = records.singleWhere((record) => record.type == lineTo);
    expect(int32(line, 8) - int32(move, 8), 2540);
  });

  test('cut at a frame, is its box and clips to it', () {
    final records = recordsOf(
      writeEmf(
        [
          const LineOp(Point2(0, 0), Point2(14.4, 0)),
          const LineOp(Point2(0, 50), Point2(14.4, 50)),
        ],
        widthOf,
        cutAt: (topLeft: Point2(-5, -5), bottomRight: Point2(20, 10)),
      ),
    );

    // 25 by 15 points are 8.82 by 5.29 mm.
    expect(int32(records.first, 24 + 8), 882 - 1);
    expect(int32(records.first, 24 + 12), 529 - 1);
    final clip = records.singleWhere(
      (record) => record.type == intersectClipRect,
    );
    expect([for (var i = 8; i <= 20; i += 4) int32(clip, i)], [
      0,
      0,
      883,
      530,
    ]);
    // The line below the box is left out.
    expect(records.where((record) => record.type == lineTo), hasLength(1));
  });

  test('shares one pen between lines of the same width', () {
    final records = recordsOf(
      writeEmf([
        const LineOp(Point2(0, 0), Point2(10, 0)),
        const LineOp(Point2(0, 5), Point2(10, 5)),
      ], widthOf),
    );

    final pen = records.singleWhere((record) => record.type == createPen);
    expect(int32(pen, 32), 21); // 0.6 pt
    expect(records.where((record) => record.type == lineTo), hasLength(2));
  });

  test('writes each label span with its font size and advances', () {
    final records = recordsOf(
      writeEmf([
        const LabelOp(Point2(0, 0), [
          LabelSpan('N'),
          LabelSpan('H'),
          LabelSpan('2', subscript: true),
        ]),
      ], widthOf),
    );

    final fonts = records.where((record) => record.type == createFont);
    expect([for (final font in fonts) -int32(font, 12)], [353, 247]);
    final face = String.fromCharCodes([
      for (var i = 0; i < 5; i++)
        fonts.first.data.getUint16(40 + 2 * i, Endian.little),
    ]);
    expect(face, 'Arial');

    final texts = records.where((record) => record.type == textOut).toList();
    expect(texts, hasLength(3));
    final subscript = texts.last;
    expect(int32(subscript, 44), 1);
    expect(subscript.data.getUint16(76, Endian.little), '2'.codeUnitAt(0));
    // N is centred on the atom, so H starts 3 points to its right, and the
    // subscript 6 points after that.
    expect(int32(texts[2], 36) - int32(texts[1], 36), 212);
    final advance = int32(subscript, int32(subscript, 72));
    expect(advance, 148); // 4.2 points
  });

  test('fills a white background only when asked', () {
    const line = LineOp(Point2(0, 0), Point2(72, 0));
    const rectangle = 43;

    final plain = recordsOf(writeEmf([line], widthOf));
    expect(plain.where((record) => record.type == rectangle), isEmpty);

    final records = recordsOf(writeEmf([line], widthOf, whiteBackground: true));
    final fill = records.singleWhere((record) => record.type == rectangle);
    // The frame is 2702 units wide; GDI leaves out the last unit.
    expect(int32(fill, 16), 2703);
    expect(
      records.indexOf(fill),
      lessThan(records.indexWhere((r) => r.type == moveTo)),
    );
    // The stock white brush and null pen, selected without creating them.
    final selected = [
      for (final record in records.where((record) => record.type == 37))
        record.data.getUint32(8, Endian.little),
    ];
    expect(selected.take(2), [0x80000000, 0x80000008]);
  });

  test('fills polygons with a black brush and no outline', () {
    const polygon = 3;
    const createBrush = 39;
    final records = recordsOf(
      writeEmf([
        const PolygonOp([Point2(0, 0), Point2(72, 1), Point2(72, -1)]),
        const LineOp(Point2(0, 5), Point2(72, 5)),
      ], widthOf),
    );

    final brush = records.singleWhere((record) => record.type == createBrush);
    expect([for (var i = 12; i < 24; i += 4) int32(brush, i)], [0, 0, 0]);
    final shape = records.singleWhere((record) => record.type == polygon);
    expect(int32(shape, 24), 3);
    // The tip, 2.3 pt from the left, past the line's round cap, and 3 from
    // the top, in 0.01 mm.
    expect([int32(shape, 28), int32(shape, 32)], [81, 106]);
    final selected = [
      for (final record in records.where((record) => record.type == 37))
        record.data.getUint32(8, Endian.little),
    ];
    // The brush, the null pen, then the line's pen again.
    expect(selected, [int32(brush, 8), 0x80000008, 1 + int32(brush, 8)]);
  });
}

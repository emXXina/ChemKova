// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

/// A TrueType font file, read as far as embedding it in a PDF needs: which
/// glyph draws each character, how wide it is, the metrics a PDF's font
/// descriptor names, and a copy holding only the glyphs used.
final class TrueTypeFont {
  TrueTypeFont._(this._data, this._tables);

  /// Throws a [FormatException] for a file that isn't a TrueType font with
  /// outlines, such as a PostScript-flavoured OpenType font.
  factory TrueTypeFont.parse(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    try {
      final version = data.getUint32(0);
      if (version != 0x00010000 && version != 0x74727565) {
        throw const FormatException('Not a TrueType font');
      }
      final count = data.getUint16(4);
      final tables = <String, ({int offset, int length})>{};
      for (var i = 0; i < count; i++) {
        final entry = 12 + 16 * i;
        final tag = String.fromCharCodes(bytes, entry, entry + 4);
        final offset = data.getUint32(entry + 8);
        final length = data.getUint32(entry + 12);
        if (offset + length > bytes.length) {
          throw FormatException('The $tag table runs past the end');
        }
        tables[tag] = (offset: offset, length: length);
      }
      for (final tag in _required) {
        if (!tables.containsKey(tag)) {
          throw FormatException('The font has no $tag table');
        }
      }
      return TrueTypeFont._(data, tables).._read();
    } on RangeError {
      throw const FormatException('The font file is cut short');
    }
  }

  static const _required = [
    'cmap',
    'glyf',
    'head',
    'hhea',
    'hmtx',
    'loca',
    'maxp',
  ];

  /// Tables a PDF reader needs to draw the glyphs, as PDF's FontFile2 asks
  /// for; the hinting ones are kept as the glyphs' instructions call them,
  /// and OS/2 and cmap, both small, as some readers check fonts for them.
  static const _embedded = [
    'OS/2',
    'cmap',
    'cvt ',
    'fpgm',
    'glyf',
    'head',
    'hhea',
    'hmtx',
    'loca',
    'maxp',
    'prep',
  ];

  final ByteData _data;
  final Map<String, ({int offset, int length})> _tables;

  late final int unitsPerEm;
  late final int glyphCount;
  late final List<int> _advances;
  late final List<int> _glyphOffsets;
  final _glyphs = <int, int>{};

  /// In font units, as are the other metrics.
  late final ({int xMin, int yMin, int xMax, int yMax}) boundingBox;
  late final int ascent;
  late final int descent;
  late final int capHeight;
  late final double italicAngle;

  /// Such as ArialMT, or null when the font doesn't say.
  late final String? postScriptName;

  /// The OS/2 table's embedding permissions, 0 when it has none.
  late final int embeddingFlags;

  int _offset(String tag) => _tables[tag]!.offset;

  void _read() {
    final head = _offset('head');
    unitsPerEm = _data.getUint16(head + 18);
    boundingBox = (
      xMin: _data.getInt16(head + 36),
      yMin: _data.getInt16(head + 38),
      xMax: _data.getInt16(head + 40),
      yMax: _data.getInt16(head + 42),
    );
    final longOffsets = _data.getInt16(head + 50) == 1;
    glyphCount = _data.getUint16(_offset('maxp') + 4);

    final hhea = _offset('hhea');
    ascent = _data.getInt16(hhea + 4);
    descent = _data.getInt16(hhea + 6);
    final metricCount = _data.getUint16(hhea + 34);
    final hmtx = _offset('hmtx');
    _advances = [
      for (var i = 0; i < glyphCount; i++)
        _data.getUint16(hmtx + 4 * (i < metricCount ? i : metricCount - 1)),
    ];

    final loca = _offset('loca');
    _glyphOffsets = [
      for (var i = 0; i <= glyphCount; i++)
        longOffsets
            ? _data.getUint32(loca + 4 * i)
            : 2 * _data.getUint16(loca + 2 * i),
    ];

    final os2 = _tables['OS/2']?.offset;
    embeddingFlags = os2 == null ? 0 : _data.getUint16(os2 + 8);
    // Only version 2 and later name the capital height.
    capHeight = os2 != null && _data.getUint16(os2) >= 2
        ? _data.getInt16(os2 + 88)
        : (ascent * 0.78).round();
    final post = _tables['post']?.offset;
    italicAngle = post == null ? 0 : _data.getInt32(post + 4) / 65536;
    postScriptName = _readPostScriptName();
    _readCharacterMap();
  }

  /// Whether the font's license, as its embedding flags say, lets it be
  /// embedded in a document that can be printed and viewed. Restricted
  /// fonts and fonts allowing only bitmaps can't.
  bool get allowsEmbedding {
    final flags = embeddingFlags;
    final restricted = flags & 0x000F == 0x0002;
    return !restricted && flags & 0x0200 == 0;
  }

  /// Whether only the whole font may be embedded.
  bool get forbidsSubsetting => embeddingFlags & 0x0100 != 0;

  /// The glyph drawing [rune], or 0, the missing glyph, without one.
  int glyphOf(int rune) => _glyphs[rune] ?? 0;

  /// How far [glyph] moves the pen, in font units.
  int advanceOf(int glyph) => _advances[glyph];

  String? _readPostScriptName() {
    final name = _tables['name']?.offset;
    if (name == null) return null;
    final count = _data.getUint16(name + 2);
    final strings = name + _data.getUint16(name + 4);
    for (var i = 0; i < count; i++) {
      final record = name + 6 + 12 * i;
      if (_data.getUint16(record + 6) != 6) continue;
      final platform = _data.getUint16(record + 0);
      final length = _data.getUint16(record + 8);
      final start = strings + _data.getUint16(record + 10);
      final codes = platform == 1
          ? [for (var j = 0; j < length; j++) _data.getUint8(start + j)]
          : [
              for (var j = 0; j + 1 < length; j += 2)
                _data.getUint16(start + j),
            ];
      final text = String.fromCharCodes(codes);
      // PostScript names hold printable ASCII only.
      if (RegExp(r'^[!-~]+$').hasMatch(text)) return text;
    }
    return null;
  }

  /// Reads the Unicode character map: format 12 for characters beyond the
  /// first plane where there is one, else format 4.
  void _readCharacterMap() {
    final cmap = _offset('cmap');
    final count = _data.getUint16(cmap + 2);
    int? format4;
    int? format12;
    for (var i = 0; i < count; i++) {
      final record = cmap + 4 + 8 * i;
      final platform = _data.getUint16(record);
      final encoding = _data.getUint16(record + 2);
      final subtable = cmap + _data.getUint32(record + 4);
      final unicode =
          platform == 0 ||
          platform == 3 && (encoding == 1 || encoding == 10);
      if (!unicode) continue;
      switch (_data.getUint16(subtable)) {
        case 4:
          format4 ??= subtable;
        case 12:
          format12 ??= subtable;
      }
    }
    if (format12 != null) {
      _readFormat12(format12);
    } else if (format4 != null) {
      _readFormat4(format4);
    } else {
      throw const FormatException('The font has no Unicode character map');
    }
  }

  void _readFormat4(int table) {
    final segments = _data.getUint16(table + 6) ~/ 2;
    final ends = table + 14;
    final starts = ends + 2 * segments + 2;
    final deltas = starts + 2 * segments;
    final ranges = deltas + 2 * segments;
    for (var i = 0; i < segments; i++) {
      final end = _data.getUint16(ends + 2 * i);
      final start = _data.getUint16(starts + 2 * i);
      final delta = _data.getUint16(deltas + 2 * i);
      final rangeAt = ranges + 2 * i;
      final range = _data.getUint16(rangeAt);
      for (var rune = start; rune <= end && rune != 0xFFFF; rune++) {
        var glyph = 0;
        if (range == 0) {
          glyph = (rune + delta) & 0xFFFF;
        } else {
          // The range offset counts from where it's stored itself.
          final at = rangeAt + range + 2 * (rune - start);
          glyph = _data.getUint16(at);
          if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
        }
        if (glyph != 0 && glyph < glyphCount) _glyphs[rune] = glyph;
      }
    }
  }

  void _readFormat12(int table) {
    final groups = _data.getUint32(table + 12);
    for (var i = 0; i < groups; i++) {
      final group = table + 16 + 12 * i;
      final start = _data.getUint32(group);
      final end = _data.getUint32(group + 4);
      final first = _data.getUint32(group + 8);
      for (var rune = start; rune <= end; rune++) {
        final glyph = first + rune - start;
        if (glyph < glyphCount) _glyphs[rune] = glyph;
      }
    }
  }

  ({int offset, int length}) _glyph(int glyph) {
    final start = _offset('glyf') + _glyphOffsets[glyph];
    final length = _glyphOffsets[glyph + 1] - _glyphOffsets[glyph];
    return (offset: start, length: length);
  }

  /// The glyphs a composite glyph, such as é, is built from.
  Iterable<int> _components(int glyph) sync* {
    final (:offset, :length) = _glyph(glyph);
    if (length == 0 || _data.getInt16(offset) >= 0) return;
    var at = offset + 10;
    while (true) {
      final flags = _data.getUint16(at);
      yield _data.getUint16(at + 2);
      at += 4 + (flags & 0x0001 != 0 ? 4 : 2);
      if (flags & 0x0008 != 0) {
        at += 2;
      } else if (flags & 0x0040 != 0) {
        at += 4;
      } else if (flags & 0x0080 != 0) {
        at += 8;
      }
      if (flags & 0x0020 == 0) break;
    }
  }

  /// [glyph]'s outline in font units, y up: closed contours of points on
  /// the curve and quadratic control points between them, as TrueType
  /// draws them, with composite glyphs, such as é, put together.
  List<List<({double x, double y, bool onCurve})>> outline(int glyph) {
    final (:offset, :length) = _glyph(glyph);
    if (length == 0) return const [];
    final contourCount = _data.getInt16(offset);
    if (contourCount < 0) return _compositeOutline(offset);
    final ends = [
      for (var i = 0; i < contourCount; i++)
        _data.getUint16(offset + 10 + 2 * i),
    ];
    final pointCount = ends.isEmpty ? 0 : ends.last + 1;
    var at = offset + 10 + 2 * contourCount;
    at += 2 + _data.getUint16(at); // The instructions.
    final flags = <int>[];
    while (flags.length < pointCount) {
      final flag = _data.getUint8(at++);
      flags.add(flag);
      if (flag & 0x08 != 0) {
        final repeats = _data.getUint8(at++);
        for (var i = 0; i < repeats; i++) {
          flags.add(flag);
        }
      }
    }
    // Each coordinate is a byte or a word, or repeats the last, as the
    // flags say, and counts from the one before.
    List<int> coordinates(int shortBit, int sameBit) {
      final values = <int>[];
      var value = 0;
      for (final flag in flags.take(pointCount)) {
        if (flag & shortBit != 0) {
          final delta = _data.getUint8(at++);
          value += flag & sameBit != 0 ? delta : -delta;
        } else if (flag & sameBit == 0) {
          value += _data.getInt16(at);
          at += 2;
        }
        values.add(value);
      }
      return values;
    }

    final xs = coordinates(0x02, 0x10);
    final ys = coordinates(0x04, 0x20);
    final contours = <List<({double x, double y, bool onCurve})>>[];
    var start = 0;
    for (final end in ends) {
      contours.add([
        for (var i = start; i <= end; i++)
          (
            x: xs[i].toDouble(),
            y: ys[i].toDouble(),
            onCurve: flags[i] & 0x01 != 0,
          ),
      ]);
      start = end + 1;
    }
    return contours;
  }

  /// How deep the composite glyph being put together is inside others. A
  /// damaged font can build a glyph from itself, which would never end.
  var _nesting = 0;

  List<List<({double x, double y, bool onCurve})>> _compositeOutline(
    int offset,
  ) {
    if (_nesting >= 8) return const [];
    _nesting++;
    try {
      return _compositeParts(offset);
    } finally {
      _nesting--;
    }
  }

  List<List<({double x, double y, bool onCurve})>> _compositeParts(
    int offset,
  ) {
    final contours = <List<({double x, double y, bool onCurve})>>[];
    var at = offset + 10;
    while (true) {
      final flags = _data.getUint16(at);
      final component = _data.getUint16(at + 2);
      at += 4;
      final words = flags & 0x0001 != 0;
      final dx = words ? _data.getInt16(at) : _data.getInt8(at);
      final dy = words ? _data.getInt16(at + 2) : _data.getInt8(at + 1);
      at += words ? 4 : 2;
      double f2dot14(int at) => _data.getInt16(at) / 16384;
      var (a, b, c, d) = (1.0, 0.0, 0.0, 1.0);
      if (flags & 0x0008 != 0) {
        a = d = f2dot14(at);
        at += 2;
      } else if (flags & 0x0040 != 0) {
        (a, d) = (f2dot14(at), f2dot14(at + 2));
        at += 4;
      } else if (flags & 0x0080 != 0) {
        (a, b, c, d) = (
          f2dot14(at),
          f2dot14(at + 2),
          f2dot14(at + 4),
          f2dot14(at + 6),
        );
        at += 8;
      }
      // Arguments that are point numbers rather than offsets, which fonts
      // for text hardly use, are read as no offset.
      final offsets = flags & 0x0002 != 0;
      if (component < glyphCount) {
        for (final contour in outline(component)) {
          contours.add([
            for (final point in contour)
              (
                x: a * point.x + c * point.y + (offsets ? dx : 0),
                y: b * point.x + d * point.y + (offsets ? dy : 0),
                onCurve: point.onCurve,
              ),
          ]);
        }
      }
      if (flags & 0x0020 == 0) break;
    }
    return contours;
  }

  /// The font file with only [glyphs], the glyphs they're built from and
  /// the missing glyph drawn, the others left empty, so glyph numbers stay
  /// as they are and a PDF can name them directly. With [forbidsSubsetting],
  /// every glyph is kept.
  Uint8List subset(Iterable<int> glyphs) {
    final kept = {0};
    final queue = [...glyphs];
    while (queue.isNotEmpty) {
      final glyph = queue.removeLast();
      if (glyph >= glyphCount || !kept.add(glyph)) continue;
      queue.addAll(_components(glyph));
    }
    if (forbidsSubsetting) {
      kept.addAll([for (var i = 0; i < glyphCount; i++) i]);
    }

    final glyf = BytesBuilder(copy: false);
    final loca = ByteData(4 * (glyphCount + 1));
    for (var glyph = 0; glyph < glyphCount; glyph++) {
      loca.setUint32(4 * glyph, glyf.length);
      if (!kept.contains(glyph)) continue;
      final (:offset, :length) = _glyph(glyph);
      glyf.add(Uint8List.sublistView(_data, offset, offset + length));
      // Each glyph starts on a 4-byte boundary, as recommended.
      if (glyf.length % 4 != 0) glyf.add(Uint8List(4 - glyf.length % 4));
    }
    loca.setUint32(4 * glyphCount, glyf.length);

    final head = Uint8List.fromList(_table('head'));
    final headData = ByteData.sublistView(head);
    headData.setUint32(8, 0); // checkSumAdjustment, set below.
    headData.setInt16(50, 1); // Long loca offsets.

    final tables = <String, Uint8List>{
      for (final tag in _embedded)
        if (_tables.containsKey(tag)) tag: _table(tag),
      'glyf': glyf.takeBytes(),
      'head': head,
      'loca': loca.buffer.asUint8List(),
    };
    final file = _assemble(tables);
    // So the whole file sums to 0xB1B0AFBA, as the format asks.
    final adjustment = (0xB1B0AFBA - _checksum(file)) & 0xFFFFFFFF;
    final data = ByteData.sublistView(file);
    final headAt = data.getUint32(_directoryOffset(file, 'head'));
    data.setUint32(headAt + 8, adjustment);
    return file;
  }

  Uint8List _table(String tag) {
    final (:offset, :length) = _tables[tag]!;
    return Uint8List.sublistView(_data, offset, offset + length);
  }

  /// Where [tag]'s offset is written in [file]'s table directory.
  static int _directoryOffset(Uint8List file, String tag) {
    final data = ByteData.sublistView(file);
    for (var i = 0; i < data.getUint16(4); i++) {
      final entry = 12 + 16 * i;
      if (String.fromCharCodes(file, entry, entry + 4) == tag) {
        return entry + 8;
      }
    }
    throw StateError('No $tag table');
  }

  /// A font file of [tables], sorted by tag, each padded to 4 bytes.
  static Uint8List _assemble(Map<String, Uint8List> tables) {
    final tags = tables.keys.toList()..sort();
    var power = 1;
    var log = 0;
    while (power * 2 <= tags.length) {
      power *= 2;
      log++;
    }
    final header = ByteData(12 + 16 * tags.length)
      ..setUint32(0, 0x00010000)
      ..setUint16(4, tags.length)
      ..setUint16(6, 16 * power)
      ..setUint16(8, log)
      ..setUint16(10, 16 * tags.length - 16 * power);
    var offset = header.lengthInBytes;
    final body = BytesBuilder(copy: false);
    for (final (i, tag) in tags.indexed) {
      final table = tables[tag]!;
      final entry = 12 + 16 * i;
      for (var j = 0; j < 4; j++) {
        header.setUint8(entry + j, tag.codeUnitAt(j));
      }
      header
        ..setUint32(entry + 4, _checksum(table))
        ..setUint32(entry + 8, offset)
        ..setUint32(entry + 12, table.length);
      final padded = (table.length + 3) & ~3;
      body
        ..add(table)
        ..add(Uint8List(padded - table.length));
      offset += padded;
    }
    return (BytesBuilder(copy: false)
          ..add(header.buffer.asUint8List())
          ..add(body.takeBytes()))
        .takeBytes();
  }

  /// The sum of [bytes] as big-endian 32-bit numbers, the last one padded.
  static int _checksum(Uint8List bytes) {
    var sum = 0;
    for (var i = 0; i < bytes.length; i += 4) {
      var word = 0;
      for (var j = 0; j < 4; j++) {
        word = word << 8 | (i + j < bytes.length ? bytes[i + j] : 0);
      }
      sum = (sum + word) & 0xFFFFFFFF;
    }
    return sum;
  }
}

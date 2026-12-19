// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/anchored_arrows.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../benchmark/frames.dart';

/// Every arrow and text of [editor]'s drawing as numbers, and what's drawn
/// while a gesture goes on by its size.
List<Object?> _laidOut(Editor editor) => [
  editor.drawing.length,
  for (final arrow in editor.document.arrows.values) ...[
    arrow.tail.x,
    arrow.tail.y,
    arrow.head.x,
    arrow.head.y,
    arrow.tailAngle,
    arrow.headAngle,
    arrow.tailReach,
    arrow.headReach,
  ],
  for (final text in editor.document.texts.values) ...[
    text.position.x,
    text.position.y,
  ],
];

/// Drags from [from] in steps, dropping after each and undoing it, and
/// gives what was laid out after every drop.
List<List<Object?>> _dragged(Editor editor, Point2 from) {
  final seen = <List<Object?>>[];
  for (var i = 1; i <= 12; i++) {
    final to = from + Point2(6 + i * 4.1, 5 + 14 * math.sin(i / 2));
    editor
      ..press(from)
      ..move(from + const Point2(6, 3))
      ..drawing
      ..move(to)
      ..drawing
      ..release(to);
    seen.add(_laidOut(editor));
    editor.undo();
    seen.add(_laidOut(editor));
  }
  return seen;
}

Point2 _pageOf(Editor editor, int atomId) =>
    modelToPage(editor.molecule.atoms[atomId]!.position);

void main() {
  // The curves found before are kept by what they were found from, so a
  // run that keeps them must lay everything out as one that works each
  // out afresh, and so must a second run, which finds most of them kept.
  final gestures = <String, List<List<Object?>> Function(Editor)>{
    'a structure dragged': (editor) {
      final bond = editor.molecule.bonds.values.first;
      return _dragged(
        editor,
        (_pageOf(editor, bond.begin) + _pageOf(editor, bond.end)) * 0.5,
      );
    },
    'a text dragged': (editor) => _dragged(
      editor,
      modelToPage(editor.document.texts.values.first.position),
    ),
    'a bond drawn': (editor) =>
        _dragged(editor, _pageOf(editor, editor.molecule.atoms.keys.first)),
    'everything dragged': (editor) {
      editor.selectAll();
      final bond = editor.molecule.bonds.values.first;
      return _dragged(
        editor,
        (_pageOf(editor, bond.begin) + _pageOf(editor, bond.end)) * 0.5,
      );
    },
  };
  for (final MapEntry(key: name, value: gesture) in gestures.entries) {
    test('$name lays out the same with the curves found before kept', () {
      addTearDown(() => keepsClearedCurves = true);
      keepsClearedCurves = false;
      final afresh = gesture(scheme(2));
      keepsClearedCurves = true;
      expect(gesture(scheme(2)), afresh);
      expect(gesture(scheme(2)), afresh);
    });
  }
}

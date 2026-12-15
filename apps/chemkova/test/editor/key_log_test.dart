// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/key_log.dart';
import 'package:flutter_test/flutter_test.dart';

final _start = DateTime(2026, 12, 9, 10);

DateTime _at(int milliseconds) =>
    _start.add(Duration(milliseconds: milliseconds));

/// Each stroke as one line, such as "Ctrl+Z ×2", "Br" or "Shift + drag".
List<String> _shown(KeyLog log) => [
  for (final stroke in log.strokes) _line(stroke),
];

String _line(KeyStroke stroke) {
  final parts = [
    if (stroke.done case final done?) '$done ${stroke.chosen}',
    ?stroke.typed,
    if (stroke.keys.isNotEmpty) stroke.keys.join('+'),
    ?stroke.pointer,
  ];
  final count = stroke.count > 1 ? ' ×${stroke.count}' : '';
  return parts.join(' + ') + count;
}

void main() {
  test('letters typed one after another make one stroke, as Br', () {
    final log = KeyLog()
      ..modifierDown(['Shift'], _at(0))
      ..typed('B', _at(50))
      ..modifierUp([], _at(100))
      ..typed('r', _at(300));
    expect(_shown(log), ['Br']);
  });

  test('a pause starts a new word', () {
    final log = KeyLog()
      ..typed('N', _at(0))
      ..typed('a', _at(200))
      ..typed('O', _at(3000));
    expect(_shown(log), ['Na', 'O']);
  });

  test('Backspace shows in the word it corrects, and alone otherwise', () {
    final log = KeyLog()
      ..typed('B', _at(0))
      ..typed('t', _at(100))
      ..backspace(_at(200))
      ..typed('r', _at(300))
      ..backspace(_at(5000));
    expect(_shown(log), ['Bt⌫r', 'Backspace']);
  });

  test('modifiers held for a key become part of it, and repeats count', () {
    final log = KeyLog()
      ..modifierDown(['Ctrl'], _at(0))
      ..pressed(['Ctrl', 'Z'], _at(100))
      ..pressed(['Ctrl', 'Z'], _at(400))
      ..modifierUp([], _at(500))
      ..modifierDown(['Ctrl'], _at(700))
      ..pressed(['Ctrl', 'Z'], _at(800));
    expect(_shown(log), ['Ctrl+Z ×3']);
  });

  test('a modifier pressed alone stays shown once it goes up', () {
    final log = KeyLog()
      ..modifierDown(['Shift'], _at(0))
      ..modifierUp([], _at(400));
    expect(_shown(log), ['Shift']);
    expect(log.strokes.single.open, isFalse);
  });

  test('a second modifier joins the first while no other key went down', () {
    final log = KeyLog()
      ..modifierDown(['Ctrl'], _at(0))
      ..modifierDown(['Ctrl', 'Shift'], _at(50))
      ..pressed(['Ctrl', 'Shift', 'S'], _at(100));
    expect(_shown(log), ['Ctrl+Shift+S']);
  });

  test('releasing one of two held modifiers adds nothing', () {
    final log = KeyLog()
      ..modifierDown(['Ctrl'], _at(0))
      ..modifierDown(['Ctrl', 'Shift'], _at(50))
      ..pressed(['Ctrl', 'Shift', 'S'], _at(100))
      ..modifierUp(['Ctrl'], _at(200))
      ..modifierUp([], _at(300));
    expect(_shown(log), ['Ctrl+Shift+S']);
  });

  test('a click with Shift held turns into a drag in the same stroke', () {
    final log = KeyLog()
      ..modifierDown(['Shift'], _at(0))
      ..pointer('click', ['Shift'], _at(100))
      ..pointer('drag', ['Shift'], _at(150))
      ..pointer('drag', ['Shift'], _at(200));
    expect(_shown(log), ['Shift + drag']);
  });

  test('a click held to pick something up turns into a long drag', () {
    final log = KeyLog()
      ..modifierDown(['Shift'], _at(0))
      ..pointer('click', ['Shift'], _at(100))
      ..pointer('long drag', ['Shift'], _at(700))
      ..pointer('long drag', ['Shift'], _at(750));
    expect(_shown(log), ['Shift + long drag']);
  });

  test('different keys make different strokes, the oldest going first', () {
    final log = KeyLog(limit: 3)
      ..pressed(['Enter'], _at(0))
      ..pressed(['Esc'], _at(100))
      ..typed('C', _at(200))
      ..pressed(['Delete'], _at(300));
    expect(_shown(log), ['Esc', 'C', 'Delete']);
  });

  test('keys let go of are greyed out but still shown', () {
    final log = KeyLog()
      ..modifierDown(['Ctrl'], _at(0))
      ..pressed(['Ctrl', 'Z'], _at(100));
    expect(log.settle({'Ctrl', 'Z'}, pressing: false, now: _at(100)), isFalse);
    expect(log.strokes.single.held, isTrue);
    // Ctrl, still held, keeps Ctrl+Z shown as pressed.
    log.settle({'Ctrl'}, pressing: false, now: _at(200));
    expect(log.strokes.single.held, isTrue);
    expect(log.settle({}, pressing: false, now: _at(300)), isTrue);
    expect(log.strokes.single.held, isFalse);
    expect(_shown(log), ['Ctrl+Z']);
  });

  test('a drag with Shift is greyed out once the button goes up', () {
    final log = KeyLog()
      ..pointer('click', ['Shift'], _at(0))
      ..pointer('drag', ['Shift'], _at(100));
    log.settle({'Shift'}, pressing: true, now: _at(200));
    expect(log.strokes.single.held, isTrue);
    log.settle({'Shift'}, pressing: false, now: _at(300));
    expect(log.strokes.single.held, isFalse);
  });

  test('Shift let go of during a drag greys out Shift + drag at once', () {
    final log = KeyLog()
      ..pointer('click', ['Shift'], _at(0))
      ..pointer('drag', ['Shift'], _at(100));
    log.settle({}, pressing: true, now: _at(200));
    expect(log.strokes.single.held, isFalse);

    // Pressed again while still dragging, it's the same stroke, held again.
    log
      ..modifierDown(['Shift'], _at(300))
      ..pointer('drag', ['Shift'], _at(350))
      ..settle({'Shift'}, pressing: true, now: _at(350));
    expect(_shown(log), ['Shift + drag']);
    expect(log.strokes.single.held, isTrue);
  });

  test('letters are held while being typed, until the pause', () {
    final log = KeyLog()
      ..typed('B', _at(0))
      ..typed('r', _at(300));
    log.settle({}, pressing: false, now: _at(400));
    expect(log.strokes.single.held, isTrue);
    expect(log.nextSettle, _at(1500));
    log.settle({}, pressing: false, now: _at(1600));
    expect(log.strokes.single.held, isFalse);
    expect(log.nextSettle, isNull);
  });

  test('what a file dialog did is a line of its own, new until the pause', () {
    final log = KeyLog()
      ..modifierDown(['Ctrl'], _at(0))
      ..pressed(['Ctrl', 'O'], _at(100))
      ..dialogDone('Opened', 'aspirin.chemkova', _at(5000))
      ..pressed(['Ctrl', 'O'], _at(5100));
    expect(_shown(log), [
      'Ctrl+O',
      'Opened aspirin.chemkova',
      'Ctrl+O',
    ]);
    final line = log.strokes[1];
    log.settle({}, pressing: false, now: _at(5500));
    expect(line.held, isTrue);
    expect(log.nextSettle, _at(6200));
    log.settle({}, pressing: false, now: _at(6300));
    expect(line.held, isFalse);
  });

  test('strokes go after lingering, except modifiers still held', () {
    final log = KeyLog(linger: const Duration(seconds: 2))
      ..pressed(['Enter'], _at(0))
      ..modifierDown(['Shift'], _at(1000));
    expect(log.nextExpiry, _at(2000));
    expect(log.expire(_at(1500)), isFalse);
    expect(log.expire(_at(2500)), isTrue);
    expect(_shown(log), ['Shift']);
    expect(log.nextExpiry, isNull);
  });
}

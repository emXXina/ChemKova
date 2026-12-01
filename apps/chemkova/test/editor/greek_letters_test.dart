// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/greek_letters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds the command that ends at the caret', () {
    expect(greekCommandBefore(r'5 \mu', 5), (start: 2, letter: 'μ'));
    expect(greekCommandBefore(r'\alpha\Delta', 12), (start: 6, letter: 'Δ'));
    expect(greekCommandBefore(r'\alpha\Delta', 6), (start: 0, letter: 'α'));
  });

  test('needs a complete command of LaTeX', () {
    expect(greekCommandBefore(r'\alph', 5), isNull);
    expect(greekCommandBefore('alpha', 5), isNull);
    expect(greekCommandBefore(r'\Alpha', 6), isNull);
    expect(greekCommandBefore(r'\', 1), isNull);
    expect(greekCommandBefore('', 0), isNull);
  });

  test('no name starts another, so a complete one is never cut short', () {
    for (final name in greekLetters.keys) {
      for (final other in greekLetters.keys) {
        if (other != name) expect(other.startsWith(name), isFalse);
      }
    }
  });
}

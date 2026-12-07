// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/latex_symbols.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds the command that ends at the caret', () {
    expect(symbolCommandBefore(r'5 \mu', 5), (start: 2, symbol: 'μ'));
    expect(symbolCommandBefore(r'\alpha\Delta', 12), (start: 6, symbol: 'Δ'));
    expect(symbolCommandBefore(r'\alpha\Delta', 6), (start: 0, symbol: 'α'));
    expect(symbolCommandBefore(r'\Delta G\ddagger', 16), (
      start: 8,
      symbol: '‡',
    ));
    expect(symbolCommandBefore(r'\dagger', 7), (start: 0, symbol: '†'));
  });

  test('needs a complete command of LaTeX', () {
    expect(symbolCommandBefore(r'\alph', 5), isNull);
    expect(symbolCommandBefore('alpha', 5), isNull);
    expect(symbolCommandBefore(r'\Alpha', 6), isNull);
    expect(symbolCommandBefore(r'\', 1), isNull);
    expect(symbolCommandBefore('', 0), isNull);
  });

  test('no name starts another, so a complete one is never cut short', () {
    for (final name in latexSymbols.keys) {
      for (final other in latexSymbols.keys) {
        if (other != name) expect(other.startsWith(name), isFalse);
      }
    }
  });
}

// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/latex_symbols.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('writes every command in a text as its symbol', () {
    expect(withSymbolCommands(r'\mu-Cl'), 'μ-Cl');
    expect(withSymbolCommands(r'\DeltaG\ddagger'), 'ΔG‡');
    expect(withSymbolCommands(r'\alph \Alpha \'), r'\alph \Alpha \');
    expect(withSymbolCommands('alpha'), 'alpha');
  });

  test('no name starts another, so a complete one is never cut short', () {
    for (final name in latexSymbols.keys) {
      for (final other in latexSymbols.keys) {
        if (other != name) expect(other.startsWith(name), isFalse);
      }
    }
  });
}

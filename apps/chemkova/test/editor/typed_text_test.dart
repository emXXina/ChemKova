// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/atom_label.dart';
import 'package:chemkova/src/editor/text_format.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// _ before a subscript character and ^ before a superscript one.
String marked(StyledText styled) => [
  for (final (i, char) in styled.text.split('').indexed)
    switch (styled.styles[i].script) {
      TextScript.subscript => '_$char',
      TextScript.superscript => '^$char',
      TextScript.normal => char,
    },
].join();

String formatted(String typed) => marked(StyledText.plain(typed).formatted);

/// What an atom's label makes of [typed], written as [marked] writes texts.
String onAnAtom(String typed) {
  final read = readLabel(typed);
  final label = StringBuffer();
  for (final (text, script) in labelScripts(read.rest)) {
    for (final char in text.split('')) {
      label.write(switch (script) {
        TextScript.subscript => '_$char',
        TextScript.superscript => '^$char',
        TextScript.normal => char,
      });
    }
  }
  final count = read.charge.abs();
  if (count > 1) label.write('^$count');
  if (count > 0) label.write(read.charge > 0 ? '^+' : '^−');
  return label.toString();
}

void main() {
  group('a typed text is drawn', () {
    test('with every word as a formula where it reads as one', () {
      expect(formatted('k2co3'), 'K_2CO_3');
      expect(formatted('k2co3 in thf, rt'), 'K_2CO_3 in THF, rt');
      expect(formatted('pd(pph3)4'), 'Pd(PPh_3)_4');
      expect(formatted('co2m'), 'CO_2m');
    });

    test('with counts lowered after an R, and R^1 raised', () {
      expect(formatted('R2NH'), 'R_2NH');
      expect(formatted('R^1 = Me'), 'R^1 = Me');
    });

    test('with a count before a plus as the label reads it', () {
      expect(formatted('NH4+'), 'NH_4^+');
      expect(formatted('Cu2+'), 'Cu^2^+');
      expect(formatted('cu2+'), 'Cu^2^+');
      expect(formatted('CF3+'), 'CF_3^+');
      expect(formatted('[Fe(CN)6]4+'), '[Fe(CN)_6]^4^+');
    });

    test('with a minus after a formula as a hyphen, unless raised', () {
      expect(formatted('Cl-'), 'Cl-');
      expect(formatted('Cl^-'), 'Cl^−');
      expect(formatted('n-BuLi'), 'n-BuLi');
    });

    test('with mass numbers raised, but no counts of molecules', () {
      expect(formatted('13C NMR'), '^1^3C NMR');
      expect(formatted('13CO2'), '^1^3CO_2');
      expect(formatted('[18O]'), '[^1^8O]');
      expect(formatted('2H'), '^2H');
      expect(formatted('2H2O'), '2H_2O');
      expect(formatted('2NH3'), '2NH_3');
      expect(formatted('2h'), '2h');
    });

    test('with ^ and _ raising and lowering, braces running to the end', () {
      expect(formatted('x^{ab}c'), 'x^a^bc');
      expect(formatted('L_nPd^{(0'), 'L_nPd^(^0');
      expect(formatted('L_nPd^{(0)}'), 'L_nPd^(^0^)');
      expect(formatted('x^{a b} c'), 'x^a^ ^b c');
      expect(formatted('a_{}'), 'a_{}');
    });

    test('with LaTeX commands as their symbols', () {
      expect(formatted(r'\alpha-D'), 'α-D');
      expect(formatted(r'\DeltaG'), 'ΔG');
      expect(formatted(r'\nothing'), r'\nothing');
    });

    test('with dashes and fractions', () {
      expect(formatted('-78 C'), '−78 C');
      expect(formatted('0-5 C'), '0–5 C');
      expect(formatted('C-H'), 'C—H');
      expect(formatted('1/2 O2'), '^1⁄_2 O_2');
    });

    test('with each character in its bold, italic or small capitals', () {
      final typed = StyledText.fromRuns(const [
        TextRun('1', bold: true),
        TextRun(' co2 '),
        TextRun('x^2', italic: true),
      ]);
      final runs = typed.formatted.toRuns();
      expect(runs.first.bold, isTrue);
      expect(runs.first.text, '1');
      expect(runs.last.italic, isTrue);
      expect(runs.last.script, TextScript.superscript);
      expect(typed.formatted.text, '1 CO2 x2');
    });
  });

  group('braces', () {
    test('turn formatting off for what is in them, and are not drawn', () {
      expect(formatted('{SN2}'), 'SN2');
      expect(formatted('k2co3 {sn2} co2'), 'K_2CO_3 sn2 CO_2');
      expect(formatted(r'{x^2 \alpha a--b}'), r'x^2 \alpha a--b');
      expect(formatted('{co2\nch3}'), 'co2\nch3');
    });

    test('run to the end while they are not closed', () {
      expect(formatted('k2co3 {sn2 co2'), 'K_2CO_3 sn2 co2');
      expect(formatted('{'), '');
    });

    test('in two pairs after a ^ or _ raise or lower text as typed', () {
      expect(formatted('x^{{co2}}'), 'x^c^o^2');
      expect(formatted('x_{{a-b}} rt'), 'x_a_-_b rt');
      expect(formatted('x^{{co2'), 'x^c^o^2');
      expect(formatted('x^{{co2}'), 'x^c^o^2');
    });
  });

  group('a text that did not keep how it was typed', () {
    StyledText typedFor(String drawn) {
      final runs = <TextRun>[];
      var script = TextScript.normal;
      for (final char in drawn.split('')) {
        if (char == '_') {
          script = TextScript.subscript;
        } else if (char == '^') {
          script = TextScript.superscript;
        } else {
          runs.add(TextRun(char, script: script));
          script = TextScript.normal;
        }
      }
      final typed = StyledText.typedFor(runs);
      expect(marked(typed.formatted), drawn, reason: typed.text);
      return typed;
    }

    test('is typed as it is where that is drawn the same', () {
      expect(typedFor('K_2CO_3 in THF').text, 'K2CO3 in THF');
      expect(typedFor('−78 °C, 2 h').text, '−78 °C, 2 h');
      expect(typedFor('NH_4^+').text, 'NH4+');
    });

    test('takes ^ and _ where it is not', () {
      expect(typedFor('R^1 = Me').text, 'R^1 = Me');
      expect(typedFor('NH^4^+').text, 'NH^{4+}');
      expect(typedFor('S_N2').text, 'S_N{2}');
      expect(typedFor('Cl^−').text, 'Cl^−');
    });

    test('takes braces where nothing else keeps it as drawn', () {
      expect(typedFor('SN2 and CO_2').text, '{SN2} and CO2');
      expect(typedFor('ch3').text, '{ch3}');
      expect(typedFor('thf').text, '{thf}');
    });

    test('keeps bold, italic and small capitals', () {
      final typed = StyledText.typedFor(const [
        TextRun('1', bold: true),
        TextRun(' R'),
        TextRun('1', script: TextScript.superscript, italic: true),
      ]);
      expect(typed.text, '1 R^1');
      expect(typed.styles.first.bold, isTrue);
      expect(typed.styles.last.italic, isTrue);
      expect(
        typed.styles.every((style) => style.script == TextScript.normal),
        isTrue,
      );
    });
  });

  test('texts and atom labels read the same text the same way', () {
    final differing = <String, ({String text, String label})>{};
    for (final typed in [
      'CH3',
      'ch3',
      'co2me',
      'NH4+',
      'nh4+',
      'Cu2+',
      'Fe3+',
      'CF3',
      'R2',
      'R^1',
      'NR^1R^2',
      'x^{ab}',
      'L_nPd^{(0',
      'L_nPd^{(0)}',
      '{SN2}',
      '{co}',
      'x^{{ab}}',
      'k2 {co',
      'k2co3 {sn2}',
      r'\mu-Cl',
      'a_{}',
    ]) {
      if (formatted(typed) != onAnAtom(typed)) {
        differing[typed] = (text: formatted(typed), label: onAnAtom(typed));
      }
    }
    expect(differing, isEmpty);
  });
}

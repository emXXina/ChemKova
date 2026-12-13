// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/text_format.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// [text] typed one character at a time.
StyledText typed(String text, [StyledText? start]) {
  var styled = start ?? StyledText.empty;
  for (var i = 0; i < text.length; i++) {
    styled = styled.edited(styled.text + text[i]);
  }
  return styled;
}

/// _ before a subscript character and ^ before a superscript one.
String marked(StyledText styled) => [
  for (final (i, char) in styled.text.split('').indexed)
    switch (styled.styles[i].script) {
      TextScript.subscript => '_$char',
      TextScript.superscript => '^$char',
      TextScript.normal => char,
    },
].join();

void main() {
  test('without auto-styling, typing is only bold where its text is', () {
    var styled = StyledText.fromRuns(const [TextRun('1', bold: true)]);
    for (final char in 'cu2+'.split('')) {
      styled = styled.edited(styled.text + char, autoStyle: false);
    }
    expect(marked(styled), '1cu2+');
    expect(styled.styles.every((style) => style.bold), isTrue);
    expect(
      StyledText.fromRuns(const [TextRun('3', bold: true)])
          .edited('ch2', autoStyle: false)
          .styles
          .every((style) => style.bold),
      isTrue,
    );
  });

  test('a bold number typed over stays bold', () {
    final number = StyledText.fromRuns(const [TextRun('3', bold: true)]);

    final retyped = number.edited('5').edited('5a');
    expect(retyped.styles.every((style) => style.bold), isTrue);
    expect(StyledText.fromRuns(const [TextRun('3')]).edited('5').styles, [
      CharStyle.plain,
    ]);
  });

  test('writes digits in formulas as subscripts', () {
    expect(marked(typed('K2CO3')), 'K_2CO_3');
    expect(marked(typed('Pd(PPh3)4')), 'Pd(PPh_3)_4');
    expect(marked(typed('[Rh(cod)Cl]2')), '[Rh(cod)Cl]_2');
    expect(marked(typed('CH2Cl2, 12 h')), 'CH_2Cl_2, 12 h');
  });

  test('raises the numbers of R groups', () {
    expect(marked(typed('R1 = Me')), 'R^1 = Me');
    expect(marked(typed('R12, R2 = H')), 'R^1^2, R^2 = H');
    expect(marked(typed('CR3')), 'CR_3');
    expect(marked(typed('PhR2')), 'PhR_2');
  });

  test('leaves numbers that stand alone on the line', () {
    expect(marked(typed('1a')), '1a');
    expect(marked(typed('80 °C, 2.5 equiv')), '80 °C, 2.5 equiv');
    expect(marked(typed('−78 °C')), '−78 °C');
  });

  test('writes plus charges as superscripts, with their digits', () {
    expect(marked(typed('Na+')), 'Na^+');
    expect(marked(typed('Cu2+')), 'Cu^2^+');
    expect(marked(typed('Cu++')), 'Cu^+^+');
    expect(marked(typed('[Fe(CN)6]3+')), '[Fe(CN)_6]^3^+');
  });

  test('never raises a typed minus', () {
    for (final text in [
      'Cl-', 'O--', 'e-', 'Na+ + Cl-', 'n-BuLi', 'H2O-THF', 'C-1', //
      'E-2-butene', 'Ein- und Ausgang', 'pre- and post-', 'Right-click',
    ]) {
      final styled = typed(text);
      for (final (i, char) in styled.text.split('').indexed) {
        if (char != '-') continue;
        expect(styled.styles[i].script, TextScript.normal, reason: text);
      }
    }
    expect(marked(typed('H2O-THF')), 'H_2O-THF');
    expect(marked(typed('O2-')), 'O_2-');
    expect(marked(typed('[Fe(CN)6]3-')), '[Fe(CN)_6]_3-');
    expect(marked(typed('Right click').edited('Right-click')), 'Right-click');
  });

  test('keeps the style of text that stays when typing in the middle', () {
    final styled = typed('K2CO3').edited('K2CO34');
    expect(marked(styled), 'K_2CO_3_4');
    expect(marked(styled.edited('K2O34')), 'K_2O_3_4');
  });

  test('pasted text is formatted as if typed', () {
    expect(marked(StyledText.empty.edited('Et3N')), 'Et_3N');
  });

  test('a typing style chosen by hand wins over the formatting rules', () {
    final styled = StyledText.plain(
      'S',
    ).edited('SN', typingStyle: const CharStyle(script: TextScript.subscript));
    expect(marked(styled), 'S_N');
    expect(marked(styled.edited('SN2', typingStyle: CharStyle.plain)), 'S_N2');
  });

  test('bold carries on, and subscripts set by hand on letters do too', () {
    final bold = StyledText.plain('1').withStyle(0, 1, bold: true);
    expect(bold.edited('1a').styles.last.bold, isTrue);
    final subscript = StyledText.plain('SN')
        .withStyle(1, 2, script: TextScript.subscript);
    expect(marked(subscript.edited('SNu')), 'S_N_u');
  });

  test('italic and small capitals carry on, as bold does', () {
    final styled = StyledText.plain('in')
        .withStyle(0, 2, italic: true, smallCaps: true)
        .edited('in v')
        .edited('in v2');
    expect(styled.styles.every((s) => s.italic && s.smallCaps), isTrue);
    expect(marked(styled), 'in v_2');
    expect(
      StyledText.fromRuns(const [TextRun('d', smallCaps: true)])
          .edited('l')
          .styles
          .single
          .smallCaps,
      isTrue,
    );
    expect(
      StyledText.fromRuns(const [TextRun('a', italic: true)])
          .edited('ab', autoStyle: false)
          .styles
          .last
          .italic,
      isTrue,
    );
  });

  test('runs keep italic and small capitals', () {
    const runs = [
      TextRun('d', smallCaps: true),
      TextRun('-glucose '),
      TextRun('vivo', bold: true, italic: true),
    ];
    final back = StyledText.fromRuns(runs).toRuns();
    expect(
      [for (final run in back) (run.text, run.bold, run.italic, run.smallCaps)],
      [
        ('d', false, false, true),
        ('-glucose ', false, false, false),
        ('vivo', true, true, false),
      ],
    );
  });

  test('line breaks never become subscripts or superscripts', () {
    final styled = StyledText.plain('a\nb')
        .withStyle(0, 3, script: TextScript.superscript);
    expect(marked(styled), '^a\n^b');
    expect(styled.every(0, 3, (s) => s.script == TextScript.superscript), true);
  });

  test('joins characters in the same style into runs', () {
    final runs = typed('K2CO3').toRuns();
    expect([for (final run in runs) run.text], ['K', '2', 'CO', '3']);
    expect(StyledText.fromRuns(runs).text, 'K2CO3');
    expect(marked(StyledText.fromRuns(runs)), 'K_2CO_3');
  });

  test('blank text shows nothing', () {
    expect(isBlankText(const [TextRun(' \n ')]), isTrue);
    expect(isBlankText(const [TextRun(' a')]), isFalse);
    expect(isBlankText(const []), isTrue);
  });

  group('formulas typed in lower case', () {
    test('are written in capitals once the word ends', () {
      final styled = typed('ch3 ');
      final cased = styled.withFormulaCaseBefore(3)!;
      expect(marked(cased), 'CH_3 ');
    });

    test('leave words that aren\'t formulas', () {
      for (final text in ['no ', 'in ', 'ph ', '2 h ', 'r1 ', 'rt ']) {
        final styled = typed(text);
        expect(
          styled.withFormulaCaseBefore(text.length - 1),
          isNull,
          reason: text,
        );
      }
    });

    test('find the word before the end, after earlier words', () {
      final styled = typed('in thf,');
      expect(styled.withFormulaCaseBefore(6)!.text, 'in THF,');
    });

    test('leave words put back as typed', () {
      expect(typed('ch3 ').withFormulaCaseBefore(3, kept: {'ch3'}), isNull);
    });

    test('leave words with scripts set by hand', () {
      final styled = typed('ch3 ').withStyle(2, 3, script: TextScript.normal);
      expect(styled.withFormulaCaseBefore(3), isNull);
    });
  });

  group('hyphens once their word ends', () {
    /// [text] typed, each word finished as it ends, and the last one as
    /// when the text is applied.
    String finished(String text) {
      var styled = StyledText.empty;
      for (final char in text.split('')) {
        styled = styled.edited(styled.text + char);
        if (styled.endsWordAt(styled.text.length - 1)) {
          final end = styled.text.length - 1;
          styled = styled.withWordFinishedBefore(end) ?? styled;
        }
      }
      final end = styled.text.length;
      return (styled.withWordFinishedBefore(end) ?? styled).text;
    }

    test('become minus signs in charges raised with ^, as IUPAC asks', () {
      expect(finished('Na+ + Cl^- '), 'Na+ + Cl− ');
      expect(finished('e^-'), 'e−');
      expect(finished('SO4^{2-}'), 'SO42−');
      expect(finished('Cl- '), 'Cl- ');
      expect(finished('O2-'), 'O2-');
    });

    test('become minus signs before numbers', () {
      expect(finished('-78 °C '), '−78 °C ');
      expect(finished('at (-78'), 'at (−78');
      expect(finished('ΔG=-5'), 'ΔG=−5');
      expect(finished('-5-10'), '−5–10');
    });

    test('become minus signs on their own at the start of a line', () {
      expect(finished('- NAD+'), '− NAD+');
      expect(finished('+ NADH\n- NAD+'), '+ NADH\n− NAD+');
    });

    test('become a minus sign as the whole text, as a lone + is a plus', () {
      expect(finished('-'), '−');
      expect(finished('a\n-'), 'a\n-');
    });

    test('become en dashes between numbers and between spaces', () {
      expect(finished('0-5'), '0–5');
      expect(finished('rt, 2-3'), 'rt, 2–3');
      expect(finished('heat - then cool '), 'heat – then cool ');
    });

    test('become en dashes between two people\'s names', () {
      expect(finished('Diels-Alder'), 'Diels–Alder');
      expect(finished('Horner-Wadsworth-Emmons'), 'Horner–Wadsworth–Emmons');
    });

    test('become em dashes between formulas, showing bonds', () {
      expect(finished('C-H'), 'C—H');
      expect(finished('the O-H'), 'the O—H');
      expect(finished('(C-Cl)'), '(C—Cl)');
      expect(finished('C-C-C'), 'C—C—C');
      expect(finished('CH3-CH2-OH'), 'CH3—CH2—OH');
      expect(finished('(CH3)3C-Br'), '(CH3)3C—Br');
    });

    test('become an em dash when there are two', () {
      expect(finished('word--word'), 'word—word');
      expect(finished('a -- b '), 'a — b ');
    });

    test('stay elsewhere', () {
      for (final text in [
        'n-BuLi', 'H2O-THF', '2H2O-THF', '2-methyl', '(S)-2-butanol', //
        'N-Boc', 'Boc-Gly-OH', 'C-Ph', 'C-1', 'E-2-butene', 'tert-butyl', //
        'x -',
      ]) {
        expect(finished(text), text, reason: text);
      }
    });

    test('raised ones become minus signs', () {
      expect(marked(typed('Cl^- ').withWordFinishedBefore(4)!), 'Cl^− ');
    });

    test('stay in words put back as typed', () {
      expect(typed('C-H ').withWordFinishedBefore(3, kept: {'C-H'}), isNull);
    });
  });

  group('^ and _ once their word ends', () {
    String finished(String text) {
      final styled = typed(text);
      return marked(
        styled.withWordFinishedBefore(styled.text.length) ?? styled,
      );
    }

    test('raise or lower what comes after them, as in LaTeX', () {
      expect(finished('c^2'), 'c^2');
      expect(finished('Cu^2+'), 'Cu^2^+');
      expect(finished('10^-3'), '10^−^3');
      expect(finished('H_2O'), 'H_2O');
      expect(finished('x_i'), 'x_i');
      expect(finished('x^{ab}c'), 'x^a^bc');
      expect(finished('CH_3^+'), 'CH_3^+');
    });

    test('write the rest of the word as it would be otherwise', () {
      expect(finished('ch_3'), 'CH_3');
      expect(finished('R^1-R^2'), 'R^1-R^2');
    });

    test('stay with nothing to raise or lower after them', () {
      for (final text in ['c^', 'a_ ', 'x^{}', 'x^{a', 'a^(b)']) {
        final styled = typed(text);
        expect(styled.withScriptMarkersBefore(styled.text.length), isNull);
      }
    });

    test('stay in words put back as typed', () {
      expect(typed('c^2').withWordFinishedBefore(3, kept: {'c^2'}), isNull);
    });

    test('stack where a subscript and a superscript meet', () {
      final styled = typed('SO4^{2-}_x');
      final finished = styled.withWordFinishedBefore(styled.text.length)!;
      expect(marked(finished), 'SO_4^2^−_x');
      expect(finished.stacksAt(3), isTrue);
      expect(finished.stacksAt(5), isFalse);
      expect(finished.stacksAt(2), isFalse);
    });

    test('are walked as they\'re seen, the superscript first', () {
      final styled = StyledText.fromRuns(const [
        TextRun('S'),
        TextRun('4', script: TextScript.subscript),
        TextRun('2', script: TextScript.superscript),
      ]);
      expect(styled.caretStops(), [
        (0, null),
        (1, null),
        (2, TextScript.superscript),
        (3, TextScript.superscript),
        (1, TextScript.subscript),
        (2, TextScript.subscript),
        (3, TextScript.normal),
      ]);
    });

    test('keep punctuation in open braces in the word', () {
      var styled = StyledText.empty;
      for (final char in 'e^-_{solv.} + Na^{+}, x'.split('')) {
        styled = styled.edited(styled.text + char);
        final end = styled.text.length - 1;
        if (styled.endsWordAt(end)) {
          styled = styled.withWordFinishedBefore(end) ?? styled;
        }
      }
      expect(marked(styled), 'e^−_s_o_l_v_. + Na^+, x');
      expect(styled.wordAround(0), (0, 7));
    });
  });

  group('Symbols from LaTeX commands', () {
    test('write the letter in place of the command', () {
      final styled = StyledText.plain(r'5 \mu').withStyle(2, 5, bold: true);
      final greek = styled.withSymbolBefore(5)!;
      expect(greek.text, '5 μ');
      expect(greek.styles.last.bold, isTrue);
      expect(StyledText.plain(r'\Delta').withSymbolBefore(6)!.text, 'Δ');
      expect(StyledText.plain(r'\ddagger').withSymbolBefore(8)!.text, '‡');
    });

    test('need a complete command', () {
      expect(StyledText.plain(r'\alph').withSymbolBefore(5), isNull);
      expect(StyledText.plain('alpha').withSymbolBefore(5), isNull);
      expect(StyledText.plain(r'\Alpha').withSymbolBefore(6), isNull);
      expect(StyledText.plain(r'\').withSymbolBefore(1), isNull);
    });
  });

  test('words end at spaces and punctuation', () {
    final styled = StyledText.plain('in thf, rt');
    expect(styled.wordAround(4), (3, 6));
    expect(styled.wordAround(0), (0, 2));
    expect(styled.wordAround(6), (3, 6));
  });

  group('fractions once their word ends', () {
    /// [text] typed, each word finished as it ends, and the last one as
    /// when the text is applied, marked as [marked] marks it.
    String finished(String text) {
      var styled = StyledText.empty;
      for (final char in text.split('')) {
        styled = styled.edited(styled.text + char);
        if (styled.endsWordAt(styled.text.length - 1)) {
          final end = styled.text.length - 1;
          styled = styled.withWordFinishedBefore(end) ?? styled;
        }
      }
      final end = styled.text.length;
      return marked(styled.withWordFinishedBefore(end) ?? styled);
    }

    test('at the start of a line, as a coefficient', () {
      expect(finished('1/2'), '^1⁄_2');
      expect(finished('3/2 O2'), '^3⁄_2 O_2');
      expect(finished('12/5'), '^1^2⁄_5');
      expect(finished('H2\n1/2'), 'H_2\n^1⁄_2');
    });

    test('not further into a line, nor beside letters', () {
      expect(finished('hexane/EtOAc 10/1'), 'hexane/EtOAc 10/1');
      expect(finished('1/2a'), '1/2a');
      expect(finished('1/'), '1/');
    });
  });
}

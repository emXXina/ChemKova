// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';
import 'package:test/test.dart';

final carbon = ChemicalElement.parse('C');
final nitrogen = ChemicalElement.parse('N');

/// Carbons with [ids], for what texts, arrows, groups and brackets point
/// at, as a reader drops what points at nothing.
Molecule atomsWith(Set<int> ids, {Map<int, Bond> bonds = const {}}) =>
    Molecule(
      atoms: {
        for (final id in ids)
          id: Atom(carbon, position: Point2(id * 3.0, 10)),
      },
      bonds: bonds,
    );

String file(Map<String, Object?> molecule, {int version = 1}) => jsonEncode({
  'format': 'chemkova',
  'version': version,
  'molecule': molecule,
});

void main() {
  test('round-trips every atom and bond property and keeps ids', () {
    final molecule = Molecule(
      atoms: {
        3: Atom(carbon, position: const Point2(1.5, -0.25)),
        7: Atom(
          nitrogen,
          position: const Point2(0, 0),
          charge: 1,
          isotope: 15,
          radical: Radical.doublet,
          explicitHydrogens: 2,
          alias: 'NR2',
          chargeAngle: 135,
          electronPairs: const [ElectronPair(angle: -45), ElectronPair()],
          radicalAngles: const [30],
          hydrogensFirst: true,
        ),
      },
      bonds: {
        5: const Bond(
          7,
          3,
          order: BondOrder.double,
          stereo: BondStereo.wedge,
          doubleBondSide: DoubleBondSide.right,
        ),
      },
    );

    final read = readChemKovaFile(
      writeChemKovaFile(Document(molecule: molecule)),
    ).molecule;

    expect(read.atoms.keys, [3, 7]);
    final nitrogenAtom = read.atoms[7]!;
    expect(nitrogenAtom.element.symbol, 'N');
    expect(nitrogenAtom.charge, 1);
    expect(nitrogenAtom.isotope, 15);
    expect(nitrogenAtom.radical, Radical.doublet);
    expect(nitrogenAtom.explicitHydrogens, 2);
    expect(nitrogenAtom.alias, 'NR2');
    expect(nitrogenAtom.chargeAngle, 135);
    expect(nitrogenAtom.electronPairs, const [
      ElectronPair(angle: -45),
      ElectronPair(),
    ]);
    expect(nitrogenAtom.radicalAngles, [30]);
    expect(read.atoms[3]!.chargeAngle, isNull);
    expect(read.atoms[3]!.electronPairs, isEmpty);
    expect(read.atoms[3]!.radicalAngles, isEmpty);
    expect(nitrogenAtom.hydrogensFirst, isTrue);
    expect(read.atoms[3]!.hydrogensFirst, isFalse);
    expect(read.atoms[3]!.position.x, 1.5);
    expect(read.atoms[3]!.position.y, -0.25);
    final bond = read.bonds[5]!;
    expect((bond.begin, bond.end), (7, 3));
    expect(bond.order, BondOrder.double);
    expect(bond.stereo, BondStereo.wedge);
    expect(bond.doubleBondSide, DoubleBondSide.right);
  });

  test('round-trips bold and perspective bonds', () {
    final molecule = Molecule(
      atoms: {0: Atom(carbon), 1: Atom(carbon), 2: Atom(carbon)},
      bonds: {
        0: const Bond(0, 1, stereo: BondStereo.bold),
        1: const Bond(2, 1, stereo: BondStereo.perspective),
      },
    );
    final read = readChemKovaFile(
      writeChemKovaFile(Document(molecule: molecule)),
    ).molecule;
    expect(read.bonds[0]!.stereo, BondStereo.bold);
    expect(read.bonds[1]!.stereo, BondStereo.perspective);
    expect((read.bonds[1]!.begin, read.bonds[1]!.end), (2, 1));
  });

  test('leaves out values that match the defaults', () {
    final molecule = Molecule(
      atoms: {0: Atom(carbon), 1: Atom(carbon)},
      bonds: {0: const Bond(0, 1)},
    );

    final json =
        jsonDecode(writeChemKovaFile(Document(molecule: molecule))) as Map;
    final content = json['molecule'] as Map;

    expect((content['atoms'] as List).first, {
      'id': 0,
      'element': 'C',
      'x': 0.0,
      'y': 0.0,
    });
    expect((content['bonds'] as List).single, {'id': 0, 'begin': 0, 'end': 1});
  });

  test('round-trips text objects with their runs and ids', () {
    final document = Document(
      texts: {
        4: TextItem(const [
          TextRun('K'),
          TextRun('2', script: TextScript.subscript),
          TextRun('CO'),
          TextRun('3', script: TextScript.subscript),
          TextRun('\n'),
          TextRun('1a', bold: true),
          TextRun('2+', script: TextScript.superscript),
        ], position: const Point2(2, -1.5)),
      },
    );

    final read = readChemKovaFile(writeChemKovaFile(document));

    expect(read.texts.keys, [4]);
    final text = read.texts[4]!;
    expect(text.text, 'K2CO3\n1a2+');
    expect(
      [for (final run in text.runs) run.script],
      [
        TextScript.normal,
        TextScript.subscript,
        TextScript.normal,
        TextScript.subscript,
        TextScript.normal,
        TextScript.normal,
        TextScript.superscript,
      ],
    );
    expect(
      [for (final run in text.runs) run.bold],
      [false, false, false, false, false, true, false],
    );
    expect((text.position.x, text.position.y), (2, -1.5));
    expect(read.addText(text).$2, 5);
  });

  test('round-trips italic and small capitals, written only when set', () {
    final document = Document(
      texts: {
        0: TextItem(const [
          TextRun('d', smallCaps: true),
          TextRun('-glucose in '),
          TextRun('vivo', italic: true, bold: true),
        ], position: const Point2(0, 0)),
      },
    );

    final json = writeChemKovaFile(document);
    final runs = readChemKovaFile(json).texts[0]!.runs;

    expect(
      [for (final run in runs) (run.bold, run.italic, run.smallCaps)],
      [(false, false, true), (false, false, false), (true, true, false)],
    );
    final written = ((jsonDecode(json) as Map)['texts'] as List).single as Map;
    expect((written['runs'] as List)[1], {'text': '-glucose in '});
  });

  test('round-trips groups, leaving them out when there are none', () {
    final document = Document(
      molecule: atomsWith({1, 4}),
      texts: {
        3: TextItem(const [TextRun('Na+')], position: const Point2(0, 0)),
      },
      groups: [
        ItemGroup(atoms: {4, 1}, texts: {3}),
      ],
    );

    final read = readChemKovaFile(writeChemKovaFile(document));

    expect(read.groups, hasLength(1));
    expect(read.groups.single.atoms, {1, 4});
    expect(read.groups.single.texts, {3});
    expect(read.groups.single.arrows, isEmpty);
    expect(
      (jsonDecode(writeChemKovaFile(Document())) as Map).containsKey('groups'),
      isFalse,
    );
  });

  test('round-trips brackets, leaving them out when there are none', () {
    final document = Document(
      molecule: atomsWith({1, 4, 7}),
      arrows: {2: const Arrow(Point2(0, 5), Point2(3, 5))},
      texts: {
        3: TextItem(
          const [TextRun('n')],
          position: const Point2(1, -1),
          onBracket: 5,
        ),
      },
      brackets: {
        5: Bracket(atoms: {4, 1}, arrows: {2}),
        6: Bracket(
          kind: BracketKind.round,
          atoms: {7},
          wholeStructures: false,
        ),
      },
    );

    final read = readChemKovaFile(writeChemKovaFile(document));

    expect(read.brackets.keys, [5, 6]);
    expect(read.brackets[5]!.kind, BracketKind.square);
    expect(read.brackets[5]!.atoms, {1, 4});
    expect(read.brackets[5]!.texts, isEmpty);
    expect(read.brackets[5]!.arrows, {2});
    expect(read.brackets[5]!.wholeStructures, isTrue);
    expect(read.brackets[6]!.kind, BracketKind.round);
    expect(read.brackets[6]!.wholeStructures, isFalse);
    expect(read.texts[3]!.onBracket, 5);
    expect(read.addBracket(Bracket()).$2, 7);
    expect(
      (jsonDecode(writeChemKovaFile(Document())) as Map).containsKey(
        'brackets',
      ),
      isFalse,
    );
  });

  test('round-trips frames, leaving them out when there are none', () {
    final document = Document(
      frames: {
        2: Frame(
          topLeft: const Point2(-3, 4.5),
          width: 595.28,
          height: 841.89,
          margins: const FrameMargins.all(72),
          cutAtTextArea: true,
          name: 'A4 in Word',
          unit: FrameUnit.inch,
        ),
        5: Frame(topLeft: const Point2(70, 4.5), width: 200, height: 100),
      },
    );

    final read = readChemKovaFile(writeChemKovaFile(document));

    expect(read.frames.keys, [2, 5]);
    final page = read.frames[2]!;
    expect((page.topLeft.x, page.topLeft.y), (-3, 4.5));
    expect(page.width, 595.28);
    expect(page.height, 841.89);
    expect(page.margins, const FrameMargins.all(72));
    expect(page.cutAtTextArea, isTrue);
    expect(page.name, 'A4 in Word');
    expect(page.unit, FrameUnit.inch);
    final plain = read.frames[5]!;
    expect(plain.margins, FrameMargins.none);
    expect(plain.cutAtTextArea, isFalse);
    expect(plain.name, isNull);
    expect(plain.unit, FrameUnit.mm);
    expect(read.addFrame(plain).$2, 6);
    final written = jsonDecode(writeChemKovaFile(document)) as Map;
    final frames = written['frames'] as List;
    expect((frames[1] as Map).keys, ['id', 'x', 'y', 'width', 'height']);
    expect(
      (jsonDecode(writeChemKovaFile(Document())) as Map).containsKey('frames'),
      isFalse,
    );
  });

  test('round-trips what a text belongs to', () {
    final document = Document(
      molecule: atomsWith({7}),
      arrows: {4: const Arrow(Point2(5, 0), Point2(8, 0))},
      texts: {
        0: TextItem(
          const [TextRun('1', bold: true)],
          position: const Point2(0, -2),
          captionOf: 7,
        ),
        1: TextItem(const [TextRun('free')], position: const Point2(3, 0)),
        2: TextItem(
          const [TextRun('THF')],
          position: const Point2(6, 1),
          onArrow: 4,
        ),
        3: TextItem(
          const [TextRun('5', bold: true)],
          position: const Point2(6, 0),
          numberOf: 2,
        ),
        4: TextItem(
          const [TextRun('2')],
          position: const Point2(-2, 0),
          coefficientOf: const ItemRef.atom(7),
        ),
        5: TextItem(
          const [TextRun('2')],
          position: const Point2(-2, 2),
          coefficientOf: const ItemRef.text(1),
        ),
      },
    );

    final written = writeChemKovaFile(document);
    final read = readChemKovaFile(written);

    expect(read.texts[0]!.captionOf, 7);
    expect(read.texts[3]!.numberOf, 2);
    expect(read.texts[2]!.numberOf, isNull);
    expect(written.split('numberOf'), hasLength(2));
    expect(read.texts[1]!.captionOf, isNull);
    expect(read.texts[1]!.onArrow, isNull);
    expect(read.texts[2]!.onArrow, 4);
    expect(written.split('captionOf'), hasLength(2));
    expect(written.split('onArrow'), hasLength(2));
    expect(read.texts[4]!.coefficientOf, const ItemRef.atom(7));
    expect(read.texts[5]!.coefficientOf, const ItemRef.text(1));
    expect(read.texts[0]!.coefficientOf, isNull);
    expect(written.split('coefficientOf'), hasLength(3));
  });

  test('round-trips what a reaction plus stands between', () {
    final document = Document(
      molecule: atomsWith({4}),
      texts: {
        0: TextItem(const [TextRun('e')], position: const Point2(3, 0)),
        1: TextItem(
          const [TextRun('+')],
          position: const Point2(1, 0),
          plusAfter: const ItemRef.atom(4),
          plusBefore: const ItemRef.text(0),
        ),
      },
    );

    final written = writeChemKovaFile(document);
    final read = readChemKovaFile(written);

    expect(read.texts[1]!.plusAfter, const ItemRef.atom(4));
    expect(read.texts[1]!.plusBefore, const ItemRef.text(0));
    expect(read.texts[0]!.plusAfter, isNull);
    expect(written.split('plusAfter'), hasLength(2));
  });

  test('round-trips the structures an arrow joins', () {
    final document = Document(
      molecule: atomsWith({2, 4, 9}),
      arrows: {
        0: const Arrow(
          Point2(0, 0),
          Point2(3, 0),
          fromItems: [ItemRef.atom(2)],
          toItems: [ItemRef.atom(9)],
        ),
        1: const Arrow(Point2(0, 2), Point2(3, 2), toItems: [ItemRef.atom(4)]),
      },
    );

    final written = writeChemKovaFile(document);
    final read = readChemKovaFile(written);

    expect(read.arrows[0]!.fromAtom, 2);
    expect(read.arrows[0]!.toAtom, 9);
    expect(read.arrows[1]!.fromAtom, isNull);
    expect(read.arrows[1]!.toAtom, 4);
    expect(written.split('fromAtom'), hasLength(2));
  });

  test('round-trips several items an arrow joins at one end', () {
    final document = Document(
      molecule: atomsWith({2, 5, 9}),
      texts: {
        0: TextItem(const [TextRun('Na+')], position: const Point2(0, 1)),
      },
      arrows: {
        0: const Arrow(
          Point2(1, 0),
          Point2(4, 0),
          fromItems: [ItemRef.atom(2), ItemRef.text(0), ItemRef.atom(5)],
          toItems: [ItemRef.atom(9)],
        ),
      },
    );

    final written = writeChemKovaFile(document);
    final read = readChemKovaFile(written);

    expect(read.arrows[0]!.fromItems, const [
      ItemRef.atom(2),
      ItemRef.text(0),
      ItemRef.atom(5),
    ]);
    expect(read.arrows[0]!.toItems, const [ItemRef.atom(9)]);
    // The first item is still written on its own, so older readers join it.
    expect(written, contains('"fromAtom": 2'));
    expect(written, contains('"fromItems"'));
    expect(written, contains('"toAtom": 9'));
  });

  group('arrows from before an end could join several items', () {
    // Two structures, 0-1 and 2-3, with an electron-pushing arrow from a
    // lone pair on atom 2 to atom 1, which 1.0.0 laid out as one item.
    Map<String, Object?> document({
      required Map<String, Object?> reactionArrow,
    }) => {
      'format': 'chemkova',
      'version': 8,
      'molecule': {
        'atoms': [
          {'id': 0, 'element': 'C', 'x': 0, 'y': 0},
          {'id': 1, 'element': 'C', 'x': 1.5, 'y': 0},
          {'id': 2, 'element': 'N', 'x': 4, 'y': 0},
          {'id': 3, 'element': 'C', 'x': 5.5, 'y': 0},
          {'id': 4, 'element': 'O', 'x': 10, 'y': 0},
        ],
        'bonds': [
          {'id': 0, 'begin': 0, 'end': 1},
          {'id': 1, 'begin': 2, 'end': 3},
        ],
      },
      'arrows': [
        {
          'id': 0,
          'tail': {'x': 4, 'y': -1},
          'head': {'x': 1.5, 'y': -1},
          'tailPart': {'kind': 'electron', 'atom': 2, 'index': 0},
          'headPart': {'kind': 'atom', 'atom': 1},
        },
        {
          'id': 1,
          'tail': {'x': 6.5, 'y': 0},
          'head': {'x': 9, 'y': 0},
          'toAtom': 4,
          ...reactionArrow,
        },
      ],
    };

    test('join every structure the electron-pushing arrow tied', () {
      final read = readChemKovaFile(
        jsonEncode(document(reactionArrow: {'fromAtom': 3})),
      );

      expect(read.arrows[1]!.fromItems, const [
        ItemRef.atom(3),
        ItemRef.atom(0),
      ]);
      expect(read.arrows[1]!.toItems, const [ItemRef.atom(4)]);
      expect(read.arrows[0]!.fromItems, isEmpty);
    });

    test('keep the list an end was written with', () {
      final read = readChemKovaFile(
        jsonEncode(
          document(
            reactionArrow: {
              'fromAtom': 3,
              'fromItems': [
                {'atom': 3},
              ],
            },
          ),
        ),
      );

      expect(read.arrows[1]!.fromItems, const [ItemRef.atom(3)]);
    });
  });

  test('round-trips the structures written on an arrow as reagents', () {
    final document = Document(
      molecule: atomsWith({3, 7}),
      arrows: {
        0: const Arrow(Point2(0, 0), Point2(3, 0), reagents: {7, 3}),
        1: const Arrow(Point2(0, 2), Point2(3, 2)),
      },
    );

    final written = writeChemKovaFile(document);
    final read = readChemKovaFile(written);

    expect(read.arrows[0]!.reagents, {3, 7});
    expect(read.arrows[1]!.reagents, isEmpty);
    expect(written.split('reagents'), hasLength(2));
    expect(written, contains('[\n        3,\n        7\n      ]'));
  });

  test('round-trips the texts an arrow joins', () {
    final document = Document(
      texts: {
        0: TextItem(const [TextRun('Na')], position: const Point2(0, 0)),
        1: TextItem(const [TextRun('Na+')], position: const Point2(5, 0)),
      },
      arrows: {
        0: const Arrow(
          Point2(1, 0),
          Point2(4, 0),
          fromItems: [ItemRef.text(0)],
          toItems: [ItemRef.text(1)],
        ),
      },
    );

    final read = readChemKovaFile(writeChemKovaFile(document));

    expect(read.arrows[0]!.from, const ItemRef.text(0));
    expect(read.arrows[0]!.to, const ItemRef.text(1));
  });

  test('round-trips formula captions, and only captions show one', () {
    final document = Document(
      molecule: atomsWith({7}),
      texts: {
        0: TextItem(
          const [TextRun('H'), TextRun('2', script: TextScript.subscript)],
          position: const Point2(0, -2),
          captionOf: 7,
          showsFormula: true,
        ),
        1: TextItem(
          const [TextRun('1', bold: true)],
          position: const Point2(0, -3),
          captionOf: 7,
        ),
      },
    );

    final written = writeChemKovaFile(document);
    final read = readChemKovaFile(written);

    expect(read.texts[0]!.showsFormula, isTrue);
    expect(read.texts[0]!.runs, hasLength(2));
    expect(read.texts[1]!.showsFormula, isFalse);
    expect(written.split('formula'), hasLength(2));
    expect(read.texts[0]!.captioning(null).showsFormula, isFalse);
    expect(read.texts[0]!.captioning(3).showsFormula, isTrue);
  });

  test('round-trips what a text was typed as, and writes it only for '
      'texts that were typed', () {
    final document = Document(
      texts: {
        0: TextItem(
          const [TextRun('CH'), TextRun('2', script: TextScript.subscript)],
          position: const Point2(0, 0),
          typed: const [TextRun('c', bold: true), TextRun('h2')],
        ),
        1: TextItem(const [TextRun('CH2')], position: const Point2(0, -2)),
      },
    );

    final written = writeChemKovaFile(document);
    final read = readChemKovaFile(written);

    final typed = read.texts[0]!.typed!;
    expect([for (final run in typed) run.text], ['c', 'h2']);
    expect(typed[0].bold, isTrue);
    expect(read.texts[1]!.typed, isNull);
    expect(written.split('"typed"'), hasLength(2));
    expect(read.texts[0]!.movedTo(const Point2(1, 1)).typed, hasLength(2));
    expect(read.texts[0]!.writtenOn(3).typed, hasLength(2));
    expect(read.texts[0]!.captioning(3).typed, hasLength(2));
    expect(read.texts[0]!.withRuns(const [TextRun('x')]).typed, isNull);
  });

  test('reads a text saved with auto-formatting off as typed in braces', () {
    final written = writeChemKovaFile(
      Document(
        texts: {
          0: TextItem(
            const [TextRun('sn'), TextRun('2', script: TextScript.superscript)],
            position: const Point2(0, 0),
          ),
        },
      ),
    ).replaceFirst('"runs"', '"autoFormat":false,"runs"');
    expect(written, contains('autoFormat'));

    final typed = readChemKovaFile(written).texts[0]!.typed!;

    expect([for (final run in typed) run.text].join(), '{sn}^{{2}}');
  });

  test('round-trips arrows with their kinds and ids', () {
    final document = Document(
      arrows: {
        2: const Arrow(Point2(0, 0), Point2(4.5, 0)),
        5: const Arrow(
          Point2(1, 2),
          Point2(1, -2.5),
          kind: ArrowKind.retrosynthesis,
        ),
      },
    );

    final text = writeChemKovaFile(document);
    final read = readChemKovaFile(text);

    expect(read.arrows.keys, [2, 5]);
    expect(read.arrows[2]!.kind, ArrowKind.reaction);
    expect(read.arrows[5]!.kind, ArrowKind.retrosynthesis);
    expect((read.arrows[5]!.head.x, read.arrows[5]!.head.y), (1, -2.5));
    expect(read.addArrow(read.arrows[2]!).$2, 6);
    final json = jsonDecode(text) as Map;
    expect(((json['arrows'] as List).first as Map).containsKey('kind'), false);
    expect(
      (jsonDecode(writeChemKovaFile(Document())) as Map).containsKey('arrows'),
      isFalse,
    );
  });

  test('round-trips curved arrows and fishhooks, the angles in degrees', () {
    final document = Document(
      arrows: {
        0: const Arrow(
          Point2(0, 0),
          Point2(1, 0),
          tailAngle: math.pi / 4,
          headAngle: -math.pi / 6,
        ),
        1: const Arrow(Point2(0, 1), Point2(1, 1), kind: ArrowKind.fishhook),
      },
    );

    final text = writeChemKovaFile(document);
    final read = readChemKovaFile(text);
    final arrows = (jsonDecode(text) as Map)['arrows'] as List;

    expect(read.arrows[0]!.tailAngle, closeTo(math.pi / 4, 1e-12));
    expect(read.arrows[0]!.headAngle, closeTo(-math.pi / 6, 1e-12));
    expect((arrows.first as Map)['tailAngle'], closeTo(45, 1e-9));
    expect((arrows.first as Map)['headAngle'], closeTo(-30, 1e-9));
    expect((arrows.last as Map).containsKey('tailAngle'), isFalse);
    expect((arrows.last as Map).containsKey('headAngle'), isFalse);
    expect(read.arrows[1]!.isStraight, isTrue);
    expect(read.arrows[1]!.kind, ArrowKind.fishhook);
    expect(
      () => readChemKovaFile(text.replaceFirst(RegExp(r'45\.?0*'), '180')),
      throwsFormatException,
    );
  });

  test('round-trips arrows anchored to parts of structures', () {
    final document = Document(
      molecule: atomsWith({2, 3, 5, 7}, bonds: {4: const Bond(2, 5)}),
      arrows: {
        0: const Arrow(
          Point2(0, 0),
          Point2(1, 0),
          tailPart: ArrowPart.electron(3, 1),
          headPart: ArrowPart.newBond(3, 7),
          tailTurn: math.pi / 6,
        ),
        1: const Arrow(
          Point2(0, 1),
          Point2(1, 1),
          tailPart: ArrowPart.bond(4),
          headPart: ArrowPart.atom(2),
          headTurn: -math.pi / 4,
        ),
        2: const Arrow(
          Point2(0, 2),
          Point2(1, 2),
          tailPart: ArrowPart.charge(5),
        ),
        3: const Arrow(Point2(0, 3), Point2(1, 3)),
      },
    );

    final text = writeChemKovaFile(document);
    final read = readChemKovaFile(text).arrows;
    final arrows = (jsonDecode(text) as Map)['arrows'] as List;

    for (final id in document.arrows.keys) {
      final arrow = document.arrows[id]!;
      expect(read[id]!.tailPart, arrow.tailPart);
      expect(read[id]!.headPart, arrow.headPart);
      expect(read[id]!.tailTurn, closeTo(arrow.tailTurn, 1e-12));
      expect(read[id]!.headTurn, closeTo(arrow.headTurn, 1e-12));
    }
    expect((arrows[0] as Map)['tailPart'], {
      'kind': 'electron',
      'atom': 3,
      'index': 1,
    });
    expect((arrows[0] as Map)['tailTurn'], closeTo(30, 1e-9));
    expect((arrows[3] as Map).containsKey('tailPart'), isFalse);
    expect(
      () => readChemKovaFile(text.replaceFirst('"electron"', '"lonePair"')),
      throwsFormatException,
    );
  });

  test('round-trips tangent reaches and points on arrows', () {
    final document = Document(
      arrows: {
        0: const Arrow(
          Point2(0, 0),
          Point2(1, 0),
          tailAngle: math.pi / 2,
          headAngle: -math.pi / 2,
          tailReach: 1.25,
          points: [
            ArrowPoint(
              along: 0.5,
              across: 0.75,
              angle: math.pi / 6,
              backReach: 0.25,
              forwardReach: 0.5,
            ),
          ],
          tailStretch: 1.5,
          otherSide: true,
          otherBarb: true,
        ),
        1: const Arrow(Point2(0, 1), Point2(1, 1)),
      },
    );

    final text = writeChemKovaFile(document);
    final read = readChemKovaFile(text).arrows;
    final arrows = (jsonDecode(text) as Map)['arrows'] as List;

    expect(read[0]!.tailReach, 1.25);
    expect(read[0]!.headReach, isNull);
    expect(read[0]!.tailStretch, 1.5);
    expect(read[0]!.headStretch, 1);
    expect(read[0]!.otherSide, isTrue);
    expect(read[1]!.otherSide, isFalse);
    expect((arrows[1] as Map).containsKey('otherSide'), isFalse);
    expect(read[0]!.otherBarb, isTrue);
    expect(read[1]!.otherBarb, isFalse);
    expect((arrows[1] as Map).containsKey('otherBarb'), isFalse);
    final point = read[0]!.points.single;
    expect(point.along, 0.5);
    expect(point.across, 0.75);
    expect(point.angle, closeTo(math.pi / 6, 1e-12));
    expect(point.backReach, 0.25);
    expect(point.forwardReach, 0.5);
    expect((arrows[1] as Map).containsKey('points'), isFalse);
    expect((arrows[1] as Map).containsKey('tailReach'), isFalse);
    expect(
      () => readChemKovaFile(text.replaceFirst('1.25', '-1.25')),
      throwsFormatException,
    );
  });

  test('round-trips branches of reaction arrows, the angle in degrees', () {
    final document = Document(
      texts: {
        4: TextItem(const [TextRun('CO2')], position: const Point2(0, 3)),
      },
      arrows: {
        0: const Arrow(
          Point2(0, 0),
          Point2(3, 0),
          branchOut: ArrowBranch(
            junction: 0.25,
            along: 1.5,
            across: 0.75,
            angle: math.pi / 3,
            reach: 0.5,
          ),
          branchIn: ArrowBranch(
            along: -1.5,
            across: -0.75,
            angle: 0.5,
            joins: ItemRef.text(4),
          ),
        ),
        1: const Arrow(Point2(0, 1), Point2(1, 1)),
      },
    );

    final text = writeChemKovaFile(document);
    final read = readChemKovaFile(text).arrows;
    final arrows = (jsonDecode(text) as Map)['arrows'] as List;

    final out = read[0]!.branchOut!;
    expect(out.junction, 0.25);
    expect(out.along, 1.5);
    expect(out.across, 0.75);
    expect(out.angle, closeTo(math.pi / 3, 1e-12));
    expect(out.reach, 0.5);
    expect(out.joins, isNull);
    expect(
      ((arrows[0] as Map)['branchOut'] as Map)['angle'],
      closeTo(60, 1e-9),
    );
    final into = read[0]!.branchIn!;
    expect(into.junction, 0.5);
    expect(into.across, -0.75);
    expect(into.reach, isNull);
    expect(into.joins, const ItemRef.text(4));
    expect(
      ((arrows[0] as Map)['branchIn'] as Map).containsKey('reach'),
      isFalse,
    );
    expect(read[1]!.isBranched, isFalse);
    expect(
      readChemKovaFile(
        writeChemKovaFile(
          Document(
            molecule: atomsWith({7}),
            arrows: {
              0: Arrow(
                const Point2(0, 0),
                const Point2(3, 0),
                branchOut: out.joining(const ItemRef.atom(7)),
              ),
            },
          ),
        ),
      ).arrows[0]!.branchOut!.joins,
      const ItemRef.atom(7),
    );
    expect((arrows[1] as Map).containsKey('branchOut'), isFalse);
    ((arrows[0] as Map)['branchOut'] as Map)['junction'] = 2;
    final json = jsonDecode(text) as Map..['arrows'] = arrows;
    expect(() => readChemKovaFile(jsonEncode(json)), throwsFormatException);
  });

  test('round-trips points on branches and their reach at the junction',
      () {
    const point = ArrowPoint(
      along: 0.5,
      across: 0.25,
      angle: -math.pi / 6,
      backReach: 0.2,
      forwardReach: 0.3,
    );
    final document = Document(
      arrows: {
        0: const Arrow(
          Point2(0, 0),
          Point2(3, 0),
          branchOut: ArrowBranch(
            along: 1.5,
            across: 0.75,
            angle: 0,
            junctionReach: 0.15,
            points: [point],
          ),
          branchIn: ArrowBranch(along: -1.5, across: -0.75, angle: 0),
        ),
      },
    );

    final text = writeChemKovaFile(document);
    final arrow = readChemKovaFile(text).arrows[0]!;
    final branches = ((jsonDecode(text) as Map)['arrows'] as List)[0] as Map;

    expect(arrow.branchOut, document.arrows[0]!.branchOut);
    expect(arrow.branchOut!.points.single.angle, closeTo(-math.pi / 6, 1e-12));
    expect(arrow.branchIn!.points, isEmpty);
    expect(arrow.branchIn!.junctionReach, isNull);
    expect((branches['branchIn'] as Map).containsKey('points'), isFalse);
    expect((branches['branchIn'] as Map).containsKey('junctionReach'), isFalse);
  });

  test("reads version 7's bend as one arc", () {
    final text = writeChemKovaFile(
      Document(arrows: {0: const Arrow(Point2(0, 0), Point2(1, 0))}),
    ).replaceFirst('"head"', '"bend":-90,"head"');

    final arrow = readChemKovaFile(text).arrows[0]!;

    expect(arrow.tailAngle, closeTo(math.pi / 4, 1e-12));
    expect(arrow.headAngle, closeTo(-math.pi / 4, 1e-12));
    expect(
      () => readChemKovaFile(text.replaceFirst('-90', '360')),
      throwsFormatException,
    );
  });

  test('reads the R1 of files before version 9 as R¹', () {
    String withAliases(List<String> aliases, int version) => jsonEncode({
      'format': 'chemkova',
      'version': version,
      'molecule': {
        'atoms': [
          for (final (i, alias) in aliases.indexed)
            {'id': i, 'element': 'C', 'x': i * 1.5, 'y': 0, 'alias': alias},
        ],
        'bonds': [],
      },
    });
    List<String?> aliasesIn(String text) => [
      for (final atom in readChemKovaFile(text).molecule.atoms.values)
        atom.alias,
    ];
    const aliases = ['R1', 'R12', 'R2_2', 'R_2', "R'", 'Pol'];

    expect(aliasesIn(withAliases(aliases, 8)), [
      'R^1',
      'R^12',
      'R^2_2',
      'R_2',
      "R'",
      'Pol',
    ]);
    expect(aliasesIn(withAliases(aliases, 9)), aliases);
    final group = jsonDecode(withAliases(const [], 8)) as Map<String, Object?>;
    final drawing = jsonDecode(withAliases(const ['R1'], 8)) as Map;
    group['groupDefinitions'] = [
      {'label': 'Qet', 'molecule': drawing['molecule']},
    ];
    expect(
      readChemKovaGroupDefinitions(
        jsonEncode(group),
      ).single.drawing.atoms.values.single.alias,
      'R^1',
    );
  });

  test('leaves out texts when there are none, and plain styles', () {
    final empty = jsonDecode(writeChemKovaFile(Document())) as Map;
    expect(empty.containsKey('texts'), isFalse);

    final json =
        jsonDecode(
              writeChemKovaFile(
                Document(
                  texts: {
                    0: TextItem(const [
                      TextRun('DMF'),
                    ], position: const Point2(0, 0)),
                  },
                ),
              ),
            )
            as Map;
    expect(((json['texts'] as List).single as Map)['runs'], [
      {'text': 'DMF'},
    ]);
  });

  test('reads a version 1 file as written by the first release', () {
    // Keeps old files readable: this text must never stop loading.
    const text = '''
{
  "format": "chemkova",
  "version": 1,
  "molecule": {
    "atoms": [
      {"id": 0, "element": "C", "x": 0, "y": 0},
      {"id": 1, "element": "O", "x": 1.5, "y": 0, "charge": -1,
       "radical": "triplet", "isotope": 18, "hydrogens": 0}
    ],
    "bonds": [
      {"id": 0, "begin": 0, "end": 1, "order": 3, "stereo": "hash"}
    ]
  }
}''';

    final molecule = readChemKovaFile(text).molecule;

    final oxygen = molecule.atoms[1]!;
    expect(oxygen.element.symbol, 'O');
    expect(oxygen.charge, -1);
    expect(oxygen.radical, Radical.triplet);
    expect(oxygen.isotope, 18);
    expect(oxygen.explicitHydrogens, 0);
    expect(molecule.bonds[0]!.order, BondOrder.triple);
    expect(molecule.bonds[0]!.stereo, BondStereo.hash);
  });

  test('tells the version of a ChemKova file, even one too new to read', () {
    const current = chemKovaFormatVersion;
    expect(chemKovaFileVersion(writeChemKovaFile(Document())), current);
    final newer = writeChemKovaFile(
      Document(),
    ).replaceFirst('"version": $current', '"version": ${current + 1}');
    expect(() => readChemKovaFile(newer), throwsFormatException);
    expect(chemKovaFileVersion(newer), current + 1);
    expect(chemKovaFileVersion('CCO'), isNull);
    expect(chemKovaFileVersion('{"atoms": []}'), isNull);
    expect(chemKovaFileVersion('M  END'), isNull);
  });

  test('reads what points at something missing as pointing at nothing', () {
    final read = readChemKovaFile(
      jsonEncode({
        'format': 'chemkova',
        'version': 8,
        'molecule': {
          'atoms': [
            {'id': 0, 'element': 'C', 'x': 0, 'y': 0},
          ],
          'bonds': [],
        },
        'texts': [
          {
            'id': 0,
            'x': 0,
            'y': -2,
            'runs': [
              {'text': '1'},
            ],
            'captionOf': 9,
          },
          {
            'id': 1,
            'x': 0,
            'y': -3,
            'runs': [
              {'text': 'n'},
            ],
            'onBracket': 4,
          },
        ],
        'arrows': [
          {
            'id': 0,
            'tail': {'x': 2, 'y': 0},
            'head': {'x': 5, 'y': 0},
            'fromAtom': 0,
            'toAtom': 9,
            'headPart': {'kind': 'atom', 'atom': 9},
            'reagents': [0, 9],
          },
        ],
        'groups': [
          {
            'atoms': [9],
          },
        ],
        'brackets': [
          {
            'id': 4,
            'kind': 'square',
            'atoms': [9],
          },
          {
            'id': 5,
            'kind': 'square',
            'atoms': [0, 9],
          },
        ],
      }),
    );

    expect(read.texts[0]!.captionOf, isNull);
    expect(read.texts[1]!.onBracket, isNull);
    expect(read.arrows[0]!.fromItems, const [ItemRef.atom(0)]);
    expect(read.arrows[0]!.toItems, isEmpty);
    expect(read.arrows[0]!.headPart, isNull);
    expect(read.arrows[0]!.reagents, {0});
    expect(read.brackets.keys, [5]);
    expect(read.brackets[5]!.atoms, {0});
    expect(read.groups.every((group) => group.atoms.isNotEmpty), isTrue);
  });

  group('rejects', () {
    void expectRejected(String text, String message) => expect(
      () => readChemKovaFile(text),
      throwsA(
        isA<FormatException>().having((e) => e.message, 'message', message),
      ),
    );

    test('text that is not JSON', () {
      expectRejected('M  END', 'Not a ChemKova file');
    });

    test('JSON from another program', () {
      expectRejected('{"atoms": []}', 'Not a ChemKova file');
    });

    test('files from a newer version', () {
      expectRejected(
        file({'atoms': [], 'bonds': []}, version: chemKovaFormatVersion + 1),
        'The file needs a newer version of ChemKova (format version '
        '${chemKovaFormatVersion + 1})',
      );
    });

    test('unknown elements', () {
      expectRejected(
        file({
          'atoms': [
            {'id': 0, 'element': 'Xx', 'x': 0, 'y': 0},
          ],
          'bonds': [],
        }),
        'atom 0: unknown element "Xx"',
      );
    });

    test('missing fields', () {
      expectRejected(
        file({
          'atoms': [
            {'id': 0, 'element': 'C', 'x': 0},
          ],
          'bonds': [],
        }),
        'atom 0: "y" is missing',
      );
    });

    test('bonds to missing atoms', () {
      expectRejected(
        file({
          'atoms': [
            {'id': 0, 'element': 'C', 'x': 0, 'y': 0},
          ],
          'bonds': [
            {'id': 4, 'begin': 0, 'end': 9},
          ],
        }),
        'Bond 4 refers to a missing atom',
      );
    });

    test('duplicate atom ids', () {
      expectRejected(
        file({
          'atoms': [
            {'id': 0, 'element': 'C', 'x': 0, 'y': 0},
            {'id': 0, 'element': 'C', 'x': 1, 'y': 0},
          ],
          'bonds': [],
        }),
        'Duplicate atom id 0',
      );
    });

    test('unknown text scripts', () {
      expectRejected(
        jsonEncode({
          'format': 'chemkova',
          'version': 3,
          'molecule': {'atoms': [], 'bonds': []},
          'texts': [
            {
              'id': 0,
              'x': 0,
              'y': 0,
              'runs': [
                {'text': 'a', 'script': 'sideways'},
              ],
            },
          ],
        }),
        'text 0: unknown script "sideways"',
      );
    });

    test('unknown arrow kinds', () {
      expectRejected(
        jsonEncode({
          'format': 'chemkova',
          'version': 4,
          'molecule': {'atoms': [], 'bonds': []},
          'arrows': [
            {
              'id': 0,
              'kind': 'curly',
              'tail': {'x': 0, 'y': 0},
              'head': {'x': 1, 'y': 0},
            },
          ],
        }),
        'arrow 0: unknown kind "curly"',
      );
    });

    test('frames whose margins leave no room', () {
      final file = writeChemKovaFile(
        Document(
          frames: {
            0: Frame(topLeft: const Point2(0, 0), width: 100, height: 100),
          },
        ),
      ).replaceFirst(
        '"width": 100',
        '"width": 100, '
            '"margins": {"left": 60, "top": 0, "right": 60, "bottom": 0}',
      );
      expect(() => readChemKovaFile(file), throwsFormatException);
    });

    test('numbers too large to be numbers', () {
      String charged(String atom) => file({
        'atoms': [
          {'id': 0, 'element': 'N', 'x': 0, 'y': 0, 'charge': 1},
        ],
        'bonds': [],
      }).replaceFirst('"charge":1', '"charge":1,$atom');
      expectRejected(
        charged('"chargeAngle":1e999'),
        'atom 0: "chargeAngle" is not a finite number',
      );
      expectRejected(
        charged('"electronPairs":[{"angle":-1e999}]'),
        'atom 0 electron pair: "angle" is not a finite number',
      );
      expectRejected(
        charged('"radicalAngles":[1e999]'),
        'atom 0: "radicalAngles" has the wrong type',
      );
    });

    test('unknown bond orders', () {
      expectRejected(
        file({
          'atoms': [
            {'id': 0, 'element': 'C', 'x': 0, 'y': 0},
            {'id': 1, 'element': 'C', 'x': 1, 'y': 0},
          ],
          'bonds': [
            {'id': 0, 'begin': 0, 'end': 1, 'order': 4},
          ],
        }),
        'bond 0: unknown bond order 4',
      );
    });
  });
}

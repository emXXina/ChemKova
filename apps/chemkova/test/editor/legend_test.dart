// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/acs_style.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/file_format.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/legend.dart';
import 'package:chemkova/src/editor/renderer.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');
final oxygen = ChemicalElement.parse('O');

/// CH3–R1, with "R1 = …" below it and, unless [fragment] is false, an OCH3
/// fragment after it, bonded through O to its attachment point.
Document drawing({
  String written = '',
  bool fragment = true,
  int rGroups = 1,
}) => Document(
  molecule: Molecule(
    atoms: {
      0: Atom(carbon),
      1: Atom(carbon, alias: 'R^1', position: const Point2(1.5, 0)),
      if (rGroups > 1)
        2: Atom(carbon, alias: 'R^1', position: const Point2(-1.3, 0.75)),
      if (fragment) ...{
        10: Atom(
          carbon,
          alias: attachmentPointAlias,
          position: const Point2(1.5, -3),
        ),
        11: Atom(oxygen, position: const Point2(3, -3)),
        12: Atom(carbon, position: const Point2(4.3, -3.75)),
      },
    },
    bonds: {
      0: const Bond(0, 1),
      if (rGroups > 1) 1: const Bond(0, 2),
      if (fragment) ...{10: const Bond(10, 11), 11: const Bond(11, 12)},
    },
  ),
  texts: {
    0: TextItem([
      const TextRun('R'),
      const TextRun('1', script: TextScript.superscript),
      TextRun(' = $written'),
    ], position: const Point2(0, -3)),
  },
);

Editor editorWith(Document document) => Editor()..load(document);

/// [document] saved as an RGfile and opened again.
Document reopened(Document document) =>
    FileFormat.molfile.read(writeRGroupMolfile(document, estimateSpanWidth));

void main() {
  group('reading', () {
    test('finds written labels', () {
      final legend = readLegend(
        drawing(written: 'H, Me', fragment: false),
        estimateSpanWidth,
      );
      expect([
        for (final option in legend.optionsFor('R^1'))
          (option as LabelOption).label,
      ], ['H', 'Me']);
    });

    test('finds a fragment after the text', () {
      final legend = readLegend(drawing(), estimateSpanWidth);
      final option = legend.optionsFor('R^1').single as FragmentOption;
      expect(option.atomIds, {10, 11, 12});
      expect(option.attachmentPoints, [10]);
      expect(legend.fragmentAtomIds, {10, 11, 12});
    });

    test('a fragment the text runs into isn\'t after it', () {
      final legend = readLegend(drawing(written: 'H, Me'), estimateSpanWidth);
      expect(legend.optionsFor('R^1'), hasLength(2));
      expect(legend.fragmentAtomIds, isEmpty);
    });

    test('reads several placeholders and primes on the left', () {
      final document = Document(
        texts: {
          0: TextItem(const [
            TextRun("R1, R' = H"),
          ], position: const Point2(0, 0)),
        },
      );
      final legend = readLegend(document, estimateSpanWidth);
      expect(legend.definitions.single.labels, ['R^1', "R'"]);
      expect(legend.optionsFor("R'"), hasLength(1));
    });

    test('a lowered number counts R groups rather than numbering one', () {
      Legend legendOf(List<TextRun> runs) => readLegend(
        Document(
          molecule: drawing().molecule,
          texts: {0: TextItem(runs, position: const Point2(0, -3))},
        ),
        estimateSpanWidth,
      );
      final two = legendOf(const [
        TextRun('R'),
        TextRun('2', script: TextScript.subscript),
        TextRun(' = Me'),
      ]);
      expect(two.definitionsOf('R'), hasLength(1));
      expect(two.definitionsOf('R^2'), isEmpty);
      final twoSecond = legendOf(const [
        TextRun('R'),
        TextRun('2', script: TextScript.superscript),
        TextRun('2', script: TextScript.subscript),
        TextRun(' = H'),
      ]);
      expect(twoSecond.definitionsOf('R^2'), hasLength(1));
      final plain = legendOf(const [TextRun('R2 = H')]);
      expect(plain.definitionsOf('R^2'), hasLength(1));
    });

    test('leaves out other texts and fragments far from a definition', () {
      final document = Document(
        molecule: drawing().molecule,
        texts: {
          0: TextItem(const [TextRun('a = b')], position: const Point2(0, -3)),
          1: TextItem(const [TextRun('R1 =')], position: const Point2(0, -9)),
        },
      );
      final legend = readLegend(document, estimateSpanWidth);
      expect(legend.definitions.single.textId, 1);
      expect(legend.optionsFor('R^1'), isEmpty);
    });

    test('names a fragment by its formula', () {
      final document = drawing();
      final option = readLegend(
        document,
        estimateSpanWidth,
      ).optionsFor('R^1').single;
      expect(optionName(document.molecule, option, estimateSpanWidth), 'CH₃O');
    });
  });

  group('expanding', () {
    test('puts a fragment in with its bond laid onto the R group\'s', () {
      final editor = editorWith(drawing());
      final option = editor.definitionOptions(1, '').single;
      expect(editor.expandPlaceholder(1, '', option), isTrue);

      final molecule = editor.molecule;
      expect(molecule.atoms[1]!.element, oxygen);
      expect(molecule.atoms[1]!.position.distanceTo(const Point2(1.5, 0)),
          lessThan(1e-9));
      final [methyl] = [
        for (final id in molecule.bondIdsOf(1))
          if (molecule.bonds[id]!.otherAtom(1) != 0)
            molecule.bonds[id]!.otherAtom(1),
      ];
      expect(
        molecule.atoms[methyl]!.position.distanceTo(const Point2(2.8, -0.75)),
        lessThan(1e-9),
      );
      expect(editor.document.texts, isEmpty);
      expect(molecule.atoms.keys, isNot(contains(10)));
      expect(writeSmiles(molecule), 'COC');
      editor.undo();
      expect(editor.molecule.atoms[1]!.alias, 'R^1');
      expect(editor.document.texts, hasLength(1));
    });

    test('a written label is applied as typed', () {
      final editor = editorWith(drawing(written: 'Me', fragment: false));
      final option = editor.definitionOptions(1, '').single;
      expect(editor.definitionName(option), 'Me');
      editor.expandPlaceholder(1, '', option);
      expect(editor.molecule.atoms[1]!.alias, 'Me');
      expect(editor.document.texts, isEmpty);
    });

    test('two R groups have no definition to expand to until drawn out', () {
      final editor = editorWith(drawing(written: 'Me, CH2OH'));
      final options = editor.definitionOptions(1, '');
      expect(options, hasLength(2));
      editor.setAtomLabel(1, 'R^1_2');
      expect(editor.definitionOptions(1, ''), isEmpty);
      expect(editor.expandPlaceholder(1, '', options.first), isFalse);
      expect(editor.molecule.atoms[1]!.alias, 'R^1_2');
    });

    test('two R groups on one bond are drawn out as two atoms', () {
      final editor = editorWith(
        Document(molecule: drawing(fragment: false).molecule),
      );
      expect(editor.canExpandSeveral(1, 'R^1'), isFalse);
      expect(editor.expandSeveral(1, 'R^1'), isFalse);
      expect(editor.canExpandSeveral(1, 'R_2'), isTrue);
      expect(editor.expandSeveral(1, 'R_2'), isTrue);

      final molecule = editor.molecule;
      expect(molecule.atoms, hasLength(3));
      expect(molecule.bonds, hasLength(2));
      final ends = [
        for (final bond in molecule.bonds.values) molecule.atoms[bond.end]!,
      ];
      expect(ends.map((atom) => atom.alias), ['R', 'R']);
      // 120° apart, as a carbon's two bonds are.
      expect(
        ends.map((atom) => atom.position.angle * 180 / math.pi).toList()
          ..sort(),
        [closeTo(-60, 1e-6), closeTo(60, 1e-6)],
      );
      for (final atom in ends) {
        expect(atom.position.length, closeTo(1.5, 0.05));
      }

      editor.undo();
      expect(editor.molecule.atoms, hasLength(2));
      expect(editor.molecule.atoms[1]!.alias, 'R^1');
    });

    test('several of a placeholder share the room beside the other bonds, '
        'and keep their definition', () {
      final editor = editorWith(
        drawing(written: 'Me', fragment: false, rGroups: 2),
      )..setAtomLabel(1, 'R^1_2');
      expect(editor.expandSeveral(1, ''), isTrue);

      final molecule = editor.molecule;
      final ends = [
        for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
          if (id != 0 && id != 2) atom,
      ];
      expect(ends.map((atom) => atom.alias), ['R^1', 'R^1']);
      // The other bond leaves at 150°, so these go 120° from it and from
      // each other.
      expect(
        ends.map((atom) => atom.position.angle * 180 / math.pi).toList()
          ..sort(),
        [closeTo(-90, 0.05), closeTo(30, 0.05)],
      );
      expect(editor.document.texts, hasLength(1));
      for (final id in molecule.atoms.keys.where((id) => id != 0)) {
        expect(editor.definitionOptions(id, ''), hasLength(1));
      }
    });

    test('exports draw several of a placeholder out and fill each in', () {
      final open = editorWith(
        Document(molecule: drawing(fragment: false).molecule),
      )..setAtomLabel(1, 'R^1_2');
      expect(writeSmiles(open.expandedMolecule), 'C([*:1])[*:1]');

      final label = editorWith(drawing(written: 'Me', fragment: false))
        ..setAtomLabel(1, 'R^1_2');
      expect(writeSmiles(label.expandedMolecule), 'C(C)C');
      expect(label.exportWarnings, isEmpty);

      final fragment = editorWith(drawing())..setAtomLabel(1, 'R^1_2');
      expect(writeSmiles(fragment.expandedMolecule), 'C(OC)OC');
    });

    test('an atom counts a bond for each of several of a placeholder', () {
      final editor = editorWith(
        Document(
          molecule: Molecule(
            atoms: {
              0: Atom(carbon, position: const Point2(-1.5, 0)),
              1: Atom(oxygen),
              2: Atom(carbon, alias: 'R_2', position: const Point2(1.5, 0)),
            },
            bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
          ),
        ),
      );
      final warning = editor.warnings.single;
      expect(warning.atomId, 1);
      expect(warning.message, startsWith('O has 3 bonds'));
      // Drawn out it's the same, once it no longer waits as just drawn.
      expect(editor.expandSeveral(2, ''), isTrue);
      expect(
        editorWith(editor.document).warnings.single.message,
        warning.message,
      );
    });

    test('a group counts several of a placeholder as exports read it', () {
      Editor ester({required bool chain}) => editorWith(
        Document(
          molecule: Molecule(
            atoms: {
              if (chain) 0: Atom(carbon, position: const Point2(-1.5, 0)),
              1: Atom(carbon, alias: 'CO2'),
              2: Atom(carbon, alias: 'R_2', position: const Point2(1.5, 0)),
            },
            bonds: {if (chain) 0: const Bond(0, 1), 1: const Bond(1, 2)},
          ),
        ),
      );
      // The link between two R groups, as drawn out.
      expect(ester(chain: false).warnings, isEmpty);
      expect(
        writeSmiles(ester(chain: false).expandedMolecule),
        'C([*:1])(=O)O[*:1]',
      );
      // Expand reads it the same way.
      final expanded = ester(chain: false);
      expect(expanded.expandLabel(1, 'CO2'), isTrue);
      expect(writeSmiles(expanded.molecule), 'C([*:1])(=O)O[*:1]');
      expanded.undo();
      expect(expanded.molecule.atoms, hasLength(2));
      expect(
        ester(chain: true).warnings.single.message,
        'CO2 has 3 bonds, but can form only 2 bonds.',
      );
    });

    test('too many of a placeholder to draw out have no Expand', () {
      final editor = editorWith(
        Document(molecule: drawing(fragment: false).molecule),
      );
      expect(editor.canExpandSeveral(1, 'R_20'), isTrue);
      expect(editor.canExpandSeveral(1, 'R_21'), isFalse);
      expect(editor.expandSeveral(1, 'R_9999'), isFalse);
    });

    test('several of a placeholder aren\'t drawn out without a bond, or '
        'with more than one', () {
      final lone = editorWith(
        Document(molecule: Molecule(atoms: {0: Atom(carbon, alias: 'R_3')})),
      );
      expect(lone.canExpandSeveral(0, ''), isFalse);

      final between = editorWith(
        Document(
          molecule: Molecule(
            atoms: {
              0: Atom(carbon, position: const Point2(-1.5, 0)),
              1: Atom(carbon, alias: 'R_2'),
              2: Atom(carbon, position: const Point2(1.5, 0)),
            },
            bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
          ),
        ),
      );
      expect(between.expandSeveral(1, ''), isFalse);
      expect(between.molecule.atoms, hasLength(3));
    });

    test('three of a placeholder take a wedge each', () {
      final document = drawing(fragment: false);
      final editor = editorWith(
        Document(
          molecule: Molecule(
            atoms: document.molecule.atoms,
            bonds: {0: const Bond(0, 1, stereo: BondStereo.wedge)},
          ),
        ),
      );
      expect(editor.expandSeveral(1, 'X_3'), isTrue);
      final bonds = editor.molecule.bonds.values;
      expect(bonds, hasLength(3));
      expect(bonds.map((bond) => bond.begin), everyElement(0));
      expect(bonds.map((bond) => bond.stereo), everyElement(BondStereo.wedge));
      expect(
        [
          for (final bond in bonds)
            (editor.molecule.atoms[bond.end]!.position.angle * 180 / math.pi)
                .round(),
        ]..sort(),
        [-90, 0, 90],
      );
    });

    test('the definition stays while another R group uses it', () {
      final editor = editorWith(drawing(rGroups: 2));
      editor.expandPlaceholder(1, '', editor.definitionOptions(1, '').single);
      expect(editor.document.texts, hasLength(1));
      expect(editor.definitionOptions(2, ''), hasLength(1));
    });

    test('atoms in the legend aren\'t expanded', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule.replaceAtom(
            12,
            Atom(carbon, alias: 'R^1', position: const Point2(4.3, -3.75)),
          ),
          texts: document.texts,
        ),
      );
      expect(editor.isPlaceholderLabel(12, ''), isFalse);
      expect(editor.isPlaceholderLabel(1, ''), isTrue);
      expect(editor.isPlaceholderLabel(0, ''), isFalse);
      expect(editor.isPlaceholderLabel(0, 'Ar'), isTrue);
    });
  });

  group('adding a definition', () {
    test('writes R¹ = below the drawing with a bond to draw on', () {
      final plain = editorWith(
        Document(molecule: drawing(fragment: false).molecule),
      );

      expect(plain.addDefinition(1, ''), isNotNull);
      final text = plain.document.texts.values.single;
      expect([for (final run in text.runs) run.text], ['R', '1', ' =']);
      expect(text.runs[1].script, TextScript.superscript);
      final option = plain.definitionOptions(1, '').single;
      expect(plain.definitionName(option), 'CH₃');
      expect(
        modelToPage(text.position).y,
        greaterThan(modelToPage(const Point2(0, 0)).y),
      );
      plain.undo();
      expect(plain.document.texts, isEmpty);
    });

    test('a second one goes close below the first and its fragment', () {
      final editor = editorWith(drawing(fragment: false));
      editor.setAtomLabel(0, 'R^2');
      editor.addDefinition(0, '');
      final [first, second] = editor.document.texts.values.toList();
      final gap =
          modelToPage(second.position).y - modelToPage(first.position).y;
      expect(gap, greaterThan(AcsStyle.fontSize));
      expect(gap, lessThan(2.5 * AcsStyle.fontSize));
      expect(editor.legend.optionsFor('R^2'), hasLength(1));
    });
  });

  group('exports', () {
    test('SMILES and molfiles leave the legend\'s fragments out', () {
      final editor = editorWith(drawing(fragment: false));
      expect(writeSmiles(editor.expandedMolecule), 'C[*:1]');
    });

    test('a placeholder defined one way is filled in', () {
      // R¹ = the drawn OCH3 fragment.
      final fragment = editorWith(drawing(rGroups: 2));
      expect(writeSmiles(fragment.expandedMolecule), 'C(OC)OC');
      expect(fragment.exportWarnings, isEmpty);
      final file = FileFormat.molfile.write(
        drawing(),
        widthOf: estimateSpanWidth,
      );
      expect(readMolfile(file).atoms.values.map((a) => a.element.symbol), [
        'C',
        'O',
        'C',
      ]);
      final label = editorWith(drawing(written: 'Et', fragment: false));
      expect(writeSmiles(label.expandedMolecule), 'CCC');
      final hydrogen = editorWith(drawing(written: 'H', fragment: false));
      // A hydrogen atom, as Expand draws it.
      expect(writeSmiles(hydrogen.expandedMolecule), 'C[H]');
    });

    test('a placeholder defined several ways stays open, and says so', () {
      final editor = editorWith(drawing(written: 'Me, Et', fragment: false));
      expect(writeSmiles(editor.expandedMolecule), 'C[*:1]');
      expect(
        editor.exportWarnings,
        contains(
          'R¹ has more than one definition here, so SMILES and molfile '
          'exports leave it open, as any atom. Save molfile with R groups… '
          'writes every definition.',
        ),
      );
    });

    test('a group holding a placeholder defined one way is drawn out', () {
      final document = drawing(written: 'Me', fragment: false);
      final editor = editorWith(
        Document(
          molecule: document.molecule.replaceAtom(
            1,
            Atom(carbon, alias: 'OR^1', position: const Point2(1.5, 0)),
          ),
          texts: document.texts,
        ),
      );
      expect(writeSmiles(editor.expandedMolecule), 'COC');
    });

    test('a definition that uses another placeholder is filled in turn', () {
      final document = drawing(written: 'CH2R^2', fragment: false);
      final editor = editorWith(
        Document(
          molecule: document.molecule,
          texts: {
            ...document.texts,
            1: TextItem([
              const TextRun('R'),
              const TextRun('2', script: TextScript.superscript),
              const TextRun(' = OH'),
            ], position: const Point2(0, -5)),
          },
        ),
      );
      expect(writeSmiles(editor.expandedMolecule), 'CCO');
    });

    test('the RGfile holds the definitions', () {
      final text = writeRGroupMolfile(drawing(), estimateSpanWidth);
      expect(text, startsWith(r'$MDL'));
      expect(RegExp(r'\$CTAB').allMatches(text).length, 2);
      expect(text, contains('M  APO  1   1   1'));
      expect(text, contains(r'$RGP'));
    });
  });

  group('opening an RGfile', () {
    test('writes the definitions below the structure as a legend', () {
      final document = reopened(drawing());

      final legend = readLegend(document, estimateSpanWidth);
      final definition = legend.definitions.single;
      expect(definition.labels, ['R^1']);
      expect(definition.options.single, isA<FragmentOption>());
      final structureBottom = [
        for (final id in withoutLegend(document, estimateSpanWidth).atoms.keys)
          modelToPage(document.molecule.atoms[id]!.position).y,
      ].reduce(math.max);
      for (final id in legend.fragmentAtomIds) {
        expect(
          modelToPage(document.molecule.atoms[id]!.position).y,
          greaterThan(structureBottom),
        );
      }
      expect(document.texts.values.single.text, 'R1 =');
    });

    test('written labels come back as the definition\'s text', () {
      final document = reopened(drawing(written: 'H, Me', fragment: false));

      expect(document.texts.values.single.text, 'R1 = H, Me');
      expect(document.molecule.atoms, hasLength(2));
      final options = readLegend(document, estimateSpanWidth).optionsFor('R^1');
      expect([for (final option in options) (option as LabelOption).label], [
        'H',
        'Me',
      ]);
    });

    test('written labels and drawn fragments come back together', () {
      // Moved left, as the longer text would run into the fragment.
      final drawn = drawing(written: 'CO2Me');
      final original = Document(
        molecule: drawn.molecule,
        texts: {0: drawn.texts[0]!.movedTo(const Point2(-4, -3))},
      );
      expect(
        readLegend(original, estimateSpanWidth).optionsFor('R^1'),
        hasLength(2),
      );
      final document = reopened(original);

      final text = document.texts.values.single;
      expect(text.text, 'R1 = CO2Me');
      final subscripts = text.runs.where(
        (run) => run.script == TextScript.subscript,
      );
      expect(subscripts.single.text, '2');
      final options = readLegend(document, estimateSpanWidth).optionsFor('R^1');
      expect(options.first, isA<LabelOption>());
      expect(options.last, isA<FragmentOption>());
    });

    test('expands as the drawing it was saved from', () {
      final editor = editorWith(reopened(drawing()));
      final atomId = editor.molecule.atoms.entries
          .firstWhere(
            (entry) =>
                entry.value.alias == 'R^1' &&
                !readLegend(
                  editor.document,
                  estimateSpanWidth,
                ).fragmentAtomIds.contains(entry.key),
          )
          .key;
      editor.expandPlaceholder(
        atomId,
        '',
        editor.definitionOptions(atomId, '').single,
      );
      expect(writeSmiles(editor.molecule), 'COC');
    });

    test('fragments beyond the text\'s reach start a row of their own', () {
      Molecule chain(int length) => Molecule(
        atoms: {
          0: Atom(carbon, alias: attachmentPointAlias),
          for (var i = 1; i <= length; i++)
            i: Atom(carbon, position: Point2(1.3 * i, i.isOdd ? 0.75 : 0)),
        },
        bonds: {for (var i = 0; i < length; i++) i: Bond(i, i + 1)},
      );
      final structure = Molecule(
        atoms: {
          0: Atom(carbon),
          1: Atom(carbon, alias: 'R^1', position: const Point2(1.5, 0)),
        },
        bonds: {0: const Bond(0, 1)},
      );
      final text = writeRGroupFile(structure, {
        'R^1': [for (var i = 0; i < 5; i++) chain(6)],
      });

      final document = FileFormat.molfile.read(text);

      expect(document.texts.length, greaterThan(1));
      final legend = readLegend(document, estimateSpanWidth);
      expect(legend.optionsFor('R^1'), hasLength(5));
    });
  });

  test('an attachment point is drawn as a wavy line, without a label', () {
    final molecule = drawing().molecule;
    expect(atomLabel(molecule, 10), isNull);
    final wave = attachmentMark(molecule, 10)!;
    final ends = [wave.first.from, wave.last.to];
    expect(
      ends[0].x - ends[1].x,
      closeTo(0, 1e-9),
      reason: 'across a horizontal bond',
    );
  });

  group('two bonds', () {
    /// N–R1–CH3, with R1 = O–CH2 drawn below with two attachment points.
    Document linker({bool definition = true}) => Document(
      molecule: Molecule(
        atoms: {
          0: Atom(ChemicalElement.parse('N')),
          1: Atom(carbon, alias: 'R^1', position: const Point2(1.3, 0.75)),
          2: Atom(carbon, position: const Point2(2.6, 0)),
          if (definition) ...{
            10: Atom(
              carbon,
              alias: attachmentPointAlias,
              position: const Point2(1.5, -3),
            ),
            11: Atom(oxygen, position: const Point2(2.8, -2.25)),
            12: Atom(carbon, position: const Point2(4.1, -3)),
            13: Atom(
              carbon,
              alias: attachmentPointAlias,
              position: const Point2(5.4, -2.25),
            ),
          },
        },
        bonds: {
          0: const Bond(0, 1),
          1: const Bond(1, 2),
          if (definition) ...{
            10: const Bond(10, 11),
            11: const Bond(11, 12),
            12: const Bond(12, 13),
          },
        },
      ),
      texts: {
        0: TextItem(const [
          TextRun('R'),
          TextRun('1', script: TextScript.superscript),
          TextRun(' ='),
        ], position: const Point2(0, -3)),
      },
    );

    test('a fragment with two attachment points defines a linker', () {
      final editor = editorWith(linker());
      final option = editor.definitionOptions(1, '').single as FragmentOption;
      expect(option.attachmentPoints, [10, 13]);
    });

    test('fragments with one attachment point don\'t fit a linker', () {
      final legend = readLegend(drawing(), estimateSpanWidth);
      expect(legend.optionsFor('R^1', bonds: 2), isEmpty);
      expect(legend.optionsFor('R^1', bonds: 1), hasLength(1));
    });

    test('expanding puts the linker in and moves what comes after', () {
      final editor = editorWith(linker());
      editor.expandPlaceholder(1, '', editor.definitionOptions(1, '').single);
      final molecule = editor.molecule;
      expect(molecule.atoms[1]!.element, oxygen);
      expect(editor.document.texts, isEmpty);
      expect(writeSmiles(molecule), 'NOCC');
      for (final bond in molecule.bonds.values) {
        final length = molecule.atoms[bond.begin]!.position.distanceTo(
          molecule.atoms[bond.end]!.position,
        );
        expect(length, closeTo(modelBondLength, 0.05));
      }
    });

    test('Add Definition writes a carbon between two attachment points', () {
      final editor = editorWith(linker(definition: false));
      expect(editor.addDefinition(1, ''), isNotNull);
      final option = editor.definitionOptions(1, '').single as FragmentOption;
      expect(option.attachmentPoints, hasLength(2));
      expect(editor.definitionName(option), 'CH₂');
      editor.expandPlaceholder(1, '', option);
      expect(writeSmiles(editor.molecule), 'NCC');
    });

    test('a linker opened from an RGfile keeps its direction', () {
      final editor = editorWith(reopened(linker()));
      final atomId = editor.molecule.atoms.entries
          .firstWhere((entry) => entry.value.alias == 'R^1')
          .key;
      final option =
          editor.definitionOptions(atomId, '').single as FragmentOption;
      expect(option.attachmentPoints, hasLength(2));
      editor.expandPlaceholder(atomId, '', option);
      expect(writeSmiles(editor.molecule), 'NOCC');
    });

    test('the RGfile marks both attachment points', () {
      final text = writeRGroupMolfile(linker(), estimateSpanWidth);
      expect(text, contains('M  APO  2   1   1   2   2'));
      expect(text, contains('M  AAL'));
    });
  });

  group('three bonds', () {
    /// N, O and S on R1.
    Editor branched() => editorWith(
      Document(
        molecule: Molecule(
          atoms: {
            0: Atom(
              ChemicalElement.parse('N'),
              position: const Point2(-1.5, 0),
            ),
            1: Atom(carbon, alias: 'R^1'),
            2: Atom(oxygen, position: const Point2(0.75, 1.3)),
            3: Atom(
              ChemicalElement.parse('S'),
              position: const Point2(0.75, -1.3),
            ),
          },
          bonds: {
            0: const Bond(0, 1),
            1: const Bond(1, 2),
            2: const Bond(1, 3),
          },
        ),
      ),
    );

    test('get no warning without a definition', () {
      expect(branched().warnings, isEmpty);
    });

    test('Add Definition writes a carbon with three attachment points', () {
      final editor = branched();
      expect(editor.addDefinition(1, ''), isNotNull);
      final option = editor.definitionOptions(1, '').single as FragmentOption;
      expect(option.attachmentPoints, hasLength(3));
      expect(editor.warnings.single.textId, isNotNull);
      expect(editor.expandPlaceholder(1, '', option), isTrue);
      final molecule = editor.molecule;
      expect(molecule.atoms[1]!.alias, isNull);
      expect(molecule.atoms.values.where(isAttachmentPoint), isEmpty);
      expect({
        for (final id in molecule.bondIdsOf(1))
          molecule.bonds[id]!.otherAtom(1),
      }, {0, 2, 3});
      expect(editor.document.texts, isEmpty);
    });

    test('a fragment with one attachment point gets a warning', () {
      final document = drawing();
      final (withFirst, first) = document.molecule.addAtom(
        Atom(oxygen, position: const Point2(2.25, 1.3)),
      );
      final (withSecond, second) = withFirst.addAtom(
        Atom(oxygen, position: const Point2(2.25, -1.3)),
      );
      final editor = editorWith(
        Document(
          molecule: withSecond
              .addBond(Bond(1, first))
              .$1
              .addBond(Bond(1, second))
              .$1,
          texts: document.texts,
        ),
      );
      expect(
        [
          for (final warning in editor.warnings)
            if (warning.atomId != null) warning.message,
        ],
        [
          'R¹ has 3 bonds, so what it stands for needs 3 attachment points, '
              'but this fragment has 1.',
        ],
      );
      expect(editor.definitionOptions(1, ''), isEmpty);
    });

    test('a definition gets a warning that RGfiles leave it out', () {
      final editor = branched()..addDefinition(1, '');
      final warning = editor.warnings.single;
      expect(warning.textId, editor.document.texts.keys.single);
      expect(
        warning.message,
        'RGfiles mark at most 2 attachment points, so Save molfile with R '
        'groups… leaves out what R¹ stands for, as it has 3 bonds.',
      );
      expect(editor.exportWarnings.single, warning.message);
      expect(
        writeRGroupMolfile(editor.document, estimateSpanWidth),
        isNot(contains(r'$RGP')),
      );
    });
  });

  group('free text ChemKova doesn\'t know', () {
    /// CH3–[label], as [drawing] draws CH3–R1, with [texts].
    Document labelled(String label, {Map<int, TextItem> texts = const {}}) =>
        Document(
          molecule: drawing(fragment: false).molecule.replaceAtom(
            1,
            Atom(carbon, alias: label, position: const Point2(1.5, 0)),
          ),
          texts: texts,
        );

    test('is defined as an R group is, which settles its warning', () {
      final editor = editorWith(labelled('Pol'));
      expect(editor.isPlaceholderLabel(1, ''), isTrue);
      expect(editor.isPlaceholderLabel(1, 'OMe'), isFalse);
      expect(editor.isPlaceholderLabel(1, 'N'), isFalse);
      expect(editor.warnings.single.message, startsWith('"Pol" isn\'t'));
      expect(editor.addDefinition(1, ''), isNotNull);
      expect(editor.document.texts.values.single.text, 'Pol =');
      expect(editor.warnings, isEmpty);
      final option = editor.definitionOptions(1, '').single;
      expect(editor.expandPlaceholder(1, '', option), isTrue);
      expect(writeSmiles(editor.molecule), 'CC');
      expect(editor.document.texts, isEmpty);
    });

    test('a written label defines it, and exports fill it in', () {
      final editor = editorWith(
        labelled(
          'Pol',
          texts: {
            0: TextItem(const [
              TextRun('Pol = Me'),
            ], position: const Point2(0, -3)),
          },
        ),
      );
      expect(editor.legend.optionsFor('Pol'), hasLength(1));
      expect(editor.warnings, isEmpty);
      expect(editor.exportWarnings, isEmpty);
      expect(writeSmiles(editor.expandedMolecule), 'CC');
    });

    test('a text naming a label no atom has isn\'t a definition', () {
      final document = labelled(
        'Pol',
        texts: {
          0: TextItem(const [
            TextRun('T = 25 °C'),
          ], position: const Point2(0, -3)),
        },
      );
      expect(readLegend(document, estimateSpanWidth).definitions, isEmpty);
    });

    test('its definition names it as drawn, with subscripts', () {
      for (final label in ['Pol2', 'Pol_2']) {
        final editor = editorWith(labelled(label));
        editor.addDefinition(1, '');
        final text = editor.document.texts.values.single;
        expect([for (final run in text.runs) run.text], ['Pol', '2', ' =']);
        expect(text.runs[1].script, TextScript.subscript);
        expect(editor.legend.optionsFor(label), hasLength(1));
        expect(editor.warnings, isEmpty);
      }
    });

    test('a raised part names it as drawn, typed or added', () {
      for (final (label, raised) in [('Pol^a', 'a'), ('Pol^{ab}', 'ab')]) {
        final typed = editorWith(
          labelled(
            label,
            texts: {
              0: TextItem([
                const TextRun('Pol'),
                TextRun(raised, script: TextScript.superscript),
                const TextRun(' = Me'),
              ], position: const Point2(0, -3)),
            },
          ),
        );
        expect(typed.legend.optionsFor(label), hasLength(1));
        expect(typed.warnings, isEmpty);
        final added = editorWith(labelled(label))..addDefinition(1, '');
        expect(added.legend.optionsFor(label), hasLength(1));
        expect(added.warnings, isEmpty);
      }
    });

    test('a metal in brackets has no warning and is defined as drawn', () {
      for (final (label, raised) in [('[Pd^0]', '0'), ('[Pd^{II}]', 'II')]) {
        expect(editorWith(labelled(label)).warnings, isEmpty);
        final typed = editorWith(
          labelled(
            label,
            texts: {
              0: TextItem([
                const TextRun('[Pd'),
                TextRun(raised, script: TextScript.superscript),
                const TextRun('] = Pd(PPh3)2'),
              ], position: const Point2(0, -3)),
            },
          ),
        );
        expect(typed.legend.optionsFor(label), hasLength(1));
        expect(typed.warnings, isEmpty);
        final added = editorWith(labelled(label))..addDefinition(1, '');
        expect(added.document.texts.values.single.text, '[Pd$raised] =');
        expect(added.legend.optionsFor(label), hasLength(1));
      }
    });

    test('a metal in brackets is drawn with the metal on its atom', () {
      final label = atomLabel(labelled('[Pd^{II}]').molecule, 1)!;
      expect(
        [for (final span in label.spans) span.text],
        ['[', 'Pd', 'II', ']'],
      );
      expect(label.leadIndex, 1);
      expect(label.spans[2].raised, isTrue);
    });

    test('an RGfile keeps its definition', () {
      final editor = editorWith(labelled('Pol'))..addDefinition(1, '');
      final opened = editorWith(reopened(editor.document));
      final atomId = opened.molecule.atoms.entries
          .firstWhere((entry) => entry.value.alias == 'Pol')
          .key;
      expect(opened.definitionOptions(atomId, ''), hasLength(1));
    });
  });

  test('a lone attachment point draws its bond to the right', () {
    final editor = editorWith(
      Document(
        molecule: Molecule(
          atoms: {0: Atom(carbon, alias: attachmentPointAlias)},
        ),
      ),
    );
    editor
      ..hover(modelToPage(const Point2(0, 0)))
      ..press(modelToPage(const Point2(0, 0)))
      ..release(modelToPage(const Point2(0, 0)));
    final end = editor.molecule.atoms.values.last.position;
    expect(end.y, closeTo(0, 1e-9));
    expect(end.x, greaterThan(0));
  });

  test('editing a definition highlights its fragment and R groups', () {
    final editor = editorWith(drawing(rGroups: 2));
    final ops = editor.editingTextOf(
      0,
      editor.pageAnchorOf(0),
      editor.document.texts[0]!.runs,
    );
    expect(ops.whereType<AtomHighlightOp>(), hasLength(3));
    final attachment = editor.editingLabelOf(10, '*');
    expect(attachment.whereType<TextHighlightOp>(), hasLength(1));
  });

  group('linked highlights', () {
    int linksWhileHovering(Editor editor, Point2 model) {
      editor.hover(modelToPage(model));
      return editor.drawing
          .where((op) => op is AtomHighlightOp || op is TextHighlightOp)
          .length;
    }

    test('hovering the R group shows its text and attachment point', () {
      final editor = editorWith(drawing());
      expect(linksWhileHovering(editor, const Point2(1.5, 0)), 3);
    });

    test('hovering the attachment point shows the text and R group', () {
      final editor = editorWith(drawing());
      expect(linksWhileHovering(editor, const Point2(1.5, -3)), 3);
    });

    test('other atoms of the fragment show nothing else', () {
      final editor = editorWith(drawing());
      expect(linksWhileHovering(editor, const Point2(3, -3)), 1);
    });

    test('a fragment dragged up to a text shows it', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule,
          texts: {
            0: document.texts[0]!.movedTo(const Point2(0, -9)),
          },
        ),
      );
      expect(editor.legend.optionsFor('R^1'), isEmpty);
      final bond = modelToPage(const Point2(2.25, -3));
      editor
        ..press(bond)
        ..move(bond + modelToPage(const Point2(0, -6)));
      expect(editor.drawing.whereType<TextHighlightOp>(), hasLength(1));
    });

    test('a text dragged up to an attachment point shows it', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule,
          texts: {
            0: document.texts[0]!.movedTo(const Point2(-3, -9)),
          },
        ),
      );
      expect(editor.legend.optionsFor('R^1'), isEmpty);
      final from = modelToPage(const Point2(-3, -9));
      final to = modelToPage(const Point2(0, -3));
      editor
        ..press(from)
        ..move(to);
      final point = modelToPage(const Point2(1.5, -3));
      expect(
        editor.drawing.whereType<AtomHighlightOp>().any(
          (op) => op.frame.position.distanceTo(point) < 1e-9,
        ),
        isTrue,
      );
    });
  });

  group('moving a definition', () {
    final text = modelToPage(const Point2(0, -3));

    Point2 at(Editor editor, int atomId) =>
        editor.document.molecule.atoms[atomId]!.position;

    void expectAt(Editor editor, int atomId, Point2 position) =>
        expect(at(editor, atomId).distanceTo(position), lessThan(1e-9));

    void expectOnPage(Editor editor, int atomId, Point2 page) => expect(
      modelToPage(at(editor, atomId)).distanceTo(page),
      lessThan(1e-9),
    );

    /// Where the definition's first attachment point sits on the page once
    /// it's laid out: half a bond length after the text, on its line, as
    /// Add Definition places it.
    Point2 slotOf(Editor editor) {
      final item = editor.document.texts[0]!;
      final (_, right) = textBounds(renderText(0, item), estimateSpanWidth);
      return Point2(
        right.x + AcsStyle.bondLength / 2,
        modelToPage(item.position).y,
      );
    }

    test('its fragment moves with its text, laid out after it', () {
      final editor = editorWith(drawing());
      final to = text + modelToPage(const Point2(0, -6));
      editor
        ..press(text)
        ..move(to)
        ..release(to);
      expectOnPage(editor, 10, slotOf(editor));
      expectAt(editor, 12, at(editor, 10) + const Point2(2.8, -0.75));
      expect(at(editor, 1), const Point2(1.5, 0));
      expect(editor.legend.optionsFor('R^1').single, isA<FragmentOption>());
    });

    test('dropped into the layout, a stray fragment settles into place', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: Molecule(
            atoms: {
              for (final MapEntry(key: id, value: atom)
                  in document.molecule.atoms.entries)
                id: id < 10
                    ? atom
                    : Atom(
                        atom.element,
                        alias: atom.alias,
                        position: atom.position + const Point2(3, 0),
                      ),
            },
            bonds: document.molecule.bonds,
          ),
          texts: document.texts,
        ),
      );
      expect(editor.legend.optionsFor('R^1').single, isA<FragmentOption>());
      final to = text + modelToPage(const Point2(0, -6));
      editor
        ..press(text)
        ..move(to)
        ..release(to);
      expectOnPage(editor, 10, slotOf(editor));
      expectAt(editor, 12, at(editor, 10) + const Point2(2.8, -0.75));
    });

    test('held first, its text moves alone', () {
      final editor = editorWith(drawing());
      final to = text + modelToPage(const Point2(0, -6));
      editor
        ..press(text)
        ..liftPress()
        ..move(to)
        ..release(to);
      expect(at(editor, 10), const Point2(1.5, -3));
      expect(editor.legend.optionsFor('R^1'), isEmpty);
    });

    /// The text's right edge and line on the page.
    (double, double) endAndLineOf(Editor editor, int textId) {
      final item = editor.document.texts[textId]!;
      return (
        textBounds(renderText(textId, item), estimateSpanWidth).$2.x,
        modelToPage(item.position).y,
      );
    }

    test('held and dragged near an attachment point, its text snaps before '
        'it, as Add Definition places it', () {
      final editor = editorWith(drawing());
      final near = text + modelToPage(const Point2(0.4, -0.5));
      editor
        ..press(text)
        ..liftPress()
        ..move(text + modelToPage(const Point2(0, -6)))
        ..move(near)
        ..release(near);
      final (end, line) = endAndLineOf(editor, 0);
      final point = modelToPage(at(editor, 10));
      expect(end, closeTo(point.x - AcsStyle.bondLength / 2, 1e-6));
      expect(line, closeTo(point.y, 1e-6));
      expect(editor.legend.optionsFor('R^1').single, isA<FragmentOption>());
    });

    test('with Shift, its held text stays where it\'s dropped', () {
      final editor = editorWith(drawing());
      final near = text + modelToPage(const Point2(0.4, -0.5));
      editor
        ..press(text)
        ..liftPress()
        ..move(text + modelToPage(const Point2(0, -6)));
      editor.snaps = false;
      editor
        ..move(near)
        ..release(near);
      expect(
        editor.document.texts[0]!.position.distanceTo(
          const Point2(0.4, -3.5),
        ),
        lessThan(1e-9),
      );
    });

    test('any definition\'s text snaps before any attachment point', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule,
          texts: {
            0: document.texts[0]!.movedTo(const Point2(0, -12)),
            1: TextItem(
              [const TextRun('X = Cl')],
              position: const Point2(-0.5, -3.4),
            ),
          },
        ),
      );
      final from = modelToPage(const Point2(-0.5, -3.4));
      final to = from + modelToPage(const Point2(0.5, 0.5));
      editor
        ..press(from)
        ..liftPress()
        ..move(to)
        ..release(to);
      final (end, line) = endAndLineOf(editor, 1);
      final point = modelToPage(at(editor, 10));
      expect(end, closeTo(point.x - AcsStyle.bondLength / 2, 1e-6));
      expect(line, closeTo(point.y, 1e-6));
      expect(
        editor.legend.optionsFor('X').whereType<FragmentOption>(),
        hasLength(1),
      );
    });

    test('with Shift, its fragment still moves with it, placed freely', () {
      final editor = editorWith(drawing())
        ..extendsSelection = true
        ..snaps = false;
      final to = text + modelToPage(const Point2(0.4, -6.2));
      editor
        ..press(text)
        ..move(to)
        ..release(to);
      expectAt(editor, 10, const Point2(1.9, -9.2));
      expect(editor.legend.optionsFor('R^1').single, isA<FragmentOption>());
    });

    test('its fragment neither snaps nor merges onto atoms it passes', () {
      final editor = editorWith(drawing());
      final near = text + modelToPage(const Point2(0, 2.9));
      editor
        ..press(text)
        ..move(near);
      editor.release(near);
      expectOnPage(editor, 10, slotOf(editor));
      expect(editor.document.molecule.atoms, hasLength(5));
    });

    test('Align moves it with its fragments as one item', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule,
          texts: {
            0: document.texts[0]!,
            1: TextItem([
              const TextRun('R'),
              const TextRun('2', script: TextScript.superscript),
              const TextRun(' = H'),
            ], position: const Point2(-2, -6)),
          },
        ),
      );
      final from = modelToPage(const Point2(-6, -2));
      final to = modelToPage(const Point2(8, -7));
      editor
        ..press(from)
        ..move(to)
        ..release(to);
      final textBefore = editor.document.texts[0]!.position;
      final pointBefore = at(editor, 10);

      expect(editor.alignSelection(ItemAlignment.left), isTrue);
      final shift = editor.document.texts[0]!.position - textBefore;
      expect(shift.x, lessThan(0));
      expectAt(editor, 10, pointBefore + shift);
      expect(at(editor, 1), const Point2(1.5, 0));
      expect(editor.legend.optionsFor('R^1').single, isA<FragmentOption>());
    });
  });

  group('snapping the legend into place', () {
    (Point2, Point2) boundsOf(Editor editor, int textId) => textBounds(
      renderText(textId, editor.document.texts[textId]!),
      estimateSpanWidth,
    );

    double lineOf(Editor editor, int textId) =>
        modelToPage(editor.document.texts[textId]!.position).y;

    void expectOnPage(Editor editor, int atomId, Point2 page) => expect(
      modelToPage(
        editor.document.molecule.atoms[atomId]!.position,
      ).distanceTo(page),
      lessThan(1e-9),
    );

    void drag(Editor editor, Point2 from, Point2 by) {
      final to = from + by;
      editor
        ..press(from)
        ..move(to)
        ..release(to);
    }

    test('a fragment near its text goes half a bond length after it', () {
      final editor = editorWith(drawing());
      drag(editor, modelToPage(const Point2(2.25, -3)), const Point2(3, 4));
      expectOnPage(
        editor,
        10,
        Point2(
          boundsOf(editor, 0).$2.x + AcsStyle.bondLength / 2,
          lineOf(editor, 0),
        ),
      );
    });

    test('a fragment near another goes a bond length after it', () {
      final document = drawing();
      final (withPoint, point) = document.molecule.addAtom(
        Atom(
          carbon,
          alias: attachmentPointAlias,
          position: const Point2(6.5, -3.4),
        ),
      );
      final (withCarbon, end) = withPoint.addAtom(
        Atom(carbon, position: const Point2(8, -3.4)),
      );
      final editor = editorWith(
        Document(
          molecule: withCarbon.addBond(Bond(point, end)).$1,
          texts: document.texts,
        ),
      );
      drag(editor, modelToPage(const Point2(7.25, -3.4)), const Point2(0, -4));
      const half = bareAtomHalfSize;
      final previousRight = modelToPage(const Point2(4.3, -3.75)).x + half;
      expectOnPage(
        editor,
        point,
        Point2(previousRight + AcsStyle.bondLength, lineOf(editor, 0)),
      );
      expect(editor.legend.optionsFor('R^1'), hasLength(2));
    });

    test('a fragment far along the line slides into place after the '
        'text', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: Molecule(
            atoms: {
              for (final MapEntry(key: id, value: atom)
                  in document.molecule.atoms.entries)
                id: id < 10
                    ? atom
                    : Atom(
                        atom.element,
                        alias: atom.alias,
                        position: atom.position + const Point2(4.5, -0.5),
                      ),
            },
            bonds: document.molecule.bonds,
          ),
          texts: document.texts,
        ),
      );
      drag(editor, modelToPage(const Point2(6.75, -3.5)), const Point2(4, 0));
      expectOnPage(
        editor,
        10,
        Point2(
          boundsOf(editor, 0).$2.x + AcsStyle.bondLength / 2,
          lineOf(editor, 0),
        ),
      );
    });

    test('a definition lines up below another', () {
      final first = drawing(written: 'Me', fragment: false).texts[0]!;
      final editor = editorWith(
        Document(
          molecule: drawing(fragment: false).molecule,
          texts: {
            0: first,
            1: TextItem([
              const TextRun('R'),
              const TextRun('2', script: TextScript.superscript),
              const TextRun(' = Me'),
            ], position: const Point2(0.3, -4.5)),
          },
        ),
      );
      drag(editor, modelToPage(const Point2(0.3, -4.5)), const Point2(-4, 0));
      final (above, aboveBottom) = boundsOf(editor, 0);
      final (below, _) = boundsOf(editor, 1);
      expect(below.x, closeTo(above.x, 1e-9));
      expect(below.y, closeTo(aboveBottom.y + AcsStyle.bondLength / 2, 1e-9));
    });

    test('without snapping, a fragment stays where it\'s dropped', () {
      final editor = editorWith(drawing())..snaps = false;
      drag(editor, modelToPage(const Point2(2.25, -3)), const Point2(3, 4));
      expectOnPage(
        editor,
        10,
        modelToPage(const Point2(1.5, -3)) + const Point2(3, 4),
      );
    });
  });

  group('warnings', () {
    test('a fragment for an R with two bonds needs two attachment points', () {
      final document = drawing(rGroups: 1);
      final editor = editorWith(
        Document(
          molecule: document.molecule
              .addAtom(Atom(carbon, position: const Point2(1.5, 1.5)))
              .$1
              .addBond(const Bond(1, 13))
              .$1,
          texts: document.texts,
        ),
      );
      final warning = editor.warnings.single;
      expect(warning.atomId, 10);
      expect(
        warning.message,
        'R¹ has 2 bonds, so what it stands for needs 2 attachment points, '
        'but this fragment has 1.',
      );
      expect(editor.definitionOptions(1, ''), isEmpty);
    });

    test('a placeholder its fragments don\'t fit, where another fits, '
        'gets one', () {
      final document = drawing(rGroups: 2);
      final (withAtom, id) = document.molecule.addAtom(
        Atom(carbon, position: const Point2(-2.6, 0)),
      );
      final editor = editorWith(
        Document(
          molecule: withAtom.addBond(Bond(2, id)).$1,
          texts: document.texts,
        ),
      );
      final warning = editor.warnings.single;
      expect(warning.atomId, 2);
      expect(
        warning.message,
        'This R¹ has 2 bonds, but the fragments it\'s defined as have 1 '
        'attachment point.',
      );
      expect(editor.definitionOptions(1, ''), hasLength(1));
      expect(editor.definitionOptions(2, ''), isEmpty);
    });

    test('a definition nothing uses gets one on its text', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule.replaceAtom(
            1,
            Atom(carbon, alias: 'R^2', position: const Point2(1.5, 0)),
          ),
          texts: document.texts,
        ),
      );
      final warning = editor.warnings.single;
      expect(warning.textId, 0);
      expect(warning.atomId, isNull);
      expect(
        warning.message,
        'Nothing in the drawing is R¹, so this definition isn\'t used.',
      );
      expect(editor.drawing.whereType<TextWarningOp>(), hasLength(1));
      editor.hover(modelToPage(const Point2(0, -3)));
      expect(editor.hoveredWarnings?.warnings.single.message, warning.message);
    });

    test('a placeholder in a group, as the R¹ of OR^1, uses its definition', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule.replaceAtom(
            1,
            Atom(carbon, alias: 'OR^1', position: const Point2(1.5, 0)),
          ),
          texts: document.texts,
        ),
      );
      expect(editor.warnings, isEmpty);
    });

    test('selected items leave out their warnings\' highlights', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule
              .replaceAtom(
                1,
                Atom(carbon, alias: 'R^2', position: const Point2(1.5, 0)),
              )
              .replaceAtom(0, Atom(carbon, alias: 'sdf')),
          texts: document.texts,
        ),
      );
      expect(editor.drawing.whereType<WarningOp>(), hasLength(2));
      // Already while a rectangle around them is dragged.
      editor
        ..press(modelToPage(const Point2(-2, 2)))
        ..move(modelToPage(const Point2(6, -5)));
      expect(editor.drawing.whereType<WarningOp>(), isEmpty);
      editor.release(modelToPage(const Point2(6, -5)));
      expect(editor.drawing.whereType<WarningOp>(), isEmpty);
      expect(editor.warnings, hasLength(2));
    });

    test('a selected bond leaving a label\'s far end is banded from there', () {
      final editor = editorWith(
        Document(
          molecule: Molecule(
            atoms: {
              0: Atom(carbon, position: const Point2(-1.3, -0.75)),
              1: Atom(carbon, alias: 'sdfghjk'),
              2: Atom(carbon, position: const Point2(4, -0.75)),
            },
            bonds: {0: const Bond(0, 1), 1: const Bond(1, 2)},
          ),
        ),
      )..selectAll();
      final bands = editor.drawing.whereType<SelectedBondOp>().toList();
      final atom = modelToPage(const Point2(0, 0));
      expect(bands.any((band) => band.from.x > atom.x + 10), isTrue);
    });

    test('an R group in another definition\'s fragment uses it', () {
      final document = drawing();
      final editor = editorWith(
        Document(
          molecule: document.molecule.replaceAtom(
            12,
            Atom(carbon, alias: 'R^2', position: const Point2(4.3, -3.75)),
          ),
          texts: {
            ...document.texts,
            1: TextItem(const [
              TextRun('R2 = H'),
            ], position: const Point2(0, -6)),
          },
        ),
      );
      expect(editor.warnings, isEmpty);
    });

    test('a matching fragment has none', () {
      expect(editorWith(drawing()).warnings, isEmpty);
    });
  });
}

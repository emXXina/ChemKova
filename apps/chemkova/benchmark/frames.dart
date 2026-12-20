// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

/// Measures what the editor costs per frame: the work between a pointer
/// event and the drawing list the screen paints, for the things done all
/// the time (moving the pointer, drawing a bond, dragging a structure, a
/// text or a selection, typing a label, an edit), on reaction schemes of
/// three sizes. A frame has 16.7 ms at 60 Hz, which the widgets and the
/// painting need their share of, so that's what to aim below; the
/// [budgets] are where it stands, with some room, so a change that makes
/// frames slower shows at once. Exits with 1 when a frame is over budget
/// or much slower than in the run before.
///
///   dart compile exe benchmark/frames.dart -o build/frames.exe
///   build/frames.exe                      the schemes below
///   build/frames.exe a.chemkova …         these drawings as well
///   build/frames.exe --history=file.csv   compares with the last run in
///                                         the file and adds this one
///
/// Compiled, it runs at the speed of a release build; run with dart run
/// it's several times slower and only good for comparing. tool/check.ps1
/// runs it after the tests and keeps the runs in benchmark/history.csv,
/// which git ignores, as the times are this PC's.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart' show RotationHandleOp;
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova_core/chemkova_core.dart';

/// The most a frame of each scene may take at its 95th percentile, in
/// milliseconds, on the PC ChemKova is developed on: one that only shows
/// what's there (redrawing, the pointer moving, a selection box), and one
/// that changes the drawing, which lays it out again.
const budgets = {
  '1 step': (still: 2.0, changing: 12.0),
  '4 steps': (still: 4.0, changing: 20.0),
  '12 steps': (still: 8.0, changing: 60.0),
};

/// For drawings passed on the command line, whose size isn't known.
const otherBudget = (still: 8.0, changing: 60.0);

/// The frames that only show what's there.
const still = {'redraw', 'move pointer', 'select with a box'};

/// How many times slower than in the run before a frame's median may be,
/// and by how many milliseconds at least, before it counts as slower: runs
/// differ by a fifth or so with whatever else the PC is doing.
const slowerBy = 1.5;
const slowerByAtLeast = 1.0;

const bondLength = 14.4;

final _carbon = ChemicalElement.parse('C');
final _oxygen = ChemicalElement.parse('O');
final _chlorine = ChemicalElement.parse('Cl');

/// A reaction scheme of [steps] esterifications side by side and below
/// each other, each with what a mechanism drawn in ChemKova has: phenol
/// with its lone pairs, a plus, acetyl chloride, a reaction arrow with
/// reagents and conditions on it, the ester, compound numbers, and three
/// curved arrows anchored to a lone pair, bonds and atoms.
Editor scheme(int steps) {
  var molecule = Molecule();
  final arrows = <Arrow>[];
  final later = <void Function(Editor)>[];

  int atom(ChemicalElement element, Point2 page, {int pairs = 0}) {
    final int id;
    (molecule, id) = molecule.addAtom(
      Atom(
        element,
        position: pageToModel(page),
        electronPairs: [for (var i = 0; i < pairs; i++) const ElectronPair()],
      ),
    );
    return id;
  }

  int bond(int a, int b, {BondOrder order = BondOrder.single}) {
    final int id;
    (molecule, id) = molecule.addBond(Bond(a, b, order: order));
    return id;
  }

  /// Benzene around [centre], its first atom at the top.
  List<int> ring(Point2 centre) {
    final ids = [
      for (var i = 0; i < 6; i++)
        atom(
          _carbon,
          centre +
              Point2(math.sin(i * math.pi / 3), -math.cos(i * math.pi / 3)) *
                  bondLength,
        ),
    ];
    for (var i = 0; i < 6; i++) {
      bond(
        ids[i],
        ids[(i + 1) % 6],
        order: i.isEven ? BondOrder.double : BondOrder.single,
      );
    }
    return ids;
  }

  final columns = math.sqrt(steps).ceil();
  for (var step = 0; step < steps; step++) {
    final o = Point2((step % columns) * 300.0, (step ~/ columns) * 140.0);
    final phenol = ring(o + const Point2(20, 0));
    final phenolO = atom(_oxygen, o + const Point2(20, -28.8), pairs: 2);
    bond(phenol[0], phenolO);

    final methyl = atom(_carbon, o + const Point2(85, 7.2));
    final carbonyl = atom(_carbon, o + const Point2(97.5, 0));
    final carbonylO = atom(_oxygen, o + const Point2(97.5, -14.4), pairs: 2);
    final chlorine = atom(_chlorine, o + const Point2(110, 7.2), pairs: 3);
    bond(methyl, carbonyl);
    final carbonylBond = bond(carbonyl, carbonylO, order: BondOrder.double);
    final leaving = bond(carbonyl, chlorine);

    final ester = ring(o + const Point2(220, 0));
    final esterO = atom(_oxygen, o + const Point2(220, -28.8), pairs: 2);
    final esterC = atom(_carbon, o + const Point2(232.5, -36));
    bond(ester[0], esterO);
    bond(esterO, esterC);
    bond(
      esterC,
      atom(_oxygen, o + const Point2(232.5, -50.4), pairs: 2),
      order: BondOrder.double,
    );
    bond(esterC, atom(_carbon, o + const Point2(245, -28.8)));

    Arrow curved(ArrowPart from, ArrowPart to) => Arrow(
      pageToModel(o + const Point2(40, -40)),
      pageToModel(o + const Point2(60, -40)),
      tailPart: from,
      headPart: to,
    );
    arrows
      ..add(curved(ArrowPart.electron(phenolO, 0), ArrowPart.atom(carbonyl)))
      ..add(curved(ArrowPart.bond(carbonylBond), ArrowPart.atom(carbonylO)))
      ..add(curved(ArrowPart.bond(leaving), ArrowPart.atom(chlorine)));

    later.add((editor) {
      editor
        ..placePlus(o + const Point2(60, 0))
        ..addArrow(ArrowKind.reaction, at: o + const Point2(160, 0))
        ..setText(null, o + const Point2(160, -8), const [TextRun('pyridine')])
        ..setText(null, o + const Point2(160, 9), const [TextRun('0 °C')]);
      for (final (i, x) in const [20.0, 97.5, 220.0].indexed) {
        editor.setText(null, o + Point2(x, 26), [
          TextRun('${3 * step + i + 1}', bold: true),
        ]);
      }
    });
  }

  var document = Document(molecule: molecule);
  for (final arrow in arrows) {
    (document, _) = document.addArrow(arrow);
  }
  final editor = Editor()..load(document);
  for (final add in later) {
    add(editor);
  }
  return Editor()..load(editor.document);
}

/// What the screen asks the editor for each time it's rebuilt
/// (EditorScreen.build and DrawingCanvas.build).
void frame(Editor editor) {
  editor
    ..warnings
    ..drawing
    ..hoveredWarnings
    ..selectionBounds;
}

final class Timings {
  final _micros = <int>[];
  final _watch = Stopwatch();

  void time(void Function() run) {
    _watch
      ..reset()
      ..start();
    run();
    _watch.stop();
    _micros.add(_watch.elapsedMicroseconds);
  }

  double _at(double share) {
    final sorted = [..._micros]..sort();
    return sorted[((sorted.length - 1) * share).round()] / 1000;
  }

  int get count => _micros.length;
  double get median => _at(0.5);
  double get p95 => _at(0.95);
  double get worst => _at(1);
}

Point2 _pageOf(Editor editor, int atomId) =>
    modelToPage(editor.molecule.atoms[atomId]!.position);

Point2 _firstBondMiddle(Editor editor) {
  final bond = editor.molecule.bonds.values.first;
  return (_pageOf(editor, bond.begin) + _pageOf(editor, bond.end)) * 0.5;
}

/// Goes up with every run of a scenario, so no drag passes through the
/// places an earlier one did and finds its layouts kept from then, which
/// a user's drag never does.
var run = 0;

/// A drag from [from], a frame for each of its moves, about a point apart
/// as a pointer moving at an easy pace reports them. Cancelled at the end,
/// so the drawing stays as it was.
void _drag(Editor editor, Timings timings, Point2 from, {int moves = 60}) {
  editor.press(from);
  for (var i = 1; i <= moves; i++) {
    final point =
        from +
        Point2(8 + i * 0.9 + 0.37 * run, 5 + 6 * math.sin(i / 6) + 0.23 * run);
    timings.time(() {
      editor.move(point);
      frame(editor);
    });
  }
  editor.cancel();
}

/// The kinds of frame measured, by name.
final scenarios = <String, void Function(Editor, Timings)>{
  'redraw': (editor, timings) {
    for (var i = 0; i < 30; i++) {
      timings.time(() => frame(editor));
    }
  },
  'move pointer': (editor, timings) {
    final (:topLeft, :bottomRight) = editor.drawingBounds!;
    final across = bottomRight - topLeft;
    const steps = 400;
    for (var i = 0; i <= steps; i++) {
      // Down the drawing in a zigzag, so it passes over all of it.
      final t = i / steps;
      final x = (t * 6) % 2;
      final point = Point2(
        topLeft.x + across.x * (x > 1 ? 2 - x : x),
        topLeft.y + across.y * t,
      );
      timings.time(() {
        if (editor.hover(point)) frame(editor);
      });
    }
    editor.hover(null);
  },
  'draw a bond': (editor, timings) =>
      _drag(editor, timings, _pageOf(editor, editor.molecule.atoms.keys.first)),
  'drag a structure': (editor, timings) =>
      _drag(editor, timings, _firstBondMiddle(editor)),
  'drag a text': (editor, timings) => _drag(
    editor,
    timings,
    modelToPage(editor.document.texts.values.first.position),
  ),
  'drag everything': (editor, timings) {
    editor.selectAll();
    _drag(editor, timings, _firstBondMiddle(editor));
    editor.clearSelection();
  },
  'turn everything': (editor, timings) {
    // With labels that make room along their bonds, links and end groups,
    // which turning works out again in every frame.
    final molecule = editor.molecule;
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries) {
      final symbol = atom.element.symbol;
      if (symbol == 'O' && molecule.bondIdsOf(id).length == 2) {
        editor.setAtomLabel(id, 'CO2');
      } else if (symbol == 'Cl') {
        editor.setAtomLabel(id, 'OMe');
      }
    }
    editor.selectAll();
    final handle = editor.drawing.whereType<RotationHandleOp>().single.centre;
    final (:topLeft, :bottomRight) = editor.selectionBounds!;
    final centre = (topLeft + bottomRight) * 0.5;
    final radius = handle.distanceTo(centre);
    final start = (handle - centre).angle;
    editor.press(handle);
    for (var i = 1; i <= 60; i++) {
      final point = centre + unitAt(start + i * 0.05 + 0.01 * run) * radius;
      timings.time(() {
        editor.move(point);
        frame(editor);
      });
    }
    editor.cancel();
    editor.clearSelection();
  },
  'select with a box': (editor, timings) {
    final (:topLeft, bottomRight: _) = editor.drawingBounds!;
    _drag(editor, timings, topLeft - const Point2(20, 20));
    editor.clearSelection();
  },
  'type a label': (editor, timings) {
    final atomId = editor.molecule.atoms.keys.first;
    for (final text in ['O', 'OM', 'OMe', 'OM', 'O', 'N', 'NH', 'NH2']) {
      timings.time(() {
        editor
          ..editingLabelOf(atomId, text)
          ..warnings;
      });
    }
  },
  'edit and undo': (editor, timings) {
    final atomId = editor.molecule.atoms.keys.first;
    for (var i = 0; i < 6; i++) {
      timings.time(() {
        editor.setAtomLabel(atomId, 'N');
        frame(editor);
      });
      timings.time(() {
        editor.undo();
        frame(editor);
      });
    }
  },
};

void main(List<String> arguments) {
  const historyFlag = '--history=';
  final historyPath = arguments
      .where((argument) => argument.startsWith(historyFlag))
      .map((argument) => argument.substring(historyFlag.length))
      .firstOrNull;
  final paths = arguments.where((argument) => !argument.startsWith('--'));
  final scenes = <(String, ({double still, double changing}), Editor Function())>[
    for (final (name, steps) in const [
      ('1 step', 1),
      ('4 steps', 4),
      ('12 steps', 12),
    ])
      (name, budgets[name]!, () => scheme(steps)),
    for (final path in paths)
      (
        path.split(RegExp(r'[/\\]')).last,
        otherBudget,
        () => Editor()..load(readChemKovaFile(File(path).readAsStringSync())),
      ),
  ];
  final history = historyPath == null ? null : File(historyPath);
  final before = _lastRun(history);
  final over = <String>[];
  final slower = <String>[];
  final rows = <String>[];
  final now = DateTime.now().toIso8601String().substring(0, 19);
  String ms(double value) => value.toStringAsFixed(2).padLeft(9);
  for (final (name, budget, build) in scenes) {
    final document = build().document;
    stdout
      ..writeln(
        '\n$name: ${document.molecule.atoms.length} atoms, '
        '${document.arrows.length} arrows, ${document.texts.length} texts '
        '(budgets ${budget.still.toStringAsFixed(0)} and '
        '${budget.changing.toStringAsFixed(0)} ms)',
      )
      ..writeln(
        '  ${'frame'.padRight(20)}${'median'.padLeft(9)}'
        '${'95 %'.padLeft(9)}${'worst'.padLeft(9)}${'before'.padLeft(9)}',
      );
    for (final MapEntry(key: scenario, value: measure) in scenarios.entries) {
      // Once unmeasured, so the first frames don't pay for cold code.
      run++;
      measure(build(), Timings());
      final timings = Timings();
      run++;
      measure(build(), timings);
      final allowed = still.contains(scenario) ? budget.still : budget.changing;
      final was = before['$name,$scenario'];
      final isOver = timings.p95 > allowed;
      final isSlower =
          was != null &&
          timings.median > was * slowerBy &&
          timings.median > was + slowerByAtLeast;
      if (isOver) over.add('$name, $scenario');
      if (isSlower) slower.add('$name, $scenario');
      stdout.writeln(
        '  ${scenario.padRight(20)}${ms(timings.median)}${ms(timings.p95)}'
        '${ms(timings.worst)}${was == null ? ''.padLeft(9) : ms(was)}'
        '${isOver ? '  OVER BUDGET' : ''}${isSlower ? '  SLOWER' : ''}',
      );
      rows.add(
        '$now,$name,$scenario,${timings.median},${timings.p95},'
        '${timings.worst}',
      );
    }
  }
  if (history != null) {
    history.parent.createSync(recursive: true);
    if (!history.existsSync()) {
      history.writeAsStringSync('run,scene,frame,median,p95,worst\n');
    }
    history.writeAsStringSync('${rows.join('\n')}\n', mode: FileMode.append);
  }
  if (over.isEmpty && slower.isEmpty) {
    stdout.writeln('\nEvery frame is within its budget.');
    return;
  }
  if (over.isNotEmpty) stdout.writeln('\nOver budget: ${over.join('; ')}');
  if (slower.isNotEmpty) {
    stdout.writeln('\nSlower than in the run before: ${slower.join('; ')}');
  }
  exitCode = 1;
}

/// The medians of the last run in [history], by scene and frame, or none.
Map<String, double> _lastRun(File? history) {
  if (history == null || !history.existsSync()) return const {};
  final lines = [
    for (final line in history.readAsLinesSync().skip(1))
      if (line.split(',') case final cells when cells.length >= 4) cells,
  ];
  if (lines.isEmpty) return const {};
  final last = lines.last.first;
  return {
    for (final cells in lines)
      if (cells.first == last)
        '${cells[1]},${cells[2]}': ?double.tryParse(cells[3]),
  };
}

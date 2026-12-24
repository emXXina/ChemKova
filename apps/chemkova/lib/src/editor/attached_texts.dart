// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'anchored_arrows.dart';
import 'arrow_layout.dart';
import 'atom_label.dart';
import 'brackets.dart';
import 'charge_layout.dart';
import 'coefficients.dart';
import 'compound_numbers.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'electron_layout.dart';
import 'geometry.dart';
import 'joined_arrows.dart';
import 'joined_items.dart';
import 'label_metrics.dart';
import 'layout_cache.dart';
import 'legend.dart';
import 'reaction_plus.dart';
import 'reagents.dart';
import 'renderer.dart';
import 'warnings.dart';

abstract final class CaptionLayout {
  /// From the bottom of a structure's box, with its labels, to the top of
  /// its first caption.
  static const gap = 0.75 * AcsStyle.bondLength;

  /// Between captions stacked under one structure.
  static const spacing = 0.4 * AcsStyle.fontSize;

  /// How far below a structure's last caption a text still attaches.
  static const reach = 2 * AcsStyle.bondLength;

  /// How far a structure narrower than this reaches to either side of its
  /// middle for texts to attach, so a small one such as H₂O can still get
  /// a caption.
  static const minHalfWidth = AcsStyle.bondLength;

  /// How far above or below another structure's caption a caption still
  /// comes level with it when dropped, as from one line to the middle
  /// between two.
  static const levelReach = TextLayout.lineHeight / 2;
}

abstract final class ArrowTextLayout {
  /// From the reach of an arrow's lines and heads to its texts.
  static const gap = 0.25 * AcsStyle.bondLength;

  /// Between texts stacked on one side of an arrow, as between the lines of
  /// one text, so conditions typed as separate texts read as one block.
  static const spacing = TextLayout.lineHeight - AcsStyle.fontSize;

  /// How far an arrow reaches past its widest text at either end.
  static const overhang = 0.5 * AcsStyle.bondLength;

  /// How far beyond its outermost text on a side a text still attaches.
  static const reach = 1.5 * AcsStyle.bondLength;
}

abstract final class TextNumberLayout {
  /// How far below a text a whole number or Roman numeral still becomes
  /// its compound number.
  static const reach = 0.75 * AcsStyle.bondLength;

  /// How far a text narrower than this reaches to either side of its
  /// middle for its number to attach.
  static const minHalfWidth = AcsStyle.fontSize;
}

typedef Box = ({Point2 topLeft, Point2 bottomRight});

/// The atoms connected to [atomId] by bonds, partial ones included, as a
/// transition state or hydrogen-bonded pair is drawn as one structure.
Set<int> structureOf(Molecule molecule, int atomId) {
  final found = {atomId};
  final pending = [atomId];
  while (pending.isNotEmpty) {
    final current = pending.removeLast();
    for (final bondId in molecule.bondIdsOf(current)) {
      final neighbour = molecule.bonds[bondId]!.otherAtom(current);
      if (found.add(neighbour)) pending.add(neighbour);
    }
  }
  return found;
}

/// The box around [atoms] on the page, with their labels and, unless
/// [withCharges] is false, their charges, as [metrics] measures them,
/// without the highlight's padding. Without charges, and with
/// [withSubscripts] false, its middle is where arrows and pluses line up,
/// so Na and Na⁺ stand level, and a row runs through the middle of CH₄'s
/// letters rather than lower, towards its 4.
Box structureBox(
  Molecule molecule,
  Iterable<int> atoms,
  LabelMetrics metrics, {
  bool withCharges = true,
  bool withSubscripts = true,
}) {
  var left = double.infinity;
  var top = double.infinity;
  var right = double.negativeInfinity;
  var bottom = double.negativeInfinity;
  for (final id in atoms) {
    final (:topLeft, :bottomRight) = atomBox(
      molecule,
      id,
      metrics,
      withCharges: withCharges,
      withSubscripts: withSubscripts,
    );
    left = math.min(left, topLeft.x);
    top = math.min(top, topLeft.y);
    right = math.max(right, bottomRight.x);
    bottom = math.max(bottom, bottomRight.y);
  }
  return (topLeft: Point2(left, top), bottomRight: Point2(right, bottom));
}

/// The box of atom [id] on the page: its label's with the hydrogens
/// stacked above or below it, as the highlight frames them, or without
/// one [bareAtomHalfSize] around its spot. It takes in its charge and
/// electron pairs unless [withCharges] is false, and its subscripts' drop
/// below the letters unless [withSubscripts] is false, as [metrics]
/// measures and draws them.
Box atomBox(
  Molecule molecule,
  int id,
  LabelMetrics metrics, {
  bool withCharges = true,
  bool withSubscripts = true,
}) => _atomBoxes.of(
  molecule,
  id,
  (id, metrics, withCharges, withSubscripts),
  () => _atomBoxOf(molecule, id, metrics, withCharges, withSubscripts),
);

final _atomBoxes = StructureCache<(int, LabelMetrics, bool, bool), Box>(
  same: (kept, fresh) =>
      samePlace(kept.topLeft, fresh.topLeft) &&
      samePlace(kept.bottomRight, fresh.bottomRight),
);

Box _atomBoxOf(
  Molecule molecule,
  int id,
  LabelMetrics metrics,
  bool withCharges,
  bool withSubscripts,
) {
  const half = Point2(bareAtomHalfSize, bareAtomHalfSize);
  final position = modelToPage(molecule.atoms[id]!.position);
  final label = atomLabel(molecule, id);
  var (topLeft, bottomRight) = label == null
      ? (position - half, position + half)
      : _lineBounds(label, metrics, withSubscripts: withSubscripts);
  if (label != null) {
    if (stackedHydrogens(molecule, id) case final hydrogens?) {
      final (top, bottom) = _lineBounds(
        hydrogens,
        metrics,
        withSubscripts: withSubscripts,
      );
      topLeft = Point2(
        math.min(topLeft.x, top.x),
        math.min(topLeft.y, top.y),
      );
      bottomRight = Point2(
        math.max(bottomRight.x, bottom.x),
        math.max(bottomRight.y, bottom.y),
      );
    }
  }
  if (withCharges) {
    final charge = chargeOf(
      molecule,
      id,
      label,
      circled: metrics.circledCharges,
      electronPairLines: metrics.electronPairLines,
    );
    final pairs = electronMarksOf(
      molecule,
      id,
      label,
      charge: charge,
      lines: metrics.electronPairLines,
    );
    for (final (markTopLeft, markBottomRight) in [
      if (charge != null)
        switch (chargeShape(charge, metrics.widthOf)) {
          final shape => (shape.topLeft, shape.bottomRight),
        },
      if (pairs != null)
        for (final shape in electronMarkShapes(pairs, metrics.widthOf))
          (shape.topLeft, shape.bottomRight),
    ]) {
      topLeft = Point2(
        math.min(topLeft.x, markTopLeft.x),
        math.min(topLeft.y, markTopLeft.y),
      );
      bottomRight = Point2(
        math.max(bottomRight.x, markBottomRight.x),
        math.max(bottomRight.y, markBottomRight.y),
      );
    }
  }
  return (topLeft: topLeft, bottomRight: bottomRight);
}

/// One line's box ([labelBounds]), its subscripts' drop below the letters
/// cut off with [withSubscripts] false, so middles run through the
/// letters.
(Point2, Point2) _lineBounds(
  LabelOp label,
  LabelMetrics metrics, {
  required bool withSubscripts,
}) {
  final (topLeft, bottomRight) = labelBounds(label, metrics.widthOf);
  if (withSubscripts) return (topLeft, bottomRight);
  const half = LabelLayout.capHeight * AcsStyle.fontSize / 2;
  return (topLeft, Point2(bottomRight.x, label.anchor.y + half));
}

/// The structures with captions, each with its atoms, its box with the
/// brackets around it ([structureBounds]), so captions stand below
/// brackets, the middle of its box without charges, which captions are
/// centred on, and its captions' ids.
List<({Set<int> atoms, Box box, double middle, List<int> captions})>
_captioned(
  Document document,
  LabelMetrics metrics,
) {
  final molecule = document.molecule;
  final byAtom = <int, int>{};
  final found =
      <({Set<int> atoms, Box box, double middle, List<int> captions})>[];
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final atomId = text.captionOf;
    if (atomId == null || !molecule.atoms.containsKey(atomId)) continue;
    var index = byAtom[atomId];
    if (index == null) {
      final atoms = structureOf(molecule, atomId);
      index = found.length;
      final (:topLeft, :bottomRight) = structureBox(
        molecule,
        atoms,
        metrics,
        withCharges: false,
      );
      found.add((
        atoms: atoms,
        box: structureBounds(document, atoms, metrics),
        middle: (topLeft.x + bottomRight.x) / 2,
        captions: [],
      ));
      for (final atom in atoms) {
        byAtom[atom] = index;
      }
    }
    found[index].captions.add(id);
  }
  return found;
}

/// Whether [a] and [b] stand side by side, as in a row of a scheme: their
/// heights overlap by at least half the smaller one's.
bool inOneRow(Box a, Box b) {
  final overlap =
      math.min(a.bottomRight.y, b.bottomRight.y) -
      math.max(a.topLeft.y, b.topLeft.y);
  final smaller = math.min(
    a.bottomRight.y - a.topLeft.y,
    b.bottomRight.y - b.topLeft.y,
  );
  return overlap >= smaller / 2;
}

/// [document] with arrows between the structures they join, its captions,
/// texts and reagents on arrows with their signs, texts at brackets and
/// texts' numbers in their places, and arrows long enough for their texts
/// and reagents. The document itself when everything is in place already.
///
/// The free ends of reaction arrows' branches come to what they join
/// ([laidOutBranchEnds]) last, once the arrows are in place.
///
/// Kept for each document, as the screen asks for the drawing's layout
/// with every frame, though it only changes when the drawing does.
Document laidOutAttachedTexts(Document document, LabelMetrics metrics) =>
    _layouts.of(
      document,
      metrics,
      () => laidOutBranchEnds(_laidOutOnce(document, metrics), metrics),
    );

final _layouts = LayoutCache<Document, LabelMetrics, Document>();

Document _laidOutOnce(Document document, LabelMetrics metrics) {
  // Captions first, as arrows clear those their line crosses, and texts
  // and reagents go along with arrows the layout moves, so they keep their
  // side, taking their captions with them. Pluses stand between structures
  // and free texts, which the rest leave where they are. Brackets go
  // around all of it, so their texts come after, and texts' numbers stand
  // under their texts wherever the rest put them. They're put there before
  // texts on arrows too, which measure a text with its number as one
  // block, as a number still where it was, such as on its text after Add
  // Number or left behind by a dragged text, would stretch the block and
  // push the text away from the arrow. Coefficients stand before their
  // structures before anything measures them, and again at the end, as
  // laying out texts and reagents can move structures.
  var captioned = _laidOutCaptions(
    laidOutCoefficients(document, metrics),
    metrics,
  );
  // An arrow joining a plus starts from where the plus stands.
  if (_joinsPlus(captioned)) captioned = laidOutPluses(captioned, metrics);
  final joined = withArrowTextsCarried(
    captioned,
    laidOutAnchoredArrows(laidOutJoinedArrows(captioned, metrics), metrics),
  );
  // Arrows anchored to parts of structures follow them again at the end,
  // as laying out texts and reagents can move structures, such as one
  // written on an arrow, and they'd lag one layout behind.
  return laidOutAnchoredArrows(
    laidOutCoefficients(
      _laidOutTextNumbers(
        laidOutBracketTexts(
          laidOutPluses(
            _laidOutArrowTexts(_laidOutTextNumbers(joined, metrics), metrics),
            metrics,
          ),
          metrics,
        ),
        metrics,
      ),
      metrics,
    ),
    metrics,
  );
}

/// Whether an arrow in [document] joins a reaction plus.
bool _joinsPlus(Document document) => document.arrows.values.any(
  (arrow) => [...arrow.fromItems, ...arrow.toItems].any(
    (ref) => switch (document.texts[ref.textId]) {
      final text? => isReactionPlus(text),
      null => false,
    },
  ),
);

/// [document] with every caption centred under its structure, stacked in
/// the order they're in from top to bottom. Captions of structures side
/// by side share lines ([_sharedLines]), the first below the lowest of
/// them, so compound numbers line up under structures of different
/// heights, and a structure without equivalents leaves a gap. A link by
/// hand ([TextItem.levelWith]) the lines can't keep, such as one that
/// would cross another or one between structures no longer in one row, is
/// dropped, so a link is either kept or gone, never waiting unseen. A
/// reagent's stand [ArrowTextLayout.spacing] below it, as a text's number
/// does, so NH₃ drawn on an arrow and NH₃ typed on one look alike.
Document _laidOutCaptions(Document document, LabelMetrics metrics) {
  final structures = _captioned(document, metrics);
  if (structures.isEmpty) return document;

  // A reagent on an arrow keeps its captions right under itself, as it
  // stands beside the arrow rather than in the row of what's level with it,
  // and as close as a text on the arrow keeps its number.
  final reagents = reagentAtoms(document);
  bool onArrow(int i) => structures[i].atoms.any(reagents.contains);
  final row = List.generate(structures.length, (i) => i);
  int rowOf(int i) => row[i] == i ? i : row[i] = rowOf(row[i]);
  for (var i = 0; i < structures.length; i++) {
    if (onArrow(i)) continue;
    for (var j = i + 1; j < structures.length; j++) {
      if (!onArrow(j) && inOneRow(structures[i].box, structures[j].box)) {
        row[rowOf(j)] = rowOf(i);
      }
    }
  }
  final rowBottom = <int, double>{};
  for (final (i, structure) in structures.indexed) {
    rowBottom.update(
      rowOf(i),
      (bottom) => math.max(bottom, structure.box.bottomRight.y),
      ifAbsent: () => structure.box.bottomRight.y,
    );
  }

  var result = document;
  for (final structure in structures) {
    MolecularFormula? formula;
    for (final id in structure.captions) {
      final text = document.texts[id]!;
      if (!text.showsFormula) continue;
      formula ??= molecularFormula(document.molecule, structure.atoms);
      final runs = formulaCaptionRuns(formula);
      if (!sameRuns(text.runs, runs)) {
        result = result.replaceText(id, text.withRuns(runs));
      }
    }
  }
  final withFormulas = result;
  final rows = <int, List<int>>{};
  for (var i = 0; i < structures.length; i++) {
    rows.putIfAbsent(onArrow(i) ? -1 - i : rowOf(i), () => []).add(i);
  }
  for (final members in rows.values) {
    final stacks = [
      for (final i in members)
        [...structures[i].captions]..sort((a, b) {
          final byHeight = document.texts[a]!.position.y.compareTo(
            document.texts[b]!.position.y,
          );
          return byHeight != 0 ? -byHeight : a.compareTo(b);
        }),
    ];
    final stackOf = {
      for (final (s, stack) in stacks.indexed)
        for (final id in stack) id: s,
    };
    final first = members.first;
    final start =
        rowBottom[rowOf(first)]! +
        (onArrow(first) ? ArrowTextLayout.spacing : CaptionLayout.gap);
    final tops = List.filled(stacks.length, start);
    final (:lines, :linked) = _sharedLines(stacks, withFormulas.texts);
    for (final id in stackOf.keys) {
      if (withFormulas.texts[id]!.levelWith != null && !linked.contains(id)) {
        result = result.replaceText(
          id,
          result.texts[id]!.levelingWith(null),
        );
      }
    }
    for (final line in lines) {
      final top = line.map((id) => tops[stackOf[id]!]).reduce(math.max);
      for (final id in line) {
        final s = stackOf[id]!;
        final text = result.texts[id]!;
        final anchor = Point2(
          structures[members[s]].middle,
          top + AcsStyle.fontSize / 2,
        );
        final placed = text.movedTo(pageToModel(anchor));
        final (_, bottomRight) = metrics.textBox(id, placed);
        tops[s] = bottomRight.y + CaptionLayout.spacing;
        if (modelToPage(text.position).distanceTo(anchor) > 1e-6) {
          result = result.replaceText(id, placed);
        }
      }
    }
  }
  return result;
}

final _amount = RegExp(r'\d+(?:[.,]\d+)?');
final _numberWithLetter = RegExp(r'^\d+[a-z]?$');
final _spaces = RegExp(r'\s+');

/// What a caption is, for lining it up with captions of the same kind
/// under other structures: a formula, a compound number such as 3, 3a or
/// IV, or else its text with every number in it as #, decimals included,
/// so (1.0 equiv.), (1.1 equiv.) and (2 equiv.) are the same kind.
String _captionKind(TextItem text) {
  if (text.showsFormula) return '\u0000formula';
  final written = text.text.trim();
  if (_numberWithLetter.hasMatch(written) || romanValue(written) != null) {
    return '\u0000number';
  }
  return written.replaceAll(_amount, '#').replaceAll(_spaces, ' ');
}

/// The lines the captions of one row stand on, from top to bottom, each
/// with the captions sharing it, given each structure's captions in
/// [stacks] from top to bottom.
///
/// A caption level with another structure's by hand ([TextItem.levelWith])
/// shares its line. The others share lines by kind ([_captionKind]), the
/// first number with the first number and so on, so a structure without
/// equivalents leaves a gap on their line. What's left shares lines by
/// where it stands among those: the captions right after the same line,
/// such as names under the formulas, share the next one. Each structure's
/// order stays, so a line that would cross another or take two captions
/// of one structure isn't shared. Also the captions whose link by hand
/// holds and matters, as the layout drops the others ([_laidOutCaptions]):
/// a link the lines come out the same without, such as one made while the
/// captions that line it up by kind weren't there yet, is dropped, so a
/// link is only kept while it does something.
({List<List<int>> lines, Set<int> linked}) _sharedLines(
  List<List<int>> stacks,
  Map<int, TextItem> texts,
) {
  Map<int, int> lineOf(List<List<int>> lines) => {
    for (final line in lines)
      for (final id in line) id: line.reduce(math.min),
  };
  bool same(Map<int, int> a, Map<int, int> b) =>
      a.entries.every((entry) => b[entry.key] == entry.value);

  final ignored = <int>{};
  var shared = _linesSharing(stacks, texts, ignored);
  for (final id in [...shared.linked]) {
    final without = _linesSharing(stacks, texts, {...ignored, id});
    if (same(lineOf(without.lines), lineOf(shared.lines))) {
      ignored.add(id);
      shared = without;
    }
  }
  return shared;
}

/// [_sharedLines], leaving out the links of the captions [ignored].
({List<List<int>> lines, Set<int> linked}) _linesSharing(
  List<List<int>> stacks,
  Map<int, TextItem> texts,
  Set<int> ignored,
) {
  final stackOf = {
    for (final (s, stack) in stacks.indexed)
      for (final id in stack) id: s,
  };
  final rank = {
    for (final stack in stacks)
      for (final (k, id) in stack.indexed) id: k,
  };
  final parent = {for (final id in stackOf.keys) id: id};
  int find(int id) {
    var root = id;
    while (parent[root] != root) {
      root = parent[root]!;
    }
    return root;
  }

  List<List<int>>? ordered() {
    final lines = <int, List<int>>{};
    for (final stack in stacks) {
      for (final id in stack) {
        final line = lines.putIfAbsent(find(id), () => []);
        if (line.any((other) => stackOf[other] == stackOf[id])) return null;
        line.add(id);
      }
    }
    final after = {for (final root in lines.keys) root: <int>{}};
    final before = {for (final root in lines.keys) root: 0};
    for (final stack in stacks) {
      for (var k = 0; k + 1 < stack.length; k++) {
        if (after[find(stack[k])]!.add(find(stack[k + 1]))) {
          before.update(find(stack[k + 1]), (count) => count + 1);
        }
      }
    }
    int highest(int root) => lines[root]!.map((id) => rank[id]!).reduce(
      math.min,
    );
    final result = <List<int>>[];
    final ready = [
      for (final MapEntry(key: root, value: count) in before.entries)
        if (count == 0) root,
    ];
    while (ready.isNotEmpty) {
      final next = ready.reduce((a, b) => highest(b) < highest(a) ? b : a);
      ready.remove(next);
      result.add(lines[next]!);
      for (final later in after[next]!) {
        if (before.update(later, (count) => count - 1) == 0) ready.add(later);
      }
    }
    return result.length == lines.length ? result : null;
  }

  bool share(int a, int b) {
    final (rootA, rootB) = (find(a), find(b));
    if (rootA == rootB) return true;
    parent[rootB] = rootA;
    if (ordered() != null) return true;
    parent[rootB] = rootB;
    return false;
  }

  final linked = <int>{};
  for (final stack in stacks) {
    for (final id in stack) {
      if (texts[id]!.levelWith case final target?
          when !ignored.contains(id) &&
              stackOf.containsKey(target) &&
              stackOf[target] != stackOf[id] &&
              share(target, id)) {
        linked.add(id);
      }
    }
  }

  final byKind = <(String, int), List<int>>{};
  for (final stack in stacks) {
    final counts = <String, int>{};
    for (final id in stack) {
      if (linked.contains(id)) continue;
      final kind = _captionKind(texts[id]!);
      final count = counts[kind] = (counts[kind] ?? -1) + 1;
      byKind.putIfAbsent((kind, count), () => []).add(id);
    }
  }
  for (final same in byKind.values) {
    for (final id in same.skip(1)) {
      share(same.first, id);
    }
  }

  final sizes = <int, int>{};
  for (final id in stackOf.keys) {
    sizes.update(find(id), (size) => size + 1, ifAbsent: () => 1);
  }
  final byPlace = <(int, int), List<int>>{};
  for (final stack in stacks) {
    var after = -1;
    var count = 0;
    for (final id in stack) {
      if (sizes[find(id)]! > 1) {
        after = find(id);
        count = 0;
      } else {
        byPlace.putIfAbsent((after, count++), () => []).add(id);
      }
    }
  }
  for (final same in byPlace.values) {
    for (final id in same.skip(1)) {
      share(same.first, id);
    }
  }
  return (lines: ordered()!, linked: linked);
}

/// A formula caption's text: the formula with its counts as subscripts and
/// its charge as a superscript, and the molar mass on a second line when
/// it's known, as in C₅H₈O₃ over M = 116.12 g/mol.
List<TextRun> formulaCaptionRuns(MolecularFormula formula) {
  final runs = <TextRun>[];
  void add(String text, [TextScript script = TextScript.normal]) {
    if (runs.isNotEmpty && runs.last.script == script) {
      runs.last = TextRun(runs.last.text + text, script: script);
    } else {
      runs.add(TextRun(text, script: script));
    }
  }

  for (final (:symbol, :isotope, :count) in formula.parts) {
    if (isotope != null) add('$isotope', TextScript.superscript);
    if (formula.otherLabels.contains(symbol)) {
      // Labels written as they're typed, such as R^1 for R¹.
      for (final (piece, script) in labelScripts(symbol)) {
        add(piece, script);
      }
    } else {
      add(symbol);
    }
    if (count > 1) add('$count', TextScript.subscript);
  }
  final charge = formula.charge;
  if (charge != 0) {
    final size = charge.abs() == 1 ? '' : '${charge.abs()}';
    add('$size${charge > 0 ? '+' : '−'}', TextScript.superscript);
  }
  if (formula.molarMass case final mass?) {
    add('\nM = ${mass.toStringAsFixed(2)} g/mol');
  }
  return runs;
}

/// Whether [a] and [b] hold the same text in the same styles, run by run.
bool sameRuns(List<TextRun> a, List<TextRun> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].text != b[i].text || !a[i].hasStyleOf(b[i])) return false;
  }
  return true;
}

/// Warnings on formula captions whose molar mass is left out, saying why.
List<AtomWarning> formulaWarnings(Document document) =>
    _formulaWarnings.of(document, #all, () => _formulaWarningsOf(document));

final _formulaWarnings = LayoutCache<Document, Symbol, List<AtomWarning>>();

List<AtomWarning> _formulaWarningsOf(Document document) {
  final molecule = document.molecule;
  return List.unmodifiable([
    for (final MapEntry(key: id, value: text) in document.texts.entries)
      if (text.captionOf case final atomId?
          when text.showsFormula && molecule.atoms.containsKey(atomId))
        if (_missingMassReason(
              molecularFormula(molecule, structureOf(molecule, atomId)),
            )
            case final reason?)
          AtomWarning.onText(id, 'The molar mass is left out, as $reason.'),
  ]);
}

String? _missingMassReason(MolecularFormula formula) {
  // Every label the formula can't count is a placeholder, R and free text
  // ChemKova doesn't know alike, so they're named as drawn, R¹ for R^1.
  if (formula.otherLabels case [_, ...] && final labels) {
    final names = [
      for (final label in labels) placeholderName(placeholderNamed(label)),
    ];
    return names.length == 1
        ? '${names.single} stands for a part of the structure left open'
        : '${_listed(names)} stand for parts of the structure left open';
  }
  if (formula.unknownIsotopes case [_, ...] && final isotopes) {
    final names = [
      for (final (element, massNumber) in isotopes)
        '${superscriptDigits(massNumber)}${element.symbol}',
    ];
    return names.length == 1
        ? 'ChemKova has no mass for ${names.single}'
        : 'ChemKova has no masses for ${_listed(names)}';
  }
  if (formula.withoutWeight case [_, ...] && final elements) {
    final symbols = [for (final element in elements) element.symbol];
    return symbols.length == 1
        ? '${symbols.single} has no standard atomic weight, as it has no '
              'stable isotopes'
        : '${_listed(symbols)} have no standard atomic weights, as they '
              'have no stable isotopes';
  }
  return null;
}

String _listed(List<String> items) =>
    '${items.take(items.length - 1).join(', ')} and ${items.last}';

/// The atom of the structure that a text whose anchor is [at] would be a
/// caption of, with how far below the structure it is, or null when it's
/// under none: it lies within the structure's width and below it, no
/// further than [CaptionLayout.reach] below its last other caption. The
/// nearest structure above wins. [excluded] atoms, such as the legend's
/// fragments, get no captions.
(int, double)? _captionTarget(
  Document document,
  int textId,
  Point2 at,
  Set<int> excluded,
  LabelMetrics metrics,
) {
  final molecule = document.molecule;
  final lowestCaption = <int, double>{};
  for (final MapEntry(key: id, value: other) in document.texts.entries) {
    final atomId = other.captionOf;
    if (id == textId || atomId == null) continue;
    if (!molecule.atoms.containsKey(atomId)) continue;
    final (_, bottomRight) = metrics.textBox(id, other);
    lowestCaption.update(
      atomId,
      (bottom) => math.max(bottom, bottomRight.y),
      ifAbsent: () => bottomRight.y,
    );
  }

  final seen = <int>{};
  (int, double)? nearest;
  for (final atomId in molecule.atoms.keys) {
    if (seen.contains(atomId) || excluded.contains(atomId)) continue;
    final atoms = structureOf(molecule, atomId);
    seen.addAll(atoms);
    final box = structureBox(molecule, atoms, metrics);
    final middle = (box.topLeft.x + box.bottomRight.x) / 2;
    final halfWidth = math.max(
      (box.bottomRight.x - box.topLeft.x) / 2,
      CaptionLayout.minHalfWidth,
    );
    final below = at.y - box.bottomRight.y;
    if ((at.x - middle).abs() > halfWidth || below <= 0) continue;
    var stackBottom = box.bottomRight.y;
    for (final atom in atoms) {
      if (lowestCaption[atom] case final bottom?) {
        stackBottom = math.max(stackBottom, bottom);
      }
    }
    if (at.y > stackBottom + CaptionLayout.reach) continue;
    if (nearest == null || below < nearest.$2) nearest = (atomId, below);
  }
  return nearest;
}

/// An arrow on the page: the middle of the line between its ends, its
/// direction [d] and [n], a quarter turn to the left of it, which is up
/// for an arrow pointing right, and [bulge], how far a bent one's curve
/// reaches out from that line to its left, or right for less than 0.
typedef ArrowFrame = ({
  Point2 tail,
  Point2 middle,
  Point2 d,
  Point2 n,
  double length,
  double bulge,
});

/// How far [frame]'s curve reaches out on the side of [sign], 1 for the
/// left and -1 for the right, so texts there stand clear of it.
double _bulgeOn(ArrowFrame frame, double sign) =>
    math.max(0, frame.bulge * sign);

ArrowFrame? arrowFrame(Arrow arrow) {
  final tail = modelToPage(arrow.tail);
  final head = modelToPage(arrow.head);
  final along = head - tail;
  final length = along.length;
  if (length == 0) return null;
  final d = along * (1 / length);
  return (
    tail: tail,
    middle: (tail + head) * 0.5,
    d: d,
    n: Point2(d.y, -d.x),
    length: length,
    bulge: ArrowPath(arrow).bulge,
  );
}

/// The middle of [text]'s box, and its half width and height.
(Point2, Point2) _boxOf(int? id, TextItem text, LabelMetrics metrics) {
  final (topLeft, bottomRight) = metrics.textBox(id, text);
  return ((topLeft + bottomRight) * 0.5, (bottomRight - topLeft) * 0.5);
}

/// How far a box of [half] size reaches along [direction], a unit vector.
double _extent(Point2 half, Point2 direction) =>
    direction.x.abs() * half.x + direction.y.abs() * half.y;

/// The arrow that text [textId] would be written on, with how far it is
/// from the arrow's line, or null when it's beside none ([arrowSideTarget]).
(int, double)? _arrowTarget(
  Document document,
  int textId,
  LabelMetrics metrics,
) {
  final (centre, _) = _boxOf(textId, document.texts[textId]!, metrics);
  return arrowSideTarget(document, centre, metrics, exceptText: textId);
}

/// The arrow a text or a structure whose box is centred on [centre] would
/// be written on, with how far it is from the arrow's line, or null when
/// it's beside none: [centre] lies between the arrow's ends, on either
/// side, no further than [ArrowTextLayout.reach] beyond the outermost
/// other block on that side, texts and reagents alike, leaving out text
/// [exceptText] and the structure of [exceptAtoms] themselves. The nearest
/// arrow wins. With [half], a structure's half size, the reach counts from
/// the near side of its box rather than its middle, as a wide structure's
/// middle lies far out even where it's drawn close beside the arrow, and
/// [reach] replaces it.
/// Arrows anchored to parts of structures carry none, and an
/// arrow joining that text or structure carries neither, as a member of a
/// reaction cycle slid along its circle comes beside its own arcs, nor
/// does one with a branch whose free end joins it or has [centre] near it
/// ahead, as seen from its junction ([branchJoinTolerance]), as what's
/// dropped there joins the branch instead.
(int, double)? arrowSideTarget(
  Document document,
  Point2 centre,
  LabelMetrics metrics, {
  int? exceptText,
  Set<int> exceptAtoms = const {},
  Point2 half = const Point2(0, 0),
  double reach = ArrowTextLayout.reach,
}) {
  (int, double)? nearest;
  for (final MapEntry(key: arrowId, value: arrow) in document.arrows.entries) {
    // Mechanism arrows, anchored to parts of structures, sit over their
    // structures, which would otherwise stand on them.
    if (arrow.isAnchored) continue;
    if (arrowItems(arrow).any(
      (ref) =>
          (exceptText != null && ref.textId == exceptText) ||
          exceptAtoms.contains(ref.atomId),
    )) {
      continue;
    }
    // Ahead of a free branch end, as it would join there.
    if (freeEndsOf(
      document.molecule,
      arrow,
    ).any((free) => free.which.isBranch && isAheadOf(free, centre))) {
      continue;
    }
    final frame = arrowFrame(arrow);
    if (frame == null) continue;
    final along = (centre - frame.tail).dot(frame.d);
    if (along < 0 || along > frame.length) continue;
    final across = (centre - frame.middle).dot(frame.n);
    final side = across >= 0 ? frame.n : frame.n * -1;
    var outermost =
        arrowHalfWidth(arrow.kind) +
        ArrowTextLayout.gap +
        _bulgeOn(frame, across >= 0 ? 1 : -1);
    for (final block in _arrowBlocks(document, arrowId, metrics)) {
      if (block.texts.contains(exceptText) ||
          block.atoms.any(exceptAtoms.contains)) {
        continue;
      }
      final out = (block.centre - frame.middle).dot(side);
      if (out < 0) continue;
      outermost = math.max(outermost, out + _extent(block.half, side));
    }
    if (across.abs() - _extent(half, side) > outermost + reach) continue;
    if (nearest == null || across.abs() < nearest.$2) {
      nearest = (arrowId, across.abs());
    }
  }
  return nearest;
}

/// A text or a structure written on an arrow, as one block with its sign
/// and its number or captions: the atoms and texts it moves, its sign,
/// the middle of the block's box and its half size, the middle of the
/// text's or structure's own box, which gives its side and its order, and
/// where the sign's anchor goes before the block moves. [isStructure] and
/// [id], a text's or a structure's lowest atom's, order ties.
typedef _ArrowBlock = ({
  bool isStructure,
  int id,
  Set<int> atoms,
  Set<int> texts,
  int? sign,
  Point2 centre,
  Point2 half,
  Point2 anchor,
  Point2? signAt,
});

/// The boxes of what's written on arrow [arrowId]: each text with its
/// number and each reagent with its captions, with the sign before it.
List<Box> arrowBlockBoxes(
  Document document,
  int arrowId,
  LabelMetrics metrics,
) => [
  for (final block in _arrowBlocks(document, arrowId, metrics))
    (
      topLeft: block.centre - block.half,
      bottomRight: block.centre + block.half,
    ),
];

Box _union(Box a, Box b) => (
  topLeft: Point2(
    math.min(a.topLeft.x, b.topLeft.x),
    math.min(a.topLeft.y, b.topLeft.y),
  ),
  bottomRight: Point2(
    math.max(a.bottomRight.x, b.bottomRight.x),
    math.max(a.bottomRight.y, b.bottomRight.y),
  ),
);

/// The blocks on arrow [arrowId]: its texts, each with its compound
/// number, and its reagents, each with its captions, and the signs before
/// them, [ReagentLayout.signGap] left of the box of what they stand before
/// and level with its middle, a structure's letters' without charges and a
/// text's first line's, so + H₂O reads as one.
List<_ArrowBlock> _arrowBlocks(
  Document document,
  int arrowId,
  LabelMetrics metrics,
) {
  final molecule = document.molecule;
  final numbers = _textNumbers(document);
  final blocks = <_ArrowBlock>[];
  void add({
    required ItemRef ref,
    required Set<int> atoms,
    required Set<int> texts,
    required Box own,
    required double level,
    required Iterable<int> followers,
  }) {
    var box = own;
    for (final id in followers) {
      box = _union(box, _box(metrics.textBox(id, document.texts[id]!)));
    }
    final sign = signOf(document, ref);
    Point2? signAt;
    if (sign != null) {
      final text = document.texts[sign]!;
      final (topLeft, bottomRight) = metrics.textBox(sign, text);
      signAt = Point2(
        own.topLeft.x - ReagentLayout.signGap - (bottomRight.x - topLeft.x) / 2,
        level,
      );
      final shift = signAt - modelToPage(text.position);
      box = _union(
        box,
        (topLeft: topLeft + shift, bottomRight: bottomRight + shift),
      );
    }
    blocks.add((
      isStructure: atoms.isNotEmpty,
      id: ref.atomId ?? ref.textId!,
      atoms: atoms,
      texts: {...texts, ...followers},
      sign: sign,
      centre: (box.topLeft + box.bottomRight) * 0.5,
      half: (box.bottomRight - box.topLeft) * 0.5,
      anchor: (own.topLeft + own.bottomRight) * 0.5,
      signAt: signAt,
    ));
  }

  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.onArrow != arrowId) continue;
    add(
      ref: ItemRef.text(id),
      atoms: const {},
      texts: {id},
      own: textBoundsWithCoefficients(document, id, text, metrics),
      level: modelToPage(text.position).y,
      followers: [
        ...?numbers[id],
        ...textCoefficientsOf(document, id),
      ],
    );
  }
  final seen = <int>{};
  for (final atomId in document.arrows[arrowId]!.reagents) {
    if (seen.contains(atomId) || !molecule.atoms.containsKey(atomId)) {
      continue;
    }
    final atoms = structureOf(molecule, atomId);
    seen.addAll(atoms);
    final letters = structureBox(
      molecule,
      atoms,
      metrics,
      withCharges: false,
      withSubscripts: false,
    );
    add(
      ref: ItemRef.atom(atoms.reduce(math.min)),
      atoms: atoms,
      texts: const {},
      own: structureBounds(document, atoms, metrics),
      level: (letters.topLeft.y + letters.bottomRight.y) / 2,
      followers: [
        for (final MapEntry(key: id, value: text) in document.texts.entries)
          if (atoms.contains(text.captionOf) ||
              atoms.contains(text.coefficientOf?.atomId))
            id,
      ],
    );
  }
  return blocks;
}

Box _box((Point2, Point2) bounds) =>
    (topLeft: bounds.$1, bottomRight: bounds.$2);

/// Whether [arrow] is nearer upright than level, so its blocks are stacked
/// down beside it.
bool _isSteep(Arrow arrow) {
  final frame = arrowFrame(arrow)!;
  return frame.d.y.abs() > frame.d.x.abs();
}

/// How tall [onSide] stand stacked down beside a steep arrow.
double _blockHeight(List<_ArrowBlock> onSide) =>
    onSide.fold(0.0, (sum, block) => sum + 2 * block.half.y) +
    ArrowTextLayout.spacing * math.max(0, onSide.length - 1);

/// How long [arrow] must be for [blocks] to fit beside it: its widest
/// block, or beside a steep one the taller side's stack, with
/// [ArrowTextLayout.overhang] at either end.
double _neededLength(Arrow arrow, List<_ArrowBlock> blocks) {
  final frame = arrowFrame(arrow)!;
  final longest = _isSteep(arrow)
      ? [
              for (final sign in const [1.0, -1.0])
                _blockHeight([
                  for (final block in blocks)
                    if ((block.anchor - frame.middle).dot(frame.n) >= 0 ==
                        sign > 0)
                      block,
                ]),
            ].reduce(math.max) /
            frame.d.y.abs()
      : blocks
            .map((block) => 2 * _extent(block.half, frame.d))
            .reduce(math.max);
  return longest + 2 * ArrowTextLayout.overhang;
}

/// How long arrow [arrowId] in [document] must be for its texts and
/// reagents, as [_laidOutArrowTexts] grows it, and at least
/// [ArrowLayout.minLength], so Distribute leaves it room for them.
double arrowNeededLength(
  Document document,
  int arrowId,
  LabelMetrics metrics,
) {
  final arrow = document.arrows[arrowId]!;
  final blocks = _arrowBlocks(document, arrowId, metrics);
  if (blocks.isEmpty || arrowFrame(arrow) == null) {
    return ArrowLayout.minLength;
  }
  return math.max(ArrowLayout.minLength, _neededLength(arrow, blocks));
}

/// [document] with every arrow at least as long as its widest block, a
/// text with its number or a reagent with its captions, and its sign
/// ([_arrowBlocks]), with [ArrowTextLayout.overhang] at either end,
/// growing around its middle, and its blocks centred on its middle,
/// stacked outwards from it on the side they're on, in the order they're
/// in from the arrow out. Beside an arrow nearer upright than level,
/// they're stacked down instead, top to bottom, as one block centred on
/// its middle, each [ArrowTextLayout.gap] from it. A block moves as one:
/// a text with its number, a structure with its captions, and its sign
/// before it. Arrows don't shrink again, keeping the length they were
/// drawn with.
Document _laidOutArrowTexts(Document document, LabelMetrics metrics) {
  var result = document;
  final origin = pageToModel(const Point2(0, 0));
  final placedAtoms = <int>{};
  for (final MapEntry(key: arrowId, value: arrow) in document.arrows.entries) {
    final frame = arrowFrame(arrow);
    if (frame == null) continue;
    // A structure a damaged file writes on two arrows stays with the first.
    final blocks = [
      for (final block in _arrowBlocks(document, arrowId, metrics))
        if (!block.atoms.any(placedAtoms.contains)) block,
    ];
    if (blocks.isEmpty) continue;
    for (final block in blocks) {
      placedAtoms.addAll(block.atoms);
    }
    final sides = {
      for (final sign in const [1.0, -1.0])
        sign: [
          for (final block in blocks)
            if ((block.anchor - frame.middle).dot(frame.n) >= 0 == sign > 0)
              block,
        ],
    };
    // An arrow nearer upright than level, such as one down to a second row,
    // has its blocks stacked down beside it, as they read, rather than
    // outwards, which would put them side by side.
    final steep = _isSteep(arrow);
    final needed = _neededLength(arrow, blocks);
    if (frame.length < needed - 1e-9) {
      result = result.replaceArrow(
        arrowId,
        arrow.copyWith(
          tail: pageToModel(frame.middle - frame.d * (needed / 2)),
          head: pageToModel(frame.middle + frame.d * (needed / 2)),
        ),
      );
    }
    int byId(_ArrowBlock a, _ArrowBlock b) {
      if (a.isStructure != b.isStructure) return a.isStructure ? 1 : -1;
      return a.id.compareTo(b.id);
    }

    // The block's middle goes to [target], and its sign before it, from
    // wherever it was dropped.
    void place(_ArrowBlock block, Point2 target) {
      final delta = target - block.centre;
      if (delta.length > 1e-6) {
        final shift = pageToModel(delta) - origin;
        for (final id in block.texts) {
          final text = result.texts[id]!;
          result = result.replaceText(id, text.movedTo(text.position + shift));
        }
        if (block.atoms.isNotEmpty) {
          result = movedStructure(result, block.atoms, shift);
        }
      }
      if (block.sign case final sign?) {
        final text = result.texts[sign]!;
        final at = block.signAt! + delta;
        if (at.distanceTo(modelToPage(text.position)) > 1e-6) {
          result = result.replaceText(sign, text.movedTo(pageToModel(at)));
        }
      }
    }

    for (final MapEntry(key: sign, value: onSide) in sides.entries) {
      final side = frame.n * sign;
      final bulge = _bulgeOn(frame, sign);
      final clearance = arrowHalfWidth(arrow.kind) + ArrowTextLayout.gap;
      if (steep) {
        // Top to bottom as they stand. Blocks level with each other, as a
        // level arrow turned clockwise leaves them, go right to left, which
        // keeps the order they read in above and below it.
        onSide.sort((a, b) {
          final (ca, cb) = (a.anchor, b.anchor);
          if ((ca.y - cb.y).abs() > 1e-6) return ca.y.compareTo(cb.y);
          final byX = cb.x.compareTo(ca.x);
          return byX != 0 ? byX : byId(a, b);
        });
        final outwards = Point2(side.x.sign, 0);
        var top = frame.middle.y - _blockHeight(onSide) / 2;
        for (final block in onSide) {
          final half = block.half;
          final y = top + half.y;
          final onLine =
              frame.middle + frame.d * ((y - frame.middle.y) / frame.d.y);
          place(
            block,
            onLine + outwards * (clearance + bulge * side.x.abs() + half.x),
          );
          top += 2 * half.y + ArrowTextLayout.spacing;
        }
        continue;
      }
      double out(_ArrowBlock block) => (block.anchor - frame.middle).dot(side);
      onSide.sort((a, b) {
        final byDistance = out(a).compareTo(out(b));
        return byDistance != 0 ? byDistance : byId(a, b);
      });
      var reached = clearance + bulge;
      for (final block in onSide) {
        final extent = _extent(block.half, side);
        place(block, frame.middle + side * (reached + extent));
        reached += 2 * extent + ArrowTextLayout.spacing;
      }
    }
  }
  return result;
}

/// The compound numbers of each numbered text, by the text's id, in the
/// order of their ids. A text has one, unless a damaged file gives it more.
Map<int, List<int>> _textNumbers(Document document) {
  final numbers = <int, List<int>>{};
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final textId = text.numberOf;
    if (textId == null || textId == id) continue;
    if (!document.texts.containsKey(textId)) continue;
    (numbers[textId] ??= []).add(id);
  }
  for (final ids in numbers.values) {
    ids.sort();
  }
  return numbers;
}

/// [document] with the compound numbers of texts centred under them,
/// [ArrowTextLayout.spacing] apart, as the lines of one text are. On an
/// arrow, its layout has made room for them.
Document _laidOutTextNumbers(Document document, LabelMetrics metrics) {
  var result = document;
  for (final MapEntry(key: textId, value: numberIds)
      in _textNumbers(document).entries) {
    final (centre, half) = _boxOf(textId, document.texts[textId]!, metrics);
    var top = centre.y + half.y + ArrowTextLayout.spacing;
    for (final id in numberIds) {
      final text = document.texts[id]!;
      final (numberCentre, numberHalf) = _boxOf(id, text, metrics);
      final target = Point2(centre.x, top + numberHalf.y);
      final anchor = modelToPage(text.position);
      final placed = anchor + (target - numberCentre);
      if (placed.distanceTo(anchor) > 1e-6) {
        result = result.replaceText(id, text.movedTo(pageToModel(placed)));
      }
      top += 2 * numberHalf.y + ArrowTextLayout.spacing;
    }
  }
  return result;
}

/// [to], a change of [from], with the texts on each arrow it moved, turned
/// or stretched carried along, keeping where they are beside the arrow, so
/// they stay on their side however far it goes. Texts the change moved
/// themselves, such as in a selection with their arrow, stay where it put
/// them.
Document withArrowTextsCarried(Document from, Document to) {
  var result = to;
  for (final MapEntry(key: id, value: text) in to.texts.entries) {
    final arrowId = text.onArrow;
    if (arrowId == null) continue;
    final (old, now) = (from.arrows[arrowId], to.arrows[arrowId]);
    if (old == null || now == null || identical(old, now)) continue;
    final before = from.texts[id];
    if (before == null || !identical(before.position, text.position)) {
      continue;
    }
    final (oldFrame, newFrame) = (arrowFrame(old), arrowFrame(now));
    if (oldFrame == null || newFrame == null) continue;
    final offset = modelToPage(text.position) - oldFrame.middle;
    final carried =
        newFrame.middle +
        newFrame.d * offset.dot(oldFrame.d) +
        newFrame.n * offset.dot(oldFrame.n);
    result = result.replaceText(id, text.movedTo(pageToModel(carried)));
  }
  return result;
}

/// The text that text [numberId], a whole number or a Roman numeral,
/// would be the compound number of, or null when it's under none: one that
/// can take a number or has this one, not one of [definitions], with the
/// middle of the number's box within its width and the number's top no
/// further than [TextNumberLayout.reach] below it. The nearest wins.
int? _numberTarget(
  Document document,
  int numberId,
  Set<int> definitions,
  LabelMetrics metrics,
) {
  final (centre, half) = _boxOf(numberId, document.texts[numberId]!, metrics);
  final top = centre.y - half.y;
  (int, double)? nearest;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (id == numberId || definitions.contains(id)) continue;
    final withoutNumber = document.texts[numberId]!.numberOf == id
        ? document.removeText(numberId)
        : document;
    if (!canTakeNumber(withoutNumber, id)) continue;
    final (textCentre, textHalf) = _boxOf(id, text, metrics);
    final halfWidth = math.max(textHalf.x, TextNumberLayout.minHalfWidth);
    if ((centre.x - textCentre.x).abs() > halfWidth) continue;
    if (centre.y <= textCentre.y) continue;
    final below = top - (textCentre.y + textHalf.y);
    if (below > TextNumberLayout.reach) continue;
    if (nearest == null || below < nearest.$2) nearest = (id, below);
  }
  return nearest?.$1;
}

/// Plus [text], dropped joining only [after] or [before], turned round the
/// atom it stands by onto the step of 45° its side snaps to where it's
/// placed ([sideDirection]), keeping its distance, as layout then keeps
/// the angle it has; [text] itself otherwise.
TextItem _onSideSnapped(
  Document document,
  TextItem text,
  ItemRef? after,
  ItemRef? before,
  LabelMetrics metrics,
) {
  if ((after == null) == (before == null)) return text;
  final anchor = anchorOf(document, after ?? before, metrics);
  if (anchor == null) return text;
  final away = modelToPage(text.position) - anchor;
  if (away.length < 1e-9) return text;
  final side = sideDirection(away, placed: true);
  if (side.dot(away.unit) > 1 - 1e-12) return text;
  return text.movedTo(pageToModel(anchor + side * away.length));
}

/// [document] with texts [textIds] attached where they are: at a corner of
/// the bracket they're beside, or else, for a number such as 2 or ½, the
/// coefficient of the structure it stands before ([coefficientTarget]),
/// or, for a number such as 4 or IV, the compound number of the text it's
/// under, or else written on the arrow
/// they're beside or made captions of the structure they're under,
/// whichever is nearer, or free where they're near none or [attaches] is
/// false. Definitions such as R¹ = Me stay free, as their fragments are
/// placed after them, and the fragments get no captions. A + or − away
/// from brackets becomes the sign of a reagent on an arrow it's dropped
/// before ([reagentSignTarget]), or else is written alone on the arrow
/// it's beside, and a + elsewhere a reaction plus joining the items beside
/// it ([plusNeighboursAt]); a − elsewhere stays free. A text written on an
/// arrow takes a sign alone there before it ([withLoneSignsClaimed]).
Document withTextsAttachedWhereDropped(
  Document document,
  Iterable<int> textIds,
  LabelMetrics metrics, {
  bool attaches = true,
}) {
  final legend = attaches
      ? readLegend(document, metrics.widthOf)
      : Legend.empty;
  final definitions = {
    for (final definition in legend.definitions) definition.textId,
  };
  var result = document;
  for (final id in textIds) {
    final text = result.texts[id];
    if (text == null) continue;
    (int, double)? caption;
    (int, double)? arrow;
    int? bracket;
    if (attaches && !definitions.contains(id)) {
      final (centre, half) = _boxOf(id, text, metrics);
      bracket = bracketTarget(result, centre, half, metrics);
    }
    if (bracket != null) {
      if (text.onBracket != bracket) {
        result = result.replaceText(id, text.atBracket(bracket));
      }
      continue;
    }
    if (isSignText(text)) {
      ItemRef? after;
      ItemRef? before;
      var placed = text;
      if (attaches) {
        if (reagentSignTarget(result, id, metrics) case final reagent?) {
          before = reagent;
        } else if (_arrowTarget(result, id, metrics) case (final arrowId, _)) {
          // Alone on the arrow until what it adds or removes comes after
          // it ([withLoneSignsClaimed]).
          if (text.onArrow != arrowId) {
            result = result.replaceText(id, text.writtenOn(arrowId));
          }
          continue;
        } else if (isPlusSign(text)) {
          (after, before) = plusNeighboursAt(
            result,
            id,
            metrics,
            skippedAtoms: legend.fragmentAtomIds,
          );
          placed = _onSideSnapped(result, text, after, before, metrics);
        }
      }
      if (placed != text ||
          text.plusAfter != after ||
          text.plusBefore != before ||
          text.captionOf != null ||
          text.coefficientOf != null ||
          text.onArrow != null ||
          text.onBracket != null ||
          text.numberOf != null) {
        result = result.replaceText(id, placed.joiningPlus(after, before));
      }
      continue;
    }
    if (attaches && !definitions.contains(id) && isCoefficientText(text)) {
      final target = coefficientTarget(
        result,
        id,
        legend.fragmentAtomIds,
        metrics,
        excludedTexts: definitions,
      );
      if (target != null) {
        final current = text.coefficientOf;
        final same = switch ((current?.atomId, target.atomId)) {
          (final now?, final atom?) => structureOf(
            result.molecule,
            atom,
          ).contains(now),
          _ => current == target,
        };
        if (!same) {
          result = result.replaceText(id, text.coefficientFor(target));
        }
        continue;
      }
    }
    if (attaches && !definitions.contains(id) && isNumeral(text)) {
      if (_numberTarget(result, id, definitions, metrics) case final named?) {
        if (text.numberOf != named) {
          result = result.replaceText(id, text.numbering(named));
        }
        continue;
      }
    }
    if (attaches && !definitions.contains(id)) {
      caption = _captionTarget(
        result,
        id,
        modelToPage(text.position),
        legend.fragmentAtomIds,
        metrics,
      );
      arrow = _arrowTarget(result, id, metrics);
      if (caption != null && arrow != null) {
        if (caption.$2 <= arrow.$2) {
          arrow = null;
        } else {
          caption = null;
        }
      }
    }
    final TextItem attached;
    if (caption != null) {
      final current = text.captionOf;
      if (current != null &&
          structureOf(result.molecule, caption.$1).contains(current)) {
        continue;
      }
      attached = text.captioning(caption.$1);
    } else if (arrow != null) {
      if (text.onArrow != arrow.$1) {
        result = result.replaceText(id, text.writtenOn(arrow.$1));
      }
      result = withLoneSignsClaimed(result, ItemRef.text(id), metrics);
      continue;
    } else {
      if (text.captionOf == null &&
          text.coefficientOf == null &&
          text.onArrow == null &&
          text.onBracket == null &&
          text.numberOf == null) {
        continue;
      }
      attached = text.captioning(null);
    }
    result = result.replaceText(id, attached);
  }
  return attaches ? _withLevelLinks(result, textIds, metrics) : result;
}

/// [document] with the captions among [textIds] level with the caption of
/// another structure whose line they're dropped on, within
/// [CaptionLayout.levelReach], where the layout ([_laidOutCaptions])
/// wouldn't put them anyway; the nearest one wins. A caption dropped
/// elsewhere, or where that line can't be shared, such as across another
/// caption level with one by hand, is level with none in particular, and
/// the captions linked to it let go of it unless it's dropped back on
/// their line, as a link looks the same from either end.
Document _withLevelLinks(
  Document document,
  Iterable<int> textIds,
  LabelMetrics metrics,
) {
  final dropped = textIds.toSet();
  var result = document;
  for (final id in dropped) {
    final text = result.texts[id];
    final atomId = text?.captionOf;
    if (text == null || atomId == null) continue;
    final molecule = result.molecule;
    if (!molecule.atoms.containsKey(atomId)) continue;
    final own = structureOf(molecule, atomId);
    final at = modelToPage(text.position);
    // A link has no direction to see, so the captions level with this one
    // let go of it unless it's dropped back on their line.
    for (final MapEntry(key: otherId, value: other) in result.texts.entries) {
      if (other.levelWith == id &&
          !dropped.contains(otherId) &&
          (modelToPage(other.position).y - at.y).abs() >
              CaptionLayout.levelReach) {
        result = result.replaceText(otherId, other.levelingWith(null));
      }
    }
    int? target;
    var nearest = (double.infinity, double.infinity);
    for (final MapEntry(key: otherId, value: other) in result.texts.entries) {
      final otherAtom = other.captionOf;
      if (dropped.contains(otherId) ||
          otherAtom == null ||
          own.contains(otherAtom) ||
          !molecule.atoms.containsKey(otherAtom)) {
        continue;
      }
      final offset = modelToPage(other.position) - at;
      final distance = (offset.y.abs(), offset.x.abs());
      if (distance.$1 > CaptionLayout.levelReach) continue;
      if (distance.$1 < nearest.$1 ||
          (distance.$1 == nearest.$1 && distance.$2 < nearest.$2)) {
        (target, nearest) = (otherId, distance);
      }
    }
    final unlinked = result.replaceText(id, text.levelingWith(null));
    bool level(Document laidOut) =>
        (laidOut.texts[id]!.position.y - laidOut.texts[target]!.position.y)
            .abs() <
        1e-9;
    if (target == null || level(_laidOutCaptions(unlinked, metrics))) {
      result = text.levelWith == null ? result : unlinked;
      continue;
    }
    final linked = result.replaceText(id, text.levelingWith(target));
    result = level(_laidOutCaptions(linked, metrics)) ? linked : unlinked;
  }
  return result;
}

/// [document] after a change from [before], with captions and
/// coefficients whose atom is gone given another atom of their structure
/// in [before], and deleted
/// along with their structure when none of it is left, and texts on
/// arrows or at brackets deleted with them, as are texts' numbers with
/// their texts. Texts naming an atom, arrow, bracket or text [before]
/// didn't have either, as a damaged file might, are freed, as are numbers
/// of texts that went to a structure or bracket or became numbers
/// themselves, which a number can't name. Captions level with one that's
/// gone or no caption any more are level with none in particular. Pluses
/// keep what they stand
/// between as far as it's left, and signs go with their reagents
/// ([withLivePluses]).
Document withLiveAttachedTexts(Document before, Document document) {
  var result = document;
  final molecule = document.molecule;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.numberOf != null) continue;
    if (text.onBracket case final bracketId?
        when !document.brackets.containsKey(bracketId)) {
      result = before.brackets.containsKey(bracketId)
          ? result.removeText(id)
          : result.replaceText(id, text.atBracket(null));
      continue;
    }
    if (text.onArrow case final arrowId?
        when !document.arrows.containsKey(arrowId)) {
      result = before.arrows.containsKey(arrowId)
          ? result.removeText(id)
          : result.replaceText(id, text.writtenOn(null));
      continue;
    }
    if (text.coefficientOf?.textId case final textId?) {
      final named = document.texts[textId];
      if (named == null && before.texts.containsKey(textId)) {
        result = result.removeText(id);
      } else if (named == null || textId == id || !takesCoefficient(named)) {
        result = result.replaceText(id, text.coefficientFor(null));
      }
      continue;
    }
    final coefficient = text.coefficientOf != null;
    final atomId = text.captionOf ?? text.coefficientOf?.atomId;
    if (atomId == null || molecule.atoms.containsKey(atomId)) continue;
    if (!before.molecule.atoms.containsKey(atomId)) {
      result = result.replaceText(id, text.captioning(null));
      continue;
    }
    final left = structureOf(
      before.molecule,
      atomId,
    ).where(molecule.atoms.containsKey);
    if (left.isEmpty) {
      result = result.removeText(id);
    } else {
      final kept = left.reduce(math.min);
      result = result.replaceText(
        id,
        coefficient
            ? text.coefficientFor(ItemRef.atom(kept))
            : text.captioning(kept).levelingWith(text.levelWith),
      );
    }
  }
  for (final MapEntry(key: id, value: text) in result.texts.entries) {
    if (text.levelWith case final target?
        when target == id || result.texts[target]?.captionOf == null) {
      result = result.replaceText(id, text.levelingWith(null));
    }
  }
  // After the rest, which may have deleted the texts they're numbers of.
  for (final MapEntry(key: id, value: text) in result.texts.entries) {
    final textId = text.numberOf;
    if (textId == null) continue;
    final named = result.texts[textId];
    if (named == null && before.texts.containsKey(textId)) {
      result = result.removeText(id);
    } else if (named == null ||
        textId == id ||
        named.captionOf != null ||
        named.coefficientOf != null ||
        named.onBracket != null ||
        named.numberOf != null ||
        isNumeral(named)) {
      result = result.replaceText(id, text.numbering(null));
    }
  }
  return withLivePluses(before, result);
}

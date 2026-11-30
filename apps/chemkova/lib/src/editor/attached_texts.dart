// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'brackets.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'joined_arrows.dart';
import 'legend.dart';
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

/// The box around [atoms] on the page, with their labels, without the
/// highlight's padding.
Box structureBox(Molecule molecule, Iterable<int> atoms) {
  var left = double.infinity;
  var top = double.infinity;
  var right = double.negativeInfinity;
  var bottom = double.negativeInfinity;
  const half = Point2(
    HighlightLayout.unlabelledHalfSize,
    HighlightLayout.unlabelledHalfSize,
  );
  for (final id in atoms) {
    final position = modelToPage(molecule.atoms[id]!.position);
    final (topLeft, bottomRight) = switch (atomLabel(molecule, id)) {
      null => (position - half, position + half),
      final label => estimateLabelBounds(label),
    };
    left = math.min(left, topLeft.x);
    top = math.min(top, topLeft.y);
    right = math.max(right, bottomRight.x);
    bottom = math.max(bottom, bottomRight.y);
  }
  return (topLeft: Point2(left, top), bottomRight: Point2(right, bottom));
}

/// The structures with captions, each with its atoms, its box and its
/// captions' ids.
List<({Set<int> atoms, Box box, List<int> captions})> _captioned(
  Document document,
) {
  final molecule = document.molecule;
  final byAtom = <int, int>{};
  final found = <({Set<int> atoms, Box box, List<int> captions})>[];
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final atomId = text.captionOf;
    if (atomId == null || !molecule.atoms.containsKey(atomId)) continue;
    var index = byAtom[atomId];
    if (index == null) {
      final atoms = structureOf(molecule, atomId);
      index = found.length;
      found.add((
        atoms: atoms,
        box: structureBox(molecule, atoms),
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
/// texts on arrows and texts at brackets in their places, and arrows long
/// enough for their texts. The document itself when everything is in place
/// already.
Document laidOutAttachedTexts(Document document, SpanWidth widthOf) {
  // Captions first, as arrows clear those their line crosses, and texts
  // go along with arrows the layout moves, so they keep their side.
  // Brackets go around all of it, so their texts come last.
  final captioned = _laidOutCaptions(document, widthOf);
  final joined = withArrowTextsCarried(
    captioned,
    laidOutJoinedArrows(captioned, widthOf),
  );
  return laidOutBracketTexts(_laidOutArrowTexts(joined, widthOf), widthOf);
}

/// [document] with every caption centred under its structure, stacked in
/// the order they're in from top to bottom. The first captions of
/// structures side by side share a line below the lowest of them, so
/// compound numbers line up under structures of different heights.
Document _laidOutCaptions(Document document, SpanWidth widthOf) {
  final structures = _captioned(document);
  if (structures.isEmpty) return document;

  final row = List.generate(structures.length, (i) => i);
  int rowOf(int i) => row[i] == i ? i : row[i] = rowOf(row[i]);
  for (var i = 0; i < structures.length; i++) {
    for (var j = i + 1; j < structures.length; j++) {
      if (inOneRow(structures[i].box, structures[j].box)) {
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
  for (final (i, structure) in structures.indexed) {
    final captions = [...structure.captions]
      ..sort((a, b) {
        final byHeight = document.texts[a]!.position.y.compareTo(
          document.texts[b]!.position.y,
        );
        return byHeight != 0 ? -byHeight : a.compareTo(b);
      });
    final middle = (structure.box.topLeft.x + structure.box.bottomRight.x) / 2;
    var top = rowBottom[rowOf(i)]! + CaptionLayout.gap;
    for (final id in captions) {
      final text = withFormulas.texts[id]!;
      final anchor = Point2(middle, top + AcsStyle.fontSize / 2);
      final placed = text.movedTo(pageToModel(anchor));
      final (_, bottomRight) = textBounds(renderText(id, placed), widthOf);
      top = bottomRight.y + CaptionLayout.spacing;
      if (modelToPage(text.position).distanceTo(anchor) > 1e-6) {
        result = result.replaceText(id, placed);
      }
    }
  }
  return result;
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

  for (final (symbol, count) in formula.parts) {
    add(symbol);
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
List<AtomWarning> formulaWarnings(Document document) {
  final molecule = document.molecule;
  return [
    for (final MapEntry(key: id, value: text) in document.texts.entries)
      if (text.captionOf case final atomId?
          when text.showsFormula && molecule.atoms.containsKey(atomId))
        if (_missingMassReason(
              molecularFormula(molecule, structureOf(molecule, atomId)),
            )
            case final reason?)
          AtomWarning.onText(id, 'The molar mass is left out, as $reason.'),
  ];
}

String? _missingMassReason(MolecularFormula formula) {
  if (formula.otherLabels case [_, ...] && final labels) {
    return labels.length == 1
        ? '${labels.single} isn\'t an element or a group ChemKova knows'
        : '${_listed(labels)} aren\'t elements or groups ChemKova knows';
  }
  if (formula.hasIsotopes) {
    return 'atoms given as one isotope have no standard atomic weight';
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
  SpanWidth widthOf,
) {
  final molecule = document.molecule;
  final lowestCaption = <int, double>{};
  for (final MapEntry(key: id, value: other) in document.texts.entries) {
    final atomId = other.captionOf;
    if (id == textId || atomId == null) continue;
    if (!molecule.atoms.containsKey(atomId)) continue;
    final (_, bottomRight) = textBounds(renderText(id, other), widthOf);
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
    final box = structureBox(molecule, atoms);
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

/// An arrow on the page: its middle, its direction [d] and [n], a quarter
/// turn to the left of it, which is up for an arrow pointing right.
typedef _ArrowFrame = ({
  Point2 tail,
  Point2 middle,
  Point2 d,
  Point2 n,
  double length,
});

_ArrowFrame? _frameOf(Arrow arrow) {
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
  );
}

/// The middle of [text]'s box, and its half width and height.
(Point2, Point2) _boxOf(int? id, TextItem text, SpanWidth widthOf) {
  final (topLeft, bottomRight) = textBounds(renderText(id, text), widthOf);
  return ((topLeft + bottomRight) * 0.5, (bottomRight - topLeft) * 0.5);
}

/// How far a box of [half] size reaches along [direction], a unit vector.
double _extent(Point2 half, Point2 direction) =>
    direction.x.abs() * half.x + direction.y.abs() * half.y;

/// The arrow that text [textId] would be written on, with how far it is
/// from the arrow's line, or null when it's beside none: the middle of its
/// box lies between the arrow's ends, on either side, no further than
/// [ArrowTextLayout.reach] beyond the outermost other text on that side.
/// The nearest arrow wins.
(int, double)? _arrowTarget(Document document, int textId, SpanWidth widthOf) {
  final (centre, _) = _boxOf(textId, document.texts[textId]!, widthOf);
  (int, double)? nearest;
  for (final MapEntry(key: arrowId, value: arrow) in document.arrows.entries) {
    final frame = _frameOf(arrow);
    if (frame == null) continue;
    final along = (centre - frame.tail).dot(frame.d);
    if (along < 0 || along > frame.length) continue;
    final across = (centre - frame.middle).dot(frame.n);
    final side = across >= 0 ? frame.n : frame.n * -1;
    var outermost = arrowHalfWidth(arrow.kind) + ArrowTextLayout.gap;
    for (final MapEntry(key: id, value: other) in document.texts.entries) {
      if (id == textId || other.onArrow != arrowId) continue;
      final (otherCentre, half) = _boxOf(id, other, widthOf);
      final out = (otherCentre - frame.middle).dot(side);
      if (out < 0) continue;
      outermost = math.max(outermost, out + _extent(half, side));
    }
    if (across.abs() > outermost + ArrowTextLayout.reach) continue;
    if (nearest == null || across.abs() < nearest.$2) {
      nearest = (arrowId, across.abs());
    }
  }
  return nearest;
}

/// [document] with every arrow at least as long as its widest text, with
/// [ArrowTextLayout.overhang] at either end, growing around its middle, and
/// its texts centred on its middle, stacked outwards from it on the side
/// they're on, in the order they're in from the arrow out. Beside an arrow
/// nearer upright than level, they're stacked down instead, top to bottom,
/// as one block centred on its middle, each [ArrowTextLayout.gap] from it.
/// Arrows don't shrink again, keeping the length they were drawn with.
Document _laidOutArrowTexts(Document document, SpanWidth widthOf) {
  final byArrow = <int, List<int>>{};
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final arrowId = text.onArrow;
    if (arrowId == null || !document.arrows.containsKey(arrowId)) continue;
    (byArrow[arrowId] ??= []).add(id);
  }
  var result = document;
  for (final MapEntry(key: arrowId, value: textIds) in byArrow.entries) {
    final arrow = document.arrows[arrowId]!;
    final frame = _frameOf(arrow);
    if (frame == null) continue;
    final boxes = {
      for (final id in textIds) id: _boxOf(id, document.texts[id]!, widthOf),
    };
    final sides = {
      for (final sign in const [1.0, -1.0])
        sign: [
          for (final id in textIds)
            if ((boxes[id]!.$1 - frame.middle).dot(frame.n) >= 0 == sign > 0)
              id,
        ],
    };
    // An arrow nearer upright than level, such as one down to a second row,
    // has its texts stacked down beside it, as they read, rather than
    // outwards, which would put them side by side.
    final steep = frame.d.y.abs() > frame.d.x.abs();
    double blockHeight(List<int> ids) =>
        ids.fold(0.0, (sum, id) => sum + 2 * boxes[id]!.$2.y) +
        ArrowTextLayout.spacing * math.max(0, ids.length - 1);
    final longest = steep
        ? sides.values.map(blockHeight).reduce(math.max) / frame.d.y.abs()
        : boxes.values
              .map((box) => 2 * _extent(box.$2, frame.d))
              .reduce(math.max);
    final needed = longest + 2 * ArrowTextLayout.overhang;
    if (frame.length < needed - 1e-9) {
      result = result.replaceArrow(
        arrowId,
        arrow.copyWith(
          tail: pageToModel(frame.middle - frame.d * (needed / 2)),
          head: pageToModel(frame.middle + frame.d * (needed / 2)),
        ),
      );
    }
    void place(int id, Point2 target) {
      final text = document.texts[id]!;
      final anchor = modelToPage(text.position);
      final placed = anchor + (target - boxes[id]!.$1);
      if (placed.distanceTo(anchor) > 1e-6) {
        result = result.replaceText(id, text.movedTo(pageToModel(placed)));
      }
    }

    final clearance = arrowHalfWidth(arrow.kind) + ArrowTextLayout.gap;
    for (final MapEntry(key: sign, value: onSide) in sides.entries) {
      final side = frame.n * sign;
      if (steep) {
        // Top to bottom as they stand. Texts level with each other, as a
        // level arrow turned clockwise leaves them, go right to left, which
        // keeps the order they read in above and below it.
        onSide.sort((a, b) {
          final (ca, cb) = (boxes[a]!.$1, boxes[b]!.$1);
          if ((ca.y - cb.y).abs() > 1e-6) return ca.y.compareTo(cb.y);
          final byX = cb.x.compareTo(ca.x);
          return byX != 0 ? byX : a.compareTo(b);
        });
        final outwards = Point2(side.x.sign, 0);
        var top = frame.middle.y - blockHeight(onSide) / 2;
        for (final id in onSide) {
          final half = boxes[id]!.$2;
          final y = top + half.y;
          final onLine =
              frame.middle + frame.d * ((y - frame.middle.y) / frame.d.y);
          place(id, onLine + outwards * (clearance + half.x));
          top += 2 * half.y + ArrowTextLayout.spacing;
        }
        continue;
      }
      double out(int id) => (boxes[id]!.$1 - frame.middle).dot(side);
      onSide.sort((a, b) {
        final byDistance = out(a).compareTo(out(b));
        return byDistance != 0 ? byDistance : a.compareTo(b);
      });
      var reached = clearance;
      for (final id in onSide) {
        final extent = _extent(boxes[id]!.$2, side);
        place(id, frame.middle + side * (reached + extent));
        reached += 2 * extent + ArrowTextLayout.spacing;
      }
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
    final (oldFrame, newFrame) = (_frameOf(old), _frameOf(now));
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

/// [document] with texts [textIds] attached where they are: at a corner of
/// the bracket they're beside, or else written on the arrow they're beside
/// or made captions of the structure they're under, whichever is nearer,
/// or free where they're near none or [attaches] is false. Definitions
/// such as R¹ = Me stay free, as their fragments are placed after them,
/// and the fragments get no captions.
Document withTextsAttachedWhereDropped(
  Document document,
  Iterable<int> textIds,
  SpanWidth widthOf, {
  bool attaches = true,
}) {
  final legend = attaches ? readLegend(document, widthOf) : Legend.empty;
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
      final (centre, half) = _boxOf(id, text, widthOf);
      bracket = bracketTarget(result, centre, half, widthOf);
    }
    if (bracket != null) {
      if (text.onBracket != bracket) {
        result = result.replaceText(id, text.atBracket(bracket));
      }
      continue;
    }
    if (attaches && !definitions.contains(id)) {
      caption = _captionTarget(
        result,
        id,
        modelToPage(text.position),
        legend.fragmentAtomIds,
        widthOf,
      );
      arrow = _arrowTarget(result, id, widthOf);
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
      if (text.onArrow == arrow.$1) continue;
      attached = text.writtenOn(arrow.$1);
    } else {
      if (text.captionOf == null &&
          text.onArrow == null &&
          text.onBracket == null) {
        continue;
      }
      attached = text.captioning(null);
    }
    result = result.replaceText(id, attached);
  }
  return result;
}

/// [document] after a change from [before], with captions whose atom is
/// gone given another atom of their structure in [before], and deleted
/// along with their structure when none of it is left, and texts on
/// arrows or at brackets deleted with them. Texts naming an atom, arrow or
/// bracket [before] didn't have either, as a damaged file might, are freed.
Document withLiveAttachedTexts(Document before, Document document) {
  var result = document;
  final molecule = document.molecule;
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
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
    final atomId = text.captionOf;
    if (atomId == null || molecule.atoms.containsKey(atomId)) continue;
    if (!before.molecule.atoms.containsKey(atomId)) {
      result = result.replaceText(id, text.captioning(null));
      continue;
    }
    final left = structureOf(
      before.molecule,
      atomId,
    ).where(molecule.atoms.containsKey);
    result = left.isEmpty
        ? result.removeText(id)
        : result.replaceText(id, text.captioning(left.reduce(math.min)));
  }
  return result;
}

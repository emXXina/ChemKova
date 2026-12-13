// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'attached_texts.dart';
import 'coefficients.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'joined_items.dart';
import 'label_metrics.dart';

/// ACS settings don't size brackets, so these follow ChemDraw's look.
abstract final class BracketLayout {
  /// From the box of what a bracket encloses, with labels, to the inner
  /// end of its brackets.
  static const gap = 0.25 * AcsStyle.bondLength;

  /// How far brackets reach above and below what they enclose.
  static const overhang = 0.25 * AcsStyle.bondLength;

  /// How far each bracket reaches across: a square one's ends, a round
  /// one's bulge and a curly one's ends and point.
  static const depth = 0.25 * AcsStyle.bondLength;

  /// From the right bracket to the texts at its corners.
  static const textGap = 0.1 * AcsStyle.bondLength;

  /// How far from a corner of the right bracket a text still attaches.
  static const reach = AcsStyle.bondLength;

  /// The band behind a bracket's lines for highlighting and grabbing it.
  static const bandWidth = AcsStyle.lineWidth + 2 * HighlightLayout.padding;
}

typedef BracketItems = ({Set<int> atoms, Set<int> texts, Set<int> arrows});

/// The double dagger at a bracket's top corner that marks what it encloses
/// as a transition state.
const transitionStateMark = '‡';

/// The text at bracket [bracketId] that marks it as a transition state,
/// [transitionStateMark] alone, or null.
int? transitionStateMarkOf(Document document, int bracketId) {
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.onBracket == bracketId &&
        text.text.trim() == transitionStateMark) {
      return id;
    }
  }
  return null;
}

final _charge = RegExp(r'^([0-9]*)([+\-−])$');

/// The charge [text] says at a bracket's corner, as −, 2− or 3+ do, or
/// null when it's something else. A sign alone is a charge there, where
/// elsewhere it's a reaction plus or minus.
int? bracketChargeOf(TextItem text) {
  if (text.runs.length != 1) return null;
  final run = text.runs.single;
  if (run.script == TextScript.subscript) return null;
  final match = _charge.firstMatch(run.text.trim());
  if (match == null) return null;
  final count = match[1]!.isEmpty ? 1 : int.tryParse(match[1]!);
  if (count == null || count == 0) return null;
  return match[2] == '+' ? count : -count;
}

/// The runs of [charge] at a bracket's corner, on the line, as the charge
/// of a complex ion is written: +, 2+, − or 2−.
List<TextRun> bracketChargeRuns(int charge) => [
  TextRun('${charge.abs() == 1 ? '' : charge.abs()}${charge > 0 ? '+' : '−'}'),
];

/// The text at bracket [bracketId] that says the charge of what it
/// encloses, with that charge, or null.
(int, int)? bracketChargeTextOf(Document document, int bracketId) {
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.onBracket != bracketId) continue;
    if (bracketChargeOf(text) case final charge?) return (id, charge);
  }
  return null;
}

/// Whether [text] is a charge on the line at a bracket's corner, whose
/// sign is drawn as an atom's charge is rather than as a character.
bool isChargeAtBracket(TextItem text) =>
    text.onBracket != null &&
    text.runs.length == 1 &&
    text.runs.single.script == TextScript.normal &&
    !text.runs.single.smallCaps &&
    bracketChargeOf(text) != null;

/// What bracket [bracketId] encloses in [document]: the whole structures of
/// its atoms, or only those atoms, and its texts and arrows still there,
/// leaving out texts at its own corners.
BracketItems bracketItems(Document document, int bracketId) {
  final bracket = document.brackets[bracketId]!;
  final molecule = document.molecule;
  final atoms = <int>{};
  for (final id in bracket.atoms) {
    if (!molecule.atoms.containsKey(id) || atoms.contains(id)) continue;
    if (bracket.wholeStructures) {
      atoms.addAll(structureOf(molecule, id));
    } else {
      atoms.add(id);
    }
  }
  return (
    atoms: atoms,
    texts: {
      for (final id in bracket.texts)
        if (document.texts[id] case final text?
            when text.onBracket != bracketId)
          id,
    },
    arrows: {
      for (final id in bracket.arrows)
        if (document.arrows.containsKey(id)) id,
    },
  );
}

/// The box on the page around what bracket [bracketId] encloses, with
/// labels, or null when nothing of it is left.
Box? bracketedBox(Document document, int bracketId, LabelMetrics metrics) {
  final items = bracketItems(document, bracketId);
  final boxes = [
    if (items.atoms.isNotEmpty)
      structureBox(document.molecule, items.atoms, metrics),
    for (final id in items.texts)
      _boxOf(metrics.textBox(id, document.texts[id]!)),
    for (final id in items.arrows) _boxOf(arrowBounds(document.arrows[id]!)),
  ];
  if (boxes.isEmpty) return null;
  return boxes.reduce(_boxUnion);
}

Box _boxUnion(Box a, Box b) => (
  topLeft: Point2(
    math.min(a.topLeft.x, b.topLeft.x),
    math.min(a.topLeft.y, b.topLeft.y),
  ),
  bottomRight: Point2(
    math.max(a.bottomRight.x, b.bottomRight.x),
    math.max(a.bottomRight.y, b.bottomRight.y),
  ),
);

/// The frames of the brackets around [atoms], with the boxes of the texts
/// at their corners, such as a complex ion's charge or a repeating unit's
/// n. Only brackets whose atoms all lie in [atoms] count, so the brackets
/// around several structures, as around resonance forms, follow none of
/// them alone.
List<Box> bracketBoxesAround(
  Document document,
  Set<int> atoms,
  LabelMetrics metrics,
) {
  final boxes = <Box>[];
  for (final id in document.brackets.keys) {
    final enclosed = bracketItems(document, id).atoms;
    if (enclosed.isEmpty || !atoms.containsAll(enclosed)) continue;
    boxes.addAll(_frameWithTexts(document, id, metrics));
  }
  return boxes;
}

/// Bracket [id]'s frame with the boxes of the texts at its corners, or
/// nothing when it encloses nothing.
List<Box> _frameWithTexts(Document document, int id, LabelMetrics metrics) {
  final frame = bracketFrame(document, id, metrics);
  if (frame == null) return const [];
  return [
    frame,
    for (final MapEntry(key: textId, value: text) in document.texts.entries)
      if (text.onBracket == id) _boxOf(metrics.textBox(textId, text)),
  ];
}

/// The frames, with the texts at their corners, of the brackets that
/// enclose all of [atoms] and [texts] together with other items, such as
/// a brace around resonance forms, which an arrow or a plus going from
/// them along [d], a unit vector, from [from] leaves: the way doesn't
/// meet the box of anything else they enclose, and they enclose none of
/// [apartAtoms] and [apartTexts], what the arrow's other end joins. So an
/// arrow from outside the brace stops short of it rather than of the first
/// form inside, while one between the forms inside keeps clear of each
/// form alone. Brackets around [atoms] alone are part of their structure
/// already ([bracketBoxesAround]), while ones around a text alone count.
List<Box> bracketBoxesApart(
  Document document,
  Set<int> atoms,
  Set<int> texts,
  Point2 from,
  Point2 d,
  LabelMetrics metrics, {
  Set<int> apartAtoms = const {},
  Set<int> apartTexts = const {},
}) {
  if (atoms.isEmpty && texts.isEmpty) return const [];
  final molecule = document.molecule;
  final boxes = <Box>[];
  for (final id in document.brackets.keys) {
    final enclosed = bracketItems(document, id);
    if (!enclosed.atoms.containsAll(atoms) ||
        !enclosed.texts.containsAll(texts) ||
        apartAtoms.any(enclosed.atoms.contains) ||
        apartTexts.any(enclosed.texts.contains)) {
      continue;
    }
    final others = <Box>[
      for (final textId in enclosed.texts.difference(texts))
        _boxOf(metrics.textBox(textId, document.texts[textId]!)),
    ];
    final seen = {...atoms};
    for (final atomId in enclosed.atoms) {
      if (seen.contains(atomId)) continue;
      final structure = structureOf(
        molecule,
        atomId,
      ).where(enclosed.atoms.contains).toSet();
      seen.addAll(structure);
      others.add(structureBox(molecule, structure, metrics));
    }
    if ((others.isEmpty && atoms.isNotEmpty) ||
        others.any((box) => _ahead(box, from, d))) {
      continue;
    }
    boxes.addAll(_frameWithTexts(document, id, metrics));
  }
  return boxes;
}

/// Whether a line from [from] in direction [d], a unit vector, meets [box].
bool _ahead(Box box, Point2 from, Point2 d) {
  var near = 0.0;
  var far = double.infinity;
  for (final (start, low, high, step) in [
    (from.x, box.topLeft.x, box.bottomRight.x, d.x),
    (from.y, box.topLeft.y, box.bottomRight.y, d.y),
  ]) {
    if (step.abs() < 1e-9) {
      if (start < low || start > high) return false;
      continue;
    }
    final (a, b) = ((low - start) / step, (high - start) / step);
    near = math.max(near, math.min(a, b));
    far = math.min(far, math.max(a, b));
  }
  return far >= near;
}

/// The box around [atoms] with their labels and charges
/// ([structureBox]), the brackets around them with the texts at their
/// corners ([bracketBoxesAround]), so gaps and captions measure from the
/// brackets rather than reaching into them, and, unless
/// [withCoefficients] is false, their coefficients, as the 2 of 2 H₂O.
Box structureBounds(
  Document document,
  Set<int> atoms,
  LabelMetrics metrics, {
  bool withCoefficients = true,
}) {
  var box = structureBox(document.molecule, atoms, metrics);
  for (final frame in bracketBoxesAround(document, atoms, metrics)) {
    box = _boxUnion(box, frame);
  }
  if (withCoefficients) {
    for (final id in coefficientsOf(document, atoms)) {
      box = _boxUnion(box, _boxOf(metrics.textBox(id, document.texts[id]!)));
    }
  }
  return box;
}

Box _boxOf((Point2, Point2) bounds) =>
    (topLeft: bounds.$1, bottomRight: bounds.$2);

/// The box on the page from the outside of bracket [bracketId]'s left
/// bracket to the outside of its right one, or null when it encloses
/// nothing.
Box? bracketFrame(Document document, int bracketId, LabelMetrics metrics) {
  final box = bracketedBox(document, bracketId, metrics);
  if (box == null) return null;
  const across = BracketLayout.gap + BracketLayout.depth;
  return (
    topLeft: box.topLeft - const Point2(across, BracketLayout.overhang),
    bottomRight: box.bottomRight + const Point2(across, BracketLayout.overhang),
  );
}

/// How far down the page the points of bracket [bracketId]'s braces
/// are: the middle of what it encloses by its letters, without charges
/// and subscripts' drop and with a text as its first line, which is where
/// arrows and pluses run ([structureItem]), so an arrow to or from a brace
/// around a row of resonance forms meets its point even when a charge
/// above one form makes the brace reach higher. Null when it encloses
/// nothing.
double? bracePoint(Document document, int bracketId, LabelMetrics metrics) {
  final items = bracketItems(document, bracketId);
  final boxes = [
    if (items.atoms.isNotEmpty)
      structureBox(
        document.molecule,
        items.atoms,
        metrics,
        withCharges: false,
        withSubscripts: false,
      ),
    for (final id in items.texts)
      _boxOf(textRowBox(id, document.texts[id]!, metrics)),
    for (final id in items.arrows) _boxOf(arrowBounds(document.arrows[id]!)),
  ];
  if (boxes.isEmpty) return null;
  final box = boxes.reduce(_boxUnion);
  return (box.topLeft.y + box.bottomRight.y) / 2;
}

/// The lines of bracket [bracketId] in [document], or nothing when it
/// encloses nothing.
List<LineOp> _opsOf(Document document, int bracketId, LabelMetrics metrics) {
  final frame = bracketFrame(document, bracketId, metrics);
  if (frame == null) return const [];
  return bracketOps(
    document.brackets[bracketId]!.kind,
    frame,
    point: bracePoint(document, bracketId, metrics),
  );
}

/// The lines of a pair of brackets of [kind] whose outsides are [frame]'s
/// left and right edges. Braces point outwards at [point] down the page,
/// kept far enough from their ends for their curls, or at their middle.
/// Curves are drawn as short straight pieces, which round caps join
/// smoothly, as for wavy bonds.
List<LineOp> bracketOps(BracketKind kind, Box frame, {double? point}) {
  final left = _leftBracket(kind, frame, point);
  final mirror = frame.topLeft.x + frame.bottomRight.x;
  return [
    for (final points in [
      left,
      [for (final point in left) Point2(mirror - point.x, point.y)],
    ])
      for (var i = 0; i + 1 < points.length; i++)
        if (points[i].distanceTo(points[i + 1]) > 1e-9)
          LineOp(points[i], points[i + 1]),
  ];
}

/// The left bracket as a line through points, from its top end down.
List<Point2> _leftBracket(BracketKind kind, Box frame, double? point) {
  final x = frame.topLeft.x;
  final top = frame.topLeft.y;
  final bottom = frame.bottomRight.y;
  final height = bottom - top;
  const depth = BracketLayout.depth;
  switch (kind) {
    case BracketKind.square:
      return [
        Point2(x + depth, top),
        Point2(x, top),
        Point2(x, bottom),
        Point2(x + depth, bottom),
      ];
    case BracketKind.round:
      // The arc of a circle through both ends and the middle of the bulge.
      final half = height / 2;
      final radius = (half * half + depth * depth) / (2 * depth);
      final centre = Point2(x + radius, top + half);
      final sweep = math.asin(half / radius);
      const pieces = 24;
      return [
        for (var i = 0; i <= pieces; i++)
          centre + unitAt(math.pi + sweep - 2 * sweep * i / pieces) * radius,
      ];
    case BracketKind.curly:
      // Quarter circles curl the ends inwards and point the middle out,
      // smaller for a short brace, so they fit its height.
      final r = math.min(depth / 2, height / 4);
      final spine = x + depth / 2;
      final middle = (point ?? top + height / 2).clamp(
        top + 2 * r,
        bottom - 2 * r,
      );
      const pieces = 8;
      List<Point2> quarter(Point2 centre, double from, double to) => [
        for (var i = 0; i <= pieces; i++)
          centre + unitAt(from + (to - from) * i / pieces) * r,
      ];
      return [
        ...quarter(Point2(spine + r, top + r), -math.pi / 2, -math.pi),
        ...quarter(Point2(spine - r, middle - r), 0, math.pi / 2),
        ...quarter(Point2(spine - r, middle + r), -math.pi / 2, 0),
        ...quarter(Point2(spine + r, bottom - r), math.pi, math.pi / 2),
      ];
  }
}

/// The lines of every bracket in [document].
List<LineOp> renderBrackets(Document document, LabelMetrics metrics) => [
  for (final id in document.brackets.keys) ..._opsOf(document, id, metrics),
];

/// Bands behind bracket [bracketId]'s lines, for highlighting it.
List<BondHighlightOp> bracketHighlight(
  Document document,
  int bracketId,
  LabelMetrics metrics,
) => [
  for (final line in _opsOf(document, bracketId, metrics))
    BondHighlightOp(line.from, line.to, BracketLayout.bandWidth),
];

/// The bracket whose lines are under [pagePosition], or null. The one
/// drawn last wins where brackets overlap.
int? bracketUnder(
  Document document,
  Point2 pagePosition,
  LabelMetrics metrics,
) {
  for (final id in document.brackets.keys.toList().reversed) {
    for (final line in _opsOf(document, id, metrics)) {
      if (distanceToSegment(pagePosition, line.from, line.to) <=
          BracketLayout.bandWidth / 2) {
        return id;
      }
    }
  }
  return null;
}

/// The bracket a text whose box has its middle at [centre] would stand at,
/// or null: the one with a corner of its right bracket within
/// [BracketLayout.reach] of the text's box, to the right of the bracket's
/// middle. The nearest corner wins.
int? bracketTarget(
  Document document,
  Point2 centre,
  Point2 half,
  LabelMetrics metrics,
) {
  int? nearest;
  var nearestDistance = double.infinity;
  for (final id in document.brackets.keys) {
    final frame = bracketFrame(document, id, metrics);
    if (frame == null) continue;
    final right = frame.bottomRight.x;
    final middle = (frame.topLeft.x + right) / 2;
    if (centre.x <= middle) continue;
    final dx = math.max(0.0, (centre.x - right).abs() - half.x);
    for (final y in [frame.topLeft.y, frame.bottomRight.y]) {
      final dy = math.max(0.0, (centre.y - y).abs() - half.y);
      final distance = math.sqrt(dx * dx + dy * dy);
      if (distance <= BracketLayout.reach && distance < nearestDistance) {
        nearest = id;
        nearestDistance = distance;
      }
    }
  }
  return nearest;
}

/// [document] with every text at a bracket beside the top or bottom end of
/// its right bracket, whichever it's nearer, [BracketLayout.textGap] from
/// it and centred on that end's height, as a charge or the n of a
/// repeating unit is written. Texts at one corner stand in a row away
/// from the bracket, [BracketLayout.textGap] apart, as the ‡ and the
/// charge of a charged transition state do.
Document laidOutBracketTexts(Document document, LabelMetrics metrics) {
  final byCorner = <(int, bool), List<int>>{};
  final frames = <int, Box>{};
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final bracketId = text.onBracket;
    if (bracketId == null || !document.brackets.containsKey(bracketId)) {
      continue;
    }
    final frame = frames[bracketId] ??= bracketFrame(
      document,
      bracketId,
      metrics,
    )!;
    final (topLeft, bottomRight) = metrics.textBox(id, text);
    final centreY = (topLeft.y + bottomRight.y) / 2;
    final atTop = centreY < (frame.topLeft.y + frame.bottomRight.y) / 2;
    (byCorner[(bracketId, atTop)] ??= []).add(id);
  }
  var result = document;
  for (final MapEntry(key: (bracketId, atTop), value: ids)
      in byCorner.entries) {
    final frame = frames[bracketId]!;
    double centreXOf(int id) {
      final (topLeft, bottomRight) = metrics.textBox(id, document.texts[id]!);
      return (topLeft.x + bottomRight.x) / 2;
    }

    // In the order they stand in, so one dropped after the ‡ stays there.
    ids.sort((a, b) {
      final order = centreXOf(a).compareTo(centreXOf(b));
      return order != 0 ? order : a.compareTo(b);
    });
    final y = atTop ? frame.topLeft.y : frame.bottomRight.y;
    var x = frame.bottomRight.x + BracketLayout.textGap;
    for (final id in ids) {
      final text = document.texts[id]!;
      final (topLeft, bottomRight) = metrics.textBox(id, text);
      final shift = Point2(
        x - topLeft.x,
        y - (topLeft.y + bottomRight.y) / 2,
      );
      x += bottomRight.x - topLeft.x + BracketLayout.textGap;
      if (shift.length < 1e-6) continue;
      final position = modelToPage(text.position) + shift;
      result = result.replaceText(id, text.movedTo(pageToModel(position)));
    }
  }
  return result;
}

/// [document] without ids of deleted items in its brackets, so an atom
/// that gets a deleted one's id isn't enclosed, and without brackets left
/// enclosing nothing. The document itself when that's all of them.
Document withLiveBrackets(Document document) {
  var result = document;
  for (final MapEntry(key: id, value: bracket) in document.brackets.entries) {
    final items = bracketItems(document, id);
    if (items.atoms.isEmpty && items.texts.isEmpty && items.arrows.isEmpty) {
      result = result.removeBracket(id);
      continue;
    }
    final atoms = {
      for (final atomId in bracket.atoms)
        if (document.molecule.atoms.containsKey(atomId)) atomId,
    };
    if (atoms.length == bracket.atoms.length &&
        items.texts.length == bracket.texts.length &&
        items.arrows.length == bracket.arrows.length) {
      continue;
    }
    result = result.replaceBracket(
      id,
      bracket.copyWith(
        atoms: atoms,
        texts: items.texts,
        arrows: items.arrows,
      ),
    );
  }
  return result;
}

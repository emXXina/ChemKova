// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'atom_label.dart';
import 'brackets.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'legend.dart';
import 'ring_template.dart';
import 'warnings.dart';

/// Roughly half a capital letter's height plus the ACS margin, so bonds stop
/// short of atom labels.
const _labelClearance = AcsStyle.fontSize * 0.36 + AcsStyle.marginWidth;

/// [editedAtomId] leaves out that atom's label and charge, because a preview
/// of the label being typed is drawn instead, and its warnings, whose
/// highlights would fit the old label rather than the preview.
/// [circledCharges] draws charges in circles. [widthOf] measures labels,
/// which links in a chain, such as CO₂, start their onward bond after.
/// [quietAtomIds] leave out those atoms' warnings, such as while they're
/// selected, as the selection's highlight would be hidden behind them.
List<DrawOp> renderMolecule(
  Molecule molecule, {
  int? editedAtomId,
  Set<int> quietAtomIds = const {},
  bool circledCharges = false,
  SpanWidth widthOf = estimateSpanWidth,
}) {
  final positions = {
    for (final MapEntry(:key, :value) in molecule.atoms.entries)
      key: modelToPage(value.position),
  };
  final labelled = {
    for (final id in molecule.atoms.keys)
      if (_needsLabel(molecule, id)) id,
  };
  return [
    for (final warning in findWarnings(molecule))
      if (warning.atomId != editedAtomId &&
          !quietAtomIds.contains(warning.atomId))
        if (warning.bondIds.isEmpty)
          ValenceWarningOp(atomFrame(molecule, warning.atomId!))
        else
          for (final bondId in warning.bondIds)
            _bondWarning(molecule, bondId, widthOf),
    for (final ops in _bondsWithGaps(
      molecule,
      positions,
      labelled,
      widthOf,
    ).values)
      ...ops,
    for (final id in molecule.atoms.keys) ...?attachmentMark(molecule, id),
    for (final id in labelled)
      if (id != editedAtomId) ...[
        atomLabel(molecule, id)!,
        ?stackedHydrogens(molecule, id),
      ],
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      if (atom.charge != 0 && id != editedAtomId)
        chargeOf(
          molecule,
          id,
          atomLabel(molecule, id),
          circled: circledCharges,
        )!,
  ];
}

/// [document]'s molecule, as [renderMolecule] draws it, with its arrows and
/// texts on top. [editedTextId] leaves out that text, because a preview of it is
/// drawn instead while it's typed. [quietAtomIds] and [quietTextIds] leave
/// out those items' warnings, as [renderMolecule]'s.
List<DrawOp> renderDocument(
  Document document, {
  int? editedAtomId,
  int? editedTextId,
  Set<int> quietAtomIds = const {},
  Set<int> quietTextIds = const {},
  bool circledCharges = false,
  SpanWidth widthOf = estimateSpanWidth,
}) => [
  for (final warning in legendWarnings(document, widthOf))
    if (warning.textId case final textId?
        when textId != editedTextId && !quietTextIds.contains(textId))
      TextWarningOp(renderText(textId, document.texts[textId]!))
    else if (warning.textId == null &&
        warning.atomId != editedAtomId &&
        !quietAtomIds.contains(warning.atomId))
      ValenceWarningOp(atomFrame(document.molecule, warning.atomId!)),
  ...renderMolecule(
    document.molecule,
    editedAtomId: editedAtomId,
    quietAtomIds: quietAtomIds,
    circledCharges: circledCharges,
    widthOf: widthOf,
  ),
  for (final arrow in document.arrows.values) ...arrowOps(arrow),
  ...renderBrackets(document, widthOf),
  for (final MapEntry(key: id, value: text) in document.texts.entries)
    if (id != editedTextId) renderText(id, text),
];

/// [text]'s runs split into lines at their line breaks, as [TextOp] spans.
/// Windows line breaks count as one, as text fields show them.
TextOp renderText(int? id, TextItem text) {
  final lines = <List<LabelSpan>>[[]];
  for (final run in text.runs) {
    for (final (i, part) in run.text.split(_lineBreak).indexed) {
      if (i > 0) lines.add([]);
      if (part.isEmpty) continue;
      lines.last.add(
        LabelSpan(
          part,
          subscript: run.script == TextScript.subscript,
          raised: run.script == TextScript.superscript,
          bold: run.bold,
        ),
      );
    }
  }
  return TextOp(id, modelToPage(text.position), lines);
}

final _lineBreak = RegExp('\r\n|\r|\n');

/// The charge of [atomId] beside [label], or null if it has none. The label
/// is passed in, so a preview of a label can carry the charge along.
ChargeOp? chargeOf(
  Molecule molecule,
  int atomId,
  LabelOp? label, {
  bool circled = false,
}) {
  final atom = molecule.atoms[atomId]!;
  if (atom.charge == 0) return null;
  final anchor = modelToPage(atom.position);
  final angle = atom.chargeAngle;
  return ChargeOp(
    atomId: atomId,
    anchor: anchor,
    label: label,
    charge: atom.charge,
    // Degrees counterclockwise with y up, radians clockwise with y down.
    direction: angle == null ? null : -angle * math.pi / 180,
    bonds: [
      for (final bondId in molecule.bondIdsOf(atomId))
        ?_obstacle(molecule, atomId, bondId, anchor),
    ],
    circled: circled,
  );
}

ChargeObstacle? _obstacle(
  Molecule molecule,
  int atomId,
  int bondId,
  Point2 anchor,
) {
  final bond = molecule.bonds[bondId]!;
  final other = modelToPage(molecule.atoms[bond.otherAtom(atomId)]!.position);
  if (other.distanceTo(anchor) == 0) return null;
  const halfLine = AcsStyle.lineWidth / 2;
  final halfWidth = switch (bond) {
    Bond(order: BondOrder.double) => AcsStyle.bondSpacing + halfLine,
    Bond(order: BondOrder.triple) => AcsStyle.bondSpacing + halfLine,
    Bond(
      stereo: BondStereo.wedge ||
          BondStereo.hash ||
          BondStereo.unwedgedHash ||
          BondStereo.wavy ||
          BondStereo.bold ||
          BondStereo.perspective,
    ) =>
      AcsStyle.boldWidth / 2,
    _ => halfLine,
  };
  return (direction: (other - anchor).angle, halfWidth: halfWidth);
}

/// The same frame as a warning's, so both mark an atom alike.
AtomHighlightOp atomHighlight(Molecule molecule, int atomId) =>
    AtomHighlightOp(atomFrame(molecule, atomId));

/// What an atom's highlights surround: its label as drawn, with hydrogens
/// above or below it.
AtomFrame atomFrame(Molecule molecule, int atomId) => AtomFrame(
  modelToPage(molecule.atoms[atomId]!.position),
  atomLabel(molecule, atomId),
  hydrogens: atomLabel(molecule, atomId) == null
      ? null
      : stackedHydrogens(molecule, atomId),
);

/// Inside the ring's bonds, shrunk towards its middle so it doesn't cover
/// them and reads as the ring's inside rather than one of its bonds.
RingHighlightOp ringHighlight(Molecule molecule, List<int> ring) {
  final corners = [
    for (final id in ring) modelToPage(molecule.atoms[id]!.position),
  ];
  var x = 0.0;
  var y = 0.0;
  for (final corner in corners) {
    x += corner.x;
    y += corner.y;
  }
  final centre = Point2(x / corners.length, y / corners.length);
  return RingHighlightOp([
    for (final corner in corners) centre + (corner - centre) * _ringInset,
  ]);
}

const _ringInset = 0.75;

/// Its ends, which reach half the width past the atoms, stay clear of
/// labels.
const _bondHighlightWidth = HighlightLayout.bandWidth;

BondHighlightOp bondHighlight(
  Molecule molecule,
  int bondId, {
  SpanWidth widthOf = estimateSpanWidth,
}) {
  final (from, to) = _band(molecule, bondId, widthOf);
  return BondHighlightOp(from, to, _bondHighlightWidth);
}

BondWarningOp _bondWarning(Molecule molecule, int bondId, SpanWidth widthOf) {
  final (from, to) = _band(molecule, bondId, widthOf);
  return BondWarningOp(from, to, _bondHighlightWidth);
}

/// Where a bond's highlight goes: along the bond, stopping short of labels.
(Point2, Point2) _band(Molecule molecule, int bondId, SpanWidth widthOf) {
  final bond = molecule.bonds[bondId]!;
  final ends = _endsOf(molecule, bondId, {
    for (final id in [bond.begin, bond.end])
      id: modelToPage(molecule.atoms[id]!.position),
  }, widthOf);
  var from = ends[bond.begin]!;
  var to = ends[bond.end]!;
  if (from.distanceTo(to) > 0) {
    final direction = (to - from).unit;
    const clearance = _labelClearance + _bondHighlightWidth / 2;
    if (_needsLabel(molecule, bond.begin)) from = from + direction * clearance;
    if (_needsLabel(molecule, bond.end)) to = to - direction * clearance;
  }
  return (from, to);
}

/// Where bond [bondId] is drawn between, before it stops short of labels:
/// its atoms, or the far letter of a label it leaves from, such as a link's
/// onward bond, so a band along it, such as the selection's, follows the
/// bond as drawn.
(Point2, Point2) bondEnds(
  Molecule molecule,
  int bondId,
  SpanWidth widthOf,
) {
  final bond = molecule.bonds[bondId]!;
  final ends = _endsOf(molecule, bondId, {
    for (final id in [bond.begin, bond.end])
      id: modelToPage(molecule.atoms[id]!.position),
  }, widthOf);
  return (ends[bond.begin]!, ends[bond.end]!);
}

/// [positions], with the end of a link in a chain, such as CO₂, moved to
/// its label's far letter for the bond it passes on, as in ChemDraw, so the
/// bond doesn't cross the label's other letters, and other labelled ends
/// moved out to where the bond leaves the label's box.
Map<int, Point2> _endsOf(
  Molecule molecule,
  int bondId,
  Map<int, Point2> positions,
  SpanWidth widthOf,
) {
  final bond = molecule.bonds[bondId]!;
  final ends = {...positions};
  for (final atomId in [bond.begin, bond.end]) {
    if (!_needsLabel(molecule, atomId)) continue;
    final at = positions[atomId]!;
    final other = positions[bond.otherAtom(atomId)]!;
    if (farBond(molecule, atomId) == bondId) {
      final offset = _farLetterOffset(molecule, atomId, widthOf);
      // From the far letter while the bond still goes on past it.
      if ((other.x - at.x - offset) * offset.sign > _labelClearance) {
        ends[atomId] = Point2(at.x + offset, at.y);
        continue;
      }
    }
    // Otherwise from where it leaves the label's box, or for other bonds
    // its letters with the margin, where that's further than the usual
    // clearance, which then starts from there.
    final exit = farBond(molecule, atomId) == bondId
        ? _boxExit(molecule, atomId, at, other, widthOf)
        : _labelExit(molecule, atomId, at, other, widthOf);
    if (exit <= _labelClearance) continue;
    final direction = (other - at).unit;
    ends[atomId] = at + direction * (exit - _labelClearance);
  }
  return ends;
}

/// How far from [at] towards [other] a line leaves the box around
/// [atomId]'s label, with the ACS margin around its letters.
double _boxExit(
  Molecule molecule,
  int atomId,
  Point2 at,
  Point2 other,
  SpanWidth widthOf,
) {
  final label = fullLabel(molecule, atomId);
  double widthOfAll(Iterable<LabelSpan> spans) =>
      spans.fold(0.0, (sum, span) => sum + widthOf(span));
  const margin = AcsStyle.marginWidth;
  final left =
      at.x - widthOfAll(label.beforeLead) - widthOf(label.lead) / 2 - margin;
  final right = left + widthOfAll(label.spans) + 2 * margin;
  const halfCap = LabelLayout.capHeight * AcsStyle.fontSize / 2;
  final drop = label.spans.any((span) => span.subscript)
      ? LabelLayout.subscriptDrop * AcsStyle.fontSize
      : 0.0;
  final top = at.y - halfCap - margin;
  final bottom = at.y + halfCap + drop + margin;
  final direction = (other - at).unit;
  var exit = double.infinity;
  if (direction.x > 0) exit = math.min(exit, (right - at.x) / direction.x);
  if (direction.x < 0) exit = math.min(exit, (left - at.x) / direction.x);
  if (direction.y > 0) exit = math.min(exit, (bottom - at.y) / direction.y);
  if (direction.y < 0) exit = math.min(exit, (top - at.y) / direction.y);
  return math.min(exit, at.distanceTo(other));
}

/// How far from [at] towards [other] a bond leaving [atomId] must start to
/// keep the ACS margin from its label's letters: [_labelClearance] around a
/// single letter on the atom, which is about round, and the margin around
/// each other letter's box, such as the l of Cl, which a slanted bond
/// would otherwise nearly touch. Small letters without ascenders are
/// only as tall as an x.
double _labelExit(
  Molecule molecule,
  int atomId,
  Point2 at,
  Point2 other,
  SpanWidth widthOf,
) {
  // Without hydrogens stacked above or below, which bonds keep clear of.
  final label = drawnLabel(molecule, atomId);
  const fontSize = AcsStyle.fontSize;
  final baseline = at.y + LabelLayout.capHeight * fontSize / 2;
  final length = at.distanceTo(other);
  if (length == 0) return 0;
  final direction = (other - at) * (1 / length);
  var exit = _labelClearance;
  var x =
      at.x -
      label.beforeLead.fold(0.0, (sum, span) => sum + widthOf(span)) -
      widthOf(label.lead) / 2;
  for (final (index, span) in label.spans.indexed) {
    if (index == label.leadIndex && span.text.length == 1) {
      x += widthOf(span);
      continue;
    }
    final scale = span.subscript ? LabelLayout.subscriptScale : 1.0;
    final line = span.subscript
        ? baseline + LabelLayout.subscriptDrop * fontSize
        : baseline;
    for (final character in span.text.split('')) {
      final width = widthOf(span.withText(character));
      final height = _xHeightLetters.contains(character)
          ? _xHeight
          : LabelLayout.capHeight;
      final depth = _descenders.contains(character) ? _descent : 0.0;
      exit = math.max(
        exit,
        _farExit(at, direction, length, (
          x,
          line - height * scale * fontSize,
          x + width,
          line + depth * scale * fontSize,
        )),
      );
      x += width;
    }
  }
  return math.min(exit, length);
}

/// Arial's x-height and descent, as fractions of the font size, and the
/// small letters that reach only the one or also the other.
const _xHeight = 0.52;
const _descent = 0.21;
const _xHeightLetters = 'acegmnopqrsuvwxyz';
const _descenders = 'gjpqy';

/// The furthest point along a line from [at] in [direction], up to
/// [length], that's within the ACS margin of [box] (left, top, right,
/// bottom), or 0 if none is. The distance to a box is convex along a line,
/// so the points within the margin form one stretch, found by bisection.
double _farExit(
  Point2 at,
  Point2 direction,
  double length,
  (double, double, double, double) box,
) {
  final (left, top, right, bottom) = box;
  const margin = AcsStyle.marginWidth;
  double distance(double t) {
    final point = at + direction * t;
    final dx = math.max(0, math.max(left - point.x, point.x - right));
    final dy = math.max(0, math.max(top - point.y, point.y - bottom));
    return math.sqrt(dx * dx + dy * dy);
  }

  if (distance(length) <= margin) return length;
  var (low, high) = (0.0, length);
  for (var i = 0; i < 60; i++) {
    final a = low + (high - low) / 3;
    final b = high - (high - low) / 3;
    if (distance(a) <= distance(b)) {
      high = b;
    } else {
      low = a;
    }
  }
  var inside = (low + high) / 2;
  if (distance(inside) > margin) return 0;
  var outside = length;
  for (var i = 0; i < 40; i++) {
    final middle = (inside + outside) / 2;
    if (distance(middle) <= margin) {
      inside = middle;
    } else {
      outside = middle;
    }
  }
  return inside;
}

/// [onwardLabelOffset] in molfile units, for each atom, as
/// [expandAbbreviation] takes it.
double Function(int atomId) onwardOffsets(
  Molecule molecule,
  SpanWidth widthOf,
) => (atomId) =>
    pageToModel(Point2(onwardLabelOffset(molecule, atomId, widthOf), 0)).x;

/// How far, in points to the right, the far letter of a link in a chain,
/// such as the O of CO₂, lies from its atom, where its [onwardBond] starts,
/// or 0 for other atoms.
double onwardLabelOffset(Molecule molecule, int atomId, SpanWidth widthOf) =>
    onwardBond(molecule, atomId) == null
    ? 0
    : _farLetterOffset(molecule, atomId, widthOf);

/// How far, in points to the right, the far letter of [atomId]'s label
/// lies from the atom, where its [farBond] starts, or 0 without one.
double farLabelOffset(Molecule molecule, int atomId, SpanWidth widthOf) =>
    farBond(molecule, atomId) == null
    ? 0
    : _farLetterOffset(molecule, atomId, widthOf);

/// The bond that starts at the far letter of [atomId]'s label rather than
/// on the atom, so it doesn't cross the text: a link's [onwardBond], or for
/// other free text, such as COOH drawn with a second bond, the one that
/// goes off furthest past the label's end, unless it's so steep that it
/// clears the text anyway. Null for atoms without free text.
int? farBond(Molecule molecule, int atomId) {
  if (onwardBond(molecule, atomId) case final onward?) return onward;
  final atom = molecule.atoms[atomId]!;
  final bondIds = molecule.bondIdsOf(atomId);
  if (atom.alias == null || bondIds.length < 2) return null;
  final backwards = labelWrittenBackwards(molecule, atomId);
  int? far;
  var furthest = 0.6;
  for (final bondId in bondIds) {
    final other = molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!;
    final offset = other.position - atom.position;
    if (offset.length == 0) continue;
    final along = backwards ? -offset.unit.x : offset.unit.x;
    if (along > furthest) (far, furthest) = (bondId, along);
  }
  return far;
}

/// How far, in points to the right, the far letter of [atomId]'s label
/// lies from the atom, or 0 when the atom's own letter is the far one.
double _farLetterOffset(Molecule molecule, int atomId, SpanWidth widthOf) {
  final label = fullLabel(molecule, atomId);
  final characters = [
    for (final span in label.spans)
      for (final character in span.text.split(''))
        LabelSpan(character, subscript: span.subscript),
  ];
  final lead = label.beforeLead.fold(0, (sum, span) => sum + span.text.length);
  final leadLength = label.lead.text.length;
  final far = labelWrittenBackwards(molecule, atomId)
      ? characters.indexWhere((span) => !span.subscript)
      : characters.lastIndexWhere((span) => !span.subscript);
  if (far < 0 || (far >= lead && far < lead + leadLength)) return 0;
  double leftOf(int index) =>
      characters.take(index).fold(0.0, (sum, span) => sum + widthOf(span));
  final leadCentre = leftOf(lead) + widthOf(label.lead) / 2;
  return leftOf(far) + widthOf(characters[far]) / 2 - leadCentre;
}

/// Null for atoms drawn without a label, such as carbons with bonds.
LabelOp? atomLabel(Molecule molecule, int atomId) =>
    _needsLabel(molecule, atomId) ? drawnLabel(molecule, atomId) : null;

/// [fullLabel] as drawn: without the hydrogens where they go above or below
/// the symbol, drawn by [stackedHydrogens] instead.
LabelOp drawnLabel(Molecule molecule, int atomId) {
  final label = fullLabel(molecule, atomId);
  return _hydrogensBelow(molecule, atomId) == null
      ? label
      : LabelOp(label.anchor, [label.lead]);
}

/// The hydrogens of an atom whose bonds leave no room beside it, as for NH
/// in the middle of a chain, centred above or below its symbol, or null
/// where they go beside it.
LabelOp? stackedHydrogens(Molecule molecule, int atomId) {
  final below = _hydrogensBelow(molecule, atomId);
  if (below == null) return null;
  final count = molecule.hydrogenCount(atomId);
  final anchor = modelToPage(molecule.atoms[atomId]!.position);
  return LabelOp(
    Point2(anchor.x, anchor.y + (below ? 1 : -1) * AcsStyle.fontSize),
    [
      const LabelSpan('H'),
      if (count > 1) LabelSpan('$count', subscript: true),
    ],
  );
}

/// Whether an element's hydrogens go below its symbol rather than above,
/// or null where they go beside it: they need bonds going off to both
/// sides, and go below when the bonds rise, above otherwise.
bool? _hydrogensBelow(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  if (atom.alias != null || molecule.hydrogenCount(atomId) == 0) return null;
  var left = false;
  var right = false;
  var rise = 0.0;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final other = molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!;
    final offset = other.position - atom.position;
    if (offset.length == 0) continue;
    final unit = offset.unit;
    // Bonds steeper than this don't take the room beside the symbol.
    if (unit.x < -0.3) left = true;
    if (unit.x > 0.3) right = true;
    rise += unit.y;
  }
  if (!left || !right) return null;
  return rise > 0;
}

/// The label of any atom, including carbons that are normally drawn without
/// one, with the hydrogens it implies. [writtenCount] is a hydrogen count
/// typed into the label, shown even where labels leave it out, as the 1 of
/// BH1 or the 0 of NH0, so a label being typed looks as it's typed.
LabelOp fullLabel(Molecule molecule, int atomId, {int? writtenCount}) {
  final atom = molecule.atoms[atomId]!;
  final anchor = modelToPage(atom.position);
  if (atom.alias case final alias?) {
    return _aliasLabel(molecule, atomId, anchor, alias);
  }
  final count = writtenCount ?? molecule.hydrogenCount(atomId);
  final symbol = LabelSpan(atom.element.symbol);
  final hydrogens = [
    if (count > 0 || writtenCount != null) const LabelSpan('H'),
    if (count > 1 || writtenCount != null) LabelSpan('$count', subscript: true),
  ];
  return _hydrogensOnLeft(molecule, atomId)
      ? LabelOp(anchor, [...hydrogens, symbol], leadIndex: hydrogens.length)
      : LabelOp(anchor, [symbol, ...hydrogens]);
}

/// ACS style writes hydrogens on the side away from the bonds, as in
/// HO–CH₂ or H₃C–, so bonds don't run into them. Bonds straight up or down,
/// or balanced on both sides, leave them on the right, where they're read
/// after the symbol.
bool _hydrogensOnLeft(Molecule molecule, int atomId) {
  final position = molecule.atoms[atomId]!.position;
  var lean = 0.0;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final bond = molecule.bonds[bondId]!;
    final other = bond.begin == atomId ? bond.end : bond.begin;
    final offset = molecule.atoms[other]!.position - position;
    if (offset.length > 0) lean += offset.unit.x;
  }
  // Leaves out rounding noise from bonds drawn straight up or down.
  return lean > 1e-6;
}

/// Carbons with bonds go unlabelled unless something about them differs from
/// a plain carbon, so whatever the user set stays visible. A charge alone
/// doesn't count: it's drawn beside the bare vertex, as in ACS style.
bool _needsLabel(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  if (isAttachmentPoint(atom)) return molecule.bondIdsOf(atomId).isEmpty;
  return atom.alias != null ||
      atom.element.symbol != 'C' ||
      molecule.bondIdsOf(atomId).isEmpty ||
      atom.explicitHydrogens != null ||
      atom.isotope != null ||
      atom.radical != Radical.none;
}

/// Free text starts at its atom, as ChemDraw places it, or ends there when
/// the bonds go to the right, so it runs away from them: the first letter
/// sits on the atom, or the last one that isn't a subscript. Text with no
/// bonds stays centred. A group ChemKova knows is written the other way
/// round when its bonds go to the right, as OMe becomes MeO, so the atom
/// it's bonded through stays next to the bond, whichever way it was typed.
LabelOp _aliasLabel(
  Molecule molecule,
  int atomId,
  Point2 anchor,
  String alias,
) {
  if (findPlaceholder(alias) case final placeholder?) {
    return LabelOp(anchor, placeholderSpans(placeholder));
  }
  final atEnd = labelWrittenBackwards(molecule, atomId);
  final group = findAbbreviation(alias, charge: molecule.atoms[atomId]!.charge);
  final spans = _aliasSpans(switch (group) {
    null => alias,
    _ when atEnd => group.reversed,
    _ => group.name,
  });
  if (molecule.bondIdsOf(atomId).isEmpty) {
    return LabelOp(anchor, spans);
  }
  final characters = [
    for (final span in spans)
      for (final character in span.text.split(''))
        LabelSpan(character, subscript: span.subscript),
  ];
  final lead = atEnd
      ? group?.reversedLead ??
            characters.lastIndexWhere((span) => !span.subscript)
      : characters.indexWhere((span) => !span.subscript);
  if (lead < 0) return LabelOp(anchor, spans);
  // An element symbol, such as the Si of SiMe3, sits on the atom as a
  // whole. Other text has its first or last letter there, as in ChemDraw,
  // so a slanted bond leaves from that letter rather than passing over the
  // e of a centred Me. Ac, Pr, Ts and Ar are groups here, not elements.
  bool isLower(int i) =>
      i >= 0 &&
      i < characters.length &&
      !characters[i].subscript &&
      RegExp('[a-z]').hasMatch(characters[i].text);
  bool isUpper(int i) =>
      i >= 0 && i < characters.length && RegExp('[A-Z]').hasMatch(characters[i].text);
  var start = lead;
  var end = lead + 1;
  if (isLower(lead) && isUpper(lead - 1)) {
    start = lead - 1;
    while (isLower(start - 1) && isUpper(start - 2)) {
      start--;
    }
  }
  if (isUpper(start)) {
    while (isLower(end)) {
      end++;
    }
  }
  final symbol = [
    for (final c in characters.sublist(start, end)) c.text,
  ].join();
  if (end - start > 1 &&
      (ChemicalElement.tryParse(symbol) == null ||
          ambiguousLabels.containsKey(symbol))) {
    (start, end) = (lead, lead + 1);
  }
  final before = _joined(characters.take(start));
  final after = _joined(characters.skip(end));
  return LabelOp(anchor, [
    ...before,
    LabelSpan([for (final c in characters.sublist(start, end)) c.text].join()),
    ...after,
  ], leadIndex: before.length);
}

/// Neighbouring characters merged into spans again, where they're both
/// subscripts or both not.
List<LabelSpan> _joined(Iterable<LabelSpan> characters) {
  final spans = <LabelSpan>[];
  for (final character in characters) {
    if (spans.isNotEmpty && spans.last.subscript == character.subscript) {
      spans.last = LabelSpan(
        spans.last.text + character.text,
        subscript: character.subscript,
      );
    } else {
      spans.add(character);
    }
  }
  return spans;
}

final _digitsOrNot = RegExp(r'\d+|\D+');

/// Digits in free text are almost always counts, as in CF3 or (CH2)2, so
/// they're drawn as subscripts.
List<LabelSpan> _aliasSpans(String alias) => [
  for (final match in _digitsOrNot.allMatches(alias))
    LabelSpan(match[0]!, subscript: match[0]!.startsWith(RegExp(r'\d'))),
];

/// R groups as ACS style writes them, with numbers raised, as in R¹, since
/// a subscript would read as a count, and primes as ′ rather than the
/// apostrophes they're typed and kept as. The R sits on the atom.
List<LabelSpan> placeholderSpans(Placeholder placeholder) => [
  LabelSpan(switch (placeholder.kind) {
    PlaceholderKind.rGroup => 'R${'′' * placeholder.primes}',
    PlaceholderKind.halogen => 'X',
    PlaceholderKind.aryl => 'Ar',
  }),
  if (placeholder.number case final number?)
    LabelSpan('$number', raised: true),
];

/// Each bond's drawing, where bonds that cross leave a gap in the one behind,
/// the ACS margin width on either side of the one in front, as in ChemDraw,
/// so they read as passing over each other rather than meeting at an atom.
/// The bond later in [Molecule.bonds] is in front: the one drawn later,
/// unless Bring to Front or Move to Back changed that.
Map<int, List<DrawOp>> _bondsWithGaps(
  Molecule molecule,
  Map<int, Point2> positions,
  Set<int> labelled,
  SpanWidth widthOf,
) {
  final ends = {
    for (final id in molecule.bonds.keys)
      id: _endsOf(molecule, id, positions, widthOf),
  };
  final drawn = {
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      id: _bondLines(molecule, bond, ends[id]!, labelled),
  };
  final ids = molecule.bonds.keys.toList();
  for (var i = 0; i < ids.length; i++) {
    for (var j = i + 1; j < ids.length; j++) {
      if (!bondsCross(molecule, ids[i], ids[j])) continue;
      final front = molecule.bonds[ids[j]]!;
      drawn[ids[i]] = _cutAround(
        drawn[ids[i]]!,
        drawn[ids[j]]!,
        ends[ids[j]]![front.begin]!,
        ends[ids[j]]![front.end]!,
      );
    }
  }
  return drawn;
}

/// Whether bonds [a] and [b] cross on the page, each passing from one side of
/// the other to the other side. Bonds that share an atom meet there instead.
bool bondsCross(Molecule molecule, int a, int b) {
  final first = molecule.bonds[a]!;
  final second = molecule.bonds[b]!;
  if ({
    first.begin,
    first.end,
  }.intersection({second.begin, second.end}).isNotEmpty) {
    return false;
  }
  Point2 at(int atomId) => molecule.atoms[atomId]!.position;
  double side(Point2 from, Point2 to, Point2 point) =>
      (to - from).cross(point - from);
  final (a1, a2) = (at(first.begin), at(first.end));
  final (b1, b2) = (at(second.begin), at(second.end));
  return side(a1, a2, b1) * side(a1, a2, b2) < 0 &&
      side(b1, b2, a1) * side(b1, b2, a2) < 0;
}

/// [back] with the strip along [frontFrom]–[frontTo] that [front] covers cut
/// out of it, widened by the ACS margin on both sides. The strip runs along
/// the whole front bond, which only matters where the back bond crosses it.
List<DrawOp> _cutAround(
  List<DrawOp> back,
  List<DrawOp> front,
  Point2 frontFrom,
  Point2 frontTo,
) {
  final normal = (frontTo - frontFrom).unit.perpendicular;
  double across(Point2 point) => (point - frontFrom).dot(normal);
  var low = double.infinity;
  var high = double.negativeInfinity;
  void cover(double offset, double halfWidth) {
    low = math.min(low, offset - halfWidth);
    high = math.max(high, offset + halfWidth);
  }

  for (final op in front) {
    switch (op) {
      case LineOp(:final from, :final to, :final width):
        cover(across(from), width / 2);
        cover(across(to), width / 2);
      case PolygonOp(:final points):
        for (final point in points) {
          cover(across(point), 0);
        }
      default:
    }
  }
  if (low > high) return back;
  low -= AcsStyle.marginWidth;
  high += AcsStyle.marginWidth;
  return [
    for (final op in back)
      ...switch (op) {
        // Round caps reach half a line width past the ends.
        LineOp(:final from, :final to, :final width) => [
          for (final (keepBelow, limit) in [
            (true, low - width / 2),
            (false, high + width / 2),
          ])
            ?_clipLine(op, across(from), across(to), limit, keepBelow),
        ],
        PolygonOp(:final points) => [
          for (final (keepBelow, limit) in [(true, low), (false, high)])
            ?_clipPolygon(points, across, limit, keepBelow),
        ],
        _ => [op],
      },
  ];
}

/// The part of [line] on one side of [limit], given how far across its ends
/// are, or null if too little of it is left to show.
LineOp? _clipLine(
  LineOp line,
  double fromAcross,
  double toAcross,
  double limit,
  bool keepBelow,
) {
  bool kept(double value) => keepBelow ? value <= limit : value >= limit;
  final keepFrom = kept(fromAcross);
  final keepTo = kept(toAcross);
  if (keepFrom && keepTo) return line;
  if (!keepFrom && !keepTo) return null;
  final t = (limit - fromAcross) / (toAcross - fromAcross);
  final cut = line.from + (line.to - line.from) * t;
  final clipped = keepFrom
      ? LineOp(line.from, cut, width: line.width)
      : LineOp(cut, line.to, width: line.width);
  return clipped.from.distanceTo(clipped.to) < _shortestPiece ? null : clipped;
}

/// Shorter pieces left at a gap would show as dots.
const _shortestPiece = 0.05;

/// The part of a convex polygon on one side of [limit], or null if none is.
PolygonOp? _clipPolygon(
  List<Point2> points,
  double Function(Point2) across,
  double limit,
  bool keepBelow,
) {
  bool kept(Point2 point) =>
      keepBelow ? across(point) <= limit : across(point) >= limit;
  final result = <Point2>[];
  for (var i = 0; i < points.length; i++) {
    final current = points[i];
    final next = points[(i + 1) % points.length];
    if (kept(current)) result.add(current);
    if (kept(current) != kept(next)) {
      final t = (limit - across(current)) / (across(next) - across(current));
      result.add(current + (next - current) * t);
    }
  }
  return result.length < 3 ? null : PolygonOp(result);
}

List<DrawOp> _bondLines(
  Molecule molecule,
  Bond bond,
  Map<int, Point2> positions,
  Set<int> labelled,
) {
  var from = positions[bond.begin]!;
  var to = positions[bond.end]!;
  if (from.distanceTo(to) == 0) return const [];

  final direction = (to - from).unit;
  final normal = direction.perpendicular;
  final beginLabelled = labelled.contains(bond.begin);
  final endLabelled = labelled.contains(bond.end);
  if (beginLabelled) from = from + direction * _labelClearance;
  if (endLabelled) to = to - direction * _labelClearance;

  if (bond.order == BondOrder.single) {
    switch (bond.stereo) {
      case BondStereo.wedge:
        return [_wedge(from, to, normal)];
      case BondStereo.hash:
        return _hashes(from, to, normal);
      case BondStereo.unwedgedHash:
        return _hashes(from, to, normal, wedged: false);
      case BondStereo.wavy:
        return _wave(from, to, normal);
      case BondStereo.bold:
        final (fromLeft, fromRight) = _boldEnd(
          molecule,
          bond,
          bond.begin,
          from,
          normal,
          positions,
          labelled,
        );
        final (toLeft, toRight) = _boldEnd(
          molecule,
          bond,
          bond.end,
          to,
          normal,
          positions,
          labelled,
        );
        return [
          PolygonOp([fromLeft, toLeft, toRight, fromRight]),
        ];
      case BondStereo.perspective:
        // From a plain line at the back to a bold bond's width at the front,
        // so it joins the thin bonds behind and the bold edge in front.
        // Unlike a wedge, it has no point, as it marks no stereocentre.
        const narrow = AcsStyle.lineWidth / 2;
        final (toLeft, toRight) = _boldEnd(
          molecule,
          bond,
          bond.end,
          to,
          normal,
          positions,
          labelled,
        );
        return [
          PolygonOp([
            from + normal * narrow,
            toLeft,
            toRight,
            from - normal * narrow,
          ]),
        ];
      case BondStereo.none || BondStereo.crossed:
    }
  }

  LineOp shifted(double distance, {double inset = 0, double? endInset}) =>
      LineOp(
        from + normal * distance + direction * inset,
        to + normal * distance - direction * (endInset ?? inset),
      );

  const spacing = AcsStyle.bondSpacing;
  switch (bond.order) {
    case BondOrder.single:
      return [LineOp(from, to)];
    case BondOrder.partial:
      return _dashes(from, to);
    case BondOrder.triple:
      return [LineOp(from, to), shifted(-spacing), shifted(spacing)];
    case BondOrder.double:
      final side = beginLabelled || endLabelled
          ? 0
          : _doubleBondSide(molecule, bond, positions);
      if (side == 0) {
        LineOp centred(double distance) {
          double reach(int atomId, bool labelled) => labelled
              ? 0
              : _centredLineReach(
                  molecule,
                  bond,
                  atomId,
                  positions,
                  normal * distance,
                );
          return shifted(
            distance,
            inset: -reach(bond.begin, beginLabelled),
            endInset: -reach(bond.end, endLabelled),
          );
        }

        return [centred(-spacing / 2), centred(spacing / 2)];
      }
      double inset(int atomId) => _innerLineInset(
        molecule,
        bond,
        atomId,
        positions,
        normal * side.toDouble(),
      );
      return [
        LineOp(from, to),
        shifted(
          side * spacing,
          inset: inset(bond.begin),
          endInset: inset(bond.end),
        ),
      ];
  }
}

/// How far a line of a centred double bond, [offset] to one side, goes on
/// past unlabelled [atomId] to meet the nearest other bond there on that
/// side, so no notch is left between them, as where a carbonyl's C=O meets
/// the chain. Negative where that bond leans back over the double bond, and
/// 0 without one on that side.
double _centredLineReach(
  Molecule molecule,
  Bond bond,
  int atomId,
  Map<int, Point2> positions,
  Point2 offset,
) {
  final here = positions[atomId]!;
  final outward = (here - positions[bond.otherAtom(atomId)]!).unit;
  double? reach;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final neighbour = molecule.bonds[bondId]!.otherAtom(atomId);
    if (neighbour == bond.begin || neighbour == bond.end) continue;
    final away = positions[neighbour]! - here;
    if (away.length == 0 || away.dot(offset) <= 0) continue;
    final along = away.unit;
    final turn = outward.cross(along);
    // Nearly in line, as in O=C=O, the lines would meet it far away.
    if (turn.abs() < 0.05) continue;
    final t = -offset.cross(along) / turn;
    if (reach == null || t < reach) reach = t;
  }
  const limit = AcsStyle.bondSpacing;
  return (reach ?? 0).clamp(-limit, limit);
}

/// How far the inner line of a double bond stops short of [atomId], so its
/// end meets the bisector of the angle to the nearest bond on the [inside]:
/// spacing/√3 at the 120° angles of chains and benzene, but more at the 60°
/// of cyclopropene, where it would otherwise run into the other bonds.
double _innerLineInset(
  Molecule molecule,
  Bond bond,
  int atomId,
  Map<int, Point2> positions,
  Point2 inside,
) {
  const spacing = AcsStyle.bondSpacing;
  final here = positions[atomId]!;
  final along = (positions[bond.otherAtom(atomId)]! - here).unit;
  double? smallest;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final neighbour = molecule.bonds[bondId]!.otherAtom(atomId);
    if (neighbour == bond.begin || neighbour == bond.end) continue;
    final offset = positions[neighbour]! - here;
    if (offset.length == 0 || offset.dot(inside) <= 0) continue;
    final angle = math.acos(along.dot(offset.unit).clamp(-1.0, 1.0));
    if (smallest == null || angle < smallest) smallest = angle;
  }
  // Narrower angles, which only hand-drawn bonds make, would shorten the
  // line past its other end; it keeps the length of a cyclopropene's.
  final angle = math.max(smallest ?? 2 * math.pi / 3, math.pi / 3);
  return spacing / math.tan(angle / 2);
}

/// A wedge narrows to the stereocentre, its [from] end, and is as wide as a
/// bold bond at the other, as in ChemDraw's ACS settings. ACS doesn't say
/// how narrow it gets; IUPAC's figures end it a line width wide, not in a
/// point, which also lets a hash's first line be a dash instead of a dot.
PolygonOp _wedge(Point2 from, Point2 to, Point2 normal) =>
    PolygonOp(_wedgeOutline(from, to, normal, 0, from.distanceTo(to)));

/// The part of a wedge's outline from [start] to [end] along it, measured
/// from its narrow end at [from].
List<Point2> _wedgeOutline(
  Point2 from,
  Point2 to,
  Point2 normal,
  double start,
  double end,
) {
  final length = from.distanceTo(to);
  final direction = (to - from).unit;
  double halfWidthAt(double along) =>
      (AcsStyle.lineWidth +
          (AcsStyle.boldWidth - AcsStyle.lineWidth) * along / length) /
      2;
  final a = from + direction * start;
  final b = from + direction * end;
  return [
    a + normal * halfWidthAt(start),
    b + normal * halfWidthAt(end),
    b - normal * halfWidthAt(end),
    a - normal * halfWidthAt(start),
  ];
}

/// The corners of a bold end of [bond] at [atomId], on the side [normal]
/// points to and the other: square across [end], or, where another bold
/// end meets it, mitred, so their edges meet in a sharp corner as in
/// ChemDraw, instead of the square ends leaving a notch or a step. Bonds
/// stop short of labels, so there's no corner there.
(Point2, Point2) _boldEnd(
  Molecule molecule,
  Bond bond,
  int atomId,
  Point2 end,
  Point2 normal,
  Map<int, Point2> positions,
  Set<int> labelled,
) {
  const halfWidth = AcsStyle.boldWidth / 2;
  final square = (end + normal * halfWidth, end - normal * halfWidth);
  if (labelled.contains(atomId)) return square;
  final corner = positions[atomId]!;
  final along = (positions[bond.otherAtom(atomId)]! - corner).unit;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final other = molecule.bonds[bondId]!;
    if (other.begin == bond.begin && other.end == bond.end) continue;
    if (other.order != BondOrder.single) continue;
    if (other.stereo != BondStereo.bold &&
        !(other.stereo == BondStereo.perspective && other.end == atomId)) {
      continue;
    }
    final offset = positions[other.otherAtom(atomId)]! - corner;
    if (offset.length == 0) continue;
    final otherAlong = offset.unit;
    // Nearly in line, the edges meet far away or not at all.
    if (along.cross(otherAlong).abs() < 0.05) return square;
    final otherNormal = otherAlong.perpendicular;
    // The other bond's edge on the same side of the bend as each of ours.
    final otherSide = otherNormal.dot(along) > 0 ? 1.0 : -1.0;
    final ourSide = normal.dot(otherAlong) > 0 ? 1.0 : -1.0;
    Point2 mitred(double side) {
      final sameBend = side == ourSide ? otherSide : -otherSide;
      final ours = corner + normal * (side * halfWidth);
      final theirs = corner + otherNormal * (sameBend * halfWidth);
      final t = (theirs - ours).cross(otherAlong) / along.cross(otherAlong);
      return ours + along * t;
    }

    return (mitred(1), mitred(-1));
  }
  return square;
}

/// Bars across a bond, each a line width thick, as many as fit about
/// [AcsStyle.hashSpacing] apart from centre to centre, but at least three,
/// as IUPAC's 2008 recommendations (GR-1.3) ask, so short bonds between
/// labels set them closer. Each is the slice of the wedge's outline it
/// covers, with square ends, so the first is a short dash, not a dot, and
/// the last ends where the wedge would. None sits at the narrow end, where
/// it would merge with the bonds there. Unless [wedged], they're all as wide
/// as a bold bond, centred in equal steps along the bond.
List<PolygonOp> _hashes(
  Point2 from,
  Point2 to,
  Point2 normal, {
  bool wedged = true,
}) {
  const thickness = AcsStyle.lineWidth;
  final length = from.distanceTo(to);
  final count = math.max(3, (length / AcsStyle.hashSpacing).round());
  final direction = (to - from).unit;
  final step = wedged ? (length - thickness / 2) / count : length / count;
  return [
    for (var i = 1; i <= count; i++)
      () {
        final centre = wedged ? step * i : step * (i - 0.5);
        final start = centre - thickness / 2;
        final end = centre + thickness / 2;
        if (wedged) {
          return PolygonOp(_wedgeOutline(from, to, normal, start, end));
        }
        final a = from + direction * start;
        final b = from + direction * end;
        const half = AcsStyle.boldWidth / 2;
        return PolygonOp([
          a + normal * half,
          b + normal * half,
          b - normal * half,
          a - normal * half,
        ]);
      }(),
  ];
}

/// Dashes along the bond for a partial bond. ACS settings don't size them,
/// so they follow ChemDraw's look: dashes and gaps about half a hash
/// spacing long, a dash at each end.
List<LineOp> _dashes(Point2 from, Point2 to) {
  final length = from.distanceTo(to);
  const period = AcsStyle.hashSpacing;
  final count = math.max(2, (length / period).round());
  // Round caps make each dash half a line width longer at both ends.
  final dash = math.max(0.0, period / 2 - AcsStyle.lineWidth);
  final step = (length - dash) / count;
  final direction = (to - from).unit;
  return [
    for (var i = 0; i <= count; i++)
      LineOp(
        from + direction * (step * i),
        from + direction * (step * i + dash),
      ),
  ];
}

/// The wavy line across the end of an attachment point's bond, as IUPAC
/// marks where a fragment connects, or null for other atoms and for an
/// attachment point without exactly one bond, which shows its `*` instead.
List<LineOp>? attachmentMark(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final bondIds = molecule.bondIdsOf(atomId);
  if (!isAttachmentPoint(atom) || bondIds.length != 1) return null;
  final at = modelToPage(atom.position);
  final other = modelToPage(
    molecule.atoms[molecule.bonds[bondIds.single]!.otherAtom(atomId)]!.position,
  );
  if (other.distanceTo(at) == 0) return null;
  final along = (other - at).unit;
  final across = along.perpendicular * _attachmentMarkHalfLength;
  return _wave(at - across, at + across, along);
}

/// ChemDraw's look, as ACS settings don't size it: about as long as half a
/// bond.
const _attachmentMarkHalfLength = AcsStyle.bondLength / 4;

/// ACS settings don't size wavy bonds, so these follow ChemDraw's look: a
/// wave as wide as a wedge's wide end, with crests about a hash spacing
/// apart, and at least three half-waves, as IUPAC's 2008 recommendations
/// (GR-1.3) ask. Drawn as short straight pieces, which round caps join
/// smoothly.
List<LineOp> _wave(Point2 from, Point2 to, Point2 normal) {
  const amplitude = AcsStyle.boldWidth / 2;
  const piecesPerHalfWave = 8;
  final length = from.distanceTo(to);
  final halfWaves = math.max(3, (length / AcsStyle.hashSpacing).round());
  final direction = (to - from).unit;
  final count = halfWaves * piecesPerHalfWave;
  Point2 at(int i) =>
      from +
      direction * (length * i / count) +
      normal * (amplitude * math.sin(math.pi * i / piecesPerHalfWave));
  return [for (var i = 0; i < count; i++) LineOp(at(i), at(i + 1))];
}

/// The side a double bond's second line is drawn on, or null where it's
/// centred, as between labels or without neighbours.
DoubleBondSide? drawnDoubleBondSide(Molecule molecule, int bondId) {
  final bond = molecule.bonds[bondId];
  if (bond == null || bond.order != BondOrder.double) return null;
  if (_needsLabel(molecule, bond.begin) || _needsLabel(molecule, bond.end)) {
    return null;
  }
  final positions = {
    for (final MapEntry(:key, :value) in molecule.atoms.entries)
      key: modelToPage(value.position),
  };
  return switch (_doubleBondSide(molecule, bond, positions)) {
    -1 => DoubleBondSide.left,
    1 => DoubleBondSide.right,
    _ => null,
  };
}

/// Puts the second line where [Bond.doubleBondSide] says, or else inside the
/// smallest ring the bond is in, or else on the side with more neighbouring
/// atoms. Counting neighbours alone ties for ring bonds with substituents on
/// both atoms, as in hexafluorobenzene. Returns 0 to centre the bond only
/// when it has no neighbours off its axis. On a tie it still picks a side,
/// because a centred bond leaves its neighbours meeting it between the
/// lines. The sign is that of the cross product in page coordinates, whose y
/// points down, so the molfile's left is -1.
int _doubleBondSide(Molecule molecule, Bond bond, Map<int, Point2> positions) {
  switch (bond.doubleBondSide) {
    case DoubleBondSide.left:
      return -1;
    case DoubleBondSide.right:
      return 1;
    case null:
  }
  final from = positions[bond.begin]!;
  final direction = positions[bond.end]! - from;
  if (smallestRingThrough(molecule, bond.begin, bond.end) case final ring?) {
    var x = 0.0;
    var y = 0.0;
    for (final id in ring) {
      x += positions[id]!.x;
      y += positions[id]!.y;
    }
    final centre = Point2(x / ring.length, y / ring.length);
    final side = direction.cross(centre - from).sign.toInt();
    if (side != 0) return side;
  }
  var balance = 0;
  var offAxis = 0;
  for (final atomId in [bond.begin, bond.end]) {
    for (final bondId in molecule.bondIdsOf(atomId)) {
      final neighbour = molecule.bonds[bondId]!.otherAtom(atomId);
      if (neighbour == bond.begin || neighbour == bond.end) continue;
      final side = direction.cross(positions[neighbour]! - from).sign.toInt();
      balance += side;
      offAxis += side.abs();
    }
  }
  if (balance != 0) return balance.sign;
  return offAxis == 0 ? 0 : 1;
}

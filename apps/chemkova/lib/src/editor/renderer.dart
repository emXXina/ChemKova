// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'attached_texts.dart' show formulaWarnings;
import 'atom_label.dart';
import 'brackets.dart';
import 'charge_layout.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'label_metrics.dart';
import 'layout_cache.dart';
import 'legend.dart';
import 'ring_template.dart';
import 'settings.dart';
import 'warnings.dart';

/// The Bond Ends setting, on screen and in exports. It's set once for the
/// app rather than passed along like circled charges, because whether an
/// atom has a label decides where its bonds stop, its highlight and what a
/// click hits, all through the editor, not only how it's drawn.
BondEnds get bondEndLabels => _bondEndLabels;
var _bondEndLabels = BondEnds.nothing;

set bondEndLabels(BondEnds labels) {
  if (labels == _bondEndLabels) return;
  _bondEndLabels = labels;
  labelsChanged();
}

/// Roughly half a capital letter's height plus the ACS margin, so bonds stop
/// short of atom labels.
const _labelClearance = AcsStyle.fontSize * 0.36 + AcsStyle.marginWidth;

bool _everyWarning(AtomWarning warning) => true;

/// [editedAtomId] leaves out that atom's label and charge, because a preview
/// of the label being typed is drawn instead, and its warnings, whose
/// highlights would fit the old label rather than the preview.
/// [circledCharges] draws charges in circles. [widthOf] measures labels,
/// which links in a chain, such as CO₂, start their onward bond after.
/// [quietAtomIds] leave out those atoms' warnings, such as while they're
/// selected, as the selection's highlight would be hidden behind them.
/// [dashedDelocalisation] draws delocalised bonds' curves dashed.
/// [electronPairLines] draws electron pairs as lines rather than dots.
/// [defined] holds the labels a legend defines, as [findWarnings] takes it.
/// [showsWarning] picks the warnings that are highlighted.
List<DrawOp> renderMolecule(
  Molecule molecule, {
  int? editedAtomId,
  Set<String> defined = const {},
  bool Function(AtomWarning) showsWarning = _everyWarning,
  Set<int> quietAtomIds = const {},
  bool circledCharges = false,
  bool dashedDelocalisation = false,
  bool electronPairLines = false,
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
  final delocalisation = _delocalisation(
    molecule,
    positions,
    labelled,
    dashed: dashedDelocalisation,
  );
  return [
    for (final warning in findWarnings(molecule, defined: defined))
      if (showsWarning(warning) &&
          warning.atomId != editedAtomId &&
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
      delocalisation.bonds,
      widthOf,
    ).values)
      ...ops,
    ...delocalisation.ops,
    for (final id in molecule.atoms.keys) ...?attachmentMark(molecule, id),
    for (final id in labelled)
      if (id != editedAtomId) ...[
        atomLabel(molecule, id)!,
        ?stackedHydrogens(molecule, id),
      ],
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      if (id != editedAtomId &&
          (atom.charge != 0 ||
              atom.electronPairs.isNotEmpty ||
              atom.radical != Radical.none))
        ..._marksOf(
          molecule,
          id,
          circledCharges: circledCharges,
          electronPairLines: electronPairLines,
          chargeSpots: delocalisation.chargeSpots,
        ),
  ];
}

/// The charge, the electron pairs and the radical electrons of [atomId],
/// as [renderMolecule] draws them, the marks keeping clear of the charge.
Iterable<DrawOp> _marksOf(
  Molecule molecule,
  int atomId, {
  required bool circledCharges,
  required bool electronPairLines,
  required Map<int, Point2> chargeSpots,
}) {
  final label = atomLabel(molecule, atomId);
  final charge = chargeOf(
    molecule,
    atomId,
    label,
    circled: circledCharges,
    chargeSpots: chargeSpots,
    electronPairLines: electronPairLines,
  );
  return [
    ?charge,
    ?electronMarksOf(
      molecule,
      atomId,
      label,
      charge: charge,
      lines: electronPairLines,
    ),
  ];
}

/// [document]'s molecule, as [renderMolecule] draws it, with its arrows and
/// texts on top. [editedTextId] leaves out that text, because a preview of it is
/// drawn instead while it's typed. [quietAtomIds] and [quietTextIds] leave
/// out those items' warnings, as [renderMolecule]'s, and [showsWarning]
/// picks the warnings that are highlighted.
List<DrawOp> renderDocument(
  Document document, {
  int? editedAtomId,
  int? editedTextId,
  bool Function(AtomWarning) showsWarning = _everyWarning,
  Set<int> quietAtomIds = const {},
  Set<int> quietTextIds = const {},
  bool circledCharges = false,
  bool dashedDelocalisation = false,
  bool electronPairLines = false,
  SpanWidth widthOf = estimateSpanWidth,
}) => [
  for (final warning in [
    ...legendWarnings(document, widthOf),
    ...formulaWarnings(document),
  ].where(showsWarning))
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
    defined: readLegend(document, widthOf).labels,
    showsWarning: showsWarning,
    quietAtomIds: quietAtomIds,
    circledCharges: circledCharges,
    dashedDelocalisation: dashedDelocalisation,
    electronPairLines: electronPairLines,
    widthOf: widthOf,
  ),
  for (final arrow in document.arrows.values) ...arrowOps(arrow),
  ...renderBrackets(
    document,
    LabelMetrics(
      widthOf,
      circledCharges: circledCharges,
      electronPairLines: electronPairLines,
    ),
  ),
  for (final MapEntry(key: id, value: text) in document.texts.entries)
    if (id != editedTextId)
      renderText(id, text, circledCharges: circledCharges),
];

/// [text]'s runs split into lines at their line breaks, as [TextOp] spans,
/// and small capitals into [smallCapParts].
/// Windows line breaks count as one, as text fields show them.
/// [circledCharges] draws superscript signs in circles, and the sign of a
/// charge at a bracket's corner ([isChargeAtBracket]).
TextOp renderText(int? id, TextItem text, {bool circledCharges = false}) {
  final lines = <List<LabelSpan>>[[]];
  for (final run in text.runs) {
    for (final (i, part) in run.text.split(_lineBreak).indexed) {
      if (i > 0) lines.add([]);
      if (part.isEmpty) continue;
      for (final (text, smallCap)
          in run.smallCaps ? smallCapParts(part) : [(part, false)]) {
        lines.last.add(
          LabelSpan(
            text,
            subscript: run.script == TextScript.subscript,
            raised: run.script == TextScript.superscript,
            bold: run.bold,
            italic: run.italic,
            smallCap: smallCap,
          ),
        );
      }
    }
  }
  return TextOp(
    id,
    modelToPage(text.position),
    lines,
    circledCharges: circledCharges,
    chargeOnLine: isChargeAtBracket(text),
  );
}

final _lineBreak = RegExp('\r\n|\r|\n');

/// The charge of [atomId] beside [label], or null if it has none. The label
/// is passed in, so a preview of a label can carry the charge along.
///
/// The charge of a delocalised system goes inside its curve or circle,
/// where [chargeSpots] says, as [renderMolecule] works it out; without
/// them, it's worked out here. A charge placed automatically keeps clear of
/// the atom's electron pairs and radical electrons where they're placed by
/// themselves, the pairs drawn as lines with [electronPairLines].
ChargeOp? chargeOf(
  Molecule molecule,
  int atomId,
  LabelOp? label, {
  bool circled = false,
  Map<int, Point2>? chargeSpots,
  bool electronPairLines = false,
}) {
  final atom = molecule.atoms[atomId]!;
  if (atom.charge == 0) return null;
  final spots =
      chargeSpots ??
      (atom.chargeAngle == null
          ? {atomId: ?delocalisedChargeSpot(molecule, atomId)}
          : const <int, Point2>{});
  final anchor = modelToPage(atom.position);
  final angle = atom.chargeAngle;
  return ChargeOp(
    atomId: atomId,
    anchor: anchor,
    label: label,
    charge: atom.charge,
    // Degrees counterclockwise with y up, radians clockwise with y down.
    direction: angle == null ? null : -angle * math.pi / 180,
    bonds: _bondObstacles(molecule, atomId, anchor),
    circled: circled,
    at: spots[atomId],
    marks: electronMarksOf(
      molecule,
      atomId,
      label,
      lines: electronPairLines,
    )?.allAutomatic,
  );
}

/// The electron pairs and radical electrons of [atomId] beside [label], or
/// null if it has none, the pairs as lines rather than dots with [lines].
/// The label is passed in, so a preview of a label can carry the marks
/// along. Marks placed automatically keep clear of [charge] only where it
/// sits inside a delocalised system; otherwise the charge keeps clear of
/// them, or sits where it was dragged.
ElectronMarksOp? electronMarksOf(
  Molecule molecule,
  int atomId,
  LabelOp? label, {
  ChargeOp? charge,
  bool lines = false,
}) {
  final atom = molecule.atoms[atomId]!;
  if (atom.electronPairs.isEmpty && atom.radical == Radical.none) return null;
  final anchor = modelToPage(atom.position);
  final stacked = label == null ? null : stackedHydrogens(molecule, atomId);
  return ElectronMarksOp(
    atomId: atomId,
    anchor: anchor,
    label: label,
    marks: [
      for (final pair in atom.electronPairs)
        (direction: _pageDirection(pair.angle), single: false),
      ..._radicalMarks(atom),
    ],
    bonds: _bondObstacles(molecule, atomId, anchor),
    blocked: [
      if (label != null &&
          label.spans.length > (label.centred ? 1 : label.leadIndex + 1))
        0,
      if (label != null &&
          (label.centred ? label.spans.length > 1 : label.leadIndex > 0))
        math.pi,
      if (stacked != null)
        stacked.anchor.y > anchor.y ? math.pi / 2 : -math.pi / 2,
    ],
    charge: charge != null && charge.at != null ? charge : null,
    lines: lines,
  );
}

/// The marks of [atom]'s radical: a doublet's electron as one dot, a
/// triplet's two as two dots, and a singlet's two, which share an orbital,
/// as a pair, each where [Atom.radicalAngles] says.
List<ElectronMark> _radicalMarks(Atom atom) {
  final angles = atom.radicalAngles;
  ElectronMark mark(int i, {required bool single}) => (
    direction: _pageDirection(i < angles.length ? angles[i] : null),
    single: single,
  );
  return switch (atom.radical) {
    Radical.none => const [],
    Radical.singlet => [mark(0, single: false)],
    Radical.doublet => [mark(0, single: true)],
    Radical.triplet => [mark(0, single: true), mark(1, single: true)],
  };
}

/// [angle], degrees counterclockwise with y up, as radians clockwise with y
/// down, or null for null.
double? _pageDirection(double? angle) =>
    angle == null ? null : -angle * math.pi / 180;

/// The bonds leaving [atomId], at [anchor] on the page, which the charge
/// and electron marks placed beside it keep clear of.
List<ChargeObstacle> _bondObstacles(
  Molecule molecule,
  int atomId,
  Point2 anchor,
) => [
  for (final bondId in molecule.bondIdsOf(atomId))
    ?_obstacle(molecule, atomId, bondId, anchor),
];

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
  // A delocalised bond's curve runs a bond spacing beside it, as a
  // double bond's second line does.
  final halfWidth = switch (bond) {
    Bond(order: BondOrder.double) ||
    Bond(delocalised: true) => AcsStyle.bondSpacing + halfLine,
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

/// How far [pagePosition] lies from bond [bondId]'s lines as drawn, 0 on
/// them: from the nearer line of a double or triple bond, as a ring's
/// double bond has its second line a bond spacing to one side, from a
/// stereo or bold bond's widest edge, and from either side of a delocalised
/// bond, whose curve may run on either. Lines are measured along their whole
/// bond, as their ends lie at atoms, which a click there finds first.
double distanceToDrawnBond(
  Molecule molecule,
  int bondId,
  Point2 pagePosition,
  SpanWidth widthOf,
) {
  final bond = molecule.bonds[bondId]!;
  final (from, to) = bondEnds(molecule, bondId, widthOf);
  if (from.distanceTo(to) == 0) return pagePosition.distanceTo(from);
  final normal = (to - from).unit.perpendicular;
  const halfLine = AcsStyle.lineWidth / 2;
  const spacing = AcsStyle.bondSpacing;
  double off(double offset, [double halfWidth = halfLine]) => math.max(
    0.0,
    distanceToSegment(
          pagePosition,
          from + normal * offset,
          to + normal * offset,
        ) -
        halfWidth,
  );
  double nearest(List<double> offsets) => offsets.map(off).reduce(math.min);

  if (bond.delocalised && delocalisedBonds(molecule).contains(bondId)) {
    return off(0, spacing + halfLine);
  }
  return switch (bond) {
    Bond(
      order: BondOrder.single,
      stereo: BondStereo.wedge ||
          BondStereo.hash ||
          BondStereo.unwedgedHash ||
          BondStereo.wavy ||
          BondStereo.bold ||
          BondStereo.perspective,
    ) =>
      off(0, AcsStyle.boldWidth / 2),
    Bond(order: BondOrder.triple) => nearest([-spacing, 0, spacing]),
    Bond(order: BondOrder.double) => switch (drawnDoubleBondSide(
      molecule,
      bondId,
    )) {
      null => nearest([-spacing / 2, spacing / 2]),
      DoubleBondSide.left => nearest([0, -spacing]),
      DoubleBondSide.right => nearest([0, spacing]),
    },
    _ => off(0),
  };
}

/// Where bond [bondId]'s line is drawn from and to, stopping short of
/// labels as it does, so its middle is the middle of what's seen.
(Point2, Point2) visibleBondEnds(
  Molecule molecule,
  int bondId,
  SpanWidth widthOf,
) => _band(molecule, bondId, widthOf, clearance: _labelClearance);

/// Where a bond's highlight goes: along the bond, stopping short of labels.
(Point2, Point2) _band(
  Molecule molecule,
  int bondId,
  SpanWidth widthOf, {
  double clearance = _labelClearance + _bondHighlightWidth / 2,
}) => _bands.of(
  molecule,
  molecule.bonds[bondId]!.begin,
  (bondId, widthOf, clearance),
  () => _bandOf(molecule, bondId, widthOf, clearance),
);

final _bands = StructureCache<(int, SpanWidth, double), (Point2, Point2)>(
  same: (kept, fresh) =>
      samePlace(kept.$1, fresh.$1) && samePlace(kept.$2, fresh.$2),
);

(Point2, Point2) _bandOf(
  Molecule molecule,
  int bondId,
  SpanWidth widthOf,
  double clearance,
) {
  final bond = molecule.bonds[bondId]!;
  final ends = _endsOf(molecule, bondId, {
    for (final id in [bond.begin, bond.end])
      id: modelToPage(molecule.atoms[id]!.position),
  }, widthOf);
  var from = ends[bond.begin]!;
  var to = ends[bond.end]!;
  if (from.distanceTo(to) > 0) {
    final direction = (to - from).unit;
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

/// Where each bond of [atomId] is drawn from at its other end, in molfile
/// coordinates, by bond: its neighbour, or the far letter of the label it
/// leaves from, as from the O of CO₂, so what's drawn on from [atomId]
/// keeps the chain's angles with the bonds as they're seen rather than
/// with the atoms behind the label.
Map<int, Point2> drawnNeighbours(
  Molecule molecule,
  int atomId,
  SpanWidth widthOf,
) => {
  for (final bondId in molecule.bondIdsOf(atomId))
    bondId: () {
      final bond = molecule.bonds[bondId]!;
      final (from, to) = bondEnds(molecule, bondId, widthOf);
      return pageToModel(bond.begin == atomId ? to : from);
    }(),
};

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
  final (begin, end) = _movedEnds.of(
    molecule,
    bond.begin,
    (bondId, widthOf),
    () => _movedEndsOf(molecule, bond, bondId, widthOf),
  );
  // Most bonds end at their atoms, and the places are every atom's.
  if (begin == null && end == null) return positions;
  return {...positions, bond.begin: ?begin, bond.end: ?end};
}

final _movedEnds = StructureCache<(int, SpanWidth), (Point2?, Point2?)>(
  same: (kept, fresh) {
    bool same(Point2? a, Point2? b) =>
        a == null ? b == null : b != null && samePlace(a, b);
    return same(kept.$1, fresh.$1) && same(kept.$2, fresh.$2);
  },
);

/// The ends of [bond] that [_endsOf] moves, its begin and its end, or null
/// for one that stays at its atom.
(Point2?, Point2?) _movedEndsOf(
  Molecule molecule,
  Bond bond,
  int bondId,
  SpanWidth widthOf,
) {
  final positions = {
    for (final id in [bond.begin, bond.end])
      id: modelToPage(molecule.atoms[id]!.position),
  };
  final ends = <int, Point2>{};
  for (final atomId in [bond.begin, bond.end]) {
    if (!_needsLabel(molecule, atomId)) continue;
    final at = positions[atomId]!;
    final other = positions[bond.otherAtom(atomId)]!;
    // An atom dragged onto its neighbour, before they merge on the drop:
    // the bond has no direction to leave the label in.
    if (at.distanceTo(other) == 0) continue;
    // Every bond of a metal written with its ligands or its state, as
    // LₙPd⁽ᴵᴵ⁾, is a bond to the metal, never to an L or the state beside
    // it, so none is its far bond ([farBond]): it points at the symbol and
    // stops where it meets the letters it passes: a bond going up to the
    // right stops at the raised state, and its mirror image going down runs
    // on to the symbol.
    if (farBond(molecule, atomId) == bondId) {
      final (:offset, :letter, :width, :span) = _farLetter(
        molecule,
        atomId,
        widthOf,
      );
      if (goesPastFarLetter(at, other, offset)) {
        final start = Point2(at.x + offset, at.y);
        ends[atomId] = _brackets.contains(letter) || (span?.small ?? false)
            ? _fromBracket(start, other, width, span)
            : start;
        continue;
      }
    }
    // Otherwise from where it leaves the label's line of capitals, and for
    // any bond the letters it passes, with the margin, where that differs
    // from the usual clearance, which the bond is then drawn from: the end
    // stands that much before where the bond starts, behind the atom for a
    // letter narrower than the clearance.
    final exit = _labelExit(molecule, atomId, at, other, widthOf);
    if ((exit - _labelClearance).abs() < 1e-9) continue;
    final direction = (other - at).unit;
    ends[atomId] = at + direction * (exit - _labelClearance);
  }
  return (ends[bond.begin], ends[bond.end]);
}

/// Whether a bond from [at] to [other] starts at the far letter of [at]'s
/// label, [offset] to the right of it, as its [farBond] does while it goes
/// on past that letter by more than a letter's clearance.
bool goesPastFarLetter(Point2 at, Point2 other, double offset) =>
    (other.x - at.x - offset) * offset.sign > _labelClearance;

/// The least any bond shows beside its labels: what a bond straight up or
/// down between two single letters shows, such as between the O atoms of
/// O=O. IUPAC's 2008 recommendations ask that a bond is clearly visible
/// between two atom labels and that atoms are no nearer than twice a
/// label's height (GR-1.1), which the ACS bond length is, so what shows of
/// a bond of that length between two letters, each with its margin, is the
/// least they take for clearly visible. Sideways, the second letter of Os,
/// Mn or Rh hid all of a bond of the ACS length to an O or Cl, and the two
/// digits of R¹² nearly all of a bond to a bare atom.
const minShownBond = AcsStyle.bondLength - 2 * _labelClearance;

/// How near a bond must come to the top-to-bottom mirror image of another
/// to count as mirroring it: half a step of the angles bonds snap to.
final _mirrorTolerance = math.cos(7.5 * math.pi / 180);

/// How much longer than the ACS length bond [bondId] must be, leaving
/// [atomId] in [direction] on the page, for [minShownBond] of it to show.
/// A label stays where its bond would have ended without it, so less of
/// the bond shows (GR-2.1.5 of IUPAC's 2008 recommendations), but it never
/// hides a bond completely (GR-2.1.6), and a bond is lengthened no further
/// than needed (GR-4.3.7). None for a label's [farBond], which starts at
/// its far letter.
///
/// Measured along the bond itself. Only where a labelled end has another
/// bond that mirrors this one, top to bottom, left to right or both, as
/// the two bonds of Hg(OAc)₂ at ±30° or the four of Pd⁽ᴵᴵ⁾(OH)₄ drawn as
/// an X, is that end measured along the mirror image too, whichever hides
/// more, so they get the same length though only one passes the g's
/// descender or the state: parts that mirror each other are lengthened
/// equally (GR-4.3.7). Until 24 December 2026 elements and
/// labels with several bonds were always measured both ways, so a lone
/// bond from Os to O going up was 3 pt longer than it needed.
double crowdedRoom(
  Molecule molecule,
  int bondId,
  int atomId,
  Point2 direction,
  SpanWidth widthOf,
) {
  final bond = molecule.bonds[bondId];
  if (bond == null || direction.length == 0) return 0;
  final other = bond.otherAtom(atomId);
  final labelled = [
    for (final id in [atomId, other])
      if (_needsLabel(molecule, id)) id,
  ];
  if (labelled.isEmpty) return 0;
  if (farBond(molecule, atomId) == bondId ||
      farBond(molecule, other) == bondId) {
    return 0;
  }
  // Measured with the other end far out along the bond, as a bond shorter
  // than what its labels hide is cut off at its length.
  const length = 100 * AcsStyle.bondLength;
  // What the labels at [from] and at the other end of bond [id] hide of
  // it, leaving [from] along [way].
  (double, double) hiddenOf(int id, int from, Point2 way) {
    final measured = molecule.bonds[id]!;
    final to = measured.otherAtom(from);
    final at = modelToPage(molecule.atoms[from]!.position);
    // Along the bond as it is, and long enough for both labels, it's
    // what's drawn, which costs no copy of the molecule: turning a
    // structure asks this of every bond with every frame.
    final end = modelToPage(molecule.atoms[to]!.position);
    final drawn = end - at;
    if (drawn.length > 0 && drawn.unit.distanceTo(way.unit) < 1e-9) {
      final (begin, last) = visibleBondEnds(molecule, id, widthOf);
      final (here, there) = measured.begin == from
          ? (begin, last)
          : (last, begin);
      final hidden = (here.distanceTo(at), there.distanceTo(end));
      if (hidden.$1 + hidden.$2 < drawn.length - 1e-6) return hidden;
    }
    final far = at + way.unit * length;
    // The other end's neighbours go with it, so its other bonds leave it
    // as they do, and its label is written and sits on its atom as it is.
    final shift = pageToModel(far) - molecule.atoms[to]!.position;
    Iterable<int> beside(int atom) => [
      for (final bondId in molecule.bondIdsOf(atom))
        molecule.bonds[bondId]!.otherAtom(atom),
    ];
    final own = {from, ...beside(from)};
    final apart = molecule.replaceAtoms({
      for (final atom in {to, ...beside(to)})
        if (atom == to || !own.contains(atom))
          atom: molecule.atoms[atom]!.movedTo(
            molecule.atoms[atom]!.position + shift,
          ),
    });
    final (begin, last) = _bandOf(apart, id, widthOf, _labelClearance);
    final (here, there) = measured.begin == from
        ? (begin, last)
        : (last, begin);
    return (here.distanceTo(at), there.distanceTo(far));
  }

  // What the label of [id] hides of another of its bonds that leaves it
  // along [image], a mirror image of the way this one does, or nothing.
  // Measured along that bond as it's drawn: with this bond moved there,
  // the label might be written the other way round.
  double mirrored(int id, Point2 image) {
    if (!labelled.contains(id)) return 0;
    final from = modelToPage(molecule.atoms[id]!.position);
    var most = 0.0;
    for (final partner in molecule.bondIdsOf(id)) {
      if (partner == bondId || farBond(molecule, id) == partner) continue;
      final end = molecule.bonds[partner]!.otherAtom(id);
      final along = modelToPage(molecule.atoms[end]!.position) - from;
      if (along.length == 0) continue;
      final unit = along.unit;
      if (unit.x * image.x + unit.y * image.y < _mirrorTolerance) continue;
      most = math.max(most, hiddenOf(partner, id, along).$1);
    }
    return most;
  }

  var (here, there) = hiddenOf(bondId, atomId, direction);
  final unit = direction.unit;
  // Top to bottom, left to right, and both.
  for (final image in [
    Point2(unit.x, -unit.y),
    Point2(-unit.x, unit.y),
    Point2(-unit.x, -unit.y),
  ]) {
    if (image.distanceTo(unit) < 1e-9) continue;
    here = math.max(here, mirrored(atomId, image));
    there = math.max(there, mirrored(other, image * -1));
  }
  return math.max(0, here + there + minShownBond - AcsStyle.bondLength);
}

const _brackets = '()[]{}';

/// Where a bond leaving a bracket centred on [start], [width] wide, such as
/// the ] of [Pdᴵᴵ], starts before it stops [_labelClearance] short, so it
/// keeps the ACS margin from the bracket's own outline: a bracket is tall
/// and narrow, so the round clearance around a letter left a wide gap
/// beside it, where a bond drawn by hand reaches its corner. So does a
/// bond leaving a count or another small character, [span], as the 2 of
/// CO₂, which is narrow: the bond starts at the margin beside the digit,
/// as the bonds after CH₃COOCH₂ and NO₂ do in IUPAC's 2008
/// recommendations (GR-2.1.6, GR-2.3.3), never over or under it.
Point2 _fromBracket(Point2 start, Point2 other, double width, LabelSpan? span) {
  const fontSize = AcsStyle.fontSize;
  final baseline = start.y + LabelLayout.capHeight * fontSize / 2;
  final length = start.distanceTo(other);
  if (length == 0) return start;
  final direction = (other - start) * (1 / length);
  final small = span?.small ?? false;
  final line = !small
      ? baseline
      : span!.subscript
      ? baseline + LabelLayout.subscriptDrop * fontSize
      : baseline - LabelLayout.superscriptRise * fontSize;
  // A count's column is as tall as the letters before it too, so the bond
  // starts beside the count, going up as going down, rather than over it.
  final capTop = baseline - LabelLayout.capHeight * fontSize;
  final exit = _farExit(start, direction, length, (
    start.x - width / 2,
    small
        ? math.min(
            capTop,
            line - LabelLayout.capHeight * fontSize * LabelLayout.subscriptScale,
          )
        : capTop,
    start.x + width / 2,
    small ? math.max(line, baseline) : baseline + _descent * fontSize,
  ));
  return start + direction * (exit - _labelClearance);
}

/// How far from [at] towards [other] a bond leaving [atomId] must start to
/// keep the ACS margin from its label's letters: [_labelClearance] around a
/// single letter on the atom, which is about round, or the margin from
/// its box if that's nearer, so a bond comes in to a narrow I or l as
/// close as to any other letter, but no nearer than the margin from the
/// letter's ink where it has corners, as N, and the margin around each other
/// letter's box, such as the l of Cl, which a slanted bond would otherwise
/// nearly touch. Small letters without ascenders are only as tall as an
/// x.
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
  var exit = 0.0;
  var leadExit = _labelClearance;
  var inkExit = 0.0;
  var x = spanLefts(
    LabelOp(
      at,
      label.spans,
      leadIndex: label.leadIndex,
      letterOnAtom: label.letterOnAtom,
    ),
    [for (final span in label.spans) widthOf(span)],
    widthOf: widthOf,
  ).first;
  var spanStart = x;
  var reach = x;
  for (final (index, span) in label.spans.indexed) {
    x = index > 0 && span.stacked ? spanStart : reach;
    spanStart = x;
    final scale = span.small ? LabelLayout.subscriptScale : 1.0;
    final line = span.subscript
        ? baseline + LabelLayout.subscriptDrop * fontSize
        : span.small
        ? baseline - LabelLayout.superscriptRise * fontSize
        : baseline;
    double letterExit(String character, double width, {double inset = 0}) {
      final height = _xHeightLetters.contains(character)
          ? _xHeight
          : LabelLayout.capHeight;
      final depth = _descenders.contains(character) ? _descent : 0.0;
      return _farExit(at, direction, length, (
        x + inset,
        line - height * scale * fontSize,
        x + width - inset,
        line + depth * scale * fontSize,
      ));
    }

    // The letter on the atom is about round; the symbol's other letter,
    // as the l of Cl, is passed as any other is.
    if (index == label.leadIndex &&
        (span.text.length == 1 || label.letterOnAtom != null)) {
      final onAtom = label.letterOnAtom ?? 0;
      for (final (i, character) in span.text.split('').indexed) {
        final width = widthOf(span.withText(character));
        if (i == onAtom) {
          leadExit = math.min(leadExit, letterExit(character, width));
          // A letter with ink in its corners, as N or H, isn't round: a
          // bond at 45° came within half a point of the corner.
          if (!_roundLetters.contains(character)) {
            final bearing = _edgeLetters.contains(character)
                ? _edgeBearing
                : _sideBearing;
            inkExit = letterExit(
              character,
              width,
              inset: bearing * scale * fontSize,
            );
          }
        } else {
          exit = math.max(exit, letterExit(character, width));
        }
        x += width;
      }
      reach = math.max(reach, x);
      continue;
    }
    for (final character in span.text.split('')) {
      final width = widthOf(span.withText(character));
      exit = math.max(exit, letterExit(character, width));
      x += width;
    }
    reach = math.max(reach, x);
  }
  return math.min(math.max(math.max(leadExit, inkExit), exit), length);
}

/// Arial's x-height and descent, as fractions of the font size, and the
/// small letters that reach only the one or also the other.
const _xHeight = 0.52;
const _descent = 0.21;
const _xHeightLetters = 'acegmnopqrsuvwxyz';
const _descenders = 'gjpqy';

/// Capitals without ink in the corners of their box, which a bond comes as
/// close to all round, and the white Arial leaves beside a letter's ink, as
/// a fraction of the font size: next to none beside letters whose strokes
/// reach both sides, as A, T or X. The editor has no font to measure, so
/// these stand for it; the leg of R and the arms of K reach further than
/// they say, where a bond at 30° comes 0.2 pt nearer than the margin.
const _roundLetters = 'CGOQS';
const _edgeLetters = 'ATVWXYZvwxyz';
const _sideBearing = 0.075;
const _edgeBearing = 0.02;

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

/// [farLabelOffset] in molfile units, for each atom, as
/// [expandAbbreviation] takes it: for a link, where the drawing starts its
/// onward bond, which is its far bond whenever it has one.
double Function(int atomId) onwardOffsets(
  Molecule molecule,
  SpanWidth widthOf,
) => (atomId) =>
    pageToModel(Point2(farLabelOffset(molecule, atomId, widthOf), 0)).x;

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
/// clears the text anyway. Null for atoms without free text, and for
/// metals, R groups and the other placeholders that are one symbol, whose
/// bonds all go to the symbol ([_labelExit]). A link's onward
/// bond that goes back the way its label came, as when both bonds of CO₂
/// go to the left, is none either: it goes to the symbol as a metal's
/// bonds do, so it shows as much as the other one.
int? farBond(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  if (atom.alias == null || _isOneSymbol(atom)) return null;
  final backwards = labelWrittenBackwards(molecule, atomId);
  double along(int bondId) {
    final other = molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!;
    final offset = other.position - atom.position;
    if (offset.length == 0) return 0;
    return backwards ? -offset.unit.x : offset.unit.x;
  }

  if (onwardBond(molecule, atomId) case final onward?) {
    return along(onward) > 0 ? onward : null;
  }
  final bondIds = molecule.bondIdsOf(atomId);
  if (bondIds.length < 2) return null;
  int? far;
  var furthest = 0.6;
  for (final bondId in bondIds) {
    final a = along(bondId);
    if (a > furthest) (far, furthest) = (bondId, a);
  }
  return far;
}

/// Whether [atom]'s label is one symbol with at most a number, a count or
/// a state beside it, as R², X, Ar, L or a metal, rather than several
/// atoms written out, as COOH, or text of the user's own, as Pol. Its
/// bonds all point at the symbol, as IUPAC's 2008 recommendations ask of
/// atom labels (GR-2.1.5); a bond from each of the first and last
/// characters is for contracted labels (GR-2.3.2).
bool _isOneSymbol(Atom atom) {
  final kind = placeholderOf(atom)?.kind;
  return kind != null && kind != PlaceholderKind.unknown;
}

/// Whether the metal [atomId]'s ligands are written after it, as PdLₙ for
/// LₙPd: on the side away from its bonds, as hydrogens are, so a bond
/// never reads as one to an L. Bonds leaning to the left put them after
/// it, bonds leaning to the right before it, and where the bonds leave
/// the side open, without bonds, straight up or down or balanced, they
/// stay before it as typed, unless reflecting it left to right switched
/// them ([Atom.hydrogensFirst]).
bool _ligandsAfter(Molecule molecule, int atomId) =>
    !(bondsPutHydrogensFirst(molecule, atomId) ??
        !molecule.atoms[atomId]!.hydrogensFirst);

/// Which of a metal's [placeholderSpans] is its symbol, which sits on the
/// atom: after the bracket and the ligands, as the Pd of [LₙPd⁰], or right
/// after the bracket with its [ligandsAfter] it.
int _metalSymbolIndex(Placeholder metal, {bool ligandsAfter = false}) =>
    (metal.bracketed ? 1 : 0) +
    switch (metal.ligands) {
      _ when ligandsAfter => 0,
      null => 0,
      '' => 1,
      _ => 2,
    };

/// How far, in points to the right, the far letter of [atomId]'s label
/// lies from the atom, or 0 when the atom's own letter is the far one.
double _farLetterOffset(Molecule molecule, int atomId, SpanWidth widthOf) =>
    _farLetter(molecule, atomId, widthOf).offset;

/// [_farLetterOffset] with the far letter and its width, or an empty
/// letter when the atom's own letter is the far one.
({double offset, String letter, double width, LabelSpan? span}) _farLetter(
  Molecule molecule,
  int atomId,
  SpanWidth widthOf,
) {
  const none = (offset: 0.0, letter: '', width: 0.0, span: null);
  final label = fullLabel(molecule, atomId);
  // Each character with its span's index, its left and its width, where a
  // stacked span starts over the one before it.
  final characters = <(int, double, double)>[];
  final spanStarts = <double>[];
  var x = 0.0;
  var reach = 0.0;
  for (final (index, span) in label.spans.indexed) {
    x = index > 0 && span.stacked ? spanStarts.last : reach;
    spanStarts.add(x);
    for (final character in span.text.split('')) {
      final width = widthOf(span.withText(character));
      characters.add((index, x, width));
      x += width;
    }
    reach = math.max(reach, x);
  }
  // The last character, a count after the last letter included, as the 2
  // of CO₂: IUPAC's 2008 recommendations have a label's two bonds leave
  // from its first and last characters (GR-2.3.2). Until 24 December 2026
  // it was the last letter on the line, so a bond going on from CO₂ ran
  // over the 2.
  bool unstacked((int, double, double) character) =>
      !label.spans[character.$1].stacked;
  final far = labelWrittenBackwards(molecule, atomId)
      ? characters.indexWhere(unstacked)
      : characters.lastIndexWhere(unstacked);
  if (far < 0 || characters[far].$1 == label.leadIndex) return none;
  final (farSpan, farLeft, farWidth) = characters[far];
  final lead = label.lead;
  final leadCentre =
      spanStarts[label.leadIndex] +
      switch (label.letterOnAtom) {
        null => widthOf(lead) / 2,
        final letter =>
          (letter == 0
                  ? 0
                  : widthOf(lead.withText(lead.text.substring(0, letter)))) +
              widthOf(lead.withText(lead.text[letter])) / 2,
      };
  return (
    offset: farLeft + farWidth / 2 - leadCentre,
    letter: [for (final span in label.spans) span.text].join()[far],
    width: farWidth,
    span: label.spans[farSpan],
  );
}

/// Null for atoms drawn without a label, such as carbons with bonds. Kept
/// for the molecule, as drawing, highlights, boxes and hit tests all ask
/// for every atom's label.
LabelOp? atomLabel(Molecule molecule, int atomId) => _atomLabels.of(
  molecule,
  atomId,
  () => _needsLabel(molecule, atomId) ? drawnLabel(molecule, atomId) : null,
);

final _atomLabels = LayoutCache<Molecule, int, LabelOp?>();

/// [fullLabel] as drawn: without the hydrogens where they go above or below
/// the symbol, drawn by [stackedHydrogens] instead.
LabelOp drawnLabel(Molecule molecule, int atomId) {
  final label = fullLabel(molecule, atomId);
  if (_hydrogensBelow(molecule, atomId) == null) return label;
  final symbol = _symbolSpans(molecule.atoms[atomId]!);
  return _onLetter(
    LabelOp(label.anchor, symbol, leadIndex: symbol.length - 1),
    molecule,
    atomId,
  );
}

/// The element symbol of [atom] as drawn, last, as the span centred on
/// the atom: D or T for hydrogen's isotopes, and for any other isotope its
/// mass number raised before the symbol, as in ¹³C.
List<LabelSpan> _symbolSpans(Atom atom) {
  final symbol = atom.element.symbol;
  return switch ((symbol, atom.isotope)) {
    (_, null) => [LabelSpan(symbol)],
    ('H', 2) => const [LabelSpan('D')],
    ('H', 3) => const [LabelSpan('T')],
    (_, final isotope) => [
      LabelSpan('$isotope', raised: true),
      LabelSpan(symbol),
    ],
  };
}

/// How far [stackedHydrogens] stand from their symbol's baseline. A full line
/// left a wide gap between the capitals, which have no ascenders or
/// descenders to fill it.
const stackedHydrogenSpacing = AcsStyle.fontSize * 0.9;

/// The hydrogens of an atom whose bonds leave no room beside it, as for NH
/// in the middle of a chain, centred above or below its symbol, or null
/// where they go beside it.
LabelOp? stackedHydrogens(Molecule molecule, int atomId) {
  final below = _hydrogensBelow(molecule, atomId);
  if (below == null) return null;
  final count = molecule.hydrogenCount(atomId);
  final anchor = modelToPage(molecule.atoms[atomId]!.position);
  return LabelOp(
    Point2(
      anchor.x,
      anchor.y + (below ? 1 : -1) * stackedHydrogenSpacing,
    ),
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
/// one, with the hydrogens it implies.
LabelOp fullLabel(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final anchor = modelToPage(atom.position);
  if (atom.alias case final alias?) {
    return _aliasLabel(molecule, atomId, anchor, alias);
  }
  if (shownAsMe(molecule, atomId)) {
    return _aliasLabel(molecule, atomId, anchor, 'Me');
  }
  final count = molecule.hydrogenCount(atomId);
  final symbol = _symbolSpans(atom);
  final hydrogens = [
    if (count > 0) const LabelSpan('H'),
    if (count > 1) LabelSpan('$count', subscript: true),
  ];
  return _onLetter(
    _hydrogensOnLeft(molecule, atomId)
        ? LabelOp(
            anchor,
            [...hydrogens, ...symbol],
            leadIndex: hydrogens.length + symbol.length - 1,
          )
        : LabelOp(
            anchor,
            [...symbol, ...hydrogens],
            leadIndex: symbol.length - 1,
          ),
    molecule,
    atomId,
  );
}

/// [label] with the letter of its symbol that the bonds point at on the
/// atom, where the symbol has more than one, as Cl: the first, or the last
/// for a label at the left end of its bonds, as IUPAC's 2008
/// recommendations ask (GR-2.1.5), and the whole symbol where bonds go
/// off to both sides, as the four of a Se drawn as a cross, which they
/// call highly symmetric, or where there are none. Bonds to both sides
/// that aren't balanced count as that too: with the first letter on the
/// atom, a bond to the right would pass all of the second. Until 24 December 2026 the whole symbol was
/// centred on the atom whatever its bonds, so less showed of a bond to Cl
/// or Br than of one to O, and Cl–Cl needed a longer bond to show at all.
LabelOp _onLetter(LabelOp label, Molecule molecule, int atomId) {
  final lead = label.lead;
  if (label.centred || lead.small || lead.text.length < 2) return label;
  final last = _lastLetterOnAtom(molecule, atomId);
  if (last == null) return label;
  return LabelOp(
    label.anchor,
    label.spans,
    leadIndex: label.leadIndex,
    letterOnAtom: last ? lead.text.length - 1 : 0,
  );
}

/// Whether the last letter of [atomId]'s symbol sits on the atom rather
/// than the first: where bonds go off to the right and none to the left.
/// Null where the whole symbol does: without bonds, with bonds to both
/// sides, or with several that all go straight up or down.
bool? _lastLetterOnAtom(Molecule molecule, int atomId) {
  final at = molecule.atoms[atomId]!.position;
  var left = false;
  var right = false;
  var bonds = 0;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final offset =
        molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!.position -
        at;
    if (offset.length == 0) continue;
    final unit = offset.unit;
    bonds++;
    // Steeper bonds count for neither side, as for stacked hydrogens.
    if (unit.x < -0.3) left = true;
    if (unit.x > 0.3) right = true;
  }
  if (bonds == 0 || left && right) return null;
  if (right) return true;
  return left || bonds == 1 ? false : null;
}

/// Without bonds, or with bonds straight up or down or balanced on both
/// sides, hydrogens go where they were typed, as in H₂O, and otherwise on
/// the right, where they're read after the symbol.
bool _hydrogensOnLeft(Molecule molecule, int atomId) =>
    bondsPutHydrogensFirst(molecule, atomId) ??
    molecule.atoms[atomId]!.hydrogensFirst;

/// ACS style writes hydrogens on the side away from the bonds, as in
/// HO–CH₂ or H₃C–, so bonds don't run into them. Null where the bonds
/// leave the side open: none, straight up or down, or balanced.
bool? bondsPutHydrogensFirst(Molecule molecule, int atomId) {
  final position = molecule.atoms[atomId]!.position;
  var lean = 0.0;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final bond = molecule.bonds[bondId]!;
    final other = bond.begin == atomId ? bond.end : bond.begin;
    final offset = molecule.atoms[other]!.position - position;
    if (offset.length > 0) lean += offset.unit.x;
  }
  // Leaves out rounding noise from bonds drawn straight up or down.
  if (lean.abs() <= 1e-6) return null;
  return lean > 0;
}

/// Carbons with bonds go unlabelled unless something about them differs from
/// a plain carbon, so whatever the user set stays visible. A charge or a
/// radical alone doesn't count: it's drawn beside the bare vertex, as in
/// ACS style.
bool _needsLabel(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  if (isAttachmentPoint(atom)) return molecule.bondIdsOf(atomId).isEmpty;
  return atom.alias != null ||
      atom.element.symbol != 'C' ||
      molecule.bondIdsOf(atomId).isEmpty ||
      (atom.explicitHydrogens != null &&
          !_isCircledRingCh(molecule, atomId)) ||
      atom.isotope != null ||
      _labelledEnd(molecule, atomId);
}

/// Whether [atomId] is a CH between two single bonds of a ring drawn with
/// a circle, its hydrogen fixed, as Aromatise leaves the carbon of a ring
/// only aromatic as an ion, such as ferrocene's C₅H₅. It's drawn as a plain
/// corner like the ring's other CHs, with or without its charge.
bool _isCircledRingCh(Molecule molecule, int atomId) {
  final bondIds = molecule.bondIdsOf(atomId);
  return molecule.atoms[atomId]!.explicitHydrogens == 1 &&
      bondIds.length == 2 &&
      bondIds.every((id) => molecule.bonds[id]!.order == BondOrder.single) &&
      _circledAtoms(molecule).contains(atomId);
}

/// The atoms of [circledRings], kept for each molecule, as labels are
/// looked up many times while drawing it.
Set<int> _circledAtoms(Molecule molecule) => _circledAtomsOf[molecule] ??= {
  for (final ring in circledRings(molecule, missingCharges: true)) ...ring,
};

final _circledAtomsOf = Expando<Set<int>>();

/// Whether [bondEndLabels] labels [atomId] as the free end of a chain: a
/// plain carbon with one bond. Me labels them all too, writing the ends
/// that aren't methyls with their hydrogens, such as CH₂⁺ or =CH₂, as a bare
/// end among the Me labels looks left out.
bool _labelledEnd(Molecule molecule, int atomId) =>
    bondEndLabels != BondEnds.nothing && _isPlainEnd(molecule, atomId);

/// Whether [atomId] is a methyl that [bondEndLabels] writes as Me.
bool shownAsMe(Molecule molecule, int atomId) =>
    bondEndLabels == BondEnds.methyl &&
    _isPlainEnd(molecule, atomId) &&
    molecule.atoms[atomId]!.charge == 0 &&
    molecule.hydrogenCount(atomId) == 3;

bool _isPlainEnd(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  return atom.alias == null &&
      atom.element.symbol == 'C' &&
      atom.explicitHydrogens == null &&
      atom.isotope == null &&
      molecule.bondIdsOf(atomId).length == 1;
}

/// Free text starts at its atom, as ChemDraw places it, or ends there when
/// the bonds go to the right, so it runs away from them: the first letter
/// sits on the atom, or the last one that isn't a subscript. Text with no
/// bonds stays centred. A group ChemKova knows is written the other way
/// round when its bonds go to the right, as OMe becomes MeO, so the atom
/// it's bonded through stays next to the bond, whichever way it was typed.
/// Text without a reading has no such atom, so where no end can face its
/// bonds it's centred, as without bonds (see [_noEndFacesBonds]).
/// Otherwise it's placed as a group is, so a link in a chain such as
/// –Pol– passes its bond on from its far letter, as CO₂ does.
LabelOp _aliasLabel(
  Molecule molecule,
  int atomId,
  Point2 anchor,
  String alias,
) {
  if (findPlaceholders(alias) case (:final placeholder, :final count)?) {
    final metal = placeholder.kind == PlaceholderKind.metal;
    final ligandsAfter = metal && _ligandsAfter(molecule, atomId);
    return _onLetter(
      LabelOp(
        anchor,
        placeholderSpans(placeholder, count: count, ligandsAfter: ligandsAfter),
        leadIndex: metal
            ? _metalSymbolIndex(placeholder, ligandsAfter: ligandsAfter)
            : 0,
      ),
      molecule,
      atomId,
    );
  }
  final atEnd = labelWrittenBackwards(molecule, atomId);
  // With its bonds, as without any (CH₃)₂CO is acetone, written as typed,
  // rather than the link, written OC(CH₃)₂.
  final group = findAbbreviation(
    alias,
    charge: molecule.atoms[atomId]!.charge,
    bonds: molecule.bondIdsOf(atomId).length,
  );
  final written = switch (group) {
    null => alias,
    _ when atEnd => group.reversed,
    _ => group.name,
  };
  final spans = _aliasSpans(
    written,
    massNumbers: group?.massNumbersIn(written) ?? const [],
  );
  // Without bonds no letter is the one a bond meets, so text without a
  // reading is centred as a whole, whatever is raised or lowered in it.
  // Text with one has its first part on the atom, or written the other way
  // round its last, so its electron pairs go to the end it turned to, as
  // in Ph₃P: for :PPh₃.
  if (molecule.bondIdsOf(atomId).isEmpty) {
    return LabelOp(
      anchor,
      spans,
      leadIndex: group != null && written != group.name
          ? math.max(0, spans.lastIndexWhere((span) => !span.small))
          : 0,
      centred: group == null,
    );
  }
  if (group == null && _noEndFacesBonds(molecule, atomId)) {
    return LabelOp(anchor, spans);
  }
  final characters = [
    for (final span in spans)
      for (final (i, character) in span.text.split('').indexed)
        LabelSpan(
          character,
          subscript: span.subscript,
          raised: span.raised,
          stacked: span.stacked && i == 0,
        ),
  ];
  final lead = atEnd
      ? group?.reversedLead ??
            characters.lastIndexWhere((span) => !span.small)
      : characters.indexWhere((span) => !span.small);
  if (lead < 0) return LabelOp(anchor, spans);
  // Its first or last letter sits on the atom, also of an element symbol,
  // as the S of SiMe₃ or the i of Me₃Si, as bonds point at the first letter
  // of a label, or the last of one at the left end of its bond (GR-2.1.5
  // of IUPAC's 2008 recommendations), so a slanted bond leaves from that
  // letter rather than passing over the e of a centred Me. An element
  // symbol stays one part all the same. Ac, Pr, Ts and Ar are groups
  // here, not elements.
  bool isLower(int i) =>
      i >= 0 &&
      i < characters.length &&
      !characters[i].small &&
      RegExp('[a-z]').hasMatch(characters[i].text);
  bool isUpper(int i) =>
      i >= 0 &&
      i < characters.length &&
      !characters[i].small &&
      RegExp('[A-Z]').hasMatch(characters[i].text);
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
  ], leadIndex: before.length, letterOnAtom: end - start > 1 ? lead - start : null);
}

/// Whether no end of [atomId]'s label can face its bonds: they all go
/// straight up or down, leaving out rounding noise, as
/// `labelWrittenBackwards` does, or one goes off to the left, so the label
/// reads from its atom, and more than one to the right, where only one can
/// leave from its far letter.
bool _noEndFacesBonds(Molecule molecule, int atomId) {
  final at = molecule.atoms[atomId]!.position;
  var left = 0;
  var right = 0;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final other =
        molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!.position;
    final dx = other.x - at.x;
    if (dx.abs() <= 1e-6 * other.distanceTo(at)) continue;
    if (dx < 0) {
      left++;
    } else {
      right++;
    }
  }
  return left == 0 && right == 0 || left > 0 && right > 1;
}

/// Neighbouring characters merged into spans again, where they're on the
/// line, subscripts or raised alike, unless the second starts a stack.
List<LabelSpan> _joined(Iterable<LabelSpan> characters) {
  final spans = <LabelSpan>[];
  for (final character in characters) {
    if (spans.isNotEmpty &&
        !character.stacked &&
        spans.last.subscript == character.subscript &&
        spans.last.raised == character.raised) {
      spans.last = spans.last.withText(spans.last.text + character.text);
    } else {
      spans.add(character);
    }
  }
  return spans;
}

/// Free text as drawn. Digits are almost always counts, as in CF3 or
/// (CH2)2, so they're drawn as subscripts, except the [massNumbers] of a
/// formula with isotopes, as the 13 of 13CH3, which are raised before
/// their symbol, as ¹³CH₃. ^ and _ raise or lower what comes after them,
/// as in texts (see [labelScripts]), so R_2 is two R groups, R₂, and R^2
/// is R², and a raised part right after a lowered one, or the other way
/// round, is stacked on it, as in R₂², though never a mass number, which
/// belongs to the symbol after it, as in H₃¹³C.
List<LabelSpan> _aliasSpans(
  String alias, {
  List<(int, int)> massNumbers = const [],
}) {
  final scripts = labelCharScripts(alias);
  final massNumberAt = List.filled(alias.length, false);
  for (final (start, end) in massNumbers) {
    for (var i = start; i < end; i++) {
      scripts[i] = TextScript.superscript;
      massNumberAt[i] = true;
    }
  }
  final spans = <LabelSpan>[];
  var lastMassNumber = false;
  for (final (i, script) in scripts.indexed) {
    if (script == null) continue;
    final text = alias[i];
    final subscript = script == TextScript.subscript;
    final raised = script == TextScript.superscript;
    final stacked =
        spans.isNotEmpty &&
        !spans.last.stacked &&
        !massNumberAt[i] &&
        !lastMassNumber &&
        (subscript && spans.last.raised || raised && spans.last.subscript);
    if (spans.isNotEmpty &&
        !stacked &&
        spans.last.subscript == subscript &&
        spans.last.raised == raised &&
        lastMassNumber == massNumberAt[i]) {
      spans.last = spans.last.withText(spans.last.text + text);
    } else {
      spans.add(
        LabelSpan(text, subscript: subscript, raised: raised, stacked: stacked),
      );
    }
    lastMassNumber = massNumberAt[i];
  }
  return spans;
}

/// R groups as ACS style writes them, with numbers raised, as in R¹, since
/// a subscript would read as a count, and primes as ′ rather than the
/// apostrophes they're typed and kept as. The R sits on the atom. A
/// [count] above 1 is a subscript, under the number, as in R₂². A metal's
/// ligands come before it as typed, as in LₙPd⁽⁰⁾, or with [ligandsAfter]
/// after it and its state, as in Pd⁽⁰⁾Lₙ. Free text ChemKova doesn't know
/// is drawn as other free text is.
List<LabelSpan> placeholderSpans(
  Placeholder placeholder, {
  int count = 1,
  bool ligandsAfter = false,
}) => [
  ...switch (placeholder.kind) {
    PlaceholderKind.rGroup => [
      const LabelSpan('R'),
      if (placeholder.primes > 0) LabelSpan('′' * placeholder.primes),
    ],
    PlaceholderKind.halogen => const [LabelSpan('X')],
    PlaceholderKind.aryl => const [LabelSpan('Ar')],
    PlaceholderKind.metal => () {
      final ligands = [
        if (placeholder.ligands case final ligands?) ...[
          const LabelSpan('L'),
          if (ligands.isNotEmpty)
            LabelSpan(ligands.replaceAll('-', '−'), subscript: true),
        ],
      ];
      return [
        if (placeholder.bracketed) const LabelSpan('['),
        if (!ligandsAfter) ...ligands,
        LabelSpan(placeholder.symbol!),
        if (placeholder.oxidationState case final state?)
          placeholder.stateInParentheses
              ? LabelSpan('($state)', raised: placeholder.stateRaised)
              : LabelSpan(state, raised: true),
        if (ligandsAfter) ...ligands,
        if (placeholder.bracketed) const LabelSpan(']'),
      ];
    }(),
    PlaceholderKind.ligand => const [LabelSpan('L')],
    PlaceholderKind.unknown => _aliasSpans(placeholder.label),
  },
  if (placeholder.number case final number?)
    LabelSpan('$number', raised: true),
  if (count > 1)
    LabelSpan(
      '$count',
      subscript: true,
      stacked: placeholder.number != null,
    ),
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
  Set<int> delocalised,
  SpanWidth widthOf,
) {
  final ends = {
    for (final id in molecule.bonds.keys)
      id: _endsOf(molecule, id, positions, widthOf),
  };
  final drawn = {
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      id: _bondLines(
        molecule,
        bond,
        ends[id]!,
        labelled,
        delocalised: delocalised.contains(id),
      ),
  };
  final ids = molecule.bonds.keys.toList();
  // Bonds can only cross where the boxes round them overlap, which rules
  // out nearly every pair of a large drawing at once.
  final boxes = [
    for (final bond in molecule.bonds.values)
      (
        molecule.atoms[bond.begin]!.position,
        molecule.atoms[bond.end]!.position,
      ),
  ];
  bool apart(int i, int j) {
    final ((a, b), (c, d)) = (boxes[i], boxes[j]);
    return math.max(a.x, b.x) < math.min(c.x, d.x) ||
        math.max(c.x, d.x) < math.min(a.x, b.x) ||
        math.max(a.y, b.y) < math.min(c.y, d.y) ||
        math.max(c.y, d.y) < math.min(a.y, b.y);
  }

  for (var i = 0; i < ids.length; i++) {
    for (var j = i + 1; j < ids.length; j++) {
      if (apart(i, j) || !bondsCross(molecule, ids[i], ids[j])) continue;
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
  if (first.begin == second.begin ||
      first.begin == second.end ||
      first.end == second.begin ||
      first.end == second.end) {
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

/// A [delocalised] bond is drawn as a single line, whatever its order, as
/// [_delocalisation] draws its π bonds. [Bond.dashedLines] of a double or
/// triple bond are dashed as a transition-state bond is: first a double
/// bond's second line or one outer line of a triple bond, on the side
/// [dashedLineSide] gives, then a triple bond's other outer line, and the
/// line from atom to atom last.
List<DrawOp> _bondLines(
  Molecule molecule,
  Bond bond,
  Map<int, Point2> positions,
  Set<int> labelled, {
  bool delocalised = false,
}) {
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
  if (delocalised) return [LineOp(from, to)];
  final dashedLines = bond.order.value - bond.solidLines;
  List<LineOp> dashedIf(bool dashed, LineOp line) =>
      dashed ? _dashes(line.from, line.to) : [line];
  switch (bond.order) {
    case BondOrder.single:
      return [LineOp(from, to)];
    case BondOrder.transitionState:
      return _dashes(from, to);
    case BondOrder.hydrogenBond:
      return _dots(from, to);
    case BondOrder.triple:
      // One dashed line goes where a double bond's second line would.
      final dashedSide = _doubleBondSide(molecule, bond, positions) < 0
          ? -1
          : 1;
      return [
        ...dashedIf(dashedLines == 3, LineOp(from, to)),
        for (final side in [-1, 1])
          ...dashedIf(
            dashedLines >= 2 || dashedLines == 1 && side == dashedSide,
            shifted(side * spacing),
          ),
      ];
    case BondOrder.double:
      // A bond centred for want of neighbours stays centred with a dashed
      // line, whose side then only says which line it is.
      final side =
          _centredAtLabels(molecule, bond, beginLabelled, endLabelled) ||
              dashedLines > 0 &&
                  _doubleBondSide(molecule, bond, positions, stored: false) ==
                      0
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

        final dashedSide = bond.doubleBondSide == DoubleBondSide.left ? -1 : 1;
        return [
          for (final side in [-1, 1])
            ...dashedIf(
              dashedLines == 2 || dashedLines == 1 && side == dashedSide,
              centred(side * spacing / 2),
            ),
        ];
      }
      // At a label it stops short as the bond does, as in pyridine's C=N.
      double inset(int atomId) => labelled.contains(atomId)
          ? 0
          : _innerLineInset(
              molecule,
              bond,
              atomId,
              positions,
              normal * side.toDouble(),
            );
      return [
        ...dashedIf(dashedLines == 2, LineOp(from, to)),
        ...dashedIf(
          dashedLines > 0,
          shifted(
            side * spacing,
            inset: inset(bond.begin),
            endInset: inset(bond.end),
          ),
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

/// Dots along the bond for a hydrogen bond, as IUPAC's 2008
/// recommendations draw partial bonds (GR-1.8): twice a line width across,
/// so they stay visible, and a hash spacing apart, which leaves gaps of
/// about two line widths, as GR-1.3 asks, at least three, one at each end.
List<DrawOp> _dots(Point2 from, Point2 to) {
  final count = math.max(
    2,
    (from.distanceTo(to) / AcsStyle.hashSpacing).round(),
  );
  final step = (to - from) * (1 / count);
  return [
    for (var i = 0; i <= count; i++)
      dotOp(from + step * i.toDouble(), AcsStyle.lineWidth),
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

/// Whether a double bond is centred for its labels, as a carbonyl's C=O is:
/// one with a label at either end, unless it's in a ring, whose inside its
/// second line goes to as for any ring bond, as pyridine's C=N in ChemDraw.
bool _centredAtLabels(
  Molecule molecule,
  Bond bond,
  bool beginLabelled,
  bool endLabelled,
) =>
    (beginLabelled || endLabelled) &&
    smallestRingThrough(molecule, bond.begin, bond.end) == null;

/// The side a double bond's second line is drawn on, or null where it's
/// centred, as beside labels outside rings or without neighbours.
DoubleBondSide? drawnDoubleBondSide(Molecule molecule, int bondId) {
  final bond = molecule.bonds[bondId];
  if (bond == null || bond.order != BondOrder.double) return null;
  if (_centredAtLabels(
    molecule,
    bond,
    _needsLabel(molecule, bond.begin),
    _needsLabel(molecule, bond.end),
  )) {
    return null;
  }
  if (bond.delocalised && delocalisedBonds(molecule).contains(bondId)) {
    return null;
  }
  final positions = {
    for (final MapEntry(:key, :value) in molecule.atoms.entries)
      key: modelToPage(value.position),
  };
  if (bond.dashedLines > 0 &&
      _doubleBondSide(molecule, bond, positions, stored: false) == 0) {
    return null;
  }
  return switch (_doubleBondSide(molecule, bond, positions)) {
    -1 => DoubleBondSide.left,
    1 => DoubleBondSide.right,
    _ => null,
  };
}

/// The side of the first dashed line of a double or triple bond drawn with
/// dashed lines, or null for other bonds: a double bond's second line, or
/// where its two lines are centred, the one [Bond.doubleBondSide] names or
/// else the right one, and for a triple bond the outer line on the side a
/// double bond's second line would take.
DoubleBondSide? dashedLineSide(Molecule molecule, int bondId) {
  final bond = molecule.bonds[bondId];
  if (bond == null ||
      bond.order.value < 2 ||
      bond.dashedLines == 0 ||
      bond.delocalised && delocalisedBonds(molecule).contains(bondId)) {
    return null;
  }
  if (bond.order == BondOrder.double &&
      _centredAtLabels(
        molecule,
        bond,
        _needsLabel(molecule, bond.begin),
        _needsLabel(molecule, bond.end),
      )) {
    return bond.doubleBondSide ?? DoubleBondSide.right;
  }
  final positions = {
    for (final MapEntry(:key, :value) in molecule.atoms.entries)
      key: modelToPage(value.position),
  };
  return _doubleBondSide(molecule, bond, positions) < 0
      ? DoubleBondSide.left
      : DoubleBondSide.right;
}

/// Puts the second line where [Bond.doubleBondSide] says, unless [stored] is
/// false, or else inside the
/// smallest ring the bond is in, or else on the side with more neighbouring
/// atoms. Counting neighbours alone ties for ring bonds with substituents on
/// both atoms, as in hexafluorobenzene. Returns 0 to centre the bond only
/// when it has no neighbours off its axis. On a tie it still picks a side,
/// because a centred bond leaves its neighbours meeting it between the
/// lines. The sign is that of the cross product in page coordinates, whose y
/// points down, so the molfile's left is -1.
int _doubleBondSide(
  Molecule molecule,
  Bond bond,
  Map<int, Point2> positions, {
  bool stored = true,
}) {
  switch (stored ? bond.doubleBondSide : null) {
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

/// How delocalised bonds show their π electrons: a circle in each aromatic
/// ring drawn with one, as is usual for benzene, and a curve along the other
/// delocalised bonds, as for the allyl cation or a carboxylate, which is part
/// of the ring's circle where they all lie in one ring, as for the
/// cyclohexadienyl cation of an electrophilic substitution. Solid, as
/// chemists sketch them; a charge spread over them goes inside, at
/// [chargeSpots] (see [_chargeSpots]).
typedef _Delocalisation = ({
  Set<int> bonds,
  List<DrawOp> ops,
  Map<int, Point2> chargeSpots,
});

_Delocalisation _delocalisation(
  Molecule molecule,
  Map<int, Point2> positions,
  Set<int> labelled, {
  bool dashed = false,
}) {
  List<LineOp> line(List<Point2> points) =>
      dashed ? _dashedLine(points) : _line(points);
  final delocalised = delocalisedBonds(molecule);
  if (delocalised.isEmpty) {
    return (bonds: delocalised, ops: const [], chargeSpots: const {});
  }
  final ops = <DrawOp>[];
  final spots = <(Iterable<int>, Point2)>[];
  final covered = <int>{};
  for (final ring in circledRings(molecule, missingCharges: true)) {
    final bonds = ringBonds(molecule, ring);
    if (!bonds.every(delocalised.contains)) continue;
    covered.addAll(bonds);
    final (centre, radius) = _ringCircle(ring, positions, labelled);
    if (radius <= 0) continue;
    ops.add(CircleOp(centre, radius));
    spots.add((ring, centre));
  }
  final rings = findRings(molecule);
  for (final path in _delocalisedPaths(
    molecule,
    delocalised.difference(covered),
  )) {
    final closed = path.first == path.last;
    final ring = _ringAlong(rings, path);
    if (ring != null) {
      final (centre, radius) = _ringCircle(ring, positions, labelled);
      if (radius <= 0) continue;
      ops.addAll(line(_arc(path, centre, radius, positions)));
      spots.add((path, centre));
    } else if (!closed) {
      final curve = _curveAlong(molecule, path, positions, labelled);
      ops.addAll(line(curve));
      spots.add((path, _insideCurve(curve)));
    }
  }
  return (
    bonds: delocalised,
    ops: ops,
    chargeSpots: _chargeSpots(molecule, spots),
  );
}

/// Where the charge of each of [spots]' atoms goes: the spot of the one
/// curve or circle it's on that has no other charged atom, as the charge is
/// spread over all of it. Charges that were dragged keep their direction.
Map<int, Point2> _chargeSpots(
  Molecule molecule,
  List<(Iterable<int>, Point2)> spots,
) {
  final result = <int, Point2>{};
  for (final (atomIds, spot) in spots) {
    final charged = {
      for (final id in atomIds)
        if (molecule.atoms[id]!.charge != 0 &&
            molecule.atoms[id]!.chargeAngle == null)
          id,
    };
    if (charged.length != 1) continue;
    result.putIfAbsent(charged.single, () => spot);
  }
  return result;
}

/// The middle of what [curve] encloses: halfway from its middle to the
/// middle of the line between its ends, as for a U-shaped chain, but at
/// least a sign's width inside it, as for the shallow bend of an allyl
/// cation.
Point2 _insideCurve(List<Point2> curve) {
  final lengths = [0.0];
  for (var i = 1; i < curve.length; i++) {
    lengths.add(lengths.last + curve[i - 1].distanceTo(curve[i]));
  }
  final half = lengths.last / 2;
  var i = 1;
  while (i < curve.length - 1 && lengths[i] < half) {
    i++;
  }
  final piece = lengths[i] - lengths[i - 1];
  final t = piece > 0 ? (half - lengths[i - 1]) / piece : 0.0;
  final middle = curve[i - 1] + (curve[i] - curve[i - 1]) * t;
  final across = (curve.first + curve.last) * 0.5 - middle;
  if (across.length == 0) return middle;
  const room = ChargeLayout.signHalfSize + ChargeLayout.vertexGap / 2;
  return middle + across.unit * math.max(room, across.length / 2);
}

/// How far an aromatic ring's circle reaches towards its bonds, as a share
/// of the distance from its middle to the nearest one. ACS settings don't
/// size it, so it follows ChemDraw's look.
const _circleShare = 0.65;

/// The middle of [ring] and the radius of its circle, kept clear of its
/// labels, such as pyridine's N, by the ACS margin.
(Point2, double) _ringCircle(
  List<int> ring,
  Map<int, Point2> positions,
  Set<int> labelled,
) {
  final corners = [for (final id in ring) positions[id]!];
  final centre =
      corners.reduce((a, b) => a + b) * (1 / corners.length.toDouble());
  var radius = double.infinity;
  for (var i = 0; i < corners.length; i++) {
    final inside = distanceToSegment(
      centre,
      corners[i],
      corners[(i + 1) % corners.length],
    );
    radius = math.min(radius, inside * _circleShare);
  }
  for (final (i, id) in ring.indexed) {
    if (!labelled.contains(id)) continue;
    radius = math.min(
      radius,
      corners[i].distanceTo(centre) - _labelClearance - AcsStyle.marginWidth,
    );
  }
  return (centre, radius);
}

/// The smallest of [rings] that holds every atom of [path], or null.
List<int>? _ringAlong(List<List<int>> rings, List<int> path) {
  final atoms = path.toSet();
  List<int>? best;
  for (final ring in rings) {
    if (!ring.toSet().containsAll(atoms)) continue;
    if (best == null || ring.length < best.length) best = ring;
  }
  return best;
}

/// [bonds] split into paths of atoms, each running from an atom where they
/// branch or end to the next one, so a branched system, such as a
/// guanidinium ion's, gets a curve along each branch. A closed loop starts
/// and ends at the same atom.
List<List<int>> _delocalisedPaths(Molecule molecule, Set<int> bonds) {
  final around = <int, List<int>>{};
  for (final id in bonds) {
    final bond = molecule.bonds[id]!;
    around.putIfAbsent(bond.begin, () => []).add(id);
    around.putIfAbsent(bond.end, () => []).add(id);
  }
  final used = <int>{};
  List<int> walk(int start, int firstBond) {
    final path = [start];
    var at = start;
    var bondId = firstBond;
    while (used.add(bondId)) {
      at = molecule.bonds[bondId]!.otherAtom(at);
      path.add(at);
      final onward = around[at]!;
      if (onward.length != 2 || at == start) break;
      bondId = onward.first == bondId ? onward.last : onward.first;
    }
    return path;
  }

  final paths = <List<int>>[];
  final ends = [
    for (final MapEntry(:key, :value) in around.entries)
      if (value.length != 2) key,
  ]..sort();
  for (final atomId in ends) {
    for (final bondId in around[atomId]!) {
      if (!used.contains(bondId)) paths.add(walk(atomId, bondId));
    }
  }
  for (final bondId in bonds) {
    if (!used.contains(bondId)) {
      paths.add(walk(molecule.bonds[bondId]!.begin, bondId));
    }
  }
  return paths;
}

/// Points along the circle round [centre] from [path]'s first atom to its
/// last, the way the path runs, or all the way round for a closed one.
List<Point2> _arc(
  List<int> path,
  Point2 centre,
  double radius,
  Map<int, Point2> positions,
) {
  final angles = [for (final id in path) (positions[id]! - centre).angle];
  var sweep = 0.0;
  for (var i = 1; i < angles.length; i++) {
    var step = angles[i] - angles[i - 1];
    while (step > math.pi) {
      step -= 2 * math.pi;
    }
    while (step <= -math.pi) {
      step += 2 * math.pi;
    }
    sweep += step;
  }
  final count = math.max(8, (sweep.abs() * radius / 0.5).ceil());
  return [
    for (var i = 0; i <= count; i++)
      centre + unitAt(angles.first + sweep * i / count) * radius,
  ];
}

/// Points along a curve beside [path], a bond spacing off it, as a double
/// bond's second line is, on the side its bends turn to, rounded at each
/// atom on the way. It stops short of its end atoms as a double bond's
/// inner line does, or of their labels.
List<Point2> _curveAlong(
  Molecule molecule,
  List<int> path,
  Map<int, Point2> positions,
  Set<int> labelled,
) {
  const spacing = AcsStyle.bondSpacing;
  final points = [for (final id in path) positions[id]!];
  final normals = [
    for (var i = 1; i < points.length; i++)
      (points[i] - points[i - 1]).unit.perpendicular,
  ];
  var side = 0.0;
  for (var i = 1; i < points.length - 1; i++) {
    final inside = (points[i - 1] + points[i + 1]) * 0.5 - points[i];
    side += normals[i - 1].dot(inside).sign;
  }
  if (side == 0) {
    // A straight path, or a zigzag that turns both ways as often, goes on
    // the side with more of the structure's other atoms, as a double
    // bond's second line does.
    for (final (i, id) in path.indexed) {
      for (final bondId in molecule.bondIdsOf(id)) {
        final other = molecule.bonds[bondId]!.otherAtom(id);
        if (path.contains(other)) continue;
        final normal = normals[math.min(i, normals.length - 1)];
        side += normal.dot(positions[other]! - points[i]).sign;
      }
    }
  }
  final sign = side < 0 ? -1.0 : 1.0;
  final offset = <Point2>[];
  for (var i = 0; i < points.length; i++) {
    if (i == 0 || i == points.length - 1) {
      final normal = normals[i == 0 ? 0 : normals.length - 1];
      final along = i == 0
          ? points[1] - points[0]
          : points[i - 1] - points[i];
      final inset = labelled.contains(path[i])
          ? _labelClearance
          : spacing / math.sqrt(3);
      offset.add(points[i] + normal * (spacing * sign) + along.unit * inset);
      continue;
    }
    final a = normals[i - 1];
    final b = normals[i];
    final miter = 1 + a.dot(b);
    offset.add(
      points[i] +
          (miter.abs() < 1e-6 ? a : (a + b) * (1 / miter)) * (spacing * sign),
    );
  }
  final curve = [offset.first];
  for (var i = 1; i < offset.length - 1; i++) {
    final start = (offset[i - 1] + offset[i]) * 0.5;
    final end = (offset[i] + offset[i + 1]) * 0.5;
    curve.add(start);
    const steps = 10;
    for (var step = 1; step < steps; step++) {
      final t = step / steps;
      curve.add(
        start * ((1 - t) * (1 - t)) +
            offset[i] * (2 * (1 - t) * t) +
            end * (t * t),
      );
    }
    curve.add(end);
  }
  curve.add(offset.last);
  return curve;
}

/// Where [atomId]'s charge goes when it's placed automatically, inside the
/// curve or circle of the delocalised bonds it's on, in page coordinates, or
/// null where it goes beside the atom. Its [Atom.chargeAngle] is ignored,
/// so a dragged charge can snap back there.
Point2? delocalisedChargeSpot(Molecule molecule, int atomId) {
  if (!molecule
      .bondIdsOf(atomId)
      .any((id) => molecule.bonds[id]!.delocalised)) {
    return null;
  }
  final atom = molecule.atoms[atomId]!;
  final placed = atom.chargeAngle == null
      ? molecule
      : molecule.replaceAtom(
          atomId,
          Atom(
            atom.element,
            position: atom.position,
            charge: atom.charge,
            isotope: atom.isotope,
            radical: atom.radical,
            explicitHydrogens: atom.explicitHydrogens,
            alias: atom.alias,
            hydrogensFirst: atom.hydrogensFirst,
          ),
        );
  return _delocalisation(
    placed,
    {
      for (final MapEntry(:key, :value) in placed.atoms.entries)
        key: modelToPage(value.position),
    },
    {
      for (final id in placed.atoms.keys)
        if (_needsLabel(placed, id)) id,
    },
  ).chargeSpots[atomId];
}

/// A line through [points], as short straight pieces, which round caps join
/// smoothly.
List<LineOp> _line(List<Point2> points) => [
  for (var i = 1; i < points.length; i++) LineOp(points[i - 1], points[i]),
];

/// Dashes along the line through [points], spaced as a partial bond's, with
/// a dash at each end. Each dash's ends come from its number, not from
/// steps added up along the line, which rounding could stall.
List<LineOp> _dashedLine(List<Point2> points) {
  const period = AcsStyle.hashSpacing;
  // Round caps make each dash half a line width longer at both ends.
  final dash = math.max(0.0, period / 2 - AcsStyle.lineWidth);
  final lengths = [0.0];
  for (var i = 1; i < points.length; i++) {
    lengths.add(lengths.last + points[i - 1].distanceTo(points[i]));
  }
  final total = lengths.last;
  if (total <= dash) return const [];
  final count = math.max(1, (total / period).round());
  final step = (total - dash) / count;

  Point2 pointAt(int segment, double at) {
    final from = lengths[segment - 1];
    final length = lengths[segment] - from;
    final t = length > 0 ? ((at - from) / length).clamp(0.0, 1.0) : 0.0;
    return points[segment - 1] + (points[segment] - points[segment - 1]) * t;
  }

  final lines = <LineOp>[];
  var segment = 1;
  for (var i = 0; i <= count; i++) {
    final start = step * i;
    final end = start + dash;
    while (segment < points.length - 1 && lengths[segment] <= start) {
      segment++;
    }
    var from = pointAt(segment, start);
    var corner = segment;
    while (corner < points.length - 1 && lengths[corner] < end) {
      lines.add(LineOp(from, points[corner]));
      from = points[corner];
      corner++;
    }
    lines.add(LineOp(from, pointAt(corner, end)));
  }
  return lines;
}

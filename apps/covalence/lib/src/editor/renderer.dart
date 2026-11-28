import 'dart:math' as math;

import 'package:covalence_core/covalence_core.dart';

import 'acs_style.dart';
import 'arrow_layout.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'warnings.dart';

/// Roughly half a capital letter's height plus the ACS margin, so bonds stop
/// short of atom labels.
const _labelClearance = AcsStyle.fontSize * 0.36 + AcsStyle.marginWidth;

/// [editedAtomId] leaves out that atom's label and charge, because a preview
/// of the label being typed is drawn instead, and its warnings, whose
/// highlights would fit the old label rather than the preview.
/// [circledCharges] draws charges in circles.
List<DrawOp> renderMolecule(
  Molecule molecule, {
  int? editedAtomId,
  bool circledCharges = false,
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
      if (warning.atomId != editedAtomId)
        if (warning.bondIds.isEmpty)
          ValenceWarningOp(
            AtomFrame(
              positions[warning.atomId]!,
              atomLabel(molecule, warning.atomId),
            ),
          )
        else
          for (final bondId in warning.bondIds) _bondWarning(molecule, bondId),
    for (final ops in _bondsWithGaps(molecule, positions, labelled).values)
      ...ops,
    for (final id in labelled)
      if (id != editedAtomId) atomLabel(molecule, id)!,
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
/// drawn instead while it's typed.
List<DrawOp> renderDocument(
  Document document, {
  int? editedAtomId,
  int? editedTextId,
  bool circledCharges = false,
}) => [
  ...renderMolecule(
    document.molecule,
    editedAtomId: editedAtomId,
    circledCharges: circledCharges,
  ),
  for (final arrow in document.arrows.values) ...arrowOps(arrow),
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
AtomHighlightOp atomHighlight(Molecule molecule, int atomId) {
  final position = modelToPage(molecule.atoms[atomId]!.position);
  return AtomHighlightOp(AtomFrame(position, atomLabel(molecule, atomId)));
}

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

BondHighlightOp bondHighlight(Molecule molecule, int bondId) {
  final (from, to) = _band(molecule, bondId);
  return BondHighlightOp(from, to, _bondHighlightWidth);
}

BondWarningOp _bondWarning(Molecule molecule, int bondId) {
  final (from, to) = _band(molecule, bondId);
  return BondWarningOp(from, to, _bondHighlightWidth);
}

/// Where a bond's highlight goes: along the bond, stopping short of labels.
(Point2, Point2) _band(Molecule molecule, int bondId) {
  final bond = molecule.bonds[bondId]!;
  var from = modelToPage(molecule.atoms[bond.begin]!.position);
  var to = modelToPage(molecule.atoms[bond.end]!.position);
  if (from.distanceTo(to) > 0) {
    final direction = (to - from).unit;
    const clearance = _labelClearance + _bondHighlightWidth / 2;
    if (_needsLabel(molecule, bond.begin)) from = from + direction * clearance;
    if (_needsLabel(molecule, bond.end)) to = to - direction * clearance;
  }
  return (from, to);
}

/// Null for atoms drawn without a label, such as carbons with bonds.
LabelOp? atomLabel(Molecule molecule, int atomId) =>
    _needsLabel(molecule, atomId) ? fullLabel(molecule, atomId) : null;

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
/// bonds stays centred. A group Covalence knows is written the other way
/// round when its bonds go to the right, as OMe becomes MeO, so the atom
/// it's bonded through stays next to the bond, whichever way it was typed.
LabelOp _aliasLabel(
  Molecule molecule,
  int atomId,
  Point2 anchor,
  String alias,
) {
  final atEnd = _hydrogensOnLeft(molecule, atomId);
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
      ? characters.lastIndexWhere((span) => !span.subscript)
      : characters.indexWhere((span) => !span.subscript);
  if (lead < 0) return LabelOp(anchor, spans);
  final before = _joined(characters.take(lead));
  final after = _joined(characters.skip(lead + 1));
  return LabelOp(anchor, [
    ...before,
    characters[lead],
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

/// Each bond's drawing, where bonds that cross leave a gap in the one behind,
/// the ACS margin width on either side of the one in front, as in ChemDraw,
/// so they read as passing over each other rather than meeting at an atom.
/// The bond later in [Molecule.bonds] is in front: the one drawn later,
/// unless Bring to Front or Move to Back changed that.
Map<int, List<DrawOp>> _bondsWithGaps(
  Molecule molecule,
  Map<int, Point2> positions,
  Set<int> labelled,
) {
  final drawn = {
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      id: _bondLines(molecule, bond, positions, labelled),
  };
  final ids = molecule.bonds.keys.toList();
  for (var i = 0; i < ids.length; i++) {
    for (var j = i + 1; j < ids.length; j++) {
      if (!bondsCross(molecule, ids[i], ids[j])) continue;
      final front = molecule.bonds[ids[j]]!;
      drawn[ids[i]] = _cutAround(
        drawn[ids[i]]!,
        drawn[ids[j]]!,
        positions[front.begin]!,
        positions[front.end]!,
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
    case BondOrder.triple:
      return [LineOp(from, to), shifted(-spacing), shifted(spacing)];
    case BondOrder.double:
      final side = beginLabelled || endLabelled
          ? 0
          : _doubleBondSide(molecule, bond, positions);
      if (side == 0) return [shifted(-spacing / 2), shifted(spacing / 2)];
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

/// A wedge points at the stereocentre, its [from] end, and is as wide as a
/// bold bond at the other, as in ChemDraw's ACS settings.
PolygonOp _wedge(Point2 from, Point2 to, Point2 normal) {
  const halfWidth = AcsStyle.boldWidth / 2;
  return PolygonOp([from, to + normal * halfWidth, to - normal * halfWidth]);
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

/// Thin lines across the outline a wedge would have, [AcsStyle.hashSpacing]
/// apart. The widest sits at [to], and none at the point, where it would
/// only be a dot. Round caps add half a line width at each end, so lines are
/// shortened by that to keep within the outline.
List<LineOp> _hashes(Point2 from, Point2 to, Point2 normal) {
  final length = from.distanceTo(to);
  final count = math.max(2, (length / AcsStyle.hashSpacing).round());
  final direction = (to - from).unit;
  return [
    for (var i = 1; i <= count; i++)
      () {
        final fraction = i / count;
        final centre = from + direction * (length * fraction);
        final extent = math.max(
          AcsStyle.lineWidth,
          AcsStyle.boldWidth * fraction,
        );
        final half = normal * ((extent - AcsStyle.lineWidth) / 2);
        return LineOp(centre - half, centre + half);
      }(),
  ];
}

/// ACS settings don't size wavy bonds, so these follow ChemDraw's look: a
/// wave as wide as a wedge's wide end, with crests about a hash spacing
/// apart. Drawn as short straight pieces, which round caps join smoothly.
List<LineOp> _wave(Point2 from, Point2 to, Point2 normal) {
  const amplitude = AcsStyle.boldWidth / 2;
  const piecesPerHalfWave = 8;
  final length = from.distanceTo(to);
  final halfWaves = math.max(2, (length / AcsStyle.hashSpacing).round());
  final direction = (to - from).unit;
  final count = halfWaves * piecesPerHalfWave;
  Point2 at(int i) =>
      from +
      direction * (length * i / count) +
      normal * (amplitude * math.sin(math.pi * i / piecesPerHalfWave));
  return [for (var i = 0; i < count; i++) LineOp(at(i), at(i + 1))];
}

/// Puts the second line on the side with more neighbouring atoms, which is
/// inside the ring for ring bonds. Returns 0 to centre the bond only when it
/// has no neighbours off its axis. On a tie, as in fused rings, it still picks
/// a side, because a centred bond leaves its neighbours meeting it between the
/// lines.
int _doubleBondSide(Molecule molecule, Bond bond, Map<int, Point2> positions) {
  final from = positions[bond.begin]!;
  final direction = positions[bond.end]! - from;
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

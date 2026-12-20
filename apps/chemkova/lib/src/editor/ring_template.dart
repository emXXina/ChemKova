// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'coordinates.dart';
import 'drawing.dart' show SpanWidth, estimateSpanWidth;
import 'geometry.dart';
import 'renderer.dart' show drawnNeighbours;
import 'snapping.dart';

/// A ring of [size] atoms, saturated or with as many alternating double
/// bonds as fit, such as benzene for six, or a [conformation] such as the
/// chair of cyclohexane.
final class RingTemplate {
  const RingTemplate(int size, {this.unsaturated = false})
    : assert(size >= 3 && size <= 8),
      _size = size,
      conformation = null,
      mirrored = false,
      boldFront = false;

  /// [mirrored] flips it left to right, for the shapes that aren't
  /// symmetric. [boldFront] draws its front edge bold, with perspective
  /// bonds widening towards it, as rings are often drawn in perspective.
  const RingTemplate.conformation(
    RingConformation this.conformation, {
    this.mirrored = false,
    this.boldFront = false,
  }) : _size = 0,
       unsaturated = false;

  static const benzene = RingTemplate(6, unsaturated: true);

  final int _size;
  final bool unsaturated;
  final RingConformation? conformation;
  final bool mirrored;
  final bool boldFront;

  int get size => conformation?.corners.length ?? _size;

  /// The conformation's corners, flipped if [mirrored]. Empty for a
  /// regular ring.
  List<Point2> get corners => [
    for (final corner in conformation?.corners ?? const <Point2>[])
      mirrored ? Point2(-corner.x, corner.y) : corner,
  ];

  /// The other variant of the same size, for pressing its key again.
  RingTemplate get toggled => RingTemplate(size, unsaturated: !unsaturated);

  String get name => switch (conformation) {
    final conformation? => [
      conformation.title,
      if (mirrored) 'mirrored',
      if (boldFront) 'bold front',
    ].join(', '),
    null =>
      unsaturated
          ? _unsaturatedNames[size - 3]
          : 'Cyclo${_saturatedStems[size - 3]}ane',
  };

  /// From the centre to the farthest corner, in molfile coordinates.
  double get radius => conformation == null
      ? ringRadius(size)
      : corners.map((corner) => corner.length).reduce(math.max);

  static const _saturatedStems = ['prop', 'but', 'pent', 'hex', 'hept', 'oct'];

  static const _unsaturatedNames = [
    'Cyclopropene',
    'Cyclobutadiene',
    'Cyclopentadiene',
    'Benzene',
    'Cycloheptatriene',
    'Cyclooctatetraene',
  ];

  @override
  bool operator ==(Object other) =>
      other is RingTemplate &&
      other.size == size &&
      other.unsaturated == unsaturated &&
      other.conformation == conformation &&
      other.mirrored == mirrored &&
      other.boldFront == boldFront;

  @override
  int get hashCode =>
      Object.hash(size, unsaturated, conformation, mirrored, boldFront);
}

/// A ring drawn in perspective, as textbooks show how it is folded in
/// space. Unlike regular rings, these keep their shape: they are placed
/// on their own, sharing at most an atom with the drawing, because fusing
/// one onto a bond would bend it.
///
/// The corners are 3D models projected onto the page, so opposite bonds
/// that are parallel in space stay parallel, as in hand-drawn chairs. They
/// are in molfile coordinates around the ring's middle, with bonds 1.5 long
/// on average, except the larger Haworth rings; bonds that point into the
/// page come out shorter.
///
/// [frontBonds] are the bonds nearest the viewer, each by the index of the
/// corner it starts at, going round: drawn bold for a bold front, with the
/// single bonds beside them widening towards them.
enum RingConformation {
  chair(
    'Cyclohexane, chair',
    frontBonds: {1},
    [
      Point2(-1.77, 0.43),
      Point2(-0.89, -0.83),
      Point2(0.89, 0.03),
      Point2(1.77, -0.43),
      Point2(0.89, 0.83),
      Point2(-0.89, -0.03),
    ],
  ),
  boat(
    'Cyclohexane, boat',
    frontBonds: {1},
    symmetric: true,
    [
      Point2(-1.76, 0.66),
      Point2(-0.88, -0.85),
      Point2(0.88, -0.85),
      Point2(1.76, 0.66),
      Point2(0.88, 0.19),
      Point2(-0.88, 0.19),
    ],
  ),
  envelope(
    'Cyclopentane, envelope',
    frontBonds: {1},
    [
      Point2(-1.32, 0.95),
      Point2(-0.87, -0.84),
      Point2(1.02, -0.46),
      Point2(1.41, 0.18),
      Point2(-0.24, 0.18),
    ],
  ),

  /// The tub of 1,5-cyclooctadiene as drawn bound to a metal, a bidentate
  /// ligand: both double bonds upright on the right, one behind the other,
  /// facing the metal to their right. Its front is the bottom edge and the
  /// one above it, on either side of the front double bond, and the two
  /// short bonds on the left lead back from them.
  cyclooctadiene(
    '1,5-Cyclooctadiene, tub, as a ligand',
    [
      Point2(-0.39, 1.24),
      Point2(1.08, 1.15),
      Point2(1.08, -0.59),
      Point2(-0.72, -0.4),
      Point2(-1.14, -0.91),
      Point2(0.64, -1.2),
      Point2(0.64, 0.3),
      Point2(-1.19, 0.4),
    ],
    doubleBonds: {1, 5},
    frontBonds: {4, 6},
  ),

  /// The flat rings of Haworth projections, as sugars are drawn: a
  /// pyranose's ring, its oxygen at the back right, and a furanose's, its
  /// oxygen at the back. Shaped and sized as in the figures of IUPAC's 2006
  /// recommendations (ST-1.9), measured against their bonds outside the
  /// ring: larger than other rings, with a front edge one and a half bond
  /// lengths long, so there's room for the groups above and below.
  haworthSix(
    'Cyclohexane, Haworth projection',
    frontBonds: {1},
    symmetric: true,
    [
      Point2(-2.25, 0.08),
      Point2(-1.13, -1.28),
      Point2(1.13, -1.28),
      Point2(2.25, 0.08),
      Point2(1.13, 1.28),
      Point2(-1.13, 1.28),
    ],
  ),
  haworthFive(
    'Cyclopentane, Haworth projection',
    frontBonds: {1},
    symmetric: true,
    [
      Point2(-1.84, 0.34),
      Point2(-1.14, -1.11),
      Point2(1.14, -1.11),
      Point2(1.84, 0.34),
      Point2(0, 1.11),
    ],
  );

  const RingConformation(
    this.title,
    this.corners, {
    required this.frontBonds,
    this.doubleBonds = const {},
    this.symmetric = false,
  });

  final String title;
  final List<Point2> corners;
  final Set<int> frontBonds;

  /// Whether it looks the same mirrored, so it needs no mirrored template.
  final bool symmetric;

  /// The bonds that are double, each by the index of the corner it starts
  /// at, going round.
  final Set<int> doubleBonds;
}

/// The single bonds beside [conformation]'s front, by the index of the
/// corner each starts at, which widen towards it for a bold front.
Set<int> frontSides(RingConformation conformation) {
  final size = conformation.corners.length;
  final front = conformation.frontBonds;
  return {
    for (final index in front) ...[
      (index + size - 1) % size,
      (index + 1) % size,
    ],
  }.difference(front).difference(conformation.doubleBonds);
}

/// Where a ring goes: sharing an atom, sharing a bond, or on its own around
/// a point in molfile coordinates. Exactly one is set.
final class RingTarget {
  const RingTarget.atom(int this.atomId) : bondId = null, centre = null;

  /// [side] is a point on the side of the bond the ring goes to when the
  /// bond's neighbours don't decide it, such as the pointer.
  const RingTarget.bond(int this.bondId, {Point2? side})
    : atomId = null,
      centre = side;

  const RingTarget.space(Point2 this.centre) : atomId = null, bondId = null;

  final int? atomId;
  final int? bondId;
  final Point2? centre;
}

/// [molecule] with [template] added at [target]. Ring atoms that land on
/// existing atoms become those atoms, so a ring dropped on a bond is fused
/// and one that closes onto a chain uses its atoms. Bonds that already exist
/// are kept, but an unsaturated ring may make them double.
///
/// [rotation] turns the ring counterclockwise, in radians: around its centre
/// in space, or around the atom it shares. A ring on a bond can't turn.
/// [doubleBondShift] picks another of the ways its double bonds fit, such
/// as the other Kekulé structure of benzene.
Molecule addRing(
  Molecule molecule,
  RingTemplate template,
  RingTarget target, {
  double rotation = 0,
  int doubleBondShift = 0,
  SpanWidth widthOf = estimateSpanWidth,
}) {
  if (template.conformation != null) {
    return _addConformation(molecule, template, target, rotation);
  }
  final (result, edges) = _build(
    molecule,
    _vertices(molecule, template.size, target, rotation, widthOf),
  );
  return template.unsaturated
      ? _alternate(result, edges, doubleBondShift)
      : result;
}

/// [template]'s conformation around [target]'s centre, which has to be in
/// space.
Molecule _addConformation(
  Molecule molecule,
  RingTemplate template,
  RingTarget target,
  double rotation,
) {
  final conformation = template.conformation!;
  var (result, edges) = _build(molecule, [
    for (final corner in _conformationCorners(
      template.corners,
      target.centre!,
      rotation,
    ))
      (position: corner, atomId: null),
  ]);
  Molecule withBond(Molecule molecule, int id, Bond Function(Bond) change) {
    final bond = molecule.bonds[id]!;
    if (bond.order != BondOrder.single || bond.stereo != BondStereo.none) {
      return molecule;
    }
    return molecule.replaceBond(id, change(bond));
  }

  for (final index in conformation.doubleBonds) {
    if (!_canBeDouble(result, edges[index])) continue;
    result = withBond(
      result,
      edges[index],
      (bond) => Bond(bond.begin, bond.end, order: BondOrder.double),
    );
  }
  if (template.boldFront) {
    final front = conformation.frontBonds;
    final frontAtoms = <int>{};
    for (final index in front) {
      final bond = result.bonds[edges[index]]!;
      frontAtoms.addAll([bond.begin, bond.end]);
      result = withBond(
        result,
        edges[index],
        (bond) => Bond(bond.begin, bond.end, stereo: BondStereo.bold),
      );
    }
    // Each side widens towards the atom it shares with the front.
    for (final side in frontSides(conformation)) {
      result = withBond(result, edges[side], (bond) {
        return frontAtoms.contains(bond.begin)
            ? Bond(bond.end, bond.begin, stereo: BondStereo.perspective)
            : Bond(bond.begin, bond.end, stereo: BondStereo.perspective);
      });
    }
  }
  return result;
}

List<Point2> _conformationCorners(
  List<Point2> corners,
  Point2 centre,
  double rotation,
) {
  final cos = math.cos(rotation);
  final sin = math.sin(rotation);
  return [
    for (final corner in corners)
      Point2(
        centre.x + corner.x * cos - corner.y * sin,
        centre.y + corner.x * sin + corner.y * cos,
      ),
  ];
}

/// Where [template], a conformation, goes around [centre]: in space, but
/// moved so that a corner coming close to an atom lands on it and shares
/// it. Failing that, the corner nearest [atomId], such as the atom under
/// the pointer, goes there.
RingTarget snapConformationTarget(
  Molecule molecule,
  RingTemplate template,
  Point2 centre, {
  double rotation = 0,
  int? atomId,
}) {
  final corners = _conformationCorners(template.corners, centre, rotation);
  var shift = snapShift(molecule, corners);
  if (shift == null && atomId != null) {
    final position = molecule.atoms[atomId]!.position;
    final nearest = corners.reduce(
      (a, b) => a.distanceTo(position) <= b.distanceTo(position) ? a : b,
    );
    shift = position - nearest;
  }
  return RingTarget.space(shift == null ? centre : centre + shift);
}

/// How many different ways [template]'s double bonds fit at [target], such
/// as 2 for benzene, or 0 for a saturated ring.
int doubleBondArrangements(
  Molecule molecule,
  RingTemplate template,
  RingTarget target, {
  double rotation = 0,
  SpanWidth widthOf = estimateSpanWidth,
}) {
  if (!template.unsaturated) return 0;
  final (result, edges) = _build(
    molecule,
    _vertices(molecule, template.size, target, rotation, widthOf),
  );
  return _arrangements(result, edges).length;
}

/// The saturated ring through [vertices], and its bonds in order around it.
(Molecule, List<int>) _build(Molecule molecule, List<_Vertex> vertices) {
  var result = molecule;
  final ids = <int>[];
  for (final vertex in vertices) {
    final existing =
        atomNear(result, vertex.position, excluding: ids) ?? vertex.atomId;
    if (existing != null) {
      ids.add(existing);
    } else {
      final (added, id) = result.addAtom(
        Atom(_carbon, position: vertex.position),
      );
      result = added;
      ids.add(id);
    }
  }
  final edges = <int>[];
  for (var i = 0; i < ids.length; i++) {
    final a = ids[i];
    final b = ids[(i + 1) % ids.length];
    if (_bondBetween(result, a, b) case final id?) {
      edges.add(id);
    } else {
      final (added, id) = result.addBond(Bond(a, b));
      result = added;
      edges.add(id);
    }
  }
  return (result, edges);
}

/// Where a ring of [size] around [centre] goes, snapped to the drawing so
/// its bonds keep their usual angles and lengths: fused onto a bond if
/// [centre] is close to where the fused ring's centre would be, or sharing
/// the atom one of its corners comes close to, or in space if neither.
RingTarget snapRingTarget(
  Molecule molecule,
  int size,
  Point2 centre, {
  double rotation = 0,
}) {
  final corners = [
    for (final vertex in _vertices(
      molecule,
      size,
      RingTarget.space(centre),
      rotation,
    ))
      vertex.position,
  ];
  int? nearestBond;
  var nearestBondDistance = snapDistance;
  for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
    final a = molecule.atoms[bond.begin]!.position;
    final b = molecule.atoms[bond.end]!.position;
    final length = a.distanceTo(b);
    if (length < 1e-9) continue;
    final inradius = length / (2 * math.tan(math.pi / size));
    final middle = (a + b) * 0.5;
    final normal = (b - a).perpendicular.unit;
    for (final side in [1.0, -1.0]) {
      final distance = (middle + normal * (side * inradius)).distanceTo(centre);
      if (distance < nearestBondDistance) {
        nearestBond = id;
        nearestBondDistance = distance;
      }
    }
  }
  if (nearestBond != null) return RingTarget.bond(nearestBond, side: centre);
  final near = [
    for (final corner in corners)
      atomNear(molecule, corner, maxDistance: snapDistance),
  ];
  int? nearest;
  var nearestDistance = double.infinity;
  for (var i = 0; i < size; i++) {
    final id = near[i];
    if (id == null) continue;
    final distance = molecule.atoms[id]!.position.distanceTo(corners[i]);
    if (distance < nearestDistance) {
      nearest = id;
      nearestDistance = distance;
    }
  }
  return nearest != null ? RingTarget.atom(nearest) : RingTarget.space(centre);
}

/// From the centre to each corner, with bonds of the usual length.
double ringRadius(int size) => modelBondLength / (2 * math.sin(math.pi / size));

final _carbon = ChemicalElement.parse('C');

typedef _Vertex = ({Point2 position, int? atomId});

/// In order around the ring.
List<_Vertex> _vertices(
  Molecule molecule,
  int size,
  RingTarget target,
  double rotation, [
  SpanWidth widthOf = estimateSpanWidth,
]) {
  final step = 2 * math.pi / size;
  if (target.bondId case final bondId?) {
    final bond = molecule.bonds[bondId]!;
    final a = molecule.atoms[bond.begin]!.position;
    final b = molecule.atoms[bond.end]!.position;
    final length = a.distanceTo(b);
    final normal = (b - a).perpendicular.unit;
    final side = _freeSide(molecule, bond, normal, target.centre);
    final middle = (a + b) * 0.5;
    final centre =
        middle + normal * (side * length / (2 * math.tan(math.pi / size)));
    final radius = length / (2 * math.sin(math.pi / size));
    final start = (a - centre).angle;
    // Turning from a by one step has to reach b.
    final turn =
        (unitAt(start + step) * radius + centre).distanceTo(b) <
            (unitAt(start - step) * radius + centre).distanceTo(b)
        ? step
        : -step;
    return [
      (position: a, atomId: bond.begin),
      (position: b, atomId: bond.end),
      for (var i = 2; i < size; i++)
        (position: centre + unitAt(start + i * turn) * radius, atomId: null),
    ];
  }

  final radius = ringRadius(size);
  if (target.atomId case final atomId?) {
    final atom = molecule.atoms[atomId]!.position;
    final direction = _freeDirection(molecule, atomId, widthOf) + rotation;
    final centre = atom + unitAt(direction) * radius;
    final start = direction + math.pi;
    return [
      (position: atom, atomId: atomId),
      for (var i = 1; i < size; i++)
        (position: centre + unitAt(start + i * step) * radius, atomId: null),
    ];
  }

  // A flat bottom edge, except hexagons, which stand on a corner so their
  // sides are vertical, as benzene is drawn in ACS style.
  final centre = target.centre!;
  final start = (size == 6 ? -math.pi / 2 : -math.pi / 2 - step / 2) + rotation;
  return [
    for (var i = 0; i < size; i++)
      (position: centre + unitAt(start + i * step) * radius, atomId: null),
  ];
}

/// +1 for the side [normal] points to, -1 for the other: away from the
/// bonds at either end, or towards [hint] when they don't decide it.
int _freeSide(Molecule molecule, Bond bond, Point2 normal, Point2? hint) {
  var pull = 0.0;
  for (final atomId in [bond.begin, bond.end]) {
    final position = molecule.atoms[atomId]!.position;
    for (final bondId in molecule.bondIdsOf(atomId)) {
      final other = molecule.bonds[bondId]!.otherAtom(atomId);
      if (other == bond.begin || other == bond.end) continue;
      pull += (molecule.atoms[other]!.position - position).unit.dot(normal);
    }
  }
  if (pull.abs() > 1e-6) return pull > 0 ? -1 : 1;
  if (hint != null) {
    final a = molecule.atoms[bond.begin]!.position;
    final offset = (hint - a).dot(normal);
    if (offset.abs() > 1e-6) return offset > 0 ? 1 : -1;
  }
  // Rings on a lone bond go up or, for a vertical bond, right.
  if (normal.y.abs() > 1e-6) return normal.y > 0 ? 1 : -1;
  return normal.x > 0 ? 1 : -1;
}

/// The angle, from [atomId], at which its ring's centre lies: the middle of
/// the widest gap between its bonds, which puts a chain end's ring straight
/// on, or up and to the right for a lone atom, which stands a hexagon on a
/// corner like a ring drawn in space. Bonds count as they're drawn
/// ([drawnNeighbours]), as from the far letter of CO₂.
double _freeDirection(Molecule molecule, int atomId, SpanWidth widthOf) {
  final centre = molecule.atoms[atomId]!.position;
  final angles = [
    for (final at in drawnNeighbours(molecule, atomId, widthOf).values)
      (at - centre).angle,
  ]..sort();
  if (angles.isEmpty) return math.pi / 6;
  var gapStart = angles.last;
  var widestGap = angles.first + 2 * math.pi - angles.last;
  for (var i = 1; i < angles.length; i++) {
    final gap = angles[i] - angles[i - 1];
    if (gap > widestGap) {
      widestGap = gap;
      gapStart = angles[i - 1];
    }
  }
  return gapStart + widestGap / 2;
}

int? _bondBetween(Molecule molecule, int a, int b) {
  for (final id in molecule.bondIdsOf(a)) {
    if (molecule.bonds[id]!.otherAtom(a) == b) return id;
  }
  return null;
}

/// Makes every other edge of the ring double, as many as fit. An edge can
/// only become double if both its atoms have a hydrogen to give up, so a
/// ring fused to benzene, as in naphthalene, leaves the shared bond's atoms
/// alone and still forms a Kekulé structure. Bonds that are wedges, hashes
/// or already triple stay. Of the different ways the most fit, [shift]
/// picks one, going round the ring.
Molecule _alternate(Molecule molecule, List<int> edges, int shift) {
  final options = _arrangements(molecule, edges);
  var result = molecule;
  for (final id in options[shift % options.length]) {
    final bond = result.bonds[id]!;
    if (bond.order == BondOrder.double) continue;
    result = result.replaceBond(
      id,
      Bond(bond.begin, bond.end, order: BondOrder.double),
    );
  }
  return result;
}

/// The different sets of every other edge that can all be double, of those
/// with the most double bonds, going round the ring.
List<List<int>> _arrangements(Molecule molecule, List<int> edges) {
  final size = edges.length;
  final count = size ~/ 2;
  var best = <List<int>>[];
  for (var offset = 0; offset < size; offset++) {
    final chosen = [
      for (var i = 0; i < count; i++)
        if (_canBeDouble(molecule, edges[(offset + 2 * i) % size]))
          edges[(offset + 2 * i) % size],
    ];
    if (best.isEmpty || chosen.length > best.first.length) {
      best = [chosen];
    } else if (chosen.length == best.first.length &&
        !best.any((other) => _sameIds(other, chosen))) {
      best.add(chosen);
    }
  }
  return best;
}

bool _canBeDouble(Molecule molecule, int bondId) {
  final bond = molecule.bonds[bondId]!;
  if (bond.order == BondOrder.double) return true;
  if (bond.order != BondOrder.single || bond.stereo != BondStereo.none) {
    return false;
  }
  return _isFree(molecule, bond.begin, bondId) &&
      _isFree(molecule, bond.end, bondId);
}

/// Whether [atomId] can take a double bond on [bondId]: it has a hydrogen to
/// give up and no double or triple bond elsewhere, which would make it an
/// allene.
bool _isFree(Molecule molecule, int atomId, int bondId) =>
    molecule.hydrogenCount(atomId) > 0 &&
    molecule
        .bondIdsOf(atomId)
        .every(
          (id) => id == bondId || molecule.bonds[id]!.order == BondOrder.single,
        );

bool _sameIds(List<int> a, List<int> b) =>
    a.length == b.length && a.toSet().containsAll(b);

/// The atoms, in order around it, of the smallest ring whose inside holds
/// [position], in molfile coordinates, or null outside every ring.
List<int>? ringAt(Molecule molecule, Point2 position) {
  List<int>? best;
  var bestArea = double.infinity;
  for (final ring in _rings(molecule)) {
    final corners = [for (final id in ring) molecule.atoms[id]!.position];
    if (!_contains(corners, position)) continue;
    final area = _area(corners).abs();
    if (area < bestArea) {
      best = ring;
      bestArea = area;
    }
  }
  return best;
}

/// The middle of [ring]'s corners, in molfile coordinates.
Point2 ringCentre(Molecule molecule, List<int> ring) {
  var x = 0.0;
  var y = 0.0;
  for (final id in ring) {
    final position = molecule.atoms[id]!.position;
    x += position.x;
    y += position.y;
  }
  return Point2(x / ring.length, y / ring.length);
}

/// The atoms of the shortest ring through the bond between [begin] and
/// [end], or null if it's in none. Partial bonds, such as hydrogen bonds,
/// close no rings.
List<int>? smallestRingThrough(Molecule molecule, int begin, int end) {
  final bondId = _bondBetween(molecule, begin, end);
  if (bondId == null) return null;
  if (molecule.bonds[bondId]!.order.isPartial) return null;
  return _shortestPath(molecule, begin, end, bondId);
}

/// Whether [ring] is still a closed ring of [molecule], such as after undo.
bool isRing(Molecule molecule, List<int> ring) {
  if (!ring.every(molecule.atoms.containsKey)) return false;
  for (var i = 0; i < ring.length; i++) {
    if (_bondBetween(molecule, ring[i], ring[(i + 1) % ring.length]) == null) {
      return false;
    }
  }
  return true;
}

/// Larger rings are rare in drawings and slow to search for.
const _maxRingSize = 12;

/// For each bond, the shortest ring through it, found by the shortest path
/// between its atoms that doesn't use it. Fused rings each show up through
/// a bond of their own.
List<List<int>> _rings(Molecule molecule) {
  final rings = <List<int>>[];
  final seen = <String>{};
  for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
    if (bond.order.isPartial) continue;
    final path = _shortestPath(molecule, bond.begin, bond.end, id);
    if (path == null) continue;
    final key = ([...path]..sort()).join(',');
    if (seen.add(key)) rings.add(path);
  }
  return rings;
}

List<int>? _shortestPath(Molecule molecule, int from, int to, int skipped) {
  final previous = <int, int>{from: from};
  var frontier = [from];
  for (var depth = 1; depth < _maxRingSize && frontier.isNotEmpty; depth++) {
    final next = <int>[];
    for (final atomId in frontier) {
      for (final bondId in molecule.bondIdsOf(atomId)) {
        final bond = molecule.bonds[bondId]!;
        if (bondId == skipped || bond.order.isPartial) continue;
        final other = bond.otherAtom(atomId);
        if (previous.containsKey(other)) continue;
        previous[other] = atomId;
        if (other == to) {
          final path = [to];
          while (path.last != from) {
            path.add(previous[path.last]!);
          }
          return path;
        }
        next.add(other);
      }
    }
    frontier = next;
  }
  return null;
}

bool _contains(List<Point2> polygon, Point2 point) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final a = polygon[i];
    final b = polygon[j];
    if ((a.y > point.y) != (b.y > point.y) &&
        point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x) {
      inside = !inside;
    }
  }
  return inside;
}

double _area(List<Point2> polygon) {
  var twice = 0.0;
  for (var i = 0; i < polygon.length; i++) {
    final a = polygon[i];
    final b = polygon[(i + 1) % polygon.length];
    twice += a.x * b.y - b.x * a.y;
  }
  return twice / 2;
}

/// [molecule] with the double bonds of [given] moved round clockwise by as
/// few bonds as give a different arrangement that fits, such as the other
/// Kekulé structure of benzene; null if none does, or the ring has none.
Molecule? rotateDoubleBonds(Molecule molecule, List<int> given) {
  // Clockwise, so they always move round clockwise on the page, as the
  // popup's picture shows. Molfile y points up, so a clockwise ring has a
  // negative signed area there, as on the page.
  final ring =
      _area([for (final id in given) molecule.atoms[id]!.position]) > 0
      ? given.reversed.toList()
      : given;
  final size = ring.length;
  final edges = [
    for (var i = 0; i < size; i++)
      _bondBetween(molecule, ring[i], ring[(i + 1) % size])!,
  ];
  final doubles = {
    for (var i = 0; i < size; i++)
      if (molecule.bonds[edges[i]]!.order == BondOrder.double) i,
  };
  if (doubles.isEmpty) return null;
  var cleared = molecule;
  for (final i in doubles) {
    final bond = cleared.bonds[edges[i]]!;
    cleared = cleared.replaceBond(edges[i], Bond(bond.begin, bond.end));
  }
  for (var turn = 1; turn < size; turn++) {
    final shifted = {for (final i in doubles) (i + turn) % size};
    if (shifted.length == doubles.length && shifted.containsAll(doubles)) {
      continue;
    }
    var result = cleared;
    var fits = true;
    for (final i in shifted) {
      if (!_canBeDouble(result, edges[i])) {
        fits = false;
        break;
      }
      final bond = result.bonds[edges[i]]!;
      result = result.replaceBond(
        edges[i],
        Bond(bond.begin, bond.end, order: BondOrder.double),
      );
    }
    if (fits) return result;
  }
  return null;
}

List<int> _ringEdges(Molecule molecule, List<int> ring) => [
  for (var i = 0; i < ring.length; i++)
    _bondBetween(molecule, ring[i], ring[(i + 1) % ring.length])!,
];

/// Whether none of [ring]'s bonds is double.
bool isSaturatedRing(Molecule molecule, List<int> ring) => _ringEdges(
  molecule,
  ring,
).every((id) => molecule.bonds[id]!.order != BondOrder.double);

/// [molecule] with [ring]'s double bonds made single.
Molecule saturateRing(Molecule molecule, List<int> ring) {
  var result = molecule;
  for (final id in _ringEdges(molecule, ring)) {
    final bond = result.bonds[id]!;
    if (bond.order != BondOrder.double) continue;
    result = result.replaceBond(id, Bond(bond.begin, bond.end));
  }
  return result;
}

/// [molecule] with as many alternating double bonds in [ring] as fit, as an
/// unsaturated ring template places them.
Molecule unsaturateRing(Molecule molecule, List<int> ring) =>
    _alternate(molecule, _ringEdges(molecule, ring), 0);

/// [molecule] with [ring] aromatic and drawn with a circle: its double
/// bonds as they are if that makes it aromatic, or else the first of the
/// ways alternating double bonds fit, with the ones it has or from none,
/// that does, as for cyclohexane, which becomes benzene. Only [ring]'s own
/// bonds are drawn delocalised.
///
/// Where no arrangement is aromatic as drawn, as for cyclopentane, one that
/// would be with a charge on the carbon left out of its double bonds is
/// taken, that carbon keeping only the hydrogens it would have as the ion,
/// so cyclopentane becomes the C₅H₅ ring of ferrocene, and a warning asks
/// for the charge ([chargesMissing]), unless [allowMissingCharge] is
/// false. Null if neither is found, as for cyclooctane.
Molecule? aromatisedRing(
  Molecule molecule,
  List<int> ring, {
  bool allowMissingCharge = true,
}) {
  final edges = _ringEdges(molecule, ring);
  final key = _ringKey(ring);
  bool isAromatic(Molecule candidate, {bool missingCharges = false}) =>
      aromaticRings(
        candidate,
        missingCharges: missingCharges,
      ).any((other) => _ringKey(other) == key);
  if (isAromatic(molecule)) return delocalise(molecule, edges);
  final candidates = [
    for (final base in [molecule, saturateRing(molecule, ring)])
      for (final arrangement in _arrangements(base, edges))
        _withDoubleBonds(base, arrangement),
  ];
  for (final candidate in candidates) {
    if (isAromatic(candidate)) return delocalise(candidate, edges);
  }
  if (!allowMissingCharge) return null;
  for (final candidate in candidates) {
    final shortened = _shortOfOneHydrogen(candidate, ring);
    if (shortened != null && isAromatic(shortened, missingCharges: true)) {
      return delocalise(shortened, edges);
    }
  }
  return null;
}

/// [molecule] with the double bonds of each circled ring that lacks a
/// charge moved round, where one of its other carbons has been given the
/// charge, so that carbon is the one left out of them, and the carbon that
/// lacked it gets its hydrogen back. A charge spread over the ring can be
/// put on any of its carbons, so it then counts wherever it was put.
Molecule withRingChargesPlaced(Molecule molecule) {
  final missing = chargesMissing(molecule);
  if (missing.isEmpty) return molecule;
  var result = molecule;
  for (final ring in circledRings(molecule, missingCharges: true)) {
    final lacking = [
      for (final id in ring)
        if (missing.containsKey(id)) id,
    ];
    if (lacking.isEmpty ||
        !ring.any(
          (id) => !lacking.contains(id) && result.atoms[id]!.charge != 0,
        )) {
      continue;
    }
    var candidate = result;
    for (final id in lacking) {
      final atom = candidate.atoms[id]!;
      if (atom.explicitHydrogens == null || atom.radical != Radical.none) {
        continue;
      }
      candidate = candidate.replaceAtom(
        id,
        Atom(
          atom.element,
          position: atom.position,
          isotope: atom.isotope,
          chargeAngle: atom.chargeAngle,
          electronPairs: atom.electronPairs,
        ),
      );
    }
    if (aromatisedRing(candidate, ring, allowMissingCharge: false)
        case final placed?) {
      result = placed;
    }
  }
  return result;
}

Molecule _withDoubleBonds(Molecule molecule, List<int> bondIds) {
  var result = molecule;
  for (final id in bondIds) {
    final bond = result.bonds[id]!;
    if (bond.order == BondOrder.double) continue;
    result = result.replaceBond(
      id,
      Bond(bond.begin, bond.end, order: BondOrder.double),
    );
  }
  return result;
}

/// [molecule] with the one uncharged carbon of [ring] that has no double
/// bond and implicit hydrogens given one hydrogen fewer, fixed, as the
/// carbon of a ring ion that carries the charge has. Null unless there's
/// exactly one.
Molecule? _shortOfOneHydrogen(Molecule molecule, List<int> ring) {
  var result = molecule;
  var count = 0;
  for (final id in ring) {
    final atom = result.atoms[id]!;
    final hydrogens = result.hydrogenCount(id);
    if (atom.element.symbol != 'C' ||
        atom.charge != 0 ||
        atom.alias != null ||
        atom.explicitHydrogens != null ||
        atom.radical != Radical.none ||
        hydrogens == 0 ||
        result.bondIdsOf(id).any(
          (bondId) => result.bonds[bondId]!.order != BondOrder.single,
        )) {
      continue;
    }
    result = result.replaceAtom(
      id,
      Atom(
        atom.element,
        position: atom.position,
        isotope: atom.isotope,
        explicitHydrogens: hydrogens - 1,
        chargeAngle: atom.chargeAngle,
        electronPairs: atom.electronPairs,
      ),
    );
    count++;
  }
  return count == 1 ? result : null;
}

String _ringKey(List<int> ring) => ([...ring]..sort()).join(',');

/// [molecule] without [ring]: its atoms and bonds go, except those that
/// other rings share, as in naphthalene, which leaves benzene. Atoms left
/// alone by it, such as a methyl group's carbon, go too if [isDisposable]
/// says so, as when deleting a bond.
Molecule removeRing(
  Molecule molecule,
  List<int> ring,
  bool Function(Atom atom) isDisposable,
) {
  final key = ([...ring]..sort()).join(',');
  final kept = <int>{};
  final keptBonds = <int>{};
  for (final other in _rings(molecule)) {
    if (([...other]..sort()).join(',') == key) continue;
    kept.addAll(other);
    keptBonds.addAll(_ringEdges(molecule, other));
  }
  final neighbours = <int>{};
  var result = molecule;
  for (final id in ring) {
    if (kept.contains(id)) continue;
    for (final bondId in result.bondIdsOf(id)) {
      neighbours.add(result.bonds[bondId]!.otherAtom(id));
    }
    result = result.removeAtom(id);
  }
  for (final id in _ringEdges(molecule, ring)) {
    if (result.bonds.containsKey(id) && !keptBonds.contains(id)) {
      result = result.removeBond(id);
    }
  }
  for (final id in {...neighbours, ...ring}) {
    final atom = result.atoms[id];
    if (atom != null && result.bondIdsOf(id).isEmpty && isDisposable(atom)) {
      result = result.removeAtom(id);
    }
  }
  return result;
}

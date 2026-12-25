// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'chemical_element.dart';
import 'placeholders.dart';
import 'valence.dart';

final class Point2 {
  const Point2(this.x, this.y);

  final double x;
  final double y;

  @override
  String toString() => '($x, $y)';
}

enum Radical {
  none(0),
  singlet(2),
  doublet(1),
  triplet(2);

  const Radical(this.electrons);

  /// The electrons that are not available for bonding.
  final int electrons;
}

/// A lone pair drawn beside an atom, as two dots or a line, for mechanisms.
/// Only layout: chemistry and exchange formats ignore it.
final class ElectronPair {
  const ElectronPair({this.angle});

  /// Where it sits, as the direction from the atom in degrees,
  /// counterclockwise from the x axis, or null for an editor to place it.
  final double? angle;

  /// Turned by [degrees] around its atom, if it was placed by hand.
  ElectronPair turned(double degrees) =>
      angle == null ? this : ElectronPair(angle: angle! + degrees);

  /// Mirrored left to right, if it was placed by hand.
  ElectronPair get mirrored =>
      angle == null ? this : ElectronPair(angle: 180 - angle!);

  @override
  bool operator ==(Object other) =>
      other is ElectronPair && other.angle == angle;

  @override
  int get hashCode => angle.hashCode;
}

final class Atom {
  const Atom(
    this.element, {
    this.position = const Point2(0, 0),
    this.charge = 0,
    this.isotope,
    this.radical = Radical.none,
    this.explicitHydrogens,
    this.alias,
    this.chargeAngle,
    this.electronPairs = const [],
    this.radicalAngles = const [],
    this.hydrogensFirst = false,
  });

  final ChemicalElement element;
  final Point2 position;
  final int charge;

  /// The mass number, or null for the natural isotope mixture.
  final int? isotope;
  final Radical radical;

  /// A fixed hydrogen count, or null to work it out from the atom's valence.
  final int? explicitHydrogens;

  /// Free text shown instead of the element, such as "COOH" or "R". The atom
  /// gets no implicit hydrogens and no valence checks. Formats without
  /// aliases, such as SMILES, write a group ChemKova knows as its atoms,
  /// a placeholder (see `placeholderOf`) as any atom, and otherwise
  /// [element].
  final String? alias;

  /// Where the charge sign sits, as the direction from the atom in degrees,
  /// counterclockwise from the x axis, or null for an editor to place it.
  /// Only layout: chemistry and exchange formats ignore it.
  final double? chargeAngle;

  /// The lone pairs drawn beside the atom, in the order they were added.
  /// Each takes two valence electrons, so they reduce the hydrogens the
  /// atom implies ([implicitHydrogenCount]) and count in
  /// [Molecule.hasTooManyElectronPairs]; exchange formats leave them out.
  final List<ElectronPair> electronPairs;

  /// Where each dot of [radical] sits, one entry per dot, a doublet's one
  /// and a triplet's two, or the singlet's pair: the direction from the atom
  /// in degrees, counterclockwise from the x axis, or null for an editor to
  /// place it, as are the dots a shorter list leaves out. Only layout:
  /// chemistry and exchange formats ignore it.
  final List<double?> radicalAngles;

  /// Whether the label was typed with its hydrogens first, as H₂O, so they
  /// stay before the symbol where no bonds decide their side. For free
  /// text, whether it's written the other way round there instead, as
  /// reflecting it left to right leaves it: a group ending at its atom, as
  /// MeO for OMe, or a metal with its ligands after it, as PdLₙ for LₙPd.
  /// Only layout, like [chargeAngle].
  final bool hydrogensFirst;


  /// This atom at [position], everything else kept, its charge, electron
  /// pairs and radical's dots where they were around it.
  Atom movedTo(Point2 position) => Atom(
    element,
    position: position,
    charge: charge,
    isotope: isotope,
    radical: radical,
    explicitHydrogens: explicitHydrogens,
    alias: alias,
    chargeAngle: chargeAngle,
    electronPairs: electronPairs,
    radicalAngles: radicalAngles,
    hydrogensFirst: hydrogensFirst,
  );

  /// This atom with its hydrogen count fixed at [count], or worked out from
  /// its valence for null.
  Atom withExplicitHydrogens(int? count) => Atom(
    element,
    position: position,
    charge: charge,
    isotope: isotope,
    radical: radical,
    explicitHydrogens: count,
    alias: alias,
    chargeAngle: chargeAngle,
    electronPairs: electronPairs,
    radicalAngles: radicalAngles,
    hydrogensFirst: hydrogensFirst,
  );
}

enum BondOrder {
  single(1),
  double(2),
  triple(3),

  /// A bond forming or breaking in a transition state, drawn dashed. It's
  /// half a bond when hydrogens fill its atoms up
  /// ([Molecule.transitionStateValence]), so they gain none for it, but it
  /// isn't a whole one, so it adds nothing to [Molecule.bondOrderSum] and
  /// valence checks. Stereo analysis and exchange formats leave it out
  /// (`resolveDrawnBonds`).
  transitionState(0),

  /// A hydrogen bond, drawn dotted as IUPAC's 2008 recommendations draw
  /// partial bonds (GR-1.8). It isn't a covalent bond, so it counts for
  /// nothing, and the donor keeps its hydrogen. Stereo analysis and
  /// exchange formats leave it out (`resolveDrawnBonds`).
  hydrogenBond(0);

  const BondOrder(this.value);

  final int value;

  /// Either kind of partial bond, which closes no rings and which exchange
  /// formats leave out.
  bool get isPartial => this == transitionState || this == hydrogenBond;
}

/// Wedge, hash, wavy and perspective bonds point from [Bond.begin] to
/// [Bond.end].
///
/// An unwedged hash, the same width all along, is a back edge in a ring,
/// showing only depth, or elsewhere points away from the viewer like a
/// hash, from whichever end `resolveDrawnBonds` finds is the stereocentre.
///
/// Bold and perspective bonds only show depth, as the front edge of a ring
/// drawn in perspective and the bonds widening towards it, in Haworth
/// projections and chair conformations. They carry no stereo.
enum BondStereo {
  none,
  wedge,
  hash,
  wavy,
  crossed,
  bold,
  perspective,
  unwedgedHash,
}

/// The side of a double bond's second line, seen from [Bond.begin] towards
/// [Bond.end] in molfile coordinates (y up).
enum DoubleBondSide { left, right }

final class Bond {
  const Bond(
    this.begin,
    this.end, {
    this.order = BondOrder.single,
    this.stereo = BondStereo.none,
    this.doubleBondSide,
    this.delocalised = false,
    this.dashedLines = 0,
  });

  final int begin;
  final int end;
  final BondOrder order;
  final BondStereo stereo;

  /// How many of a double or triple bond's lines are drawn dashed, as
  /// forming or breaking in a transition state: up to all of them, and 0
  /// for a bond as its [order] says. A single dashed line is the second
  /// line of a double bond or an outer line of a triple bond, on its
  /// [doubleBondSide]; two are a triple bond's outer lines. Each is half a
  /// bond when hydrogens fill its atoms up
  /// ([Molecule.transitionStateValence]), and only the solid lines add to
  /// [Molecule.bondOrderSum] and are written to exchange formats
  /// (`resolveDrawnBonds`).
  final int dashedLines;

  /// The lines drawn solid: all of them, unless some are [dashedLines].
  int get solidLines => order.value <= 1
      ? order.value
      : order.value - dashedLines.clamp(0, order.value);

  /// Where a double bond's second line goes, or null for an editor to place
  /// it. Only layout: chemistry and exchange formats ignore it.
  final DoubleBondSide? doubleBondSide;

  /// Drawn delocalised: in an aromatic ring with a circle inside, elsewhere
  /// as a single line with a curve along it and the delocalised bonds next
  /// to it, as for the allyl cation. [order] keeps the Kekulé structure,
  /// which valence and exchange formats use, and which the bond shows again
  /// once it's no longer delocalised. Only how it's drawn, and how SMILES
  /// writes circled rings: lower-case aromatic atoms.
  final bool delocalised;

  /// A delocalised bond shows none of its own lines, so it has no dashed
  /// ones either.
  Bond withDelocalised(bool delocalised) => Bond(
    begin,
    end,
    order: order,
    stereo: stereo,
    doubleBondSide: doubleBondSide,
    delocalised: delocalised,
    dashedLines: delocalised ? 0 : dashedLines,
  );

  int otherAtom(int atomId) => atomId == begin ? end : begin;

  /// A bond like this one between [atomId] and [added], which takes the
  /// place [from] has in this one, so a wedge keeps its narrow end.
  Bond between(int atomId, int added, {required int from}) => Bond(
    begin == from ? added : atomId,
    begin == from ? atomId : added,
    order: order,
    stereo: stereo,
    doubleBondSide: doubleBondSide,
    delocalised: delocalised,
    dashedLines: dashedLines,
  );
}

/// Immutable, so an editor can implement undo by keeping earlier versions.
/// Atom and bond ids are never reused within an edit history, so they stay
/// valid references across versions.
final class Molecule {
  /// Throws an [ArgumentError] if a bond refers to a missing atom, connects an
  /// atom to itself or duplicates another bond between the same two atoms.
  Molecule({Map<int, Atom> atoms = const {}, Map<int, Bond> bonds = const {}})
    : this._(atoms, bonds, null, null);

  Molecule._(
    Map<int, Atom> atoms,
    Map<int, Bond> bonds,
    int? nextAtomId,
    int? nextBondId,
  ) : atoms = Map.unmodifiable(atoms),
      bonds = Map.unmodifiable(bonds),
      _nextAtomId = nextAtomId ?? _nextId(atoms.keys),
      _nextBondId = nextBondId ?? _nextId(bonds.keys),
      _bondIdsByAtom = _buildAdjacency(atoms, bonds);

  /// [from] with other [atoms] under the same ids. Its bonds and which atom
  /// has which stay as they are, so they're taken over rather than checked
  /// and sorted again, which moving a large structure would do for every
  /// atom with every step.
  Molecule._withAtoms(Molecule from, Map<int, Atom> atoms)
    : atoms = Map.unmodifiable(atoms),
      bonds = from.bonds,
      _nextAtomId = from._nextAtomId,
      _nextBondId = from._nextBondId,
      _bondIdsByAtom = from._bondIdsByAtom;

  final Map<int, Atom> atoms;
  final Map<int, Bond> bonds;
  final int _nextAtomId;
  final int _nextBondId;
  final Map<int, List<int>> _bondIdsByAtom;

  static int _nextId(Iterable<int> ids) =>
      ids.fold(-1, (highest, id) => id > highest ? id : highest) + 1;

  static Map<int, List<int>> _buildAdjacency(
    Map<int, Atom> atoms,
    Map<int, Bond> bonds,
  ) {
    final adjacency = <int, List<int>>{for (final id in atoms.keys) id: []};
    final seenPairs = <(int, int)>{};

    bonds.forEach((bondId, bond) {
      final begin = adjacency[bond.begin];
      final end = adjacency[bond.end];
      if (begin == null || end == null) {
        throw ArgumentError('Bond $bondId refers to a missing atom');
      }
      if (bond.begin == bond.end) {
        throw ArgumentError('Bond $bondId connects an atom to itself');
      }
      final pair = bond.begin < bond.end
          ? (bond.begin, bond.end)
          : (bond.end, bond.begin);
      if (!seenPairs.add(pair)) {
        throw ArgumentError('Bond $bondId duplicates an existing bond');
      }
      begin.add(bondId);
      end.add(bondId);
    });

    return {
      for (final MapEntry(key: atomId, value: bondIds) in adjacency.entries)
        atomId: List.unmodifiable(
          bondIds..sort(
            (a, b) => bonds[a]!
                .otherAtom(atomId)
                .compareTo(bonds[b]!.otherAtom(atomId)),
          ),
        ),
    };
  }

  /// Ordered by neighbouring atom id, which keeps SMILES output repeatable.
  /// The list can't be changed.
  List<int> bondIdsOf(int atomId) => _requireBonds(atomId);

  List<int> _requireBonds(int atomId) =>
      _bondIdsByAtom[atomId] ??
      (throw ArgumentError.value(atomId, 'atomId', 'No such atom'));

  /// Counts solid lines only, so neither transition-state bonds nor the
  /// dashed lines of double and triple bonds add to it. A bond to several
  /// of a placeholder, as to R_2, counts once for each ([severalAt]), as
  /// the nitrogen of N–R₂ has two bonds.
  int bondOrderSum(int atomId) {
    var sum = 0;
    for (final bondId in _requireBonds(atomId)) {
      final bond = bonds[bondId]!;
      sum += _holdsSeveral
          ? bond.solidLines * severalAt(this, bond.otherAtom(atomId))
          : bond.solidLines;
    }
    return sum;
  }

  /// Whether any atom names several of a placeholder, as R_2. Few drawings
  /// have one, and this is asked once rather than for every bond.
  late final bool _holdsSeveral = atoms.values.any(
    (atom) => placeholderCount(atom.alias) > 1,
  );

  /// The whole bonds an atom's transition-state bonds and the dashed lines
  /// of its double and triple bonds stand for when hydrogens fill it up.
  /// Each is half a bond, forming or breaking, so the carbon of an SN2
  /// transition state has one bond between its two, and the end of a diene
  /// drawn with a dashed second line one between that line and the bond
  /// forming. An odd half rounds up, so a leaving group's oxygen gains no
  /// hydrogen, except at an atom with a double or triple bond drawn whole
  /// and no dashed lines: there the π bond is the other half that's
  /// changing, so the end of a diene in a Diels–Alder transition state
  /// keeps its two hydrogens with its double bond drawn solid too.
  int transitionStateValence(int atomId) {
    var halves = 0;
    var dashed = 0;
    var multiple = false;
    for (final id in _requireBonds(atomId)) {
      final bond = bonds[id]!;
      if (bond.order == BondOrder.transitionState) halves++;
      final lines = bond.order.value - bond.solidLines;
      dashed += lines;
      if (bond.order.value > 1 && lines == 0) multiple = true;
    }
    halves += dashed;
    return multiple && dashed == 0 ? halves ~/ 2 : (halves + 1) ~/ 2;
  }

  /// Excludes hydrogens drawn as separate atoms. Transition-state bonds
  /// count as [transitionStateValence] says.
  int hydrogenCount(int atomId) {
    final atom = atoms[atomId]!;
    if (atom.alias != null) return atom.explicitHydrogens ?? 0;
    return atom.explicitHydrogens ??
        implicitHydrogenCount(
          atom.element,
          bondOrderSum: bondOrderSum(atomId) + transitionStateValence(atomId),
          charge: atom.charge,
          radicalElectrons: atom.radical.electrons,
          electronPairs: atom.electronPairs.length,
        );
  }

  /// Bonds, hydrogens and radical electrons, with double bonds counted twice.
  int usedValence(int atomId) =>
      bondOrderSum(atomId) +
      hydrogenCount(atomId) +
      atoms[atomId]!.radical.electrons;

  /// The atom's own electrons in use: one for each of [usedValence], which
  /// shares a pair with a neighbour, and two for each electron pair drawn.
  int usedElectrons(int atomId) =>
      usedValence(atomId) + 2 * atoms[atomId]!.electronPairs.length;

  /// An editor should show this as a warning, not block it, because chemists
  /// sometimes draw unusual structures on purpose.
  bool hasValenceProblem(int atomId) {
    final atom = atoms[atomId]!;
    if (atom.alias != null) return false;
    final maximum = maximumValence(atom.element, atom.charge);
    return maximum != null && usedValence(atomId) > maximum;
  }

  /// Whether an atom's drawn electron pairs, with its bonds, hydrogens and
  /// radical electrons, use more electrons than its valence shell holds
  /// ([usedElectrons] over [valenceElectronCount]), as an oxygen with two
  /// bonds and three pairs. Fewer pairs are fine, as pairs are drawn only
  /// where a mechanism needs them. A warning, like [hasValenceProblem],
  /// which catches too many bonds the same way against [maximumValence].
  bool hasTooManyElectronPairs(int atomId) {
    final atom = atoms[atomId]!;
    if (atom.alias != null || atom.electronPairs.isEmpty) return false;
    final electrons = valenceElectronCount(atom.element, atom.charge);
    return electrons != null && usedElectrons(atomId) > electrons;
  }

  /// Whether an atom has fewer bonds than its element typically forms, such
  /// as a carbon with one bond and two fixed hydrogens. Only fixed hydrogen
  /// counts can cause this, because implicit hydrogens always fill an atom up
  /// to a typical valence. A warning, like [hasValenceProblem].
  bool hasUnfilledValence(int atomId) {
    final atom = atoms[atomId]!;
    if (atom.explicitHydrogens == null || atom.alias != null) return false;
    final valences = typicalValences(atom.element, atom.charge);
    final used = usedValence(atomId);
    return valences.isNotEmpty &&
        used < valences.last &&
        !valences.contains(used);
  }

  (Molecule, int) addAtom(Atom atom) {
    final id = _nextAtomId;
    return (_copy(atoms: {...atoms, id: atom}, nextAtomId: id + 1), id);
  }

  (Molecule, int) addBond(Bond bond) {
    final id = _nextBondId;
    return (_copy(bonds: {...bonds, id: bond}, nextBondId: id + 1), id);
  }

  Molecule replaceAtom(int id, Atom atom) {
    _requireBonds(id);
    return Molecule._withAtoms(this, {...atoms, id: atom});
  }

  /// Each atom whose id is in [replaced] replaced by the atom given for
  /// it, all at once.
  Molecule replaceAtoms(Map<int, Atom> replaced) {
    if (replaced.isEmpty) return this;
    replaced.keys.forEach(_requireBonds);
    return Molecule._withAtoms(this, {
      for (final MapEntry(key: id, value: atom) in atoms.entries)
        id: replaced[id] ?? atom,
    });
  }

  Molecule replaceBond(int id, Bond bond) {
    if (!bonds.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'No such bond');
    }
    return _copy(bonds: {...bonds, id: bond});
  }

  Molecule removeAtom(int id) {
    final removedBonds = _requireBonds(id).toSet();
    return _copy(
      atoms: {...atoms}..remove(id),
      bonds: {...bonds}
        ..removeWhere((bondId, _) => removedBonds.contains(bondId)),
    );
  }

  Molecule removeBond(int id) {
    if (!bonds.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'No such bond');
    }
    return _copy(bonds: {...bonds}..remove(id));
  }

  /// Bond [id] moved to the end of [bonds], keeping its id. Drawings draw
  /// bonds in this order, so where bonds cross, a later one is in front.
  Molecule moveBondToEnd(int id) => _moveBond(id, toEnd: true);

  /// Bond [id] moved to the start of [bonds], keeping its id, so it's drawn
  /// behind every bond it crosses.
  Molecule moveBondToStart(int id) => _moveBond(id, toEnd: false);

  Molecule _moveBond(int id, {required bool toEnd}) {
    final bond = bonds[id];
    if (bond == null) throw ArgumentError.value(id, 'id', 'No such bond');
    final others = {...bonds}..remove(id);
    return _copy(bonds: toEnd ? {...others, id: bond} : {id: bond, ...others});
  }

  Molecule _copy({
    Map<int, Atom>? atoms,
    Map<int, Bond>? bonds,
    int? nextAtomId,
    int? nextBondId,
  }) => Molecule._(
    atoms ?? this.atoms,
    bonds ?? this.bonds,
    nextAtomId ?? _nextAtomId,
    nextBondId ?? _nextBondId,
  );
}

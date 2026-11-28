import 'dart:math' as math;

import 'chemical_element.dart';
import 'molecule.dart';

/// A group written as a label, such as OMe or CO₂Me, that stands for atoms.
final class Abbreviation {
  Abbreviation._(this.name, this.reversed, String fragment, this.charge)
    : _fragment = _Fragment.parse(fragment);

  /// As written when its bond comes from the left, such as "CO2Me".
  final String name;

  /// As written when its bond comes from the right, such as "MeO2C", so the
  /// atom it's bonded through still faces the bond.
  final String reversed;

  /// The charge typed with it, such as −1 for CO₂⁻, which the group's own
  /// atoms carry.
  final int charge;

  final _Fragment _fragment;

  /// How many bonds it forms to the rest of the structure.
  int get bonds => 1;

  /// The group's atoms and bonds, its first atom the one it's bonded
  /// through.
  Molecule get atoms => _fragment.molecule;
}

/// The group a label stands for, written either way round, such as "OMe" or
/// "MeO", with the [charge] typed with it, or null for text Covalence
/// doesn't know.
Abbreviation? findAbbreviation(String text, {int charge = 0}) =>
    _byText[(text, charge)];

final _byText = {
  for (final abbreviation in _abbreviations)
    for (final text in {abbreviation.name, abbreviation.reversed})
      (text, abbreviation.charge): abbreviation,
};

/// Written for Covalence, in a SMILES subset that [_Fragment.parse] reads:
/// the first atom is the one the group is bonded through. Spellings with a
/// hyphen, such as t-Bu, are separate entries.
final _abbreviations = [
  for (final (name, reversed, fragment, charge) in _table)
    Abbreviation._(name, reversed, fragment, charge),
];

const _phenyl = 'C1=CC=CC=C1';
const _tolyl = 'C1=CC=C(C)C=C1';
const _tBu = 'C(C)(C)C';

const _table = [
  ('Me', 'Me', 'C', 0),
  ('Et', 'Et', 'CC', 0),
  ('Pr', 'Pr', 'CCC', 0),
  ('nPr', 'nPr', 'CCC', 0),
  ('n-Pr', 'n-Pr', 'CCC', 0),
  ('iPr', 'iPr', 'C(C)C', 0),
  ('i-Pr', 'i-Pr', 'C(C)C', 0),
  ('Bu', 'Bu', 'CCCC', 0),
  ('nBu', 'nBu', 'CCCC', 0),
  ('n-Bu', 'n-Bu', 'CCCC', 0),
  ('iBu', 'iBu', 'CC(C)C', 0),
  ('i-Bu', 'i-Bu', 'CC(C)C', 0),
  ('sBu', 'sBu', 'C(C)CC', 0),
  ('s-Bu', 's-Bu', 'C(C)CC', 0),
  ('tBu', 'tBu', _tBu, 0),
  ('t-Bu', 't-Bu', _tBu, 0),
  ('Ph', 'Ph', _phenyl, 0),
  ('Bn', 'Bn', 'C$_phenyl', 0),
  ('Tol', 'Tol', _tolyl, 0),
  ('Ac', 'Ac', 'C(=O)C', 0),
  ('Bz', 'Bz', 'C(=O)$_phenyl', 0),
  ('Boc', 'Boc', 'C(=O)O$_tBu', 0),
  ('Cbz', 'Cbz', 'C(=O)OC$_phenyl', 0),
  ('Ts', 'Ts', 'S(=O)(=O)$_tolyl', 0),
  ('Ms', 'Ms', 'S(=O)(=O)C', 0),
  ('Tf', 'Tf', 'S(=O)(=O)C(F)(F)F', 0),
  ('TMS', 'TMS', '[Si](C)(C)C', 0),
  ('TES', 'TES', '[Si](CC)(CC)CC', 0),
  ('TBS', 'TBS', '[Si](C)(C)$_tBu', 0),
  ('TBDMS', 'TBDMS', '[Si](C)(C)$_tBu', 0),
  ('TIPS', 'TIPS', '[Si](C(C)C)(C(C)C)C(C)C', 0),
  ('OMe', 'MeO', 'OC', 0),
  ('OEt', 'EtO', 'OCC', 0),
  ('OiPr', 'iPrO', 'OC(C)C', 0),
  ('OtBu', 'tBuO', 'O$_tBu', 0),
  ('OPh', 'PhO', 'O$_phenyl', 0),
  ('OBn', 'BnO', 'OC$_phenyl', 0),
  ('OAc', 'AcO', 'OC(=O)C', 0),
  ('OBz', 'BzO', 'OC(=O)$_phenyl', 0),
  ('OBoc', 'BocO', 'OC(=O)O$_tBu', 0),
  ('OTs', 'TsO', 'OS(=O)(=O)$_tolyl', 0),
  ('OMs', 'MsO', 'OS(=O)(=O)C', 0),
  ('OTf', 'TfO', 'OS(=O)(=O)C(F)(F)F', 0),
  ('OTMS', 'TMSO', 'O[Si](C)(C)C', 0),
  ('OTBS', 'TBSO', 'O[Si](C)(C)$_tBu', 0),
  ('OTIPS', 'TIPSO', 'O[Si](C(C)C)(C(C)C)C(C)C', 0),
  ('SMe', 'MeS', 'SC', 0),
  ('SPh', 'PhS', 'S$_phenyl', 0),
  ('NMe2', 'Me2N', 'N(C)C', 0),
  ('NEt2', 'Et2N', 'N(CC)CC', 0),
  ('NHMe', 'MeHN', 'NC', 0),
  ('NHAc', 'AcHN', 'NC(=O)C', 0),
  ('NHBoc', 'BocHN', 'NC(=O)O$_tBu', 0),
  ('NHCbz', 'CbzHN', 'NC(=O)OC$_phenyl', 0),
  ('NHTs', 'TsHN', 'NS(=O)(=O)$_tolyl', 0),
  ('NHPh', 'PhHN', 'N$_phenyl', 0),
  ('NO2', 'O2N', '[N+](=O)[O-]', 0),
  ('CN', 'NC', 'C#N', 0),
  ('CF3', 'F3C', 'C(F)(F)F', 0),
  ('CCl3', 'Cl3C', 'C(Cl)(Cl)Cl', 0),
  ('CHO', 'OHC', 'C=O', 0),
  ('COOH', 'HOOC', 'C(=O)O', 0),
  ('CO2H', 'HO2C', 'C(=O)O', 0),
  ('COOMe', 'MeOOC', 'C(=O)OC', 0),
  ('CO2Me', 'MeO2C', 'C(=O)OC', 0),
  ('COOEt', 'EtOOC', 'C(=O)OCC', 0),
  ('CO2Et', 'EtO2C', 'C(=O)OCC', 0),
  ('CO2tBu', 'tBuO2C', 'C(=O)O$_tBu', 0),
  ('CO2Bn', 'BnO2C', 'C(=O)OC$_phenyl', 0),
  ('COMe', 'MeOC', 'C(=O)C', 0),
  ('COPh', 'PhOC', 'C(=O)$_phenyl', 0),
  ('CONH2', 'H2NOC', 'C(=O)N', 0),
  ('CONMe2', 'Me2NOC', 'C(=O)N(C)C', 0),
  ('SO2Me', 'MeO2S', 'S(=O)(=O)C', 0),
  ('SO2Ph', 'PhO2S', 'S(=O)(=O)$_phenyl', 0),
  ('SO3H', 'HO3S', 'S(=O)(=O)O', 0),
  ('PPh2', 'Ph2P', 'P($_phenyl)$_phenyl', 0),
  ('CO2', 'O2C', 'C(=O)[O-]', -1),
  ('COO', 'OOC', 'C(=O)[O-]', -1),
  ('SO3', 'O3S', 'S(=O)(=O)[O-]', -1),
  ('NMe3', 'Me3N', '[N+](C)(C)C', 1),
];

/// [molecule] with every atom labelled with a known group replaced by the
/// group's atoms, for exports that hold structures rather than drawings,
/// such as SMILES. The atom keeps its id and place as the atom the group is
/// bonded through, and the group's other atoms go out from it, away from its
/// bonds, laid out with the usual bond length and angles. Other labels stay
/// as they are.
Molecule expandAbbreviations(Molecule molecule) {
  var result = molecule;
  for (final MapEntry(key: id, value: atom) in molecule.atoms.entries) {
    final alias = atom.alias;
    if (alias == null) continue;
    final abbreviation = findAbbreviation(alias, charge: atom.charge);
    if (abbreviation == null) continue;
    result = _expand(result, id, abbreviation);
  }
  return result;
}

Molecule _expand(Molecule molecule, int atomId, Abbreviation abbreviation) {
  final atom = molecule.atoms[atomId]!;
  final fragment = abbreviation._fragment;
  final group = fragment.molecule;
  final first = group.atoms[0]!;
  var result = molecule.replaceAtom(
    atomId,
    Atom(
      first.element,
      position: atom.position,
      charge: first.charge,
      isotope: atom.isotope,
      radical: atom.radical,
    ),
  );
  // Away from the atom's bonds, as its label points.
  var outX = 0.0;
  var outY = 0.0;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final other =
        molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!.position;
    final dx = atom.position.x - other.x;
    final dy = atom.position.y - other.y;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length > 0) {
      outX += dx / length;
      outY += dy / length;
    }
  }
  final angle = outX == 0 && outY == 0 ? 0.0 : math.atan2(outY, outX);
  final cos = math.cos(angle);
  final sin = math.sin(angle);
  final ids = <int, int>{0: atomId};
  for (final MapEntry(key: id, value: part) in group.atoms.entries) {
    if (id == 0) continue;
    final local = fragment.layout[id]!;
    final int newId;
    (result, newId) = result.addAtom(
      Atom(
        part.element,
        position: Point2(
          atom.position.x + local.x * cos - local.y * sin,
          atom.position.y + local.x * sin + local.y * cos,
        ),
        charge: part.charge,
      ),
    );
    ids[id] = newId;
  }
  for (final bond in group.bonds.values) {
    (result, _) = result.addBond(
      Bond(ids[bond.begin]!, ids[bond.end]!, order: bond.order),
    );
  }
  return result;
}

/// A group's atoms, read from a SMILES subset: atoms of the organic subset
/// or in brackets with a charge, such as [N+] or [Si], double and triple
/// bonds, branches and ring closures. Aromatic lower-case atoms aren't
/// needed, as the table writes rings in Kekulé form.
final class _Fragment {
  _Fragment._(this.molecule, this.layout);

  factory _Fragment.parse(String smiles) {
    final atoms = <int, Atom>{};
    final bonds = <(int, int, BondOrder)>[];
    final parents = <int, int>{};
    final rings = <(int, int)>[];
    final openRings = <String, (int, BondOrder)>{};
    final branches = <int>[];
    int? previous;
    var order = BondOrder.single;
    var i = 0;
    void addAtom(String symbol, int charge) {
      final id = atoms.length;
      atoms[id] = Atom(ChemicalElement.parse(symbol), charge: charge);
      if (previous case final from?) {
        bonds.add((from, id, order));
        parents[id] = from;
      }
      previous = id;
      order = BondOrder.single;
    }

    while (i < smiles.length) {
      final char = smiles[i];
      if (char == '(') {
        branches.add(previous!);
        i++;
      } else if (char == ')') {
        previous = branches.removeLast();
        i++;
      } else if (char == '=') {
        order = BondOrder.double;
        i++;
      } else if (char == '#') {
        order = BondOrder.triple;
        i++;
      } else if (char == '[') {
        final end = smiles.indexOf(']', i);
        final inside = smiles.substring(i + 1, end);
        final match = RegExp(r'^([A-Z][a-z]?)([+-]?)$').firstMatch(inside)!;
        addAtom(match[1]!, switch (match[2]) {
          '+' => 1,
          '-' => -1,
          _ => 0,
        });
        i = end + 1;
      } else if (RegExp(r'\d').hasMatch(char)) {
        if (openRings.remove(char) case (final start, final startOrder)) {
          final ringOrder = order == BondOrder.single ? startOrder : order;
          bonds.add((start, previous!, ringOrder));
          rings.add((start, previous!));
          order = BondOrder.single;
        } else {
          openRings[char] = (previous!, order);
          order = BondOrder.single;
        }
        i++;
      } else {
        final two = i + 1 < smiles.length ? smiles.substring(i, i + 2) : '';
        final symbol = two == 'Cl' || two == 'Br' ? two : char;
        addAtom(symbol, 0);
        i += symbol.length;
      }
    }
    final molecule = Molecule(
      atoms: atoms,
      bonds: {
        for (final (j, (a, b, bondOrder)) in bonds.indexed)
          j: Bond(a, b, order: bondOrder),
      },
    );
    return _Fragment._(molecule, _layOut(molecule, parents, rings));
  }

  final Molecule molecule;

  /// Where each atom goes, in molfile coordinates, with the first at the
  /// origin and the bond to the rest of the structure coming in from the
  /// left, so the group points along the x axis.
  final Map<int, Point2> layout;
}

const _bondLength = 1.5;

/// Chains zigzag at 120°, branches spread out, and rings are regular
/// polygons, each entered at one of its corners. Rings mustn't be fused.
Map<int, Point2> _layOut(
  Molecule molecule,
  Map<int, int> parents,
  List<(int, int)> closures,
) {
  // The atoms of each ring in order around it: the path between a ring
  // closure's ends through the atoms' parents.
  final rings = <List<int>>[];
  for (final (a, b) in closures) {
    final up = [b];
    while (up.last != a) {
      up.add(parents[up.last]!);
    }
    rings.add(up.reversed.toList());
  }
  final positions = <int, Point2>{0: const Point2(0, 0)};

  void place(int atom, double direction, int side) {
    final ring = rings.where((ring) => ring.contains(atom)).firstOrNull;
    if (ring != null && ring.any((member) => !positions.containsKey(member))) {
      _placeRing(ring, atom, direction, positions);
      final centre = _centre(ring, positions);
      for (final member in ring) {
        final at = positions[member]!;
        final outward = math.atan2(at.y - centre.y, at.x - centre.x);
        for (final next in _unplaced(molecule, member, positions)) {
          positions[next] = _step(at, outward);
          place(next, outward, 1);
        }
      }
      return;
    }
    // Branches that go on come first, so with three of them the chain goes
    // straight on and the ends stick out to the sides, as in a tosyl group.
    final next = _unplaced(molecule, atom, positions)
      ..sort(
        (a, b) => molecule
            .bondIdsOf(b)
            .length
            .compareTo(molecule.bondIdsOf(a).length),
      );
    final turns = switch (next.length) {
      0 => const <double>[],
      1 => [side * math.pi / 3],
      2 => [math.pi / 3, -math.pi / 3],
      _ => [0.0, math.pi / 2, -math.pi / 2, math.pi],
    };
    final at = positions[atom]!;
    for (final (j, child) in next.indexed) {
      final turn = direction + turns[j % turns.length];
      positions[child] = _step(at, turn);
      place(child, turn, -side);
    }
  }

  place(0, 0, 1);
  return positions;
}

List<int> _unplaced(Molecule molecule, int atom, Map<int, Point2> positions) =>
    [
      for (final bondId in molecule.bondIdsOf(atom))
        if (molecule.bonds[bondId]!.otherAtom(atom) case final other
            when !positions.containsKey(other))
          other,
    ];

Point2 _step(Point2 from, double angle) => Point2(
  from.x + _bondLength * math.cos(angle),
  from.y + _bondLength * math.sin(angle),
);

/// [ring] as a regular polygon whose corner [entry] points back along
/// [direction], the way into the ring.
void _placeRing(
  List<int> ring,
  int entry,
  double direction,
  Map<int, Point2> positions,
) {
  final n = ring.length;
  final radius = _bondLength / (2 * math.sin(math.pi / n));
  final at = positions[entry]!;
  final centre = Point2(
    at.x + radius * math.cos(direction),
    at.y + radius * math.sin(direction),
  );
  final start = ring.indexOf(entry);
  for (var k = 0; k < n; k++) {
    final angle = direction + math.pi + 2 * math.pi * k / n;
    positions[ring[(start + k) % n]] = Point2(
      centre.x + radius * math.cos(angle),
      centre.y + radius * math.sin(angle),
    );
  }
}

Point2 _centre(List<int> ring, Map<int, Point2> positions) {
  var x = 0.0;
  var y = 0.0;
  for (final atom in ring) {
    x += positions[atom]!.x;
    y += positions[atom]!.y;
  }
  return Point2(x / ring.length, y / ring.length);
}

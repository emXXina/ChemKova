import 'dart:math' as math;

import 'package:covalence_core/covalence_core.dart';

import 'acs_style.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'warnings.dart';

/// Roughly half a capital letter's height plus the ACS margin, so bonds stop
/// short of atom labels.
const _labelClearance = AcsStyle.fontSize * 0.36 + AcsStyle.marginWidth;

/// [editedAtomId] leaves out that atom's label, because a preview of the
/// label being typed is drawn instead, and its warning, whose highlight
/// would fit the old label rather than the preview.
List<DrawOp> renderMolecule(Molecule molecule, {int? editedAtomId}) {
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
        ValenceWarningOp(
          AtomFrame(
            positions[warning.atomId]!,
            atomLabel(molecule, warning.atomId),
          ),
        ),
    for (final bond in molecule.bonds.values)
      ..._bondLines(molecule, bond, positions, labelled),
    for (final id in labelled)
      if (id != editedAtomId) atomLabel(molecule, id)!,
  ];
}

/// The same frame as a warning's, so both mark an atom alike.
AtomHighlightOp atomHighlight(Molecule molecule, int atomId) {
  final position = modelToPage(molecule.atoms[atomId]!.position);
  return AtomHighlightOp(AtomFrame(position, atomLabel(molecule, atomId)));
}

/// Wide enough to cover all lines of a triple bond with some room. Its ends,
/// which reach half the width past the atoms, stay clear of labels.
const _bondHighlightWidth =
    2 * AcsStyle.bondSpacing + 2 * HighlightLayout.padding;

BondHighlightOp bondHighlight(Molecule molecule, int bondId) {
  final bond = molecule.bonds[bondId]!;
  var from = modelToPage(molecule.atoms[bond.begin]!.position);
  var to = modelToPage(molecule.atoms[bond.end]!.position);
  if (from.distanceTo(to) > 0) {
    final direction = (to - from).unit;
    const clearance = _labelClearance + _bondHighlightWidth / 2;
    if (_needsLabel(molecule, bond.begin)) from = from + direction * clearance;
    if (_needsLabel(molecule, bond.end)) to = to - direction * clearance;
  }
  return BondHighlightOp(from, to, _bondHighlightWidth);
}

/// Null for atoms drawn without a label, such as carbons with bonds.
LabelOp? atomLabel(Molecule molecule, int atomId) =>
    _needsLabel(molecule, atomId) ? fullLabel(molecule, atomId) : null;

/// The label of any atom, including carbons that are normally drawn without
/// one, with the hydrogens it implies.
LabelOp fullLabel(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final anchor = modelToPage(atom.position);
  if (atom.alias case final alias?) return LabelOp(anchor, _aliasSpans(alias));
  final count = molecule.hydrogenCount(atomId);
  final symbol = LabelSpan(atom.element.symbol);
  final hydrogens = [
    if (count > 0) const LabelSpan('H'),
    if (count > 1) LabelSpan('$count', subscript: true),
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
/// a plain carbon, so whatever the user set stays visible.
bool _needsLabel(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  return atom.alias != null ||
      atom.element.symbol != 'C' ||
      molecule.bondIdsOf(atomId).isEmpty ||
      atom.explicitHydrogens != null ||
      atom.charge != 0 ||
      atom.isotope != null ||
      atom.radical != Radical.none;
}

final _digitsOrNot = RegExp(r'\d+|\D+');

/// Digits in free text are almost always counts, as in CF3 or (CH2)2, so
/// they're drawn as subscripts.
List<LabelSpan> _aliasSpans(String alias) => [
  for (final match in _digitsOrNot.allMatches(alias))
    LabelSpan(match[0]!, subscript: match[0]!.startsWith(RegExp(r'\d'))),
];

List<LineOp> _bondLines(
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

  LineOp shifted(double distance, {double inset = 0}) => LineOp(
    from + normal * distance + direction * inset,
    to + normal * distance - direction * inset,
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
      // Shortened so its ends meet the bisectors of 120° angles, as in a ring.
      return [
        LineOp(from, to),
        shifted(side * spacing, inset: spacing / math.sqrt(3)),
      ];
  }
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

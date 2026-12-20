// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'chemical_element.dart';
import 'molecule.dart';
import 'placeholders.dart';
import 'valence.dart';

/// A group written as a label, such as OMe, CO₂Me or CH₂OH, that stands for
/// atoms.
final class Abbreviation {
  Abbreviation._(
    this.name,
    this.reversed,
    this._fragment,
    this.charge, {
    this.reversedLead,
    this.drawing,
    List<(int, int)> massNumbersInName = const [],
    List<(int, int)> massNumbersInReversed = const [],
  }) : _massNumbersInName = massNumbersInName,
       _massNumbersInReversed = massNumbersInReversed;

  /// As written when its bond comes from the left, such as "CO2Me".
  final String name;

  /// As written when its bond comes from the right, such as "MeO2C", so the
  /// atom it's bonded through still faces the bond.
  final String reversed;

  final List<(int, int)> _massNumbersInName;
  final List<(int, int)> _massNumbersInReversed;

  /// Where mass numbers stand in [written], which is [name] or [reversed],
  /// as the start and end of the 13 of 13CH3, which labels draw raised
  /// before the symbol, as ¹³CH₃. Deuterium and tritium are written D and
  /// T, so they have none.
  List<(int, int)> massNumbersIn(String written) => written == name
      ? _massNumbersInName
      : written == reversed
      ? _massNumbersInReversed
      : const [];

  /// Where in [reversed] the atom it's bonded through is written, when
  /// that isn't its last letter, as in HOCH₂, or null.
  final int? reversedLead;

  /// The charge typed with it, such as −1 for CO₂⁻, which the group's own
  /// atoms carry.
  final int charge;

  final _Fragment _fragment;

  /// How many bonds it forms to the rest of the structure: 1 for an end
  /// group such as OMe, 2 for a link in a chain, such as CO₂ in an ester or
  /// NMe in a ring, and 0 for a molecule of its own, such as H₂ or O₂ in a
  /// reaction equation.
  int get bonds => _fragment.whole
      ? 0
      : _fragment.out == null
      ? 1
      : 2;

  /// The group's atoms and bonds, its first atom the one it's bonded
  /// through.
  Molecule get atoms => _fragment.molecule;

  /// Whether it's one of the user's own, drawn and saved rather than in
  /// ChemKova's table or read as a formula.
  bool get isDrawn => _fragment.drawn;

  /// For one of the user's own, the drawing it was made from, with its
  /// attachment point, which files carry so it can be added elsewhere.
  final Molecule? drawing;

  /// As written when its bond comes from the right, or null when that's
  /// [name] itself, as for a drawn group without a backwards spelling.
  String? get backwards => reversed == name ? null : reversed;
}

/// A custom group as a drawing carries it: its label, how it's written
/// backwards, and the drawing it's made of, with its attachment point.
typedef GroupDefinition = ({String label, String? backwards, Molecule drawing});

/// The definitions of the custom groups that [molecule]'s labels name, each
/// once, in the order their atoms come, as files carry them: a drawing's
/// own (see [useDrawingGroups]) where it has one, or else the user's.
List<GroupDefinition> groupDefinitionsUsedIn(Molecule molecule) {
  final used = <String, GroupDefinition>{};
  for (final atom in molecule.atoms.values) {
    final alias = atom.alias;
    if (alias == null || atom.charge != 0) continue;
    final definition =
        _fromDrawing[alias] ??
        switch (findAbbreviation(alias)) {
          final group? when group.isDrawn => (
            label: group.name,
            backwards: group.backwards,
            drawing: group.drawing!,
          ),
          _ => null,
        };
    if (definition != null) {
      used.putIfAbsent(definition.label, () => definition);
    }
  }
  return used.values.toList();
}

/// Why [molecule] can't be a group of its own, as Save as Group… draws one,
/// or null if it can: it needs exactly one attachment point, joined by a
/// single bond to the atom the group is bonded through, and atoms besides.
String? drawnGroupProblem(Molecule molecule) {
  final points = [
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      if (isAttachmentPoint(atom)) id,
  ];
  if (points.length != 1) {
    return points.isEmpty
        ? 'It has no attachment point to mark where it\'s bonded.'
        : 'It has ${points.length} attachment points, but a group is '
              'bonded through one.';
  }
  final bonds = molecule.bondIdsOf(points.single);
  if (bonds.length != 1 ||
      molecule.bonds[bonds.single]!.order != BondOrder.single) {
    return 'Its attachment point needs one single bond.';
  }
  if (molecule.atoms.length < 2) return 'It has no atoms.';
  return null;
}

/// The group [molecule] draws, which [drawnGroupProblem] must allow, read
/// as [label], or as [backwards] when its bond comes from the right. Null
/// [backwards] keeps [label], which then ends at the atom it's bonded
/// through, as free text does. Expanding it places its atoms as drawn,
/// turned to its bond, so fused rings work too.
Abbreviation drawnGroup(String label, String? backwards, Molecule molecule) {
  final point = molecule.atoms.keys.firstWhere(
    (id) => isAttachmentPoint(molecule.atoms[id]!),
  );
  final first = molecule.bonds[molecule.bondIdsOf(point).single]!.otherAtom(
    point,
  );
  final order = [
    first,
    for (final id in molecule.atoms.keys)
      if (id != first && id != point) id,
  ];
  final newId = {for (final (i, id) in order.indexed) id: i};
  final from = molecule.atoms[point]!.position;
  final at = molecule.atoms[first]!.position;
  final turn = -_angle(from, at);
  final drawnLength = math.sqrt(
    math.pow(at.x - from.x, 2) + math.pow(at.y - from.y, 2),
  );
  final scale = drawnLength == 0 ? 1.0 : _bondLength / drawnLength;
  final atoms = <int, Atom>{};
  final layout = <int, Point2>{};
  for (final (i, id) in order.indexed) {
    final atom = molecule.atoms[id]!;
    atoms[i] = Atom(
      atom.element,
      charge: atom.charge,
      isotope: atom.isotope,
      radical: atom.radical,
      explicitHydrogens: atom.explicitHydrogens,
      alias: atom.alias,
      hydrogensFirst: atom.hydrogensFirst,
    );
    layout[i] = _turned(
      Point2(
        (atom.position.x - at.x) * scale,
        (atom.position.y - at.y) * scale,
      ),
      turn,
      const Point2(0, 0),
    );
  }
  final bonds = {
    for (final (i, bond) in [
      for (final bond in molecule.bonds.values)
        if (bond.begin != point && bond.end != point) bond,
    ].indexed)
      i: Bond(
        newId[bond.begin]!,
        newId[bond.end]!,
        order: bond.order,
        stereo: bond.stereo,
        doubleBondSide: bond.doubleBondSide,
        delocalised: bond.delocalised,
        dashedLines: bond.dashedLines,
      ),
  };
  return Abbreviation._(
    label,
    backwards ?? label,
    _Fragment.drawn(Molecule(atoms: atoms, bonds: bonds), layout),
    0,
    drawing: molecule,
  );
}

var _drawn = <String, Abbreviation>{};
var _fromDrawing = <String, GroupDefinition>{};

/// Goes up whenever [useDrawnGroups] or [useDrawingGroups] changes what
/// labels read as, so what was worked out from labels before can be told
/// from what holds now.
int get groupsVersion => _groupsVersion;
var _groupsVersion = 0;

/// Keeps [definitions], which a drawing carries but the user's library
/// doesn't hold, such as one whose label means something else there, in
/// place of those kept before. Their labels then read as nothing, neither
/// the library's group nor the drawing's, so nothing wrong reaches exports
/// until the user chooses, and files written meanwhile keep carrying them.
void useDrawingGroups(Iterable<GroupDefinition> definitions) {
  _groupsVersion++;
  _fromDrawing = {
    for (final definition in definitions)
      for (final text in {definition.label, ?definition.backwards})
        text: definition,
  };
}

/// The definition a drawing carries for [text], which [useDrawingGroups]
/// kept, or null.
GroupDefinition? drawingGroupFor(String text) => _fromDrawing[text];

/// The definitions [useDrawingGroups] keeps, each once.
List<GroupDefinition> get drawingGroups => {..._fromDrawing.values}.toList();
var _drawnByLowerCase = <String, String>{};

/// Reads [groups], made by [drawnGroup], as labels from now on, in place of
/// those used before, as the table's groups are read. A label the table or
/// a condensed formula reads already keeps that meaning.
void useDrawnGroups(Iterable<Abbreviation> groups) {
  _groupsVersion++;
  _drawn = {
    for (final group in groups)
      for (final text in {group.name, group.reversed}) text: group,
  };
  _drawnByLowerCase = {
    for (final text in _drawn.keys) text.toLowerCase(): text,
  };
}

/// The group in ChemKova's table, or read as a condensed formula, that
/// [text] names, leaving out the user's own, so it can tell when one of
/// theirs would take a label that's already read.
Abbreviation? findBuiltInAbbreviation(
  String text, {
  int charge = 0,
  int? bonds,
}) {
  if (_byText[(text, charge)] case final known?) return known;
  if (_composed.length > 1000) _composed.clear();
  final wholeFirst = bonds == 0;
  return _composed.putIfAbsent((
    text,
    wholeFirst,
    charge,
  ), () => _compose(text, wholeFirst: wholeFirst, charge: charge));
}

/// The group a label stands for, written either way round, such as "OMe" or
/// "MeO", "CH2OH" or "HOH2C", with the [charge] typed with it, or null for
/// text ChemKova doesn't know.
///
/// Besides the groups in its table, ChemKova reads condensed formulas as
/// chemists write them: elements with their hydrogens, known groups,
/// placeholders, counts and brackets, such as CH₂CH₂OH, CONHMe, C(O)Me,
/// CH(OH)Me, B(OH)₂, (CH₂)₃, NR₂ or CO₂R¹. A placeholder becomes an atom
/// that keeps it as its alias, so the part it stands for stays open. Each
/// atom bonds to the one before it that still has room, so in CO₂Me the
/// methyl goes on the second oxygen, and an O or S without hydrogens takes
/// a double bond where its atom has room for one, as in CHO or SO₂Ph.
/// A [charge] typed with a formula goes on the first atom whose valence
/// fits it, in the order they're read, as on the B of the borate B(R)₂⁻.
///
/// A formula that isn't a group, as no atom is left with room for a bond,
/// is a molecule of its own, with [Abbreviation.bonds] 0, as H₂, O₂, N₂,
/// Cl₂, H₂O₂, H₂SO₄ or MeOH in a reaction equation. [bonds] is how many
/// bonds the labelled atom has: with none, a formula that could be either
/// reads as the molecule, so a lone CO₂ is carbon dioxide rather than the
/// link of an ester.
Abbreviation? findAbbreviation(String text, {int charge = 0, int? bonds}) =>
    charge == 0 && _fromDrawing.containsKey(text)
    ? null
    : findLibraryAbbreviation(text, charge: charge, bonds: bonds);

/// [findAbbreviation] as the user's library reads [text], leaving out what
/// a drawing's own definitions of it suspend.
Abbreviation? findLibraryAbbreviation(
  String text, {
  int charge = 0,
  int? bonds,
}) =>
    findBuiltInAbbreviation(text, charge: charge, bonds: bonds) ??
    (charge == 0 ? _drawn[text] : null);

final _byText = {
  for (final abbreviation in _abbreviations)
    for (final text in {abbreviation.name, abbreviation.reversed})
      (text, abbreviation.charge): abbreviation,
};

final _composed = <(String, bool, int), Abbreviation?>{};

/// The spelling of a group in ChemKova's table, or of one of the user's
/// own, that [text] matches when case is ignored, such as "OTBS" for "otbs"
/// or "MeO" for "meo", with the [charge] typed with it, or null.
String? tableSpellingIgnoringCase(String text, {int charge = 0}) =>
    _byLowerCase[(text.toLowerCase(), charge)] ??
    (charge == 0 ? _drawnByLowerCase[text.toLowerCase()] : null);

/// [tableSpellingIgnoringCase] for ChemKova's own table only.
String? builtInSpellingIgnoringCase(String text, {int charge = 0}) =>
    _byLowerCase[(text.toLowerCase(), charge)];

final _byLowerCase = {
  for (final (text, charge) in _byText.keys.toList().reversed)
    (text.toLowerCase(), charge): text,
};

/// Written for ChemKova, in a SMILES subset that [_Fragment.parse] reads:
/// the first atom is the one the group is bonded through. Spellings with a
/// hyphen, such as t-Bu, are separate entries. Groups that condensed
/// formulas already give, such as OMe or CO₂Me, are listed too, so their
/// usual spellings never depend on how a formula is read.
final _abbreviations = [
  for (final (name, reversed, fragment, charge) in _table)
    Abbreviation._(name, reversed, _Fragment.parse(fragment), charge),
];

/// The groups a condensed formula can contain, matched as written.
final _neutralGroups = [
  for (final abbreviation in _abbreviations)
    if (abbreviation.charge == 0) abbreviation,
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
  ('Cy', 'Cy', 'C1CCCCC1', 0),
  ('Ph', 'Ph', _phenyl, 0),
  ('Bn', 'Bn', 'C$_phenyl', 0),
  ('Tol', 'Tol', _tolyl, 0),
  ('Mes', 'Mes', 'C1=C(C)C=C(C)C=C1C', 0),
  ('PMP', 'PMP', 'C1=CC=C(OC)C=C1', 0),
  ('PMB', 'PMB', 'CC1=CC=C(OC)C=C1', 0),
  ('Tr', 'Tr', 'C($_phenyl)($_phenyl)$_phenyl', 0),
  ('Trt', 'Trt', 'C($_phenyl)($_phenyl)$_phenyl', 0),
  ('Ac', 'Ac', 'C(=O)C', 0),
  ('Piv', 'Piv', 'C(=O)$_tBu', 0),
  ('Bz', 'Bz', 'C(=O)$_phenyl', 0),
  ('Boc', 'Boc', 'C(=O)O$_tBu', 0),
  ('Cbz', 'Cbz', 'C(=O)OC$_phenyl', 0),
  ('Alloc', 'Alloc', 'C(=O)OCC=C', 0),
  ('Troc', 'Troc', 'C(=O)OCC(Cl)(Cl)Cl', 0),
  ('MOM', 'MOM', 'COC', 0),
  ('SEM', 'SEM', 'COCC[Si](C)(C)C', 0),
  ('THP', 'THP', 'C1OCCCC1', 0),
  ('Ts', 'Ts', 'S(=O)(=O)$_tolyl', 0),
  ('Ms', 'Ms', 'S(=O)(=O)C', 0),
  ('Tf', 'Tf', 'S(=O)(=O)C(F)(F)F', 0),
  // 2-Nitrobenzenesulfonyl, as in the Fukuyama amine synthesis.
  ('Ns', 'Ns', 'S(=O)(=O)C1=CC=CC=C1[N+](=O)[O-]', 0),
  ('TMS', 'TMS', '[Si](C)(C)C', 0),
  ('TES', 'TES', '[Si](CC)(CC)CC', 0),
  ('TBS', 'TBS', '[Si](C)(C)$_tBu', 0),
  ('TBDMS', 'TBDMS', '[Si](C)(C)$_tBu', 0),
  ('TIPS', 'TIPS', '[Si](C(C)C)(C(C)C)C(C)C', 0),
  ('TBDPS', 'TBDPS', '[Si]($_phenyl)($_phenyl)$_tBu', 0),
  ('Bpin', 'pinB', 'B1OC(C)(C)C(C)(C)O1', 0),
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
  ('N3', 'N3', 'N=[N+]=[N-]', 0),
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
  // A formula would give P(=O)(=O): the double-bond rule suits S, not P.
  ('PO3H2', 'H2O3P', 'P(=O)(O)O', 0),
  ('PPh2', 'Ph2P', 'P($_phenyl)$_phenyl', 0),
  ('CO2', 'O2C', 'C(=O)[O-]', -1),
  ('COO', 'OOC', 'C(=O)[O-]', -1),
  ('SO3', 'O3S', 'S(=O)(=O)[O-]', -1),
  ('NMe3', 'Me3N', '[N+](C)(C)C', 1),
];

/// [molecule] with every atom labelled with a known group replaced by the
/// group's atoms, for exports that hold structures rather than drawings,
/// such as SMILES. Other labels stay as they are. [onwardOffset] is passed
/// on to [expandAbbreviation] for each atom.
Molecule expandAbbreviations(
  Molecule molecule, {
  double Function(int atomId)? onwardOffset,
}) => expandAbbreviationsToSuperatoms(molecule, onwardOffset: onwardOffset).$1;

/// Atoms that other programs can show as one label again, such as the two
/// of OMe, which molfiles write as a superatom.
final class Superatom {
  const Superatom(this.label, this.atomIds);

  /// As drawn, such as MeO when its bond comes from the right, with its
  /// charge, as in CO2-.
  final String label;
  final Set<int> atomIds;
}

/// [expandAbbreviations], with the atoms each group became.
(Molecule, List<Superatom>) expandAbbreviationsToSuperatoms(
  Molecule molecule, {
  double Function(int atomId)? onwardOffset,
}) {
  var result = molecule;
  final superatoms = <Superatom>[];
  for (final id in molecule.atoms.keys) {
    final atom = molecule.atoms[id]!;
    final group = atom.alias == null
        ? null
        : findAbbreviation(
            atom.alias!,
            charge: atom.charge,
            bonds: molecule.bondIdsOf(id).length,
          );
    if (group == null) continue;
    final label = labelWrittenBackwards(result, id)
        ? group.reversed
        : group.name;
    final before = result.atoms.keys.toSet();
    result = expandAbbreviation(
      result,
      id,
      onwardOffset: onwardOffset?.call(id) ?? 0,
    )!;
    final atomIds = {
      id,
      ...result.atoms.keys.where((atomId) => !before.contains(atomId)),
    };
    // A group of ions, as CO₂Na, falls apart, which a superatom can't.
    if (!_joined(result, atomIds)) continue;
    superatoms.add(Superatom(_withCharge(label, group.charge), atomIds));
  }
  return (result, superatoms);
}

bool _joined(Molecule molecule, Set<int> atomIds) {
  final seen = {atomIds.first};
  final queue = [atomIds.first];
  for (var i = 0; i < queue.length; i++) {
    for (final bondId in molecule.bondIdsOf(queue[i])) {
      final other = molecule.bonds[bondId]!.otherAtom(queue[i]);
      if (atomIds.contains(other) && seen.add(other)) queue.add(other);
    }
  }
  return seen.length == atomIds.length;
}

String _withCharge(String label, int charge) => switch (charge) {
  0 => label,
  1 => '$label+',
  -1 => '$label-',
  _ => '$label${charge.abs()}${charge > 0 ? '+' : '-'}',
};

/// [atomIds] in [molecule] contracted into the atom that bonds them to the
/// rest, labelled [label], if that's an end group ChemKova knows that
/// stands for the same atoms, as when reading a molfile's superatoms back.
/// Null otherwise, leaving the atoms as they are, which keeps the structure.
Molecule? contractSuperatom(Molecule molecule, Set<int> atomIds, String label) {
  final crossing = [
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      if (atomIds.contains(bond.begin) != atomIds.contains(bond.end)) id,
  ];
  if (crossing.length != 1) return null;
  final bond = molecule.bonds[crossing.single]!;
  final attached = atomIds.contains(bond.begin) ? bond.begin : bond.end;

  final signs = RegExp(r'^(.*?)(\d*)([+-])$').firstMatch(label);
  final readings = [
    (label, 0),
    if (signs != null && signs[1]!.isNotEmpty)
      (
        signs[1]!,
        (signs[2]!.isEmpty ? 1 : writtenNumber(signs[2]!) ?? 1) *
            (signs[3] == '+' ? 1 : -1),
      ),
    // A count before the sign may belong to the text, as in CO2-.
    if (signs != null && signs[2]!.isNotEmpty)
      ('${signs[1]}${signs[2]}', signs[3] == '+' ? 1 : -1),
  ];
  for (final (text, charge) in readings) {
    final group = findAbbreviation(text, charge: charge);
    if (group == null || group.bonds != 1) continue;
    final probe = Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('C')),
        1: Atom(
          ChemicalElement.parse('C'),
          position: const Point2(_bondLength, 0),
          alias: text,
          charge: charge,
        ),
      },
      bonds: {0: const Bond(0, 1)},
    );
    final expanded = expandAbbreviation(probe, 1)!;
    final groupAtoms = expanded.atoms.keys.where((id) => id != 0).toSet();
    if (_formula(expanded, groupAtoms) != _formula(molecule, atomIds)) {
      continue;
    }
    var result = molecule;
    for (final id in atomIds) {
      if (id != attached) result = result.removeAtom(id);
    }
    final atom = molecule.atoms[attached]!;
    return result.replaceAtom(
      attached,
      Atom(atom.element, position: atom.position, alias: text, charge: charge),
    );
  }
  return null;
}

/// Elements with their counts, hydrogens and charge included, as text that
/// compares equal for the same atoms.
String _formula(Molecule molecule, Set<int> atomIds) {
  final counts = <String, int>{};
  var charge = 0;
  for (final id in atomIds) {
    final symbol = molecule.atoms[id]!.element.symbol;
    counts[symbol] = (counts[symbol] ?? 0) + 1;
    counts['H'] = (counts['H'] ?? 0) + molecule.hydrogenCount(id);
    charge += molecule.atoms[id]!.charge;
  }
  final symbols = counts.keys.toList()..sort();
  return '${[for (final symbol in symbols) '$symbol${counts[symbol]}'].join()}'
      ' $charge';
}

/// The bond a link in a chain, such as CO₂, takes at the far end of its
/// label, where the drawing starts it and expansion gives it to the link's
/// last atom: the one whose neighbour lies furthest along the label as it
/// reads, left to right, or right to left when it's written the other way
/// round. Null unless [atomId] is labelled with a link and has two bonds or
/// more.
int? onwardBond(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final alias = atom.alias;
  if (alias == null) return null;
  if (findAbbreviation(alias, charge: atom.charge)?.bonds != 2) return null;
  final bondIds = molecule.bondIdsOf(atomId);
  if (bondIds.length < 2) return null;
  double x(int bondId) =>
      molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!.position.x;
  final byX = [...bondIds]..sort((a, b) => x(a).compareTo(x(b)));
  return labelWrittenBackwards(molecule, atomId) ? byX.first : byX.last;
}

/// [molecule] with the group [atomId] is labelled with replaced by its
/// atoms, or null if its label isn't a known group. The atom keeps its id
/// and place as the atom the group is bonded through, and the group's other
/// atoms go out from it, away from its bonds and clear of other atoms where
/// they can, with the usual bond length and angles.
///
/// A link in a chain, such as CO₂, carries the chain on from the bond
/// before it and passes its [onwardBond] to its last atom. What comes after
/// it moves along to make room, turned as a whole so the chain zigzags on,
/// which keeps its bonds' lengths and angles and the meaning of its wedges.
/// A ring through the link can't move apart, so its bond stretches instead.
///
/// [onwardOffset] is how far right of the atom, in molfile units, the
/// drawing starts the onward bond, at the far letter of the link's label,
/// such as the O of CO₂. What comes after was drawn from there, so its
/// direction counts from there, or what comes after would turn askew.
Molecule? expandAbbreviation(
  Molecule molecule,
  int atomId, {
  double onwardOffset = 0,
  Abbreviation? as,
}) {
  final atom = molecule.atoms[atomId]!;
  final alias = atom.alias;
  if (alias == null) return null;
  final abbreviation =
      as ??
      findAbbreviation(
        alias,
        charge: atom.charge,
        bonds: molecule.bondIdsOf(atomId).length,
      );
  if (abbreviation == null) return null;

  final fragment = abbreviation._fragment;
  final group = fragment.molecule;
  final first = group.atoms[0]!;
  final position = atom.position;
  final out = fragment.out;
  final outBond = out != null && out != 0 ? onwardBond(molecule, atomId) : null;
  final beyond = outBond == null
      ? const <int>{}
      : _side(molecule, atomId, molecule.bonds[outBond]!.otherAtom(atomId));
  final inserts = outBond != null && beyond.isNotEmpty;

  final away = _awayFrom(molecule, atomId, [
    for (final bondId in molecule.bondIdsOf(atomId))
      if (!inserts || bondId != outBond) bondId,
  ]);
  final others = [
    for (final id in molecule.atoms.keys)
      if (id != atomId && !beyond.contains(id)) ..._labelSpan(molecule, id),
  ];
  final target = inserts
      ? molecule.atoms[molecule.bonds[outBond]!.otherAtom(atomId)]!.position
      : position;
  final onward = _angle(Point2(position.x + onwardOffset, position.y), target);
  final tail = [for (final id in beyond) molecule.atoms[id]!.position];
  final heading = inserts ? _angle(position, _middle(tail)) : 0.0;

  // The clearest placement, then the one turned least from the bonds it
  // carries on from, with what comes after heading where it did, and the
  // link's last atom where the next one was drawn.
  const clearance = 0.75 * _bondLength;
  Map<int, Point2>? placed;
  _TailMove? move;
  var flipped = false;
  var bestCost = double.infinity;
  for (var step = 0; step <= 6; step++) {
    for (final sign in step == 0 ? const [1] : const [1, -1]) {
      final angle = away + sign * step * math.pi / 12;
      for (final mirrored in const [false, true]) {
        final candidate = {
          for (final MapEntry(key: id, value: local) in fragment.layout.entries)
            id: _turned(
              Point2(local.x, mirrored ? -local.y : local.y),
              angle,
              position,
            ),
        };
        final atoms = [
          for (final MapEntry(key: id, value: at) in candidate.entries)
            if (id != 0) at,
        ];
        // Ties go to the zigzag, then to turning rather than mirroring.
        final moves = inserts
            ? [
                for (final (i, direction) in _zigzag(
                  fragment,
                  candidate,
                  angle,
                ).indexed)
                  for (final reflects in const [false, true])
                    (
                      _TailMove(
                        target,
                        onward,
                        _step(candidate[out]!, direction),
                        direction,
                        reflects: reflects,
                      ),
                      i * 5 + (reflects ? 1 : 0),
                    ),
              ]
            : const [(null, 0)];
        for (final (tailMove, preference) in moves) {
          final moved = [
            if (tailMove != null)
              for (final at in tail) tailMove.apply(at),
          ];
          final distance = math.min(
            _nearest(atoms, others),
            math.min(_nearest(moved, others), _nearest(moved, atoms)),
          );
          var cost = step * 15.0 + preference;
          if (distance < clearance) {
            cost += 1000 + (clearance - distance) * 100;
          }
          if (tailMove != null) {
            final end = candidate[out]!;
            cost +=
                _degreesBetween(heading, _angle(end, _middle(moved))) +
                _degreesBetween(onward, _angle(position, end)) / 2;
          }
          if (cost < bestCost) {
            (placed, move, flipped, bestCost) = (
              candidate,
              tailMove,
              mirrored,
              cost,
            );
          }
        }
      }
    }
  }

  var result = molecule.replaceAtom(
    atomId,
    Atom(
      first.element,
      position: position,
      alias: first.alias,
      charge: first.charge,
      isotope: first.isotope ?? atom.isotope,
      radical: atom.radical,
      explicitHydrogens: first.explicitHydrogens,
      electronPairs: atom.electronPairs,
      radicalAngles: atom.radicalAngles,
    ),
  );
  final ids = <int, int>{0: atomId};
  for (final MapEntry(key: id, value: part) in group.atoms.entries) {
    if (id == 0) continue;
    final int newId;
    (result, newId) = result.addAtom(
      Atom(
        part.element,
        position: placed![id]!,
        charge: part.charge,
        isotope: part.isotope,
        radical: part.radical,
        explicitHydrogens: part.explicitHydrogens,
        alias: part.alias,
      ),
    );
    ids[id] = newId;
  }
  // A drawn group keeps its wedges and double bonds' sides, swapped when
  // it's placed mirrored, so its stereocentres stay as drawn.
  for (final bond in group.bonds.values) {
    (result, _) = result.addBond(
      Bond(
        ids[bond.begin]!,
        ids[bond.end]!,
        order: bond.order,
        stereo: flipped ? _mirroredStereo(bond.stereo) : bond.stereo,
        doubleBondSide: flipped
            ? _mirroredSide(bond.doubleBondSide)
            : bond.doubleBondSide,
        delocalised: bond.delocalised,
        dashedLines: bond.dashedLines,
      ),
    );
  }
  if (move != null) {
    for (final id in beyond) {
      final moved = result.atoms[id]!;
      result = result.replaceAtom(
        id,
        Atom(
          moved.element,
          position: move.apply(moved.position),
          charge: moved.charge,
          isotope: moved.isotope,
          radical: moved.radical,
          explicitHydrogens: moved.explicitHydrogens,
          alias: moved.alias,
          chargeAngle: switch (moved.chargeAngle) {
            final angle? => move.applyToDegrees(angle),
            null => null,
          },
          electronPairs: [
            for (final pair in moved.electronPairs)
              switch (pair.angle) {
                final angle? => ElectronPair(
                  angle: move.applyToDegrees(angle),
                ),
                null => pair,
              },
          ],
          radicalAngles: [
            for (final angle in moved.radicalAngles)
              angle == null ? null : move.applyToDegrees(angle),
          ],
          hydrogensFirst: moved.hydrogensFirst,
        ),
      );
    }
    // Mirrored in the page, wedges turn into hashes to keep each
    // stereocentre as it was, as if the paper were turned over too, and
    // double bonds keep their second line on the same side of the drawing.
    if (move.reflects) {
      for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
        if (!beyond.contains(bond.begin)) continue;
        final stereo = _mirroredStereo(bond.stereo);
        final side = _mirroredSide(bond.doubleBondSide);
        if (stereo == bond.stereo && side == null) continue;
        result = result.replaceBond(
          id,
          Bond(
            bond.begin,
            bond.end,
            order: bond.order,
            stereo: stereo,
            doubleBondSide: side,
            delocalised: bond.delocalised,
            dashedLines: bond.dashedLines,
          ),
        );
      }
    }
  }
  if (outBond != null) {
    final bond = molecule.bonds[outBond]!;
    final end = ids[out]!;
    result = result.replaceBond(
      outBond,
      Bond(
        bond.begin == atomId ? end : bond.begin,
        bond.end == atomId ? end : bond.end,
        order: bond.order,
        stereo: bond.stereo,
        doubleBondSide: bond.doubleBondSide,
        delocalised: bond.delocalised,
        dashedLines: bond.dashedLines,
      ),
    );
  }
  return result;
}

BondStereo _mirroredStereo(BondStereo stereo) => switch (stereo) {
  BondStereo.wedge => BondStereo.hash,
  BondStereo.hash => BondStereo.wedge,
  final unchanged => unchanged,
};

DoubleBondSide? _mirroredSide(DoubleBondSide? side) => switch (side) {
  DoubleBondSide.left => DoubleBondSide.right,
  DoubleBondSide.right => DoubleBondSide.left,
  null => null,
};

/// Directions for a link's onward bond, at the usual 120° to its last bond,
/// first the one that zigzags, turning the other way from the bond before.
List<double> _zigzag(_Fragment fragment, Map<int, Point2> placed, double into) {
  final out = fragment.out!;
  final parent = fragment.parents[out]!;
  final along = _angle(placed[parent]!, placed[out]!);
  final before = parent == 0
      ? into
      : _angle(placed[fragment.parents[parent]!]!, placed[parent]!);
  final previous = math.sin(along - before);
  final zig = previous > 0 ? -1 : 1;
  return [along + zig * math.pi / 3, along - zig * math.pi / 3];
}

/// How what comes after an expanded link moves: its first atom from [from]
/// to [to], and the rest with it, turned or mirrored so the bond to it
/// points [towards] rather than [along], keeping every bond's length.
final class _TailMove {
  _TailMove(
    this.from,
    double along,
    this.to,
    double towards, {
    required this.reflects,
  }) : angle = reflects ? (along + towards) / 2 : towards - along;

  final Point2 from;
  final Point2 to;
  final bool reflects;

  /// The turn, or for a mirror image, the direction of its mirror line.
  final double angle;

  Point2 apply(Point2 point) {
    final x = point.x - from.x;
    final y = point.y - from.y;
    if (!reflects) return _turned(Point2(x, y), angle, to);
    final cos = math.cos(2 * angle);
    final sin = math.sin(2 * angle);
    return Point2(to.x + x * cos + y * sin, to.y + x * sin - y * cos);
  }

  /// A direction in degrees, such as where a charge sits.
  double applyToDegrees(double degrees) {
    final turned = reflects
        ? 2 * angle * 180 / math.pi - degrees
        : degrees + angle * 180 / math.pi;
    return turned % 360;
  }
}

double _degreesBetween(double a, double b) {
  final difference = (a - b).abs() % (2 * math.pi);
  return math.min(difference, 2 * math.pi - difference) * 180 / math.pi;
}

Point2 _middle(List<Point2> points) => Point2(
  points.fold(0.0, (sum, point) => sum + point.x) / points.length,
  points.fold(0.0, (sum, point) => sum + point.y) / points.length,
);

/// [point] turned by [angle] around the origin, then moved by [by].
Point2 _turned(Point2 point, double angle, Point2 by) {
  final cos = math.cos(angle);
  final sin = math.sin(angle);
  return Point2(
    by.x + point.x * cos - point.y * sin,
    by.y + point.x * sin + point.y * cos,
  );
}

double _angle(Point2 from, Point2 to) =>
    math.atan2(to.y - from.y, to.x - from.x);

/// The direction away from [atomId]'s [bondIds], or along the x axis
/// without them.
double _awayFrom(Molecule molecule, int atomId, List<int> bondIds) {
  final position = molecule.atoms[atomId]!.position;
  var x = 0.0;
  var y = 0.0;
  for (final bondId in bondIds) {
    final other =
        molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!.position;
    final dx = position.x - other.x;
    final dy = position.y - other.y;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length > 0) {
      x += dx / length;
      y += dy / length;
    }
  }
  return x == 0 && y == 0 ? 0.0 : math.atan2(y, x);
}

double _nearest(List<Point2> these, List<Point2> those) {
  var nearest = double.infinity;
  for (final a in these) {
    for (final b in those) {
      final dx = a.x - b.x;
      final dy = a.y - b.y;
      nearest = math.min(nearest, math.sqrt(dx * dx + dy * dy));
    }
  }
  return nearest;
}

/// About a 10 pt letter's width, in molfile units, with a bond 14.4 pt long
/// and 1.5 units: wide capitals and narrow subscript digits averaged.
const _letterWidth = 0.6;

/// [id]'s place, and for a label written out, such as COOH, places a
/// letter apart along it: the atom sits at its first letter, so a group
/// laid out beside it only saw that one and went over the others.
Iterable<Point2> _labelSpan(Molecule molecule, int id) sync* {
  final atom = molecule.atoms[id]!;
  yield atom.position;
  final alias = atom.alias;
  if (alias == null) return;
  final letters = alias.replaceAll('^', '').length;
  final way = labelWrittenBackwards(molecule, id) ? -1 : 1;
  for (var i = 1; i < letters; i++) {
    yield Point2(atom.position.x + way * i * _letterWidth, atom.position.y);
  }
}

/// The atoms reachable from [start] without passing [atomId], or none if
/// that leads back to another of [atomId]'s neighbours, as in a ring.
Set<int> _side(Molecule molecule, int atomId, int start) {
  final seen = {start};
  final queue = [start];
  while (queue.isNotEmpty) {
    final at = queue.removeLast();
    for (final bondId in molecule.bondIdsOf(at)) {
      final next = molecule.bonds[bondId]!.otherAtom(at);
      if (next == atomId) {
        if (at != start) return const {};
        continue;
      }
      if (seen.add(next)) queue.add(next);
    }
  }
  return seen;
}

/// Whether [atomId]'s free-text label is written the other way round,
/// ending at its atom, as MeO for OMe: when its bonds lean to the right.
/// Where they leave the side open, without bonds, straight up or down or
/// balanced, it's written as [Atom.hydrogensFirst] says, which reflecting
/// it left to right switches, and so is a label with two bonds or more,
/// such as a link in a chain like CO₂, with one off to its left, which
/// reads left to right until it's reflected, so moving what comes after it
/// to make room can't turn it round. The drawing and exports both follow
/// this, so they agree.
bool labelWrittenBackwards(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final link = atom.alias != null && molecule.bondIdsOf(atomId).length >= 2;
  var lean = 0.0;
  for (final bondId in molecule.bondIdsOf(atomId)) {
    final other =
        molecule.atoms[molecule.bonds[bondId]!.otherAtom(atomId)]!.position;
    final dx = other.x - atom.position.x;
    final dy = other.y - atom.position.y;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length == 0) continue;
    if (link && dx / length < -0.3) return atom.hydrogensFirst;
    lean += dx / length;
  }
  // Leaves out rounding noise from bonds drawn straight up or down.
  if (lean.abs() <= 1e-6) return atom.hydrogensFirst;
  return lean > 0;
}

/// A group's atoms, its first the one it's bonded through, and for a link
/// in a chain, the atom that bonds onward.
final class _Fragment {
  _Fragment(
    this.molecule,
    this.parents,
    this.closures, {
    this.out,
    this.whole = false,
  }) : layout = _layOut(molecule, parents, closures, out),
       drawn = false;

  /// A formula whose [layout] was worked out with bonds it no longer has,
  /// as a salt's ions.
  _Fragment.laidOut(
    this.molecule,
    this.parents,
    this.closures,
    this.layout, {
    this.out,
    this.whole = false,
  }) : drawn = false;

  /// A group laid out as the user drew it.
  _Fragment.drawn(this.molecule, this.layout)
    : parents = const {},
      closures = const [],
      out = null,
      whole = false,
      drawn = true;

  final bool drawn;

  /// A molecule of its own, such as O₂, with no bond to the rest.
  final bool whole;

  /// Reads a SMILES subset: atoms of the organic subset or in brackets with
  /// a charge, such as [N+] or [Si], double and triple bonds, branches and
  /// ring closures. Aromatic lower-case atoms aren't needed, as the table
  /// writes rings in Kekulé form.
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
    return _Fragment(molecule, parents, rings);
  }

  final Molecule molecule;

  /// Where each atom goes, in molfile coordinates, with the first at the
  /// origin and the bond to the rest of the structure coming in from the
  /// left, so the group points along the x axis.
  final Map<int, Point2> layout;

  /// The atom a link in a chain bonds onward through, which may be the
  /// first, as in NMe, or null for an end group.
  final int? out;

  /// Each atom's parent in the order it was read, and the ring closures,
  /// which lay out a formula that contains the group.
  final Map<int, int> parents;
  final List<(int, int)> closures;
}

// Condensed formulas.

sealed class _Token {
  const _Token(this.count);

  /// How often it's repeated, as in O₂ or (CH₂)₃.
  final int count;
}

/// An element with the hydrogens written beside it, such as CH₂ or OH. A
/// mass number before it, as in 13CH3, gives it as that [isotope], and its
/// hydrogens written as D or T are deuterium or tritium, the
/// [hydrogenIsotope], which become atoms of their own, as hydrogens an
/// atom implies have no isotope.
final class _ElementToken extends _Token {
  const _ElementToken(
    this.element,
    this.hydrogens,
    super.count, {
    this.isotope,
    this.hydrogenIsotope,
  });

  final ChemicalElement element;
  final int? hydrogens;
  final int? isotope;
  final int? hydrogenIsotope;
}

/// Hydrogens written after a count or a bracket, as in CO₂H, or as D or T
/// for deuterium or tritium, the [isotope].
final class _HydrogenToken extends _Token {
  const _HydrogenToken(super.count, {this.isotope});

  final int? isotope;
}

final _hydrogen = ChemicalElement.parse('H');

/// H, D or T, as hydrogen of [isotope] is written in a formula.
String _hydrogenLetter(int? isotope) => switch (isotope) {
  2 => 'D',
  3 => 'T',
  _ => 'H',
};

final class _GroupToken extends _Token {
  const _GroupToken(this.group, super.count);

  final Abbreviation group;
}

final class _BracketToken extends _Token {
  const _BracketToken(this.inner, super.count);

  final List<_Token> inner;
}

/// R, R¹, R′, X or Ar in a formula, as in OR, NR₂ or CO₂R¹: an atom that
/// keeps the placeholder as its alias, so the part it stands for stays
/// open, as it does when drawn on its own.
final class _PlaceholderToken extends _Token {
  _PlaceholderToken(this.placeholder, super.count);

  final Placeholder placeholder;

  late final fragment = _Fragment(
    Molecule(atoms: {0: Atom(_carbon, alias: placeholder.label)}),
    const {},
    const [],
  );
}

final _carbon = ChemicalElement.parse('C');
final _nitrogen = ChemicalElement.parse('N');

/// Readings tried per formula, so long text can't take long.
const _maxReadings = 200;

/// How a formula is read: from the atom it's bonded through, or towards
/// it, as written when its bond comes from the right, with each atom's
/// hydrogens before it, as in HOH₂C, or after it, as in HOCH₂.
enum _Reading { forward, backwards, backwardsHydrogensAfter }

/// [text] as a group, or else as a molecule of its own; the other way
/// round with [wholeFirst], for an atom without bonds.
Abbreviation? _compose(
  String text, {
  required bool wholeFirst,
  int charge = 0,
}) {
  if (text.isEmpty || text.length > 40) return null;
  Abbreviation? salt() => charge == 0 ? _composeSalt(text) : null;
  return wholeFirst
      ? _composeWhole(text, charge) ?? salt() ?? _composeGroup(text, charge)
      : _composeGroup(text, charge) ?? _composeWhole(text, charge) ?? salt();
}

final _saltCations = RegExp(
  r'^(?:\(NH4\)(\d+)|(NH4)|(Li|Na|K|Cs|Mg|Ca|Zn)(\d*))(?:\((.+)\)(\d+)|(.+))$',
);

/// A salt written as its cations and then its anion, as Na₂CO₃, K₃PO₄,
/// NaHCO₃, NaBH₄, LiAlH₄, (NH₄)₂SO₄ or Ca₃(PO₄)₂: one metal, or NH₄, with
/// its count, and the rest read as an anion whose charge balances theirs,
/// as SMILES and PubChem write salts. Salts the formula reader reads as
/// they're written, as NaCl or NaOMe (see [_Composer._ionize]), never get
/// here. Each cation is laid out beside one of the anion's charged atoms,
/// half a bond length further than a bond.
Abbreviation? _composeSalt(String text) {
  final match = _saltCations.firstMatch(text);
  if (match == null) return null;
  final ammonium = match[3] == null;
  final cations = writtenNumber(match[1] ?? match[4] ?? '') ?? 1;
  final anions = match[6] == null ? 1 : writtenNumber(match[6]!) ?? 0;
  if (cations < 1 || cations > 6 || anions < 1 || anions > 6) return null;
  final cationCharge = ammonium ? 1 : _formulaMetalBonds[match[3]]!;
  final total = cations * cationCharge;
  if (total % anions != 0) return null;
  final anion = _composeAnion(match[5] ?? match[7]!, total ~/ anions);
  if (anion == null) return null;

  final atoms = <int, Atom>{
    for (var i = 0; i < cations; i++)
      i: ammonium
          ? Atom(_nitrogen, charge: 1)
          : Atom(ChemicalElement.parse(match[3]!), charge: cationCharge),
  };
  final bonds = <Bond>[];
  final parents = <int, int>{};
  final closures = <(int, int)>[];
  final targets = <int>[];
  for (var copy = 0; copy < anions; copy++) {
    final offset = atoms.length;
    for (final MapEntry(key: id, value: atom) in anion.molecule.atoms.entries) {
      atoms[offset + id] = atom;
      for (var k = 0; k < -atom.charge; k++) {
        targets.add(offset + id);
      }
    }
    for (final bond in anion.molecule.bonds.values) {
      bonds.add(
        Bond(offset + bond.begin, offset + bond.end, order: bond.order),
      );
    }
    for (final MapEntry(key: child, value: parent) in anion.parents.entries) {
      parents[offset + child] = offset + parent;
    }
    for (final (a, b) in anion.closures) {
      closures.add((offset + a, offset + b));
    }
  }
  if (targets.length != total) return null;
  final ionic = <(int, int)>{
    for (var i = 0; i < cations; i++)
      for (final target in targets.sublist(
        i * cationCharge,
        (i + 1) * cationCharge,
      ))
        (i, target),
  };
  final bonded = Molecule(
    atoms: atoms,
    bonds: {
      for (final (id, bond) in [
        ...bonds,
        for (final (a, b) in ionic) Bond(a, b),
      ].indexed)
        id: bond,
    },
  );
  final layout = _layOut(bonded, parents, closures, null);
  if (layout.length != atoms.length) return null;
  final fragment = _Fragment.laidOut(
    Molecule(
      atoms: atoms,
      bonds: {for (final (id, bond) in bonds.indexed) id: bond},
    ),
    parents,
    closures,
    _apart(bonded, layout, ionic),
    whole: true,
  );
  return Abbreviation._(text, text, fragment, 0);
}

/// [layout] with what lies beyond each of the [ionic] pairs, seen from the
/// first atom, half a bond length further from it, so the ions' labels and
/// charges keep clear of each other.
Map<int, Point2> _apart(
  Molecule bonded,
  Map<int, Point2> layout,
  Set<(int, int)> ionic,
) {
  final parent = <int, int?>{0: null};
  final queue = [0];
  for (var i = 0; i < queue.length; i++) {
    for (final bondId in bonded.bondIdsOf(queue[i])) {
      final other = bonded.bonds[bondId]!.otherAtom(queue[i]);
      if (parent.containsKey(other)) continue;
      parent[other] = queue[i];
      queue.add(other);
    }
  }
  final positions = {...layout};
  for (final (a, b) in ionic) {
    final (from, child) = parent[b] == a
        ? (a, b)
        : parent[a] == b
        ? (b, a)
        : (null, null);
    if (from == null || child == null) continue;
    final dx = (layout[child]!.x - layout[from]!.x) / 2;
    final dy = (layout[child]!.y - layout[from]!.y) / 2;
    for (final atom in queue) {
      var beyond = false;
      for (int? at = atom; at != null; at = parent[at]) {
        if (at == child) beyond = true;
      }
      if (!beyond) continue;
      final at = positions[atom]!;
      positions[atom] = Point2(at.x + dx, at.y + dy);
    }
  }
  return positions;
}

/// Atoms that carry an anion's charges where it has several, as the
/// oxygens of CO₃²⁻, or the sulfur of S₂O₃²⁻ beside one.
const _anionAtoms = {'O', 'S', 'N'};

/// [text] as a molecule of its own with the charge −[charge]: spread over
/// that many oxygens, sulfurs or nitrogens, as in HCO₃⁻, CO₃²⁻ or PO₄³⁻,
/// or else on the first atom it fits, as the B of BH₄⁻ or the S of S²⁻.
_Fragment? _composeAnion(String text, int charge) {
  var tried = 0;
  for (final tokens in _tokenize(text, 0, text.length, _Reading.forward)) {
    if (++tried > _maxReadings) break;
    final atoms = _atomsIn(tokens);
    if (atoms > 12) continue;
    // Oxygens first, so sulfate is S(=O)(=O)([O-])[O-] rather than [S-].
    for (final takers in const [{'O'}, _anionAtoms]) {
      for (final carbonyls in const [true, false]) {
        for (final charged in _combinations(atoms, charge)) {
          final fragment = _Composer(
            whole: true,
            carbonyls: carbonyls,
            charges: {for (final atom in charged) atom: -1},
          ).compose(tokens);
          if (fragment == null) continue;
          final elements = fragment.molecule.atoms;
          if (charged.every(
            (atom) => takers.contains(elements[atom]!.element.symbol),
          )) {
            return fragment;
          }
        }
      }
    }
  }
  return _composeWhole(text, -charge)?._fragment;
}

/// The sets of [k] of the numbers below [n], in order.
Iterable<List<int>> _combinations(int n, int k) sync* {
  if (k == 0) {
    yield const [];
    return;
  }
  for (var first = 0; first <= n - k; first++) {
    for (final rest in _combinations(n - first - 1, k - 1)) {
      yield [first, for (final r in rest) first + 1 + r];
    }
  }
}

/// [tokens] composed with [charge] on the first atom it fits, in the order
/// they're read, as on the B of B(R)₂⁻ or the N of NMe₃⁺; each atom of the
/// formula takes at least one letter of [text], so there are no more.
_Fragment? _composeCharged(
  List<_Token> tokens,
  String text,
  int charge,
  _Composer Function(int chargedAtom) composer,
) {
  if (_atomsIn(tokens) > _mostAtoms) return null;
  if (charge == 0) return composer(0).compose(tokens);
  for (var atom = 0; atom < text.length; atom++) {
    if (composer(atom).compose(tokens) case final fragment?) return fragment;
  }
  return null;
}

/// Text typed either way round keeps its spelling for that way. Where no
/// reading works with oxygens taking double bonds as they're read, as in
/// B(OMe)₂, whose first O would take one to the boron, it's read again
/// with the double bonds made at the end.
Abbreviation? _composeGroup(String text, int charge) {
  for (final carbonyls in const [true, false]) {
    for (final reading in _Reading.values) {
      var tried = 0;
      for (final tokens in _tokenize(text, 0, text.length, reading)) {
        if (++tried > _maxReadings) break;
        final fragment = _composeCharged(
          tokens,
          text,
          charge,
          (atom) => _Composer(
            carbonyls: carbonyls,
            charge: charge,
            chargedAtom: atom,
          ),
        );
        if (fragment == null) continue;
        final forward = reading == _Reading.forward;
        final first = tokens.first;
        final forwards = _write(tokens, forward: true);
        final backwards = _write(tokens, forward: false);
        final typed = forward ? forwards : backwards;
        return Abbreviation._(
          forward ? text : forwards.text,
          forward ? backwards.text : text,
          fragment,
          charge,
          reversedLead:
              reading == _Reading.backwardsHydrogensAfter &&
                  first is _ElementToken
              ? text.length - _write([first], forward: true).text.length
              : null,
          // A count written as 1, as in OH1, isn't written out again, so the
          // typed spelling can differ; then its mass numbers aren't known.
          massNumbersInName: forward
              ? _sameSpelling(typed, text)
              : forwards.massNumbers,
          massNumbersInReversed: forward
              ? backwards.massNumbers
              : _sameSpelling(typed, text),
        );
      }
    }
  }
  return null;
}

List<(int, int)> _sameSpelling(_Written written, String text) =>
    written.text == text ? written.massNumbers : const [];

/// H₂, D₂, T₂, HD, HT or DT, the hydrogen molecules, or null. Formulas
/// only read hydrogen beside its atom, so they're their own case.
Abbreviation? _hydrogenMolecule(String text) {
  final match = RegExp(r'^([HDT])(?:2|(?!\1)([HDT]))$').firstMatch(text);
  if (match == null) return null;
  int? isotopeOf(String letter) => switch (letter) {
    'D' => 2,
    'T' => 3,
    _ => null,
  };
  final first = isotopeOf(match[1]!);
  final second = isotopeOf(match[2] ?? match[1]!);
  final fragment = _Fragment(
    Molecule(
      atoms: {
        0: Atom(_hydrogen, isotope: first),
        1: Atom(_hydrogen, isotope: second),
      },
      bonds: {0: const Bond(0, 1)},
    ),
    {1: 0},
    const [],
    whole: true,
  );
  return Abbreviation._(text, text, fragment, 0);
}

/// [text] as a molecule of its own, with no bond to the rest, as a label
/// on an atom without bonds in a reaction equation: H₂, O₂, CO₂, H₂O₂,
/// H₂SO₄, MeOH, Et₂O or PhH. Hydrogens written first, as in H₂SO₄, go onto
/// the atoms left with room once all are read. Null where an atom is still
/// left with room, as in OMe, or CO, which needs charges.
Abbreviation? _composeWhole(String text, int charge) {
  if (charge == 0) {
    if (_hydrogenMolecule(text) case final molecule?) return molecule;
  }
  var tried = 0;
  for (final tokens in _tokenize(text, 0, text.length, _Reading.forward)) {
    if (++tried > _maxReadings) break;
    // Oxygens take their double bonds as they're read, so that in CH₃COOH
    // the second O bonds to the carbon rather than to the first O. That
    // leaves H₂SO₄ no single-bonded oxygens for its hydrogens, so it's
    // read again with the double bonds made at the end. Hydrogens written
    // first go onto the atom they're written beside, as in HC≡CH, or else
    // onto the last atoms with room, as the acidic hydrogens of H₃PO₄,
    // whose P would otherwise take one.
    for (final carbonyls in const [true, false]) {
      for (final fromEnd in const [false, true]) {
        final fragment = _composeCharged(
          tokens,
          text,
          charge,
          (atom) => _Composer(
            whole: true,
            carbonyls: carbonyls,
            hydrogensFromEnd: fromEnd,
            charge: charge,
            chargedAtom: atom,
          ),
        );
        if (fragment != null) {
          final massNumbers = _sameSpelling(
            _write(tokens, forward: true),
            text,
          );
          return Abbreviation._(
            text,
            text,
            fragment,
            charge,
            massNumbersInName: massNumbers,
            massNumbersInReversed: massNumbers,
          );
        }
      }
    }
  }
  return null;
}

String _countText(int count) => count == 1 ? '' : '$count';

typedef _Written = ({String text, List<(int, int)> massNumbers});

/// [tokens] written out: forwards, or each part the other way round with
/// its hydrogens before their atom, as in HOH₂C for CH₂OH; with where its
/// mass numbers stand, as the 13 of 13CH3, which labels draw raised.
_Written _write(List<_Token> tokens, {required bool forward}) {
  final text = StringBuffer();
  final massNumbers = <(int, int)>[];
  void write(List<_Token> tokens) {
    for (final token in forward ? tokens : tokens.reversed) {
      switch (token) {
        case _ElementToken(
          :final element,
          :final hydrogens,
          :final isotope,
          :final hydrogenIsotope,
        ):
          final written = hydrogens == null
              ? ''
              : '${_hydrogenLetter(hydrogenIsotope)}${_countText(hydrogens)}';
          if (!forward) text.write(written);
          if (isotope != null) {
            massNumbers.add((text.length, text.length + '$isotope'.length));
            text.write(isotope);
          }
          text.write(element.symbol);
          if (forward) text.write(written);
        case _HydrogenToken(:final isotope):
          text.write(_hydrogenLetter(isotope));
        case _GroupToken(:final group):
          text.write(forward ? group.name : group.reversed);
        case _BracketToken(:final inner):
          text.write('(');
          write(inner);
          text.write(')');
        case _PlaceholderToken(:final placeholder):
          text.write(placeholder.label);
      }
      // Digits after R¹'s raised 1 would be raised too, as R¹².
      text.write(
        token is _PlaceholderToken &&
                token.placeholder.number != null &&
                token.count > 1
            ? '_${token.count}'
            : _countText(token.count),
      );
    }
  }

  write(tokens);
  return (text: text.toString(), massNumbers: massNumbers);
}

/// Every way [text] between [start] and [end] splits into parts, in the
/// order they bond, so text read backwards comes out reversed. Longer
/// groups come first.
Iterable<List<_Token>> _tokenize(
  String text,
  int start,
  int end,
  _Reading reading,
) sync* {
  if (start == end) {
    yield const [];
    return;
  }
  for (final (token, next) in _tokensAt(text, start, end, reading)) {
    for (final rest in _tokenize(text, next, end, reading)) {
      yield reading == _Reading.forward ? [token, ...rest] : [...rest, token];
    }
  }
}

/// The counts at [at] with where each ends: the digits there, or 1 without
/// any; and where the digits, or the last of them, could be a mass number
/// of the element after them instead, as the 13 of Me13CO2H or the 18 of
/// H218O, the count before those too, 1 without any. None for 0.
Iterable<(int, int)> _counts(String text, int at, int end) sync* {
  var stop = at;
  while (stop < end && _isDigit(text[stop])) {
    stop++;
  }
  if (stop == at) {
    yield (1, at);
    return;
  }
  final count = writtenNumber(text.substring(at, stop));
  if (count != null && count != 0) yield (count, stop);
  for (var split = at; split < stop; split++) {
    if (_symbolsAt(text, split, end).isEmpty) continue;
    final before = split == at ? 1 : writtenNumber(text.substring(at, split));
    if (before != null && before != 0) yield (before, split);
  }
}

bool _isDigit(String char) => '0123456789'.contains(char);

/// The number [digits] write, or null for more digits than a count, a
/// charge, a mass number or a compound's number has, which no int may
/// hold either: such text is read as the text it is.
int? writtenNumber(String digits) =>
    digits.length > 4 ? null : int.tryParse(digits);

/// The most atoms a formula is read as. Text such as C999999 would take
/// minutes to build and is no group anyone draws.
const _mostAtoms = 500;

/// How many atoms [tokens] stand for, at least, hydrogens aside.
int _atomsIn(List<_Token> tokens) {
  var atoms = 0;
  for (final token in tokens) {
    atoms +=
        token.count *
        switch (token) {
          _BracketToken(:final inner) => _atomsIn(inner),
          _GroupToken(:final group) => group.atoms.atoms.length,
          _ => 1,
        };
    if (atoms > _mostAtoms) break;
  }
  return atoms;
}

bool _isLower(String text, int at, int end) =>
    at < end && text[at] != text[at].toUpperCase();

/// An element symbol at [at] and where it ends, two letters first, but not
/// hydrogen, which only comes with its atom; with the mass number before
/// it, as the 13 of 13CH3, or null for the natural isotope mixture.
Iterable<(ChemicalElement, int?, int)> _symbolsAt(
  String text,
  int at,
  int end,
) sync* {
  var symbolAt = at;
  while (symbolAt < end && _isDigit(text[symbolAt])) {
    symbolAt++;
  }
  final isotope = symbolAt == at
      ? null
      : writtenNumber(text.substring(at, symbolAt));
  if (symbolAt != at && isotope == null) return;
  for (final length in const [2, 1]) {
    if (symbolAt + length > end) continue;
    final symbol = text.substring(symbolAt, symbolAt + length);
    if (symbol == 'H') continue;
    if (ChemicalElement.tryParse(symbol) case final element?
        when isotope == null || element.hasPlausibleMassNumber(isotope)) {
      yield (element, isotope, symbolAt + length);
    }
  }
}

/// The hydrogen isotope written as a letter at [at]: null for H, 2 for D
/// and 3 for T, as long as no small letter follows, so Hg, Dy and Ta stay
/// elements; or null when there's none.
({int? isotope})? _hydrogenAt(String text, int at, int end) {
  if (at >= end || _isLower(text, at + 1, end)) return null;
  return switch (text[at]) {
    'H' => (isotope: null),
    'D' => (isotope: 2),
    'T' => (isotope: 3),
    _ => null,
  };
}

Iterable<(_Token, int)> _tokensAt(
  String text,
  int at,
  int end,
  _Reading reading,
) sync* {
  if (text[at] == '(') {
    var depth = 0;
    var close = -1;
    for (var i = at; i < end; i++) {
      if (text[i] == '(') depth++;
      if (text[i] == ')' && --depth == 0) {
        close = i;
        break;
      }
    }
    if (close < 0) return;
    for (final (count, next) in _counts(text, close + 1, end)) {
      for (final inner in _tokenize(text, at + 1, close, reading)) {
        if (inner.isNotEmpty) yield (_BracketToken(inner, count), next);
      }
    }
    return;
  }

  final groups = [
    for (final group in _neutralGroups)
      if (reading == _Reading.forward ? group.name : group.reversed
          case final written
          when text.startsWith(written, at) && at + written.length <= end)
        (group, written.length),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  for (final (group, length) in groups) {
    for (final (count, next) in _counts(text, at + length, end)) {
      yield (_GroupToken(group, count), next);
    }
  }
  yield* _placeholdersAt(text, at, end);

  final hydrogenHere = _hydrogenAt(text, at, end);
  if (reading != _Reading.backwards) {
    if (hydrogenHere != null) {
      for (final (count, next) in _counts(text, at + 1, end)) {
        yield (_HydrogenToken(count, isotope: hydrogenHere.isotope), next);
      }
      return;
    }
    for (final (element, isotope, next) in _symbolsAt(text, at, end)) {
      if (_hydrogenAt(text, next, end) case final hydrogen?) {
        for (final (hydrogens, after) in _counts(text, next + 1, end)) {
          yield (
            _ElementToken(
              element,
              hydrogens,
              1,
              isotope: isotope,
              hydrogenIsotope: hydrogen.isotope,
            ),
            after,
          );
        }
      } else {
        for (final (count, after) in _counts(text, next, end)) {
          yield (_ElementToken(element, null, count, isotope: isotope), after);
        }
      }
    }
    return;
  }

  if (hydrogenHere != null) {
    for (final (hydrogens, symbolAt) in _counts(text, at + 1, end)) {
      // An atom with its hydrogens before it has no count after it, so HO₂C
      // reads as hydrogen, O₂, C.
      for (final (element, isotope, next) in _symbolsAt(text, symbolAt, end)) {
        if (next == end || !_isDigit(text[next])) {
          yield (
            _ElementToken(
              element,
              hydrogens,
              1,
              isotope: isotope,
              hydrogenIsotope: hydrogenHere.isotope,
            ),
            next,
          );
        }
      }
      yield (
        _HydrogenToken(hydrogens, isotope: hydrogenHere.isotope),
        symbolAt,
      );
    }
    return;
  }
  for (final (element, isotope, next) in _symbolsAt(text, at, end)) {
    for (final (count, after) in _counts(text, next, end)) {
      yield (_ElementToken(element, null, count, isotope: isotope), after);
    }
  }
}

final _placeholderAt = RegExp(
  r"R(?:\^(?:(\d+)|\{(\d+)\})|('{1,3}|′|″|‴))?|X|Ar",
);
final _loweredCount = RegExp(r'_(?:(\d+)|\{(\d+)\})');

/// A placeholder at [at] with its count, which follows as in a label: the
/// digits after it, as in NR₂, or lowered with _, as in NR^1_2 for two R¹,
/// since digits right after R¹'s raised 1 are raised too, as in R¹².
Iterable<(_Token, int)> _placeholdersAt(String text, int at, int end) sync* {
  final match = _placeholderAt.matchAsPrefix(text, at);
  if (match == null || match.end > end) return;
  final placeholder = findPlaceholder(match[0]);
  if (placeholder == null) return;
  if (_loweredCount.matchAsPrefix(text, match.end) case final lowered?
      when lowered.end <= end) {
    final count = writtenNumber(lowered[1] ?? lowered[2]!) ?? 0;
    if (count > 0) yield (_PlaceholderToken(placeholder, count), lowered.end);
    return;
  }
  if (match[1] != null) {
    yield (_PlaceholderToken(placeholder, 1), match.end);
    return;
  }
  for (final (count, next) in _counts(text, match.end, end)) {
    yield (_PlaceholderToken(placeholder, count), next);
  }
}

/// Builds a formula's atoms as it reads them, failing where an atom would
/// get more bonds than it can form.
final class _Composer {
  _Composer({
    this.whole = false,
    this.carbonyls = true,
    this.hydrogensFromEnd = false,
    this.charge = 0,
    this.chargedAtom = 0,
    this.charges,
  });

  /// The charge typed with the formula, as the − of B(R)₂⁻, which the atom
  /// read as the [chargedAtom]th carries.
  final int charge;
  final int chargedAtom;

  /// Charges on several atoms, each read as the [charges]' key, as the two
  /// oxygens of CO₃²⁻, in place of [charge] on [chargedAtom].
  final Map<int, int>? charges;

  int _typedChargeOf(int atom) =>
      charges?[atom] ?? (atom == chargedAtom ? charge : 0);

  int _chargeOf(int atom) => _typedChargeOf(atom) + (_ions[atom] ?? 0);

  /// The charges of a salt's ions, and the bonds between them, which are
  /// read as bonds to lay the ions out and then left out.
  final _ions = <int, int>{};
  final _ionic = <int>{};

  /// Whether the formula is a molecule of its own, with no bond to the
  /// rest, rather than a group.
  final bool whole;

  /// Whether an O or S without hydrogens takes a double bond as it's read.
  final bool carbonyls;

  /// Whether hydrogens written first go onto the last atoms with room
  /// rather than the first.
  final bool hydrogensFromEnd;

  /// Hydrogens written before any atom, as the H₂ of H₂O₂, which go onto
  /// the atoms left with room once all are read, each with its isotope.
  final _pending = <int?>[];

  /// Groups a molecule of its own starts with beyond the one that leads
  /// it, as the second Et of Et₂O, which go onto the next atom read.
  (_Fragment, int)? _held;

  final _elements = <ChemicalElement>[];
  final _isotopes = <int?>[];
  final _hydrogens = <int>[];

  /// Atoms of known groups, which are complete and take no more bonds.
  final _closed = <int>{};

  /// Atoms that stand for placeholders, which take one bond.
  final _placeholders = <int>{};
  final _bonds = <(int, int)>[];
  final _orders = <int>[];
  final _parents = <int, int>{};
  final _closures = <(int, int)>[];

  _Fragment? compose(List<_Token> tokens) {
    try {
      _read(tokens, null);
      // Placeholders alone, such as R₂ or RR′, are no group.
      if (_elements.length == _placeholders.length || _held != null) {
        return null;
      }
      // The charge sits on an atom of the formula's own, not on a placeholder
      // or inside a known group.
      if (charge != 0 &&
          (chargedAtom >= _elements.length || _closed.contains(chargedAtom))) {
        return null;
      }
      for (final atom in charges?.keys ?? const <int>[]) {
        if (atom >= _elements.length || _closed.contains(atom)) return null;
      }
      if (whole) _placePendingHydrogens();
      _raiseBondOrders();
      _ionize();
    } on _NotAGroup {
      return null;
    }
    int? out;
    final explicit = <int, int>{};
    for (var atom = 0; atom < _elements.length; atom++) {
      if (_closed.contains(atom)) continue;
      if (_isMetal(atom) && _ions.containsKey(atom)) continue;
      final used = _used(atom);
      final maximum = _maximum(atom);
      if (maximum == null || used > maximum) return null;
      final left = _isMetal(atom)
          ? maximum - used
          : implicitHydrogenCount(
              _elements[atom],
              bondOrderSum: used,
              charge: _chargeOf(atom),
            );
      if (left > (whole ? 0 : 1) || (left == 1 && out != null)) return null;
      if (left == 1) out = atom;
      // Ions hang off an end group, as the Na⁺ of CO₂Na, never a link.
      if (out != null && _ionic.isNotEmpty) return null;
      // Written hydrogens the element wouldn't get by itself stay fixed.
      final attached = used - _hydrogens[atom] + left;
      final implied = implicitHydrogenCount(
        _elements[atom],
        bondOrderSum: attached,
        charge: _chargeOf(atom),
      );
      if (implied != _hydrogens[atom]) explicit[atom] = _hydrogens[atom];
    }
    final molecule = Molecule(
      atoms: {
        for (final (id, element) in _elements.indexed)
          id:
              _groupAtomWithIon(id) ??
              Atom(
                element,
                isotope: _isotopes[id],
                explicitHydrogens: explicit[id],
                charge: _chargeOf(id),
              ),
      },
      bonds: {
        for (final (id, (a, b)) in _bonds.indexed)
          if (!_ionic.contains(id))
            id: Bond(a, b, order: BondOrder.values[_orders[id] - 1]),
      },
    );
    if (_ionic.isEmpty) {
      return _Fragment(molecule, _parents, _closures, out: out, whole: whole);
    }
    final bonded = Molecule(
      atoms: molecule.atoms,
      bonds: {
        for (final (id, (a, b)) in _bonds.indexed)
          id: Bond(a, b, order: BondOrder.values[_orders[id] - 1]),
      },
    );
    return _Fragment.laidOut(
      molecule,
      _parents,
      _closures,
      _ionsApart(_layOut(bonded, _parents, _closures, out)),
      out: out,
      whole: whole,
    );
  }

  /// [layout] with each ion half a bond length further from the one it was
  /// bonded to, so their labels and charges keep clear of each other.
  Map<int, Point2> _ionsApart(Map<int, Point2> layout) {
    final positions = {...layout};
    bool below(int atom, int top) {
      for (int? at = atom; at != null; at = _parents[at]) {
        if (at == top) return true;
      }
      return false;
    }

    for (final id in _ionic) {
      final (a, b) = _bonds[id];
      final (parent, child) = _parents[b] == a ? (a, b) : (b, a);
      final from = layout[parent]!;
      final to = layout[child]!;
      final dx = (to.x - from.x) / 2;
      final dy = (to.y - from.y) / 2;
      for (final atom in positions.keys.toList()) {
        if (!below(atom, child)) continue;
        final at = positions[atom]!;
        positions[atom] = Point2(at.x + dx, at.y + dy);
      }
    }
    return positions;
  }

  /// Turns a molecule of its own into ions where a metal isn't bonded to
  /// carbon, or always for the metals of [_saltMetals], as PubChem and
  /// RDKit write salts: NaCl as [Na+].[Cl-], NaOMe as [Na+].[O-]C, MgBr₂
  /// as [Mg+2].[Br-].[Br-] and NaH as [Na+].[H-]. A group holds them too,
  /// as CO₂Na is C(=O)[O-].[Na+], unless it's bonded through the metal;
  /// a placeholder that would take a charge is refused.
  void _ionize() {
    for (var atom = 0; atom < _elements.length; atom++) {
      if (!_isMetal(atom)) continue;
      List<(int, int)> neighbours() => [
        for (final (i, (a, b)) in _bonds.indexed)
          if (a == atom || b == atom) (i, a == atom ? b : a),
      ];
      final organic =
          (atom == 0 && !whole) ||
          neighbours().any((n) => _elements[n.$2] == _carbon);
      if (organic && !_saltMetals.contains(_elements[atom].symbol)) continue;
      if ((!whole && atom == 0) ||
          neighbours().any((n) => _placeholders.contains(n.$2))) {
        throw const _NotAGroup();
      }
      for (var k = 0; k < _hydrogens[atom]; k++) {
        final hydride = _elements.length;
        _elements.add(_hydrogen);
        _isotopes.add(null);
        _hydrogens.add(0);
        _bonds.add((atom, hydride));
        _orders.add(1);
        _parents[hydride] = atom;
      }
      _hydrogens[atom] = 0;
      for (final (bond, other) in neighbours()) {
        _ionic.add(bond);
        _ions[atom] = (_ions[atom] ?? 0) + 1;
        _ions[other] = (_ions[other] ?? 0) - 1;
      }
    }
  }

  /// The atoms of known groups as the table has them, with their charges.
  final _groupAtoms = <int, Atom>{};

  /// A known group's atom as the table has it, with an ion's charge, as
  /// the O of OMe in NaOMe, or one typed on the atom that leads a molecule
  /// of its own, as the O of OAc⁻ in NH₄OAc.
  Atom? _groupAtomWithIon(int id) {
    final atom = _groupAtoms[id];
    final added = (_ions[id] ?? 0) +
        (_closed.contains(id) ? 0 : _typedChargeOf(id));
    if (atom == null || added == 0) return atom;
    return Atom(
      atom.element,
      isotope: atom.isotope,
      charge: atom.charge + added,
      explicitHydrogens: atom.explicitHydrogens,
      alias: atom.alias,
    );
  }

  void _placePendingHydrogens() {
    final atoms = _elements.length;
    for (var i = 0; i < atoms && _pending.isNotEmpty; i++) {
      final atom = hydrogensFromEnd ? atoms - 1 - i : i;
      final taken = math.min(_open(atom), _pending.length);
      for (final isotope in _pending.sublist(0, taken)) {
        _addHydrogen(atom, isotope);
      }
      _pending.removeRange(0, taken);
    }
    if (_pending.isNotEmpty) throw const _NotAGroup();
  }

  /// Adds a hydrogen to [atom]: one it implies, or, as deuterium or
  /// tritium, an atom of its own bonded to it, since implied hydrogens have
  /// no isotope.
  void _addHydrogen(int atom, int? isotope) {
    if (_placeholders.contains(atom)) throw const _NotAGroup();
    if (isotope == null) {
      _hydrogens[atom]++;
      if (_room(atom) < 0) throw const _NotAGroup();
    } else {
      _addAtom(_hydrogen, 0, atom, isotope: isotope);
    }
  }

  int _used(int atom) {
    var used = _hydrogens[atom] + (atom == 0 && !whole ? 1 : 0);
    for (final (i, (a, b)) in _bonds.indexed) {
      if ((a == atom || b == atom) && !_ionic.contains(i)) used += _orders[i];
    }
    return used;
  }

  bool _isMetal(int atom) =>
      _typedChargeOf(atom) == 0 &&
      _formulaMetalBonds.containsKey(_elements[atom].symbol);

  int? _maximum(int atom) => _isMetal(atom)
      ? _formulaMetalBonds[_elements[atom].symbol]
      : _typedChargeOf(atom) == -1 &&
            _formulaMetalAnionBonds.containsKey(_elements[atom].symbol)
      ? _formulaMetalAnionBonds[_elements[atom].symbol]
      : maximumValence(_elements[atom], _chargeOf(atom));

  int _room(int atom) {
    final maximum = _maximum(atom);
    if (maximum == null) throw const _NotAGroup();
    return maximum - _used(atom);
  }

  /// Room left at the usual valence, as hydrogens would fill it, or a
  /// metal's bonds still to come.
  int _open(int atom) => _closed.contains(atom)
      ? 0
      : _isMetal(atom)
      ? _room(atom)
      : implicitHydrogenCount(
          _elements[atom],
          bondOrderSum: _used(atom),
          charge: _chargeOf(atom),
        );

  int _addAtom(
    ChemicalElement element,
    int hydrogens,
    int? to, {
    int? isotope,
  }) {
    final id = _elements.length;
    _elements.add(element);
    _isotopes.add(isotope);
    _hydrogens.add(hydrogens);
    if (to != null) _bond(to, id);
    if (_room(id) < 0) throw const _NotAGroup();
    return id;
  }

  void _bond(int from, int to) {
    if (_room(from) < 1) throw const _NotAGroup();
    if (_placeholders.contains(from) &&
        _bonds.any((bond) => bond.$1 == from || bond.$2 == from)) {
      throw const _NotAGroup();
    }
    _bonds.add((from, to));
    _orders.add(1);
    _parents[to] = from;
  }

  /// Reads [tokens] on from [current], the atom that takes the next bond,
  /// and returns the atom that takes the one after them.
  int? _read(List<_Token> tokens, int? current) {
    for (final token in tokens) {
      switch (token) {
        case _ElementToken(
          :final element,
          :final hydrogens,
          :final count,
          :final isotope,
          :final hydrogenIsotope,
        ):
          if (current == null &&
              (_elements.isNotEmpty || count > 1 && !whole)) {
            throw const _NotAGroup();
          }
          int? last;
          var tookHeld = false;
          for (var k = 0; k < count; k++) {
            // A molecule starting with a count, such as O₂, is a chain.
            final to = current ?? last;
            last = _addAtom(
              element,
              hydrogenIsotope == null ? hydrogens ?? 0 : 0,
              to,
              isotope: isotope,
            );
            if (hydrogenIsotope != null) {
              for (var j = 0; j < hydrogens!; j++) {
                _addHydrogen(last, hydrogenIsotope);
              }
            }
            if (k == 0) {
              if (_held case (final fragment, final held)?) {
                for (var j = 0; j < held; j++) {
                  _addGroup(fragment, last);
                }
                _held = null;
                tookHeld = true;
              }
            }
            // A carbonyl or sulfonyl oxygen, as in CHO, CO₂Me or SO₂Ph.
            // Not along a chain from a count, or S₈ would be hypervalent.
            if (carbonyls &&
                current != null &&
                hydrogens == null &&
                (element.symbol == 'O' || element.symbol == 'S') &&
                !_isMetal(current) &&
                _room(current) >= 1 &&
                _room(last) >= 1) {
              _orders[_orders.length - 1] = 2;
            }
          }
          // An atom that took the groups held for it, as the S of Me₂SO,
          // carries on whatever its usual valence, as they're its own.
          if (current == null || tookHeld || _open(last!) >= 1) {
            current = last;
          }
        case _HydrogenToken(:final count, :final isotope):
          if (current == null) {
            if (!whole || _elements.isNotEmpty) throw const _NotAGroup();
            _pending.addAll(List.filled(count, isotope));
          } else {
            for (var k = 0; k < count; k++) {
              _addHydrogen(current, isotope);
            }
          }
        case _GroupToken(:final group, :final count):
          if (group.bonds != 1) throw const _NotAGroup();
          current = _readGroup(group._fragment, count, current);
        case _PlaceholderToken(:final fragment, :final count):
          current = _readGroup(fragment, count, current);
        case _BracketToken(:final inner, :final count):
          // A link such as CH₂ repeats along the chain; an end group such
          // as CH₃ or OH repeats as branches on the atom before it.
          var base = current;
          for (var k = 0; k < count; k++) {
            final out = _read(inner, base);
            if (base == null || (out != base && _open(out!) >= 1)) base = out;
          }
          current = base;
      }
    }
    return current;
  }

  /// Adds [count] of an end group on [current], or, for none, leads a
  /// molecule of its own with it, and returns the atom that takes the next
  /// bond.
  int _readGroup(_Fragment fragment, int count, int? current) {
    if (current != null) {
      for (var k = 0; k < count; k++) {
        _addGroup(fragment, current);
      }
      return current;
    }
    if (!whole || _elements.isNotEmpty) throw const _NotAGroup();
    if (count > 1) _held = (fragment, count - 1);
    return _addGroup(fragment, null);
  }

  /// Adds the group's atoms bonded to [to] and returns its first atom. With
  /// null, the group leads a molecule of its own, as the Me of MeOH, and
  /// its first atom bonds on, with the hydrogens it has as an end group,
  /// or, for a placeholder, as the R of ROH, with its one bond.
  int _addGroup(_Fragment fragment, int? to) {
    final offset = _elements.length;
    for (final MapEntry(key: id, value: atom)
        in fragment.molecule.atoms.entries) {
      _elements.add(atom.element);
      _isotopes.add(atom.isotope);
      _hydrogens.add(0);
      _closed.add(offset + id);
      _groupAtoms[offset + id] = atom;
      if (atom.alias != null) _placeholders.add(offset + id);
    }
    if (to != null) {
      _bond(to, offset);
    } else if (!_placeholders.contains(offset)) {
      final first = fragment.molecule.atoms[0]!;
      _closed.remove(offset);
      _hydrogens[offset] = implicitHydrogenCount(
        first.element,
        bondOrderSum: fragment.molecule.bondOrderSum(0) + 1,
        charge: first.charge + _typedChargeOf(offset),
      );
    }
    for (final bond in fragment.molecule.bonds.values) {
      _bonds.add((offset + bond.begin, offset + bond.end));
      _orders.add(bond.order.value);
    }
    for (final MapEntry(key: child, value: parent)
        in fragment.parents.entries) {
      _parents[offset + child] = offset + parent;
    }
    for (final (a, b) in fragment.closures) {
      _closures.add((offset + a, offset + b));
    }
    return offset;
  }

  /// Neighbours that both have room share it as a double or triple bond,
  /// as in CN, CCH or CHCH₂.
  void _raiseBondOrders() {
    for (final (i, (a, b)) in _bonds.indexed) {
      final shared = math.min(_shared(a, b), 3 - _orders[i]);
      if (shared > 0) _orders[i] += shared;
    }
  }

  int _shared(int a, int b) {
    if (_isMetal(a) || _isMetal(b)) return 0;
    final openA = _open(a);
    final openB = _open(b);
    if (openA > 0 && openB > 0) return math.min(openA, openB);
    if (!whole) return 0;
    // In a molecule of its own, sulfur, phosphorus or chlorine expands its
    // octet for an oxygen still left with room, as in H₂SO₄ or HClO₄,
    // which the hydrogens' oxygens keep from double bonds as they're read.
    // Only for oxygen, or S₈ would read as a chain of hypervalent sulfurs.
    if (openA > 0 && _elements[a].symbol == 'O' && !_closed.contains(b)) {
      return math.min(openA, _room(b));
    }
    if (openB > 0 && _elements[b].symbol == 'O' && !_closed.contains(a)) {
      return math.min(openB, _room(a));
    }
    return 0;
  }
}

/// Bonds that formulas give metals, which have no valence model, so a drawn
/// Mg never gains hydrogens. Li, Mg and Zn keep them where they're bonded
/// to carbon, as in RMgX, MeMgBr, MeLi or Et₂Zn, as PubChem and RDKit write
/// organometallic reagents; otherwise, and always for the metals of
/// [_saltMetals], a molecule of its own is read as ions, as NaCl is
/// [Na+].[Cl-] (see [_Composer._ionize]). Metals never share their bonds
/// as double bonds.
const _formulaMetalBonds = {
  'Li': 1, 'Na': 1, 'K': 1, 'Cs': 1, //
  'Mg': 2, 'Ca': 2, 'Zn': 2,
};
const _saltMetals = {'Na', 'K', 'Cs', 'Ca'};

/// Bonds of metals that formulas read only in anions with one charge, as
/// the Al of AlH₄⁻ in LiAlH₄.
const _formulaMetalAnionBonds = {'Al': 4};

final class _NotAGroup implements Exception {
  const _NotAGroup();
}

const _bondLength = 1.5;

/// Chains zigzag at 120°, branches spread out, and rings are regular
/// polygons, each entered at one of its corners. Rings mustn't be fused.
Map<int, Point2> _layOut(
  Molecule molecule,
  Map<int, int> parents,
  List<(int, int)> closures,
  int? out,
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
        // Two on one corner, as in pinacol's methyls, spread 60° apart.
        final next = _unplaced(molecule, member, positions);
        for (final (j, child) in next.indexed) {
          final turn = outward + (j - (next.length - 1) / 2) * math.pi / 3;
          positions[child] = _step(at, turn);
          place(child, turn, 1);
        }
      }
      return;
    }
    // Branches that go on come first, so with three of them the chain goes
    // straight on and the ends stick out to the sides, as in a tosyl group,
    // and with two, the first zigzags on. A link's last atom goes on to the
    // rest of the chain, so it counts that bond too. Among ends, a carbon
    // by a single bond carries the chain on and a double-bonded end such as
    // =O branches off, as in AcO, whose methyl zigzags on from the ester.
    int onward(int id) => molecule.bondIdsOf(id).length + (id == out ? 1 : 0);
    final orders = {
      for (final bondId in molecule.bondIdsOf(atom))
        molecule.bonds[bondId]!.otherAtom(atom):
            molecule.bonds[bondId]!.order.value,
    };
    int notCarbon(int id) => molecule.atoms[id]!.element == _carbon ? 0 : 1;
    final next = _unplaced(molecule, atom, positions);
    final written = {for (final (i, id) in next.indexed) id: i};
    next.sort(
      (a, b) => switch (onward(b).compareTo(onward(a))) {
        0 => switch (orders[a]!.compareTo(orders[b]!)) {
          0 => switch (notCarbon(a).compareTo(notCarbon(b))) {
            0 => written[a]!.compareTo(written[b]!),
            final byElement => byElement,
          },
          final byOrder => byOrder,
        },
        final byBonds => byBonds,
      },
    );
    final turns = switch (next.length) {
      0 => const <double>[],
      1 => [side * math.pi / 3],
      2 => [side * math.pi / 3, -side * math.pi / 3],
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

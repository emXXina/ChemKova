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
    String reversed,
    this._fragment,
    this.charge, {
    this.reversedLead,
    this.drawing,
    List<(int, int)> massNumbersInName = const [],
    List<(int, int)> massNumbersInReversed = const [],
    _Written? Function()? turned,
  }) : _reversed = reversed,
       _turned = turned,
       _massNumbersInName = massNumbersInName,
       _massNumbersInReversed = massNumbersInReversed;

  /// As written when its bond comes from the left, such as "CO2Me".
  final String name;

  /// As written when its bond comes from the right, such as "MeO2C", so the
  /// atom it's bonded through still faces the bond. A molecule of its own
  /// has no such atom: it's the molecule written from its other end, as
  /// "Ph3P" for "PPh3", where that reads as the same molecule, and
  /// otherwise [name].
  String get reversed => _turnedSpelling?.text ?? _reversed;

  final String _reversed;

  /// Worked out only when asked for, as few molecules are ever turned.
  final _Written? Function()? _turned;
  late final _Written? _turnedSpelling = _turned?.call();

  final List<(int, int)> _massNumbersInName;
  final List<(int, int)> _massNumbersInReversed;

  /// Where mass numbers stand in [written], which is [name] or [reversed],
  /// as the start and end of the 13 of 13CH3, which labels draw raised
  /// before the symbol, as ¹³CH₃. Deuterium and tritium are written D and
  /// T, so they have none.
  List<(int, int)> massNumbersIn(String written) => written == name
      ? _massNumbersInName
      : written == reversed
      ? _turnedSpelling?.massNumbers ?? _massNumbersInReversed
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
  final wholeFirst = bonds == 0;
  // Without bonds, NO₂ is nitrogen dioxide rather than the nitro group.
  final molecule = wholeFirst && charge == 0 && _molecules.containsKey(text);
  if (!molecule) {
    if (_byText[(text, charge)] case final known?) return known;
  }
  // Room for the spellings of a label typed in lower case, 1024 with each
  // key, so the keys before aren't read again.
  if (_composed.length > _mostComposed) _composed.clear();
  return _composed.putIfAbsent((
    text,
    wholeFirst,
    charge,
  ), () => _compose(text, wholeFirst: wholeFirst, charge: charge));
}

const _mostComposed = 20000;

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
    builtInSpellingIgnoringCase(text, charge: charge) ??
    (charge == 0 ? _drawnByLowerCase[text.toLowerCase()] : null);

/// [tableSpellingIgnoringCase] for ChemKova's own table only, with the
/// reagents written by name, as LDA.
String? builtInSpellingIgnoringCase(String text, {int charge = 0}) =>
    _byLowerCase[(text.toLowerCase(), charge)] ??
    (charge == 0 ? _reagentsByLowerCase[text.toLowerCase()] : null);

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
  // Longer straight chains written with their atoms counted, as the
  // C17H35 of C17H35COOH.
  for (var carbons = 7; carbons <= 20; carbons++)
    Abbreviation._(
      'C${carbons}H${2 * carbons + 1}',
      'H${2 * carbons + 1}C$carbons',
      _Fragment.parse('C' * carbons),
      0,
    ),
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
  // Groups written with their atoms counted, as in C2H5OH or C6H5CH3,
  // which name one group each, as chemists use them.
  ('C2H5', 'H5C2', 'CC', 0),
  ('C3H7', 'H7C3', 'CCC', 0),
  ('C4H9', 'H9C4', 'CCCC', 0),
  ('C5H11', 'H11C5', 'CCCCC', 0),
  ('C6H13', 'H13C6', 'CCCCCC', 0),
  ('C2H3', 'H3C2', 'C=C', 0),
  ('C6H11', 'H11C6', 'C1CCCCC1', 0),
  ('C6H5', 'H5C6', _phenyl, 0),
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
/// such as SMILES, and several of a placeholder on one bond, as R_2, with
/// an atom for each ([drawOutSeveral]). Other labels stay as they are.
/// [onwardOffset] is passed on to [expandAbbreviation] for each atom.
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
  // Several of a placeholder are drawn out first, so the group beside
  // them is read with all its bonds.
  molecule = drawOutSeveral(molecule);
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
/// more, and for a link bonded onward through its first atom, as NMe or
/// CH(CO₂Na), whose bonds all go to the atom it's drawn on.
int? onwardBond(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final alias = atom.alias;
  if (alias == null) return null;
  // Read with its bonds, as the label is drawn and expanded.
  final link = findAbbreviation(
    alias,
    charge: atom.charge,
    bonds: molecule.bondIdsOf(atomId).length,
  );
  return link == null ? null : _onwardBondAs(molecule, atomId, link);
}

/// [onwardBond] with [atomId]'s label read as [link].
int? _onwardBondAs(Molecule molecule, int atomId, Abbreviation link) {
  final out = link._fragment.out;
  if (link.bonds != 2 || out == null || out == 0) return null;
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
  final outBond = _onwardBondAs(molecule, atomId, abbreviation);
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
      radical: first.radical == Radical.none ? atom.radical : first.radical,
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
  }) : layout = _layOut(molecule, parents, closures, out, whole: whole),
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
  factory _Fragment.parse(
    String smiles, {
    bool whole = false,
    List<(double, double)>? layout,
  }) {
    final atoms = <int, Atom>{};
    final bonds = <(int, int, BondOrder)>[];
    final parents = <int, int>{};
    final rings = <(int, int)>[];
    final openRings = <String, (int, BondOrder)>{};
    final branches = <int>[];
    int? previous;
    var order = BondOrder.single;
    var i = 0;
    void addAtom(String symbol, int charge, {bool radical = false}) {
      final id = atoms.length;
      atoms[id] = Atom(
        ChemicalElement.parse(symbol),
        charge: charge,
        radical: radical ? Radical.doublet : Radical.none,
      );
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
        final match = _bracketAtom.firstMatch(inside)!;
        addAtom(match[1]!, switch (match[3]) {
          '+' => 1,
          '-' => -1,
          _ => 0,
        }, radical: match[2] == '.');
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
    if (layout == null) {
      return _Fragment(molecule, parents, rings, whole: whole);
    }
    return _Fragment.laidOut(molecule, parents, rings, {
      for (final (id, (x, y)) in layout.indexed) id: Point2(x, y),
    }, whole: whole);
  }

  static final _bracketAtom = RegExp(r'^([A-Z][a-z]?)(\.?)([+-]?)$');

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
  if (charge == 0 && _namedMolecules.containsKey(text)) {
    return _composeWhole(text, 0);
  }
  final formula = charge == 0 ? _reagentFormulas[text] : null;
  if (formula != null) {
    final reagent = _compose(formula, wholeFirst: wholeFirst);
    return reagent == null
        ? null
        : Abbreviation._(text, text, reagent._fragment, 0);
  }
  if (!_splitsSomeWay(text)) return null;
  Abbreviation? salt() => charge == 0 ? _composeSalt(text) : null;
  // An onium salt rather than a P, S or I with a bond more, as Ph₄PBr,
  // Me₃SI or Ph₂IOTf, or a diazo compound's N on a halogen, as ArN₂Cl.
  Abbreviation? whole() {
    final found = _composeWhole(text, charge);
    if (found == null ||
        charge != 0 ||
        !(text.contains(_expanding) || text.contains('N2'))) {
      return found;
    }
    return _composeOniumSalt(text, _composeAnion) ?? found;
  }

  return wholeFirst
      ? whole() ?? salt() ?? _composeGroup(text, charge)
      : _composeGroup(text, charge) ?? whole() ?? salt();
}

/// Whether [text] splits into parts some way: every reading takes it apart
/// with [_tokenize], so text that doesn't has none. Most spellings of a
/// label typed in lower case don't, and this tells in one pass along the
/// text, where the readings would each try every split.
bool _splitsSomeWay(String text) => _Reading.values.any(
  (reading) => _splits(text, 0, text.length, reading),
);

/// Whether [_tokenize] has anything to give for [text] between [start] and
/// [end]: whether parts lead from the start to the end, looking at each
/// place a part ends once, and no further once none does.
bool _splits(String text, int start, int end, _Reading reading) {
  final reached = List.filled(end - start + 1, false)..first = true;
  var open = 1;
  for (var at = start; at < end && open > 0; at++) {
    if (!reached[at - start]) continue;
    open--;
    for (final (_, next) in _tokensAt(text, at, end, reading, whole: false)) {
      if (next == end) return true;
      if (!reached[next - start]) {
        reached[next - start] = true;
        open++;
      }
    }
  }
  return false;
}

final _saltCation = RegExp(
  '\\(NH4\\)(\\d+)|NH4|(${_cationSymbols.join('|')}|H(?![a-z]))(\\d*)',
);
final _cationSymbols = _metalStates.keys.toList()
  ..sort((a, b) => b.length - a.length);
final _saltAnion = RegExp(r'^(?:\((.+)\)(\d+)|(.+))$');

/// The highest charge an anion is read with, as the 5 of P₃O₁₀⁵⁻.
const _highestAnionCharge = 6;

/// An anion of one element with its count, as the O3 of Fe₂O₃.
final _countedAnion = RegExp(r'^([A-Z][a-z]?)(\d*)$');

/// The charge of an element's anion of one atom, as O²⁻, N³⁻ or Cl⁻.
const _anionCharges = {
  'O': 2, 'S': 2, 'Se': 2, 'Te': 2, 'N': 3, 'P': 3, //
  'F': 1, 'Cl': 1, 'Br': 1, 'I': 1, 'H': 1,
};

/// The cation a salt may end with, as the Li of Me₂CuLi or the NH₄ of
/// HCO₂NH₄.
final _lastCation = RegExp(r'^(.+)(Li|Na|K|NH4)$');

/// Anions that follow an onium ion, as the F of Bu₄NF.
final _oniumAnion = RegExp(
  r'(F|Cl|Br|I|OH|OAc|OTf|OTs|OMs|BF4|PF6|SbF6|HSO4|ClO4|NO3|N3|CN|BPh4'
  r'|RuO4|IO4)$',
);

/// Atoms that take a bond more instead of a charge: P, S and I, not Si.
final _expanding = RegExp('[PS](?!i)|I(?![a-z])');

/// Atoms that carry an onium ion's charge.
const _oniumAtoms = {'N', 'P', 'S', 'O', 'I', 'As'};

/// A salt written as its cations and then its anion, as Na₂CO₃, K₃PO₄,
/// NaHCO₃, NaBH₄, LiAlH₄, (NH₄)₂SO₄, Ca₃(PO₄)₂ or KAl(SO₄)₂: metals, or
/// NH₄, with their counts, and the rest read as an anion whose charge
/// balances theirs, tried from the most cations written to the fewest,
/// as SMILES and PubChem write salts. Salts the formula reader reads as
/// they're written, as NaCl or NaOMe (see [_Composer._ionize]), never get
/// here. Each cation is laid out beside one of the anion's charged atoms,
/// half a bond length further than a bond.
///
/// An acid's hydrogens count as cations where the anion's charge is on its
/// central atom, as in HAuCl₄ or H₂PtCl₆. A salt may also end with its
/// cation where the anion's charge is on a metal, as the cuprate Me₂CuLi,
/// or start with an onium ion, as Bu₄NF, Et₃NHCl or Me₃SI.
Abbreviation? _composeSalt(String text) {
  // Each anion once, however many oxidation states are tried with it, and
  // text no formula can be read from, as most spellings of a label typed
  // in lower case, not at all.
  final anions = <(String, int), _Fragment?>{};
  final readable = <String, bool>{};
  _Fragment? anion(String text, int charge) {
    if (charge > _highestAnionCharge) return null;
    if (text.length > _longestAnion) return null;
    if (!readable.putIfAbsent(
      text,
      () =>
          _bridgedAnions.keys.any((key) => key.$1 == text) ||
          _tokenize(text, 0, text.length, _Reading.forward).isNotEmpty,
    )) {
      return null;
    }
    return anions.putIfAbsent(
      (text, charge),
      () => _composeAnion(text, charge),
    );
  }

  final kinds = <(ChemicalElement, List<int>, int, int)>[];
  var cations = 0;
  for (var at = 0; kinds.length < 3;) {
    final match = _saltCation.matchAsPrefix(text, at);
    if (match == null || match.end == text.length) break;
    final count = writtenNumber(match[1] ?? match[3] ?? '') ?? 1;
    cations += count;
    if (count < 1 || cations > 6) return null;
    final (element, states) = switch (match[2]) {
      null => (_nitrogen, const [1]),
      'H' => (_hydrogen, const [1]),
      final symbol => (ChemicalElement.parse(symbol), _metalStates[symbol]!),
    };
    // Hydrogens only lead, and alone.
    if (element == _hydrogen && at > 0) break;
    at = match.end;
    kinds.add((element, states, count, at));
    if (element == _hydrogen) break;
  }
  final acid = kinds.isNotEmpty && kinds.first.$1 == _hydrogen;
  // Oxides and their like first, as the Pb⁴⁺ and two O²⁻ of PbO₂, which
  // is no peroxide; then the most cations, each kind of metal in its
  // lowest oxidation state that balances the anion, as Cu⁺ in Cu₂O but
  // Cu²⁺ in CuSO₄, or in two states, as the Fe²⁺ and two Fe³⁺ of Fe₃O₄.
  // First of all an anion around the last metal, as the PtCl₄²⁻ of K₂PtCl₄,
  // the Fe(CN)₆³⁻ of K₃Fe(CN)₆ or the WO₄²⁻ of Na₂WO₄, rather than that
  // metal as one more cation.
  for (final pass in _SaltPass.values) {
    if (pass == _SaltPass.counted && acid) continue;
    final around = pass == _SaltPass.around;
    final counted = pass == _SaltPass.counted;
    for (var used = kinds.length - (around ? 1 : 0); used > 0; used--) {
      final rest = text.substring(kinds[used - 1].$4);
      if (counted && !_countedAnion.hasMatch(rest)) continue;
      Iterable<List<int>> charges(int kind) sync* {
        if (kind == used) {
          yield const [];
          return;
        }
        for (final mix in _stateMixes(kinds[kind].$2, kinds[kind].$3)) {
          for (final others in charges(kind + 1)) {
            yield [...mix, ...others];
          }
        }
      }

      final elements = [
        for (final (element, _, count, _) in kinds.take(used))
          for (var k = 0; k < count; k++) element,
      ];
      for (final picked in charges(0)) {
        final salt = _composeSaltOf(
          text,
          [
            for (final (i, element) in elements.indexed)
              Atom(element, charge: picked[i]),
          ],
          rest,
          anion,
          counted: counted,
          central: acid,
          around: around,
        );
        if (salt != null) return salt;
      }
    }
  }
  if (kinds.isEmpty || acid) {
    if (_lastCation.firstMatch(text) case final match?) {
      final ammonium = match[2] == 'NH4';
      final salt = _composeSaltOf(
        text,
        [
          Atom(
            ammonium ? _nitrogen : ChemicalElement.parse(match[2]!),
            charge: 1,
          ),
        ],
        match[1]!,
        anion,
        central: !ammonium,
      );
      if (salt != null) return salt;
    }
  }
  return _composeOniumSalt(text, anion);
}

/// The order a salt's readings are tried in: an anion around its last
/// metal, an anion of single atoms, as oxides, and then any anion.
enum _SaltPass { around, counted, any }

/// The charges of [count] atoms of a metal with these oxidation [states]:
/// all in one state, the lowest first, then in two neighbouring ones.
Iterable<List<int>> _stateMixes(List<int> states, int count) sync* {
  for (final state in states) {
    yield List.filled(count, state);
  }
  for (var i = 0; i + 1 < states.length; i++) {
    for (var higher = 1; higher < count; higher++) {
      yield [
        ...List.filled(higher, states[i + 1]),
        ...List.filled(count - higher, states[i]),
      ];
    }
  }
}

/// An onium ion followed by its anion, as Bu₄NF, Et₃NHCl, Ph₃PMeBr or
/// Me₃OBF₄: the charge on an N, P, S, O or I with one bond more than usual.
Abbreviation? _composeOniumSalt(
  String text,
  _Fragment? Function(String, int) anionOf,
) {
  final match = _oniumAnion.firstMatch(text);
  if (match == null || match.start == 0) return null;
  final start = text.substring(0, match.start);
  if (!start.contains(RegExp('[NPSOI]'))) return null;
  final cation = _composeWhole(start, 1, charged: _oniumAtoms)?._fragment;
  if (cation == null) return null;
  final charged = [
    for (final MapEntry(key: id, value: atom) in cation.molecule.atoms.entries)
      if (atom.charge != 0) (id, atom),
  ];
  if (charged.length != 1 ||
      charged.single.$2.charge != 1 ||
      !_oniumAtoms.contains(charged.single.$2.element.symbol)) {
    return null;
  }
  // Only carbons around it, so PCl₅ stays a molecule rather than PCl₄⁺
  // with a chloride, and the one oxygen of a sulfoxonium with its three
  // carbons, as in Me₃SOI, so MeSO₂Cl stays a sulfonyl chloride.
  final sulfur = charged.single.$2.element.symbol == 'S';
  var carbons = 0;
  var oxygens = 0;
  for (final bondId in cation.molecule.bondIdsOf(charged.single.$1)) {
    final other = cation.molecule.bonds[bondId]!.otherAtom(charged.single.$1);
    final symbol = cation.molecule.atoms[other]!.element.symbol;
    if (symbol == 'C') {
      carbons++;
    } else if (sulfur && symbol == 'O') {
      oxygens++;
    } else if (symbol != 'N' || charged.single.$2.element.symbol != 'N') {
      // A diazonium's second nitrogen, as in PhN₂Cl.
      return null;
    }
  }
  if (oxygens > 1 || oxygens == 1 && carbons != 3) return null;
  final anion = anionOf(match[1]!, 1);
  if (anion == null) return null;
  final target = anion.molecule.atoms.entries
      .where((entry) => entry.value.charge < 0)
      .firstOrNull
      ?.key;
  if (target == null) return null;
  final offset = cation.molecule.atoms.length;
  final atoms = {
    ...cation.molecule.atoms,
    for (final MapEntry(key: id, value: atom) in anion.molecule.atoms.entries)
      offset + id: atom,
  };
  final bonds = [
    ...cation.molecule.bonds.values,
    for (final bond in anion.molecule.bonds.values)
      Bond(offset + bond.begin, offset + bond.end, order: bond.order),
  ];
  final parents = {
    ...cation.parents,
    for (final MapEntry(key: child, value: parent) in anion.parents.entries)
      offset + child: offset + parent,
  };
  final closures = [
    ...cation.closures,
    for (final (a, b) in anion.closures) (offset + a, offset + b),
  ];
  return _ionsLaidOut(text, atoms, bonds, parents, closures, {
    (charged.single.$1, offset + target),
  });
}

/// Whether [anion] has a metal with no charge of a cation, bonded only to
/// carbons, hydrogens and halogens, as the Pt of PtCl₄²⁻, or to oxygens,
/// as the Mn of MnO₄⁻ or the Cr of Cr₂O₇²⁻.
bool _isAroundMetal(Molecule anion) {
  for (final MapEntry(key: id, value: atom) in anion.atoms.entries) {
    final symbol = atom.element.symbol;
    if (!_metalStates.containsKey(symbol) || atom.charge > 0) continue;
    final bonded = [
      for (final bondId in anion.bondIdsOf(id))
        anion.atoms[anion.bonds[bondId]!.otherAtom(id)]!.element.symbol,
    ];
    if (bonded.isEmpty) continue;
    if (bonded.every(_metalPartners.contains) ||
        _oxoStates.containsKey(symbol) &&
            bonded.every(
              (other) => other == 'O' || _metalPartners.contains(other),
            )) {
      return true;
    }
  }
  return false;
}

/// The ions as a molecule of its own, laid out with a bond for each
/// [ionic] pair, which is then left out and its ions moved apart.
Abbreviation? _ionsLaidOut(
  String text,
  Map<int, Atom> atoms,
  List<Bond> bonds,
  Map<int, int> parents,
  List<(int, int)> closures,
  Set<(int, int)> ionic,
) {
  // Ions that no pair joins to the first, as the second Na⁺ and NO₃⁻ of
  // Na₂(NO₃)₂, follow the ions before them.
  final pairs = {...ionic};
  final reached = <int>{};
  void reach(int from) {
    final queue = [from];
    reached.add(from);
    for (var i = 0; i < queue.length; i++) {
      for (final other in [
        for (final bond in bonds)
          if (bond.begin == queue[i])
            bond.end
          else if (bond.end == queue[i])
            bond.begin,
        for (final (a, b) in pairs)
          if (a == queue[i]) b else if (b == queue[i]) a,
      ]) {
        if (reached.add(other)) queue.add(other);
      }
    }
  }

  var last = 0;
  for (final atom in atoms.keys) {
    if (reached.contains(atom)) {
      last = atom;
      continue;
    }
    if (reached.isNotEmpty) pairs.add((last, atom));
    reach(atom);
    last = atom;
  }
  final bonded = Molecule(
    atoms: atoms,
    bonds: {
      for (final (id, bond) in [
        ...bonds,
        for (final (a, b) in pairs) Bond(a, b),
      ].indexed)
        id: bond,
    },
  );
  final layout = _layOut(
    bonded,
    parents,
    closures,
    null,
    whole: true,
    ionic: pairs,
  );
  if (layout.length != atoms.length) return null;
  final fragment = _Fragment.laidOut(
    Molecule(
      atoms: atoms,
      bonds: {for (final (id, bond) in bonds.indexed) id: bond},
    ),
    parents,
    closures,
    _apart(bonded, layout, pairs),
    whole: true,
  );
  return Abbreviation._(text, text, fragment, 0);
}

/// The [ions] with the anion written as [rest]. With [counted], only an
/// anion of single atoms, as the three O²⁻ of Fe₂O₃; with [central], only
/// one whose charge is on its central atom, as the Pt of PtCl₆²⁻; with
/// [around], only one around a metal that keeps every bond, to carbons,
/// hydrogens and halogens, or to oxygens, as the Mn of MnO₄⁻.
Abbreviation? _composeSaltOf(
  String text,
  List<Atom> ions,
  String rest,
  _Fragment? Function(String, int) anionOf, {
  bool counted = false,
  bool central = false,
  bool around = false,
}) {
  final cations = ions.length;
  final total = ions.fold(0, (sum, ion) => sum + ion.charge);
  final String anionText;
  final int anions;
  if (counted) {
    final match = _countedAnion.firstMatch(rest);
    final charge = _anionCharges[match?[1]];
    if (match == null || charge == null) return null;
    anionText = match[1]!;
    anions = writtenNumber(match[2]!) ?? 1;
    if (total != anions * charge) return null;
  } else {
    final match = _saltAnion.firstMatch(rest)!;
    anionText = match[1] ?? match[3]!;
    anions = match[2] == null ? 1 : writtenNumber(match[2]!) ?? 0;
    // A peroxide only of the metals that form one, as Na₂O₂ or BaO₂.
    if (match[2] == null &&
        RegExp(r'^O\d+$').hasMatch(anionText) &&
        ions.any(
          (ion) =>
              !_saltMetals.contains(ion.element.symbol) &&
              !const {'Li', 'Mg', 'H'}.contains(ion.element.symbol),
        )) {
      return null;
    }
  }
  if (anions < 1 || anions > 6) return null;
  if (total % anions != 0) return null;
  final anion = anionOf(anionText, total ~/ anions);
  if (anion == null) return null;
  if (around && !_isAroundMetal(anion.molecule)) return null;
  // No atom takes more than eight valence electrons, as a bromide with two
  // charges would for MgBr, and only O, S or N two charges or more, as in
  // O²⁻ or S²⁻, so Co2Me is no C⁴⁻, unless it's the central metal.
  for (final atom in anion.molecule.atoms.values) {
    final symbol = atom.element.symbol;
    final centre = _metalStates.containsKey(symbol) ||
        const {'B', 'P', 'Sb', 'As', 'Si'}.contains(symbol);
    if (atom.charge < 0 && central && !centre) return null;
    if (_metalStates.containsKey(symbol)) continue;
    if ((valenceElectronCount(atom.element, atom.charge) ?? 0) > 8 ||
        atom.charge < -1 && !_anionCharges.containsKey(symbol)) {
      return null;
    }
  }

  final atoms = <int, Atom>{for (final (i, ion) in ions.indexed) i: ion};
  final starts = [
    for (var i = 0, sum = 0; i < cations; sum += ions[i].charge, i++) sum,
  ];
  final bonds = <Bond>[];
  final parents = <int, int>{};
  final closures = <(int, int)>[];
  final targets = <int>[];
  for (var copy = 0; copy < anions; copy++) {
    final offset = atoms.length;
    final places = <int>[];
    for (final MapEntry(key: id, value: atom) in anion.molecule.atoms.entries) {
      atoms[offset + id] = atom;
      for (var k = 0; k < -atom.charge; k++) {
        places.add(offset + id);
      }
    }
    // As many as the anion's charge, so nitrate's second O⁻, which its N⁺
    // balances, takes no cation.
    if (places.length < total ~/ anions) return null;
    targets.addAll(places.take(total ~/ anions));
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
        starts[i],
        starts[i] + ions[i].charge,
      ))
        (i, target),
  };
  return _ionsLaidOut(text, atoms, bonds, parents, closures, ionic);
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

const _halogens = {'F', 'Cl', 'Br', 'I'};

/// Atoms that carry an anion's charges where it has several, as the
/// oxygens of CO₃²⁻, or the sulfur of S₂O₃²⁻ beside one.
const _anionAtoms = {'O', 'S', 'N'};

/// [text] as a molecule of its own with the charge −[charge]: spread over
/// that many oxygens, sulfurs or nitrogens, as in HCO₃⁻, CO₃²⁻ or PO₄³⁻,
/// or with one more beside an N⁺, as in NO₃⁻, or else on the first atom it
/// fits, as the B of BH₄⁻ or the S of S²⁻.
_Fragment? _composeAnion(String text, int charge) {
  if (_bridgedAnions[(text, charge)] case final smiles?) {
    return _Fragment.parse(smiles);
  }
  // Anions are short, the longest being BH(OAc)₃, and long text would try
  // many readings on every key of a label typed in lower case.
  if (text.length > _longestAnion) return null;
  var tried = 0;
  var composed = 0;
  // A carboxylate written from its oxygens, as in NaO₂CCH₃, is read from
  // its carbon, whose charged oxygen leaves the rest to the carbon.
  text = text.replaceFirst(_carboxylateFirst, 'CO2');
  for (final tokens in _tokenize(text, 0, text.length, _Reading.forward)) {
    if (++tried > _maxReadings) break;
    final order = _elementOrder(tokens);
    if (order == null || order.length > 12) continue;
    List<int> indicesOf(Set<String> symbols) => [
      for (final (i, symbol) in order.indexed)
        if (symbols.contains(symbol)) i,
    ];
    // Oxygens first, so sulfate is S(=O)(=O)([O-])[O-] rather than [S-].
    for (final (takers, positive) in [
      (const {'O'}, null),
      (_anionAtoms, null),
      for (final n in indicesOf(const {'N'})) (const {'O'}, n),
    ]) {
      final negative = charge + (positive == null ? 0 : 1);
      for (final carbonyls in const [true, false]) {
        for (final picked in _combinations(
          indicesOf(takers).where((i) => i != positive).length,
          negative,
        )) {
          // A cap, so a long label can't take long on every key.
          if (++composed > _maxAnionTries) return null;
          final candidates = [
            for (final i in indicesOf(takers))
              if (i != positive) i,
          ];
          final charged = [for (final i in picked) candidates[i]];
          final fragment = _Composer(
            whole: true,
            carbonyls: carbonyls,
            charges: {
              for (final atom in charged) atom: -1,
              ?positive: 1,
            },
          ).compose(tokens);
          if (fragment == null) continue;
          final elements = fragment.molecule.atoms;
          if (charged.every(
                (atom) => takers.contains(elements[atom]!.element.symbol),
              ) &&
              (positive == null ||
                  elements[positive]!.element.symbol == 'N')) {
            return fragment;
          }
        }
      }
    }
  }
  return _composeWhole(text, -charge)?._fragment;
}

/// Anions whose central atoms share an oxygen, or a bond, which a formula
/// read along can't place, as the dichromate of K₂Cr₂O₇, the persulfate
/// of Na₂S₂O₈, the oxalate of Na₂C₂O₄ or the carbide of CaC₂, and the
/// superoxide of KO₂, a radical.
const _bridgedAnions = {
  ('Cr2O7', 2): '[O-][Cr](=O)(=O)O[Cr](=O)(=O)[O-]',
  ('S2O8', 2): '[O-]S(=O)(=O)OOS(=O)(=O)[O-]',
  ('S2O5', 2): '[O-]S(=O)S(=O)(=O)[O-]',
  ('P2O7', 4): '[O-]P(=O)([O-])OP(=O)([O-])[O-]',
  ('P3O10', 5): '[O-]P(=O)([O-])OP(=O)([O-])OP(=O)([O-])[O-]',
  ('S2O7', 2): '[O-]S(=O)(=O)OS(=O)(=O)[O-]',
  ('S2O4', 2): '[O-]S(=O)S(=O)[O-]',
  ('S4O6', 2): '[O-]S(=O)(=O)SSS(=O)(=O)[O-]',
  ('HSO5', 1): '[O-]S(=O)(=O)OO',
  ('C2O4', 2): '[O-]C(=O)C(=O)[O-]',
  ('C2', 2): '[C-]#[C-]',
  ('HF2', 1): 'F[H-]F',
  // Anions of organic acids written as their atoms counted.
  ('CHO2', 1): '[O-]C=O',
  ('C2H3O2', 1): '[O-]C(=O)C',
  ('C3H5O3', 1): '[O-]C(=O)C(O)C',
  ('C7H5O2', 1): '[O-]C(=O)C1=CC=CC=C1',
  ('C4H4O6', 2): '[O-]C(=O)C(O)C(O)C(=O)[O-]',
  ('C6H5O7', 3): '[O-]C(=O)CC(O)(C(=O)[O-])CC(=O)[O-]',
  ('O2', 1): '[O-][O.]',
};

final _carboxylateFirst = RegExp('^O(?:2|O)C');

/// Anions tried per salt, at most, and the longest anion read.
const _maxAnionTries = 64;
const _longestAnion = 10;

/// The elements of the atoms [tokens] stand for, in the order the formula
/// reader adds them, or null where that order depends on more than the
/// tokens, as for groups held for the next atom, as in Et₂O, or hydrogens
/// written as D or T.
List<String>? _elementOrder(List<_Token> tokens) {
  final order = <String>[];
  bool add(List<_Token> tokens, {required bool first}) {
    for (final (i, token) in tokens.indexed) {
      switch (token) {
        case _ElementToken(
          :final element,
          :final count,
          :final hydrogenIsotope,
        ):
          if (hydrogenIsotope != null) return false;
          order.addAll(List.filled(count, element.symbol));
        case _HydrogenToken(:final isotope):
          if (isotope != null) return false;
        case _GroupToken(:final group, :final count):
          if (first && i == 0 && count > 1) return false;
          for (var k = 0; k < count; k++) {
            for (final atom in group.atoms.atoms.values) {
              order.add(atom.element.symbol);
            }
          }
        case _PlaceholderToken(:final count):
          if (first && i == 0 && count > 1) return false;
          order.addAll(List.filled(count, 'C'));
        case _BracketToken(:final inner, :final count):
          for (var k = 0; k < count; k++) {
            if (!add(inner, first: false)) return false;
          }
      }
      if (order.length > 12) return false;
    }
    return true;
  }

  return add(tokens, first: true) ? order : null;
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
/// Atoms tried for a formula's charge, at most.
const _mostChargedAtoms = 24;

_Fragment? _composeCharged(
  List<_Token> tokens,
  String text,
  int charge,
  _Composer Function(int chargedAtom) composer, {
  Set<String>? charged,
}) {
  if (_atomsIn(tokens) > _mostAtoms) return null;
  if (charge == 0) return composer(0).compose(tokens);
  // Only atoms of the [charged] elements, where the order they're read in
  // is known beforehand.
  final order = charged == null ? null : _elementOrder(tokens);
  // Any atom may carry it, as the N of Bu₄N⁺, which is read after the
  // first butyl's four carbons.
  final atoms = math.min(_atomsIn(tokens), _mostChargedAtoms);
  for (var atom = 0; atom < atoms; atom++) {
    if (order != null &&
        (atom >= order.length || !charged!.contains(order[atom]))) {
      continue;
    }
    if (composer(atom).compose(tokens) case final fragment?) return fragment;
  }
  return null;
}

/// Text typed either way round keeps its spelling for that way. Where no
/// reading works with oxygens taking double bonds as they're read, as in
/// B(OMe)₂, whose first O would take one to the boron, it's read again
/// with the double bonds made at the end.
Abbreviation? _composeGroup(String text, int charge, {bool towards = true}) {
  // An ester or acid written from its far end, as PhO₂C or C₂H₅OOC, is the
  // CO₂Ph or COOC₂H₅ it turns round to, rather than two PhO on a carbon.
  if (charge == 0) {
    if (_carboxylLast.firstMatch(text) case final match?) {
      final name = 'C${match[2] == 'O2C' ? 'O2' : 'OO'}${match[1]}';
      final group = _composeGroup(name, 0, towards: false);
      if (group != null && group.bonds == 1 && group.name == name) {
        return Abbreviation._(
          name,
          text,
          group._fragment,
          0,
          massNumbersInName: group._massNumbersInName,
        );
      }
    }
  }
  // A nitrile written first is one, as in NCCH₂, rather than the N of a
  // ketenimine the group is bonded through.
  if (towards && charge == 0 && text.startsWith(_nitrileFirst)) {
    if (_composeTowards(text) case final group?) return group;
  }
  for (final carbonyls in const [true, false]) {
    for (final reading in _Reading.values) {
      // Written towards its atom, as chemists write a group on the left,
      // before the readings of text written the other way round part by
      // part, so tBuOCO is Boc's group rather than a pivalate.
      if (towards &&
          charge == 0 &&
          carbonyls &&
          reading == _Reading.backwards) {
        if (_composeTowards(text) case final group?) return group;
      }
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

final _carboxylLast = RegExp(r'^(\D.*?)(O2C|OOC)$');
final _nitrileFirst = RegExp(r'\(?NC[C)]');

/// [text] as a group written towards the atom it's bonded through, as
/// CH₃CO, PhCO, CH₃COO or tBuOCO: read along as a molecule is, up to the
/// one atom left with room, where that isn't the first. Its name is the
/// formula written from that atom, as COCH₃, which must read as the same
/// group; the text is how it's written when its bond comes from the right.
Abbreviation? _composeTowards(String text) {
  var tried = 0;
  for (final tokens in _wholeReadings(_reordered(text) ?? text)) {
    if (++tried > _maxLeadReadings) break;
    if (_atomsIn(tokens) > _mostAtoms) continue;
    for (final carbonyls in const [true, false]) {
      final composer = _Composer(
        whole: true,
        endsOpen: true,
        carbonyls: carbonyls,
      );
      final fragment = composer.compose(tokens);
      final open = composer.openAtom;
      if (fragment == null || open == null || open == 0) continue;
      // Written with a lone O or S in brackets where that's needed, as
      // P(O)Ph₂, since POPh₂ would put the phenyls on the oxygen.
      final shape = _shape(fragment.molecule);
      Abbreviation? forward;
      for (final oxoInBrackets in const [false, true]) {
        final name = composer.formulaFrom(open, oxoInBrackets: oxoInBrackets);
        if (name == null || name == text) continue;
        final read = _composeGroup(name, 0, towards: false);
        if (read != null &&
            read.bonds == 1 &&
            read.name == name &&
            _shape(read.atoms) == shape) {
          forward = read;
          break;
        }
      }
      if (forward == null) continue;
      final name = forward.name;
      // The letter on the atom, as the second C of CH₃CO: where the rest
      // of the text from its part on starts.
      final token = composer.tokenOf(open);
      final rest = _write(tokens.sublist(token), forward: true).text;
      return Abbreviation._(
        name,
        text,
        forward._fragment,
        0,
        reversedLead: switch (tokens[token]) {
          _ElementToken(:final isotope) when text.endsWith(rest) =>
            text.length - rest.length + (isotope?.toString().length ?? 0),
          _ => null,
        },
        massNumbersInName: forward._massNumbersInName,
        massNumbersInReversed: _sameSpelling(
          _write(tokens, forward: true),
          text,
        ),
      );
    }
  }
  return null;
}

/// [group]'s atoms and bonds as text that's the same for the same group
/// bonded through the same atom, in whatever order its atoms are.
String _shape(Molecule group) {
  final seen = <int>{};
  String from(int atom, int? parent) {
    seen.add(atom);
    final at = group.atoms[atom]!;
    final branches = [
      for (final bondId in group.bondIdsOf(atom))
        if (group.bonds[bondId]! case final bond
            when bond.otherAtom(atom) != parent)
          seen.contains(bond.otherAtom(atom))
              ? '${bond.order.value}@'
              : '${bond.order.value}${from(bond.otherAtom(atom), atom)}',
    ]..sort();
    return '${at.isotope ?? ''}${at.element.symbol}${at.charge}'
        '${at.alias ?? ''}${at.explicitHydrogens ?? ''}'
        '(${branches.join(',')})';
  }

  return from(0, null);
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
Abbreviation? _composeWhole(String text, int charge, {Set<String>? charged}) {
  if (charge == 0) {
    if (_hydrogenMolecule(text) case final molecule?) return molecule;
    if (_molecules[text] ?? _acid(text) case final smiles?) {
      return Abbreviation._(
        text,
        text,
        _Fragment.parse(smiles, whole: true, layout: _cageLayouts[text]),
        0,
      );
    }
    // Written in an order the reader can't follow: read in one it can.
    if (_reordered(text) case final ordered?) {
      if (_composeWhole(ordered, 0) case final molecule?) {
        return Abbreviation._(text, text, molecule._fragment, 0);
      }
    }
  }
  var tried = 0;
  for (final tokens in _wholeReadings(text)) {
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
          charged: charged,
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
            turned: () => _turnedWhole(tokens, text, fragment.molecule, charge),
          );
        }
      }
    }
  }
  return null;
}

/// The molecule [text] read as [tokens] written from its other end, as
/// Ph₃P for PPh₃, Et₃N for NEt₃ or HOMe for MeOH, or null where that's the
/// same text or doesn't read as the same [molecule], as O₄SH₂ for H₂SO₄.
_Written? _turnedWhole(
  List<_Token> tokens,
  String text,
  Molecule molecule,
  int charge,
) {
  final turned = _write(tokens, forward: false);
  if (turned.text == text) return null;
  final read = _composeWhole(turned.text, charge);
  return read != null && _makeup(read.atoms) == _makeup(molecule)
      ? turned
      : null;
}

/// [molecule]'s atoms, each with the orders of its bonds, as text that's
/// the same in whatever order they are. Short of telling isomers apart,
/// which is enough between two readings of the same parts.
String _makeup(Molecule molecule) => ([
  for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
    [
      atom.element.symbol,
      atom.isotope,
      atom.charge,
      atom.radical.name,
      atom.explicitHydrogens,
      atom.alias,
      ...[
        for (final bondId in molecule.bondIdsOf(id))
          molecule.bonds[bondId]!.order.name,
      ]..sort(),
    ].join('/'),
]..sort()).join(' ');

/// The ways [text] is read along as a molecule is. A counted group in
/// brackets leads as one written without them does, so (CH₃)₂CO is read as
/// Me₂CO, and (EtO)₃P with its oxygens on the P.
Iterable<List<_Token>> _wholeReadings(String text) sync* {
  if (_leadingGroups(text) case (final group, final count, final at)?) {
    if (at < text.length) {
      final rest = _tokenize(text, at, text.length, _Reading.forward);
      for (final tokens in rest) {
        yield [_GroupToken(group, count), ...tokens];
      }
    } else if (count == 2) {
      // Two with nothing after them bond to each other, as in (tBuO)₂
      // or (Bu₃Sn)₂.
      yield [_GroupToken(group, 1), _GroupToken(group, 1)];
    }
  }
  // An ester or acid written from its far end leads as its group does, as
  // the EtO₂C of EtO₂CCH₂CO₂Et or the HOOC of HOOCCH₂COOH.
  if (_carboxylLead.firstMatch(text) case final match?) {
    final lead = match[1]!;
    final group = _carboxylLeads.putIfAbsent(
      lead,
      () => _metalStates.containsKey(match[2])
          ? null
          : _byText[(lead, 0)] ?? _composeGroup(lead, 0, towards: false),
    );
    if (group != null && group.bonds == 1) {
      final rest = _tokenize(text, lead.length, text.length, _Reading.forward);
      for (final tokens in rest) {
        yield [_GroupToken(group, 1), ...tokens];
      }
    }
  }
  yield* _tokenize(text, 0, text.length, _Reading.forward);
}

final _carboxylLead = RegExp(
  r'^((H|[a-z]?[A-Z][a-z]+|H3C|(?:C\d*H\d+|\(CH2\)\d+)+)(?:O2C|OOC))'
  '(?=[A-Z(])',
);
final _carboxylLeads = <String, Abbreviation?>{};

/// The end group in brackets that [text] starts with, as the CH₃ of
/// (CH₃)₂CO, the EtO of (EtO)₃P or the CH₃CO of (CH₃CO)₂O, with its count,
/// from 2 to 6, and where the text goes on.
(Abbreviation, int, int)? _leadingGroups(String text) {
  if (!text.startsWith('(')) return null;
  var depth = 0;
  var close = -1;
  for (var i = 0; i < text.length && close < 0; i++) {
    if (text[i] == '(') depth++;
    if (text[i] == ')' && --depth == 0) close = i;
  }
  if (close < 2) return null;
  var end = close + 1;
  while (end < text.length && _isDigit(text[end])) {
    end++;
  }
  final count = end == close + 1
      ? null
      : writtenNumber(text.substring(close + 1, end));
  if (count == null || count < 2 || count > 6) return null;
  final inner = text.substring(1, close);
  if (_leadGroups.length > 1000) _leadGroups.clear();
  final group = _leadGroups.putIfAbsent(inner, () => _leadGroup(inner));
  return group == null ? null : (group, count, end);
}

/// The groups read in leading brackets, kept, as a label typed in lower
/// case asks for the same one in many spellings of the rest.
final _leadGroups = <String, Abbreviation?>{};

/// Readings tried for a group in a leading bracket: few, as longer groups
/// come first, and a label typed in lower case asks for many spellings.
const _maxLeadReadings = 16;

/// [inner] as the end group a leading bracket holds.
Abbreviation? _leadGroup(String inner) {
  if (_byText[(inner, 0)] case final group? when group.bonds == 1) {
    return group;
  }
  // Written towards its atom, as the CH₃CO of (CH₃CO)₂O or the tBuOCO of
  // (tBuOCO)₂O, which read from the right would be a pivalate.
  var tried = 0;
  for (final tokens in _tokenize(inner, 0, inner.length, _Reading.forward)) {
    if (++tried > _maxLeadReadings) break;
    if (_atomsIn(tokens) > _mostAtoms) continue;
    final composer = _Composer(whole: true, endsOpen: true);
    final fragment = composer.compose(tokens);
    if (fragment != null) {
      // Named as written from its atom, as OH for HO, for [formulaFrom].
      final name = composer.formulaFrom(composer.openAtom!) ?? inner;
      return Abbreviation._(name, inner, fragment, 0);
    }
  }
  final group = _composeGroup(inner, 0);
  return group == null || group.bonds != 1 ? null : group;
}

String _countText(int count) => count == 1 ? '' : '$count';

/// The acid of one of the [_bridgedAnions], as H₂C₂O₄ or H₂S₂O₇, with a
/// hydrogen on each oxygen that carries the anion's charge.
String? _acid(String text) {
  final match = _acidFormula.firstMatch(text);
  if (match == null) return null;
  final hydrogens = writtenNumber(match[1]!) ?? 1;
  final smiles = _bridgedAnions[(match[2]!, hydrogens)];
  if (smiles == null || '[O-]'.allMatches(smiles).length != hydrogens) {
    return null;
  }
  return smiles.replaceAll('[O-]', 'O');
}

final _acidFormula = RegExp(r'^H(\d*)([A-Z].*)$');

/// [text] in an order the reader follows, or null where it has it already:
/// halogens written before their atom after it, so Cl₂O is OCl₂ and
/// Cl₃CCOOH is CCl₃COOH, rather than a chain of chlorines; and a pair of
/// atoms with its hydrogens or halogens shared out evenly, so N₂H₄ is
/// NH₂NH₂, C₂Cl₆ is CCl₃CCl₃ and S₂Cl₂ is SClSCl; and a diazo group
/// written first after its carbon, so N₂CHCO₂Et is CHN₂CO₂Et.
String? _reordered(String text) {
  if (_halogensFirst.firstMatch(text) case final match?) {
    return '${match[3]}${match[4] ?? ''}${match[1]}${match[2]}${match[5]}';
  }
  if (_diazoFirst.firstMatch(text) case final match?) {
    return '${match[1]}N2${match[2]}';
  }
  if (_pairWithAtoms.firstMatch(text) case final match?) {
    final count = writtenNumber(match[3]!) ?? 1;
    if (count.isEven && match[1] != 'H' && !_halogens.contains(match[1])) {
      final half = '${match[1]}${match[2]}${_countText(count ~/ 2)}';
      return '$half$half';
    }
  }
  return null;
}

final _halogensFirst = RegExp(
  r'^(F|Cl|Br|I)(\d+)([A-Z][a-z]?)(?![a-z\d])(H\d*)?(.*)$',
);
final _diazoFirst = RegExp(r'^N2(CH?)(?![a-z\d])(.+)$');
final _pairWithAtoms = RegExp(r'^([A-Z][a-z]?)2(H|D|F|Cl|Br|I)(\d*)$');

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

/// The table's groups by the first letter of their names, and of their
/// names written the other way round, the longest first.
final _groupsByFirst = _byFirstLetter((group) => group.name);
final _groupsByFirstReversed = _byFirstLetter((group) => group.reversed);

Map<String, List<Abbreviation>> _byFirstLetter(
  String Function(Abbreviation) written,
) {
  final byFirst = <String, List<Abbreviation>>{};
  for (final group in _neutralGroups) {
    byFirst.putIfAbsent(written(group)[0], () => []).add(group);
  }
  for (final groups in byFirst.values) {
    groups.sort((a, b) => written(b).length.compareTo(written(a).length));
  }
  return byFirst;
}

/// The parts [text] may have at [at], each with where the next starts.
/// Without [whole], a bracket stands for whatever it holds, as [_splits]
/// only asks whether it holds anything.
Iterable<(_Token, int)> _tokensAt(
  String text,
  int at,
  int end,
  _Reading reading, {
  bool whole = true,
}) sync* {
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
    if (!whole) {
      if (close > at + 1 && _splits(text, at + 1, close, reading)) {
        for (final (count, next) in _counts(text, close + 1, end)) {
          yield (_BracketToken(const [], count), next);
        }
      }
      return;
    }
    for (final (count, next) in _counts(text, close + 1, end)) {
      for (final inner in _tokenize(text, at + 1, close, reading)) {
        if (inner.isNotEmpty) yield (_BracketToken(inner, count), next);
      }
    }
    return;
  }

  final forward = reading == _Reading.forward;
  final groups = [
    for (final group
        in (forward ? _groupsByFirst : _groupsByFirstReversed)[text[at]] ??
            const <Abbreviation>[])
      if (forward ? group.name : group.reversed case final written
          when text.startsWith(written, at) && at + written.length <= end)
        (group, written.length),
  ];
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
    this.endsOpen = false,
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

  /// Whether the formula is read along as a molecule is, but leaves one
  /// atom with room, which it's bonded through: a group written before
  /// its atom, as the CH₃CO of (CH₃CO)₂O.
  final bool endsOpen;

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
  (_Fragment, int, String)? _held;

  static final _diazo = _Fragment.parse('[N+]=[N-]');

  /// The names of the groups read, by their first atoms, for
  /// [formulaFrom].
  final _groupNames = <int, String>{};

  /// The atom each of the formula's parts starts at, brackets as one part.
  final _tokenStarts = <int>[];

  /// With [endsOpen], the atom left with room, as it was read.
  int? openAtom;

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
      // A metal's ions and its bonds left add up to all its bonds, so OMg
      // read from the right leaves no Mg⁺ with a bond to spare.
      final used = _used(atom);
      final symbol = _elements[atom].symbol;
      final int left;
      if (_isMetal(atom)) {
        final states = _metalStates[symbol]!;
        final partners = [
          for (final (i, (a, b)) in _bonds.indexed)
            if ((a == atom || b == atom) && !_ionic.contains(i))
              _elements[a == atom ? b : a].symbol,
        ];
        if (_oxo.contains(atom)) {
          // Its bonds add up to an oxo state, as the 7 of Mn in MnO₄⁻ or
          // the 6 of Cr in CrO₂Cl₂.
          if (_hydrogens[atom] != 0 ||
              !_oxoStates[symbol]!.contains(used) ||
              partners.any(
                (other) => other != 'O' && !_metalPartners.contains(other),
              )) {
            return null;
          }
          continue;
        }
        // A metal keeps bonds only to carbon, hydrogen and halogens, or to
        // its own kind, as in Hg₂Cl₂ or Bu₃SnSnBu₃; a phosphine, as in
        // Pd(PPh₃)₄, needs a dative bond. Al, and Sn, Hg or Pb with a
        // carbon, keep those to O, N and S too.
        if (partners.any(
          (other) =>
              !_metalPartners.contains(other) &&
              !_metalsBond(symbol, other) &&
              !(_covalent.contains(atom) && _anionAtoms.contains(other)),
        )) {
          return null;
        }
        if (_ions.containsKey(atom)) {
          if (!states.contains(used + _ions[atom]!)) return null;
          continue;
        }
        final next = states.where((state) => state >= used).firstOrNull;
        if (next == null) return null;
        left = next - used;
      } else if (_isCentre(atom)) {
        final bonds = used + _typedChargeOf(atom);
        if (!_metalStates[symbol]!.contains(bonds)) return null;
        left = 0;
      } else {
        final maximum = _maximum(atom);
        if (maximum == null || used > maximum) return null;
        // An anion's atom has room for its charge, as the N of LiN(iPr)₂,
        // which the S of SnBu₃ read as S(nBu)₃ hasn't.
        if ((_ions[atom] ?? 0) < 0 &&
            _anionAtoms.contains(symbol) &&
            used - _ions[atom]! > (symbol == 'N' ? 3 : 2)) {
          return null;
        }
        // A group isn't bonded through a halogen with more bonds, as
        // Et₂AlCl read from the right would be.
        if (atom == 0 && !whole && used > 1 && _halogens.contains(symbol)) {
          return null;
        }
        left = implicitHydrogenCount(
          _elements[atom],
          bondOrderSum: used,
          charge: _chargeOf(atom),
        );
      }
      if (left > (whole && !endsOpen ? 0 : 1) || (left == 1 && out != null)) {
        return null;
      }
      if (left == 1) out = atom;
      // Written hydrogens the element wouldn't get by itself stay fixed.
      final attached = used - _hydrogens[atom] + left;
      final implied = implicitHydrogenCount(
        _elements[atom],
        bondOrderSum: attached,
        charge: _chargeOf(atom),
      );
      if (implied != _hydrogens[atom]) explicit[atom] = _hydrogens[atom];
    }
    // No link in a chain goes through a metal, as Fe(CO)₅ read as a chain
    // of ketones would.
    if (!whole && out != null && (_isMetal(0) || _isMetal(out))) return null;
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
    if (endsOpen) {
      openAtom = out;
      return out == null || _ionic.isNotEmpty || _isMetal(out)
          ? null
          : _bondedThrough(molecule, out);
    }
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
      _ionsApart(
        _layOut(
          bonded,
          _parents,
          _closures,
          out,
          whole: whole,
          ionic: {for (final id in _ionic) _bonds[id]},
        ),
      ),
      out: out,
      whole: whole,
    );
  }

  /// [molecule] as a group bonded through [root]: a group's first atom is
  /// the one it's bonded through, so the atoms are numbered again from
  /// there, each after the one it's reached from.
  _Fragment? _bondedThrough(Molecule molecule, int root) {
    final neighbours = <int, List<int>>{};
    for (final MapEntry(key: child, value: parent) in _parents.entries) {
      (neighbours[parent] ??= []).add(child);
      (neighbours[child] ??= []).add(parent);
    }
    final ids = <int, int>{};
    final atoms = <int, Atom>{};
    final parents = <int, int>{};
    void visit(int atom, int? from) {
      final id = ids[atom] = ids.length;
      atoms[id] = molecule.atoms[atom]!;
      if (from != null) parents[id] = ids[from]!;
      for (final next in neighbours[atom] ?? const <int>[]) {
        if (next != from) visit(next, atom);
      }
    }

    visit(root, null);
    if (atoms.length != molecule.atoms.length) return null;
    return _Fragment(
      Molecule(
        atoms: atoms,
        bonds: {
          for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
            id: Bond(ids[bond.begin]!, ids[bond.end]!, order: bond.order),
        },
      ),
      parents,
      [for (final (a, b) in _closures) (ids[a]!, ids[b]!)],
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
  /// as [Mg+2].[Br-].[Br-], NaH as [Na+].[H-] and NaX as [Na+].[*-]. A
  /// group holds them too, as CO₂Na is C(=O)[O-].[Na+], unless it's bonded
  /// through the metal.
  void _ionize() {
    for (var atom = 0; atom < _elements.length; atom++) {
      if (!_isMetal(atom)) continue;
      List<(int, int)> neighbours() => [
        for (final (i, (a, b)) in _bonds.indexed)
          if (a == atom || b == atom) (i, a == atom ? b : a),
      ];
      final symbol = _elements[atom].symbol;
      if (_oxoStates.containsKey(symbol) &&
          [
            for (final (i, (a, b)) in _bonds.indexed)
              if (a == atom || b == atom) _orders[i],
          ].any((order) => order > 1)) {
        _oxo.add(atom);
        continue;
      }
      if (_covalentMetals.contains(symbol) ||
          _covalentWithCarbon.contains(symbol) &&
              neighbours().any((n) => _elements[n.$2].symbol == 'C')) {
        _covalent.add(atom);
        continue;
      }
      if (!_saltMetals.contains(symbol)) {
        // Li, Mg and Zn keep their bonds to carbon, halogens and hydrogen,
        // as PubChem writes MeMgBr, MgBr₂ or LiH, and are ions only with
        // oxygen, nitrogen or sulfur, as in LiOtBu, LiHMDS or Zn(OTf)₂.
        final ionic = [
          for (final n in neighbours())
            if (!_placeholders.contains(n.$2) &&
                _anionAtoms.contains(_elements[n.$2].symbol))
              n,
        ];
        if (ionic.isEmpty) continue;
        if (!whole && atom == 0) throw const _NotAGroup();
        for (final (bond, other) in ionic) {
          _ionic.add(bond);
          _ions[atom] = (_ions[atom] ?? 0) + 1;
          _ions[other] = (_ions[other] ?? 0) - 1;
        }
        continue;
      }
      // In a group, only an O, S or N takes the charge, as in CO₂Na or
      // CH(CO₂Na); a carbanion, or a charged placeholder, as in NaX, only
      // in a molecule of its own.
      if (!whole &&
          (atom == 0 ||
              neighbours().any(
                (n) =>
                    _placeholders.contains(n.$2) ||
                    !_anionAtoms.contains(_elements[n.$2].symbol),
              ))) {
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

  /// Metals that keep every bond, as Al, or Sn with a carbon.
  final _covalent = <int>{};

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
      // Not onto a sulfur with oxygens, whose acids have them on those, as
      // (HO)₂S=O for H₂SO₃.
      if (_elements[atom].symbol == 'S' &&
          _bonds.any(
            (bond) =>
                bond.$1 == atom && _elements[bond.$2].symbol == 'O' ||
                bond.$2 == atom && _elements[bond.$1].symbol == 'O',
          )) {
        continue;
      }
      // A phosphorus with a double-bonded oxygen takes them up to its
      // five bonds, as the two of H₃PO₂.
      final oxo =
          _elements[atom].symbol == 'P' &&
          !_closed.contains(atom) &&
          [
            for (final (i, (a, b)) in _bonds.indexed)
              if ((a == atom || b == atom) && _orders[i] == 2) i,
          ].isNotEmpty;
      final taken = math.min(
        oxo ? _room(atom) : _open(atom),
        _pending.length,
      );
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
      _metalStates.containsKey(_elements[atom].symbol);

  /// A metal that carries an anion's charge, as the Pt of PtCl₄²⁻, the Al
  /// of AlH₄⁻ or the Cu of Me₂Cu⁻: it forms a bond more for each charge.
  bool _isCentre(int atom) =>
      _typedChargeOf(atom) < 0 &&
      _metalStates.containsKey(_elements[atom].symbol);

  /// Metals with double bonds to oxygens, as the Mn of MnO₄⁻ or the Cr of
  /// CrO₂Cl₂, which keep every bond; found once the bonds are made.
  final _oxo = <int>{};

  int? _maximum(int atom) {
    final symbol = _elements[atom].symbol;
    final states = _metalStates[symbol];
    final typed = _typedChargeOf(atom);
    if (states == null || typed > 0) {
      return maximumValence(_elements[atom], _chargeOf(atom));
    }
    if (typed < 0) return states.last - typed;
    final oxo = _oxoStates[symbol];
    return oxo == null ? states.last : math.max(states.last, oxo.last);
  }

  int _room(int atom) {
    final maximum = _maximum(atom);
    if (maximum == null) throw const _NotAGroup();
    return maximum - _used(atom);
  }

  /// Room left at the usual valence, as hydrogens would fill it, or a
  /// metal's bonds still to come.
  int _open(int atom) => _closed.contains(atom)
      ? 0
      : _isMetal(atom) || _isCentre(atom)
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
    // Two metals bond only as [_metalsBond] says; failing here keeps the
    // many spellings of a label typed in lower case quick.
    if (_isMetal(from) &&
        _isMetal(to) &&
        !_metalsBond(_elements[from].symbol, _elements[to].symbol)) {
      throw const _NotAGroup();
    }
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
  int? _read(List<_Token> tokens, int? current, {bool top = true}) {
    for (final token in tokens) {
      if (top) _tokenStarts.add(_elements.length);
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
          // Carbons written on an S or P that now gets four oxygens are
          // on those, as in Me₂SO₄ or C₁₂H₂₅SO₄Na, so they let go first.
          final esters =
              current != null &&
                  count == 4 &&
                  hydrogens == null &&
                  element.symbol == 'O'
              ? _carbonBondsOf(current)
              : const <int>[];
          for (final bond in esters) {
            _orders[bond] = 0;
          }
          // N₂ on a carbon of the formula's own with room for a double
          // bond is a diazo group, as in CHN₂ or Ph₂CN₂; on a group, as in
          // PhN₂Ph, the nitrogens form a chain.
          if (count == 2 &&
              element == _nitrogen &&
              hydrogens == null &&
              isotope == null &&
              current != null &&
              _elements[current] == _carbon &&
              !_closed.contains(current) &&
              _room(current) - _pendingOn(current) >= 2) {
            final bond = _bonds.length;
            _groupNames[_addGroup(_diazo, current)] = 'N2';
            _orders[bond] = 2;
            break;
          }
          final firstNew = _elements.length;
          int? last;
          var tookHeld = false;
          for (var k = 0; k < count; k++) {
            // A molecule starting with a count, such as O₂, is a chain.
            final to = current == null
                ? last
                : _atomFor(element, current, k == 0 ? null : last);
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
              if (_held case (final fragment, final held, final name)?) {
                for (var j = 0; j < held; j++) {
                  _groupNames[_addGroup(fragment, last)] = name;
                }
                _held = null;
                tookHeld = true;
              }
            }
            // A carbonyl or sulfonyl oxygen, as in CHO, CO₂Me or SO₂Ph, or
            // a sulfur on a carbon or phosphorus, as in CS₂; not one on
            // another sulfur, as in ClSSCl. Not along a chain from a count,
            // or S₈ would be hypervalent.
            if (carbonyls &&
                current != null &&
                hydrogens == null &&
                (element.symbol == 'O' ||
                    element.symbol == 'S' &&
                        const {
                          'C',
                          'P',
                        }.contains(_elements[current].symbol)) &&
                !_isCentre(current) &&
                (!_isMetal(current) ||
                    element.symbol == 'O' &&
                        _oxoStates.containsKey(_elements[current].symbol)) &&
                _room(current) - _pendingOn(current) >= 1 &&
                _room(last) >= 1) {
              _orders[_orders.length - 1] = 2;
            }
          }
          if (esters.isNotEmpty) _moveToOxygens(esters, current!, firstNew);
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
              _addHydrogen(_withRoom(current), isotope);
            }
          }
        case _GroupToken(:final group, :final count):
          if (group.bonds != 1) throw const _NotAGroup();
          current = _readGroup(group._fragment, count, current, group.name);
        case _PlaceholderToken(
          :final fragment,
          :final count,
          :final placeholder,
        ):
          current = _readGroup(fragment, count, current, placeholder.label);
        case _BracketToken(:final inner, :final count):
          // A link such as CH₂ repeats along the chain; an end group such
          // as CH₃ or OH repeats as branches on the atom before it.
          var base = current;
          for (var k = 0; k < count; k++) {
            final out = _read(inner, base, top: false);
            if (base == null || (out != base && _open(out!) >= 1)) base = out;
          }
          current = base;
      }
    }
    return current;
  }

  /// The atom that [element], read after [current], bonds to: [current],
  /// or what [_withRoom] finds once it's full. A halogen after the oxygens
  /// of an S or P goes onto that, as the Cl of HSO₃Cl, and where nothing
  /// has room, a further nitrogen of a count goes onto the one [before]
  /// it, as the second N of PhN₂⁺.
  int _atomFor(ChemicalElement element, int current, int? before) {
    final centre = _parents[current];
    if (_halogens.contains(element.symbol) &&
        centre != null &&
        _elements[current].symbol == 'O' &&
        !_closed.contains(current) &&
        !_closed.contains(centre) &&
        const {'S', 'P'}.contains(_elements[centre].symbol) &&
        _parents.entries
                .where(
                  (entry) =>
                      entry.value == centre &&
                      _elements[entry.key].symbol == 'O',
                )
                .length >=
            2) {
      if (_room(centre) >= 1) return centre;
      // A full one's carbon moves onto the oxygen instead, as the methyl
      // of MeSO₃F, a fluorosulfate.
      if (_carbonBondsOf(centre) case [final bond]
          when _used(current) == 1 && _open(current) >= 1) {
        _moveToOxygens([bond], centre, current);
        return centre;
      }
    }
    final to = _withRoom(current);
    return before != null &&
            element == _nitrogen &&
            _elements[before] == _nitrogen &&
            (_closed.contains(to) || _room(to) < 1) &&
            _room(before) >= 1
        ? before
        : to;
  }

  /// The bonds from [atom], an S or P of the formula's own, to carbons.
  List<int> _carbonBondsOf(int atom) {
    final symbol = _elements[atom].symbol;
    if (symbol != 'S' && symbol != 'P' || _closed.contains(atom)) {
      return const [];
    }
    return [
      for (final (i, (a, b)) in _bonds.indexed)
        if (a == atom && _elements[b] == _carbon ||
            b == atom && _elements[a] == _carbon)
          i,
    ];
  }

  /// Moves the carbons of [bonds] from [centre] onto its oxygens read from
  /// [firstNew] on that have a single bond and room, one each.
  void _moveToOxygens(List<int> bonds, int centre, int firstNew) {
    final oxygens = [
      for (var atom = firstNew; atom < _elements.length; atom++)
        if (_parents[atom] == centre && _used(atom) == 1 && _open(atom) >= 1)
          atom,
    ];
    if (oxygens.length < bonds.length) throw const _NotAGroup();
    for (final (k, bond) in bonds.indexed) {
      final (a, b) = _bonds[bond];
      final carbon = a == centre ? b : a;
      final oxygen = oxygens[k];
      _bonds[bond] = (oxygen, carbon);
      _orders[bond] = 1;
      if (_parents[centre] == carbon) {
        _parents[oxygen] = carbon;
        _parents[centre] = oxygen;
      } else {
        _parents[carbon] = oxygen;
      }
    }
  }

  /// The hydrogens written before [atom] that it will take, as the H of
  /// HCOONa, which leaves its carbon room for one double bond only, or
  /// those of H₃PO₃, which has one on its phosphorus. Not a sulfur's, as
  /// the hydrogens of H₂SO₄ go onto its oxygens.
  int _pendingOn(int atom) =>
      atom == 0 &&
          !hydrogensFromEnd &&
          const {'C', 'P'}.contains(_elements[0].symbol)
      ? _pending.length
      : 0;

  /// [atom], or, once it's full, an iodine on it, or the last atom of its
  /// element on the same atom that still has room, as the second O of
  /// PO₃Et₂ for the second ethyl, or of AsO₃H₂ for the second hydrogen.
  int _withRoom(int atom) {
    if (_closed.contains(atom) || _open(atom) >= 1) return atom;
    // An iodine on it takes two bonds more, as in PhICl₂ or PhI(OAc)₂.
    for (var other = _elements.length - 1; other > atom; other--) {
      if (_parents[other] == atom &&
          _elements[other].symbol == 'I' &&
          !_closed.contains(other) &&
          _used(other) < 3) {
        return other;
      }
    }
    final parent = _parents[atom];
    if (parent == null) return atom;
    for (var other = _elements.length - 1; other >= 0; other--) {
      if (other != atom &&
          _parents[other] == parent &&
          _elements[other] == _elements[atom] &&
          !_closed.contains(other) &&
          _open(other) >= 1) {
        return other;
      }
    }
    return atom;
  }

  /// Adds [count] of an end group on [current], or, for none, leads a
  /// molecule of its own with it, and returns the atom that takes the next
  /// bond.
  int _readGroup(_Fragment fragment, int count, int? current, String name) {
    if (current != null) {
      for (var k = 0; k < count; k++) {
        _groupNames[_addGroup(fragment, _withRoom(current))] = name;
      }
      return current;
    }
    if (!whole || _elements.isNotEmpty) throw const _NotAGroup();
    if (count > 1) _held = (fragment, count - 1, name);
    final first = _addGroup(fragment, null);
    _groupNames[first] = name;
    return first;
  }

  /// Which of the formula's parts [atom] was read from.
  int tokenOf(int atom) =>
      _tokenStarts.lastIndexWhere((start) => start <= atom);

  /// The formula written from [root], the atom it's bonded through, as
  /// COCH₃ for a CH₃CO read towards its carbonyl carbon: each atom or
  /// group, then its ends, with their counts, then what goes on from it,
  /// in brackets but for the last; with [oxoInBrackets], a lone O or S
  /// among the ends too, as in P(O)Ph₂. Null with isotopes or atoms inside
  /// a group, which have no such spelling. Mass numbers go before their
  /// symbols, as in CO13CH₃.
  String? formulaFrom(int root, {bool oxoInBrackets = false}) {
    String? unit(int atom) {
      if (_groupNames[atom] case final name?) return name;
      if (_closed.contains(atom)) return null;
      final isotope = _isotopes[atom];
      // Deuterium and tritium are atoms of their own, written D and T.
      if (_elements[atom] == _hydrogen) return _hydrogenLetter(isotope);
      final hydrogens = _hydrogens[atom];
      final symbol = '${isotope ?? ''}${_elements[atom].symbol}';
      return hydrogens == 0 ? symbol : '${symbol}H${_countText(hydrogens)}';
    }

    // The atoms and groups bonded to [atom], leaving out a group's inside.
    List<int> beside(int atom, int? from) => [
      for (final (a, b) in _bonds)
        if (a == atom || b == atom)
          if ((a == atom ? b : a) case final other
              when other != from &&
                  (_groupNames.containsKey(other) || !_closed.contains(other)))
            other,
    ];

    String? write(int atom, int? from) {
      final text = unit(atom);
      if (text == null) return null;
      final written = StringBuffer(text);
      final next = beside(atom, from);
      final onward = [
        for (final other in next)
          if (beside(other, atom).isNotEmpty) other,
      ];
      // Oxygens and sulfurs without hydrogens first, as the O of COCH₃,
      // then other ends, as the OH of COOH, then carbons and groups.
      int place(int end) => _groupNames.containsKey(end)
          ? 2
          : switch (_elements[end].symbol) {
              'C' => 2,
              'O' || 'S' when _hydrogens[end] == 0 => 0,
              _ => 1,
            };
      final ends = [
        for (final rank in const [0, 1, 2])
          for (final other in next)
            if (beside(other, atom).isEmpty && place(other) == rank)
              (unit(other), rank),
      ];
      for (var i = 0; i < ends.length;) {
        var j = i;
        while (j < ends.length && ends[j] == ends[i]) {
          j++;
        }
        final (end, rank) = ends[i];
        if (end == null) return null;
        final last = j == ends.length && onward.isEmpty;
        written.write(switch (j - i) {
          // In brackets where more follows, as the OH of CH(OH)CH₃.
          1 when rank == 1 && !last && end.contains('H') => '($end)',
          1 when rank == 0 && oxoInBrackets => '($end)',
          1 => end,
          final count when _letters.hasMatch(end) => '$end$count',
          final count => '($end)$count',
        });
        i = j;
      }
      for (final (i, other) in onward.indexed) {
        final inner = write(other, atom);
        if (inner == null) return null;
        written.write(i == onward.length - 1 ? inner : '($inner)');
      }
      return written.toString();
    }

    return write(root, null);
  }

  /// What takes a count without brackets: an element or a group with one
  /// capital, as F₃, Me₃ or tBu₂; OH or OEt would read as other atoms.
  static final _letters = RegExp(r'^[a-z]?[A-Z][a-z]*$');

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
      // Only an O, S or N that leads takes a charge typed with the formula,
      // as the O of OAc⁻; a methyl would lose a hydrogen for it.
      if (_typedChargeOf(offset) != 0 &&
          !_anionAtoms.contains(first.element.symbol)) {
        throw const _NotAGroup();
      }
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
    if (_isCentre(a) || _isCentre(b)) return 0;
    // A metal shares a double bond only with an oxygen, and only one with
    // oxo states, as Mn or Cr.
    if (_isMetal(a) || _isMetal(b)) {
      final (metal, other) = _isMetal(a) ? (a, b) : (b, a);
      if (!_oxoStates.containsKey(_elements[metal].symbol) ||
          _elements[other].symbol != 'O') {
        return 0;
      }
    }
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

/// The bonds that formulas give metals, which have no valence model, so a
/// drawn Mg never gains hydrogens: one for each unit of an oxidation state
/// of theirs, as FeCl₂ and FeCl₃ both read. They keep them to carbon,
/// halogens and hydrogen, as PubChem writes RMgX, MeLi, MgBr₂, FeCl₃, AgCl
/// or Bu₃SnH, and are ions with O, N or S, as in LiOtBu, Zn(OTf)₂, CuSO₄
/// or Pd(OAc)₂; the metals of [_saltMetals] are always ions, as NaCl is
/// [Na+].[Cl-] (see [_Composer._ionize]). Metals never share their bonds
/// as double bonds, but for those of [_oxoStates] with oxygens.
const _metalStates = {
  'Li': [1], 'Na': [1], 'K': [1], 'Rb': [1], 'Cs': [1], //
  'Be': [2], 'Mg': [2], 'Ca': [2], 'Sr': [2], 'Ba': [2], //
  'Al': [3], 'Ga': [3], 'In': [1, 3], 'Tl': [1, 3], //
  'Sn': [2, 4], 'Pb': [2, 4], 'Bi': [3], //
  'Sc': [3], 'Y': [3], 'La': [3], 'Ce': [3, 4], 'Pr': [3], 'Nd': [3], //
  'Sm': [2, 3], 'Eu': [2, 3], 'Gd': [3], 'Tb': [3], 'Dy': [3], 'Ho': [3], //
  'Er': [3], 'Tm': [3], 'Yb': [2, 3], 'Lu': [3], 'Th': [4], 'U': [4, 6], //
  'Ti': [3, 4], 'Zr': [4], 'Hf': [4], 'V': [2, 3, 4], 'Nb': [5], //
  'Ta': [5], 'Cr': [2, 3], 'Mo': [3, 4, 5], 'W': [4, 6], 'Mn': [2, 3], //
  'Re': [3, 5], 'Fe': [2, 3], 'Ru': [2, 3], 'Os': [3, 4], 'Co': [2, 3], //
  'Rh': [1, 2, 3], 'Ir': [1, 3, 4], 'Ni': [2], 'Pd': [2, 4], //
  'Pt': [2, 4], 'Cu': [1, 2], 'Ag': [1], 'Au': [1, 3], 'Zn': [2], //
  'Cd': [2], 'Hg': [1, 2],
};
const _saltMetals = {'Na', 'K', 'Rb', 'Cs', 'Ca', 'Sr', 'Ba'};

/// What a metal keeps covalent bonds to; placeholders are carbon atoms.
const _metalPartners = {'C', 'H', 'F', 'Cl', 'Br', 'I'};

/// Metals that bond to their own kind, as in Hg₂Cl₂ or Bu₃SnSnBu₃, and
/// those they bond to besides, as the Li of Bu₃SnLi or the Mg of
/// Bu₃SnMgCl.
const _bondedMetals = {'Hg', 'Sn'};
const _metalsOnBondedMetals = {'Li', 'Mg'};

/// Whether metals [a] and [b] bond to each other. Other pairs, as in
/// alloys, are no molecules.
bool _metalsBond(String a, String b) =>
    _bondedMetals.contains(a) &&
        (a == b || _metalsOnBondedMetals.contains(b)) ||
    _bondedMetals.contains(b) && _metalsOnBondedMetals.contains(a);

/// Metals whose bonds formulas never read as ions, as Al in AlMe₃, AlCl₃
/// or Al(OiPr)₃, which PubChem writes covalently, and those that keep
/// them once they hold a carbon, as in Bu₃SnOMe or PhHgOAc.
const _covalentMetals = {'Al'};
const _covalentWithCarbon = {'Sn', 'Hg', 'Pb'};

/// The bonds of metals with double bonds to oxygens, as Mn in MnO₂ and in
/// the MnO₄⁻ of KMnO₄, Cr in CrO₃, K₂CrO₄ and CrO₂Cl₂, V in VOCl₃ or Os
/// in OsO₄: the numbers of bonds of their high oxidation states. Such a
/// metal keeps every bond; without a double bond to an oxygen it's a
/// metal as any other, as in MnCl₂ or Mn(OAc)₃.
const _oxoStates = {
  'Mn': [4, 6, 7],
  'Cr': [6],
  'Mo': [6],
  'W': [6],
  'V': [5],
  'Re': [7],
  'Fe': [6],
  'Os': [6, 8],
  'Ru': [4, 6, 7, 8],
  'Sn': [4],
};

/// Reagents written by name, as the formulas they stand for, so LDA is
/// [Li+].CC(C)[N-]C(C)C as LiN(iPr)₂ is.
const _reagentFormulas = {
  'LDA': 'LiN(iPr)2',
  'LiHMDS': 'LiN(TMS)2',
  'NaHMDS': 'NaN(TMS)2',
  'KHMDS': 'KN(TMS)2',
  'DIBAL': 'iBu2AlH',
  'DIBAL-H': 'iBu2AlH',
  'LAH': 'LiAlH4',
  'TBAF': 'Bu4NF',
  'TBAB': 'Bu4NBr',
  'TBAI': 'Bu4NI',
  'TPAP': 'Pr4NRuO4',
};

/// Molecules a formula read along can't give: those that need charges or
/// a radical, as CO or NO, Hill formulas of one compound only, as C₃H₈,
/// oxides whose two central atoms share an oxygen, and solvents and
/// reagents written by name. In the SMILES subset [_Fragment.parse] reads,
/// with a dot in an atom's brackets for a radical's electron.
const _molecules = {
  'CO': '[C-]#[O+]',
  'NO': '[N.]=O',
  'NO2': 'O=N[O.]',
  'ClO2': 'O=Cl[O.]',
  'N2O': '[N-]=[N+]=O',
  'CH2N2': 'C=[N+]=[N-]',
  'N2O3': 'O=N[N+]([O-])=O',
  'N2O4': '[O-][N+](=O)[N+]([O-])=O',
  'N2O5': '[O-][N+](=O)O[N+]([O-])=O',
  'O3': '[O-][O+]=O',
  'HNO3': 'O[N+]([O-])=O',
  'C3H8': 'CCC',
  'C6H6': 'C1=CC=CC=C1',
  'S8': 'S1SSSSSSS1',
  'P4': 'P12P3P1P23',
  // With its bridging hydrogens between the borons, as it's drawn.
  'B2H6': 'B1([H])([H])[H]B([H])([H])[H]1',
  'XeF2': 'F[Xe]F',
  'XeF4': 'F[Xe](F)(F)F',
  'XeF6': 'F[Xe](F)(F)(F)(F)F',
  'P2O5': 'O=P(=O)OP(=O)=O',
  'I2O5': 'O=I(=O)OI(=O)=O',
  'Cl2O7': 'O=Cl(=O)(=O)OCl(=O)(=O)=O',
  'V2O5': 'O=[V](=O)O[V](=O)=O',
  'Mn2O7': 'O=[Mn](=O)(=O)O[Mn](=O)(=O)=O',
  'Re2O7': 'O=[Re](=O)(=O)O[Re](=O)(=O)=O',
  ..._namedMolecules,
};
/// Where the atoms of cages go, which no layout of rings and chains draws:
/// P₄ as a triangle around its fourth atom, the tetrahedron seen from
/// above.
const _cageLayouts = {
  'P4': [(0.0, 0.0), (0.0, 1.5), (-1.299, -0.75), (1.299, -0.75)],
};

const _namedMolecules = {
  'THF': 'C1CCOC1',
  'DMF': 'CN(C)C=O',
  'DMSO': 'CS(C)=O',
  'DCM': 'ClCCl',
  'DCE': 'ClCCCl',
  'TFA': 'OC(=O)C(F)(F)F',
  'TFAA': 'FC(F)(F)C(=O)OC(=O)C(F)(F)F',
  'DIPEA': 'CCN(C(C)C)C(C)C',
  'TMEDA': 'CN(C)CCN(C)C',
  'DME': 'COCCOC',
  'MTBE': 'COC(C)(C)C',
  'TBHP': 'CC(C)(C)OO',
  'HMPA': 'CN(C)P(=O)(N(C)C)N(C)C',
  'DMAP': 'CN(C)C1=CC=NC=C1',
  'NMP': 'CN1CCCC1=O',
  'NMO': 'C[N+]1([O-])CCOCC1',
  'NBS': 'BrN1C(=O)CCC1=O',
  'NIS': 'IN1C(=O)CCC1=O',
  'mCPBA': 'OOC(=O)C1=CC(Cl)=CC=C1',
  'DDQ': 'N#CC1=C(C#N)C(=O)C(Cl)=C(Cl)C1=O',
  'DCC': 'C1CCCCC1N=C=NC1CCCCC1',
  'TEMPO': 'CC1(C)CCCC(C)(C)N1[O.]',
};
final _reagentsByLowerCase = {
  for (final name in [..._reagentFormulas.keys, ..._namedMolecules.keys])
    name.toLowerCase(): name,
};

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
  int? out, {
  bool whole = false,
  Set<(int, int)> ionic = const {},
}) {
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
    // No bond comes in to the first atom of a molecule of its own.
    final free = whole && atom == 0;
    final ions = [
      for (final id in next)
        if (ionic.contains((atom, id)) || ionic.contains((id, atom))) id,
    ];
    // An atom between a triple and a single bond, or two double bonds, is
    // straight, as the carbon of a nitrile or of CO₂.
    final bondOrders = orders.values.fold(0, (sum, order) => sum + order);
    final straight =
        ring == null &&
        (orders.length == 2 && bondOrders == 4 ||
            // With the bond a group's first atom has to the rest.
            orders.length == 1 && bondOrders == 3 && atom == 0 && !whole);
    final List<double> turns;
    if (straight) {
      turns = const [0, math.pi];
    } else if (ions.isNotEmpty && next.length >= (free ? 5 : 4)) {
      // The ions of a salt, laid out as if bonded, take no room from what
      // is bonded: that's spread evenly, as the chlorines of K₂PtCl₆, with
      // each ion in the widest gap left.
      next
        ..removeWhere(ions.contains)
        ..addAll(ions);
      final bonded = next.length - ions.length;
      turns = [
        for (var j = 0; j < bonded; j++)
          math.pi + 2 * math.pi * (j + (free ? 0 : 0.5)) / bonded,
      ];
      final taken = [if (!free) math.pi, ...turns];
      for (var j = 0; j < ions.length; j++) {
        final gap = _widestGap(taken);
        taken.add(gap);
        turns.add(gap);
      }
    } else {
      turns = switch (next.length) {
        0 => const <double>[],
        1 => [side * math.pi / 3],
        2 => [side * math.pi / 3, -side * math.pi / 3],
        3 => [0.0, math.pi / 2, -math.pi / 2],
        4 when free => [0.0, math.pi / 2, -math.pi / 2, math.pi],
        // More spread evenly, round the whole atom or beside the bond that
        // comes in, as the fluorines of SF₆ or of an SF₅ group.
        final n when free => [
          for (var j = 0; j < n; j++) 2 * math.pi * j / n,
        ],
        final n => [
          for (var j = 1; j <= n; j++) math.pi + 2 * math.pi * j / (n + 1),
        ],
      };
    }
    final at = positions[atom]!;
    for (final (j, child) in next.indexed) {
      final turn = direction + turns[j];
      positions[child] = _step(at, turn);
      place(child, turn, -side);
    }
  }

  place(0, 0, 1);
  return positions;
}

/// The middle of the widest gap between [angles], or 0 without any.
double _widestGap(List<double> angles) {
  if (angles.isEmpty) return 0;
  final sorted = [for (final angle in angles) angle % (2 * math.pi)]..sort();
  var widest = 0.0;
  var middle = 0.0;
  for (final (i, angle) in sorted.indexed) {
    final next = i + 1 < sorted.length
        ? sorted[i + 1]
        : sorted.first + 2 * math.pi;
    if (next - angle > widest) {
      widest = next - angle;
      middle = angle + widest / 2;
    }
  }
  return middle;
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

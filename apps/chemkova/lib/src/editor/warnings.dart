// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'atom_label.dart';
import 'layout_cache.dart';
import 'ring_template.dart';

/// A problem with one atom, or with a text, such as an R-group definition
/// nothing uses, explained for users who may be new to chemistry.
final class AtomWarning {
  const AtomWarning(
    int this.atomId,
    this.message, {
    this.bondIds = const [],
    this.link,
    this.aboutExports = false,
    this.lostInExports = false,
    this.unfinished = false,
    this.actions = const [],
  }) : textId = null;

  const AtomWarning.onText(
    int this.textId,
    this.message, {
    this.aboutExports = false,
  }) : atomId = null,
       bondIds = const [],
       link = null,
       lostInExports = false,
       unfinished = false,
       actions = const [];

  /// Null for a warning on a text.
  final int? atomId;
  final int? textId;
  final String message;

  /// Where users can read more, shown as a link after [message].
  final WarningLink? link;

  /// The wedges and hashes the warning is about, which are highlighted
  /// instead of the atom.
  final List<int> bondIds;

  /// Whether SMILES or molfile exports differ from the drawing because of
  /// it, such as free text written as its element, so Export As shows it.
  final bool aboutExports;

  /// Whether SMILES leaves out what it's about as well, as a wedge that
  /// marks no stereocentre, so Export As lists it beside the export
  /// warnings, though it's about the drawing.
  final bool lostInExports;

  /// Whether drawing on could settle it, such as a wedge at an atom with
  /// only two bonds, so the editor holds it while the structure is still
  /// being drawn (see `Editor.settleWarnings`).
  final bool unfinished;

  /// Buttons after [message] that settle it, such as Use My Fmoc.
  final List<WarningAction> actions;
}

/// What the user chooses for a custom group that a drawing carries a
/// definition of, which the library doesn't read as that drawing does.
enum GroupFix {
  /// Reads the label as the library does, forgetting the drawing's.
  useMine,

  /// Makes the drawing's the library's, in place of the user's own.
  replaceMine,

  /// Adds the drawing's to the library, for a label it doesn't know.
  addFromFile,

  /// Draws every atom with the label out as the drawing's group.
  drawOut,
}

/// A button after a warning's message: Choose… for a drawing's own
/// definition of the group [label], which shows both versions and the
/// choices, so they're seen without hovering, as on a tablet.
final class WarningAction {
  const WarningAction(this.title, this.label);

  final String title;
  final String label;
}

final class WarningLink {
  const WarningLink(this.label, this.url);

  final String label;
  final String url;
}

/// Brecher, "Graphical representation of stereochemical configuration (IUPAC
/// Recommendations 2006)", Pure Appl. Chem. 78, 1897–1970.
const iupacStereoDrawingLink = WarningLink(
  'IUPAC recommendation',
  'https://doi.org/10.1351/pac200678101897',
);

/// How much the panel below the canvas shows of the warnings. Whether it
/// shows them at all is a setting (`Settings.showWarnings`).
enum WarningDisplay {
  /// The first warning only, so problems stay visible without taking space.
  compact,
  full,
}

/// [defined] holds the labels a legend defines (see `readLegend`), which
/// settles that free text ChemKova doesn't know stands for something.
///
/// Kept for each molecule and found structure by structure, as finding
/// them takes the stereo analysis and the screen asks with every frame.
List<AtomWarning> findWarnings(
  Molecule molecule, {
  Set<String> defined = const {},
}) {
  final key = (defined.toList()..sort()).join('\n');
  final found = _warnings.of(
    molecule,
    key,
    () => List<AtomWarning>.unmodifiable(
      _joinedWarnings(molecule, defined, key),
    ),
  );
  assert(
    !checksKeptStructures ||
        _asked++ % 64 != 0 ||
        _sameWarnings(found, _allAtOnce(_findWarnings(molecule, defined))),
    'The warnings found structure by structure are not the molecule\'s',
  );
  return found;
}

var _asked = 0;

final _warnings = LayoutCache<Molecule, String, List<AtomWarning>>();

/// A structure's warnings: those of each atom, and those on whole rings.
typedef _Found = ({Map<int, List<AtomWarning>> atoms, List<AtomWarning> rings});

/// Kept for each structure, as nothing outside it changes them, and
/// dragging one makes a new molecule with every frame.
final _structureWarnings = StructureCache<String, _Found>(
  same: (kept, fresh) => _sameWarnings(_allAtOnce(kept), _allAtOnce(fresh)),
);

List<AtomWarning> _allAtOnce(_Found found) => [
  for (final warnings in found.atoms.values) ...warnings,
  ...found.rings,
];

/// Whether [a] and [b] hold the same warnings, in any order: the whole
/// molecule's rings come in the order of its bonds, and those found
/// structure by structure in the order of the structures' first atoms.
bool _sameWarnings(List<AtomWarning> a, List<AtomWarning> b) {
  if (a.length != b.length) return false;
  List<String> sorted(List<AtomWarning> warnings) => [
    for (final warning in warnings)
      '${warning.atomId}\n${warning.message}\n${warning.bondIds.join(',')}',
  ]..sort();
  final theirs = sorted(b);
  for (final (i, warning) in sorted(a).indexed) {
    if (warning != theirs[i]) return false;
  }
  return true;
}

/// The warnings of each structure of [molecule]: atom by atom, then the
/// rings, structure by structure.
List<AtomWarning> _joinedWarnings(
  Molecule molecule,
  Set<String> defined,
  String key,
) {
  final structures = <Object, _Found>{};
  for (final id in molecule.atoms.keys) {
    final structure = structureKey(molecule, id);
    structures[structure] ??= _structureWarnings.of(molecule, id, key, () {
      final atoms = {
        for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
          if (identical(structureKey(molecule, id), structure)) id: atom,
      };
      return _findWarnings(
        Molecule(
          atoms: atoms,
          bonds: {
            for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
              if (atoms.containsKey(bond.begin)) id: bond,
          },
        ),
        defined,
      );
    });
  }
  return [
    for (final id in molecule.atoms.keys)
      ...?structures[structureKey(molecule, id)]!.atoms[id],
    for (final found in structures.values) ...found.rings,
  ];
}

_Found _findWarnings(Molecule molecule, Set<String> defined) {
  // SMILES analyses the structure with groups such as Me as their atoms, so
  // the warnings must too: a drawn CH₃ and a Me label are then identical
  // neighbours, and Me and Et no longer are. Expanding keeps the ids of the
  // drawn atoms and bonds.
  final expanded = expandAbbreviations(molecule);
  final stereo = analyzeStereo(expanded);
  final depthOnly = _depthOnlyAtCentres(expanded, stereo);
  final chargeNeeded = chargesMissing(molecule);
  return (
    atoms: {
      for (final atomId in molecule.atoms.keys)
        atomId: [
          // It's a bond short until it has the charge, which its ring's
          // warning asks for already.
          if (_drawingGroupWarning(molecule, atomId) case final warning?)
            warning
          else if (!chargeNeeded.containsKey(atomId))
            ?_atomWarning(molecule, atomId, defined),
          if (stereo.ignoredCentres[atomId] case final problem?)
            _stereoWarning(resolveDrawnBonds(expanded), atomId, problem),
          if (depthOnly[atomId] case final bondIds?)
            _depthOnlyWarning(expanded, atomId, bondIds),
        ],
    },
    rings: [
      // On the whole ring, as its charge can go on any of its carbons.
      for (final ring in circledRings(molecule, missingCharges: true))
        if ([
              for (final id in ring)
                if (chargeNeeded.containsKey(id)) id,
            ]
            case [final first, ...final others])
          AtomWarning(
            first,
            _missingChargeMessage(others.isEmpty ? chargeNeeded[first]! : 0),
            bondIds: ringBonds(molecule, ring),
            aboutExports: true,
            unfinished: true,
          ),
    ],
  );
}

/// For a label the drawing carries its own definition of, which reads as
/// nothing until the user chooses (see `useDrawingGroups`), as the library
/// reads it as something else, or doesn't know it with the setting to add
/// groups from drawings off. Its Choose… shows the versions and choices.
AtomWarning? _drawingGroupWarning(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final alias = atom.alias;
  if (alias == null || atom.charge != 0) return null;
  final theirs = drawingGroupFor(alias);
  if (theirs == null) return null;
  final symbol = atom.element.symbol;
  final mine = findLibraryAbbreviation(alias);
  final whose = mine?.isDrawn ?? false ? 'your' : 'ChemKova\'s';
  return AtomWarning(
    atomId,
    mine == null
        ? '"$alias" is a custom group from another library, so SMILES and '
              'molfile exports write it as $symbol.'
        : '$alias in this drawing isn\'t $whose $alias, so it\'s read as '
              'neither, and SMILES and molfile exports write it as $symbol.',
    aboutExports: true,
    actions: [WarningAction('Choose…', theirs.label)],
  );
}

/// That molfiles write the bonds drawn only for depth as plain bonds: bold
/// and perspective bonds, and unwedged hashes in rings, or null without
/// any. For Export As only, as they're drawn on purpose.
AtomWarning? depthBondsMadePlain(Molecule molecule) {
  final resolved = resolveDrawnBonds(molecule);
  final bondIds = [
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      if (bond.stereo == BondStereo.bold ||
          bond.stereo == BondStereo.perspective ||
          bond.stereo == BondStereo.unwedgedHash &&
              resolved.bonds[id]?.stereo == BondStereo.none)
        id,
  ];
  if (bondIds.isEmpty) return null;
  final kinds = {
    for (final id in bondIds)
      switch (molecule.bonds[id]!.stereo) {
        BondStereo.bold => 'bold',
        BondStereo.perspective => 'perspective',
        _ => 'hashed',
      },
  }.toList()..sort((a, b) => _depthOrder.indexOf(a) - _depthOrder.indexOf(b));
  final one = bondIds.length == 1;
  return AtomWarning(
    molecule.bonds[bondIds.first]!.begin,
    'Molfiles write the ${_andList(kinds)} ${one ? 'bond' : 'bonds'} as '
        '${one ? 'a plain bond' : 'plain bonds'}, as they can\'t show depth.',
    bondIds: bondIds,
    aboutExports: true,
  );
}

const _depthOrder = ['bold', 'perspective', 'hashed'];

/// That SMILES and molfiles write only the solid lines of double and triple
/// bonds drawn with dashed lines, or null without any. It's for Export As
/// only, as the dashed lines are drawn on purpose.
AtomWarning? dashedLinesLeftOut(Molecule molecule) {
  final bondIds = [
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      if (bond.order.value > bond.solidLines) id,
  ];
  if (bondIds.isEmpty) return null;
  return AtomWarning(
    molecule.bonds[bondIds.first]!.begin,
    'SMILES and molfiles leave out the dashed lines of double and triple '
    'bonds, as they only hold whole bonds: a double bond with a dashed '
    'line is written as a single bond.',
    bondIds: bondIds,
    aboutExports: true,
  );
}

/// That SMILES and molfiles leave the partial bonds out, dashed or dotted,
/// which hold only covalent bonds, or null without any. It's for Export As
/// only, as the partial bonds are drawn on purpose.
AtomWarning? partialBondsLeftOut(Molecule molecule) {
  final bondIds = [
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      if (bond.order.isPartial) id,
  ];
  if (bondIds.isEmpty) return null;
  return AtomWarning(
    molecule.bonds[bondIds.first]!.begin,
    bondIds.length == 1
        ? 'The partial bond is left out of SMILES and molfiles, as they '
              'only hold covalent bonds.'
        : 'The partial bonds are left out of SMILES and molfiles, as they '
              'only hold covalent bonds.',
    bondIds: bondIds,
    aboutExports: true,
  );
}

/// The bold and perspective bonds outside rings at each atom that a wedge
/// in their place would make a stereocentre. They only show depth, so
/// they're most likely wedges chosen by mistake, as they look alike.
Map<int, List<int>> _depthOnlyAtCentres(
  Molecule molecule,
  MoleculeStereo stereo,
) {
  final found = <int, List<int>>{};
  for (final MapEntry(key: bondId, value: bond) in molecule.bonds.entries) {
    // A perspective bond widens from its begin, as a wedge does from the
    // stereocentre, and a bold bond could be meant from either end.
    final ends = switch (bond.stereo) {
      BondStereo.perspective => [bond.begin],
      BondStereo.bold => [bond.begin, bond.end],
      _ => const <int>[],
    };
    if (ends.isEmpty ||
        smallestRingThrough(molecule, bond.begin, bond.end) != null) {
      continue;
    }
    for (final atomId in ends) {
      if (stereo.centres.containsKey(atomId) ||
          stereo.ignoredCentres.containsKey(atomId)) {
        continue;
      }
      final wedge = Bond(
        atomId,
        bond.otherAtom(atomId),
        stereo: BondStereo.wedge,
      );
      final withWedge = analyzeStereo(molecule.replaceBond(bondId, wedge));
      if (withWedge.centres.containsKey(atomId)) {
        (found[atomId] ??= []).add(bondId);
      }
    }
  }
  return found;
}

AtomWarning _depthOnlyWarning(
  Molecule molecule,
  int atomId,
  List<int> bondIds,
) {
  final stereos = {for (final id in bondIds) molecule.bonds[id]!.stereo};
  final one = bondIds.length == 1;
  final kind = stereos.length == 2
      ? 'bold and perspective'
      : stereos.single == BondStereo.bold
      ? 'bold'
      : 'perspective';
  final symbol = molecule.atoms[atomId]!.element.symbol;
  return AtomWarning(
    atomId,
    'The $kind ${one ? 'bond' : 'bonds'} at $symbol only '
        '${one ? 'shows' : 'show'} depth, so SMILES has no stereochemistry '
        'there. To show which way a bond points, use a wedge or hash.',
    bondIds: bondIds,
    aboutExports: true,
  );
}

/// Wedges and hashes that mark no stereocentre, which SMILES leaves out,
/// as the drawing would otherwise claim a stereochemistry the export
/// doesn't have. [molecule] is read as stereo analysis reads it, so
/// unwedged hashes it could place are hashes from their stereocentre.
AtomWarning _stereoWarning(
  Molecule molecule,
  int atomId,
  StereoProblem problem,
) {
  final marks = [
    for (final bondId in molecule.bondIdsOf(atomId))
      if (molecule.bonds[bondId]! case final bond
          when bond.begin == atomId &&
              (bond.stereo == BondStereo.wedge ||
                  bond.stereo == BondStereo.hash ||
                  bond.stereo == BondStereo.unwedgedHash))
        bondId,
  ];
  final stereos = {for (final id in marks) molecule.bonds[id]!.stereo};
  final one = marks.length == 1;
  // "Wedges and hashes" for several kinds, so the message needn't list
  // each bond.
  final noun = stereos.length > 1
      ? 'wedges and hashes'
      : switch ((stereos.single, one)) {
          (BondStereo.hash, true) => 'hash',
          (BondStereo.hash, false) => 'hashes',
          (BondStereo.unwedgedHash, true) => 'hashed bond',
          (BondStereo.unwedgedHash, false) => 'hashed bonds',
          (_, true) => 'wedge',
          _ => 'wedges',
        };
  final symbol = molecule.atoms[atomId]!.element.symbol;
  final doesnt = one ? 'doesn\'t' : 'don\'t';
  final hint = problem == StereoProblem.notTetrahedral
      ? _turnAroundHint(molecule, marks)
      : '';
  final claim = switch (problem) {
    StereoProblem.wavyBond =>
      '${one ? 'contradicts' : 'contradict'} the wavy bond there, which says '
          'its arrangement is unknown.',
    StereoProblem.notTetrahedral =>
      '$doesnt mark a stereocentre: ${_notTetrahedral(molecule, atomId)}',
    StereoProblem.flat =>
      'can\'t be read: its bonds are drawn too close to a straight line '
          'to show which way they point.',
    StereoProblem.contradictoryMarks =>
      'contradict each other, as bonds alternate between front and back '
          'around a stereocentre. IUPAC recommends against drawing them like '
          'this.',
    StereoProblem.identicalNeighbours =>
      '$doesnt mark a stereocentre: two of its neighbouring groups are the '
          'same.',
    StereoProblem.ambiguousHash =>
      '$doesnt say which end is the stereocentre: a hashed bond without a '
          'narrow end only shows its stereocentre when its other end has at '
          'most one more neighbour, and here both ends have more. A hash, '
          'narrow at the stereocentre, says which end is meant.',
  };
  // Drawing on may make the atom a stereocentre: a third bond, a fourth
  // that takes its bonds out of line, or a group that tells its neighbours
  // apart. A wedge towards an atom with more bonds is drawn from the wrong
  // end instead.
  final bondCount = molecule.bondIdsOf(atomId).length;
  final unfinished = switch (problem) {
    StereoProblem.notTetrahedral => bondCount < 3 && hint.isEmpty,
    StereoProblem.flat => bondCount < 4,
    StereoProblem.identicalNeighbours => true,
    _ => false,
  };
  return AtomWarning(
    atomId,
    'The $noun at $symbol $claim SMILES leaves ${one ? 'it' : 'them'} '
        'out.$hint',
    bondIds: marks,
    link:
        problem == StereoProblem.contradictoryMarks ||
            problem == StereoProblem.ambiguousHash
        ? iupacStereoDrawingLink
        : null,
    lostInExports: true,
    unfinished: unfinished,
  );
}

/// Why [atomId] can't be a stereocentre, as a sentence.
String _notTetrahedral(Molecule molecule, int atomId) {
  final symbol = molecule.atoms[atomId]!.element.symbol;
  final bonds = [
    for (final id in molecule.bondIdsOf(atomId)) molecule.bonds[id]!,
  ];
  if (bonds.length < 3) {
    return '$symbol has only ${_bonds(bonds.length)}, and a stereocentre '
        'needs at least three.';
  }
  if (bonds.any((bond) => bond.order == BondOrder.triple)) {
    return '$symbol has a triple bond, so its bonds lie in a line.';
  }
  if (bonds.any((bond) => bond.order == BondOrder.double)) {
    return '$symbol has a double bond, so its bonds lie flat.';
  }
  final atom = molecule.atoms[atomId]!;
  if (atom.element.symbol == 'N' && atom.charge == 0) {
    return 'nitrogen turns inside out quickly, so its arrangement isn\'t '
        'fixed.';
  }
  return '$symbol can\'t be a stereocentre with these bonds.';
}

/// Users often draw a wedge from the wrong end, such as from a methyl
/// group towards the stereocentre.
String _turnAroundHint(Molecule molecule, List<int> marks) {
  if (marks.length != 1) return '';
  final bond = molecule.bonds[marks.single]!;
  if (molecule.bondIdsOf(bond.end).length < 3) return '';
  return ' The narrow end marks the stereocentre; click the '
      '${bond.stereo.name} to turn it around.';
}

AtomWarning? _atomWarning(
  Molecule molecule,
  int atomId,
  Set<String> defined,
) {
  final atom = molecule.atoms[atomId]!;
  final symbol = atom.element.symbol;
  final used = molecule.usedValence(atomId);
  if (isAttachmentPoint(atom)) {
    final bonds = molecule.bondOrderSum(atomId);
    if (bonds <= 1) return null;
    return AtomWarning(
      atomId,
      'The attachment point has ${_bonds(bonds)}, but marks where one bond '
          'leaves the fragment.',
    );
  }
  // Placeholders take any number of bonds; `legendWarnings` compares them
  // with their definitions' attachment points.
  if (placeholderOf(atom) case final placeholder?) {
    if (placeholder.kind != PlaceholderKind.unknown ||
        defined.contains(placeholder.label)) {
      return null;
    }
    return AtomWarning(
      atomId,
      '"${withCharge(placeholder.label, atom.charge)}" isn\'t an element or '
          'a group ChemKova knows, so SMILES and molfile exports write it '
          'as any atom, *. To make it one, draw it out, select it and '
          'choose Save as Group…, or say what it stands for with Add '
          'Definition in its popup.',
      aboutExports: true,
    );
  }
  if (atom.alias case final alias?) {
    final typed = withCharge(alias, atom.charge);
    // Several of a placeholder on one bond count each, as exports read
    // the group once they're drawn out.
    final count = molecule
        .bondIdsOf(atomId)
        .fold(
          0,
          (sum, id) =>
              sum + severalAt(molecule, molecule.bonds[id]!.otherAtom(atomId)),
        );
    // Anything else would be a placeholder or a drawing's own group.
    final group = findAbbreviation(alias, charge: atom.charge, bonds: count);
    if (group == null) return null;
    if (group.bonds == 0) {
      if (count == 0) return null;
      return AtomWarning(
        atomId,
        '$typed has ${_bonds(count)}, but is a molecule of its own, which '
            'forms none.',
      );
    }
    final bonds = molecule.bondOrderSum(atomId);
    if (bonds > group.bonds) {
      return AtomWarning(
        atomId,
        '$typed has ${_bonds(bonds)}, but can form only '
            '${_bonds(group.bonds)}.',
      );
    }
    // A link in a chain, such as CO2, passes one bond on to its last atom,
    // which a double bond can't share.
    if (molecule
        .bondIdsOf(atomId)
        .any((id) => molecule.bonds[id]!.solidLines > 1)) {
      return AtomWarning(atomId, '$typed can only form single bonds.');
    }
    if (count < group.bonds) {
      final missing = group.bonds - count;
      return AtomWarning(
        atomId,
        '$typed has ${_bonds(count)}, but forms ${_bonds(group.bonds)}, '
            'so SMILES and molfile exports fill the missing '
            '${missing == 1 ? 'bond with a hydrogen' : 'bonds with hydrogens'}.',
        aboutExports: true,
        unfinished: true,
      );
    }
    return null;
  }
  final valences = typicalValences(atom.element, atom.charge);
  // A charge changes how many bonds an atom forms, so it's named, or the
  // limit would look wrong for the element.
  final subject = switch (atom.charge) {
    0 => symbol,
    1 => '$symbol with a positive charge',
    -1 => '$symbol with a negative charge',
    final charge =>
      '$symbol with a charge of ${charge.abs()}${charge > 0 ? '+' : '−'}',
  };
  // Radical electrons count towards the valence, but aren't bonds.
  final bonds = used - atom.radical.electrons;
  if (molecule.hasValenceProblem(atomId)) {
    return AtomWarning(
      atomId,
      '$subject has ${_uses(bonds, radical: atom.radical)}, but can form '
          'at most ${valences.last}.',
      // An N with four bonds is often drawn before its +, so it waits when
      // a charge would allow the bonds.
      unfinished: _chargeWouldAllow(atom.element, used),
    );
  }
  if (molecule.hasTooManyElectronPairs(atomId)) {
    final electrons = valenceElectronCount(atom.element, atom.charge);
    final uses = _uses(
      bonds,
      pairs: atom.electronPairs.length,
      radical: atom.radical,
    );
    return AtomWarning(
      atomId,
      '$subject has $uses, but only $electrons valence electrons for them.',
    );
  }
  if (molecule.hasUnfilledValence(atomId)) {
    return AtomWarning(
      atomId,
      '$subject has ${_uses(bonds, radical: atom.radical)}, but normally '
          'forms ${_listOf(valences)}.',
      unfinished: true,
    );
  }
  return null;
}

bool _chargeWouldAllow(ChemicalElement element, int used) => [
  for (var charge = -3; charge <= 3; charge++)
    if (charge != 0) maximumValence(element, charge),
].any((maximum) => maximum != null && used <= maximum);

/// For a circled ring that Hückel's rule only makes aromatic with [charge]
/// on one of its carbons, or with charges on several, for 0.
String _missingChargeMessage(int charge) {
  const kekule = 'Until then, SMILES writes it in Kekulé form.';
  if (charge == 0) {
    return 'The ring is drawn aromatic, but needs charges on its carbons '
        'for 4n + 2 π electrons by Hückel\'s rule. $kekule';
  }
  final sign = charge < 0 ? '−' : '+';
  return 'The ring is drawn aromatic, but needs a $sign on one of its '
      'carbons for 4n + 2 π electrons by Hückel\'s rule. $kekule';
}

/// As drawn, such as R¹ or R′, or free text as typed, for messages.
String placeholderName(Placeholder placeholder) {
  final digits = placeholder.number?.toString().split('');
  return switch (placeholder.kind) {
    PlaceholderKind.rGroup =>
      'R${digits?.map((d) => _superscriptDigits[int.parse(d)]).join() ?? ''}'
          '${'′' * placeholder.primes}',
    PlaceholderKind.halogen => 'X',
    PlaceholderKind.aryl => 'Ar',
    PlaceholderKind.metal => [
      if (placeholder.bracketed) '[',
      if (placeholder.ligands case final ligands?) 'L${_lowered(ligands)}',
      placeholder.symbol!,
      switch (placeholder.oxidationState) {
        null => '',
        final state when !placeholder.stateRaised => '($state)',
        final state when placeholder.stateInParentheses => _raised('($state)'),
        final state => _raised(state),
      },
      if (placeholder.bracketed) ']',
    ].join(),
    PlaceholderKind.ligand => 'L',
    PlaceholderKind.unknown => placeholder.label,
  };
}

const _superscriptDigits = '⁰¹²³⁴⁵⁶⁷⁸⁹';

/// [number] in superscript digits, as a mass number is written in a
/// message, as the ¹³ of ¹³C.
String superscriptDigits(int number) => [
  for (final digit in '$number'.split('')) _superscriptDigits[int.parse(digit)],
].join();

/// Oxidation states raised, with Roman numerals as modifier letters.
final _superscripts = {
  for (final (i, digit) in _superscriptDigits.split('').indexed) '$i': digit,
  'I': 'ᴵ',
  'V': 'ⱽ',
  'X': 'ˣ',
  '(': '⁽',
  ')': '⁾',
};

String _raised(String text) =>
    [for (final c in text.split('')) _superscripts[c] ?? c].join();

/// How many ligands, as in the ₙ₋₁ of Lₙ₋₁Pd.
final _subscripts = {
  for (final (i, digit) in '₀₁₂₃₄₅₆₇₈₉'.split('').indexed) '$i': digit,
  'n': 'ₙ',
  'm': 'ₘ',
  'x': 'ₓ',
  '-': '₋',
  '−': '₋',
  '+': '₊',
  '(': '₍',
  ')': '₎',
};

String _lowered(String text) =>
    [for (final c in text.split('')) _subscripts[c] ?? c].join();

String _bonds(int count) => count == 1 ? '1 bond' : '$count bonds';

/// What an atom's valence electrons are in use for, such as "1 bond, 3
/// electron pairs and a radical electron".
String _uses(int bonds, {int pairs = 0, Radical radical = Radical.none}) =>
    _andList([
      _bonds(bonds),
      if (pairs > 0) pairs == 1 ? '1 electron pair' : '$pairs electron pairs',
      if (radical != Radical.none)
        radical.electrons == 1
            ? 'a radical electron'
            : '${radical.electrons} radical electrons',
    ]);

String _andList(List<String> words) => words.length == 1
    ? words.single
    : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';

String _listOf(List<int> numbers) => numbers.length == 1
    ? '${numbers.single}'
    : '${numbers.sublist(0, numbers.length - 1).join(', ')} or ${numbers.last}';

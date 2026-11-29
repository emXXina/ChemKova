// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'atom_label.dart';

/// A problem with one atom, explained for users who may be new to chemistry.
final class AtomWarning {
  const AtomWarning(
    this.atomId,
    this.message, {
    this.bondIds = const [],
    this.link,
    this.aboutExports = false,
  });

  final int atomId;
  final String message;

  /// Where users can read more, shown as a link after [message].
  final WarningLink? link;

  /// The wedges and hashes the warning is about, which are highlighted
  /// instead of the atom.
  final List<int> bondIds;

  /// Whether SMILES or molfile exports differ from the drawing because of
  /// it, such as free text written as its element, so Export As shows it.
  final bool aboutExports;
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

/// How much the panel below the canvas shows of the warnings.
enum WarningDisplay {
  /// The first warning only, so problems stay visible without taking space.
  compact,
  full,

  /// No explanations or highlights, only a reminder that they're off.
  off,
}

List<AtomWarning> findWarnings(Molecule molecule) {
  // SMILES analyses the structure with groups such as Me as their atoms, so
  // the warnings must too: a drawn CH₃ and a Me label are then identical
  // neighbours, and Me and Et no longer are. Expanding keeps the ids of the
  // drawn atoms and bonds.
  final expanded = expandAbbreviations(molecule);
  final ignoredCentres = analyzeStereo(expanded).ignoredCentres;
  return [
    for (final atomId in molecule.atoms.keys) ...[
      if (_message(molecule, atomId) case (final message, :final aboutExports)?)
        AtomWarning(atomId, message, aboutExports: aboutExports),
      if (ignoredCentres[atomId] case final problem?)
        _stereoWarning(expanded, atomId, problem),
    ],
  ];
}

/// Wedges and hashes that SMILES leaves out, because the drawing would
/// otherwise claim a stereochemistry the export doesn't have.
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
                  bond.stereo == BondStereo.hash))
        bondId,
  ];
  final stereos = {for (final id in marks) molecule.bonds[id]!.stereo};
  final one = marks.length == 1;
  // "Wedges and hashes" for both, so the message needn't list each bond.
  final noun = stereos.length == 2
      ? 'wedges and hashes'
      : switch ((stereos.single, one)) {
          (BondStereo.hash, true) => 'hash',
          (BondStereo.hash, false) => 'hashes',
          (_, true) => 'wedge',
          _ => 'wedges',
        };
  final symbol = molecule.atoms[atomId]!.element.symbol;
  final reason = switch (problem) {
    StereoProblem.wavyBond =>
      'a wavy bond there says its arrangement is '
          'unknown.',
    StereoProblem.notTetrahedral =>
      '${_notTetrahedral(molecule, atomId)}${_turnAroundHint(molecule, marks)}',
    StereoProblem.flat =>
      'its bonds are drawn too close to a straight line '
          'to show which way they point.',
    StereoProblem.contradictoryMarks =>
      'they contradict each other, as '
          'bonds alternate between front and back around a stereocentre. '
          'IUPAC recommends against drawing them like this.',
    StereoProblem.identicalNeighbours =>
      'two of its neighbouring groups are '
          'the same, so it isn\'t a stereocentre.',
  };
  return AtomWarning(
    atomId,
    'SMILES leaves out the $noun at $symbol: $reason',
    bondIds: marks,
    link: problem == StereoProblem.contradictoryMarks
        ? iupacStereoDrawingLink
        : null,
    aboutExports: true,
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

(String, {bool aboutExports})? _message(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final symbol = atom.element.symbol;
  final used = molecule.usedValence(atomId);
  if (atom.alias case final alias?) {
    final typed = withCharge(alias, atom.charge);
    final group = findAbbreviation(alias, charge: atom.charge);
    if (group == null) {
      return (
        '"$typed" isn\'t an element or a group ChemKova knows, so '
            'SMILES and molfile exports write it as $symbol.',
        aboutExports: true,
      );
    }
    final bonds = molecule.bondOrderSum(atomId);
    if (bonds > group.bonds) {
      return (
        '$typed has ${_bonds(bonds)}, but can form only '
            '${_bonds(group.bonds)}.',
        aboutExports: false,
      );
    }
    // A link in a chain, such as CO2, passes one bond on to its last atom,
    // which a double bond can't share.
    final count = molecule.bondIdsOf(atomId).length;
    if (bonds > count) {
      return ('$typed can only form single bonds.', aboutExports: false);
    }
    if (count < group.bonds) {
      final missing = group.bonds - count;
      return (
        '$typed has ${_bonds(count)}, but forms ${_bonds(group.bonds)}, '
            'so SMILES and molfile exports fill the missing '
            '${missing == 1 ? 'bond with a hydrogen' : 'bonds with hydrogens'}.',
        aboutExports: true,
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
  if (molecule.hasValenceProblem(atomId)) {
    return (
      '$subject has ${_bonds(used)}, but can form at most ${valences.last}.',
      aboutExports: false,
    );
  }
  if (molecule.hasUnfilledValence(atomId)) {
    return (
      '$subject has ${_bonds(used)}, but normally forms '
          '${_listOf(valences)}.',
      aboutExports: false,
    );
  }
  return null;
}

String _bonds(int count) => count == 1 ? '1 bond' : '$count bonds';

String _listOf(List<int> numbers) => numbers.length == 1
    ? '${numbers.single}'
    : '${numbers.sublist(0, numbers.length - 1).join(', ')} or ${numbers.last}';

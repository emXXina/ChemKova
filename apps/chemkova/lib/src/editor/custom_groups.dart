// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'atom_label.dart';

/// Why [label] can't name a custom group, or null if it can. A label means
/// one thing everywhere, so one ChemKova reads already is refused: an
/// element, with or without hydrogens, a group in its table or a condensed
/// formula, a reading such as Ac, a placeholder, or one of [taken], the
/// labels of the user's other groups, compared ignoring case, as typing
/// ignores it too.
String? groupLabelProblem(String label, {Iterable<String> taken = const []}) {
  if (label.trim().isEmpty) return 'Give it a label.';
  if (label.contains(RegExp(r'\s'))) return 'A label can\'t hold spaces.';
  if (label.contains(RegExp(r'[+\-−]$'))) {
    return 'A label can\'t end with + or −, which type a charge.';
  }
  if (label == attachmentPointAlias) return '* marks an attachment point.';
  if (parseAtomLabel(label) != null) {
    return '$label is an element already.';
  }
  final capitalised = label[0].toUpperCase() + label.substring(1);
  if (findBuiltInAbbreviation(label)?.bonds == 0) {
    return 'ChemKova reads $label as a molecule already.';
  }
  if (ambiguousLabels.containsKey(capitalised) ||
      findBuiltInAbbreviation(label) != null ||
      builtInSpellingIgnoringCase(label) != null) {
    return 'ChemKova reads $label as a group already.';
  }
  if (placeholderSpellingIgnoringCase(label) != null) {
    return 'ChemKova reads $label as a placeholder already.';
  }
  final lower = label.toLowerCase();
  if (taken.any((other) => other.toLowerCase() == lower)) {
    return 'Another of your groups is called $label already.';
  }
  return null;
}

/// A file name for a group called [label], with the characters Windows
/// doesn't allow in names replaced, as labels may hold them.
String groupFileName(String label) {
  final name = label
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
      .replaceAll(RegExp(r'\.+$'), '');
  return name.isEmpty ? 'Group' : name;
}

/// The groups ChemKova knows that the panel's Groups tab offers, in
/// sections, as typed into a label. Spellings of the same group, such as
/// TBDMS beside TBS, are left out.
const builtInGroupSections = [
  (
    id: 'groups/carbon',
    title: 'Alkyl and Aryl',
    labels: ['Me', 'Et', 'iPr', 'tBu', 'Cy', 'Ph', 'Bn', 'Tol', 'Mes'],
  ),
  (
    id: 'groups/oxygen',
    title: 'Oxygen and Sulfur',
    labels: ['OH', 'OMe', 'OEt', 'OtBu', 'OPh', 'OBn', 'OAc', 'SH', 'SMe'],
  ),
  (
    id: 'groups/nitrogen',
    title: 'Nitrogen',
    labels: ['NH2', 'NHMe', 'NMe2', 'NEt2', 'NHAc', 'NO2', 'N3', 'CN'],
  ),
  (
    id: 'groups/carbonyl',
    title: 'Carbonyls',
    labels: [
      'CHO', 'COOH', 'CO2Me', 'CO2Et', 'CO2tBu', 'CO2Bn', 'COMe', //
      'COPh', 'CONH2', 'CONMe2',
    ],
  ),
  (
    id: 'groups/protecting',
    title: 'Protecting Groups',
    labels: [
      'Boc', 'Cbz', 'Alloc', 'Troc', 'Ac', 'Piv', 'Bz', 'PMB', 'Tr', //
      'MOM', 'SEM', 'THP', 'TMS', 'TES', 'TBS', 'TIPS', 'TBDPS',
    ],
  ),
  (
    id: 'groups/more',
    title: 'Sulfonyls and More',
    labels: [
      'Ts', 'Ms', 'Tf', 'Ns', 'OTs', 'OTf', 'SO2Me', 'SO3H', 'CF3', //
      'CCl3', 'Bpin', 'PPh2',
    ],
  ),
];

/// The id of the Groups tab's section of the user's own groups, for the
/// setting that keeps sections closed.
const customGroupsSection = 'groups/custom';

/// [label]'s group drawn out from an attachment point, to show what it
/// stands for, or null when the user's library doesn't read it as a group.
Document? groupPicture(String label) => _pictures.putIfAbsent(label, () {
  final group = findLibraryAbbreviation(label);
  return group == null ? null : Document(molecule: _drawnOut(group));
});

/// [group]'s atoms bonded to an attachment point.
Molecule _drawnOut(Abbreviation group) {
  final stub = Molecule(
    atoms: {
      0: Atom(ChemicalElement.parse('C'), alias: attachmentPointAlias),
      1: Atom(
        ChemicalElement.parse('C'),
        position: const Point2(1.5, 0),
        alias: group.name,
      ),
    },
    bonds: {0: const Bond(0, 1)},
  );
  return expandAbbreviation(stub, 1, as: group)!;
}

/// Whether [definition], which a drawing carries, stands for the same atoms
/// as [group], however either is drawn, so it changes nothing.
bool definesSame(GroupDefinition definition, Abbreviation group) {
  final mine = group.drawing ?? _drawnOut(group);
  return sameStructure(
    definition.drawing,
    definition.drawing.atoms.keys,
    mine,
    mine.atoms.keys,
  );
}

/// Drawn groups can change, so [useDrawnGroups]'s caller clears this.
final _pictures = <String, Document?>{};

/// Forgets the pictures of groups, for when the user's own change.
void forgetGroupPictures() => _pictures.clear();

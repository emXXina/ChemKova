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

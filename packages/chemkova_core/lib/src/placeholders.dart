// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'molecule.dart';

enum PlaceholderKind {
  /// R, R1 to R99, R', R'' and R''', for any substituent.
  rGroup,

  /// X, for a halogen, as in R–X.
  halogen,

  /// Ar, for an aryl group, as in Ar–B(OH)2.
  aryl,
}

/// A label that stands for a part of the structure left open, such as R¹,
/// rather than for atoms. It forms one bond.
final class Placeholder {
  const Placeholder._(this.kind, this.label, {this.number, this.primes = 0});

  final PlaceholderKind kind;

  /// As atom aliases hold it: "R1" for R¹ and "R'" for R′, so molfiles and
  /// other programs read it as typed.
  final String label;

  /// 1 for R¹, or null for R and R′.
  final int? number;

  /// 1 for R′, 2 for R″.
  final int primes;
}

final _rGroup = RegExp(r"^R(?:([1-9]\d?)|('{1,3}|′|″|‴))?$");

/// The placeholder [label] names, such as R, R1, R' or X, or null for any
/// other label. Primes may be typed as apostrophes or as ′ and ″.
Placeholder? findPlaceholder(String? label) {
  if (label == null) return null;
  if (label == 'X') return const Placeholder._(PlaceholderKind.halogen, 'X');
  if (label == 'Ar') return const Placeholder._(PlaceholderKind.aryl, 'Ar');
  final match = _rGroup.firstMatch(label);
  if (match == null) return null;
  final primes = switch (match[2]) {
    null => 0,
    '′' => 1,
    '″' => 2,
    '‴' => 3,
    final apostrophes => apostrophes.length,
  };
  return Placeholder._(
    PlaceholderKind.rGroup,
    'R${match[1] ?? ''}${"'" * primes}',
    number: match[1] == null ? null : int.parse(match[1]!),
    primes: primes,
  );
}

/// [text] as the placeholder's label, if it names one in any case, such as
/// "R1" for "r1", "X" for "x" or "Ar" for "ar".
String? placeholderSpellingIgnoringCase(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final capitalised = trimmed[0].toUpperCase() + trimmed.substring(1);
  return findPlaceholder(capitalised)?.label;
}

final _repeated = RegExp(r'^(.+)_([2-9]|[1-9]\d+)$');

/// The placeholder [label] names and how many of it, as in R_2 for two R
/// groups, written R₂, or R2_2 for two R² groups, written R₂² with the ²
/// over the ₂, or a count of 1 for a [findPlaceholder] label. Null for any
/// other label.
({Placeholder placeholder, int count})? findPlaceholders(String? label) {
  if (findPlaceholder(label) case final placeholder?) {
    return (placeholder: placeholder, count: 1);
  }
  final match = label == null ? null : _repeated.firstMatch(label);
  if (match == null) return null;
  final placeholder = findPlaceholder(match[1]);
  if (placeholder == null) return null;
  return (placeholder: placeholder, count: int.parse(match[2]!));
}

/// The placeholder an atom's alias names, if any, also when it names
/// several of it, as R_2 does.
Placeholder? placeholderOf(Atom atom) =>
    findPlaceholders(atom.alias)?.placeholder;

/// The alias of an attachment point, an atom that marks where a fragment,
/// such as an R group's definition, connects to the rest, as `*` does in
/// SMILES and molfiles. It's drawn as a wavy line across its bond's end.
const attachmentPointAlias = '*';

bool isAttachmentPoint(Atom atom) => atom.alias == attachmentPointAlias;

/// [atomIds] in the order attachment points count them: left to right,
/// then top to bottom. A fragment's first attachment point takes the
/// placeholder's first bond in this order, to its neighbour furthest left,
/// so a linker drawn the way it's used keeps its direction.
List<int> attachmentOrder(Molecule molecule, Iterable<int> atomIds) =>
    atomIds.toList()..sort((a, b) {
      final p = molecule.atoms[a]!.position;
      final q = molecule.atoms[b]!.position;
      if ((p.x - q.x).abs() > 1e-6) return p.x.compareTo(q.x);
      return q.y.compareTo(p.y);
    });

/// The atoms bonded to [atomId], in [attachmentOrder].
List<int> attachmentNeighbours(Molecule molecule, int atomId) =>
    attachmentOrder(molecule, [
      for (final bondId in molecule.bondIdsOf(atomId))
        molecule.bonds[bondId]!.otherAtom(atomId),
    ]);

/// How many bonds a placeholder or attachment point may form without a
/// warning: two for R and Ar, as in a linker –R– or an arylene –Ar–, and
/// one for X and attachment points.
int placeholderBonds(Atom atom) => switch (placeholderOf(atom)?.kind) {
  PlaceholderKind.rGroup || PlaceholderKind.aryl => 2,
  _ => 1,
};

/// The number each R group goes by in molfiles and SMILES, by atom id. R¹
/// keeps 1, and R, R′, R″ and R‴, in that order, take the lowest numbers no
/// numbered one uses, so different R groups never share one. Atoms with the
/// same label share it, as they stand for the same group.
Map<int, int> rGroupNumbers(Molecule molecule) {
  final byLabel = <String, int>{};
  final unnumbered = <Placeholder>[];
  for (final atom in molecule.atoms.values) {
    final placeholder = placeholderOf(atom);
    if (placeholder == null || placeholder.kind != PlaceholderKind.rGroup) {
      continue;
    }
    if (placeholder.number case final number?) {
      byLabel[placeholder.label] = number;
    } else if (!unnumbered.any((p) => p.label == placeholder.label)) {
      unnumbered.add(placeholder);
    }
  }
  unnumbered.sort((a, b) => a.primes - b.primes);
  var next = 1;
  for (final placeholder in unnumbered) {
    while (byLabel.containsValue(next)) {
      next++;
    }
    byLabel[placeholder.label] = next;
  }
  return {
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      id: ?byLabel[placeholderOf(atom)?.label],
  };
}

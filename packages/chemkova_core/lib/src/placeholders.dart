// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'abbreviations.dart';
import 'chemical_element.dart';
import 'molecule.dart';

enum PlaceholderKind {
  /// R, R¹ to R⁹⁹, R', R'' and R''', for any substituent.
  rGroup,

  /// X, for a halogen, as in R–X.
  halogen,

  /// Ar, for an aryl group, as in Ar–B(OH)2.
  aryl,

  /// A metal in square brackets, perhaps with its oxidation state raised,
  /// as in [Pd⁰] or [Pdᴵᴵ]: the metal with its ligands left out, as
  /// catalytic cycles draw it so its changes stand out. [M] is any metal.
  metal,

  /// Free text that's neither an element nor a group ChemKova knows, such
  /// as Pol, which stands for whatever the drawing defines it as.
  unknown,
}

/// A label that stands for a part of the structure left open, such as R¹,
/// rather than for atoms, with as many bonds as it's drawn with.
final class Placeholder {
  const Placeholder._(
    this.kind,
    this.label, {
    this.number,
    this.primes = 0,
    this.symbol,
    this.oxidationState,
  });

  final PlaceholderKind kind;

  /// As atom aliases hold it, typed as it's drawn: "R^1" for R¹, "R^12"
  /// for R¹², and "R'" for R′. Molfiles spell R¹ as R1 instead, which
  /// [toMolfileSpelling] and [fromMolfileSpelling] translate.
  final String label;

  /// 1 for R¹, or null for R and R′.
  final int? number;

  /// 1 for R′, 2 for R″.
  final int primes;

  /// Pd for [Pdᴵᴵ], or M for any metal.
  final String? symbol;

  /// 0 for [Pd⁰] and II for [Pdᴵᴵ], as written, or null for [Pd].
  final String? oxidationState;
}

/// The ^ raises one digit or letter, or what's in braces, as labels read
/// it, so [Pd^II] would raise only the first I.
final _metal = RegExp(
  r'^\[(M|[A-Z][a-z]?)(?:\^(?:\{(0|[1-8]|[IVX]+)\}|(\d|[IVX])))?\]$',
);

/// Elements that aren't metals, which brackets don't make one, as in [O]
/// for an oxidant.
final _nonmetals = {
  ...'H He B C N O F Ne Si P S Cl Ar As Se Br Kr Te I Xe At Rn'.split(' '),
};

Placeholder? _findMetal(String label) {
  final match = _metal.firstMatch(label);
  if (match == null) return null;
  final symbol = match[1]!;
  if (symbol != 'M' &&
      (ChemicalElement.tryParse(symbol) == null ||
          _nonmetals.contains(symbol))) {
    return null;
  }
  final state = match[2] ?? match[3];
  return Placeholder._(
    PlaceholderKind.metal,
    '[$symbol${switch (state) {
      null => '',
      _ when state.length == 1 => '^$state',
      _ => '^{$state}',
    }}]',
    symbol: symbol,
    oxidationState: state,
  );
}

/// The ^ raises the digits after it, or what's in braces, as labels read
/// it, so R^12 is R¹².
final _rGroup = RegExp(
  r"^R(?:\^(?:([1-9]\d?)|\{([1-9]\d?)\})|('{1,3}|′|″|‴))?$",
);

/// The placeholder [label] names, such as R, R^1, R', X or [Pd^{II}], or
/// null for any other label, R1 among them, which is R with a count of 1.
/// Primes may be typed as apostrophes or as ′ and ″.
Placeholder? findPlaceholder(String? label) {
  if (label == null) return null;
  if (label == 'X') return const Placeholder._(PlaceholderKind.halogen, 'X');
  if (label == 'Ar') return const Placeholder._(PlaceholderKind.aryl, 'Ar');
  if (_findMetal(label) case final metal?) return metal;
  final match = _rGroup.firstMatch(label);
  if (match == null) return null;
  final primes = switch (match[3]) {
    null => 0,
    '′' => 1,
    '″' => 2,
    '‴' => 3,
    final apostrophes => apostrophes.length,
  };
  final number = match[1] ?? match[2];
  return Placeholder._(
    PlaceholderKind.rGroup,
    'R${number == null ? '' : '^$number'}${"'" * primes}',
    number: number == null ? null : int.parse(number),
    primes: primes,
  );
}

/// The placeholder [label] names: R, X or Ar as [findPlaceholder] reads
/// them, or otherwise free text ChemKova doesn't know.
Placeholder placeholderNamed(String label) =>
    findPlaceholder(label) ?? Placeholder._(PlaceholderKind.unknown, label);

final _molfileRGroup = RegExp(r'^R([1-9]\d?)(_\d+)?$');
final _numberedRGroup = RegExp(r'^R\^(?:(\d+)|\{(\d+)\})(_\d+)?$');

/// [alias] as ChemKova spells it, from the spelling molfiles use, where R1
/// is R¹ rather than R with a count of 1, and two R¹ groups are R1_2, as
/// ChemKova wrote them before `.chemkova` format version 9. Other aliases
/// stay as they are.
String fromMolfileSpelling(String alias) {
  final match = _molfileRGroup.firstMatch(alias);
  if (match == null) return alias;
  return 'R^${match[1]}${match[2] ?? ''}';
}

/// [alias] in the spelling molfiles use, R1 for R¹, the other way round
/// from [fromMolfileSpelling].
String toMolfileSpelling(String alias) {
  final match = _numberedRGroup.firstMatch(alias);
  if (match == null) return alias;
  return 'R${match[1] ?? match[2]}${match[3] ?? ''}';
}

final _repeated = RegExp(r'^(.+)_([2-9]|[1-9]\d+)$');

/// The placeholder [label] names and how many of it, as in R_2 for two R
/// groups, written R₂, or R^2_2 for two R² groups, written R₂² with the ²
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

/// The placeholder an atom labelled [alias] with [charge] stands for, and
/// how many of it: R, X or Ar as [findPlaceholders] reads them, or free
/// text that's no group ChemKova knows with that charge, such as Pol or
/// Pol⁺, which is left open just as they are. Null for no alias, known
/// groups, attachment points, and labels a drawing defines its own way,
/// which wait for the user's choice (see [useDrawingGroups]). Labels never
/// hold a lone element, which typing reads as the element.
({Placeholder placeholder, int count})? findAliasPlaceholders(
  String? alias, {
  int charge = 0,
}) {
  if (alias == null || alias == attachmentPointAlias) return null;
  if (findPlaceholders(alias) case final found?) return found;
  if (findAbbreviation(alias, charge: charge) != null ||
      charge == 0 && drawingGroupFor(alias) != null) {
    return null;
  }
  return (placeholder: Placeholder._(PlaceholderKind.unknown, alias), count: 1);
}

/// The placeholder an atom stands for, if any (see
/// [findAliasPlaceholders]), also when it names several of it, as R_2
/// does.
Placeholder? placeholderOf(Atom atom) =>
    findAliasPlaceholders(atom.alias, charge: atom.charge)?.placeholder;

/// The labels of the placeholders [atom] stands for or holds: its own, as
/// for R^1, or those of the group its label names, as the R of OR or the
/// R^1 and R^2 of NR^1R^2.
Set<String> placeholderLabelsIn(Atom atom) {
  if (placeholderOf(atom) case final placeholder?) return {placeholder.label};
  final alias = atom.alias;
  if (alias == null) return const {};
  return {
    for (final part
        in findAbbreviation(alias, charge: atom.charge)?.atoms.atoms.values ??
            const <Atom>[])
      ?findPlaceholder(part.alias)?.label,
  };
}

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

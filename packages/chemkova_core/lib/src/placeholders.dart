// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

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

  /// A metal with its ligands left out or written as L, as catalytic
  /// cycles draw it so its changes stand out: in square brackets, as in
  /// [Pd⁰] or [Pdᴵᴵ], or after its ligands, as in LₙPd⁽⁰⁾ or L₂Pd(II), or
  /// with its oxidation state, as in Pd(0). [M] is any metal.
  metal,

  /// L, for a ligand, as in the L a catalyst gives off.
  ligand,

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
    this.bracketed = false,
    this.ligands,
    this.stateRaised = true,
    this.stateInParentheses = false,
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

  /// Whether a metal is written in square brackets, as in [Pd⁰].
  final bool bracketed;

  /// How many ligands L stand before a metal, as written below the line:
  /// "n" for LₙPd, "n-1" for Lₙ₋₁Pd, "2" for L₂Pd, or "" for LPd; null
  /// without ligands.
  final String? ligands;

  /// Whether the [oxidationState] is raised, as in Pd⁰, rather than on the
  /// line, as in Pd(0), and whether it's in parentheses, as in both Pd⁽⁰⁾
  /// and Pd(0).
  final bool stateRaised;
  final bool stateInParentheses;

  /// The element a metal names, as the Pd of LₙPd⁰, or null for [M] and
  /// other placeholders. Only its ligands are left open, so SMILES,
  /// molfiles and formulas write the metal as that element, without
  /// hydrogens, and leave the ligands out.
  ChemicalElement? get element => kind == PlaceholderKind.metal
      ? ChemicalElement.tryParse(symbol!)
      : null;

  /// The ligands as a label of their own, L_n or L_2, as formulas list
  /// them beside a metal's element, or null without ligands.
  String? get ligandLabel => switch (ligands) {
    null => null,
    '' => 'L',
    final count when count.length == 1 => 'L_$count',
    final count => 'L_{$count}',
  };
}

const _state = '0|[1-8]|[IVX]+';

/// A metal, perhaps in brackets, after its ligands and with its oxidation
/// state. The ^ raises the digits after it, one letter, or what's in
/// braces, as labels read it, so Pd^II would raise only the first I.
final _metal = RegExp(
  r'^(\[)?'
  r'(?:(L)(?:_(?:([0-9nmx]+)|\{([0-9nmx()+\-− ]{1,8})\})|([0-9]+|n))?'
  r'(?=[A-Z]))?'
  r'(M|[A-Z][a-z]?)'
  '(?:\\^(?:\\{\\(($_state)\\)\\}|\\{($_state)\\}|(0|[1-8]|[IV]))'
  '|\\(($_state)\\))?'
  r'(\])?$',
);

/// Elements that aren't metals, which brackets don't make one, as in [O]
/// for an oxidant.
final _nonmetals = {
  ...'H He B C N O F Ne Si P S Cl Ar As Se Br Kr Te I Xe At Rn'.split(' '),
};

/// A metal as [_metal] reads it, with its label spelled one way for each
/// way it's drawn: L_n or L_{n-1} for the ligands, ^{(0)}, ^{II} or ^0 for
/// a raised oxidation state, and (II) for one on the line. Without
/// brackets, ligands or an oxidation state, it's the element.
Placeholder? _findMetal(String label) {
  final match = _metal.firstMatch(label);
  if (match == null) return null;
  final bracketed = match[1] != null;
  if (bracketed != (match[11] != null)) return null;
  final symbol = match[6]!;
  if (symbol != 'M' &&
      (ChemicalElement.tryParse(symbol) == null ||
          _nonmetals.contains(symbol))) {
    return null;
  }
  final ligands = match[2] == null
      ? null
      : match[3] ?? match[4] ?? match[5] ?? '';
  final state = match[7] ?? match[8] ?? match[9] ?? match[10];
  if (!bracketed && ligands == null && state == null) return null;
  final raised = match[10] == null;
  final written = [
    if (bracketed) '[',
    if (ligands != null)
      'L${switch (ligands) {
        '' => '',
        _ when ligands.length == 1 => '_$ligands',
        _ => '_{$ligands}',
      }}',
    symbol,
    switch (state) {
      null => '',
      _ when !raised => '($state)',
      _ when match[7] != null => '^{($state)}',
      _ when state.length == 1 => '^$state',
      _ => '^{$state}',
    },
    if (bracketed) ']',
  ].join();
  return Placeholder._(
    PlaceholderKind.metal,
    written,
    symbol: symbol,
    oxidationState: state,
    bracketed: bracketed,
    ligands: ligands,
    stateRaised: raised,
    stateInParentheses: match[7] != null || match[10] != null,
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
  if (label == 'L') return const Placeholder._(PlaceholderKind.ligand, 'L');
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
  if (number != null && writtenNumber(number) == null) return null;
  return Placeholder._(
    PlaceholderKind.rGroup,
    'R${number == null ? '' : '^$number'}${"'" * primes}',
    number: number == null ? null : writtenNumber(number),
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
  final count = writtenNumber(match[2]!);
  return count == null ? null : (placeholder: placeholder, count: count);
}

/// How many of a placeholder [alias] names, as 2 for R_2, or 1 for any
/// other label and for none.
int placeholderCount(String? alias) {
  if (alias == null || alias.isEmpty) return 1;
  final last = alias.codeUnitAt(alias.length - 1);
  // Only a label ending in a digit can hold a count, and this is asked
  // for every bond of every atom.
  if (last < 0x30 || last > 0x39) return 1;
  return findPlaceholders(alias)?.count ?? 1;
}

/// How many of a placeholder the atom [atomId] stands for at the end of
/// its one bond, as 2 for R_2, each with a bond of its own to the atom it's
/// drawn on, as in NR₂: that atom's valence counts them all
/// ([Molecule.bondOrderSum]), and [drawOutSeveral] draws them. 1 for any
/// other atom, and for several of one without a bond or with more than
/// one, where it's open which bond they'd share, and for more than
/// [mostSeveral].
int severalAt(Molecule molecule, int atomId) {
  if (molecule.bondIdsOf(atomId).length != 1) return 1;
  final count = placeholderCount(molecule.atoms[atomId]!.alias);
  return count > mostSeveral ? 1 : count;
}

/// The most of a placeholder one bond stands for ([severalAt]). No atom
/// takes more substituents, and R_9999 drawn out for every warning and
/// export would take minutes, so more count once, as free text does.
const mostSeveral = 20;

/// Where the [count] atoms go that [atomId], at the end of one bond,
/// stands for, each as far from its neighbour as [atomId] is: they share
/// the room between the bonds beside that bond evenly, so two at a chain's
/// end lie 120° from the chain and from each other, or lie either side of
/// the bond at an atom with no other, 120° apart for two.
List<Point2> severalPlaces(Molecule molecule, int atomId, int count) {
  final bond = molecule.bonds[molecule.bondIdsOf(atomId).single]!;
  final centreId = bond.otherAtom(atomId);
  final centre = molecule.atoms[centreId]!.position;
  final at = molecule.atoms[atomId]!.position;
  final length = math.sqrt(
    math.pow(at.x - centre.x, 2) + math.pow(at.y - centre.y, 2),
  );
  final angle = math.atan2(at.y - centre.y, at.x - centre.x);
  // The room on either side of the bond, up to the next bond there, or
  // half a turn each where the atom has no other.
  double? clockwise;
  double? counter;
  for (final bondId in molecule.bondIdsOf(centreId)) {
    final other = molecule.bonds[bondId]!.otherAtom(centreId);
    if (other == atomId) continue;
    final to = molecule.atoms[other]!.position;
    final turn =
        (math.atan2(to.y - centre.y, to.x - centre.x) - angle) % (2 * math.pi);
    // A bond drawn over this one leaves the room on both sides.
    if (turn < 1e-6 || 2 * math.pi - turn < 1e-6) continue;
    counter = math.min(counter ?? turn, turn);
    clockwise = math.min(clockwise ?? 2 * math.pi - turn, 2 * math.pi - turn);
  }
  final from = angle - (clockwise ?? math.pi);
  final room = (clockwise ?? math.pi) + (counter ?? math.pi);
  return [
    for (var i = 1; i <= count; i++)
      Point2(
        centre.x + length * math.cos(from + room * i / (count + 1)),
        centre.y + length * math.sin(from + room * i / (count + 1)),
      ),
  ];
}

/// [molecule] with every atom that stands for several of a placeholder at
/// the end of one bond ([severalAt]) drawn as that many atoms, each
/// labelled as one of it on a bond of its own like the one they shared, as
/// two R for R_2, for exports and analyses that hold structures rather
/// than drawings. The first keeps the atom's charge, radical and electron
/// pairs, so the structure's charge stays what was drawn. Atoms in [except]
/// stay as they are. Returns [molecule] itself if there's none.
Molecule drawOutSeveral(Molecule molecule, {Set<int> except = const {}}) {
  var result = molecule;
  for (final id in molecule.atoms.keys) {
    if (except.contains(id)) continue;
    final count = severalAt(molecule, id);
    if (count == 1) continue;
    final atom = result.atoms[id]!;
    final label = findPlaceholders(atom.alias)!.placeholder.label;
    final bond = result.bonds[result.bondIdsOf(id).single]!;
    final centreId = bond.otherAtom(id);
    final places = severalPlaces(result, id, count);
    result = result.replaceAtom(
      id,
      Atom(
        atom.element,
        position: places.first,
        charge: atom.charge,
        isotope: atom.isotope,
        radical: atom.radical,
        explicitHydrogens: atom.explicitHydrogens,
        alias: label,
        chargeAngle: atom.chargeAngle,
        electronPairs: atom.electronPairs,
        radicalAngles: atom.radicalAngles,
        hydrogensFirst: atom.hydrogensFirst,
      ),
    );
    for (final place in places.skip(1)) {
      final (withAtom, added) = result.addAtom(
        Atom(
          atom.element,
          position: place,
          alias: label,
          hydrogensFirst: atom.hydrogensFirst,
        ),
      );
      result = withAtom.addBond(bond.between(centreId, added, from: id)).$1;
    }
  }
  return result;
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

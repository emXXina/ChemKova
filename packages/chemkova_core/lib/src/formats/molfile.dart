// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;

import '../abbreviations.dart';
import '../chemical_element.dart';
import '../drawn_bonds.dart';
import '../molecule.dart';
import '../placeholders.dart';

/// Throws a [FormatException] if the file is damaged or uses a feature this
/// reader can't represent, such as V3000, query atoms or 3D coordinates.
/// Refusing is safer than silently loading a different structure.
Molecule readMolfile(String text) {
  if (isRGroupFile(text)) {
    throw const FormatException(
      'This is an RGfile, a molfile with R-group definitions',
    );
  }
  return _readCtab(const LineSplitter().convert(text), 0).molecule;
}

/// Whether [text] is an RGfile, which [readRGroupFile] reads, rather than a
/// plain molfile. Both use the .mol extension, as ChemDraw saves them.
bool isRGroupFile(String text) => text.trimLeft().startsWith(r'$MDL');

/// A fragment an R group stands for, from an RGfile, with its attachment
/// points as atoms of their own, `*` as ChemKova draws them, the first
/// where the R group's first bond goes.
final class RGroupFragment {
  RGroupFragment(this.molecule, List<int> attachmentPoints)
    : attachmentPoints = List.unmodifiable(attachmentPoints);

  final Molecule molecule;
  final List<int> attachmentPoints;
}

/// What [readRGroupFile] reads: the structure, and the fragments each of
/// its R groups stands for, by the R group's label, such as R1, or X or Ar
/// where an alias says so.
final class RGroupFile {
  RGroupFile(this.molecule, Map<String, List<RGroupFragment>> definitions)
    : definitions = Map.unmodifiable(definitions);

  final Molecule molecule;
  final Map<String, List<RGroupFragment>> definitions;
}

/// Reads an RGfile, as [writeRGroupFile] and ChemDraw write them. Its
/// R-group logic (`M  LOG`), which says how often an R group occurs, and
/// `M  AAL`, which ChemKova reads from where the bonds are drawn instead,
/// are left out, as they don't change what's drawn. Throws a
/// [FormatException] as [readMolfile] does, or if the blocks are out of
/// order.
RGroupFile readRGroupFile(String text) {
  final lines = const LineSplitter().convert(text);
  var i = lines.indexWhere((line) => line.trim().isNotEmpty);
  void expect(String tag) {
    if (i < 0 || i >= lines.length || !lines[i].startsWith(tag)) {
      throw FormatException('Line ${i + 1}: expected "$tag" in the RGfile');
    }
    i++;
  }

  // A molfile's three header lines go before the block, left empty.
  _Ctab ctab({bool contract = true}) {
    expect(r'$CTAB');
    final start = i;
    while (i < lines.length && !lines[i].startsWith(r'$END CTAB')) {
      i++;
    }
    final block = ['', '', '', ...lines.sublist(start, i)];
    expect(r'$END CTAB');
    return _readCtab(
      block,
      start - 3,
      inRGroupFile: true,
      contract: contract,
    );
  }

  expect(r'$MDL');
  expect(r'$MOL');
  expect(r'$HDR');
  i += 3;
  expect(r'$END HDR');
  final structure = ctab();
  final labelOf = <int, String>{};
  for (final MapEntry(key: id, value: number) in structure.rGroups.entries) {
    labelOf.putIfAbsent(
      number,
      () {
        final alias = structure.molecule.atoms[id]?.alias;
        return findPlaceholders(alias)?.placeholder.label ??
            alias ??
            'R$number';
      },
    );
  }
  final definitions = <String, List<RGroupFragment>>{};
  while (i < lines.length && lines[i].startsWith(r'$RGP')) {
    i++;
    final number = _intField(
      i < lines.length ? lines[i] : '',
      0,
      4,
      lineNumber: i + 1,
    );
    i++;
    final fragments = definitions[labelOf[number] ?? 'R$number'] ??= [];
    while (i < lines.length && lines[i].startsWith(r'$CTAB')) {
      // Groups contract once their attachment points are back, which bond
      // them to the rest, as a molfile's superatoms are bonded.
      final member = ctab(contract: false);
      final fragment = _withAttachmentPoints(member.molecule, member.attached);
      var molecule = fragment.molecule;
      for (final (:label, :atomIds) in member.superatoms) {
        molecule = contractSuperatom(molecule, atomIds, label) ?? molecule;
      }
      fragments.add(RGroupFragment(molecule, fragment.attachmentPoints));
    }
    expect(r'$END RGP');
  }
  expect(r'$END MOL');
  return RGroupFile(structure.molecule, {
    for (final MapEntry(key: label, value: fragments) in definitions.entries)
      if (fragments.isNotEmpty) label: fragments,
  });
}

/// [member] with an attachment point bonded to each atom `M  APO` marks,
/// pointing away from its other bonds: one for 1 or 2, and two for 3.
RGroupFragment _withAttachmentPoints(Molecule member, Map<int, int> attached) {
  if (attached.isEmpty) {
    throw const FormatException(
      'An R-group fragment in the RGfile has no attachment point',
    );
  }
  var molecule = member;
  final points = <int, int>{};
  for (final MapEntry(key: id, value: value) in attached.entries) {
    final atom = member.atoms[id]!;
    var awayX = 0.0;
    var awayY = 0.0;
    for (final bondId in member.bondIdsOf(id)) {
      final other = member.atoms[member.bonds[bondId]!.otherAtom(id)]!;
      final dx = atom.position.x - other.position.x;
      final dy = atom.position.y - other.position.y;
      final length = math.sqrt(dx * dx + dy * dy);
      if (length == 0) continue;
      awayX += dx / length;
      awayY += dy / length;
    }
    final away = awayX.abs() + awayY.abs() < 1e-6
        ? (member.bondIdsOf(id).isEmpty ? math.pi : math.pi / 2)
        : math.atan2(awayY, awayX);
    final orders = [
      for (final order in [1, 2])
        if (value & order != 0) order,
    ];
    for (final (i, order) in orders.indexed) {
      final angle = orders.length == 1
          ? away
          : away + (i == 0 ? math.pi / 3 : -math.pi / 3);
      final (added, pointId) = molecule.addAtom(
        Atom(
          ChemicalElement.parse('C'),
          alias: attachmentPointAlias,
          position: Point2(
            atom.position.x + _bondLength * math.cos(angle),
            atom.position.y + _bondLength * math.sin(angle),
          ),
        ),
      );
      molecule = added.addBond(Bond(id, pointId)).$1;
      points[order] = pointId;
    }
  }
  return RGroupFragment(molecule, [?points[1], ?points[2]]);
}

/// Bond length in molfile coordinates.
const _bondLength = 1.5;

/// A structure read from a `$CTAB` block, as [_readCtab] reads it.
typedef _Ctab = ({
  Molecule molecule,
  Map<int, int> attached,
  Map<int, int> rGroups,
  List<({String label, Set<int> atomIds})> superatoms,
});

/// Reads a molfile's structure from [lines], which start with its three
/// header lines, [offset] lines into the file, for line numbers in errors.
/// [inRGroupFile] also accepts what RGfiles add, and returns the atoms
/// `M  APO` marks and the R groups' numbers from `M  RGP`, by atom id.
/// Superatoms of known groups become labels, unless not [contract], which
/// returns them instead.
_Ctab _readCtab(
  List<String> lines,
  int offset, {
  bool inRGroupFile = false,
  bool contract = true,
}) {
  if (lines.length < 4) {
    throw const FormatException('Molfile is too short to contain a structure');
  }
  final counts = lines[3];
  if (counts.contains('V3000')) {
    throw const FormatException('V3000 molfiles are not supported yet');
  }
  final atomCount = _intField(counts, 0, 3, lineNumber: offset + 4);
  final bondCount = _intField(counts, 3, 3, lineNumber: offset + 4);
  if (atomCount < 0 || bondCount < 0) {
    throw FormatException(
      'Line ${offset + 4}: a molfile can\'t have fewer than no atoms or bonds',
    );
  }
  if (lines.length < 4 + atomCount + bondCount) {
    throw const FormatException('Molfile ends before all atoms and bonds');
  }

  final drafts = [
    for (var i = 0; i < atomCount; i++) _readAtom(lines[4 + i], offset + 5 + i),
  ];

  final bonds = <int, Bond>{};
  for (var i = 0; i < bondCount; i++) {
    bonds[i] = _readBond(
      lines[4 + atomCount + i],
      offset + 5 + atomCount + i,
      atomCount,
    );
  }

  final (:aliases, :superatoms, :attached) = _readProperties(
    lines,
    4 + atomCount + bondCount,
    drafts,
    offset: offset,
    inRGroupFile: inRGroupFile,
  );

  final bondOrderSums = List.filled(atomCount, 0);
  for (final bond in bonds.values) {
    bondOrderSums[bond.begin] += bond.order.value;
    bondOrderSums[bond.end] += bond.order.value;
  }

  Molecule molecule;
  try {
    molecule = Molecule(
      atoms: {
        for (var i = 0; i < atomCount; i++)
          i: drafts[i].build(bondOrderSums[i], aliases[i + 1]),
      },
      bonds: bonds,
    );
  } on ArgumentError catch (error) {
    throw FormatException('Invalid molfile structure: ${error.message}');
  }
  // Groups ChemKova knows become labels again; others keep their atoms,
  // which hold the structure.
  final groups = [
    for (final (:label, :atoms) in superatoms.values)
      if (label != null &&
          atoms.every((index) => index >= 1 && index <= atomCount))
        (label: label, atomIds: {for (final index in atoms) index - 1}),
  ];
  if (contract) {
    for (final (:label, :atomIds) in groups) {
      molecule = contractSuperatom(molecule, atomIds, label) ?? molecule;
    }
  }
  return (
    molecule: molecule,
    superatoms: contract ? const [] : groups,
    attached: {
      for (final MapEntry(key: index, value: value) in attached.entries)
        if (molecule.atoms.containsKey(index - 1)) index - 1: value,
    },
    rGroups: {
      for (final (i, draft) in drafts.indexed)
        if (draft.rGroup case final number? when molecule.atoms.containsKey(i))
          i: number,
    },
  );
}

/// [superatoms] are written as Sgroups of type SUP, so programs such as
/// ChemDraw show them as their labels, and the labels of other atoms as
/// atom aliases, which show the text.
/// R groups are written as R# atoms with their numbers in `M  RGP`, as
/// [rGroupNumbers] numbers them, X as the halogen query atom X, and Ar and
/// unknown free text as any atom, `*`, with an alias. Attachment points are
/// `*` without one.
///
/// Throws a [StateError] if the molecule doesn't fit the V2000 format, which
/// allows at most 999 atoms and 999 bonds.
String writeMolfile(
  Molecule molecule, {
  String name = '',
  List<Superatom> superatoms = const [],
}) {
  final output = StringBuffer();
  _writeHeader(output, name);
  _writeCtab(
    output,
    molecule,
    superatoms: superatoms,
    rGroups: rGroupNumbers(molecule),
  );
  return output.toString();
}

void _writeHeader(StringBuffer output, String name) => output
  ..writeln(name.split('\n').first)
  ..writeln('  ChemKova')
  ..writeln();

/// The definitions of R groups, as an RGfile writes them: the fragments
/// each R group stands for, by its label, such as R1 or Ar. Each fragment
/// marks where it connects with an attachment point, its one `*` atom.
typedef RGroupDefinitions = Map<String, List<Molecule>>;

/// An RGfile, a molfile with R-group definitions, as ChemDraw and ChemAxon
/// read it: [molecule] with each R group as an R# atom, followed by a block
/// for each defined one holding its fragments, their attachment points left
/// out and their atoms bonded to them marked in `M  APO`, as 1 and 2 in
/// [attachmentOrder], or 3 for an atom bonded to both. An R# atom with two
/// bonds has its neighbours in that order in `M  AAL`. Defined X, Ar and
/// unknown free text become R groups too, numbered after [rGroupNumbers]'
/// numbers, as RGfiles define nothing else; their aliases keep their
/// labels.
/// [superatoms] are written as [writeMolfile] writes them, in [molecule],
/// and [fragmentSuperatoms] in the fragments, by label and in the same
/// order, such as for a group written as a label, which [readRGroupFile]
/// reads back as that label.
///
/// Throws an [ArgumentError] if a fragment doesn't have one or two
/// attachment points, each with one bond, and a [StateError] as
/// [writeMolfile].
String writeRGroupFile(
  Molecule molecule,
  RGroupDefinitions definitions, {
  String name = '',
  List<Superatom> superatoms = const [],
  Map<String, List<List<Superatom>>> fragmentSuperatoms = const {},
}) {
  final rGroups = rGroupNumbers(molecule);
  final numberOf = <String, int>{
    for (final MapEntry(key: id, value: number) in rGroups.entries)
      placeholderOf(molecule.atoms[id]!)!.label: number,
  };
  for (final atom in molecule.atoms.values) {
    final label = placeholderOf(atom)?.label;
    if (label == null ||
        numberOf.containsKey(label) ||
        !definitions.containsKey(label)) {
      continue;
    }
    var next = 1;
    while (numberOf.containsValue(next)) {
      next++;
    }
    numberOf[label] = next;
  }
  final allRGroups = {
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      id: ?numberOf[placeholderOf(atom)?.label],
  };
  final output = StringBuffer()
    ..writeln(r'$MDL  REV  1')
    ..writeln(r'$MOL')
    ..writeln(r'$HDR');
  _writeHeader(output, name);
  output
    ..writeln(r'$END HDR')
    ..writeln(r'$CTAB');
  _writeCtab(
    output,
    molecule,
    superatoms: superatoms,
    rGroups: allRGroups,
    attachmentOrders: true,
  );
  output.writeln(r'$END CTAB');
  final defined = [
    for (final MapEntry(key: label, value: number) in numberOf.entries)
      if (definitions[label] case final fragments? when fragments.isNotEmpty)
        (number, fragments, fragmentSuperatoms[label] ?? const []),
  ]..sort((a, b) => a.$1 - b.$1);
  for (final (number, fragments, groups) in defined) {
    output
      ..writeln(r'$RGP')
      ..writeln(_pad(number).padLeft(4));
    for (final (i, fragment) in fragments.indexed) {
      final (member, attached) = _withoutAttachmentPoints(fragment);
      output.writeln(r'$CTAB');
      _writeCtab(
        output,
        member,
        superatoms: i < groups.length ? groups[i] : const [],
        rGroups: rGroupNumbers(member),
        attached: attached,
      );
      output.writeln(r'$END CTAB');
    }
    output.writeln(r'$END RGP');
  }
  output.writeln(r'$END MOL');
  return output.toString();
}

/// [fragment] without its attachment points, and the `M  APO` value of
/// each atom that was bonded to them.
(Molecule, Map<int, int>) _withoutAttachmentPoints(Molecule fragment) {
  final points = attachmentOrder(fragment, [
    for (final MapEntry(key: id, value: atom) in fragment.atoms.entries)
      if (isAttachmentPoint(atom)) id,
  ]);
  if (points.isEmpty ||
      points.length > 2 ||
      points.any((point) => fragment.bondIdsOf(point).length != 1)) {
    throw ArgumentError.value(
      fragment,
      'fragment',
      'Needs one or two attachment points with one bond each',
    );
  }
  final attached = <int, int>{};
  var member = fragment;
  for (final (i, point) in points.indexed) {
    final bond = fragment.bonds[fragment.bondIdsOf(point).single]!;
    final atom = bond.otherAtom(point);
    attached[atom] = (attached[atom] ?? 0) | (1 << i);
    member = member.removeAtom(point);
  }
  return (member, attached);
}

/// The counts line, atoms, bonds and properties up to `M  END`. Atoms in
/// [rGroups] are written as R# atoms with those numbers, and
/// [attached] with their `M  APO` values, as a fragment's. With
/// [attachmentOrders], R# atoms with two bonds get an `M  AAL` line, as in
/// an RGfile's structure. Partial bonds
/// are left out and unwedged hashes resolved ([resolveDrawnBonds]).
void _writeCtab(
  StringBuffer output,
  Molecule drawn, {
  List<Superatom> superatoms = const [],
  required Map<int, int> rGroups,
  Map<int, int> attached = const {},
  bool attachmentOrders = false,
}) {
  final molecule = resolveDrawnBonds(drawn);
  final atomIds = molecule.atoms.keys.toList()..sort();
  final bondIds = molecule.bonds.keys.toList()..sort();
  if (atomIds.length > 999 || bondIds.length > 999) {
    throw StateError('V2000 molfiles allow at most 999 atoms and 999 bonds');
  }

  final indexOf = {for (var i = 0; i < atomIds.length; i++) atomIds[i]: i + 1};
  String symbolOf(int id) =>
      rGroups.containsKey(id) ? 'R#' : _symbol(molecule.atoms[id]!);
  output.writeln(
    '${_pad(atomIds.length)}${_pad(bondIds.length)}'
    '  0  0  0  0  0  0  0  0999 V2000',
  );

  for (final id in atomIds) {
    final atom = molecule.atoms[id]!;
    output
      ..write(_coordinate(atom.position.x))
      ..write(_coordinate(atom.position.y))
      ..write(_coordinate(0))
      ..write(' ${symbolOf(id).padRight(3)} 0  0  0  0  0')
      ..write(_pad(_valenceField(molecule, id)))
      ..writeln('  0  0  0  0  0  0');
  }

  for (final id in bondIds) {
    final bond = molecule.bonds[id]!;
    output.writeln(
      '${_pad(indexOf[bond.begin]!)}${_pad(indexOf[bond.end]!)}'
      '${_pad(bond.order.value)}${_pad(_stereoCode(bond.stereo))}'
      '  0  0  0',
    );
  }

  _writeProperty(output, 'CHG', [
    for (final id in atomIds)
      if (molecule.atoms[id]!.charge != 0)
        (indexOf[id]!, molecule.atoms[id]!.charge),
  ]);
  _writeProperty(output, 'RAD', [
    for (final id in atomIds)
      if (molecule.atoms[id]!.radical != Radical.none)
        (indexOf[id]!, _radicalCode(molecule.atoms[id]!.radical)),
  ]);
  _writeProperty(output, 'ISO', [
    for (final id in atomIds)
      if (molecule.atoms[id]!.isotope != null)
        (indexOf[id]!, molecule.atoms[id]!.isotope!),
  ]);
  _writeProperty(output, 'RGP', [
    for (final id in atomIds)
      if (rGroups[id] case final number?) (indexOf[id]!, number),
  ]);
  for (final id in atomIds) {
    if (molecule.atoms[id]!.alias case final alias?
        when !_symbolSays(symbolOf(id), alias, rGroups[id])) {
      output
        ..writeln('A  ${_pad(indexOf[id]!)}')
        ..writeln(toMolfileSpelling(alias));
    }
  }
  _writeProperty(output, 'STY', [
    for (var i = 1; i <= superatoms.length; i++) (i, 0),
  ], value: (_) => 'SUP');
  for (final (i, superatom) in superatoms.indexed) {
    final sgroup = _pad(i + 1);
    final atoms = [for (final id in superatom.atomIds) indexOf[id]!]..sort();
    final bonds = [
      for (final id in bondIds)
        if (molecule.bonds[id]! case final bond
            when superatom.atomIds.contains(bond.begin) !=
                superatom.atomIds.contains(bond.end))
          bondIds.indexOf(id) + 1,
    ];
    _writeList(output, 'SAL', sgroup, atoms);
    _writeList(output, 'SBL', sgroup, bonds);
    output.writeln('M  SMT $sgroup ${superatom.label}');
  }
  _writeProperty(output, 'APO', [
    for (final MapEntry(key: id, value: value) in attached.entries)
      (indexOf[id]!, value),
  ]);
  for (final id in attachmentOrders ? atomIds : const <int>[]) {
    if (!rGroups.containsKey(id) || molecule.bondIdsOf(id).length != 2) {
      continue;
    }
    final [first, second] = attachmentNeighbours(molecule, id);
    output.writeln(
      'M  AAL ${_pad(indexOf[id]!)}${_pad(2)} '
      '${_pad(indexOf[first]!)} ${_pad(1)} ${_pad(indexOf[second]!)} ${_pad(2)}',
    );
  }
  output.writeln('M  END');
}

String _symbol(Atom atom) => switch (placeholderOf(atom)) {
  null when isAttachmentPoint(atom) => '*',
  null => atom.element.symbol,
  Placeholder(kind: PlaceholderKind.rGroup) => 'R#',
  Placeholder(kind: PlaceholderKind.halogen) => 'X',
  Placeholder(:final element?) => element.symbol,
  Placeholder() => '*',
};

final _carbon = ChemicalElement.parse('C');

/// Whether the atom's [symbol], with its R-group number, already says
/// [alias], so it needs no alias line.
bool _symbolSays(String symbol, String alias, int? rGroup) => switch (symbol) {
  'X' => alias == 'X',
  '*' => alias == attachmentPointAlias,
  'R#' => toMolfileSpelling(alias) == 'R$rGroup',
  _ => false,
};

final class _AtomDraft {
  _AtomDraft(this.element, this.position, this.valenceField, {this.symbol});

  final ChemicalElement element;
  final Point2 position;
  final int valenceField;

  /// R#, X or *, which name no element.
  final String? symbol;
  int? rGroup;
  int charge = 0;

  String? get _placeholderAlias => switch (symbol) {
    'R#' => rGroup == null ? 'R' : fromMolfileSpelling('R$rGroup'),
    'X' => 'X',
    '*' => attachmentPointAlias,
    _ => null,
  };
  int? isotope;
  Radical radical = Radical.none;

  /// A metal placeholder, written as its element, keeps carbon as other
  /// aliases do.
  Atom build(int bondOrderSum, String? alias) => Atom(
    findPlaceholder(alias)?.element == null ? element : _carbon,
    position: position,
    alias: alias ?? _placeholderAlias,
    charge: charge,
    isotope: isotope,
    radical: radical,
    explicitHydrogens: switch (valenceField) {
      0 => null,
      15 => 0,
      final total => total > bondOrderSum ? total - bondOrderSum : 0,
    },
  );
}

_AtomDraft _readAtom(String line, int lineNumber) {
  final x = _doubleField(line, 0, 10, lineNumber: lineNumber);
  final y = _doubleField(line, 10, 10, lineNumber: lineNumber);
  if (_doubleField(line, 20, 10, lineNumber: lineNumber) != 0) {
    throw FormatException('Line $lineNumber: 3D molfiles are not supported');
  }
  final symbol = _field(line, 31, 3).trim();

  // D and T are the molfile shorthand for hydrogen isotopes.
  final hydrogenIsotope = switch (symbol) {
    'D' => 2,
    'T' => 3,
    _ => null,
  };
  final isPlaceholder = _placeholderSymbols.contains(symbol);
  // Placeholders keep carbon as their element, as other aliases do.
  final element = hydrogenIsotope != null
      ? ChemicalElement.parse('H')
      : isPlaceholder
      ? ChemicalElement.parse('C')
      : ChemicalElement.tryParse(symbol);
  if (element == null) {
    throw FormatException('Line $lineNumber: unsupported atom "$symbol"');
  }

  if (_intField(line, 34, 2, lineNumber: lineNumber) != 0) {
    throw FormatException(
      'Line $lineNumber: the old mass difference field is not supported',
    );
  }

  final draft = _AtomDraft(
    element,
    Point2(x, y),
    _intField(line, 48, 3, lineNumber: lineNumber),
    symbol: isPlaceholder ? symbol : null,
  )..isotope = hydrogenIsotope;

  switch (_intField(line, 36, 3, lineNumber: lineNumber)) {
    case 0:
      break;
    case 4:
      draft.radical = Radical.doublet;
    case final code when code >= 1 && code <= 7:
      draft.charge = 4 - code;
    case final code:
      throw FormatException('Line $lineNumber: unknown charge code $code');
  }
  return draft;
}

/// R groups, halogens and any atom, which is an attachment point unless an
/// alias names it, such as Ar.
const _placeholderSymbols = {'R#', 'X', '*'};

Bond _readBond(String line, int lineNumber, int atomCount) {
  final begin = _intField(line, 0, 3, lineNumber: lineNumber);
  final end = _intField(line, 3, 3, lineNumber: lineNumber);
  if (begin < 1 || begin > atomCount || end < 1 || end > atomCount) {
    throw FormatException('Line $lineNumber: bond refers to a missing atom');
  }

  final typeCode = _intField(line, 6, 3, lineNumber: lineNumber);
  final order = switch (typeCode) {
    1 => BondOrder.single,
    2 => BondOrder.double,
    3 => BondOrder.triple,
    _ => throw FormatException(
      'Line $lineNumber: unsupported bond type $typeCode',
    ),
  };

  final stereoCode = _intField(line, 9, 3, lineNumber: lineNumber);
  final stereo = switch (stereoCode) {
    0 => BondStereo.none,
    1 => BondStereo.wedge,
    3 => BondStereo.crossed,
    4 => BondStereo.wavy,
    6 => BondStereo.hash,
    _ => throw FormatException(
      'Line $lineNumber: unknown bond stereo code $stereoCode',
    ),
  };

  return Bond(begin - 1, end - 1, order: order, stereo: stereo);
}

/// Sgroup properties that only say how a superatom is shown.
const _superatomDisplay = {'SAP', 'SDS', 'SDI', 'SLB', 'SBV', 'SCL', 'SPA'};

/// Atom aliases by molfile atom number, superatoms by Sgroup number, with
/// their labels and atom numbers, and, with [inRGroupFile], the `M  APO`
/// values by atom number. [offset] is where the lines start in the file.
({
  Map<int, String> aliases,
  Map<int, ({String? label, List<int> atoms})> superatoms,
  Map<int, int> attached,
})
_readProperties(
  List<String> lines,
  int start,
  List<_AtomDraft> drafts, {
  int offset = 0,
  bool inRGroupFile = false,
}) {
  var hasReplacedAtomBlockValues = false;
  final aliases = <int, String>{};
  final attached = <int, int>{};
  final labels = <int, String>{};
  final superatomAtoms = <int, List<int>>{};

  for (var i = start; i < lines.length; i++) {
    final line = lines[i];
    final lineNumber = offset + i + 1;
    if (line.startsWith('M  END')) {
      return (
        aliases: aliases,
        attached: attached,
        superatoms: {
          for (final MapEntry(key: sgroup, value: atoms)
              in superatomAtoms.entries)
            sgroup: (label: labels[sgroup], atoms: atoms),
        },
      );
    }

    // An alias is shown instead of the atom's symbol, on the next line.
    if (line.startsWith('A  ')) {
      if (i + 1 >= lines.length) break;
      aliases[_intField(line, 3, 3, lineNumber: lineNumber)] =
          fromMolfileSpelling(lines[++i].trim());
      continue;
    }

    if (line.trim().isEmpty) continue;
    final type = line.startsWith('M  ') ? _field(line, 3, 3) : null;
    if (type == 'STY') {
      final count = _intField(line, 6, 3, lineNumber: lineNumber);
      for (var entry = 0; entry < count; entry++) {
        final offset = 9 + entry * 8;
        final sgroup = _intField(line, offset + 1, 3, lineNumber: lineNumber);
        // Other Sgroups, such as polymer repeat units, change the structure.
        if (_field(line, offset + 5, 3) != 'SUP') {
          throw FormatException(
            'Line $lineNumber: unsupported molfile property "$line"',
          );
        }
        superatomAtoms[sgroup] = [];
      }
      continue;
    }
    if (type == 'SAL' || type == 'SBL') {
      final sgroup = _intField(line, 7, 3, lineNumber: lineNumber);
      final count = _intField(line, 10, 3, lineNumber: lineNumber);
      if (type == 'SAL') {
        final atoms =
            superatomAtoms[sgroup] ??
            (throw FormatException(
              'Line $lineNumber: refers to a missing superatom',
            ));
        for (var entry = 0; entry < count; entry++) {
          atoms.add(_intField(line, 14 + entry * 4, 3, lineNumber: lineNumber));
        }
      }
      continue;
    }
    if (type == 'SMT') {
      labels[_intField(line, 7, 3, lineNumber: lineNumber)] = line.length > 11
          ? line.substring(11).trim()
          : '';
      continue;
    }
    if (_superatomDisplay.contains(type)) continue;
    if (inRGroupFile && (type == 'AAL' || type == 'LOG')) continue;

    if (type != 'CHG' &&
        type != 'RAD' &&
        type != 'ISO' &&
        type != 'RGP' &&
        !(inRGroupFile && type == 'APO')) {
      throw FormatException(
        'Line $lineNumber: unsupported molfile property "$line"',
      );
    }

    // The format says the first CHG or RAD line overrides all charges and
    // radicals from the atom block.
    if ((type == 'CHG' || type == 'RAD') && !hasReplacedAtomBlockValues) {
      hasReplacedAtomBlockValues = true;
      for (final draft in drafts) {
        draft
          ..charge = 0
          ..radical = Radical.none;
      }
    }

    final entryCount = _intField(line, 6, 3, lineNumber: lineNumber);
    for (var entry = 0; entry < entryCount; entry++) {
      final offset = 9 + entry * 8;
      final index = _intField(line, offset + 1, 3, lineNumber: lineNumber);
      final value = _intField(line, offset + 5, 3, lineNumber: lineNumber);
      if (index < 1 || index > drafts.length) {
        throw FormatException('Line $lineNumber: refers to a missing atom');
      }
      final draft = drafts[index - 1];
      switch (type) {
        case 'APO':
          attached[index] = value;
        case 'CHG':
          draft.charge = value;
        case 'ISO':
          draft.isotope = value;
        case 'RGP':
          draft.rGroup = value;
        case 'RAD':
          draft.radical = switch (value) {
            0 => Radical.none,
            1 => Radical.singlet,
            2 => Radical.doublet,
            3 => Radical.triplet,
            _ => throw FormatException(
              'Line $lineNumber: unknown radical code $value',
            ),
          };
      }
    }
  }
  throw const FormatException('Molfile has no "M  END" line');
}

/// [value] writes each entry's value, which is a number unless it's given.
void _writeProperty(
  StringBuffer output,
  String type,
  List<(int, int)> entries, {
  String Function(int value)? value,
}) {
  const entriesPerLine = 8;
  for (var i = 0; i < entries.length; i += entriesPerLine) {
    final chunk = entries.skip(i).take(entriesPerLine).toList();
    output.write('M  $type${_pad(chunk.length)}');
    for (final (index, entry) in chunk) {
      output.write(' ${_pad(index)} ${value?.call(entry) ?? _pad(entry)}');
    }
    output.writeln();
  }
}

/// An Sgroup's atoms or bonds, at most 15 to a line.
void _writeList(
  StringBuffer output,
  String type,
  String sgroup,
  List<int> entries,
) {
  const entriesPerLine = 15;
  for (var i = 0; i < entries.length; i += entriesPerLine) {
    final chunk = entries.skip(i).take(entriesPerLine).toList();
    output.writeln(
      'M  $type $sgroup${_pad(chunk.length)}'
      '${[for (final entry in chunk) ' ${_pad(entry)}'].join()}',
    );
  }
}

/// The field holds the atom's total valence, or 15 for zero. It stays 0 when a
/// reader would work out the same hydrogens anyway. Electron pairs, which
/// molfiles don't hold, can take hydrogens away, so their count is written
/// too.
int _valenceField(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final explicit = atom.explicitHydrogens;
  if (explicit == null && (atom.alias != null || atom.electronPairs.isEmpty)) {
    return 0;
  }
  final hydrogens = molecule.hydrogenCount(atomId);

  final withoutExplicit = Molecule(
    atoms: {
      ...molecule.atoms,
      atomId: Atom(atom.element, charge: atom.charge, radical: atom.radical),
    },
    bonds: molecule.bonds,
  );
  if (withoutExplicit.hydrogenCount(atomId) == hydrogens) return 0;

  final total = molecule.bondOrderSum(atomId) + hydrogens;
  if (total == 0) return 15;
  if (total > 14) {
    throw StateError('V2000 molfiles allow a valence of at most 14');
  }
  return total;
}

int _radicalCode(Radical radical) => switch (radical) {
  Radical.none => 0,
  Radical.singlet => 1,
  Radical.doublet => 2,
  Radical.triplet => 3,
};

int _stereoCode(BondStereo stereo) => switch (stereo) {
  BondStereo.none => 0,
  BondStereo.wedge => 1,
  BondStereo.crossed => 3,
  BondStereo.wavy => 4,
  BondStereo.hash => 6,
  // Molfiles have no way to show depth alone.
  BondStereo.bold || BondStereo.perspective => 0,
  // Left where neither end is clearly its stereocentre.
  BondStereo.unwedgedHash => 0,
};

String _pad(int value) => value.toString().padLeft(3);

String _coordinate(double value) {
  final text = value.toStringAsFixed(4).padLeft(10);
  if (text.length > 10) {
    throw StateError('Coordinate $value does not fit a V2000 molfile');
  }
  return text;
}

String _field(String line, int start, int length) {
  if (start >= line.length) return '';
  final end = start + length;
  return line.substring(start, end > line.length ? line.length : end);
}

int _intField(String line, int start, int length, {required int lineNumber}) {
  final text = _field(line, start, length).trim();
  if (text.isEmpty) return 0;
  return int.tryParse(text) ??
      (throw FormatException(
        'Line $lineNumber: expected a number, got "$text"',
      ));
}

double _doubleField(
  String line,
  int start,
  int length, {
  required int lineNumber,
}) {
  final text = _field(line, start, length).trim();
  return double.tryParse(text) ??
      (throw FormatException(
        'Line $lineNumber: expected a number, got "$text"',
      ));
}

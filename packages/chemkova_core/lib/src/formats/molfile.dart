// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import '../abbreviations.dart';
import '../chemical_element.dart';
import '../molecule.dart';

/// Throws a [FormatException] if the file is damaged or uses a feature this
/// reader can't represent, such as V3000, query atoms or 3D coordinates.
/// Refusing is safer than silently loading a different structure.
Molecule readMolfile(String text) {
  final lines = const LineSplitter().convert(text);
  if (lines.length < 4) {
    throw const FormatException('Molfile is too short to contain a structure');
  }

  final counts = lines[3];
  if (counts.contains('V3000')) {
    throw const FormatException('V3000 molfiles are not supported yet');
  }
  final atomCount = _intField(counts, 0, 3, lineNumber: 4);
  final bondCount = _intField(counts, 3, 3, lineNumber: 4);
  if (lines.length < 4 + atomCount + bondCount) {
    throw const FormatException('Molfile ends before all atoms and bonds');
  }

  final drafts = [
    for (var i = 0; i < atomCount; i++) _readAtom(lines[4 + i], 5 + i),
  ];

  final bonds = <int, Bond>{};
  for (var i = 0; i < bondCount; i++) {
    bonds[i] = _readBond(
      lines[4 + atomCount + i],
      5 + atomCount + i,
      atomCount,
    );
  }

  final (:aliases, :superatoms) = _readProperties(
    lines,
    4 + atomCount + bondCount,
    drafts,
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
  for (final (:label, :atoms) in superatoms.values) {
    if (label == null || atoms.any((index) => index > atomCount)) continue;
    final ids = {for (final index in atoms) index - 1};
    molecule = contractSuperatom(molecule, ids, label) ?? molecule;
  }
  return molecule;
}

/// [superatoms] are written as Sgroups of type SUP, so programs such as
/// ChemDraw show them as their labels, and atoms with free-text labels as
/// atom aliases, which show the text but hold only the atom's element.
///
/// Throws a [StateError] if the molecule doesn't fit the V2000 format, which
/// allows at most 999 atoms and 999 bonds.
String writeMolfile(
  Molecule molecule, {
  String name = '',
  List<Superatom> superatoms = const [],
}) {
  final atomIds = molecule.atoms.keys.toList()..sort();
  final bondIds = molecule.bonds.keys.toList()..sort();
  if (atomIds.length > 999 || bondIds.length > 999) {
    throw StateError('V2000 molfiles allow at most 999 atoms and 999 bonds');
  }

  final indexOf = {for (var i = 0; i < atomIds.length; i++) atomIds[i]: i + 1};
  final output = StringBuffer()
    ..writeln(name.split('\n').first)
    ..writeln('  ChemKova')
    ..writeln()
    ..writeln(
      '${_pad(atomIds.length)}${_pad(bondIds.length)}'
      '  0  0  0  0  0  0  0  0999 V2000',
    );

  for (final id in atomIds) {
    final atom = molecule.atoms[id]!;
    output
      ..write(_coordinate(atom.position.x))
      ..write(_coordinate(atom.position.y))
      ..write(_coordinate(0))
      ..write(' ${atom.element.symbol.padRight(3)} 0  0  0  0  0')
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
  for (final id in atomIds) {
    if (molecule.atoms[id]!.alias case final alias?) {
      output
        ..writeln('A  ${_pad(indexOf[id]!)}')
        ..writeln(alias);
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
  output.writeln('M  END');
  return output.toString();
}

final class _AtomDraft {
  _AtomDraft(this.element, this.position, this.valenceField);

  final ChemicalElement element;
  final Point2 position;
  final int valenceField;
  int charge = 0;
  int? isotope;
  Radical radical = Radical.none;

  Atom build(int bondOrderSum, String? alias) => Atom(
    element,
    position: position,
    alias: alias,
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
  final element = hydrogenIsotope != null
      ? ChemicalElement.parse('H')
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

/// Atom aliases by molfile atom number, and superatoms by Sgroup number,
/// with their labels and atom numbers.
({
  Map<int, String> aliases,
  Map<int, ({String? label, List<int> atoms})> superatoms,
})
_readProperties(List<String> lines, int start, List<_AtomDraft> drafts) {
  var hasReplacedAtomBlockValues = false;
  final aliases = <int, String>{};
  final labels = <int, String>{};
  final superatomAtoms = <int, List<int>>{};

  for (var i = start; i < lines.length; i++) {
    final line = lines[i];
    final lineNumber = i + 1;
    if (line.startsWith('M  END')) {
      return (
        aliases: aliases,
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
      aliases[_intField(line, 3, 3, lineNumber: lineNumber)] = lines[++i]
          .trim();
      continue;
    }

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

    if (type != 'CHG' && type != 'RAD' && type != 'ISO') {
      throw FormatException(
        'Line $lineNumber: unsupported molfile property "$line"',
      );
    }

    // The format says the first CHG or RAD line overrides all charges and
    // radicals from the atom block.
    if (type != 'ISO' && !hasReplacedAtomBlockValues) {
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
        case 'CHG':
          draft.charge = value;
        case 'ISO':
          draft.isotope = value;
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
/// reader would work out the same hydrogens anyway.
int _valenceField(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final explicit = atom.explicitHydrogens;
  if (explicit == null) return 0;

  final withoutExplicit = Molecule(
    atoms: {
      ...molecule.atoms,
      atomId: Atom(atom.element, charge: atom.charge, radical: atom.radical),
    },
    bonds: molecule.bonds,
  );
  if (withoutExplicit.hydrogenCount(atomId) == explicit) return 0;

  final total = molecule.bondOrderSum(atomId) + explicit;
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

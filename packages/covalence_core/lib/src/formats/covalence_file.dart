import 'dart:convert';

import '../chemical_element.dart';
import '../molecule.dart';

/// The version [writeCovalenceFile] writes. [readCovalenceFile] reads it and
/// every earlier version, so new versions must keep old files readable.
///
/// Version 2 added bold and perspective bonds, which version 1 readers
/// don't know.
const covalenceFormatVersion = 2;

// The names of Radical and BondStereo values are written into files, so
// renaming them breaks existing files.

String writeCovalenceFile(Molecule molecule) {
  final document = {
    'format': 'covalence',
    'version': covalenceFormatVersion,
    'molecule': covalenceMoleculeToJson(molecule),
  };
  return '${const JsonEncoder.withIndent('  ').convert(document)}\n';
}

/// The molecule part of a Covalence file, for embedding molecules in other
/// JSON documents, such as the app's saved session.
Map<String, Object?> covalenceMoleculeToJson(Molecule molecule) => {
  'atoms': [
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      {
        'id': id,
        'element': atom.element.symbol,
        'x': atom.position.x,
        'y': atom.position.y,
        if (atom.charge != 0) 'charge': atom.charge,
        'isotope': ?atom.isotope,
        if (atom.radical != Radical.none) 'radical': atom.radical.name,
        'hydrogens': ?atom.explicitHydrogens,
        'alias': ?atom.alias,
        'chargeAngle': ?atom.chargeAngle,
      },
  ],
  'bonds': [
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      {
        'id': id,
        'begin': bond.begin,
        'end': bond.end,
        if (bond.order != BondOrder.single) 'order': bond.order.value,
        if (bond.stereo != BondStereo.none) 'stereo': bond.stereo.name,
      },
  ],
};

/// Throws a [FormatException] if [text] isn't a Covalence file, is damaged, or
/// was written by a newer version of Covalence.
Molecule readCovalenceFile(String text) {
  final Object? document;
  try {
    document = jsonDecode(text);
  } on FormatException {
    throw const FormatException('Not a Covalence file');
  }
  if (document is! Map<String, Object?> || document['format'] != 'covalence') {
    throw const FormatException('Not a Covalence file');
  }

  final version = _field<int>(document, 'version', 'file');
  if (version > covalenceFormatVersion) {
    throw FormatException(
      'The file needs a newer version of Covalence (format version $version)',
    );
  }
  if (version < 1) {
    throw FormatException('Unknown format version $version');
  }

  return covalenceMoleculeFromJson(document['molecule']);
}

/// Reads what [covalenceMoleculeToJson] writes. Throws a [FormatException] if
/// [json] isn't a valid molecule.
Molecule covalenceMoleculeFromJson(Object? json) {
  final molecule = json is Map<String, Object?>
      ? json
      : throw FormatException(
          json == null
              ? 'file: "molecule" is missing'
              : 'file: "molecule" has the wrong type',
        );
  final atoms = <int, Atom>{};
  for (final entry in _field<List<Object?>>(molecule, 'atoms', 'molecule')) {
    final atom = _object(entry, 'atom');
    final id = _field<int>(atom, 'id', 'atom');
    if (atoms.containsKey(id)) throw FormatException('Duplicate atom id $id');
    atoms[id] = _readAtom(atom, 'atom $id');
  }

  final bonds = <int, Bond>{};
  for (final entry in _field<List<Object?>>(molecule, 'bonds', 'molecule')) {
    final bond = _object(entry, 'bond');
    final id = _field<int>(bond, 'id', 'bond');
    if (bonds.containsKey(id)) throw FormatException('Duplicate bond id $id');
    bonds[id] = _readBond(bond, 'bond $id');
  }

  try {
    return Molecule(atoms: atoms, bonds: bonds);
  } on ArgumentError catch (error) {
    throw FormatException('${error.message}');
  }
}

Atom _readAtom(Map<String, Object?> atom, String where) {
  final symbol = _field<String>(atom, 'element', where);
  final element =
      ChemicalElement.tryParse(symbol) ??
      (throw FormatException('$where: unknown element "$symbol"'));
  final radical = _field<String?>(atom, 'radical', where);
  return Atom(
    element,
    position: Point2(
      _field<num>(atom, 'x', where).toDouble(),
      _field<num>(atom, 'y', where).toDouble(),
    ),
    charge: _field<int?>(atom, 'charge', where) ?? 0,
    isotope: _field<int?>(atom, 'isotope', where),
    radical: radical == null
        ? Radical.none
        : _byName(Radical.values, radical, where, 'radical'),
    explicitHydrogens: _field<int?>(atom, 'hydrogens', where),
    alias: _field<String?>(atom, 'alias', where),
    chargeAngle: _field<num?>(atom, 'chargeAngle', where)?.toDouble(),
  );
}

Bond _readBond(Map<String, Object?> bond, String where) {
  final orderValue = _field<int?>(bond, 'order', where) ?? 1;
  final order = BondOrder.values
      .where((order) => order.value == orderValue)
      .firstOrNull;
  if (order == null) {
    throw FormatException('$where: unknown bond order $orderValue');
  }
  final stereo = _field<String?>(bond, 'stereo', where);
  return Bond(
    _field<int>(bond, 'begin', where),
    _field<int>(bond, 'end', where),
    order: order,
    stereo: stereo == null
        ? BondStereo.none
        : _byName(BondStereo.values, stereo, where, 'stereo'),
  );
}

Map<String, Object?> _object(Object? value, String what) =>
    value is Map<String, Object?>
    ? value
    : throw FormatException('Expected an object for each $what');

T _field<T>(Map<String, Object?> object, String key, String where) {
  final value = object[key];
  if (value is T) return value;
  throw FormatException(
    value == null
        ? '$where: "$key" is missing'
        : '$where: "$key" has the wrong type',
  );
}

T _byName<T extends Enum>(
  List<T> values,
  String name,
  String where,
  String key,
) =>
    values.asNameMap()[name] ??
    (throw FormatException('$where: unknown $key "$name"'));

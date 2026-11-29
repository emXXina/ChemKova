// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import '../drawn_bonds.dart';
import '../molecule.dart';
import '../placeholders.dart';
import '../stereo.dart';

/// Atoms SMILES can write without brackets, with the valences a reader assumes.
const Map<String, List<int>> _organicSubset = {
  'B': [3],
  'C': [4],
  'N': [3, 5],
  'O': [2],
  'P': [3, 5],
  'S': [2, 4, 6],
  'F': [1],
  'Cl': [1],
  'Br': [1],
  'I': [1],
};

/// Limits of the output:
///
/// - It isn't canonical. The output is repeatable for the same atom ids, but
///   the same structure drawn in a different order gives a different string.
/// - Rings are written in Kekulé form, as drawn, such as `C1=CC=CC=C1`.
/// - Stereochemistry has the limits described on [analyzeStereo].
///
/// R groups are written as `[*:1]`, numbered as [rGroupNumbers] numbers
/// them, and X, Ar and attachment points as `*`, any atom.
String writeSmiles(Molecule molecule) {
  final writer = _SmilesWriter(resolveDrawnBonds(molecule));
  return writer.write();
}

final class _SmilesWriter {
  _SmilesWriter(this._molecule)
    : _stereo = analyzeStereo(_molecule),
      _rGroupNumbers = rGroupNumbers(_molecule);

  final Molecule _molecule;
  final Map<int, int> _rGroupNumbers;
  final MoleculeStereo _stereo;
  final Set<int> _visited = {};
  final Set<int> _handledBonds = {};
  final Map<int, List<int>> _children = {};
  final Map<int, List<int>> _ringOpens = {};
  final Map<int, List<int>> _ringCloses = {};
  final Map<int, int> _ringNumbers = {};
  final StringBuffer _output = StringBuffer();

  String write() {
    final atomIds = _molecule.atoms.keys.toList()..sort();
    var isFirst = true;
    for (final atomId in atomIds) {
      if (_visited.contains(atomId)) continue;
      final start = _startAtom(atomId);
      _findStructure(start);
      if (!isFirst) _output.write('.');
      isFirst = false;
      _emit(start, null);
    }
    return _output.toString();
  }

  /// A lone pair's place in the neighbour order is defined relative to the
  /// previous atom, so a string starting on such a centre is ambiguous.
  int _startAtom(int firstAtomId) {
    final fragment = <int>{firstAtomId};
    final queue = [firstAtomId];
    for (var i = 0; i < queue.length; i++) {
      if (!_isLonePairCentre(queue[i])) return queue[i];
      for (final bondId in _molecule.bondIdsOf(queue[i])) {
        final other = _molecule.bonds[bondId]!.otherAtom(queue[i]);
        if (fragment.add(other)) queue.add(other);
      }
    }
    return firstAtomId;
  }

  bool _isLonePairCentre(int atomId) =>
      (_stereo.centres[atomId]?.neighbours.contains(null) ?? false) &&
      _molecule.hydrogenCount(atomId) == 0;

  /// Ring digits must appear on the earlier atom, so this has to finish before
  /// any text is written.
  void _findStructure(int atomId) {
    _visited.add(atomId);
    _children[atomId] = [];
    _ringOpens[atomId] ??= [];
    _ringCloses[atomId] = [];

    for (final bondId in _molecule.bondIdsOf(atomId)) {
      if (!_handledBonds.add(bondId)) continue;
      final other = _molecule.bonds[bondId]!.otherAtom(atomId);
      if (_visited.contains(other)) {
        _ringCloses[atomId]!.add(bondId);
        _ringOpens[other]!.add(bondId);
      } else {
        _children[atomId]!.add(bondId);
        _findStructure(other);
      }
    }
  }

  void _emit(int atomId, int? parent) {
    _output.write(_atomText(atomId, parent));

    // A number freed by a closure on this atom is only reused from the next
    // atom on, because "C11" is legal but easy for other software to misread.
    final freedNumbers = <int>[];
    for (final bondId in _ringCloses[atomId]!) {
      final number = _ringNumbers.remove(bondId)!;
      _output.write(_ringDigit(number));
      freedNumbers.add(number);
    }
    final reserved = {..._ringNumbers.values, ...freedNumbers};
    for (final bondId in _ringOpens[atomId]!) {
      var number = 1;
      while (reserved.contains(number)) {
        number++;
      }
      reserved.add(number);
      _ringNumbers[bondId] = number;
      _output.write(_bondSymbol(bondId, atomId));
      _output.write(_ringDigit(number));
    }

    final children = _children[atomId]!;
    for (var i = 0; i < children.length; i++) {
      final bondId = children[i];
      final isBranch = i < children.length - 1;
      if (isBranch) _output.write('(');
      _output.write(_bondSymbol(bondId, atomId));
      _emit(_molecule.bonds[bondId]!.otherAtom(atomId), atomId);
      if (isBranch) _output.write(')');
    }
  }

  String _atomText(int atomId, int? parent) {
    final atom = _molecule.atoms[atomId]!;
    if (placeholderOf(atom) != null || isAttachmentPoint(atom)) {
      return _placeholderText(atomId);
    }
    final symbol = atom.element.symbol;
    final hydrogens = _molecule.hydrogenCount(atomId);
    final chirality = _chiralityMark(atomId, parent);

    final fitsBareForm =
        chirality.isEmpty &&
        atom.charge == 0 &&
        atom.isotope == null &&
        atom.radical == Radical.none &&
        _hydrogensImpliedByBareAtom(symbol, _molecule.bondOrderSum(atomId)) ==
            hydrogens;
    if (fitsBareForm) return symbol;

    final text = StringBuffer('[');
    if (atom.isotope != null) text.write(atom.isotope);
    text.write(symbol);
    text.write(chirality);
    if (hydrogens == 1) text.write('H');
    if (hydrogens > 1) text.write('H$hydrogens');
    if (atom.charge > 0) text.write('+');
    if (atom.charge < 0) text.write('-');
    if (atom.charge.abs() > 1) text.write(atom.charge.abs());
    text.write(']');
    return text.toString();
  }

  String _placeholderText(int atomId) {
    final charge = _molecule.atoms[atomId]!.charge;
    final number = _rGroupNumbers[atomId];
    if (charge == 0 && number == null) return '*';
    final text = StringBuffer('[*');
    if (charge > 0) text.write('+');
    if (charge < 0) text.write('-');
    if (charge.abs() > 1) text.write(charge.abs());
    if (number != null) text.write(':$number');
    text.write(']');
    return text.toString();
  }

  /// `@` means the later neighbours run counterclockwise seen from the first,
  /// in the order they appear in the string. An implicit hydrogen or lone pair
  /// counts as coming straight after the previous atom.
  String _chiralityMark(int atomId, int? parent) {
    final centre = _stereo.centres[atomId];
    if (centre == null) return '';

    int other(int bondId) => _molecule.bonds[bondId]!.otherAtom(atomId);
    final writtenOrder = <int?>[
      ?parent,
      if (centre.neighbours.contains(null)) null,
      ..._ringCloses[atomId]!.map(other),
      ..._ringOpens[atomId]!.map(other),
      ..._children[atomId]!.map(other),
    ];

    var isEvenPermutation = true;
    final positions = [
      for (final n in writtenOrder) centre.neighbours.indexOf(n),
    ];
    for (var i = 0; i < positions.length; i++) {
      for (var j = i + 1; j < positions.length; j++) {
        if (positions[i] > positions[j]) isEvenPermutation = !isEvenPermutation;
      }
    }
    return centre.isCounterClockwise == isEvenPermutation ? '@' : '@@';
  }

  /// Null if the element can't be written without brackets.
  int? _hydrogensImpliedByBareAtom(String symbol, int bondOrderSum) {
    final valences = _organicSubset[symbol];
    if (valences == null) return null;
    for (final valence in valences) {
      if (valence >= bondOrderSum) return valence - bondOrderSum;
    }
    return 0;
  }

  String _bondSymbol(int bondId, int fromAtom) =>
      switch (_molecule.bonds[bondId]!.order) {
        BondOrder.single => switch (_stereo.bondRises(bondId, from: fromAtom)) {
          true => '/',
          false => r'\',
          null => '',
        },
        BondOrder.double => '=',
        BondOrder.triple => '#',
        BondOrder.partial => throw StateError('Partial bonds are left out'),
      };

  String _ringDigit(int number) {
    if (number < 10) return '$number';
    if (number < 100) return '%$number';
    throw StateError('The structure needs more than 99 open rings at once');
  }
}

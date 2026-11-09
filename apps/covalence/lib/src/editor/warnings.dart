import 'package:covalence_core/covalence_core.dart';

/// A problem with one atom, explained for users who may be new to chemistry.
final class AtomWarning {
  const AtomWarning(this.atomId, this.message);

  final int atomId;
  final String message;
}

/// How much the panel below the canvas shows of the warnings.
enum WarningDisplay {
  /// The first warning only, so problems stay visible without taking space.
  compact,
  full,

  /// No explanations and no red circles, only a reminder that they're off.
  off,
}

List<AtomWarning> findWarnings(Molecule molecule) => [
  for (final atomId in molecule.atoms.keys)
    if (_message(molecule, atomId) case final message?)
      AtomWarning(atomId, message),
];

String? _message(Molecule molecule, int atomId) {
  final atom = molecule.atoms[atomId]!;
  final symbol = atom.element.symbol;
  final used = molecule.usedValence(atomId);
  if (atom.alias case final alias?) {
    return '"$alias" isn\'t an element or a group Covalence knows. '
        'Exports treat it as $symbol.';
  }
  final valences = typicalValences(atom.element, atom.charge);
  if (molecule.hasValenceProblem(atomId)) {
    return '$symbol has ${_bonds(used)}, but can form at most '
        '${valences.last}.';
  }
  if (molecule.hasUnfilledValence(atomId)) {
    return '$symbol has ${_bonds(used)}, but normally forms '
        '${_listOf(valences)}.';
  }
  return null;
}

String _bonds(int count) => count == 1 ? '1 bond' : '$count bonds';

String _listOf(List<int> numbers) => numbers.length == 1
    ? '${numbers.single}'
    : '${numbers.sublist(0, numbers.length - 1).join(', ')} or ${numbers.last}';

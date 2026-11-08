import 'package:covalence_core/covalence_core.dart';

final _labelPattern = RegExp(r'^([A-Z][a-z]?)(?:H(\d*))?$');

/// Reads a typed atom label: an element symbol, optionally followed by its
/// hydrogens, such as "O", "Cl" or "NH2". The first letter may be lower case.
/// [hydrogens] is null when the label names none. Returns null for anything
/// else, including "CO", whose capital O can't belong to the symbol.
({ChemicalElement element, int? hydrogens})? parseAtomLabel(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final match = _labelPattern.firstMatch(
    trimmed[0].toUpperCase() + trimmed.substring(1),
  );
  if (match == null) return null;
  final element = ChemicalElement.tryParse(match[1]!);
  if (element == null) return null;
  final hydrogens = match[2];
  return (
    element: element,
    hydrogens: hydrogens == null
        ? null
        : hydrogens.isEmpty
        ? 1
        : int.parse(hydrogens),
  );
}

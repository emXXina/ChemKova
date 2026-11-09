import 'package:covalence_core/covalence_core.dart';

final _labelPattern = RegExp(r'^([A-Z][a-z]?)(?:H(\d*))?$');

/// Hydrogens first, as labels are drawn when their bonds are on the right.
/// The symbol must start with a capital, so "Ho" stays holmium.
final _hydrogensFirstPattern = RegExp(r'^H(\d*)([A-Z][a-z]?)$');

/// Reads a typed atom label: an element symbol, optionally followed by its
/// hydrogens, such as "O", "Cl" or "NH2", or preceded by them, such as "HO"
/// or "H2N". The first letter may be lower case.
/// [hydrogens] is null when the label names none. Returns null for anything
/// else, including "CO", whose capital O can't belong to the symbol.
({ChemicalElement element, int? hydrogens})? parseAtomLabel(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final normalised = trimmed[0].toUpperCase() + trimmed.substring(1);
  final String symbol;
  final String? hydrogens;
  if (_labelPattern.firstMatch(normalised) case final match?) {
    (symbol, hydrogens) = (match[1]!, match[2]);
  } else if (_hydrogensFirstPattern.firstMatch(normalised) case final match?) {
    (symbol, hydrogens) = (match[2]!, match[1]);
  } else {
    return null;
  }
  final element = ChemicalElement.tryParse(symbol);
  if (element == null) return null;
  return (
    element: element,
    hydrogens: hydrogens == null
        ? null
        : hydrogens.isEmpty
        ? 1
        : int.parse(hydrogens),
  );
}

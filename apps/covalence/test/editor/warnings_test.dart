import 'package:covalence/src/editor/warnings.dart';
import 'package:covalence_core/covalence_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = Atom(ChemicalElement.parse('C'));

Molecule withEnd(Atom end) =>
    Molecule(atoms: {0: carbon, 1: end}, bonds: {0: const Bond(0, 1)});

void main() {
  test('explains too many bonds', () {
    final molecule = Molecule(
      atoms: {for (var i = 0; i < 6; i++) i: carbon},
      bonds: {for (var i = 1; i < 6; i++) i: Bond(0, i)},
    );

    final warning = findWarnings(molecule).single;

    expect(warning.atomId, 0);
    expect(warning.message, 'C has 5 bonds, but can form at most 4.');
  });

  test('explains too few bonds from fixed hydrogens', () {
    final molecule = withEnd(
      Atom(ChemicalElement.parse('C'), explicitHydrogens: 2),
    );

    expect(
      findWarnings(molecule).single.message,
      'C has 3 bonds, but normally forms 4.',
    );
  });

  test('lists every typical valence of elements with several', () {
    final molecule = withEnd(
      Atom(ChemicalElement.parse('S'), explicitHydrogens: 2),
    );

    expect(
      findWarnings(molecule).single.message,
      'S has 3 bonds, but normally forms 2, 4 or 6.',
    );
  });

  test('says "1 bond" for a single one', () {
    final molecule = Molecule(
      atoms: {0: Atom(ChemicalElement.parse('C'), explicitHydrogens: 0)},
    );
    final bonded = withEnd(
      Atom(ChemicalElement.parse('C'), explicitHydrogens: 0),
    );

    expect(
      findWarnings(molecule).single.message,
      'C has 0 bonds, but normally forms 4.',
    );
    expect(
      findWarnings(bonded).single.message,
      'C has 1 bond, but normally forms 4.',
    );
  });

  test('explains free text that is not an element', () {
    final molecule = withEnd(Atom(ChemicalElement.parse('C'), alias: 'COOH'));

    expect(
      findWarnings(molecule).single.message,
      '"COOH" isn\'t an element or a group Covalence knows. '
      'Exports treat it as C.',
    );
  });

  test('finds nothing wrong with ordinary atoms', () {
    expect(findWarnings(withEnd(carbon)), isEmpty);
  });
}

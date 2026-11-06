import 'package:covalence_core/covalence_core.dart';
import 'package:test/test.dart';

int hydrogens(String symbol, int bonds, {int charge = 0, int radical = 0}) =>
    implicitHydrogenCount(
      ChemicalElement.parse(symbol),
      bondOrderSum: bonds,
      charge: charge,
      radicalElectrons: radical,
    );

void main() {
  test('neutral atoms fill their normal valence', () {
    expect(hydrogens('C', 0), 4);
    expect(hydrogens('C', 3), 1);
    expect(hydrogens('N', 1), 2);
    expect(hydrogens('O', 2), 0);
    expect(hydrogens('Cl', 0), 1);
  });

  test('charged atoms behave like their isoelectronic neighbour', () {
    expect(hydrogens('N', 0, charge: 1), 4);
    expect(hydrogens('O', 0, charge: -1), 1);
    expect(hydrogens('C', 0, charge: 1), 3);
    expect(hydrogens('C', 0, charge: -1), 3);
    expect(hydrogens('B', 0, charge: -1), 4);
    expect(hydrogens('Cl', 0, charge: -1), 0);
  });

  test('third-period atoms can reach higher valences', () {
    expect(hydrogens('S', 0), 2);
    expect(hydrogens('S', 3), 1);
    expect(hydrogens('P', 4), 1);
  });

  test('second-period atoms do not gain hydrogens above their octet', () {
    expect(hydrogens('N', 4), 0);
    expect(hydrogens('C', 5), 0);
  });

  test('radical electrons reduce the hydrogen count', () {
    expect(hydrogens('C', 0, radical: 1), 3);
    expect(hydrogens('C', 0, radical: 2), 2);
  });

  test('metals, noble gases and hydrogen never get implicit hydrogens', () {
    expect(hydrogens('Fe', 0), 0);
    expect(hydrogens('Na', 0, charge: 1), 0);
    expect(hydrogens('He', 0), 0);
    expect(hydrogens('H', 0), 0);
  });
}

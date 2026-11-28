// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/file_format.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('picks the format from the extension, ignoring case', () {
    expect(FileFormat.forPath(r'C:\a\benzene.chemkova'), FileFormat.chemkova);
    expect(FileFormat.forPath('/a/benzene.MOL'), FileFormat.molfile);
    expect(FileFormat.forPath('benzene.sk2'), isNull);
    expect(FileFormat.forPath('benzene'), isNull);
  });

  for (final format in FileFormat.values) {
    test('${format.name} files keep the structure', () {
      final carbon = ChemicalElement.parse('C');
      final molecule = Molecule(
        atoms: {
          0: Atom(carbon),
          1: Atom(carbon, position: const Point2(1.5, 0)),
        },
        bonds: {0: const Bond(0, 1, order: BondOrder.double)},
      );

      final read = format
          .read(format.write(Document(molecule: molecule)))
          .molecule;

      expect(read.atoms, hasLength(2));
      expect(read.atoms[1]!.position.x, closeTo(1.5, 1e-4));
      expect(read.bonds.values.single.order, BondOrder.double);
    });
  }

  test('molfiles keep known groups as superatoms, read back as labels', () {
    final carbon = ChemicalElement.parse('C');
    final document = Document(
      molecule: Molecule(
        atoms: {
          0: Atom(carbon),
          1: Atom(carbon, position: const Point2(1.5, 0), alias: 'OMe'),
        },
        bonds: {0: const Bond(0, 1)},
      ),
    );

    final file = FileFormat.molfile.write(document);

    expect(file, contains('M  SMT   1 OMe'));
    expect(FileFormat.molfile.read(file).molecule.atoms[1]!.alias, 'OMe');
  });

  test('molfiles leave out texts, and chemkova files keep them', () {
    final document = Document(
      texts: {
        0: TextItem(const [TextRun('DMF')], position: const Point2(0, 0)),
      },
    );
    expect(
      FileFormat.molfile.read(FileFormat.molfile.write(document)).texts,
      isEmpty,
    );
    expect(
      FileFormat.chemkova
          .read(FileFormat.chemkova.write(document))
          .texts[0]!
          .text,
      'DMF',
    );
  });
}

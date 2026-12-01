# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

"""Usage: dart run tool/export_conformance.dart | python tool/rdkit/verify.py
"""

import json
import sys

from rdkit import Chem, RDLogger

RDLogger.DisableLog("rdApp.*")


def canonical(mol):
    return None if mol is None else Chem.MolToSmiles(mol)


def main():
    results = json.load(sys.stdin)
    failures = 0
    for result in results:
        expected = result["canonical"]
        from_smiles = canonical(Chem.MolFromSmiles(result["smiles"]))
        from_molfile = canonical(Chem.MolFromMolBlock(result["molfile"]))

        problems = []
        if from_smiles != expected:
            problems.append(f"SMILES {result['smiles']!r} gave {from_smiles!r}")
        if from_molfile != expected:
            problems.append(f"molfile gave {from_molfile!r}")
        aromatic = result.get("aromaticSmiles")
        if aromatic is not None and aromatic != result["smiles"]:
            from_aromatic = canonical(Chem.MolFromSmiles(aromatic))
            if from_aromatic != expected:
                problems.append(
                    f"aromatic SMILES {aromatic!r} gave {from_aromatic!r}"
                )

        if problems:
            failures += 1
            print(f"FAIL {result['name']} (expected {expected!r})")
            for problem in problems:
                print(f"  {problem}")

    print(f"{len(results) - failures} of {len(results)} structures match RDKit")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()

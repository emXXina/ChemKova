# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

"""The default output is committed so that the Dart tests run without RDKit.

A larger file for a one-off stress test of the stereo code:

Usage: python generate_fixtures.py [output_path] [stereo_variants]
"""

import json
import math
import random
import sys
from pathlib import Path

from rdkit import Chem
from rdkit.Chem import AllChem
from rdkit.Geometry import Point3D

DEFAULT_STEREO_VARIANTS = 3

OUTPUT = Path(__file__).parents[2] / "test" / "fixtures" / "conformance.json"

STRUCTURES = {
    "methane": "C",
    "water": "O",
    "ammonia": "N",
    "hydrogen chloride": "Cl",
    "ethanol": "CCO",
    "acetic acid": "CC(=O)O",
    "acetone": "CC(C)=O",
    "carbon dioxide": "O=C=O",
    "hydrogen cyanide": "C#N",
    "hydrogen": "[H][H]",
    "cyclopropane": "C1CC1",
    "cyclooctyne": "C1CCCC#CCC1",
    "spiropentane": "C1CC12CC2",
    "adamantane": "C1C2CC3CC1CC(C2)C3",
    "cubane": "C12C3C4C1C5C2C3C45",
    # Aromatic rings, which RDKit writes as Kekulé molfiles
    "benzene": "c1ccccc1",
    "naphthalene": "c1ccc2ccccc2c1",
    "anthracene": "c1ccc2cc3ccccc3cc2c1",
    "pyridine": "c1ccncc1",
    "pyrrole": "c1cc[nH]c1",
    "furan": "c1ccoc1",
    "thiophene": "c1ccsc1",
    "imidazole": "c1c[nH]cn1",
    "indole": "c1ccc2[nH]ccc2c1",
    "aspirin": "CC(=O)Oc1ccccc1C(=O)O",
    "caffeine": "Cn1cnc2c1c(=O)n(C)c(=O)n2C",
    "paracetamol": "CC(=O)Nc1ccc(O)cc1",
    "ibuprofen": "CC(C)Cc1ccc(C(C)C(=O)O)cc1",
    "nicotine": "CN1CCCC1c1cccnc1",
    "quinine skeleton": "COc1ccc2nccc(C(O)C3CC4CCN3CC4C=C)c2c1",
    "cholesterol skeleton": "CC(C)CCCC(C)C1CCC2C1(C)CCC1C2CC=C2CC(O)CCC21C",
    "glucose": "OCC1OC(O)C(O)C(O)C1O",
    "ammonium": "[NH4+]",
    "hydroxide": "[OH-]",
    "chloride": "[Cl-]",
    "hydronium": "[OH3+]",
    "proton": "[H+]",
    "methyl cation": "[CH3+]",
    "methyl anion": "[CH3-]",
    "borohydride": "[BH4-]",
    "sodium acetate": "CC(=O)[O-].[Na+]",
    "nitromethane": "C[N+](=O)[O-]",
    "methyl azide": "CN=[N+]=[N-]",
    "methyl isocyanide": "C[N+]#[C-]",
    "tetramethylammonium": "C[N+](C)(C)C",
    "glycine zwitterion": "[NH3+]CC(=O)[O-]",
    "hexafluorophosphate": "F[P-](F)(F)(F)(F)F",
    "iron(II)": "[Fe+2]",
    "dimethyl sulfoxide": "CS(C)=O",
    "sulfuric acid": "O=S(=O)(O)O",
    "phosphoric acid": "O=P(O)(O)O",
    "phosphorus pentachloride": "ClP(Cl)(Cl)(Cl)Cl",
    "sulfur hexafluoride": "FS(F)(F)(F)(F)F",
    "phosphonic acid": "O=[PH](O)O",
    "phenylboronic acid": "OB(O)c1ccccc1",
    "silane": "[SiH4]",
    "tetramethylsilane": "C[Si](C)(C)C",
    "hydrogen selenide": "[SeH2]",
    "arsine": "[AsH3]",
    "bromobenzene": "Brc1ccccc1",
    "iodomethane": "CI",
    "fluoromethane": "CF",
    "copper": "[Cu]",
    "helium": "[He]",
    "carbon-13 methane": "[13CH4]",
    "deuterated methane": "[2H]C",
    "tritiated water": "[3H]O",
    "methyl radical": "[CH3]",
    "methylene": "[CH2]",
    "hydroxyl radical": "[OH]",
    "bare carbon": "[C]",
    "bare nitrogen": "[N]",
}

STEREO_STRUCTURES = {
    "L-alanine": "N[C@@H](C)C(=O)O",
    "D-alanine": "N[C@H](C)C(=O)O",
    "bromochlorofluoromethane R": "F[C@H](Cl)Br",
    "bromochlorofluoromethane S": "F[C@@H](Cl)Br",
    "R-carvone": "CC1=CC[C@@H](CC1=O)C(C)=C",
    "S-carvone": "CC1=CC[C@H](CC1=O)C(C)=C",
    "S-nicotine": "CN1CCC[C@H]1c1cccnc1",
    "S-ibuprofen": "CC(C)Cc1ccc([C@H](C)C(=O)O)cc1",
    "L-tartaric acid": "O[C@H]([C@@H](O)C(=O)O)C(=O)O",
    "meso-tartaric acid": "O[C@H]([C@H](O)C(=O)O)C(=O)O",
    "beta-D-glucose": "OC[C@H]1O[C@@H](O)[C@H](O)[C@@H](O)[C@@H]1O",
    "cholesterol": "C[C@H](CCCC(C)C)[C@H]1CC[C@@H]2[C@@]1(CC[C@H]1[C@H]2CC=C2C[C@@H](O)CC[C@]12C)C",
    "morphine": "CN1CC[C@]23c4c5ccc(O)c4O[C@H]2[C@@H](O)C=C[C@H]3[C@H]1C5",
    "penicillin G": "CC1(C)S[C@@H]2[C@H](NC(=O)Cc3ccccc3)C(=O)N2[C@H]1C(=O)O",
    "camphor": "CC1(C)[C@@H]2CC[C@@]1(C)C(=O)C2",
    "cis-1,4-dimethylcyclohexane": "C[C@H]1CC[C@@H](C)CC1",
    "trans-1,4-dimethylcyclohexane": "C[C@H]1CC[C@H](C)CC1",
    "chiral sulfoxide": "C[S@](=O)CC",
    "chiral phosphine": "C[P@](CC)c1ccccc1",
    "chiral phosphinate": "C[P@](=O)(O)CC",
    "chiral silane": "C[Si@](CC)(CCC)c1ccccc1",
    "chiral ammonium": "C[N@+](CC)(CCC)CCCC",
    "deuterium stereocentre": "[2H][C@H](C)O",
    "cis-2-butene": "C/C=C\\C",
    "trans-2-butene": "C/C=C/C",
    "fumaric acid": "OC(=O)/C=C/C(=O)O",
    "maleic acid": "OC(=O)/C=C\\C(=O)O",
    "E-oxime": "C/C=N/O",
    "Z-oxime": "C/C=N\\O",
    "tetrasubstituted alkene": "F/C(Cl)=C(/Br)I",
    "E,E-hexadiene": "C/C=C/C=C/C",
    "E,Z-hexadiene": "C/C=C/C=C\\C",
    "Z,Z-hexadiene": "C/C=C\\C=C/C",
    "all-trans retinoic acid": "CC1=C(C(C)(C)CCC1)/C=C/C(C)=C/C=C/C(C)=C/C(=O)O",
    "oleic acid": "CCCCCCCC/C=C\\CCCCCCCC(=O)O",
    "trans-stilbene": "c1ccc(cc1)/C=C/c1ccccc1",
    "cis-cyclooctene": "C1CCC/C=C\\CC1",
    "trans-cyclooctene": "C1CCC/C=C/CC1",
    "double bond and centre together": "C/C=C/[C@H](O)CC",
}


def total_hydrogens(mol):
    return sum(atom.GetAtomicNum() == 1 for atom in Chem.AddHs(mol).GetAtoms())


def fixture(name, smiles):
    mol = Chem.MolFromSmiles(smiles)
    if mol is None:
        raise ValueError(f"RDKit could not read {name}: {smiles}")
    AllChem.Compute2DCoords(mol)
    return {
        "name": name,
        "input": smiles,
        "canonical": Chem.MolToSmiles(mol),
        "molfile": Chem.MolToMolBlock(mol),
        "totalHydrogens": total_hydrogens(mol),
    }


def rotate(mol, angle):
    conformer = mol.GetConformer()
    for index in range(mol.GetNumAtoms()):
        p = conformer.GetAtomPosition(index)
        conformer.SetAtomPosition(
            index,
            Point3D(
                p.x * math.cos(angle) - p.y * math.sin(angle),
                p.x * math.sin(angle) + p.y * math.cos(angle),
                0.0,
            ),
        )


def stereo_variant(name, smiles, number, generator):
    """Atom order decides how the SMILES is walked, so shuffling it exercises
    the neighbour ordering that chirality marks depend on."""
    mol = Chem.MolFromSmiles(smiles)
    if mol is None:
        raise ValueError(f"RDKit could not read {name}: {smiles}")
    order = list(range(mol.GetNumAtoms()))
    if number > 0:
        generator.shuffle(order)
    mol = Chem.RenumberAtoms(mol, order)
    AllChem.Compute2DCoords(mol)
    if number > 0:
        rotate(mol, generator.uniform(0, 2 * math.pi))

    molfile = Chem.MolToMolBlock(mol)
    canonical = Chem.MolToSmiles(Chem.MolFromSmiles(smiles))
    reread = Chem.MolToSmiles(Chem.MolFromMolBlock(molfile))
    if reread != canonical:
        raise ValueError(f"RDKit lost {name} in its own molfile: {reread}")
    return {
        "name": f"{name} (variant {number})",
        "input": smiles,
        "canonical": canonical,
        "molfile": molfile,
        "totalHydrogens": total_hydrogens(mol),
    }


def main():
    output = Path(sys.argv[1]) if len(sys.argv) > 1 else OUTPUT
    variants = int(sys.argv[2]) if len(sys.argv) > 2 else DEFAULT_STEREO_VARIANTS
    generator = random.Random(20261106)

    fixtures = [fixture(name, smiles) for name, smiles in STRUCTURES.items()]
    fixtures += [
        stereo_variant(name, smiles, number, generator)
        for name, smiles in STEREO_STRUCTURES.items()
        for number in range(variants)
    ]
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(fixtures, indent=1) + "\n", encoding="utf-8")
    print(f"Wrote {len(fixtures)} fixtures to {output}")


if __name__ == "__main__":
    main()

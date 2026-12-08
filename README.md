<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/icon/chemkova-dark.svg">
    <img src="design/icon/chemkova.svg" alt="ChemKova's icon: a curved fishhook arrow from a green dot" width="112" height="112">
  </picture>
</p>

<h1 align="center">ChemKova</h1>

<p align="center">
  <b>Draw chemical structures, right away.</b><br>
  A free, open-source program for structures and reaction schemes in the style of the American Chemical Society.
</p>

<p align="center">
  <a href="https://github.com/emXXina/ChemKova/releases/latest"><b>Download</b></a> ·
  <a href="https://chemkova.com">Website</a> ·
  <a href="https://github.com/emXXina/ChemKova/issues">Report a problem</a> ·
  <a href="https://github.com/emXXina/ChemKova/discussions">Discussions</a>
</p>

<p align="center"><i>Covalent bonds share their electrons. ChemKova shares its code.</i></p>

---

## Get started

ChemKova runs on **Windows** and **Linux** and costs nothing. There's nothing to install: download it, unpack it, and start drawing.

**Windows** (64-bit, Windows 10 or newer)

1. Download `chemkova-<version>-windows-x64.zip` from the [latest release](https://github.com/emXXina/ChemKova/releases/latest).
2. Unzip it anywhere, for example into your Documents folder.
3. Double-click `chemkova.exe`.

Windows may say it "protected your PC", as ChemKova isn't signed yet. Click **More info**, then **Run anyway**. It only asks the first time.

**Linux** (64-bit, Ubuntu 22.04 or newer, or a similarly recent distribution)

1. Download `chemkova-<version>-linux-x64.tar.gz` from the [latest release](https://github.com/emXXina/ChemKova/releases/latest).
2. Unpack it, for example with `tar xzf chemkova-*-linux-x64.tar.gz`.
3. Run `chemkova` in the unpacked folder.

If Arial or Liberation Sans is missing, ChemKova says so and names the command that installs it, so labels in shared files and exports are spaced correctly.

ChemKova tells you itself when a new version is out. Other platforms, touch screens and a German interface are planned.

## Why ChemKova?

ChemKova is being built for a university chemistry faculty, as a free alternative to programs such as ChemDraw. It puts the workflow first: no tool modes to switch between, no popups telling you that something worked. Open it and draw.

- **Click and drag, that's it.** Click to place atoms and extend chains, drag for bonds, click a bond to change its order. Keyboard shortcuts make it faster but are never required, and Help → How to Do What? lists every click, drag and key.
- **Journal-ready ACS style.** Bonds snap to 15° steps and the standard length, with the ACS 1996 settings for lengths, widths and labels.
- **Rings and templates.** Rings from three to eight atoms snap onto bonds and atoms (or press 3 to 8). Chairs, boats and envelopes, and your own structures saved as templates.
- **Every bond you need.** Wedges, hashes, wavy, bold, perspective, dashed, partial and delocalised bonds.
- **Labels that know their chemistry.** Type OMe, Boc, CO₂Me or CH₂OH: groups turn to face their bond, so OMe becomes MeO on the left, and Expand draws them as atoms in one step. Save your own abbreviations, such as Fmoc, and they work the same.
- **Gentle warnings.** ChemKova never stops you drawing. A carbon with five bonds is marked in light orange with a plain-language note, and you decide. Drawing something unusual on purpose? Turn them off.
- **Reaction schemes and mechanisms.** Reaction, equilibrium, resonance and retrosynthesis arrows, freely curved arrows and fishhooks, lone pairs and radicals, reaction pluses, reagents on arrows, brackets and transition states, compound numbers in Arabic or Roman numerals, and formula captions with molar masses.
- **Catalytic cycles.** Join structures with arrows back round to the first, and Make Round lays them out evenly on a circle. Branched arrows bring substrates in and take products out.
- **Copy, paste, done.** Select, press Ctrl+C, and press Ctrl+V in Word, PowerPoint or a chat: no export dialog, no files. Word and PowerPoint get sharp vector images that stay crisp at any zoom.
- **PDFs that fit your drawing.** A PDF export is one page cropped to the structure, so it drops straight into LaTeX with `\includegraphics` or onto a slide without cropping.
- **Into any other program.** Export as SVG, PNG or JPG at ACS sizes, as SMILES with stereochemistry for RDKit and Python, or as a molfile for other chemistry programs.
- **Picks up where you left off.** Close ChemKova and it reopens with your drawing, its unsaved changes and its full undo history.

## Have your say

ChemKova is in early development, and what it becomes depends on the people who use it. You don't need to know anything about programming to help.

- **Something doesn't work, or looks wrong?** [Open an issue](https://github.com/emXXina/ChemKova/issues/new). Say what you did, what you expected and what happened instead, with your ChemKova version and operating system. A screenshot or the `.chemkova` file helps a lot.
- **Missing a feature?** Open an issue for it too, and say what you'd use it for.
- **Questions, ideas, or just want to share what you drew?** Join the [Discussions](https://github.com/emXXina/ChemKova/discussions).
- **Want to fix or build something yourself?** Pull requests are welcome; see [For developers](#for-developers) below.

You need a free GitHub account to write. The [roadmap](ROADMAP.md) shows what's done and what's planned.

---

## For developers

ChemKova is written in [Dart](https://dart.dev) with [Flutter](https://flutter.dev), from a single codebase for every platform. Pull requests are as welcome as issues. For anything bigger than a small fix, open an issue first so we can agree on the approach before you spend time on it.

### Repository layout

| Folder | What's in it |
|---|---|
| [`apps/chemkova`](apps/chemkova) | The Flutter app. `lib/src/editor/` holds the editing logic, the ACS style and the drawing list, with no Flutter imports, so tools stay independent of the input device and the same drawing list feeds the screen and every export. `lib/src/ui/` holds the widgets. |
| [`packages/chemkova_core`](packages/chemkova_core) | The chemistry, in pure Dart: elements, molecules, valence, stereochemistry, ring perception, Hückel aromaticity, molecular formulas, and reading and writing SMILES, molfiles and `.chemkova` files. |
| [`website`](website) | The landing page at chemkova.com: plain HTML and CSS, in English and German. |
| [`design/icon`](design/icon) | The icon, as SVG, and a 1024 px PNG avatar. |
| [`docs`](docs) | [How each feature behaves](docs/editor-reference.md), and [how releases are made](docs/releasing.md). |

### Building from source

You need Flutter on the `stable` channel. On Windows, building also needs Developer Mode, as Flutter links plugins with symbolic links. On Linux, `flutter doctor` lists the GTK development packages it needs.

```bash
cd apps/chemkova
flutter pub get
flutter run -d windows   # or: flutter run -d linux
flutter analyze
flutter test
```

The chemistry core is a plain Dart package:

```bash
cd packages/chemkova_core
dart pub get
dart test
```

Its SMILES and stereochemistry are also checked against [RDKit](https://www.rdkit.org), which is used only for development and never ships with ChemKova:

```bash
python3 -m venv .venv
.venv/bin/pip install -r tool/rdkit/requirements.txt
dart run tool/export_conformance.dart | .venv/bin/python tool/rdkit/verify.py
```

### A few design decisions

- **ACS style throughout:** bond length 14.4 pt, line width 0.6 pt, bold width 2 pt, bond spacing 18% of the bond length, labels in Arial or Helvetica at 10 pt.
- **`.chemkova` files** are versioned JSON, so they can hold what molfiles can't: texts, arrows, brackets and layout. Every new version still reads all earlier files.
- **Saving and exporting are kept apart:** Save only ever writes `.chemkova`, and every other format is an export, which leaves the drawing's file and unsaved changes alone.
- **Ready for touch:** nothing needs hover or a right-click, so touch support can come without rewriting the tools.

[`CLAUDE.md`](CLAUDE.md) has the full list of requirements and conventions.

## Acknowledgements

Thanks to W. Finn P. Peters (B.Sc. in Chemistry, TU Berlin) for advice on the chemistry.

## License

Copyright (C) 2026 M. Pauline Peters

ChemKova is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. It is distributed in the hope that it will be useful, but without any warranty; see [`LICENSE`](LICENSE) for details.

The screenshots and videos in `website/public/assets/` are licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), so they can be used in lectures or course materials, with credit to M. Pauline Peters. The name ChemKova and its logo aren't covered by either license: all rights reserved. [`REUSE.toml`](REUSE.toml) says which file is under which license.

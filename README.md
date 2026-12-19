<p align="left">ᴅᴇ <a href="#deutsch">Deutsche Version weiter unten</a></p>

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
  <a href="https://chemkova.com/roadmap/new?type=bug">Report a problem</a> ·
  <a href="https://chemkova.com/roadmap">Roadmap &amp; Ideas</a> ·
  <a href="https://github.com/emXXina/ChemKova/discussions">Discussions</a>
</p>

<p align="center"><i>Covalent bonds share their electrons. ChemKova shares its code.</i></p>

---

## Get started

ChemKova runs on **Windows**, **macOS** and **Linux** and costs nothing. There's nothing to install: download it, unpack it, and start drawing.

**Windows** (64-bit, Windows 10 or newer)

1. Download `chemkova-<version>-windows-x64.zip` from the [latest release](https://github.com/emXXina/ChemKova/releases/latest).
2. Unzip it anywhere, for example into your Documents folder.
3. Double-click `chemkova.exe`.

Windows may say it "protected your PC", as ChemKova isn't signed yet. Click **More info**, then **Run anyway**. It only asks the first time.

**macOS** (macOS 12 Monterey or newer, Apple silicon or Intel)

1. Download `chemkova-<version>-macos-universal.zip` from the [latest release](https://github.com/emXXina/ChemKova/releases/latest).
2. Double-click it to unpack, and move `ChemKova.app` into Applications, or anywhere else.
3. Double-click `ChemKova.app`.

macOS says it can't verify ChemKova, as it isn't signed yet. Click **Done**, open **System Settings → Privacy & Security** and click **Open Anyway** beside the note about ChemKova. It only asks the first time.

**Linux** (64-bit, Ubuntu 22.04 or newer, or a similarly recent distribution)

1. Download `chemkova-<version>-linux-x64.tar.gz` from the [latest release](https://github.com/emXXina/ChemKova/releases/latest).
2. Unpack it, for example with `tar xzf chemkova-*-linux-x64.tar.gz`.
3. Run `chemkova` in the unpacked folder.

If Arial or Liberation Sans is missing, ChemKova says so and names the command that installs it, so labels in shared files and exports are spaced correctly.

ChemKova tells you itself when a new version is out. Other platforms, touch screens and a German interface are planned.

## Why ChemKova?

ChemKova is made for everyone who draws chemistry, from first-semester students to research groups.

- **Click and drag, that's it.** Click to place atoms and extend chains, drag for bonds, click a bond to change its order. Keyboard shortcuts make it faster but are never required, and Help → How to Do What? lists every click, drag and key.
- **Journal-ready ACS style.** Bonds snap to 15° steps and the standard length, with the ACS 1996 settings for lengths, widths and labels.
- **Rings and templates.** Rings from three to eight atoms snap onto bonds and atoms (or press 3 to 8). Chairs, boats and envelopes, and your own structures saved as templates.
- **Every bond you need.** Wedges, hashes, wavy, bold, perspective and delocalised bonds, and partial bonds, dashed for transition states and dotted for hydrogen bonds.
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

- **Something doesn't work, or looks wrong?** [Report a problem](https://chemkova.com/roadmap/new?type=bug) on the website, or use Help → Report a Problem in ChemKova, which fills in your version and system. Say what you did, what you expected and what happened instead. A screenshot or the `.chemkova` file helps a lot.
- **Missing a feature?** [Suggest an idea](https://chemkova.com/roadmap/new), say what you'd use it for, and vote for the ideas you'd like most on [Roadmap & Ideas](https://chemkova.com/roadmap).
- **Questions, ideas, or just want to share what you drew?** Join the [Discussions](https://github.com/emXXina/ChemKova/discussions).
- **Want to fix or build something yourself?** Pull requests are welcome; see [For developers](#for-developers) below.

Reports and ideas need no account; the Discussions and pull requests need a free GitHub account. You can write in English or German. [Roadmap & Ideas](https://chemkova.com/roadmap) shows what's planned and what's done, and [KNOWN-LIMITATIONS.md](KNOWN-LIMITATIONS.md) lists what ChemKova can't do yet.

---
---

<a id="deutsch"></a>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/icon/chemkova-dark.svg">
    <img src="design/icon/chemkova.svg" alt="Das Icon von ChemKova: ein gebogener Halbpfeil, der von einem grünen Punkt ausgeht" width="112" height="112">
  </picture>
</p>

<h1 align="center">ChemKova</h1>

<p align="center">
  <b>Chemische Strukturen zeichnen. Einfach loslegen.</b><br>
  Ein kostenloses Open-Source-Programm für Strukturen und Reaktionsschemata im Stil der American Chemical Society.
</p>

<p align="center">
  <a href="https://github.com/emXXina/ChemKova/releases/latest"><b>Herunterladen</b></a> ·
  <a href="https://chemkova.com/de/index.html">Website</a> ·
  <a href="https://chemkova.com/de/roadmap/new?type=bug">Problem melden</a> ·
  <a href="https://chemkova.com/de/roadmap">Roadmap &amp; Ideen</a> ·
  <a href="https://github.com/emXXina/ChemKova/discussions">Discussions</a>
</p>

<p align="center"><i>Kovalente Bindungen teilen ihre Elektronen. ChemKova teilt ihren Code.</i></p>

---

## Loslegen

ChemKova läuft unter **Windows**, **macOS** und **Linux** und kostet nichts. Installieren musst du nichts: herunterladen, entpacken und loszeichnen.

**Windows** (64 Bit, Windows 10 oder neuer)

1. Lade `chemkova-<version>-windows-x64.zip` aus dem [neuesten Release](https://github.com/emXXina/ChemKova/releases/latest) herunter.
2. Entpacke es irgendwohin, etwa in deinen Dokumente-Ordner.
3. Doppelklicke `chemkova.exe`.

Windows meldet vielleicht, es habe „den PC geschützt“, da ChemKova noch nicht signiert ist. Klick auf **Weitere Informationen**, dann auf **Trotzdem ausführen**. Das fragt Windows nur beim ersten Mal.

**macOS** (macOS 12 Monterey oder neuer, Apple Silicon oder Intel)

1. Lade `chemkova-<version>-macos-universal.zip` aus dem [neuesten Release](https://github.com/emXXina/ChemKova/releases/latest) herunter.
2. Doppelklicke es zum Entpacken und schieb `ChemKova.app` in den Programme-Ordner oder irgendwohin sonst.
3. Doppelklicke `ChemKova.app`.

macOS meldet, es könne ChemKova nicht überprüfen, da ChemKova noch nicht signiert ist. Klick auf **Fertig**, öffne **Systemeinstellungen → Datenschutz & Sicherheit** und klick dort neben dem Hinweis zu ChemKova auf **Dennoch öffnen**. Das fragt macOS nur beim ersten Mal.

**Linux** (64 Bit, Ubuntu 22.04 oder neuer, oder eine ähnlich aktuelle Distribution)

1. Lade `chemkova-<version>-linux-x64.tar.gz` aus dem [neuesten Release](https://github.com/emXXina/ChemKova/releases/latest) herunter.
2. Entpacke es, etwa mit `tar xzf chemkova-*-linux-x64.tar.gz`.
3. Starte `chemkova` im entpackten Ordner.

Fehlt Arial oder Liberation Sans, sagt ChemKova Bescheid und nennt den Befehl, der die Schrift installiert, damit Beschriftungen in geteilten Dateien und Exporten richtig gesetzt sind.

ChemKova sagt selbst Bescheid, wenn eine neue Version erscheint. Die Oberfläche ist bisher auf Englisch; eine deutsche ist geplant, ebenso weitere Plattformen und Touchscreens.

## Warum ChemKova?

ChemKova ist für alle gemacht, die Chemie zeichnen, vom ersten Semester bis zur Forschungsgruppe.

- **Klicken und ziehen, mehr nicht.** Klicken setzt Atome und verlängert Ketten, Ziehen zeichnet Bindungen, ein Klick auf eine Bindung ändert ihre Ordnung. Tastenkürzel machen es schneller, sind aber nie nötig, und Help → How to Do What? listet jeden Klick, jedes Ziehen und jede Taste auf.
- **ACS-Stil, bereit für die Fachzeitschrift.** Bindungen rasten in 15°-Schritten und auf der Standardlänge ein, mit den ACS-1996-Einstellungen für Längen, Breiten und Beschriftungen.
- **Ringe und Vorlagen.** Ringe aus drei bis acht Atomen rasten an Bindungen und Atomen ein (oder drück 3 bis 8). Sessel, Wannen und Briefumschläge, und eigene Strukturen als Vorlagen.
- **Jede Bindung, die du brauchst.** Keile, Schraffuren, Wellenlinien, fette, perspektivische und delokalisierte Bindungen, und partielle Bindungen, gestrichelt für Übergangszustände und gepunktet für Wasserstoffbrücken.
- **Beschriftungen, die ihre Chemie kennen.** Tipp OMe, Boc, CO₂Me oder CH₂OH: Gruppen drehen sich zu ihrer Bindung, sodass OMe links zu MeO wird, und Expand zeichnet sie in einem Schritt als Atome. Speichere eigene Abkürzungen wie Fmoc, und sie funktionieren genauso.
- **Sanfte Warnungen.** ChemKova hält dich nie vom Zeichnen ab. Ein Kohlenstoff mit fünf Bindungen wird hellorange markiert, mit einem Hinweis in einfachen Worten, und du entscheidest. Zeichnest du absichtlich etwas Ungewöhnliches? Schalte sie aus.
- **Reaktionsschemata und Mechanismen.** Reaktions-, Gleichgewichts-, Mesomerie- und Retrosynthesepfeile, frei gebogene Pfeile und Halbpfeile, freie Elektronenpaare und Radikale, Pluszeichen zwischen Edukten und Produkten, Reagenzien auf Pfeilen, Klammern und Übergangszustände, Verbindungsnummern in arabischen oder römischen Ziffern, und Summenformeln mit molaren Massen unter den Strukturen.
- **Katalysezyklen.** Verbinde Strukturen mit Pfeilen bis zurück zur ersten, und Make Round verteilt sie gleichmäßig auf einem Kreis. Verzweigte Pfeile bringen Substrate hinein und Produkte hinaus.
- **Kopieren, einfügen, fertig.** Auswählen, Strg+C drücken und mit Strg+V in Word, PowerPoint oder einen Chat einfügen: kein Exportdialog, keine Dateien. Word und PowerPoint bekommen Vektorgrafiken, die bei jedem Zoom scharf bleiben.
- **PDFs, die zur Zeichnung passen.** Ein PDF-Export ist eine Seite, auf die Struktur zugeschnitten, und kommt so ohne Zuschneiden mit `\includegraphics` in LaTeX oder auf eine Folie.
- **In jedes andere Programm.** Export als SVG, PNG oder JPG in ACS-Größen, als SMILES mit Stereochemie für RDKit und Python oder als Molfile für andere Chemieprogramme.
- **Macht weiter, wo du aufgehört hast.** Schließ ChemKova, und es öffnet sich wieder mit deiner Zeichnung, ihren ungespeicherten Änderungen und dem ganzen Rückgängig-Verlauf.

## Mitreden

ChemKova steckt noch in den Anfängen, und was daraus wird, hängt von den Leuten ab, die damit zeichnen. Um zu helfen, musst du nichts übers Programmieren wissen.

- **Etwas funktioniert nicht oder sieht falsch aus?** [Melde das Problem](https://chemkova.com/de/roadmap/new?type=bug) auf der Website, oder nimm in ChemKova Help → Report a Problem, das deine Version und dein System schon einträgt. Schreib, was du getan hast, was du erwartet hast und was stattdessen passiert ist. Ein Screenshot oder die `.chemkova`-Datei hilft sehr.
- **Dir fehlt eine Funktion?** [Schlag eine Idee vor](https://chemkova.com/de/roadmap/new), schreib, wofür du sie brauchen würdest, und stimm auf [Roadmap & Ideen](https://chemkova.com/de/roadmap) für die Ideen, die du dir am meisten wünschst.
- **Fragen, Ideen, oder willst du einfach zeigen, was du gezeichnet hast?** Komm in die [Discussions](https://github.com/emXXina/ChemKova/discussions).
- **Willst du selbst etwas reparieren oder bauen?** Pull Requests sind willkommen; mehr dazu unter [For developers](#for-developers) (auf Englisch).

Für Meldungen und Ideen brauchst du kein Konto; für die Discussions und Pull Requests ein kostenloses GitHub-Konto. Du kannst auf Deutsch oder Englisch schreiben. [Roadmap & Ideen](https://chemkova.com/de/roadmap) zeigt, was geplant und was fertig ist, und [KNOWN-LIMITATIONS.md](KNOWN-LIMITATIONS.md) (auf Englisch) listet, was ChemKova noch nicht kann.


---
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

You need Flutter on the `stable` channel. On Windows, building also needs Developer Mode, as Flutter links plugins with symbolic links. On Linux, `flutter doctor` lists the GTK development packages it needs. On macOS it needs Xcode. The releases are built by GitHub Actions for all three (`.github/workflows/windows.yml`, `linux.yml` and `macos.yml`), the Linux one in an Ubuntu 22.04 container so it runs on older distributions too; `docs/releasing.md` describes the steps.

```bash
cd apps/chemkova
flutter pub get
flutter run -d windows   # or: flutter run -d linux, flutter run -d macos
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

---
---

## Acknowledgements

Thanks to W. Finn P. Peters (B.Sc. in Chemistry, TU Berlin) for advice on the chemistry.

## License

Copyright (C) 2026 M. Pauline Peters

ChemKova is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. It is distributed in the hope that it will be useful, but without any warranty; see [`LICENSE`](LICENSE) for details.

The screenshots and videos in `website/public/assets/` are licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), so they can be used in lectures or course materials, with credit to M. Pauline Peters. The name ChemKova and its logo aren't covered by either license: all rights reserved. [`REUSE.toml`](REUSE.toml) says which file is under which license.

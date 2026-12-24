# CLAUDE.md

Guidance for Claude Code (claude.ai/code) when working in this repository. It's written for people too, and says what ChemKova is and how to work on it.

It's read with every request, so it keeps to rules and pointers. Details live in `docs/`, read when a task needs them; find a section by its `## ` heading rather than reading a whole file:

- `docs/editor-reference.md`: how the editor behaves, feature by feature. Read a feature's section before changing or explaining it, and update it when the behaviour changes.
- `docs/building.md`: commands for Windows, Linux (WSL), macOS (GitHub Actions) and the core, with release builds.
- `docs/releasing.md`: the order of a release.
- `docs/dependencies.md`: the approved dependencies and why.
- `docs/file-format.md`: `Document`, the `.chemkova` format's versions and fields.
- `docs/website.md`: the landing page, stats and Roadmap & Ideas server.

Keep this file and those docs up to date as decisions are made, and put new detail in `docs/` rather than here. Planned features live on Roadmap & Ideas (<https://chemkova.com/roadmap>, see `website/roadmap/`), which only the owner can change, signed in on the site. When work finishes an item, Claude says so at the end and suggests a done comment naming the commits; when a new feature or task comes up, it suggests adding an item. Known limitations are in `KNOWN-LIMITATIONS.md`; add them there as they come up. It says only what goes wrong, never what's planned, and its entries are open problems to solve, not decisions to build on.

## What ChemKova is

ChemKova is a chemical structure drawing app, planned as an alternative to ChemSketch for a university chemistry faculty.

- **Name:** "ChemKova", from Kovalenz, the bond whose atoms share electrons.
- **Motivation for the name:** "Covalent bonds share their electrons. ChemKova shares its code."

## Product requirements

- **Workflow first:** keep most of ChemSketch's features, but prioritise a seamless, easy-to-use workflow. Users should be able to start drawing right away.
- **Keyboard shortcuts:** these speed up the workflow but stay optional, so everything must also work without them.
- **No tool modes,** such as an eraser: users shouldn't have to keep track of which mode they're in.
- **Quiet interface:** no messages or popups confirming that something worked. Show them only for errors or when the user has to decide something, such as discarding unsaved changes.
- **Popups use pictures:** buttons in the popups on the canvas are pictures by default, as a picture is quicker to find at a glance than a word, and the popups stay short instead of growing too wide for a laptop screen as text buttons did. Each picture and tooltip is defined in `PopupButtons` (`lib/src/ui/popup_buttons.dart`), and Help → Popup Buttons lists them from `popupButtonSections` there, for touch screens that can't hover; a new popup button goes into both. Each picture shows what it does or makes, where possible drawn by the renderer as the drawing would show it (bonds, rings, arrows, brackets, captions, text styles), or else the icon every program uses (copy, cut, paste, text, broken link, trash can). Its tooltip names it, with a short explanation and its shortcut, such as "Copy (Ctrl+C)", and tests find it by that tooltip. Pictures that don't apply are usually greyed out rather than left out, so a popup keeps its shape. Text stays only where a picture can't say it:
  - names that are the point, such as the atom popup's readings of Ac as the acetyl group or actinium,
  - commands whose result differs every time, such as the atom popup's Expand and Add Definition.
- **Text labels elsewhere:** outside the popups, commands show their names as text, for example in menus. Icons alone aren't enough there, and hover tooltips don't count as an explanation. The only exceptions are things everyone knows and looks for:
  - the undo and redo arrows,
  - the bell beside them, which lists notices such as new versions,
  - the red record dot after the bell, which opens the Presenting and Recording panel, and the stop square with the time it turns into,
  - the × that closes the Presenting and Recording panel,
  - the − and + buttons beside the zoom percentage,
  - the four small arrows below them, which move the view,
  - the ⓘ button that shows an option's details,
  - the selection's rotation handle, and the small + beside an arrow's end handles, which joins one more item to that end,
  - the ⌄ button that scrolls a list down,
  - the small tab with an arrow beside the Templates panel, which hides it and shows it again,
  - templates, such as the ring pictures in the Templates panel, which show what they place, under a text heading.
- **Links to websites:** every button or link that opens a website shows the outgoing-link icon (↗ in a box) after its name, so it's clear before the click that the browser opens: Report a Problem, Privacy Notice, Impressum, the links in notices and in warnings. Use `OutgoingLinkIcon` or `OutgoingLinkLabel` (`lib/src/ui/outgoing_link.dart`), as a menu's `trailingIcon` or after a button's label. Opening a folder isn't a website and gets none.
- **Selectable text:** text that's there to be read, such as warnings, messages, dialogs and Export As, can be selected and copied. Wrap it in `CopyableArea` (`lib/src/ui/copyable_area.dart`), which also keeps Ctrl+C on the text and gives the drawing its keys back after a click elsewhere. Menus, buttons on the canvas and the hover card are left out.
- **Languages:** English and German. The UI is English-only for now, with German planned on Roadmap & Ideas, so keep UI text easy to find and translate. The README has a German version below the English one, for everything except For developers, with the thanks and a line pointing to the License; keep both in step.
- **Export formats:** PDF, vector graphics, PNG, JPG, and SMILES (for use from Python).
- **Platforms:** all devices eventually, using a single Flutter (Dart) codebase. Windows came first, then Linux and macOS; the macOS app is built on GitHub's Mac runners, as there's no Mac here (see "App on macOS" below).
- **Touch support:** comes later, but design for it now. Don't make hover or right-click the only way to do something, and keep tool logic independent of the input device.
- **Drawing style:** American Chemical Society (ACS) style, with the ACS Document 1996 settings, checked against Wikipedia's chemistry structure drawing guide, Revvity (ChemDraw) support and ChemAxon's documentation:

  | Setting | Value |
  |---|---|
  | Bond length | 14.4 pt |
  | Line width | 0.6 pt |
  | Bold width | 2 pt |
  | Bond spacing | 18% of bond length |
  | Hash spacing | 2.5 pt |
  | Margin width | 1.6 pt |
  | Chain angle | 120° |
  | Labels | Arial or Helvetica, 10 pt |

## Working rules

### Code style

- **Comments:** don't write comments for obvious things. Assume the reader can read code, and only explain what it can't show, such as a non-obvious reason, a format quirk, or a chemistry rule.
- **License headers:** every source file written for ChemKova starts with these two lines, in the file's comment syntax (`#` for Python and PowerShell), then a blank line:
  ```
  // SPDX-FileCopyrightText: 2026 M. Pauline Peters
  // SPDX-License-Identifier: GPL-3.0-or-later
  ```
  Files from Flutter's Windows template (`main.cpp`, `flutter_window.*`, `win32_window.*`, `utils.*`, `resource.h`), Linux template (`main.cc`, `my_application.*`) and macOS template (`AppDelegate.swift`, `MainFlutterWindow.swift`, `RunnerTests.swift`, `Info.plist`, `MainMenu.xib`, the entitlements, the xcconfigs and the Xcode project), and generated files (`windows/flutter/`, `linux/flutter/`, `macos/Flutter/`), don't get one, as they aren't the user's own work.

### Help menu

Help → How to Do What? lists every way to work with the app (`helpSections` in `lib/src/ui/help_dialog.dart`). A feature that adds or changes a click, drag, key or shortcut also adds or changes its entry there, in the same commit, as for its section in `docs/editor-reference.md`. Help → Popup Buttons lists the popups' pictures with their tooltips (`popupButtonSections` in `lib/src/ui/popup_buttons.dart`), so a new popup button is added there too.

### Internet access

Internet access can be granted, but ask the user for permission first each time, saying what to search or fetch and why; without it, ask the user for the outside information instead. Also ask before any command that downloads (`pub get` with new packages, `pip install`, …) and name the package, so a hallucinated name can't pull in malware.

### Business model and license

- ChemKova is a personal project, and the user, M. Pauline Peters, owns the code.
- It's licensed under GPL-3.0-or-later (`LICENSE` at the root, and the README's License section). That keeps dual licensing open without offering it yet: don't mention other licenses or paid services in the README or other public text until the user decides to. Voluntary support through Ko-fi is different (`docs/website.md`), as a plain link only.
- The potential revenue sources are feature sponsoring, service and support contracts, and dual licensing.
- Pull requests are as welcome as issues. Each one is outside code, so the "Outside code" rule below applies before merging.
- The repo is on GitHub as `emXXina/ChemKova`, and commits use the user's GitHub noreply address, never a personal one.

### Dependencies and licensing

- **Shipped dependencies:** MIT, BSD, and Apache 2.0 packages can be added without asking. Confirm the license first, including for packages they depend on, and list each one in `docs/dependencies.md`.
- **Any other license:** check with the user first, including LGPL, MPL, GPL, AGPL, and unclear or missing licenses.
- **Development-only tools:** tools that don't ship with the app, such as RDKit for tests, don't count as shipped dependencies. Keep them out of the app and its distributed builds.
- **Outside code:** check with the user before accepting any, because dual licensing requires the right to relicense all of the code.
- **Releases** are built with Visual Studio's Stable channel only, never Insiders or preview components, because of the Visual C++ runtime they ship (`docs/dependencies.md`).

## Commands

Claude Code runs without a sandbox since 2026-12-13, so it works from native Windows as well as from WSL, and runs each clone's checks itself. Without the sandbox nothing blocks the internet, so ask for permission as the Internet access rule above says.

There are two clones of the repository: one on Windows, and one in WSL's own filesystem at `~/ChemKova` for Linux development. Each has its own `.dart_tool/` and `build/`, because `pub get` writes absolute paths that the other side can't read. Keep them in step through GitHub, and run each clone's commands on its own side.

Details, release builds and the WSL and macOS specifics are in `docs/building.md`.

- **Windows** (`apps/chemkova`, PowerShell): Claude Code runs `flutter analyze` itself, and the tests only under the memory cap: `powershell -NoProfile -File tool\capped.ps1 flutter test <file>` for single files, or `.\tool\check.ps1 -NoRun` for everything, which writes `apps/chemkova/build/check.log` (read it instead of asking for output). **Never run a bare `flutter test` or `dart test` on Windows,** above all not for a throwaway probe: one in an endless loop took all the memory and crashed Windows on 2026-12-19. A probe also writes each input to a file, flushed, before using it, and a test that hung or hit the cap isn't run again until its cause is found. The user starts the app and makes the releases. When ChemKova feels laggy, run the frame benchmark first (`benchmark/frames.dart`).
- **Linux** (`apps/chemkova` in the WSL clone `~/ChemKova`): `flutter analyze`, `flutter test`, `flutter build linux --debug`. Never make release builds in that clone directly: `tool/build-linux-release.sh` builds them in Ubuntu 22.04.
- **macOS**: built only on GitHub's Mac runners (`.github/workflows/macos.yml`); nothing in `macos/` can be checked here.
- **Core** (`packages/chemkova_core`, WSL): `export PUB_CACHE="$PWD/.pub-cache"`, then `dart analyze` and `dart test`; RDKit checks are development-only.

## Architecture

### `apps/chemkova`: the Flutter app

It depends on `chemkova_core` by path.

- `lib/src/editor/`: editing logic, ACS style, and the drawing list. No Flutter imports, so tools stay independent of the input device and the drawing list can feed both the screen and exports.
- `lib/src/ui/`: Flutter widgets that turn pointer events into editor calls and paint the drawing list.

#### Keeping frames fast

Every pointer move rebuilds the screen, which asks the editor for the drawing, the warnings and what's highlighted. That stays cheap only because what's worked out is kept, so keep to these when changing the editor:

- `Document`, `Molecule`, texts and arrows are immutable, so results are kept per object (`LayoutCache` in `lib/src/editor/layout_cache.dart`, an `Expando` with a version): labels, label boxes, text boxes, warnings, legends, attached-text layouts. A result that depends on a global setting must have that setting bump the version (`bondEndLabels` calls `labelsChanged()`, the core's groups raise `groupsVersion`) or be part of the key.
- A drag makes a new `Molecule` with every frame, so what an atom or a bond gets from its own structure alone (atom boxes, where bonds end at labels, electron pairs' places, warnings) is kept per structure instead (`StructureCache` there): a structure keeps its key while its atoms and bonds are the same objects. Use it only for values nothing outside the structure changes; debug builds work a kept value out again every sixteenth time and fail when it differs.
- `Editor._pendingDocument()` and `_render` keep their last result while their inputs are identical (`_pendingInputs`). **Any new field of `Editor` that the pending document or the drawing list reads must be added to `_pendingInputs`,** or the screen shows a stale drawing; mutate nothing in place that's listed there.
- Copies of a `Document` keep the maps that didn't change (`Document._copy`), and `Molecule.replaceAtoms` moves many atoms at once without rebuilding the bonds; use it rather than `replaceAtom` in a loop.
- Anchored arrows keep the curve found for them while nothing near it changed (`_clearings` in `anchored_arrows.dart`); `test/editor/kept_layout_test.dart` checks kept layouts equal fresh ones.
- `DrawingPainter` repaints only when the drawing list changed (`shouldRepaint` compares the ops by identity), so return the same op objects for the same drawing.
- The session is written 300 ms after each change with the whole undo history; `Session.encode` keeps each drawing's JSON, so only new steps are encoded.

### `packages/chemkova_core`: the chemistry

A pure Dart package with no Flutter dependency.

- `lib/src/`: the chemistry model (`chemical_element.dart`, `molecule.dart`, `stereo.dart`, `valence.dart`, `conjugation.dart` for rings, aromaticity and conjugated systems, `formula.dart` for molecular formulas and molar masses, and `same_structure.dart` for telling whether two drawn structures are the same compound), and the document that holds a molecule with its texts, arrows and brackets (`document.dart`).
- `lib/src/formats/`: conversion to and from outside data (`chemkova_file.dart`, `molfile.dart`, `smiles.dart`). New file formats go here.
- `test/`: mirrors the `lib/src/` layout.
- `tool/rdkit/`: development-only checks against RDKit.

### `website/`: the landing page

Plain HTML and CSS in `website/public/`, English and German, loading nothing from other servers and setting no cookies for visitors; Roadmap & Ideas is a Node.js server in `website/roadmap/` with no outside packages. Feature texts must match the app, both languages stay in step, and the privacy notice changes with anything it describes. Details in `docs/website.md`.

### Coordinates

- `Molecule` positions use molfile coordinates (bond length 1.5, y up), which molfiles and the wedge-based stereo analysis rely on.
- Drawings use page coordinates in points (y down, as in SVG and PDF).
- `lib/src/editor/coordinates.dart` converts between them.

### Documents and the `.chemkova` format

- A `Document` (`lib/src/document.dart`) is the molecule with its texts, arrows and brackets, immutable like `Molecule`; `withMolecule` returns the document itself for its own molecule, which unsaved-changes checks rely on.
- `.chemkova` is versioned JSON. Readers must keep accepting every earlier version (the fixed version 1 file's test guards that), and the session file's version goes up with it. Versions and fields so far are in `docs/file-format.md`; add new ones there.
- Molfiles, and CDXML later, are for exchange with other programs.

### Saving and exporting

- Only `.chemkova` is *saved*: Save and Save As write nothing else.
- Every other format is an *export* that may lose information. An export leaves the drawing's file and unsaved changes untouched.
- Opening a molfile gives an unsaved drawing, so Save never writes back into a lossy format.
- Details of each export are under "Exports" in `docs/editor-reference.md`.

## Status

Early development. Version 1.0.0, the first release, came out on 2026-12-08 for Windows and Linux, and the repository went public with it. The macOS build hasn't been tried on a Mac yet. The chemistry core covers SMILES stereochemistry for tetrahedral centres and double bonds, ring perception, Hückel aromaticity and conjugated systems; allenes, atropisomers and square-planar metals aren't covered. What's done and planned is on Roadmap & Ideas; metal complexes, dative bonds and ligands in labels are on hold there for now.

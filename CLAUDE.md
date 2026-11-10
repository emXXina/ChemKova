# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project status

Early development: the chemistry core exists and passes its tests, including SMILES stereochemistry for tetrahedral centres and double bonds. Allenes, atropisomers, and square-planar metals aren't covered. The Flutter app in `apps/covalence` draws carbon skeletons: click to place atoms or extend chains, drag for bonds snapped to 30° steps, and click a bond to cycle its order. Wedge, hash and wavy bonds are set from the bond's popup; a wedge's point marks the stereocentre, its `Bond.begin`, and choosing the selected Wedge or Hash again turns it around. Clicking a wedge or hash turns it around too, instead of cycling bond orders, because drawing it from the wrong atom is the common mistake; clicking a wavy bond changes nothing, and Single, Double or Triple in the popup makes a stereo bond plain again. Wedges are filled triangles (`PolygonOp`), as wide as a bold bond at their wide end; hashes and wavy bonds are thin lines. Labels put their hydrogens on the side away from the bonds, as in HO or H₃C when the bonds are on the right, with the element symbol still centred on the atom; free-text labels aren't flipped yet. Atoms with more bonds than their valence allows, or fewer because of typed hydrogens, get a light red highlight behind the atom or its label, shown on screen only, and a plain-language explanation in a panel below the canvas. The panel shows the first warning on one line, with Show all when there are more or when it's too long for the line; the full list wraps long warnings. A hydrogen with more than one bond is flagged too. The atom or bond under the pointer gets a light green highlight, shown on screen only, so it's clear it can be clicked, and keeps it while its popup or label field is open; hovering over an unlabelled carbon shows its label with implied hydrogens on that highlight, and holding or double-clicking an atom opens its label for typing another element or free text, which is kept as an alias with a warning, with a red trash can below it for deleting the atom. Clicking anywhere outside the label field, on the canvas, a menu or a button, applies it like Enter; Enter or a click away on an emptied field leaves the atom as it was, like Esc, with no error message; a click on the canvas only closes the field, without drawing. While a label is typed, its atom's warning highlight is left out, because it would fit the old label rather than the preview. Atoms have charges (`Atom.charge`; the core already handled them in valence, SMILES and molfiles). They're typed at the end of a label, such as NH4+, O- or Fe2+, where a count before the sign counts as the charge only after a lone element symbol, so NH4+ keeps its hydrogens; the label text writes it after the sign otherwise, as in CH2+2. The atom's popup has Charge + and Charge − before the trash can, which apply the typed label with the charge in one undo step and keep the field open, so a second click makes 2+; + and − over an atom do the same, element keys keep the charge, and Delete over a charge removes it. A charged carbon in a chain stays unlabelled, with a bare charge beside the vertex. Charges are `ChargeOp`s, laid out by `chargeShape` in `lib/src/editor/charge_layout.dart` with the label widths of each output, because the charge sits outside the whole label, as in NH₄⁺: a fixed radius around an unlabelled atom, a fixed gap around a label. Without a direction it goes to the upper right, after the label, or the nearest direction clear of the atom's bonds; dragging the charge turns it around its atom and keeps that as `Atom.chargeAngle` (degrees, molfile coordinates, saved in `.covalence` files, which older readers ignore). A charge right under the pointer wins over its atom, but the extra room around it, which makes the small sign easy to grab, counts only away from atoms. Signs are drawn as lines, not glyphs, so every export draws them alike; ACS settings don't size them, so they follow ChemDraw's look. Style → Circled Charges (a setting, `circledCharges`) draws them in circles (`CircleOp`), as many German textbooks do; ACS style writes them plain, so it's off by default. Holding or double-clicking a bond opens a popup with Single, Double, Triple, Wedge, Hash, Wavy and the trash can. Right-clicking an atom or bond opens the same popups, as an extra way for mouse users. Delete or Backspace deletes the atom or bond under the pointer. Pressing C, H, N, O, S, P, F or I, or B for Br and L for Cl, changes the atom under the pointer to that element, as typing it as its label would; the keys go to the label field instead while one is open. There are no tool modes such as an eraser, on purpose: users shouldn't have to keep track of which mode they're in. Deleting a bond also removes ends left as lone unlabelled carbons; deleting an atom leaves its neighbours. Undo and redo arrow buttons at the right of the menu bar (Ctrl+Z, Ctrl+Y, Ctrl+Shift+Z) step through the drawing's history. `Editor` keeps every earlier immutable molecule with no limit, clears the history on New and Open but not on Save, and adds no step for gestures or label changes that change nothing. The window title shows the file name, such as "*Untitled.covalence - Covalence", with * for unsaved changes; the Windows runner sets it through the `covalence/window` method channel (`lib/src/ui/window_title.dart`), because Flutter can't change a desktop window's title. Covalence reopens as it was closed, without asking to save: the drawing with its unsaved changes and full undo history, its file, the warnings setting, and the window's position and size. The screen saves this session 0.3 s after each change (`lib/src/editor/session.dart`, written by `lib/src/ui/session_store.dart` to `%APPDATA%\Covalence\sessions\`), and once more when the window closes. Several copies of Covalence may run at once, so each has its own session file, held with a lock file the operating system releases when the process ends, even in a crash; a starting Covalence reopens the newest session no running one holds, and a blank drawing deletes its session. If a session file can't be written, such as a read-only one, the session moves to a new file; a session that's out of date is deleted, or, if it can't be, marked by text in its lock file, and a starting Covalence never reopens it. If a session can't be saved, a red bar below the canvas says so, even with warnings turned off, and saving is retried every 5 s; the Windows runner keeps the window placement in the registry under `HKEY_CURRENT_USER\Software\Covalence` (`windows/runner/window_placement.cpp`). Tests pass no session store, so they never touch the real session. Closing asks Save, Don't Save or Cancel only when there are unsaved changes and the session couldn't keep them: its last save failed, even after one more try on closing, or there is no session store. Closing then also marks the session out of date, so the next start doesn't reopen an older state. File → Ask About Unsaved Changes When Closing makes closing ask whenever there are unsaved changes, for people who'd rather decide and for lab PCs that wipe the profile; Don't Save then saves the session as if the changes had been undone: the drawing as last saved, with the undo history up to there and nothing to redo. Only if that can't be saved is the session deleted, so the discarded changes never come back. Settings are shared by all windows of a user, unlike sessions: `lib/src/editor/settings.dart`, written by `lib/src/ui/settings_store.dart` to `%APPDATA%\Covalence\settings.json`, and read again when the File or Style menu or Export As opens and on closing, so a change in one window counts in the others. Next come further exports.

Wedges and hashes that `analyzeStereo` leaves out of SMILES get a warning with a light red band behind them (`BondWarningOp`) and the reason in the panel; `MoleculeStereo.ignoredCentres` gives that reason as a `StereoProblem`, and `warnings.dart` words it. Popups are placed by `_ActionBarLayout` in `drawing_canvas.dart`, which keeps them inside the canvas and puts them above what they act on when there's no room below.

Keep this file up to date as decisions are made and the project changes.

Planned features live in `ROADMAP.md`. Keep it up to date too: tick items off when they're done, and add features and known limitations as they come up.

## Commands

Run Claude Code for this project from WSL, not native Windows. `.claude/settings.json` requires a working sandbox (`failIfUnavailable`), and native Windows Claude Code has none yet, so it exits on startup.

Windows and WSL share one checkout but use different path formats. Run the commands for each package on the side it belongs to, and never run `pub get` for a package on the other side, or it rewrites `.dart_tool/package_config.json` with paths the first side can't read.

### App (`apps/covalence`, Windows PowerShell)

Flutter is only installed on Windows, so Claude Code edits the app and the user runs these. Building needs Windows Developer Mode, because Flutter links plugins such as `file_selector` with symbolic links:

- Check everything: `.\tool\check.ps1` runs analyze and test, then starts the app if both pass (`-NoRun` skips starting it). It writes all output to `apps/covalence/build/check.log`, so read that log instead of asking the user to paste output.
- Install packages: `flutter pub get`
- Run: `flutter run -d windows`
- Analyze: `flutter analyze`
- Run tests: `flutter test`

### Core (`packages/covalence_core`, WSL)

Run these from `packages/covalence_core`. `PUB_CACHE` and the Python environment stay inside this folder, so first run `export PUB_CACHE="$PWD/.pub-cache"`.

- Install Dart packages: `dart pub get`
- Analyze: `dart analyze`
- Run tests: `dart test`
- Set up RDKit: `python3 -m venv .venv`, then `.venv/bin/pip install -r tool/rdkit/requirements.txt`
- Regenerate the RDKit reference molecules: `.venv/bin/python tool/rdkit/generate_fixtures.py`
- Check output against RDKit: `dart run tool/export_conformance.dart | .venv/bin/python tool/rdkit/verify.py`
- Stress-test stereo: `.venv/bin/python tool/rdkit/generate_fixtures.py "$TMPDIR/stress.json" 100`, then `dart run tool/export_conformance.dart "$TMPDIR/stress.json" | .venv/bin/python tool/rdkit/verify.py`

## Architecture

`apps/covalence` is the Flutter app. It depends on `covalence_core` by path:

- `lib/src/editor/`: editing logic, ACS style, and the drawing list. No Flutter imports, so tools stay independent of the input device and the drawing list can feed both the screen and exports.
- `lib/src/ui/`: Flutter widgets that turn pointer events into editor calls and paint the drawing list.

`Molecule` positions use molfile coordinates (bond length 1.5, y up), which molfiles and the wedge-based stereo analysis rely on. Drawings use page coordinates in points (y down, as in SVG and PDF); `lib/src/editor/coordinates.dart` converts between them.

Because `lib/src/editor/` has no Flutter imports, Claude Code can check it in WSL: copy it and its tests into a scratch package that depends on `covalence_core` by path, swap `flutter_test` for `test`, then run `dart pub get --offline` with `PUB_CACHE` pointing at `packages/covalence_core/.pub-cache`, and `dart test`.

`packages/covalence_core` is a pure Dart package with no Flutter dependency:

- `lib/src/`: the chemistry model (`chemical_element.dart`, `molecule.dart`, `stereo.dart`, `valence.dart`).
- `lib/src/formats/`: conversion to and from outside data (`covalence_file.dart`, `molfile.dart`, `smiles.dart`). New file formats go here.

`.covalence` is Covalence's own file format: versioned JSON, so it can grow beyond what molfiles hold (text, arrows, layout). Readers must keep accepting every earlier version, and the test with a fixed version 1 file guards that. The session file embeds molecules in the same JSON (`covalenceMoleculeToJson`), so its version goes up whenever theirs does. Molfiles, and CDXML later, are for exchange with other programs.

In the app, only `.covalence` is *saved*: Save and Save As write nothing else. Every other format is an *export* that may lose information, chosen in the File → Export As popup (Ctrl+E) before the file dialog opens, so the dialog never asks for a file type. The popup groups exports by where they go, such as For documents and slides or For chemistry programs and code. Each option is a tonal button whose title starts with what it does, such as "Copy SMILES", with "…" when a file dialog follows, as in "Save molfile…" ("Save" on purpose, because users expect it for files and the Export As title already says it's an export), and its ⓘ button shows a line below it that says exactly what it makes, such as EMF and a 300 dpi PNG, for technical users; it opens on click, not hover, so it works with touch. The popup is anchored at the top, so opening details doesn't move the ⓘ buttons, and when the options don't fit, the bottom edge fades out with a raised ⌄ button on it that scrolls down, until the end, so it's clear there's more; the scrollbar shows only while scrolling or hovering, as usual. Below the options, always in view, a centred toggle between Transparent background and White background, whose segments name the choice themselves, chooses the background (a setting, `whiteExportBackground`) for Copy image, PDF, SVG and PNG. New exports follow the same pattern. An export leaves the drawing's file and unsaved changes untouched. SVG exports draw the same drawing list as the screen, without highlights and warnings, in points; `writeSvg` (`lib/src/editor/svg_export.dart`) takes label widths from the UI (`DrawingPainter.spanWidth`), because only Flutter has font metrics, and `drawing.dart` holds the label layout both use. PDF exports (`lib/src/editor/pdf_export.dart`) are one page cropped to the drawing, with labels in Helvetica, one of the fonts every PDF reader has, so no font is embedded; Helvetica is as wide as Arial, so the screen's measurements hold. Image in that popup copies the drawing to the clipboard as an EMF (`lib/src/editor/emf_export.dart`), for pasting into Word and PowerPoint as vectors, and as a 300 dpi PNG painted by the screen's painter (`lib/src/ui/png_export.dart`, also behind Save PNG image…); Flutter's clipboard only takes text, so the Windows runner puts them there through the `covalence/clipboard` method channel (`windows/runner/clipboard_image.cpp`). `ExportLayout` (`lib/src/editor/export_layout.dart`) picks what exports show and the box around it, for every image format. SMILES in that popup copies to the clipboard instead of opening a file dialog, with no message; free-text labels go in as their element, which their warning already says. Opening a molfile gives an unsaved drawing, so Save never writes back into a lossy format.
- `test/`: mirrors the `lib/src/` layout.
- `tool/rdkit/`: development-only checks against RDKit.

## What Covalence is

Covalence is a chemical structure drawing app, planned as an alternative to ChemSketch for a university chemistry faculty. ChemSketch is being integrated into ChemDraw and becoming very expensive.

Name: "Covalence"
Motivation for the name: "Ein Programm für die Chemie, das wir miteinander teilen, um besser arbeiten zu können."

## Product requirements

- **Workflow first:** keep most of ChemSketch's features, but prioritise a seamless, easy-to-use workflow. Users should be able to start drawing right away.
- **Keyboard shortcuts:** these speed up the workflow but stay optional, so everything must also work without them.
- **Quiet interface:** no messages or popups confirming that something worked. Show them only for errors or when the user has to decide something, such as discarding unsaved changes.
- **Text labels:** commands show their names as text, for example in menus. Icons alone aren't enough, and hover tooltips don't count as an explanation. The only exceptions are the undo and redo arrows, the red trash can for deleting, the ⓘ button that shows an option's details, and the ⌄ button that scrolls a list down, which everyone knows and looks for.
- **Languages:** English and German. The UI is English-only for now, with German planned in `ROADMAP.md`, so keep UI text easy to find and translate.
- **Export formats:** PDF, vector graphics, PNG, JPG, and SMILES (for use from Python).
- **Platforms:** all devices eventually, using a single Flutter (Dart) codebase. Windows comes first.
- **Touch support:** comes later, but design for it now. Don't make hover or right-click the only way to do something, and keep tool logic independent of the input device.
- **Drawing style:** use the American Chemical Society (ACS) style for chemical structures. Use the ACS Document 1996 settings, checked against Wikipedia's chemistry structure drawing guide, Revvity (ChemDraw) support and ChemAxon's documentation: bond length 14.4 pt, line width 0.6 pt, bold width 2 pt, bond spacing 18% of bond length, hash spacing 2.5 pt, margin width 1.6 pt, chain angle 120°, and Arial or Helvetica labels at 10 pt.

## Code style

- **Comments:** don't write comments for obvious things. Assume the reader can read code, and only explain what it can't show, such as a non-obvious reason, a format quirk, or a chemistry rule.

## Business model

Covalence is a personal project, and the user owns the code. The potential revenue sources are feature sponsoring, service and support contracts, and dual licensing. No license has been chosen yet.

## Internet access

Don't search or fetch the web; ask the user for outside information instead. Ask before any command that downloads (`pub get` with new packages, `pip install`, …) and name the package, so a hallucinated name can't pull in malware.

## Dependency and licensing rules

- **Shipped dependencies:** MIT, BSD, and Apache 2.0 packages can be added without asking. Confirm the license first, including for packages they depend on, and list each one under "Approved dependencies" below.
- **Any other license:** check with the user first, including LGPL, MPL, GPL, AGPL, and unclear or missing licenses.
- **Development-only tools:** tools that don't ship with the app, such as RDKit for tests, don't count as shipped dependencies. Keep them out of the app and its distributed builds.
- **Outside code:** check with the user before accepting any, because dual licensing requires the right to relicense all of the code.

### Approved dependencies

- **`file_selector`**, with `file_selector_windows`, `file_selector_ios`, `file_selector_linux`, `file_selector_macos`, `file_selector_web`, `file_selector_platform_interface` and `cross_file`: BSD-3-Clause, checked by the user on pub.dev.
- **`file_selector_android`**: Apache-2.0 and BSD-3-Clause, checked by the user on pub.dev.
- **`plugin_platform_interface`, `http`, `http_parser`, `typed_data`, `web`** (pulled in by `file_selector`): BSD-3-Clause, checked by the user on pub.dev.
- **Flutter SDK:** BSD-3-Clause. Its engine bundles third-party libraries under their own licenses; review the full list (shown by Flutter's `showLicensePage`) before the first release.

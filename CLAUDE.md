# CLAUDE.md

Guidance for Claude Code (claude.ai/code) when working in this repository. It's written for people too, and says what ChemKova is and how to work on it.

How the editor behaves, feature by feature, is in `docs/editor-reference.md`, kept apart so it isn't loaded with every request. Before changing or explaining a feature, read its section there (find it by its `## ` heading rather than reading the whole file), and update that section when the behaviour changes.

Keep this file and the reference up to date as decisions are made and the project changes. Planned features live on Roadmap & Ideas (<https://chemkova.com/roadmap>, see `website/roadmap/`), which only the owner can change, signed in on the site. When work finishes an item, Claude says so at the end and suggests a done comment naming the commits; when a new feature or task comes up, it suggests adding an item. Known limitations are in `KNOWN-LIMITATIONS.md`; add them there as they come up.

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
- It's licensed under GPL-3.0-or-later (`LICENSE` at the root, and the README's License section). That keeps dual licensing open without offering it yet: don't mention other licenses or paid services in the README or other public text until the user decides to. Voluntary support is different: since 2026-12-10 the website's support box (on its own row after Get started's platform cards, below a divider, with a line offering institutes and companies an invoice by email) and `.github/FUNDING.yml` link to <https://ko-fi.com/chemkova>, as a plain link only, never Ko-fi's script widget or iframe, because the website loads nothing from other servers and the privacy notice says so.
- The potential revenue sources are feature sponsoring, service and support contracts, and dual licensing.
- Pull requests are as welcome as issues. Each one is outside code, so the "Outside code" rule below applies before merging.
- The repo is on GitHub as `emXXina/ChemKova`, and commits use the user's GitHub noreply address, never a personal one.

### Dependencies and licensing

- **Shipped dependencies:** MIT, BSD, and Apache 2.0 packages can be added without asking. Confirm the license first, including for packages they depend on, and list each one under "Approved dependencies" below.
- **Any other license:** check with the user first, including LGPL, MPL, GPL, AGPL, and unclear or missing licenses.
- **Development-only tools:** tools that don't ship with the app, such as RDKit for tests, don't count as shipped dependencies. Keep them out of the app and its distributed builds.
- **Outside code:** check with the user before accepting any, because dual licensing requires the right to relicense all of the code.

#### Approved dependencies

- **`file_selector`**, with `file_selector_windows`, `file_selector_ios`, `file_selector_linux`, `file_selector_macos`, `file_selector_web`, `file_selector_platform_interface` and `cross_file`: BSD-3-Clause, checked by the user on pub.dev.
- **`file_selector_android`**: Apache-2.0 and BSD-3-Clause, checked by the user on pub.dev.
- **`plugin_platform_interface`, `http`, `http_parser`, `typed_data`, `web`** (pulled in by `file_selector`): BSD-3-Clause, checked by the user on pub.dev.
- **`listen`** (pulled in by the Flutter SDK since an upgrade): BSD-3-Clause, checked by the user on pub.dev.
- **`material_ui`**: Flutter's Material widgets, which replaced `package:flutter/material.dart` after Flutter 3.47: BSD-3-Clause, checked by the user on pub.dev.
- **`cupertino_ui`, `intl`** (pulled in by `material_ui`, as is `flutter_localizations` from the Flutter SDK): BSD-3-Clause, checked by the user on pub.dev.
- **`url_launcher`**, with `url_launcher_platform_interface`, `url_launcher_windows`, `url_launcher_android`, `url_launcher_ios`, `url_launcher_linux`, `url_launcher_macos` and `url_launcher_web`: BSD-3-Clause, checked by the user on pub.dev.
- **`image`**, for JPG export, with `archive` and `posix`, which it pulls in: MIT, checked by the user on pub.dev.
- **`ffi`** (pulled in by `image`): BSD-3-Clause, checked by the user on pub.dev.
- **`characters`, `collection`, `meta`, `vector_math`, `sky_engine`, `async`, `path`, `source_span`, `string_scanner`, `term_glyph`** (pulled in by the Flutter SDK, `http`, `image` and `intl`): BSD-3-Clause, checked by the user on pub.dev. `sky_engine` comes from the Flutter SDK (`source: sdk` in `pubspec.lock`), not from the discontinued Dart 1 package of that name on pub.dev.
- **`material_color_utilities`, `clock`** (pulled in by the Flutter SDK and `intl`): Apache-2.0, checked by the user on pub.dev.
- **IBM Plex Serif** (website only, `website/public/assets/fonts/`, the SemiBold weight for headings): SIL Open Font License 1.1, approved by the user. The file is IBM's unchanged, so the Reserved Font Name "Plex" doesn't come into play; any subset or other change would need a new name. Its `LICENSE.txt` stays beside it, and `REUSE.toml` records both.
- **Material Icons** (the icon font Flutter bundles for `uses-material-design`): CC BY 4.0, approved by the user. Flutter leaves it out of its NOTICES, so `assets/licenses/material-icons-license.txt` credits it on the Licenses page and in the release folders; refresh that file's license text from Flutter's `bin/cache/artifacts/material_fonts/MaterialIcons_LICENSE.txt` if an upgrade changes it.
- **Flutter SDK:** BSD-3-Clause. Its engine bundles third-party libraries under their own licenses; the user reviewed the full list (shown by Flutter's `showLicensePage`) for the first release, and the release builds ship it in `THIRD-PARTY-NOTICES.txt`. Look over it again when a Flutter upgrade adds libraries.
- **Visual C++ runtime** (`msvcp140*.dll`, `vcruntime140*.dll` and `concrt140.dll`, from Visual Studio's `VC\Redist\MSVC\<version>\x64\Microsoft.VC145.CRT`), copied beside `chemkova.exe` by `InstallRequiredSystemLibraries` in `apps/chemkova/windows/CMakeLists.txt`, so ChemKova starts on PCs without the Visual C++ Redistributable. Visual Studio Community 2026's license (§8, Distributable Code) allows shipping everything under `VC\Redist` unchanged, except `debug_nonredist`, as long as the program adds real functionality, its users get terms that protect the DLLs (`windows/visual-cpp-runtime-license.txt`, shipped beside them and shown on the Licenses page), and the user indemnifies Microsoft for claims about ChemKova itself. Releases must be built with the Stable channel, never with Visual Studio Insiders or preview components. Since 2026-12-13 they're built on GitHub (`.github/workflows/windows.yml`), so the DLLs come from the runner's Visual Studio Enterprise 2026, Stable channel, and the user decided that's fine after research: a maintainer of GitHub's runner images wrote that GitHub's Enterprise key is, "as agreed with Microsoft", for public and private use on hosted runners and users need no license of their own (<https://github.com/actions/runner-images/issues/12945>, 2025-09-29); the 2026 distributable list (<https://learn.microsoft.com/en-us/visualstudio/releases/2026/redistribution>) is the same for Enterprise, Professional, Community and Build Tools; and the right to ship the DLLs, which Microsoft limits to licensed Visual Studio users, comes from the user's own Community license. No published Microsoft or GitHub term says this outright. The workflow pins the image (`windows-2025-vs2026`), so the runtime changes only when it's raised, and its log names the DLLs' versions.

## Commands

Claude Code runs without a sandbox since 2026-12-13, so it works from native Windows as well as from WSL, and runs each clone's checks itself. Without the sandbox nothing blocks the internet, so ask for permission as the Internet access rule above says.

There are two clones of the repository: one on Windows, and one in WSL's own filesystem at `~/ChemKova` for Linux development. Each has its own `.dart_tool/` and `build/`, because `pub get` writes absolute paths that the other side can't read. Keep them in step through GitHub, and run each clone's commands on its own side.

### App on Windows (`apps/chemkova`, Windows PowerShell)

These run in the Windows clone. Claude Code runs analyze and the tests itself (`flutter analyze`, `flutter test`, or `.\tool\check.ps1 -NoRun`); the user starts the app and makes the releases. Building needs Windows Developer Mode, because Flutter links plugins such as `file_selector` with symbolic links.

- Check everything: `.\tool\check.ps1` runs analyze, test and the frame benchmark, then starts the app if analyze and test pass (`-NoRun` skips starting it, `-NoBenchmark` the benchmark, which takes a minute). While the tests and the benchmark run, it stops any of their processes that takes over 3 GB of memory, since a test in an endless loop once took all the PC had and crashed Windows on 2026-12-19; tests run by hand have no such guard. It writes all output to `apps/chemkova/build/check.log`, so read that log instead of asking the user to paste output.
- Frame benchmark: `benchmark/frames.dart` times what the editor does per frame (moving the pointer, drawing a bond, dragging a structure, a text or everything, typing a label, an edit and undo) on reaction schemes of 1, 4 and 12 steps, compiled so it runs at release speed: `dart compile exe benchmark/frames.dart -o build/frames.exe`, then `build/frames.exe --history=benchmark/history.csv`, with `.chemkova` files as further arguments to time real drawings. It fails when a frame's 95th percentile is over its budget (`budgets` there) or its median is 1.5 times the run before's, which `benchmark/history.csv` keeps (ignored by git, as the times are this PC's). When ChemKova feels laggy, run it first, and add the drawing that lags as an argument.
- Release: `.\tool\release.ps1` (running `tool/release.dart`) sets the version and writes the notice for older copies, then commits and tags; `.\tool\build-windows-release.ps1` writes `dist\chemkova-<version>-windows-x64.zip`. `.github/workflows/windows.yml` runs analyze, the tests and that script on GitHub's Windows runners, as `linux.yml` and `macos.yml` do for theirs: pushing a version tag attaches the zip to the tag's release, and Actions → Windows build → Run workflow builds any branch or tag. The whole order, with the server last, is in `docs/releasing.md`.
- Install packages: `flutter pub get`
- Run: `flutter run -d windows`
- Analyze: `flutter analyze`
- Run tests: `flutter test`

### App on Linux (`apps/chemkova`, WSL clone)

Flutter is installed in WSL at `/opt/flutter`, on the `stable` channel, so `flutter upgrade` works; upgrade it together with the Windows one. Claude Code runs analyze, the tests and debug builds itself. Packages come from the usual `~/.pub-cache`, as Flutter breaks with a `PUB_CACHE` inside the project; `pub get` and first builds need `pub.dev` and `storage.googleapis.com`.

- Install packages: `flutter pub get`
- Analyze: `flutter analyze`
- Run tests: `flutter test`
- Build: `flutter build linux --debug`
- Release build: `tool/build-linux-release.sh` builds the committed HEAD in an Ubuntu 22.04 Docker container (`tool/linux-release/Dockerfile`, with this clone's Flutter version, or `FLUTTER_VERSION` if set) and writes `dist/chemkova-<version>-linux-x64.tar.gz` at the repository root, logging to `build/linux-release.log`. Ubuntu 22.04 is the oldest supported distribution, so release builds must never be made in this 26.04 clone directly. `.github/workflows/linux.yml` runs the same script on GitHub's Ubuntu runners, as `macos.yml` does for macOS: pushing a version tag attaches the archive to the tag's release, and Actions → Linux build → Run workflow builds any branch or tag. The workflow pins Flutter's version; raise it with the clones'. Running the script in WSL stays possible, and the user runs it there. It prints the newest glibc and libstdc++ symbol versions the bundle needs. At GLIBC_2.34 and GLIBCXX_3.4.29 or lower, RHEL 9 and its clones have new enough glibc and libstdc++, though their GLib 2.68 is untested.
- Run: `GDK_BACKEND=x11 flutter run -d linux` (the user's `~/.bashrc` sets `GDK_BACKEND=x11`). WSLg draws in software on this PC (`llvmpipe`), and through Wayland even release builds are too slow to test with; X11 is much faster. Don't force Mesa's D3D12 driver (`GALLIUM_DRIVER=d3d12`): it hangs here.
- Images copied in WSL don't paste into Windows programs, as WSLg doesn't pass PNG or SVG on to Windows. That's WSLg, not ChemKova: copying between ChemKova windows works.

### App on macOS (GitHub Actions)

There's no Mac here, and Flutter builds for macOS only on one, so `.github/workflows/macos.yml` builds the macOS app on GitHub's Mac runners. It's run from the Windows clone through GitHub, with nothing to install: Actions → macOS build → Run workflow (or `gh workflow run macos.yml --ref <branch or tag>`) builds any branch or tag and keeps `chemkova-<version>-macos-universal.zip` as the run's artifact, to download and pass on to people with a Mac. Pushing a version tag builds it too and attaches the zip to the tag's release, drafting one if there's none yet (`docs/releasing.md`). The workflow pins Flutter's version; raise it with the clones', as for `linux.yml`. The Windows, Linux and macOS workflows attach to the release in jobs that share the concurrency group `release-<tag>`, so only one of them drafts it.

- `apps/chemkova/macos/` is Flutter 3.50's macOS template written out by hand, with Swift Package Manager on as that version makes it, the product named `ChemKova`, so the bundle is `ChemKova.app`, the identifier `com.chemkova.ChemKova` as on Linux, and the app sandbox turned off in both entitlements files, because ChemKova writes to `~/Library/Application Support/ChemKova`, reads the system's fonts for exports and opens its folders in Finder, which a sandboxed app can't do as it is.
- `MainFlutterWindow.swift` handles the `chemkova/window` channel for the title and lets macOS remember the window's frame; `ClipboardChannel.swift` handles `chemkova/clipboard`, with a PDF as the vector image. A new Swift file also goes into `Runner.xcodeproj/project.pbxproj`, in the four places `ClipboardChannel.swift` is. Shortcuts take Command there instead of Ctrl (`lib/src/ui/shortcut_keys.dart`).
- The app is signed ad hoc only, so macOS asks before the first start, as the README says. Developer ID signing and notarization need an Apple Developer account.
- The icon set is drawn by `tool/macos_icons.dart` from `design/icon/chemkova.svg`, inset to Apple's icon grid; run `dart tool/macos_icons.dart` in `apps/chemkova` again when the logo changes.
- Nothing of this can be checked here or in the Windows clone, as `flutter analyze` and the tests don't touch `macos/`: the workflow run is the test, and a Mac is needed to try the app.

### Core (`packages/chemkova_core`, WSL)

Run these from `packages/chemkova_core`. `PUB_CACHE` and the Python environment stay inside this folder, so first run `export PUB_CACHE="$PWD/.pub-cache"`.

- Install Dart packages: `dart pub get`
- Analyze: `dart analyze`
- Run tests: `dart test`
- Set up RDKit: `python3 -m venv .venv`, then `.venv/bin/pip install -r tool/rdkit/requirements.txt`
- Regenerate the RDKit reference molecules: `.venv/bin/python tool/rdkit/generate_fixtures.py`
- Check output against RDKit: `dart run tool/export_conformance.dart | .venv/bin/python tool/rdkit/verify.py`
- Stress-test stereo: `.venv/bin/python tool/rdkit/generate_fixtures.py "$TMPDIR/stress.json" 100`, then `dart run tool/export_conformance.dart "$TMPDIR/stress.json" | .venv/bin/python tool/rdkit/verify.py`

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

- `website/public/` is what the server serves: plain HTML and CSS, without a build step, so link previews and crawlers see the whole page. Its only script, `download.js`, makes the hero's Download button download the file for the visitor's system, taken from that system's card under Get started; without it, and on phones and tablets, the button leads to the cards. The user hosts it on their own Apache server, a VPS rented from Contabo.
- English at `index.html`, German at `de/index.html`, sharing `style.css`. Each language also has `pictures.html` (Use the pictures), and Roadmap & Ideas at `/roadmap` and `/de/roadmap`, which `website/roadmap/` serves (below). The home page runs: a centred hero with one Download button (the headline's last words, "right away." and "Einfach loslegen.", never break apart), the features, two cards pointing to YouTube and to Roadmap & Ideas, then Get started with a card per platform and the support box, then a footer in columns (about, ChemKova, Help, Legal) above a fine line with the copyright and the pictures' licence; the footer is the same on every page, the roadmap's included (`footer()` in `website/roadmap/src/views.js`), so change them together. The look is calm: body text 16 px, one filled green button per screen (Download in the hero, the support box's button further down), the others outlined (the platforms' downloads) or quiet (Donate), and the cards' YouTube and Roadmap links as text. Under the hero's buttons, a line names the platforms and links to Get started for another system; the latest version stands under Get started's heading. The download buttons link straight to the release's files on GitHub; after a release, `python website/update_downloads.py` sets them and the version line (the `<span class="version">`) to the version in `notices.json` (its test: `python -m unittest discover website`). On the server, `website/update_server.sh` pulls the repository, whose `website/public` Apache serves as it is, and brings the roadmap server in `/opt/chemkova-roadmap` up to date, with its nightly backup (`website/roadmap/deploy/chemkova-roadmap-backup.*`, 14 days on the server; its README says how to restore one). Titles and section headings (h1, h2) are in a serif at weight 600, while smaller headings (the cards' h3, the support box, the footer's, the roadmap's headings below its title) stay in the body font, as in the designs. The serif is IBM Plex Serif SemiBold, the font the designs used, served from `assets/fonts/` (the only font the site carries), with Charter, Cambria and Georgia as fallbacks while it loads. The hero has Download and, beside it, Donate, which leads to Ko-fi. The header's menu is Get started, Roadmap, Videos, and on phones the header has two rows, the name with GitHub and the languages above the menu; links there and buttons that leave the site (YouTube, Ko-fi) carry the outgoing-link icon, as in the app, while the Download buttons, which only fetch a file, don't. The Impressum and privacy notice are German only, as German law asks for them.
- Links name `index.html` instead of ending at a folder, because a browser opening the pages from disk doesn't look for `index.html` itself.
- It loads nothing from other servers, not even fonts, and sets no cookies for visitors, which keeps the privacy notice short. Only Roadmap & Ideas runs JavaScript, its own, to keep a voter ID in localStorage, to keep the overview's tab and search last shown in sessionStorage, so an item's back link returns there, to switch tabs without loading the whole page (without JavaScript they stay plain links), and to send forms that come back to the same page, such as a new comment and the owner's moving and hiding, in the background, so the page doesn't jump (mark such a form `data-stay`); the one cookie is the owner's sign-in there. The YouTube channel is linked, never embedded, for the same reason.
- Pictures come from ChemKova itself, in `assets/`: screenshots as PNG, and short clips as MP4 (H.264, `yuv420p`, even width and height) that play muted in a loop, held a moment on their first and last frame. Screenshots and clips are licensed under CC BY 4.0, explained on `pictures.html` in both languages, which every footer links, while the logo's pictures (`icon.svg`, `icon-32.png`, `apple-touch-icon.png`, `preview.png`) stay all rights reserved; `REUSE.toml` at the root records this, so a new logo picture goes into its list there. Keep the page calm: a clip only where movement is the point, and a still picture otherwise.
- Feature texts must match what the app does. Keep both languages in step when one changes.
- `website/stats/update_stats.py` writes chemkova.com/stats, a page of totals per day: copies of ChemKova that asked for `notices.json`, by the version and platform in their User-Agent, browsers that loaded `style.css`, GitHub's download counts, and the YouTube channel's (`youtube.com/@chemkova`) public views, likes, comments and subscribers, through the YouTube Data API with a key kept on the server only, in `~/.config/chemkova-stats/youtube-api-key` (YouTube is left out while there's none). A nightly cron job on the server runs it (its docstring says how); it reads Apache's logs, keeps only the totals in `stats.json`, and writes the page as plain HTML with SVG charts into `website/public/stats/`, which git ignores. The page is noindex and nothing links to it, but the privacy notice names it and what's counted, so change both together. Its tests need only Python: `python -m unittest discover website/stats`.
- `website/roadmap/` is Roadmap & Ideas (its README says how to run and deploy it): a Node.js server, 22.13 or newer, behind Apache as a systemd service, that renders the pages on the server with the site's header, footer and `style.css`. It uses only Node's built-ins, with its database in Node's SQLite, so there's nothing to install and no dependency to check; keep it so, or check a package like any other. Visitors suggest ideas, report bugs, comment (with up to three screenshots or .chemkova files, checked by their content; pictures show only once the owner shows them, .chemkova files only she can open, and PDFs are refused on purpose) and vote without an account, and their comments are labelled per item by the browser's ID without showing it (whoever sent the item is Person A with an Author tag, the others B, C, …, the owner Pauline with a Developer tag); an item's page is one column with a timeline that starts with the item's own text and goes on with comments, the owner's changes of status and milestone, and the items merged into it, each with its own text, as sent; submissions with a link, a filled honeypot, sent too fast or too often are held for the owner. Open GitHub issues come in as items, sent by Person A, with a link to the issue and their PNG and JPG pictures held like uploads (other attachments become a note), and are closed with one comment once their item is done (when its milestone closes), declined or merged; nothing else is copied either way (`src/github.js`, polling every 5 minutes with a fine-grained token in `GITHUB_ISSUES_TOKEN`, from a cursor that moves only after a whole poll worked, so issues opened while GitHub couldn't be reached come in once it can). The owner signs in with GitHub (an OAuth App, only her numeric ID) and gets the same pages with controls, a status line, milestones and email alerts through the ChemKova Gmail. The decisions are in the project's "ChemKova ticketing system" doc; what's built and what isn't yet is at the end of its README. The privacy notice's "Roadmap & Ideen" section describes what it stores, so change both together; issues are already public on GitHub and only their title and text are kept, so bringing them in needed no change there. UI texts are in `src/i18n.js`, English and German, the owner's controls English only. Tests: `npm test` in that folder; `npm run dev` runs it at localhost:8710 with example items beside the site's pages, restarts it whenever a file changes, and keeps what you enter in `data/dev.sqlite`.
- `notices.json` beside the pages tells every copy of ChemKova of new versions and other news (see "Notices and new versions" in `docs/editor-reference.md`). Copies already released read it, so its format can only grow.

### Coordinates

- `Molecule` positions use molfile coordinates (bond length 1.5, y up), which molfiles and the wedge-based stereo analysis rely on.
- Drawings use page coordinates in points (y down, as in SVG and PDF).
- `lib/src/editor/coordinates.dart` converts between them.

### Documents and the `.chemkova` format

- A `Document` (`lib/src/document.dart`) is what's drawn: the molecule, the texts, the arrows and the brackets. It's immutable like `Molecule`, so the editor's undo history keeps documents. `withMolecule` returns the document itself for its own molecule, so edits that change nothing keep it identical, which unsaved-changes checks rely on.
- `.chemkova` is ChemKova's own file format: versioned JSON, so it can grow beyond what molfiles hold (text, arrows, layout).
- Readers must keep accepting every earlier version; the test with a fixed version 1 file guards that.
- Versions so far: 2 added bold and perspective bonds, 3 texts, 4 arrows, 5 partial bonds (order 0) and unwedged hashes, 6 brackets (with a text's `onBracket`), 7 bent arrows (an arrow's `bend`, in degrees) and fishhooks, 8 arrows curved by the angles at their ends (an arrow's `tailAngle` and `headAngle`, in degrees), which replaced the bend; curves are cubic Bézier pieces, 9 R groups in aliases spelled as typed, `R^1` for R¹, as a digit on the line after R became a count, so readers turn an earlier file's `R1` into `R^1` (molfiles keep `R1`, translated where they're read and written). Texts, arrows, groups and brackets are written beside the molecule and left out when there are none; groups, captions, coefficients, texts on arrows, formula captions, arrows between structures, arrows anchored to parts of structures, numbers of texts, what reaction pluses join, delocalised bonds, texts with auto-formatting off, italic and small capitals in texts, structures written on arrows as reagents, branches of reaction arrows, hydrogens typed first, electron pairs and where a radical's dots sit (an atom's `electronPairs`, `radicalAngles` and `hydrogensFirst`, a text's `captionOf`, `levelWith` (the caption of another structure it's level with by hand), `coefficientOf`, `onArrow`, `formula`, `numberOf`, `plusAfter`, `plusBefore` and `autoFormat`, a run's `italic` and `smallCaps`, an arrow's `fromAtom`, `toAtom`, `fromText`, `toText`, `reagents`, `branchOut` and `branchIn`, several items at an end (`fromItems` and `toItems`, beside the first as `fromAtom` or `fromText`, so older readers join it alone), the parts of structures its ends are anchored to and their turns, stretches and side (`tailPart`, `headPart`, `tailTurn`, `headTurn`, `tailStretch`, `headStretch` and `otherSide`), a fishhook's barb on the other side (`otherBarb`), how far its tangents reach and points added on it (`tailReach`, `headReach` and `points`), a bond's `delocalised`, `hydrogenBond` (a partial bond of order 0 drawn dotted, which older readers draw as a dashed one) and `dashedLines` (how many lines of a double or triple bond are dashed, which older readers draw solid), and frames, pages to lay the drawing out on (`frames`, each with its `id`, `x`, `y`, `width`, `height`, `margins`, `cutAtTextArea`, `name` and `unit`)) came without a new version.
- The session file embeds documents in the same JSON (`chemKovaDocumentToJson`), so its version goes up whenever theirs does. Sessions before version 3 hold bare molecules.
- Molfiles, and CDXML later, are for exchange with other programs.

### Saving and exporting

- Only `.chemkova` is *saved*: Save and Save As write nothing else.
- Every other format is an *export* that may lose information. An export leaves the drawing's file and unsaved changes untouched.
- Opening a molfile gives an unsaved drawing, so Save never writes back into a lossy format.
- Details of each export are under "Exports" in `docs/editor-reference.md`.

## Status

Early development. Version 1.0.0, the first release, came out on 2026-12-08 for Windows and Linux, and the repository went public with it. The macOS build was set up on 2026-12-09, through GitHub Actions, and hasn't been tried on a Mac yet. The chemistry core exists and passes its tests, including SMILES stereochemistry for tetrahedral centres and double bonds, and ring perception, Hückel aromaticity and conjugated systems. Allenes, atropisomers, and square-planar metals aren't covered.

Isotopes in labels came on 2026-12-11: D, T and mass numbers before symbols, in formulas too, with isotope masses for formula captions. Alignment is done, as Roadmap & Ideas records: mechanism arrows anchored to bonds, electron pairs, radicals and charges, placed with A, and reaction cycles built on the curved arrows' arcs, recognised from joined arrows, with a popup, Make Round, members snapping back onto their circle, branched arrows leading in and out, and Roman numerals counted apart from compound numbers. Smart guides were tried and dropped, as their declined item on Roadmap & Ideas explains. Frames came on 2026-12-09, and on 2026-12-12 Export As got Only frames, which cuts Copy image, PDFs and images at them; Align and Distribute work against a selected frame's text area since 2026-12-12, and saved frames came the same day: Save as Preset… in the Frame Size dialog keeps a frame in the library's Frames folder, File → Add Frame lists them, and the Library dialog has a Frames tab. The roadmap's frame items are all done. On 2026-12-13 labels came to be typed as drawn, with R¹ kept as `R^1` in format version 9, formulas came to hold R, X and Ar and charges, metals came to be written after their ligands and exported as their element, and exports came to fill in placeholders the legend defines one way. On 2026-12-19 `ROADMAP.md` moved into Roadmap & Ideas, with its known limitations in `KNOWN-LIMITATIONS.md`; metal complexes, dative bonds and ligands in labels, the goal after alignment, are on hold there for now.


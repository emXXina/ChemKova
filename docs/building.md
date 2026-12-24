# Building and checking ChemKova

The commands for each platform and for the core. `CLAUDE.md` has the short list; this file has the details.

## App on Windows (`apps/chemkova`, Windows PowerShell)

These run in the Windows clone. Claude Code runs analyze and the tests itself (`flutter analyze`, and the tests under the memory cap below); the user starts the app and makes the releases. Building needs Windows Developer Mode, because Flutter links plugins such as `file_selector` with symbolic links.

- Check everything: `.\tool\check.ps1` runs analyze, test and the frame benchmark, then starts the app if analyze and test pass (`-NoRun` skips starting it, `-NoBenchmark` the benchmark, which takes a minute). It runs the tests through `tool\capped.ps1`, and a watchdog beside them and the benchmark stops any of their processes over 3 GB as well. It writes all output to `apps/chemkova/build/check.log`, so read that log instead of asking the user to paste output.
- Memory cap: a test in an endless loop took all the PC had and crashed Windows on 2026-12-19, so on Windows every test runs with a limit the kernel enforces (a job object, `tool\memory-job.ps1`), in three layers:
  - `powershell -NoProfile -File tool\capped.ps1 flutter test <file>` runs any command with 3 GB for each process it starts, and says so when one reached that. Use it for every single test file and throwaway probe; a bare `flutter test` has no guard.
  - `tool\claude-capped.ps1` starts Claude Code with 4 GB for each process and 9 GB for all together, shared by every Claude Code started that way, in the main clone and the worktrees. A `claude` function in the PowerShell profile calls it (the line is in the script), and `claude.exe` starts it without the limit. It says "Memory cap on" as it starts, and `tool\memory-cap-status.ps1` says whether what runs it is under a cap.
  - `tool\require-capped-tests.sh` is a Claude Code hook that refuses a `flutter test` or `dart test` outside `capped.ps1` and `check.ps1`. It's set in the user settings (`~/.claude/settings.json`, under `hooks.PreToolUse` with the matcher `Bash|PowerShell`), so every clone and worktree has it.
- Frame benchmark: `benchmark/frames.dart` times what the editor does per frame (moving the pointer, drawing a bond, dragging a structure, a text or everything, typing a label, an edit and undo) on reaction schemes of 1, 4 and 12 steps, compiled so it runs at release speed: `dart compile exe benchmark/frames.dart -o build/frames.exe`, then `build/frames.exe --history=benchmark/history.csv`, with `.chemkova` files as further arguments to time real drawings. It fails when a frame's 95th percentile is over its budget (`budgets` there) or its median is 1.5 times the run before's, which `benchmark/history.csv` keeps (ignored by git, as the times are this PC's). When ChemKova feels laggy, run it first, and add the drawing that lags as an argument.
- Release: `.\tool\release.ps1` (running `tool/release.dart`) sets the version and writes the notice for older copies, then commits and tags; `.\tool\build-windows-release.ps1` writes `dist\chemkova-<version>-windows-x64.zip`. `.github/workflows/windows.yml` runs analyze, the tests and that script on GitHub's Windows runners, as `linux.yml` and `macos.yml` do for theirs: pushing a version tag attaches the zip to the tag's release, and Actions → Windows build → Run workflow builds any branch or tag. The whole order, with the server last, is in `docs/releasing.md`.
- Install packages: `flutter pub get`
- Run: `flutter run -d windows`
- Analyze: `flutter analyze`
- Run tests: `flutter test`

## App on Linux (`apps/chemkova`, WSL clone)

Flutter is installed in WSL at `/opt/flutter`, on the `stable` channel, so `flutter upgrade` works; upgrade it together with the Windows one. Claude Code runs analyze, the tests and debug builds itself. Packages come from the usual `~/.pub-cache`, as Flutter breaks with a `PUB_CACHE` inside the project; `pub get` and first builds need `pub.dev` and `storage.googleapis.com`.

- Install packages: `flutter pub get`
- Analyze: `flutter analyze`
- Run tests: `flutter test`
- Build: `flutter build linux --debug`
- Release build: `tool/build-linux-release.sh` builds the committed HEAD in an Ubuntu 22.04 Docker container (`tool/linux-release/Dockerfile`, with this clone's Flutter version, or `FLUTTER_VERSION` if set) and writes `dist/chemkova-<version>-linux-x64.tar.gz` at the repository root, logging to `build/linux-release.log`. Ubuntu 22.04 is the oldest supported distribution, so release builds must never be made in this 26.04 clone directly. `.github/workflows/linux.yml` runs the same script on GitHub's Ubuntu runners, as `macos.yml` does for macOS: pushing a version tag attaches the archive to the tag's release, and Actions → Linux build → Run workflow builds any branch or tag. The workflow pins Flutter's version; raise it with the clones'. Running the script in WSL stays possible, and the user runs it there. It prints the newest glibc and libstdc++ symbol versions the bundle needs. At GLIBC_2.34 and GLIBCXX_3.4.29 or lower, RHEL 9 and its clones have new enough glibc and libstdc++, though their GLib 2.68 is untested.
- Run: `GDK_BACKEND=x11 flutter run -d linux` (the user's `~/.bashrc` sets `GDK_BACKEND=x11`). WSLg draws in software on this PC (`llvmpipe`), and through Wayland even release builds are too slow to test with; X11 is much faster. Don't force Mesa's D3D12 driver (`GALLIUM_DRIVER=d3d12`): it hangs here.
- Images copied in WSL don't paste into Windows programs, as WSLg doesn't pass PNG or SVG on to Windows. That's WSLg, not ChemKova: copying between ChemKova windows works.

## App on macOS (GitHub Actions)

There's no Mac here, and Flutter builds for macOS only on one, so `.github/workflows/macos.yml` builds the macOS app on GitHub's Mac runners. It's run from the Windows clone through GitHub, with nothing to install: Actions → macOS build → Run workflow (or `gh workflow run macos.yml --ref <branch or tag>`) builds any branch or tag and keeps `chemkova-<version>-macos-universal.zip` as the run's artifact, to download and pass on to people with a Mac. Pushing a version tag builds it too and attaches the zip to the tag's release, drafting one if there's none yet (`docs/releasing.md`). The workflow pins Flutter's version; raise it with the clones', as for `linux.yml`. The Windows, Linux and macOS workflows attach to the release in jobs that share the concurrency group `release-<tag>`, so only one of them drafts it.

- `apps/chemkova/macos/` is Flutter 3.50's macOS template written out by hand, with Swift Package Manager on as that version makes it, the product named `ChemKova`, so the bundle is `ChemKova.app`, the identifier `com.chemkova.ChemKova` as on Linux, and the app sandbox turned off in both entitlements files, because ChemKova writes to `~/Library/Application Support/ChemKova`, reads the system's fonts for exports and opens its folders in Finder, which a sandboxed app can't do as it is.
- `MainFlutterWindow.swift` handles the `chemkova/window` channel for the title and lets macOS remember the window's frame; `ClipboardChannel.swift` handles `chemkova/clipboard`, with a PDF as the vector image. A new Swift file also goes into `Runner.xcodeproj/project.pbxproj`, in the four places `ClipboardChannel.swift` is. Shortcuts take Command there instead of Ctrl (`lib/src/ui/shortcut_keys.dart`).
- The app is signed ad hoc only, so macOS asks before the first start, as the README says. Developer ID signing and notarization need an Apple Developer account.
- The icon set is drawn by `tool/macos_icons.dart` from `design/icon/chemkova.svg`, inset to Apple's icon grid; run `dart tool/macos_icons.dart` in `apps/chemkova` again when the logo changes.
- Nothing of this can be checked here or in the Windows clone, as `flutter analyze` and the tests don't touch `macos/`: the workflow run is the test, and a Mac is needed to try the app.

## Core (`packages/chemkova_core`, WSL)

Run these from `packages/chemkova_core`. `PUB_CACHE` and the Python environment stay inside this folder, so first run `export PUB_CACHE="$PWD/.pub-cache"`.

- Install Dart packages: `dart pub get`
- Analyze: `dart analyze`
- Run tests: `dart test`
- Set up RDKit: `python3 -m venv .venv`, then `.venv/bin/pip install -r tool/rdkit/requirements.txt`
- Regenerate the RDKit reference molecules: `.venv/bin/python tool/rdkit/generate_fixtures.py`
- Check output against RDKit: `dart run tool/export_conformance.dart | .venv/bin/python tool/rdkit/verify.py`
- Stress-test stereo: `.venv/bin/python tool/rdkit/generate_fixtures.py "$TMPDIR/stress.json" 100`, then `dart run tool/export_conformance.dart "$TMPDIR/stress.json" | .venv/bin/python tool/rdkit/verify.py`

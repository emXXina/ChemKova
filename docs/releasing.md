# Releasing ChemKova

How a version gets from the repository to people's computers. The order matters: copies of ChemKova learn of a release from `notices.json` on chemkova.com, so the server is updated last, once the download exists.

## Before

- `.\tool\check.ps1` passes in the Windows clone, and the app has been tried there and in the WSL clone.
- `ROADMAP.md` is up to date.
- Both clones are on `main` with nothing uncommitted, and pulled.
- `apps/chemkova/windows/visual-cpp-runtime-license.txt` holds the Visual C++ runtime's terms; the Windows build refuses to start without it.
- `.github/workflows/macos.yml` pins the same Flutter version as the clones.

## Steps

1. **Version, notice and tag** (Windows clone, `apps/chemkova`):
   ```powershell
   .\tool\release.ps1
   ```
   - It suggests the version: the one in `pubspec.yaml` while that has no tag yet, and after that the next minor version, such as 1.1.0 after 1.0.0. Enter takes the suggestion, which the question names, as in "Version to release (Enter for 1.1.0)"; typing another, such as 1.0.1 for a bug fix, takes that, and so does passing it, as in `.\tool\release.ps1 1.0.1`. The first release, 1.0.0, was passed this way, as `pubspec.yaml` still said 0.1.0.
   - It sets `version:` in `pubspec.yaml`, raising the build number after the `+`, and `appVersion` in `lib/src/editor/notices.dart`.
   - It asks for the notice's title and text in English and German, offering "ChemKova 0.2.0 is out" and "ChemKova 0.2.0 ist da" as titles, and adds it to `website/public/notices.json` with today's date, `before` set to the new version and a link to its GitHub release, and sets `latestVersion`. The first release gets no notice, as no older copies exist to tell.
   - It shows the notice back, in case umlauts still arrive garbled, although `release.ps1` switches the console to UTF-8 for them. Fix them in `notices.json` before answering y; longer texts with line breaks (`\n`) go there too.
   - Answering y commits "releases 0.2.0" and tags `v0.2.0`. Answering n leaves the changes uncommitted, to look at or undo with `git checkout -- .` from the repository root.
2. **Check and build for Windows** (same place):
   ```powershell
   .\tool\check.ps1 -NoRun
   .\tool\build-windows-release.ps1
   ```
   The test in `test/editor/notices_test.dart` fails if `appVersion`, `pubspec.yaml` and `notices.json` disagree. The build writes `dist\chemkova-0.2.0-windows-x64.zip` at the repository root, with `LICENSE`, `THIRD-PARTY-NOTICES.txt`, `material-icons-license.txt` and `visual-cpp-runtime-license.txt` beside `chemkova.exe`, refusing uncommitted changes, so the zip is the tagged commit. Only a build of the commit tagged `v0.2.0` is marked official; any other says in the app that it's a development build between releases, and the script warns.
3. **Push** the commit with its tag:
   ```powershell
   git push --follow-tags
   ```
   The tag starts the macOS build on GitHub (`.github/workflows/macos.yml`, about ten minutes), which attaches `chemkova-0.2.0-macos-universal.zip` to a draft release for the tag, or to the release itself if it exists already. Actions shows its progress, and its log names the architectures in the app, which should be `x86_64 arm64`.
4. **Build for Linux** (WSL clone, `apps/chemkova`):
   ```bash
   git pull && tool/build-linux-release.sh
   ```
   It builds the committed HEAD in an Ubuntu 22.04 container, the oldest distribution supported, and never in the WSL clone directly: a runner compiled against GLib 2.80 or newer calls `g_once_init_enter_pointer`, so on Ubuntu 22.04 (GLib 2.72) it stops at startup with "undefined symbol: g_once_init_enter_pointer". It writes `dist/chemkova-0.2.0-linux-x64.tar.gz`, with `LICENSE`, `THIRD-PARTY-NOTICES.txt` and `material-icons-license.txt` beside `chemkova`. The log lists the libraries in the bundle: only `libflutter_linux_gtk.so`, `libapp.so` and the plugins' own libraries belong there, as GTK and the other system libraries come from the user's distribution. As on Windows, only HEAD tagged `v0.2.0` makes an official build, so pull the tag along with the commit.
5. **Publish on GitHub:** Releases → the draft the macOS build made for `v0.2.0`, or Draft a new release choosing that tag if it hasn't finished, as the zip is added when it does; title "ChemKova 0.2.0", and attach the Windows and Linux files. The release notes say what's new, how to start it (unzip and run `chemkova.exe`; unzip and open `ChemKova.app`; unpack and run `chemkova`), that Windows SmartScreen warns about an unknown publisher until ChemKova is signed: More info → Run anyway, and that macOS says it can't verify ChemKova until it's signed and notarized: Done, then System Settings → Privacy & Security → Open Anyway. They also say that the Windows download includes Microsoft's Visual C++ runtime under Microsoft's own terms, in `visual-cpp-runtime-license.txt`, as Visual Studio's license asks that people who receive the DLLs agree to terms that protect them.
6. **Last, the server**, which tells older copies:
   ```bash
   git -C ~/ChemKova pull
   curl -s https://chemkova.com/notices.json
   ```
   Copies see it within a day, when they next ask.

## After

- Raise the version only through `tool\release.ps1`, never by hand, so `pubspec.yaml`, `appVersion` and `notices.json` stay in step.
- If something went wrong before pushing, the tag can still be removed with `git tag -d v0.2.0` and the commit undone with `git reset --hard HEAD~1`. Once pushed, release a fixed version instead. If only the macOS build failed, through something outside the repository such as a download, Re-run jobs in Actions builds the same tag again.

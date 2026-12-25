# Releasing ChemKova

How a version gets from the repository to people's computers. The order matters: copies of ChemKova learn of a release from `notices.json` on chemkova.com, so the server is updated last, once the download exists.

## Before

- `.\tool\check.ps1` passes in the Windows clone, and the app has been tried there and in the WSL clone.
- Roadmap & Ideas is up to date, with the release's items done in its milestone, and so is `KNOWN-LIMITATIONS.md`.
- Both clones are on `main` with nothing uncommitted, and pulled.
- `apps/chemkova/windows/visual-cpp-runtime-license.txt` holds the Visual C++ runtime's terms; the Windows build refuses to start without it.
- `.github/workflows/windows.yml`, `linux.yml` and `macos.yml` pin the same Flutter version as the clones.

## Steps

1. **Version, notice and tag** (Windows clone, `apps/chemkova`):
   ```powershell
   .\tool\release.ps1
   ```
   - It suggests the version: the one in `pubspec.yaml` while that has no tag yet, and after that the next minor version, such as 1.1.0 after 1.0.0. Enter takes the suggestion, which the question names, as in "Version to release (Enter for 1.1.0)"; typing another, such as 1.0.1 for a bug fix, takes that, and so does passing it, as in `.\tool\release.ps1 1.0.1`. The first release, 1.0.0, was passed this way, as `pubspec.yaml` still said 0.1.0.
   - It sets `version:` in `pubspec.yaml`, raising the build number after the `+`, and `appVersion` in `lib/src/editor/notices.dart`.
   - It asks for the notice's title and text in English and German, offering "ChemKova 0.2.0 is out" and "ChemKova 0.2.0 ist da" as titles, and adds it to `website/public/notices.json` with today's date, `before` set to the new version and a link to `https://chemkova.com/update.html`, whose buttons count as updates, and sets `latestVersion`. The first release gets no notice, as no older copies exist to tell.
   - It shows the notice back, in case umlauts still arrive garbled, although `release.ps1` switches the console to UTF-8 for them. Fix them in `notices.json` before answering y; longer texts with line breaks (`\n`) go there too.
   - Answering y commits "releases 0.2.0" and tags `v0.2.0`. Answering n leaves the changes uncommitted, to look at or undo with `git checkout -- .` from the repository root.
2. **Check** (same place), as a pushed tag can't be taken back:
   ```powershell
   .\tool\check.ps1 -NoRun
   ```
   The test in `test/editor/notices_test.dart` fails if `appVersion`, `pubspec.yaml` and `notices.json` disagree.
3. **Push** the commit with its tag:
   ```powershell
   git push --follow-tags
   ```
   The tag starts the Windows, Linux and macOS builds on GitHub (`.github/workflows/windows.yml`, `linux.yml` and `macos.yml`, about ten minutes), which attach `chemkova-0.2.0-windows-x64.zip`, `chemkova-0.2.0-linux-x64.tar.gz` and `chemkova-0.2.0-macos-universal.zip` to a draft release for the tag, or to the release itself if it exists already; whichever finishes first drafts it, and the others wait their turn. Actions shows their progress. Only a build of the commit tagged `v0.2.0` is marked official; any other says in the app that it's a development build between releases.
4. **Check the builds' logs** in Actions (each build → the run for `v0.2.0`).
   - **Windows** runs analyze and the tests again, then `tool/build-windows-release.ps1`, the script the Windows clone has. The zip holds `chemkova.exe` and everything it needs at its root, with `LICENSE`, `THIRD-PARTY-NOTICES.txt`, `material-icons-license.txt` and `visual-cpp-runtime-license.txt`. The Package step names the Visual C++ runtime DLLs and their versions, which come from the pinned runner image's Visual Studio 2026 (see the Visual C++ runtime under `docs/dependencies.md`). If GitHub is unavailable, `.\tool\build-windows-release.ps1` in the Windows clone writes the same zip into `dist\`.
   - **macOS** names the architectures in the app, which should be `x86_64 arm64`.
   - **Linux** ran `tool/build-linux-release.sh`, which builds the tagged commit in an Ubuntu 22.04 container (`tool/linux-release/Dockerfile`), the oldest distribution supported, and never on a newer system directly: a runner compiled against GLib 2.80 or newer calls `g_once_init_enter_pointer`, so on Ubuntu 22.04 (GLib 2.72) it stops at startup with "undefined symbol: g_once_init_enter_pointer". The archive holds `LICENSE`, `THIRD-PARTY-NOTICES.txt` and `material-icons-license.txt` beside `chemkova`. The log lists the libraries in the bundle: only `libflutter_linux_gtk.so`, `libapp.so` and the plugins' own libraries belong there, as GTK and the other system libraries come from the user's distribution. It also prints the newest glibc and libstdc++ symbol versions needed. The same script still runs in the WSL clone (`git pull && tool/build-linux-release.sh` in `apps/chemkova`) if GitHub is unavailable; as on Windows, only HEAD tagged `v0.2.0` makes an official build, so pull the tag along with the commit.
5. **Publish on GitHub:** Releases → the draft the builds made for `v0.2.0`, once it holds all three files; title "ChemKova 0.2.0". The release notes say what's new, how to start it (unzip and run `chemkova.exe`; unzip and open `ChemKova.app`; unpack and run `chemkova`), that Windows SmartScreen warns about an unknown publisher until ChemKova is signed: More info → Run anyway, and that macOS says it can't verify ChemKova until it's signed and notarized: Done, then System Settings → Privacy & Security → Open Anyway. They also say that the Windows download includes Microsoft's Visual C++ runtime under Microsoft's own terms, in `visual-cpp-runtime-license.txt`, as Visual Studio's license asks that people who receive the DLLs agree to terms that protect them.
6. **Last, the server**, which tells older copies. First, in a clone on your computer, point the website's download buttons at the new files, then commit and push:
   ```bash
   python website/update_downloads.py
   git commit -am "points the website's downloads at 0.2.0" && git push
   ```
   Then, on the server, `update_server.sh` pulls the repository and brings the roadmap server up to date:
   ```bash
   ~/ChemKova/website/update_server.sh
   curl -s https://chemkova.com/notices.json
   ```
   Copies see it within a day, when they next ask.

## After

- Raise the version only through `tool\release.ps1`, never by hand, so `pubspec.yaml`, `appVersion` and `notices.json` stay in step.
- If something went wrong before pushing, the tag can still be removed with `git tag -d v0.2.0` and the commit undone with `git reset --hard HEAD~1`. Once pushed, release a fixed version instead. If only one of the builds failed, through something outside the repository such as a download, Re-run jobs in Actions builds the same tag again.

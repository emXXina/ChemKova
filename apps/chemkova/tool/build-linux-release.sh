#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

# Builds the Linux release in an Ubuntu 22.04 container (tool/linux-release/
# Dockerfile) and writes dist/chemkova-<version>-linux-x64.tar.gz at the
# repository root, with ChemKova's LICENSE, the third-party notices Flutter
# collects and Material Icons' license beside the program. It builds the committed HEAD, not the working
# tree, so the clone's own build/ and .dart_tool/ stay out of it. Output also
# goes to build/linux-release.log.

set -euo pipefail

app_dir="$(cd "$(dirname "$0")/.." && pwd)"
repo_dir="$(git -C "$app_dir" rev-parse --show-toplevel)"
version="$(sed -n 's/^version: *\([^+]*\).*/\1/p' "$app_dir/pubspec.yaml")"
name="chemkova-$version-linux-x64"
out="$repo_dir/dist/$name.tar.gz"

mkdir -p "$app_dir/build" "$repo_dir/dist"
exec 2> >(tee "$app_dir/build/linux-release.log" >&2)

# Same Flutter as this clone's, so upgrading it upgrades the release build too.
# GitHub's workflow (.github/workflows/linux.yml) has no Flutter of its own and
# passes FLUTTER_VERSION instead.
flutter_version="${FLUTTER_VERSION:-}"
if [ -z "$flutter_version" ]; then
    flutter_version="$(flutter --version --machine 2>/dev/null \
        | sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' || true)"
fi
flutter_version="${flutter_version:-3.50.0}"
image="chemkova-linux-build:$flutter_version"

# Only the commit tagged with the version is the official release; any
# other build says in the app that it's one between releases.
commit="$(git -C "$repo_dir" rev-parse --short HEAD)"
official=false
if git -C "$repo_dir" tag --points-at HEAD | grep -qxF "v$version"; then
    official=true
else
    echo "Note: HEAD isn't tagged v$version, so this build says it's not an official release." >&2
fi

if [ -n "$(git -C "$repo_dir" status --porcelain --untracked-files=no)" ]; then
    echo "Note: uncommitted changes are left out; building commit $(git -C "$repo_dir" rev-parse --short HEAD)." >&2
fi

docker build --build-arg FLUTTER_VERSION="$flutter_version" -t "$image" \
    "$app_dir/tool/linux-release" >&2

# The source goes in and the archive comes out through stdin and stdout, so
# nothing in the container writes root-owned files into the clone.
git -C "$repo_dir" archive --format=tar HEAD \
    | docker run --rm -i -v chemkova-pub-cache:/root/.pub-cache "$image" \
        bash -c '
            set -euo pipefail
            mkdir /src && cd /src && tar -x
            cd apps/chemkova
            flutter pub get >&2
            flutter build linux --release \
                --dart-define=CHEMKOVA_OFFICIAL="$2" \
                --dart-define=CHEMKOVA_COMMIT="$3" >&2
            bundle=build/linux/x64/release/bundle
            echo "Newest versioned symbols the bundle needs:" >&2
            objdump -T "$bundle/chemkova" "$bundle"/lib/*.so \
                | grep -oE "GLIBC(XX)?_[0-9.]+" | sort -uV \
                | awk -F_ "{ newest[\$1] = \$0 } END { for (k in newest) print \"  \" newest[k] }" >&2
            # System libraries such as GTK come from the user'"'"'s own
            # distribution; only what Flutter builds belongs here.
            echo "Libraries in the bundle:" >&2
            ls "$bundle/lib" | sed "s/^/  /" >&2
            cp ../../LICENSE "$bundle/"
            cp assets/licenses/material-icons-license.txt "$bundle/"
            gzip -dc "$bundle/data/flutter_assets/NOTICES.Z" > "$bundle/THIRD-PARTY-NOTICES.txt"
            tar -C "$(dirname "$bundle")" -cz --transform "s,^bundle,$1," bundle
        ' _ "$name" "$official" "$commit" > "$out.part"

mv "$out.part" "$out"
echo "Wrote $out" >&2

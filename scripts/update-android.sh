#!/bin/bash
# Takes the code the iOS version shares with the Android version, at one of its
# commits, into upstream/android, and records the commit and every file's
# SHA-256 in upstream/android.lock.json.
#
#   scripts/update-android.sh [--from <checkout or URL>] <ref>
#       for example: scripts/update-android.sh main
#                    scripts/update-android.sh --from ~/src/-Orcinus c2dc23e0bc1b54595f8c89d0f7f1af39514d70e6
#
# The shared code keeps the Android version's paths: the engine facade
# (orca_engine_adapter) with its source list and its suites, the toolpaths file
# format, the 3D view's triangle tree and convex hull with their suite, the
# libvgcode OpenGL ES patch, the modules' strings (strings.xml in
# every language, which scripts/generate-strings.py turns into String
# Catalogs), the G-code comparison with desktop OrcaSlicer (scripts/golden),
# and the launcher icon (branding/icon.svg and the adaptive icon's layers, which
# scripts/generate-app-icon.swift draws the app icon from). The Android-only files of those directories (the JNI bridges, the logcat sink,
# the JNI library's build) are left out; the lock keeps their hashes, so a
# change to the code the iOS version ports by hand shows. The copy is never
# edited here: a change goes to the Android version first and comes back with
# this script.
#
# Afterwards rebuild the engine, run the facade's suite in the simulator
# (scripts/engine-test.sh orca_engine_adapter_tests), review the changes, and
# only then stage upstream/android and its lock file.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
from="https://github.com/ArtLoz/-Orcinus.git"
while [[ $# -gt 1 ]]; do
    case "$1" in
        --from) from="$2"; shift 2 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done
ref="${1:?usage: scripts/update-android.sh [--from <checkout or URL>] <ref>}"

paths=(
    slicing/native/src/main/cpp
    slicing/native/src/test/cpp
    render/gcode/src/main/cpp
    render/scene/src/main/cpp
    render/scene/src/test/cpp
    engine/patches
    ':(glob)**/src/main/res/values*/strings.xml'
    scripts/golden
    branding/icon.svg
    app/src/main/res/mipmap-anydpi-v33/ic_launcher.xml
    app/src/main/res/values/launcher_colors.xml
    app/src/main/res/drawable/ic_launcher_foreground.xml
)
excluded=(
    slicing/native/src/main/cpp/native_bridge.cpp
    slicing/native/src/main/cpp/android_log_sink.cpp
    render/gcode/src/main/cpp/toolpaths_bridge.cpp
    render/gcode/src/main/cpp/CMakeLists.txt
    render/scene/src/main/cpp/scene_bridge.cpp
    render/scene/src/main/cpp/CMakeLists.txt
)
target="$repo/upstream/android"
lock="$repo/upstream/android.lock.json"

if [[ -f "$lock" ]] && ! "$repo/scripts/verify-upstream.sh" --android >/dev/null; then
    echo "Refusing to replace upstream/android: it differs from its lock file" >&2
    exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
git init --quiet --bare "$work/source.git"
fetch=(git -C "$work/source.git" fetch --quiet --depth 1 --no-tags)
if [[ -d "$from" ]]; then
    # A local checkout serves any of its commits, pushed or not.
    from="$(cd "$from" && pwd)"
    fetch+=(--upload-pack "git -c uploadpack.allowAnySHA1InWant=true upload-pack")
fi
"${fetch[@]}" "$from" "$ref"
commit="$(git -C "$work/source.git" rev-parse 'FETCH_HEAD^{commit}')"

mkdir "$work/tree"
git -C "$work/source.git" archive "$commit" -- "${paths[@]}" | tar -x -C "$work/tree"
mkdir "$work/excluded"
for file in "${excluded[@]}"; do
    [[ -f "$work/tree/$file" ]] || { echo "Excluded file $file no longer exists at $commit; review the exclusions" >&2; exit 1; }
    mkdir -p "$work/excluded/$(dirname "$file")"
    mv "$work/tree/$file" "$work/excluded/$file"
done

rm -rf "$target"
mkdir -p "$target"
cp -R "$work/tree/." "$target/"

repository="$from"
[[ -d "$from" ]] && repository="https://github.com/ArtLoz/-Orcinus.git"
committed="$(git -C "$work/source.git" show -s --format=%cI "$commit")"
/usr/bin/python3 -I - "$lock" "$target" "$work/excluded" "$repository" "$commit" "$committed" "${#paths[@]}" "${paths[@]}" "${excluded[@]}" <<'EOF'
import hashlib, json, os, sys
lock_path, target, excluded_copy, repository, commit, committed, count = sys.argv[1:8]
rest = sys.argv[8:]
paths, excluded = rest[:int(count)], rest[int(count):]

def hashes(directory):
    files = {}
    for root, _, names in os.walk(directory):
        for name in names:
            path = os.path.join(root, name)
            with open(path, "rb") as f:
                files[os.path.relpath(path, directory)] = hashlib.sha256(f.read()).hexdigest()
    return dict(sorted(files.items()))

lock = {
    "repository": repository,
    "commit": commit,
    "committed": committed,
    "sourceDirectory": "upstream/android",
    "paths": paths,
    "excluded": excluded,
    # The Android-only files the iOS version ports by hand, to see when they change.
    "excludedFiles": hashes(excluded_copy),
    "files": hashes(target),
}
with open(lock_path, "w") as f:
    json.dump(lock, f, indent=2)
    f.write("\n")
EOF

echo "upstream/android updated to $commit ($(/usr/bin/python3 -I -c 'import json, sys; print(len(json.load(open(sys.argv[1]))["files"]))' "$lock") files)"
# The bridge follows the facade's header, the String Catalogs the strings.
/usr/bin/python3 -I "$repo/scripts/generate-native-bridge.py"
/usr/bin/python3 -I "$repo/scripts/generate-strings.py"
echo "Rebuild the engine (scripts/package-engine.sh), run orca_engine_adapter_tests and the Swift tests,"
echo "check scripts/port-status.sh, then stage upstream/android, its lock file and the generated bridge."

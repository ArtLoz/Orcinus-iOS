#!/bin/bash
# Slices the same models with the same profiles in the iOS Simulator, through
# the app's engine facade, and with the official desktop OrcaSlicer build of the
# pinned release, then compares the G-code. The counterpart of the Android
# version's scripts/golden.ps1, with its models, profiles and acceptance
# criteria (upstream/android/scripts/golden: golden.py and cases.json).
#
#   scripts/golden.sh [--model <name>[,<name>...]]... [--desktop-arch x86_64|arm64] [--no-build]
#
#   --model:        cases of cases.json; all by default
#   --desktop-arch: the slice of the universal desktop build that slices the
#                   reference: x86_64 (the default, under Rosetta) or arm64
#   --no-build:     take the orca_engine_slice already built instead of building
#                   it (incrementally) with scripts/engine.sh first
#   ORCINUS_SIMULATOR=<udid> picks the simulator, as for scripts/engine-test.sh;
#   by default the first available iPhone with the newest iOS runtime, booted
#   if needed.
#   ORCINUS_DESKTOP_APP=<path to OrcaSlicer.app> takes the desktop build from
#   elsewhere than /Applications, such as a copy of the release's disk image,
#   so the one installed for daily use need not be replaced.
#
# The engine is built without FMA contraction (engine/cmake/ios.toolchain.cmake),
# as the Android version's is, to compute as OrcaSlicer's x86-64 desktop builds
# do; Android's script compares with the Windows one. The macOS build's x86_64
# slice is such a build. Its arm64 slice is compiled with FMA and differs from
# its own x86_64 slice beyond golden.py's tolerances (V: the anchors of the
# sparse infill, 1.3 % in a layer, 0.67 % of the filament), and from the
# simulator in the same way, so it is the reference only on request.
#
# Needs: OrcaSlicer for macOS of the release in upstream/orca.lock.json in
# /Applications (or ORCINUS_DESKTOP_APP), Rosetta for its x86_64 slice,
# Python 3.10 or newer.
# Everything goes to engine/build/golden.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
models=()
desktop_arch=x86_64
build=1
while [[ $# -gt 0 ]]; do
    case "$1" in
        --model)
            [[ -n "${2:-}" ]] || { echo "--model takes case names" >&2; exit 2; }
            IFS=, read -r -a names <<< "$2"
            models+=("${names[@]}")
            shift 2 ;;
        --desktop-arch)
            [[ "${2:-}" =~ ^(x86_64|arm64)$ ]] || { echo "--desktop-arch takes x86_64 or arm64" >&2; exit 2; }
            desktop_arch="$2"
            shift 2 ;;
        --no-build) build=0; shift ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done

# golden.py writes the models with Path.write_text(newline=), new in Python
# 3.10; macOS's /usr/bin/python3 is 3.9.
python=""
for candidate in python3 /opt/homebrew/bin/python3 /usr/local/bin/python3 /usr/bin/python3; do
    if command -v "$candidate" >/dev/null && "$candidate" -I -c 'import sys; sys.exit(sys.version_info < (3, 10))' 2>/dev/null; then
        python="$(command -v "$candidate")"
        break
    fi
done
[[ -n "$python" ]] || { echo "Python 3.10 or newer is required: brew install python" >&2; exit 1; }

# The official macOS build of the release pinned in upstream/orca.lock.json:
# its version, the commit it was built from (OrcaSlicer keeps the short hash,
# git rev-parse --short, in its binary) and an intact signature.
lock="$repo/upstream/orca.lock.json"
release="$(plutil -extract release raw -o - "$lock")"
commit="$(plutil -extract commit raw -o - "$lock")"
desktop_app="${ORCINUS_DESKTOP_APP:-/Applications/OrcaSlicer.app}"
desktop="$desktop_app/Contents/MacOS/OrcaSlicer"
[[ -x "$desktop" ]] || { echo "OrcaSlicer ${release#v} for macOS is not at $desktop_app" >&2; exit 1; }
version="$(plutil -extract CFBundleShortVersionString raw -o - "$desktop_app/Contents/Info.plist")"
if [[ "v$version" != "$release" ]]; then
    echo "$desktop_app is $version and upstream is $release: install OrcaSlicer ${release#v}" >&2
    exit 1
fi
LC_ALL=C grep -q -a -F "${commit:0:7}" "$desktop" || { echo "$desktop was not built from $commit" >&2; exit 1; }
codesign --verify --strict "$desktop_app" || { echo "$desktop_app is not intact (codesign --verify)" >&2; exit 1; }
[[ " $(lipo -archs "$desktop") " == *" $desktop_arch "* ]] || { echo "$desktop has no $desktop_arch slice" >&2; exit 1; }
if ! arch "-$desktop_arch" /usr/bin/true 2>/dev/null; then
    echo "$desktop_arch code does not run here; for x86_64: softwareupdate --install-rosetta" >&2
    exit 1
fi

# The profiles and the case names of cases.json, as shell assignments.
cases="$repo/upstream/android/scripts/golden/cases.json"
read_cases() {
    "$python" -I - "$cases" <<'EOF'
import json, shlex, sys
cases = json.load(open(sys.argv[1], encoding='utf-8'))
profiles = cases['profiles']
for key in ('printer_model', 'printer', 'filament', 'process'):
    print(f'{key}={shlex.quote(profiles[key])}')
print('vendors=(' + ' '.join(map(shlex.quote, profiles['vendors'])) + ')')
print('all_models=(' + ' '.join(map(shlex.quote, cases['models'])) + ')')
EOF
}
values="$(read_cases)"
eval "$values"
(( ${#models[@]} )) || models=("${all_models[@]}")
for name in "${models[@]}"; do
    [[ " ${all_models[*]} " == *" $name "* ]] || { echo "No case $name in $cases" >&2; exit 2; }
done

slicer="$repo/engine/build/engine-ios-simulator/tests/golden/orca_engine_slice"
if (( build )); then
    # A worktree that links engine/build of another checkout builds there and passes --no-build.
    "$repo/scripts/engine.sh" --stage engine --platform simulator --target orca_engine_slice \
        || { echo "Building orca_engine_slice failed" >&2; exit 1; }
fi
[[ -x "$slicer" ]] || { echo "$slicer is missing; run scripts/engine.sh --stage engine --target orca_engine_slice" >&2; exit 1; }

udid="${ORCINUS_SIMULATOR:-}"
if [[ -z "$udid" ]]; then
    udid="$(xcrun simctl list devices available -j | /usr/bin/python3 -I -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
runtimes = sorted((r for r in devices if ".iOS-" in r), key=lambda r: [int(p) for p in r.rsplit(".iOS-", 1)[1].split("-")], reverse=True)
for runtime in runtimes:
    for device in devices[runtime]:
        if device["name"].startswith("iPhone"):
            print(device["udid"])
            sys.exit(0)
')"
fi
[[ -n "$udid" ]] || { echo "No available iPhone simulator" >&2; exit 1; }
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b >/dev/null

# golden.py takes the repository from its own path, two levels up, as in the
# Android version's scripts/golden. Here it lives in upstream/android, so it
# is loaded as a module and its paths into the repository are moved to this
# one. -B keeps its bytecode out of upstream/android, which holds only the
# files of its lock (scripts/verify-upstream.sh).
golden() {
    "$python" -I -B - "$repo" "$@" <<'EOF'
import importlib.util
import sys
from pathlib import Path

repo = Path(sys.argv[1])
source = repo / 'upstream/android/scripts/golden/golden.py'
spec = importlib.util.spec_from_file_location('golden', source)
golden = importlib.util.module_from_spec(spec)
spec.loader.exec_module(golden)
vendored = golden.REPO
for name, value in list(vars(golden).items()):
    if isinstance(value, Path) and (value == vendored or vendored in value.parents):
        setattr(golden, name, repo / value.relative_to(vendored))
sys.argv = [str(source)] + sys.argv[2:]
sys.exit(golden.main())
EOF
}

work="$repo/engine/build/golden"
golden prepare --out "$work"

# The layout Android's script makes on the phone, and the app in its storage:
# vendor profiles and runtime tables in resources (orca_engine_slice installs
# the printer as the Setup Wizard does), an empty data directory, a temporary
# one. A simulator process reads the Mac's file system, so the layout is made
# in the work directory, and golden.py finds the facade's G-code where the
# Android script pulls it to, <work>/android.
device="$work/simulator"
orca="$repo/upstream/OrcaSlicer/resources"
rm -rf "$device" "$work/android"
mkdir -p "$device/orca/data" "$device/orca/resources/profiles" "$device/tmp" "$device/out"
cp -R "$orca/info" "$orca/flush" "$device/orca/resources/"
for vendor in "${vendors[@]}"; do
    cp -R "$orca/profiles/$vendor.json" "$orca/profiles/$vendor" "$device/orca/resources/profiles/"
done
ln -s simulator/out "$work/android"

echo "OrcaSlicer $version ($desktop_arch) against orca_engine_slice in simulator $udid"
for name in "${models[@]}"; do
    echo "=== $name"
    desktop_out="$work/desktop/$name"
    rm -rf "$desktop_out"
    mkdir -p "$desktop_out"
    # --arrange 0 keeps the model where prepare placed it.
    arch "-$desktop_arch" "$desktop" --datadir "$work/datadir" \
        --load-settings "$work/profiles/machine.json;$work/profiles/process.json" \
        --load-filaments "$work/profiles/filament.json" \
        --arrange 0 --slice 0 --outputdir "$desktop_out" "$work/models/$name.stl" \
        || { echo "Desktop OrcaSlicer failed on $name with exit code $?" >&2; exit 1; }
    SIMCTL_CHILD_TMPDIR="$device/tmp" xcrun simctl spawn "$udid" "$slicer" \
        "$device/orca/data" "$device/orca/resources" "$device/tmp" \
        "$work/models/$name.stl" "$device/out/$name.gcode" \
        "$printer_model" "$printer" "$filament" "$process"
done

golden compare --out "$work" --models "${models[@]}" \
    || { echo "G-code differs from desktop OrcaSlicer beyond the tolerances" >&2; exit 1; }

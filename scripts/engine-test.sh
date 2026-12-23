#!/bin/bash
# Runs the engine's test suites, built for the iOS Simulator, in a simulator.
#
#   scripts/engine-test.sh <suite> [Catch2 arguments...]
#
#   suite: libslic3r_tests | fff_print_tests (OrcaSlicer's own suites)
#          orca_engine_adapter_tests (the shared facade's integration suite)
#          orcinus_mesh_tree_tests (the 3D view's triangle tree, shared with Android)
#   ORCINUS_SIMULATOR=<udid> picks the simulator; by default the first available
#   iPhone with the newest iOS runtime, booted if needed.
#
# Build the suites first: scripts/engine.sh --stage engine --target libslic3r_tests,fff_print_tests
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
suite="${1:?suite: libslic3r_tests, fff_print_tests, orca_engine_adapter_tests or orcinus_mesh_tree_tests}"
shift

build="$repo/engine/build/engine-ios-simulator"
case "$suite" in
    libslic3r_tests) binary="$build/tests/libslic3r/libslic3r_tests" ;;
    fff_print_tests) binary="$build/tests/fff_print/fff_print_tests" ;;
    orca_engine_adapter_tests) binary="$build/tests/orca_engine_adapter/orca_engine_adapter_tests" ;;
    orcinus_mesh_tree_tests) binary="$build/tests/mesh_tree/orcinus_mesh_tree_tests" ;;
    *) echo "Unknown suite: $suite" >&2; exit 2 ;;
esac
[[ -x "$binary" ]] || { echo "$binary is not built" >&2; exit 1; }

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

if [[ "$suite" != orca_engine_adapter_tests ]]; then
    echo "Running $suite in simulator $udid"
    xcrun simctl spawn "$udid" "$binary" "$@"
    exit
fi

# The layout the Android script makes on the phone, and the app in its storage:
# Orca's resources the app ships, read-only; Orca's test data; an empty data
# directory, where the engine installs vendor bundles; a temporary directory.
# A simulator process reads the Mac's file system, so the resources are links
# into the submodule.
device="$build/tests/orca_engine_adapter/device"
orca="$repo/upstream/OrcaSlicer"
rm -rf "$device"
mkdir -p "$device/orca/data" "$device/orca/resources/images" "$device/tmp/orca"
ln -s "$orca/tests/data" "$device/data"
for dir in profiles profiles_template info flush printers handy_models calib textures filament_mixing; do
    ln -s "$orca/resources/$dir" "$device/orca/resources/$dir"
done
# The pictures PartPlate::render_logo() lays on a Bambu Lab plate.
for image in "$orca"/resources/images/{bbl_bed_*.svg,orca_bed_pct_left.svg,*_extruder_only_area*.svg,bbl_cali_lines.svg}; do
    ln -s "$image" "$device/orca/resources/images/"
done

run() {
    echo "=== $suite $*"
    SIMCTL_CHILD_TMPDIR="$device/tmp" xcrun simctl spawn "$udid" "$binary" "$@"
}

status=0
if [[ $# -eq 0 ]]; then
    # The engine starts once per process: the first-run cases need their own
    # process and an empty data directory, and leave a configured one behind.
    run '[FirstRun]' || status=1
    rm -rf "$device/orca/data" && mkdir -p "$device/orca/data"
    # The text tool's cases emboss with Android's system font,
    # /system/fonts/Roboto-Regular.ttf, which iOS does not have (engine/README.md).
    set -- '~"Text and SVG are embossed*" ~"The text tool'"'"'s styles*" ~"A text is turned*"'
fi
run "$@" || status=1
exit $status

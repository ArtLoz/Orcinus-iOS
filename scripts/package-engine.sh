#!/bin/bash
# Builds OrcaEngine.framework for the simulator and devices and packages both
# into slicing/Frameworks/OrcaEngine.xcframework, the binary target of the
# Swift package `slicing` (SlicingNative imports it).
#
#   scripts/package-engine.sh [--android-dir <path>]
#
# The dependencies of both platforms must be built first:
#   scripts/engine.sh --stage deps --platform simulator
#   scripts/engine.sh --stage deps --platform device
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
engine_args=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --android-dir) engine_args+=(--android-dir "$2"); shift 2 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done

frameworks=()
for platform in simulator device; do
    "$repo/scripts/engine.sh" --stage engine --platform "$platform" --target OrcaEngine ${engine_args[@]+"${engine_args[@]}"}
    frameworks+=(-framework "$repo/engine/build/engine-ios-$platform/OrcaEngine.framework")
done

output="$repo/slicing/Frameworks/OrcaEngine.xcframework"
rm -rf "$output"
mkdir -p "$(dirname "$output")"
xcodebuild -create-xcframework "${frameworks[@]}" -output "$output"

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
    framework="$repo/engine/build/engine-ios-$platform/OrcaEngine.framework"
    # A device has the system's libraries and nothing of this Mac's disk, which
    # the simulator would load a library from without a word.
    foreign="$(xcrun otool -L "$framework/OrcaEngine" | tail -n +2 | awk '{print $1}' | grep -vE '^(/usr/lib/|/System/Library/|@rpath/OrcaEngine\.framework/)' || true)"
    foreign+="$(xcrun otool -l "$framework/OrcaEngine" | awk '/LC_RPATH/{r=1} r&&$1=="path"{print $2; r=0}' | grep '^/' || true)"
    if [[ -n "$foreign" ]]; then
        echo "OrcaEngine for the $platform needs what no device has: $foreign" >&2
        exit 1
    fi
    # The framework's symbols for crash reports, which the XCFramework carries
    # and an archive keeps beside the app's: Crashlytics and Xcode's Organizer
    # name the engine's frames with them. The engine is built without debug
    # information (dsymutil says so), so the dSYM holds the symbol table: the
    # functions, without their lines.
    dsym="$framework.dSYM"
    rm -rf "$dsym"
    xcrun dsymutil "$framework/OrcaEngine" -o "$dsym"
    frameworks+=(-framework "$framework" -debug-symbols "$dsym")
done

output="$repo/slicing/Frameworks/OrcaEngine.xcframework"
rm -rf "$output"
mkdir -p "$(dirname "$output")"
xcodebuild -create-xcframework "${frameworks[@]}" -output "$output"

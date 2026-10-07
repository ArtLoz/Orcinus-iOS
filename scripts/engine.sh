#!/bin/bash
# Builds OrcaSlicer's dependencies and its engine for iOS.
#
#   scripts/engine.sh [--stage deps|engine|all] [--platform simulator|device] [--target a,b,...]
#                     [--android-dir <path>]
#
#   deps:   the iOS dependency prefix, from Orca's own recipes (~10 min on an M3 Pro)
#   engine: libslic3r, libvgcode, the engine facade and the test suites, or
#           only the given targets
#   --android-dir: a checkout of the Android version to take the shared code
#                  from instead of upstream/android, to try a newer commit
#                  before scripts/update-android.sh brings it in
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
stage=all
platform=simulator
targets=""
android_dir="$repo/upstream/android"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --stage) stage="$2"; shift 2 ;;
        --platform) platform="$2"; shift 2 ;;
        --target) targets="$2"; shift 2 ;;
        --android-dir) android_dir="$(cd "$2" && pwd)"; shift 2 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done
[[ "$stage" =~ ^(deps|engine|all)$ ]] || { echo "--stage must be deps, engine, or all" >&2; exit 2; }
[[ "$platform" =~ ^(simulator|device)$ ]] || { echo "--platform must be simulator or device" >&2; exit 2; }

# Native arm64 tools only. An x86_64 cmake, make, or perl running under Rosetta
# starts every compiler as x86_64 too, and autotools then see an Intel host.
if [[ "$(sysctl -in sysctl.proc_translated)" == 1 ]]; then
    echo "This shell runs under Rosetta; open a native (arm64) terminal" >&2
    exit 1
fi
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
# autoreconf, libtool, and makeinfo rebuild MPFR's configure script and manual,
# as on Android, where the portable MSYS2 provides them.
for tool in cmake ninja git autoreconf glibtoolize makeinfo; do
    command -v "$tool" >/dev/null || { echo "$tool is missing: brew install cmake ninja git autoconf automake libtool texinfo" >&2; exit 1; }
done
if ! file -b "$(command -v cmake)" | grep -q arm64; then
    echo "$(command -v cmake) is not an arm64 build" >&2
    exit 1
fi

toolchain="$repo/engine/cmake/ios-$platform.toolchain.cmake"
deps_build="$repo/engine/build/deps-ios-$platform"

if [[ "$stage" == deps || "$stage" == all ]]; then
    cmake -S "$repo/engine/deps" -B "$deps_build" -G Ninja "-DCMAKE_TOOLCHAIN_FILE=$toolchain"
    # Every dependency builds in parallel itself; the superbuild runs them one at a time.
    cmake --build "$deps_build" -- -j1
fi

if [[ "$stage" == engine || "$stage" == all ]]; then
    cd "$repo/engine"
    cmake --preset "ios-$platform" "-DORCINUS_ANDROID_DIR=$android_dir"
    if [[ -n "$targets" ]]; then
        cmake --build --preset "ios-$platform" --target ${targets//,/ }
    else
        cmake --build --preset "ios-$platform"
    fi
fi

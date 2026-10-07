#!/bin/bash
# Runs the app's scenarios (app/UITests) in simulators, light and dark, and
# exports the screenshots they attach, to pair with the Android version's.
#
#   scripts/ui-scenarios.sh [--device <name-or-udid>]... [--only <Class[/test]>] [--appearance light|dark|both]
#
# Without --device it runs on an iPhone 17 Pro and an iPad Pro 11-inch (M5).
# Screenshots land in build/ui/<device>/<appearance>/<name>.png, the result
# bundles next to them. The simulator's appearance is put back afterwards.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
devices=()
only=()
appearances=(light dark)
while (( $# )); do
    case "$1" in
        --device) devices+=("$2"); shift 2 ;;
        --only) only+=("-only-testing:OrcinusUITests/$2"); shift 2 ;;
        --appearance)
            case "$2" in
                both) appearances=(light dark) ;;
                light|dark) appearances=("$2") ;;
                *) echo "--appearance takes light, dark or both" >&2; exit 1 ;;
            esac
            shift 2 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done
(( ${#devices[@]} )) || devices=("iPhone 17 Pro" "iPad Pro 11-inch (M5)")

derived="$repo/build/DerivedData"
output="$repo/build/ui"
cd "$repo"
xcodegen generate --quiet
xcodebuild build-for-testing -project Orcinus.xcodeproj -scheme Orcinus \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$derived" -quiet

# The UDID of an available simulator, by name or UDID; the newest runtime wins.
udid_of() {
    xcrun simctl list devices available -j | /usr/bin/python3 -I -c '
import json, sys
wanted = sys.argv[1]
found = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for device in devices:
        if wanted in (device["name"], device["udid"]):
            found.append((runtime, device["udid"]))
if not found:
    sys.exit(f"No available simulator named {wanted}")
print(sorted(found)[-1][1])
' "$1"
}

status=0
for device in "${devices[@]}"; do
    udid="$(udid_of "$device")"
    xcrun simctl boot "$udid" 2>/dev/null || true
    xcrun simctl bootstatus "$udid" -b >/dev/null
    previous="$(xcrun simctl ui "$udid" appearance)"
    for appearance in "${appearances[@]}"; do
        xcrun simctl ui "$udid" appearance "$appearance"
        result="$output/$device/$appearance.xcresult"
        screenshots="$output/$device/$appearance"
        rm -rf "$result" "$screenshots"
        mkdir -p "$screenshots"
        echo "== $device, $appearance"
        if ! xcodebuild test-without-building -project Orcinus.xcodeproj -scheme Orcinus \
            -destination "id=$udid" -derivedDataPath "$derived" -resultBundlePath "$result" \
            ${only[@]+"${only[@]}"} -quiet; then
            status=1
        fi
        # The attachments come out under generated names; the manifest gives theirs.
        exported="$(mktemp -d)"
        xcrun xcresulttool export attachments --path "$result" --output-path "$exported" >/dev/null
        /usr/bin/python3 -I -c '
import json, os, shutil, sys
exported, target = sys.argv[1:3]
for test in json.load(open(os.path.join(exported, "manifest.json"))):
    for attachment in test.get("attachments", []):
        name = attachment.get("suggestedHumanReadableName") or attachment["exportedFileName"]
        # "shell-page_0_<UUID>.png" is the attachment named "shell-page".
        base = name.split("_0_")[0] if "_0_" in name else os.path.splitext(name)[0]
        shutil.copy(os.path.join(exported, attachment["exportedFileName"]), os.path.join(target, base + ".png"))
' "$exported" "$screenshots"
        rm -rf "$exported"
        ls "$screenshots"
    done
    xcrun simctl ui "$udid" appearance "$previous"
done
exit $status

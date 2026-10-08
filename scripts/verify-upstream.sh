#!/bin/bash
# Verifies the code this repository takes unmodified:
#   - the OrcaSlicer submodule is at the pinned commit with a clean worktree;
#   - upstream/android, the code shared with the Android version, holds exactly
#     the files upstream/android.lock.json records.
#
#   scripts/verify-upstream.sh [--orca | --android]      both by default
#
# Dependency versions are not duplicated in this repository: engine/deps builds
# OrcaSlicer's own recipes from this checkout, so the commit and a clean tree pin them.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
check_orca=1
check_android=1
case "${1:-}" in
    "") ;;
    --orca) check_android=0 ;;
    --android) check_orca=0 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
esac

if (( check_orca )); then
    lock="$repo/upstream/orca.lock.json"
    read -r release commit source_dir < <(/usr/bin/python3 -I -c '
import json, sys
lock = json.load(open(sys.argv[1]))
print(lock["release"], lock["commit"], lock["sourceDirectory"])
' "$lock")
    source="$repo/$source_dir"

    [[ -e "$source/.git" ]] || { echo "OrcaSlicer submodule is missing at $source" >&2; exit 1; }
    head="$(git -C "$source" rev-parse HEAD)"
    [[ "$head" == "$commit" ]] || { echo "OrcaSlicer revision mismatch: expected $commit, found $head" >&2; exit 1; }
    [[ -z "$(git -C "$source" status --porcelain)" ]] || { echo "OrcaSlicer submodule contains local changes" >&2; exit 1; }

    echo "OrcaSlicer $release verified at $head with a clean worktree"
    # The design system's icons and the features' pictures are generated from OrcaSlicer's resources.
    /usr/bin/python3 -I "$repo/scripts/generate-orca-icons.py" --check
    /usr/bin/python3 -I "$repo/scripts/convert-orca-shaders.py" --check
fi

if (( check_android )); then
    /usr/bin/python3 -I - "$repo" <<'EOF'
import hashlib, json, os, sys
repo = sys.argv[1]
lock = json.load(open(os.path.join(repo, "upstream/android.lock.json")))
target = os.path.join(repo, lock["sourceDirectory"])
found = {}
for root, _, names in os.walk(target):
    for name in names:
        path = os.path.join(root, name)
        with open(path, "rb") as f:
            found[os.path.relpath(path, target)] = hashlib.sha256(f.read()).hexdigest()
expected = lock["files"]
problems = [f"missing {p}" for p in sorted(expected.keys() - found.keys())]
problems += [f"not in the lock file {p}" for p in sorted(found.keys() - expected.keys())]
problems += [f"changed {p}" for p in sorted(expected.keys() & found.keys()) if expected[p] != found[p]]
if problems:
    print("upstream/android differs from its lock file:", *problems, sep="\n  ", file=sys.stderr)
    print("Change the Android version and bring it back with scripts/update-android.sh", file=sys.stderr)
    sys.exit(1)
print(f"Android shared code verified at {lock['commit']}: {len(found)} files unchanged")
EOF
    # The bridge to the facade is generated from its header in upstream/android.
    /usr/bin/python3 -I "$repo/scripts/generate-native-bridge.py" --check
    /usr/bin/python3 -I "$repo/scripts/generate-strings.py" --check
fi

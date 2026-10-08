#!/bin/bash
# Moves the OrcaSlicer submodule to another release or commit and records it in
# upstream/orca.lock.json.
#
#   scripts/update-orca.sh <tag-or-commit>      for example: scripts/update-orca.sh v2.4.3
#
# Refuses to touch a worktree with local changes. Afterwards rebuild the
# dependencies and the engine, run Orca's test suites in the simulator, review
# the upstream changes, and only then stage the lock file and the submodule pointer.
set -euo pipefail

ref="${1:?usage: scripts/update-orca.sh <tag-or-commit>}"
repo="$(cd "$(dirname "$0")/.." && pwd)"
lock="$repo/upstream/orca.lock.json"
source="$repo/$(/usr/bin/python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["sourceDirectory"])' "$lock")"

[[ -e "$source/.git" ]] || { echo "Initialize the OrcaSlicer submodule before updating: $source" >&2; exit 1; }
[[ -z "$(git -C "$source" status --porcelain)" ]] || { echo "Refusing to update an OrcaSlicer worktree with local changes" >&2; exit 1; }

git -C "$source" fetch --depth 1 origin "$ref"
git -C "$source" checkout --detach FETCH_HEAD
commit="$(git -C "$source" rev-parse HEAD)"

/usr/bin/python3 -I - "$lock" "$ref" "$commit" <<'EOF'
import json, sys
path, ref, commit = sys.argv[1:4]
with open(path) as f:
    lock = json.load(f)
lock["release"] = ref
lock["commit"] = commit
with open(path, "w") as f:
    json.dump(lock, f, indent=2)
    f.write("\n")
EOF

echo "OrcaSlicer updated to $ref at $commit"
# The design system's icons, the features' pictures and the 3D view's shaders follow OrcaSlicer's resources.
/usr/bin/python3 -I "$repo/scripts/generate-orca-icons.py"
/usr/bin/python3 -I "$repo/scripts/convert-orca-shaders.py"
echo "Rebuild the dependencies and the engine, run the test suites, then stage the lock file and the submodule pointer."

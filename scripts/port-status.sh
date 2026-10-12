#!/bin/bash
# Shows what changed in the Android version since the iOS port took its files
# (docs/port-ledger.json): the Android commits after each ported file's
# android_commit, the files Android added, and the files it removed.
#
#   scripts/port-status.sh [--android <checkout>] [--ref <ref>] [--path <prefix>] [--add-new]
#
#   --android  a checkout of the Android version; without it a blob-less clone
#              is kept in build/android.git and fetched from GitHub
#   --ref      what to compare with (default: the Android version's main)
#   --path     only files under this Android path, e.g. domain/ or feature/prepare/
#   --add-new  record the files Android added in the ledger as todo
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
android=""
ref=""
prefix=""
add_new=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --android) android="$(cd "$2" && pwd)"; shift 2 ;;
        --ref) ref="$2"; shift 2 ;;
        --path) prefix="$2"; shift 2 ;;
        --add-new) add_new=1; shift ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done

ledger="$repo/docs/port-ledger.json"
if [[ -z "$android" ]]; then
    url="$(/usr/bin/python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["android"]["repository"])' "$ledger")"
    android="$repo/build/android.git"
    if [[ ! -d "$android" ]]; then
        git clone --quiet --bare --filter=blob:none "$url" "$android"
    else
        git -C "$android" fetch --quiet --filter=blob:none origin '+refs/heads/*:refs/heads/*'
    fi
    ref="${ref:-main}"
else
    ref="${ref:-HEAD}"
fi

/usr/bin/python3 -I - "$ledger" "$android" "$ref" "$prefix" "$add_new" "$repo/upstream/android.lock.json" <<'EOF'
import json, re, subprocess, sys

ledger_path, android, ref, prefix, add_new, lock_path = sys.argv[1:7]
ledger = json.load(open(ledger_path, encoding='utf-8'))
files = ledger['files']
# The shared files are the copy in upstream/android, taken whole at the lock's commit.
vendored = json.load(open(lock_path, encoding='utf-8'))['commit']

def git(*args):
    return subprocess.run(['git', '-C', android, *args], check=True, capture_output=True, text=True).stdout

head = git('rev-parse', ref + '^{commit}').strip()
tracked = re.compile(r'\.(kt|aidl|cpp|hpp|h)$|/res/values[^/]*/strings\.xml$|build\.gradle\.kts$|CMakeLists\.txt$')
modules = ('app', 'core', 'data', 'domain', 'feature', 'network', 'render', 'slicing', 'storage')
current = {
    path for path in git('ls-tree', '-r', '--name-only', head).split('\n')
    if path.split('/')[0] in modules and tracked.search(path) and path.startswith(prefix)
}
selected = {path: entry for path, entry in files.items() if path.startswith(prefix)}

print(f"Android {ref} = {head[:10]}, ledger baseline {ledger['android']['baseline'][:10]}")

changed = []
for path, entry in sorted(selected.items()):
    since = vendored if entry['status'] == 'shared' else entry.get('android_commit')
    if not since or entry['status'] in ('n/a',) or path not in current:
        continue
    log = git('log', '--format=%h %ad %s', '--date=short', f'{since}..{head}', '--', path).strip()
    if log:
        changed.append((path, entry['status'], log.split('\n')))
if changed:
    print(f"\nChanged in Android after the port took them ({len(changed)} files):")
    for path, status, commits in changed:
        print(f"  [{status}] {path}")
        for commit in commits:
            print(f"      {commit}")

added = sorted(current - files.keys())
if added:
    print(f"\nNew in Android, not in the ledger ({len(added)} files):")
    for path in added:
        print(f"  {path}")
# iOS-only entries have no Android file.
removed = sorted(path for path in selected if path not in current and selected[path]['status'] not in ('n/a', 'ios-only'))
if removed:
    print(f"\nRemoved from Android, still in the ledger ({len(removed)} files):")
    for path in removed:
        print(f"  {path}")

counts = {}
for entry in selected.values():
    counts[entry['status']] = counts.get(entry['status'], 0) + 1
print("\nLedger: " + ", ".join(f"{status} {count}" for status, count in sorted(counts.items())))
tests = [entry['tests'] for entry in selected.values() if 'tests' in entry]
if tests:
    print(f"Tests: Kotlin {sum(t['kotlin'] for t in tests)}, Swift {sum(t['swift'] for t in tests)}")

if add_new == '1' and added:
    for path in added:
        module = 'app' if path.startswith('app/') else '/'.join(path.split('/')[:2])
        files[path] = {'module': module, 'status': 'todo', 'ios': [], 'android_commit': None}
    ledger['files'] = dict(sorted(files.items()))
    with open(ledger_path, 'w', encoding='utf-8') as f:
        json.dump(ledger, f, ensure_ascii=False, indent=2)
        f.write('\n')
    print(f"Recorded {len(added)} new files as todo")
EOF

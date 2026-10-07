"""Records the port of Android files in docs/port-ledger.json.

    python3 -I scripts/port-ledger.py set <android-path>... --status done|partial|todo|n/a|replaced|ios-only
        [--ios <swift-path>]... [--commit <android-commit>] [--note <text>]
        [--done <declaration>]... [--todo <declaration>]... [--swift-tests <count>]
    python3 -I scripts/port-ledger.py show <android-path-prefix>

An Android path may be shortened to any unique suffix, such as theme/Color.kt.
--ios replaces the iOS paths of the file; --done and --todo record single
declarations of a file the port takes in parts; --swift-tests records how
many Swift tests port a Kotlin test file.
"""

import argparse
import json
import os
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(REPO, 'docs/port-ledger.json')
STATUSES = ('todo', 'partial', 'done', 'n/a', 'replaced', 'shared', 'ios-only')


def resolve(files, name):
    if name in files:
        return name
    matches = [path for path in files if path.endswith('/' + name)]
    if len(matches) != 1:
        sys.exit(f'{name}: {"no file" if not matches else f"{len(matches)} files"} in the ledger end with it')
    return matches[0]


def main():
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest='command', required=True)
    record = commands.add_parser('set')
    record.add_argument('paths', nargs='+')
    record.add_argument('--status', choices=STATUSES)
    record.add_argument('--ios', action='append')
    record.add_argument('--commit')
    record.add_argument('--note')
    record.add_argument('--done', action='append', default=[])
    record.add_argument('--todo', action='append', default=[])
    record.add_argument('--swift-tests', type=int)
    show = commands.add_parser('show')
    show.add_argument('prefix')
    args = parser.parse_args()

    with open(LEDGER, encoding='utf-8') as f:
        ledger = json.load(f)
    files = ledger['files']
    if args.command == 'show':
        for path, entry in files.items():
            if path.startswith(args.prefix) or path.endswith(args.prefix):
                print(path, json.dumps(entry, ensure_ascii=False))
        return
    for name in args.paths:
        entry = files[resolve(files, name)]
        if args.status:
            entry['status'] = args.status
        if args.ios is not None:
            entry['ios'] = args.ios
        if args.commit:
            entry['android_commit'] = args.commit
        if args.note is not None:
            entry['note'] = args.note
        for declaration in args.done:
            entry.setdefault('declarations', {})[declaration] = 'done'
        for declaration in args.todo:
            entry.setdefault('declarations', {})[declaration] = 'todo'
        if args.swift_tests is not None:
            entry.setdefault('tests', {'kotlin': 0, 'swift': 0})['swift'] = args.swift_tests
    with open(LEDGER, 'w', encoding='utf-8') as f:
        json.dump(ledger, f, ensure_ascii=False, indent=2)
        f.write('\n')


if __name__ == '__main__':
    main()

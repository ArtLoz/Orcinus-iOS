"""Puts OrcaSlicer's own texts into the app's bundle, as the Android version's
core/ui build tasks put them into its assets.

    python3 -I scripts/prepare-orca-texts.py <upstream/OrcaSlicer> <bundle's orca directory>

- prepareOrcaCatalogues: every gettext catalogue of the pinned OrcaSlicer
  (localization/i18n/<language>/OrcaSlicer_<language>.po) as i18n/<language>.po,
  with what msgfmt keeps of it: the header and the translated entries that are
  not fuzzy, without comments. OrcaCatalog reads the app's language, and the
  engine translates its own messages with it (setLanguage);
- prepareOrcaHints: resources/data/hints.ini as data/hints.ini (OrcaHints).

The destination is synchronised: a file is written only when its content
changed, and a catalogue OrcaSlicer no longer has is removed, as is web/text.js,
which OrcaSlicer 2.5.3 no longer has: its web pages' texts are its catalogues'.
"""

import glob
import os
import re
import shutil
import sys


def remove_surrounding(text, delimiter):
    """Kotlin's removeSurrounding(): both ends, or none."""
    if len(text) >= 2 * len(delimiter) and text.startswith(delimiter) and text.endswith(delimiter):
        return text[len(delimiter):-len(delimiter)]
    return text


def substring_after(text, delimiter):
    """Kotlin's substringAfter(): the whole text without the delimiter."""
    index = text.find(delimiter)
    return text if index < 0 else text[index + len(delimiter):]


def compact(po):
    """The entries the app reads, one after another; an entry is its lines without comments."""
    entries = []
    for entry in re.split(r'\n{2,}', po.replace('\r\n', '\n')):
        lines = [line for line in entry.split('\n') if line.strip()]
        fuzzy = any(line.startswith('#,') and any(flag.strip() == 'fuzzy' for flag in line[2:].split(',')) for line in lines)
        kept = [line for line in lines if not line.startswith('#')]
        if not kept:
            continue
        # The strings after msgstr, and the lines that continue them.
        in_msgstr = False
        translation = ''
        for line in kept:
            if line.startswith('msgstr'):
                in_msgstr = True
                translation += remove_surrounding(substring_after(line, ' ').strip(), '"')
            elif line.startswith('"'):
                if in_msgstr:
                    translation += remove_surrounding(line.strip(), '"')
            else:
                in_msgstr = False
        # The header's msgid is empty; a long msgid starts empty too, and goes on on the next line.
        header = len(kept) >= 2 and kept[0] == 'msgid ""' and kept[1].startswith('msgstr')
        if header or (not fuzzy and translation):
            entries.append('\n'.join(kept))
    return '\n\n'.join(entries) + '\n'


def write(path, text, written):
    written.add(path)
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            if f.read() == text:
                return False
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
    return True


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    orca, destination = sys.argv[1:3]
    written = set()
    changed = 0
    catalogues = sorted(glob.glob(os.path.join(orca, 'localization/i18n/*/OrcaSlicer_*.po')))
    if not catalogues:
        sys.exit(f'No catalogues under {orca}/localization/i18n')
    for catalogue in catalogues:
        language = os.path.basename(os.path.dirname(catalogue))
        with open(catalogue, encoding='utf-8') as f:
            changed += write(os.path.join(destination, 'i18n', f'{language}.po'), compact(f.read()), written)
    with open(os.path.join(orca, 'resources/data/hints.ini'), encoding='utf-8') as f:
        changed += write(os.path.join(destination, 'data/hints.ini'), f.read(), written)
    removed = 0
    stale = os.path.join(destination, 'web')
    if os.path.isdir(stale):
        for root, _, files in os.walk(stale):
            removed += len(files)
        shutil.rmtree(stale)
    directory = os.path.join(destination, 'i18n')
    for name in os.listdir(directory):
        path = os.path.join(directory, name)
        if path not in written:
            os.remove(path)
            removed += 1
    print(f'Orca texts: {len(catalogues)} catalogues and hints.ini; {changed} written, {removed} removed')


if __name__ == '__main__':
    main()

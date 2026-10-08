"""Turns OrcaSlicer's SVG icons into the design system's asset catalog.

    python3 -I scripts/generate-orca-icons.py [--check]

The icons of core/designsystem/orca-icons.txt (the Android version's
orcaIconNames) become image sets of core/designsystem/Resources/OrcaIcons.xcassets
under the namespace "orca" (Image("orca/<name>")), as the Android version's
convertOrcaIcons task makes vector drawables of them:

- the light variant is the icon with the colour replacements OrcaSlicer
  applies in light mode;
- the dark variant is the icon's own <name>_dark.svg where OrcaSlicer has one,
  as its toolbars load it in dark mode, otherwise the icon with the colour
  replacements OrcaSlicer applies in dark mode (BitmapCache::load_svg).

Xcode keeps the SVGs as vectors. core/designsystem/Sources/OrcaIconNames.swift
lists the names and gives each a case of OrcaIconName. The few PNG pictures
the app shows, the printer's placeholder and the plates' types, go into the
same namespace as they are, as cases of OrcaPictureName.

The pictures of OrcaSlicer's web pages that the Android version's feature
modules copy as drawables (CopyOrcaFiles in feature/home and feature/project)
go as they are into an asset catalog of each module's own, under their
drawables' names (Image("homepage_i4", bundle: .module)).

--check only compares the generated files with what is on disk.
"""

import json
import os
import re
import shutil
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMAGES = os.path.join(REPO, 'upstream/OrcaSlicer/resources/images')
LIST = os.path.join(REPO, 'core/designsystem/orca-icons.txt')
CATALOG = os.path.join(REPO, 'core/designsystem/Resources/OrcaIcons.xcassets')
NAMES = os.path.join(REPO, 'core/designsystem/Sources/OrcaIconNames.swift')

# BitmapCache::load_svg in OrcaSlicer's src/slic3r/GUI/BitmapCache.cpp, as the
# Android version's ConvertOrcaIcons applies it.
COMMON = {'"#0x00AE42"': '"#009688"'}
LIGHT = {**COMMON, '"#00FF00"': '"#52c7b8"', '#949494': '#7C8282'}
DARK = {
    **COMMON,
    '"#262E30"': '"#EFEFF0"',
    '"#323A3D"': '"#B3B3B5"',
    '"#808080"': '"#818183"',
    '"#CECECE"': '"#54545B"',
    '"#6B6B6B"': '"#818182"',
    '"#909090"': '"#FFFFFF"',
    '"#00FF00"': '"#FF0000"',
    '"#009688"': '"#00675b"',
    '"#F1F1F1"': '"#36363B"',
    '#DBDBDB': '#4A4A51',
    '#F0F0F1': '#333337',
    '#262E30': '#EFEFF0',
}


def recolour(text, replacements):
    for old, new in replacements.items():
        text = text.replace(old, new)
    return text


# The PNG pictures the Android version copies as drawables (CopyOrcaImages):
# Sidebar::update_printer_thumbnail()'s placeholder and the plate types'
# pictures (bed_type_thumbnails), drawn at their size as they are.
PICTURES = ['printer_placeholder', 'bed_cool', 'bed_engineering', 'bed_high_templ', 'bed_pei', 'bed_pei_cool',
            'bed_cool_supertack']

# The pictures of OrcaSlicer's web pages (resources/web) the Android version's
# feature modules copy as drawables named after them (CopyOrcaFiles in their
# build.gradle.kts): each module's catalog, the directory they come from, and
# the drawables' names with their files there.
FEATURE_PICTURES = [
    # :feature:home: the pictures of "New Project" and "Open Project", and of a recent file without its own.
    ('feature/home/Resources/HomeImages.xcassets', 'web/homepage/img',
     [('homepage_i4', 'i4.png'), ('homepage_i5', 'i5.png'), ('homepage_d', 'd.png')]),
    # :feature:project: "No model information", the icons of the accessories, and the licences' badges (ShowModelInfo()).
    ('feature/project/Resources/ProjectImages.xcassets', 'web/model/img',
     [('project_' + name.replace('-', '_'), name + '.png') for name in
      ['null', 'excel', 'pdf', 'default', 'cc-zero', 'by', 'by-sa', 'by-nd', 'by-nc', 'by-nc-sa', 'by-nc-nd']]),
]
RESOURCES = os.path.join(REPO, 'upstream/OrcaSlicer/resources')
CATALOGS = [CATALOG] + [os.path.join(REPO, catalog) for catalog, _, _ in FEATURE_PICTURES]


def outputs():
    names = [line.strip() for line in open(LIST, encoding='utf-8') if line.strip() and not line.startswith('#')]
    files = {
        os.path.join(CATALOG, 'Contents.json'): json.dumps({'info': {'author': 'xcode', 'version': 1}}, indent=2) + '\n',
        os.path.join(CATALOG, 'orca', 'Contents.json'): json.dumps(
            {'info': {'author': 'xcode', 'version': 1}, 'properties': {'provides-namespace': True}}, indent=2) + '\n',
    }
    for name in names:
        light = open(os.path.join(IMAGES, name + '.svg'), encoding='utf-8').read()
        own_dark = os.path.join(IMAGES, name + '_dark.svg')
        dark = open(own_dark, encoding='utf-8').read() if os.path.exists(own_dark) else recolour(light, DARK)
        imageset = os.path.join(CATALOG, 'orca', name + '.imageset')
        files[os.path.join(imageset, name + '.svg')] = recolour(light, LIGHT)
        files[os.path.join(imageset, name + '_dark.svg')] = dark
        files[os.path.join(imageset, 'Contents.json')] = json.dumps({
            'images': [
                {'filename': name + '.svg', 'idiom': 'universal'},
                {'appearances': [{'appearance': 'luminosity', 'value': 'dark'}],
                 'filename': name + '_dark.svg', 'idiom': 'universal'},
            ],
            'info': {'author': 'xcode', 'version': 1},
            'properties': {'preserves-vector-representation': True},
        }, indent=2) + '\n'
    for name in PICTURES:
        imageset = os.path.join(CATALOG, 'orca', name + '.imageset')
        with open(os.path.join(IMAGES, name + '.png'), 'rb') as f:
            files[os.path.join(imageset, name + '.png')] = f.read()
        files[os.path.join(imageset, 'Contents.json')] = json.dumps({
            'images': [{'filename': name + '.png', 'idiom': 'universal'}],
            'info': {'author': 'xcode', 'version': 1},
        }, indent=2) + '\n'
    for catalog, source, pictures in FEATURE_PICTURES:
        root = os.path.join(REPO, catalog)
        files[os.path.join(root, 'Contents.json')] = json.dumps({'info': {'author': 'xcode', 'version': 1}}, indent=2) + '\n'
        for name, file in pictures:
            imageset = os.path.join(root, name + '.imageset')
            with open(os.path.join(RESOURCES, source, file), 'rb') as f:
                files[os.path.join(imageset, name + '.png')] = f.read()
            files[os.path.join(imageset, 'Contents.json')] = json.dumps({
                'images': [{'filename': name + '.png', 'idiom': 'universal'}],
                'info': {'author': 'xcode', 'version': 1},
            }, indent=2) + '\n'
    swift = ['// Generated by scripts/generate-orca-icons.py from core/designsystem/orca-icons.txt. Do not edit.', '',
             'extension OrcaIcon {', '    /// Every OrcaSlicer icon of the asset catalog, by its name in OrcaSlicer.',
             '    public static let names: [String] = [']
    swift += [f'        "{name}",' for name in names]
    swift += ['    ]', '}', '',
              '/// An OrcaSlicer icon of the asset catalog, as the Android version\'s',
              '/// R.drawable.orca_<name>: `tab_3d_active` is `.tab3dActive`.',
              'public enum OrcaIconName: String, CaseIterable, Sendable {']
    identifiers = [identifier(name) for name in names]
    clashes = sorted({i for i in identifiers if identifiers.count(i) > 1})
    if clashes:
        sys.exit(f'Icons share a Swift name: {", ".join(clashes)}')
    swift += [f'    case {i} = "{name}"' for i, name in zip(identifiers, names)]
    swift += ['}', '',
              '/// A picture of OrcaSlicer the app shows at its size, as the Android version\'s',
              '/// drawable orca_<name>: `bed_pei` is `.bedPei`.',
              'public enum OrcaPictureName: String, CaseIterable, Sendable {']
    swift += [f'    case {identifier(name)} = "{name}"' for name in PICTURES]
    swift += ['}', '']
    files[NAMES] = '\n'.join(swift)
    return files


SWIFT_KEYWORDS = {'as', 'break', 'case', 'catch', 'class', 'continue', 'default', 'defer', 'do', 'else', 'enum',
                  'extension', 'fallthrough', 'false', 'for', 'func', 'guard', 'if', 'import', 'in', 'init', 'internal',
                  'is', 'let', 'nil', 'operator', 'private', 'protocol', 'public', 'repeat', 'return', 'self', 'static',
                  'struct', 'subscript', 'super', 'switch', 'throw', 'throws', 'true', 'try', 'var', 'where', 'while'}


def identifier(name):
    """The Swift case of an icon: its name in lowerCamel, `-` and `_` as word breaks."""
    words = [word for word in re.split(r'[-_]', name) if word]
    result = words[0].lower() + ''.join(word[0].upper() + word[1:] for word in words[1:])
    return f'`{result}`' if result in SWIFT_KEYWORDS else result


def main():
    check = '--check' in sys.argv[1:]
    files = outputs()
    on_disk = set()
    for catalog in CATALOGS:
        for root, _, names in os.walk(catalog):
            on_disk.update(os.path.join(root, name) for name in names)
    def current(path, content):
        if not os.path.exists(path):
            return False
        if isinstance(content, bytes):
            with open(path, 'rb') as f:
                return f.read() == content
        with open(path, encoding='utf-8') as f:
            return f.read() == content

    stale = sorted(path for path, content in files.items() if not current(path, content))
    extra = sorted(on_disk - files.keys())
    if check:
        if stale or extra:
            print(f'The icon catalogs are out of date: {len(stale)} files differ, {len(extra)} are not generated', file=sys.stderr)
            sys.exit(1)
        print(f'The icon catalogs are up to date: {sum(1 for p in files if p.endswith(".imageset/Contents.json"))} icons and pictures')
        return
    for catalog in CATALOGS:
        if os.path.isdir(catalog):
            shutil.rmtree(catalog)
    for path, content in files.items():
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if isinstance(content, bytes):
            with open(path, 'wb') as f:
                f.write(content)
        else:
            with open(path, 'w', encoding='utf-8') as f:
                f.write(content)
    print(f'Wrote {len(files)} files for {sum(1 for p in files if p.endswith(".imageset/Contents.json"))} icons and pictures')


if __name__ == '__main__':
    main()

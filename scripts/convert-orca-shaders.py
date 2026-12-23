"""Turns OrcaSlicer's GLSL 1.40 shaders into OpenGL ES 3.0 shaders for RenderScene.

    python3 -I scripts/convert-orca-shaders.py [--check]

The Android version's ConvertOrcaShaders task (render/scene/build.gradle.kts):
the two dialects differ only in the version line and in the default
precisions, which ES requires in fragment shaders, so the shaders stay
OrcaSlicer's own and follow upstream updates. The precisions are code, which
an #extension directive must precede: those a shader opens with stay right
after the version line. An extension ES lacks is enabled with a warning only,
and the shader's #ifdef takes the path without it. They are written into
render/scene/Resources/shaders, which RenderScene ships; --check only compares
them with what is on disk.
"""

import os
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(REPO, 'upstream/OrcaSlicer/resources/shaders/140')
TARGET = os.path.join(REPO, 'render/scene/Resources/shaders')

DESKTOP_VERSION = '#version 140'
ES_VERSION = '#version 300 es'
# ES samples with lowp by default in fragment shaders; the outline of gouraud reads depths.
ES_PRECISIONS = ['precision highp float;', 'precision highp int;', 'precision highp sampler2D;']

# Shaders the plate view and the G-code thumbnails use, named as in OrcaSlicer.
NAMES = [
    'flat', 'flat_clip', 'flat_texture', 'fxaa', 'gouraud', 'gouraud_light', 'hotbed', 'phong', 'printbed', 'printbed_shadow', 'ssao',
    'thumbnail', 'variable_layer_height', 'xray', 'texture_displacement_shaded', 'texture_displacement_uvcheck',
]


def outputs():
    files = {}
    for name in NAMES:
        for extension in ('vs', 'fs'):
            with open(os.path.join(SOURCE, f'{name}.{extension}'), encoding='utf-8', newline='') as f:
                source = f.read().replace('\r\n', '\n')
            if not source.startswith(DESKTOP_VERSION):
                sys.exit(f'{name}.{extension} does not start with {DESKTOP_VERSION}')
            lines = source[len(DESKTOP_VERSION):].split('\n')
            # The opening lines: blank ones, comments and preprocessor directives.
            opening = 0
            while opening < len(lines) and (not lines[opening].strip() or lines[opening].strip().startswith(('//', '#'))):
                opening += 1
            extensions = [line for line in lines[:opening] if line.strip().startswith('#extension')]
            body = [line for index, line in enumerate(lines) if index >= opening or line not in extensions]
            files[os.path.join(TARGET, f'{name}.{extension}')] = '\n'.join([ES_VERSION] + extensions + ES_PRECISIONS) + '\n'.join(body)
    return files


def main():
    check = '--check' in sys.argv[1:]
    files = outputs()
    on_disk = {os.path.join(TARGET, name) for name in os.listdir(TARGET)} if os.path.isdir(TARGET) else set()
    stale = sorted(path for path, text in files.items()
                   if not os.path.exists(path) or open(path, encoding='utf-8', newline='').read() != text)
    extra = sorted(on_disk - files.keys())
    if check:
        if stale or extra:
            print(f'The shaders are out of date: {len(stale)} files differ, {len(extra)} are not generated', file=sys.stderr)
            sys.exit(1)
        print(f'The shaders are up to date: {len(NAMES)} programs')
        return
    os.makedirs(TARGET, exist_ok=True)
    for path in extra:
        os.remove(path)
    for path in stale:
        with open(path, 'w', encoding='utf-8', newline='') as f:
            f.write(files[path])
    print(f'Wrote {len(stale)} of {len(files)} shaders, removed {len(extra)}')


if __name__ == '__main__':
    main()

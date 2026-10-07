"""Turns OrcaSlicer's GLSL 1.40 shaders into OpenGL ES 3.0 shaders for RenderScene.

    python3 -I scripts/convert-orca-shaders.py [--check]

The Android version's ConvertOrcaShaders task (render/scene/build.gradle.kts):
the two dialects differ only in the version line and in the default
precisions, which ES requires in fragment shaders, so the shaders stay
OrcaSlicer's own and follow upstream updates. They are written into
render/scene/Resources/shaders, which RenderScene ships; --check only compares
them with what is on disk.
"""

import os
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(REPO, 'upstream/OrcaSlicer/resources/shaders/140')
TARGET = os.path.join(REPO, 'render/scene/Resources/shaders')

DESKTOP_VERSION = '#version 140'
# ES samples with lowp by default in fragment shaders; the outline of gouraud reads depths.
ES_HEADER = '#version 300 es\nprecision highp float;\nprecision highp int;\nprecision highp sampler2D;'

# Shaders the plate view and the G-code thumbnails use, named as in OrcaSlicer.
NAMES = [
    'flat', 'flat_texture', 'fxaa', 'gouraud', 'gouraud_light', 'hotbed', 'phong', 'printbed', 'ssao', 'thumbnail',
    'variable_layer_height',
]


def outputs():
    files = {}
    for name in NAMES:
        for extension in ('vs', 'fs'):
            with open(os.path.join(SOURCE, f'{name}.{extension}'), encoding='utf-8', newline='') as f:
                source = f.read().replace('\r\n', '\n')
            if not source.startswith(DESKTOP_VERSION):
                sys.exit(f'{name}.{extension} does not start with {DESKTOP_VERSION}')
            files[os.path.join(TARGET, f'{name}.{extension}')] = ES_HEADER + source[len(DESKTOP_VERSION):]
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

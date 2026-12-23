"""Copies the OrcaSlicer resources the app ships into its bundle.

    python3 -I scripts/copy-orca-resources.py <upstream/OrcaSlicer/resources> <destination>

The same set the Android version packages (prepareOrcaAssets in its
slicing/native/build.gradle.kts): every vendor's profiles with the printer
covers, bed models and textures, the runtime tables, the templates, the handy
and calibration models, the pictures of Bambu Lab plates and the web pages the
Device tab shows. The destination is synchronised: files that changed are
copied, and files that left the set are removed, so an incremental build stays
quick and exact.
"""

import fnmatch
import os
import shutil
import sys

# (directory, whether its subdirectories count, file name patterns)
RULES = [
    ("info", True, ["*"]),
    ("flush", True, ["*"]),
    # DevPrinterConfigUtil's printer types, which ConfigManipulation asks.
    ("printers", False, ["*.json"]),
    ("profiles", True, ["*.json", "*.png", "*.stl", "*.svg"]),
    # The presets CreatePrinterPresetDialog makes a printer from with "Create from Template".
    ("profiles_template", True, ["*.json"]),
    # MenuFactory::append_submenu_add_handy_model()
    ("handy_models", False, ["*.drc", "*.3mf"]),
    # The models of the Calibration menu (Plater::calib_*), with the belt temperature
    # towers' provini of every range (belt_temp_tower_asset()).
    ("calib", True, ["*.drc", "*.3mf"]),
    ("calib/temperature_tower", False, ["belt_temp_tower_*.stl"]),
    # ColorDecomposeRecipe's standard_color_recipes.json: the recipes of Decompose Color
    # and the one-click auto-mix, and FilamentMixer's measured blends.
    ("filament_mixing", True, ["*"]),
    # TextureLibrary's shipped height maps (GLGizmoTextureDisplacement).
    ("textures/displacement", True, ["*.png"]),
    # The pictures PartPlate::render_logo() lays on a Bambu Lab plate.
    ("images", False, ["bbl_bed_*.svg", "orca_bed_pct_left.svg", "*_extruder_only_area*.svg", "bbl_cali_lines.svg"]),
    # The page the Device tab shows until the printer has a host, with what it
    # loads, and Elegoo's LAN page of a Centauri Carbon 2.
    ("web/orca", True, ["*"]),
    ("web/include", False, ["i18n.js", "jquery-3.6.0.min.js"]),
    ("web/homepage/js", False, ["json2.js", "globalapi.js", "home.js"]),
    ("web/elegoolink", True, ["*"]),
]

# What macOS and git leave in a directory.
IGNORED = {".DS_Store", ".gitignore", ".gitkeep", ".gitattributes"}


def shipped_files(resources):
    files = set()
    for directory, recursive, patterns in RULES:
        root = os.path.join(resources, directory)
        if not os.path.isdir(root):
            sys.exit(f"{root} is missing; review the resources the app ships")
        for current, subdirectories, names in os.walk(root):
            if not recursive:
                subdirectories.clear()
            for name in names:
                # Not every dot file: Dremel's processes are named ".20mm Standard @…", and
                # a vendor with a missing preset does not load at all.
                if name in IGNORED or not any(fnmatch.fnmatchcase(name, p) for p in patterns):
                    continue
                files.add(os.path.relpath(os.path.join(current, name), resources))
    return files


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    resources, destination = sys.argv[1:3]
    files = shipped_files(resources)

    copied = 0
    for relative in sorted(files):
        source = os.path.join(resources, relative)
        target = os.path.join(destination, relative)
        stat = os.stat(source)
        if os.path.exists(target):
            existing = os.stat(target)
            if existing.st_size == stat.st_size and int(existing.st_mtime) == int(stat.st_mtime):
                continue
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(source, target)
        copied += 1

    removed = 0
    for current, _, names in os.walk(destination, topdown=False):
        for name in names:
            path = os.path.join(current, name)
            if os.path.relpath(path, destination) not in files:
                os.remove(path)
                removed += 1
        if current != destination and not os.listdir(current):
            os.rmdir(current)

    print(f"Orca resources: {len(files)} files, {copied} copied, {removed} removed")


if __name__ == "__main__":
    main()

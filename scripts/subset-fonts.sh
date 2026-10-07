#!/bin/bash
# Builds the app's UI font from Inter, cut down to the Latin and Cyrillic
# characters the app needs, and writes it into the design system's resources:
# the Android version's scripts/subset-fonts.ps1, with the same archive, tool,
# and character set, so both versions ship the same files.
#
#   scripts/subset-fonts.sh [--check]
#
# OrcaSlicer draws its UI with HarmonyOS Sans SC, whose license forbids any
# modification, subsetting included, and is not a free software license. Inter
# is the closest free match: SIL Open Font License 1.1 without a Reserved Font
# Name, so a subset may be shipped under the same name. The release archive is
# pinned by hash; fontTools lives in a virtual environment under engine/build
# and needs Python 3.10 or later (PYTHON=... picks one). --check builds the
# fonts aside and only compares them with the shipped ones.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
output="$repo/core/designsystem/Resources/Fonts"
venv="$repo/engine/build/tools/fonttools"
fonttools_requirement='fonttools==4.65.0 --hash=sha256:3060b8c1fc2329fa20265b7c138614143ea7c1624e26c5c180c76aeb74deae6f'

inter_release='v4.1'
inter_url="https://github.com/rsms/inter/releases/download/$inter_release/Inter-4.1.zip"
inter_sha256='9883fdd4a49d4fb66bd8177ba6625ef9a64aa45899767dde3d36aa425756b11e'
# Read later for the font's license text, as the Android version's notices do.
inter_archive="$repo/engine/build/downloads/Inter/Inter-4.1.zip"

# Basic Latin, Latin-1, Latin Extended-A, Cyrillic, general punctuation, currency,
# letterlike symbols (№), arrows, and the math operators used in dimensions.
unicodes='U+0020-007E,U+00A0-00FF,U+0100-017F,U+0400-045F,U+0490-0491,U+2000-206F,U+20A0-20BF,U+2100-214F,U+2190-21FF,U+2212,U+2248,U+2260-2265'

check=0
[[ "${1:-}" == "--check" ]] && check=1

sha256_of() { shasum -a 256 "$1" | cut -d' ' -f1; }

if [[ ! -f "$inter_archive" || "$(sha256_of "$inter_archive")" != "$inter_sha256" ]]; then
    mkdir -p "$(dirname "$inter_archive")"
    curl --fail --location --silent --show-error --output "$inter_archive" "$inter_url"
    [[ "$(sha256_of "$inter_archive")" == "$inter_sha256" ]] || { echo "Inter $inter_release archive does not match the pinned SHA256" >&2; exit 1; }
fi

python="${PYTHON:-}"
if [[ -z "$python" ]]; then
    for candidate in python3.13 python3.12 python3.11 python3.10 python3; do
        if command -v "$candidate" >/dev/null && "$candidate" -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
            python="$(command -v "$candidate")"
            break
        fi
    done
fi
[[ -n "$python" ]] || { echo "fontTools needs Python 3.10 or later; set PYTHON" >&2; exit 1; }
if [[ ! -x "$venv/bin/python" ]] || ! "$venv/bin/python" -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
    rm -rf "$venv"
    "$python" -m venv "$venv"
fi
echo "$fonttools_requirement" > "$venv/requirements.txt"
"$venv/bin/python" -m pip install --quiet --disable-pip-version-check --require-hashes -r "$venv/requirements.txt"

staging="$repo/engine/build/tools/inter"
rm -rf "$staging"
mkdir -p "$staging/out"
unzip -q -o -j "$inter_archive" 'extras/ttf/Inter-Regular.ttf' 'extras/ttf/Inter-Bold.ttf' -d "$staging"

target_dir="$output"
(( check )) && target_dir="$staging/out"
mkdir -p "$target_dir"
for style in 'Inter-Regular.ttf:inter_regular.ttf' 'Inter-Bold.ttf:inter_bold.ttf'; do
    source="${style%%:*}"
    target="$target_dir/${style##*:}"
    "$venv/bin/python" -m fontTools.subset "$staging/$source" \
        "--unicodes=$unicodes" \
        '--layout-features=*' \
        --no-hinting \
        --desubroutinize \
        "--output-file=$target"
    printf '%-24s %8d bytes\n' "${style##*:}" "$(stat -f %z "$target")"
done

if (( check )); then
    for name in inter_regular.ttf inter_bold.ttf; do
        cmp -s "$staging/out/$name" "$output/$name" || { echo "$name differs from the font scripts/subset-fonts.sh builds" >&2; exit 1; }
    done
    echo "The fonts are up to date"
fi

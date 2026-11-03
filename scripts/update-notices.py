"""Writes the third-party notices of the iOS app: the definitions its About page reads.

    /usr/bin/python3 -I scripts/update-notices.py [--check]

The Android version's scripts/notices/update_notices.py describes the native
engine libraries and the font in AboutLibraries' manual configuration format
(app/notices), and the AboutLibraries Gradle plugin merges them with the app's
Maven dependencies, read from their POM files, into the aboutlibraries.json
that AboutLibrariesNoticeCatalog parses. The iOS version has no Gradle and no
Maven dependencies. Its components are the same engine and dependencies,
built from the same recipes, with OpenSSL from Orca's own recipe where the
Android version builds LibreSSL; the Swift packages its packages resolve; and
the font. OrcaSlicer's icons come with OrcaSlicer. This script describes them
as the Android script does and writes them straight into the file the plugin
would generate, data/notices/Resources/aboutlibraries.json, in its format, so
the catalog parses it as on Android.

License texts are read from the sources that are actually built:

* upstream/OrcaSlicer (the pinned submodule): its deps_src libraries,
  deps/EXPAT/expat, the Expat its recipe builds, libvgcode's glad loader
  (src/libvgcode/glad), and the jQuery of the web pages the Device tab shows;
* engine/build/deps-ios-<platform>/dep_<Name>-prefix/src/dep_<Name>, unpacked
  by scripts/engine.sh --stage deps from the archives pinned by Orca's recipes;
* engine/build/downloads/Inter/Inter-4.1.zip, downloaded by scripts/subset-fonts.sh;
* the checkout of each Swift package at the revision Package.resolved pins,
  which a build leaves: .build/checkouts of a package, or
  SourcePackages/checkouts of a derived data directory under build/.

Run it after updating the OrcaSlicer submodule, rebuilding the dependencies,
or changing the packages' dependencies. --check only compares the file with
what is on disk.
"""

from __future__ import annotations

import json
import re
import sys
import zipfile
from dataclasses import dataclass, field
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
ORCA = REPO / "upstream" / "OrcaSlicer"
DEPS_SRC = ORCA / "deps_src"
ENGINE_BUILD = REPO / "engine" / "build"
# Both platforms unpack the same archives; either serves.
DEPS_BUILDS = [ENGINE_BUILD / "deps-ios-device", ENGINE_BUILD / "deps-ios-simulator"]
INTER_ARCHIVE = ENGINE_BUILD / "downloads" / "Inter" / "Inter-4.1.zip"
OUTPUT = REPO / "data" / "notices" / "Resources" / "aboutlibraries.json"

MIT_BODY = """Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE."""

# The Swift packages the app's packages may resolve: (name, license name, license file, description).
# A package Package.resolved pins that is missing here stops the script, so none ships undescribed.
SWIFT_PACKAGES = {
    "swift-collections": (
        "Swift Collections",
        "Apache License 2.0 with Runtime Library Exception",
        "LICENSE.txt",
        "",
    ),
    # Firebase Analytics and Crashlytics of the published builds (app/Sources/Telemetry.swift),
    # and what they link.
    "firebase-ios-sdk": (
        "Firebase Apple SDK",
        "Apache License 2.0",
        "LICENSE",
        "Firebase Core, Installations, Sessions, Analytics and Crashlytics.",
    ),
    "googleappmeasurement": (
        "Google Analytics for Firebase (GoogleAppMeasurement)",
        "Apache License 2.0",
        "LICENSE",
        "",
    ),
    "googledatatransport": ("GoogleDataTransport", "Apache License 2.0", "LICENSE", ""),
    "googleutilities": ("GoogleUtilities", "Apache License 2.0", "LICENSE", ""),
    "promises": ("Google Promises", "Apache License 2.0", "LICENSE", ""),
    "nanopb": ("Nanopb", "zlib License", "LICENSE.txt", ""),
}

# Packages the Firebase SDK's manifest names for its other products (Firestore,
# App Check, Auth, the advertising conversions of the full Analytics), which
# Package.resolved pins and the app does not link.
UNLINKED_SWIFT_PACKAGES = {
    "abseil-cpp-binary",
    "app-check",
    "google-ads-on-device-conversion-ios-sdk",
    "grpc-binary",
    "gtm-session-fetcher",
    "interop-ios-for-google-sdks",
    "leveldb",
}


def deps_build() -> Path:
    for path in DEPS_BUILDS:
        if path.is_dir():
            return path
    sys.exit(f"missing {DEPS_BUILDS[0].relative_to(REPO)}: build the engine dependencies first (scripts/engine.sh --stage deps)")


def dep(name: str, *path: str) -> Path:
    """A file of a dependency unpacked by engine/deps."""
    return deps_build() / f"dep_{name}-prefix" / "src" / f"dep_{name}" / Path(*path)


def read(path: Path) -> str:
    if not path.is_file():
        sys.exit(f"missing {path.relative_to(REPO)}: build the engine dependencies, the fonts and a Swift package first")
    data = path.read_bytes()
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        # A few headers, such as fast_float's, are Latin-1.
        text = data.decode("latin-1")
    return text.replace("\r\n", "\n").replace("\r", "\n").strip("\n")


def read_zip(archive: Path, name: str) -> str:
    if not archive.is_file():
        read(archive)
    with zipfile.ZipFile(archive) as zip_file:
        return zip_file.read(name).decode("utf-8").replace("\r\n", "\n").strip("\n")


_COMMENT_PREFIX = re.compile(r"^\s*(?:/\*+|\*+(?!/)|//+)\s?")
_COMMENT_SUFFIX = re.compile(r"\s*\*+/?\s*$")


def comment(path: Path, first: str, last: str) -> str:
    """Lines from the one matching `first` to the next one matching `last`, without comment markup."""
    lines = read(path).split("\n")
    start = next((i for i, line in enumerate(lines) if re.search(first, line)), None)
    if start is None:
        sys.exit(f"{path.relative_to(REPO)}: no line matches {first!r}")
    end = next((i for i in range(start + 1, len(lines)) if re.search(last, lines[i])), None)
    if end is None:
        sys.exit(f"{path.relative_to(REPO)}: no line after {first!r} matches {last!r}")
    cleaned = [_COMMENT_SUFFIX.sub("", _COMMENT_PREFIX.sub("", line)).rstrip() for line in lines[start:end + 1]]
    return "\n".join(cleaned).strip("\n")


def recipe_version(recipe: str, pattern: str) -> str:
    """The version in an upstream recipe, e.g. deps/Boost/Boost.cmake."""
    text = read(ORCA / "deps" / recipe)
    match = re.search(pattern, text)
    if not match:
        sys.exit(f"deps/{recipe}: version pattern {pattern!r} not found")
    return match.group(1)


@dataclass
class License:
    id: str
    name: str
    content: str
    url: str | None = None


@dataclass
class Library:
    id: str
    name: str
    website: str
    licenses: list[str]
    description: str = ""
    version: str | None = None
    developers: list[str] = field(default_factory=list)


@dataclass
class SwiftPackage:
    identity: str
    location: str
    version: str
    checkout: Path


def swift_packages() -> list[SwiftPackage]:
    """The remote packages every Package.resolved pins, each at one version, with its checkout."""
    pins: dict[str, dict] = {}
    # The packages' own, and app/Package.resolved, the app's with Firebase.
    for resolved in sorted(REPO.glob("*/Package.resolved")):
        for pin in json.loads(read(resolved)).get("pins", []):
            if pin["identity"] in UNLINKED_SWIFT_PACKAGES:
                continue
            seen = pins.setdefault(pin["identity"], pin)
            if seen["state"] != pin["state"]:
                sys.exit(f"{resolved.relative_to(REPO)} pins {pin['identity']} at {pin['state']}, another package at {seen['state']}")
    packages = []
    for identity, pin in sorted(pins.items()):
        if identity not in SWIFT_PACKAGES:
            sys.exit(f"Package.resolved pins {identity}, which SWIFT_PACKAGES does not describe")
        revision = pin["state"]["revision"]
        packages.append(SwiftPackage(identity, pin["location"], pin["state"].get("version") or revision, checkout(identity, revision)))
    return packages


def checkout(identity: str, revision: str) -> Path:
    """A checkout of the package at the revision, from the state of the build that made it."""
    states = list(REPO.glob("*/.build/workspace-state.json")) + list(REPO.glob("build/*/SourcePackages/workspace-state.json"))
    for state in sorted(states):
        try:
            dependencies = json.loads(state.read_text(encoding="utf-8"))["object"]["dependencies"]
        except (OSError, ValueError, KeyError):
            continue
        for dependency in dependencies:
            checked_out = dependency.get("state", {}).get("checkoutState", {})
            if dependency.get("packageRef", {}).get("identity") == identity and checked_out.get("revision") == revision:
                path = state.parent / "checkouts" / dependency.get("subpath", identity)
                if path.is_dir():
                    return path
    sys.exit(f"no checkout of {identity} at {revision}: build a Swift package first (swift build in core/)")


def licenses(packages: list[SwiftPackage]) -> list[License]:
    return [
        # Texts shared by several components, under their SPDX ids, as the
        # Android version's plugin attaches them to its Maven artifacts.
        License("AGPL-3.0-only", "GNU Affero General Public License v3.0", read(ORCA / "LICENSE.txt"), "https://www.gnu.org/licenses/agpl-3.0.html"),
        License("Apache-2.0", "Apache License 2.0", read(dep("TBB", "LICENSE.txt")), "https://www.apache.org/licenses/LICENSE-2.0"),
        License("BSL-1.0", "Boost Software License 1.0", read(dep("Boost", "LICENSE_1_0.txt")), "https://www.boost.org/LICENSE_1_0.txt"),
        License("GPL-2.0", "GNU General Public License v2.0", read(dep("GMP", "COPYINGv2")), "https://www.gnu.org/licenses/old-licenses/gpl-2.0.html"),
        License("GPL-3.0", "GNU General Public License v3.0", read(dep("GMP", "COPYINGv3")), "https://www.gnu.org/licenses/gpl-3.0.html"),
        License("LGPL-2.1", "GNU Lesser General Public License v2.1", read(dep("OCCT", "LICENSE_LGPL_21.txt")), "https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html"),
        License("LGPL-3.0", "GNU Lesser General Public License v3.0", read(dep("GMP", "COPYING.LESSERv3")), "https://www.gnu.org/licenses/lgpl-3.0.html"),
        License("MPL-2.0", "Mozilla Public License 2.0", read(dep("Eigen", "COPYING.MPL2")), "https://www.mozilla.org/MPL/2.0/"),
        # Texts that carry a component's own copyright notice.
        License("agg", "Anti-Grain Geometry License", read(DEPS_SRC / "agg" / "copying")),
        License("cereal", "BSD 3-Clause License", read(dep("Cereal", "LICENSE"))),
        License("cgal", "CGAL License", read(dep("CGAL", "LICENSE"))),
        License("eigen", "Eigen third-party code licenses", "\n\n".join(
            read(dep("Eigen", name)) for name in ("COPYING.README", "COPYING.BSD", "COPYING.MINPACK")
        )),
        # The Expat the engine links is the one Orca's recipe builds (deps/EXPAT/expat), not deps_src's copy.
        License("expat", "MIT License", read(ORCA / "deps" / "EXPAT" / "expat" / "COPYING")),
        License("fast-float", "MIT License", comment(DEPS_SRC / "fast_float" / "fast_float.h", r"fast_float by Daniel Lemire", r"DEALINGS IN THE SOFTWARE")),
        License("freetype", "FreeType License", read(dep("FREETYPE", "docs", "FTL.TXT")), "https://freetype.org/license.html"),
        # The OpenGL ES loader libvgcode draws the toolpaths with, generated by glad from the
        # Khronos registry, with the Khronos platform header it includes.
        License("glad", "glad generated code: (WTFPL or CC0 1.0) and Apache License 2.0", "\n\n".join([
            comment(ORCA / "src" / "libvgcode" / "glad" / "src" / "gles2.c", r"SPDX-License-Identifier", r"\*/"),
            "The loader is generated by glad (https://github.com/Dav1dde/glad) from the OpenGL ES specification "
            "of the Khronos Group's registry, which is licensed under the Apache License 2.0.",
            comment(ORCA / "src" / "libvgcode" / "glad" / "include" / "KHR" / "khrplatform.h", r"Copyright \(c\) 2008-2018 The Khronos Group Inc\.", r"MATERIALS OR THE USE OR OTHER DEALINGS IN THE MATERIALS\."),
        ])),
        License("glu-libtess", "SGI Free Software License B 2.0", comment(DEPS_SRC / "glu-libtess" / "include" / "glu-libtess.h", r"SGI FREE SOFTWARE LICENSE B", r"^\s*\*\s*Silicon Graphics, Inc\.\s*$")),
        # jquery.org/license, which the minified file's header points to.
        License("jquery", "MIT License", "Copyright OpenJS Foundation and other contributors, https://openjsf.org/\n\n" + MIT_BODY, "https://jquery.org/license/"),
        License("inter", "SIL Open Font License 1.1", read_zip(INTER_ARCHIVE, "LICENSE.txt"), "https://openfontlicense.org"),
        License("libjpeg-turbo", "libjpeg-turbo Licenses", read(dep("JPEG", "LICENSE.md")) + "\n\n" + read(dep("JPEG", "README.ijg"))),
        License("libpng", "PNG Reference Library License", read(dep("PNG", "LICENSE"))),
        License("mcut", "MCUT License", read(DEPS_SRC / "mcut" / "LICENSE.txt")),
        License("miniz", "MIT License", read(DEPS_SRC / "miniz" / "LICENSE")),
        License("nanosvg", "zlib License", comment(DEPS_SRC / "nanosvg" / "nanosvg.h", r"Copyright \(c\) 2013-14 Mikko Mononen", r"This notice may not be removed")),
        License("nlohmann-json", "MIT License", comment(DEPS_SRC / "nlohmann" / "json.hpp", r"Licensed under the MIT License", r"SOFTWARE\.")),
        License("nlopt", "NLopt License", read(dep("NLopt", "COPYING"))),
        License("occt-exception", "Open CASCADE Exception 1.0 to LGPL 2.1", read(dep("OCCT", "OCCT_LGPL_EXCEPTION.txt"))),
        # iOS: OpenSSL 1.1.1, which Orca's recipe builds, in place of the Android version's LibreSSL.
        License("openssl", "OpenSSL and SSLeay Licenses", read(dep("OpenSSL", "LICENSE")), "https://www.openssl.org/source/license-openssl-ssleay.txt"),
        License("qhull", "Qhull License", read(dep("Qhull", "COPYING.txt"))),
        License("qoi", "MIT License", comment(DEPS_SRC / "qoi" / "qoi.h", r"Copyright\(c\) 2021 Dominic Szablewski", r"^SOFTWARE\.")),
        License("semver", "MIT License", "Copyright (c) 2015-2017 Tomas Aparicio\n\n" + MIT_BODY),
        License("shiny", "MIT License", comment(DEPS_SRC / "Shiny" / "Shiny.h", r"The MIT License", r"THE SOFTWARE\.")),
        License("stb-truetype", "MIT License", comment(DEPS_SRC / "imgui" / "imstb_truetype.h", r"^Copyright \(c\) 2017 Sean Barrett", r"^SOFTWARE\.")),
        License("unordered-dense", "MIT License", comment(DEPS_SRC / "ankerl" / "unordered_dense.h", r"Copyright \(c\) 2022-2024 Martin Leitner-Ankerl", r"^// SOFTWARE\.")),
    ] + [
        # iOS: the Swift packages, each under the license file of its checkout.
        License(package.identity, SWIFT_PACKAGES[package.identity][1], read(package.checkout / SWIFT_PACKAGES[package.identity][2]),
                f"{package.location.removesuffix('.git')}/blob/{package.version}/{SWIFT_PACKAGES[package.identity][2]}")
        for package in packages
    ]


def libraries(packages: list[SwiftPackage]) -> list[Library]:
    orca_lock = json.loads(read(REPO / "upstream" / "orca.lock.json"))
    return [
        Library(
            "native:orcaslicer", "OrcaSlicer", "https://github.com/OrcaSlicer/OrcaSlicer", ["AGPL-3.0-only"],
            "The slicing engine (libslic3r), printer and material profiles, and icons. OrcaSlicer is based on "
            "Bambu Studio by Bambu Lab, which is based on PrusaSlicer by Prusa Research, which is based on "
            "Slic3r by Alessandro Ranellucci and the RepRap community.",
            orca_lock["release"].removeprefix("v"), ["SoftFever", "OrcaSlicer contributors"],
        ),
        Library("native:admesh", "ADMesh", "https://github.com/admesh/admesh", ["GPL-2.0"],
                "Copyright (C) 1995, 1996 Anthony D. Martin; Copyright (C) 2013, 2014 ADMesh contributors. "
                "Licensed under the GNU GPL version 2 or (at your option) any later version."),
        Library("native:agg", "Anti-Grain Geometry", "https://agg.sourceforge.net/antigrain.com/", ["agg"]),
        Library("native:boost", "Boost", "https://www.boost.org", ["BSL-1.0"],
                version=recipe_version("Boost/Boost.cmake", r"boost-(\d+\.\d+\.\d+)")),
        Library("native:cereal", "cereal", "https://uscilab.github.io/cereal/", ["cereal"],
                version=recipe_version("Cereal/Cereal.cmake", r"tags/v([\d.]+)\.zip")),
        Library("native:cgal", "CGAL", "https://www.cgal.org", ["cgal", "GPL-3.0", "LGPL-3.0", "BSL-1.0"],
                version=recipe_version("CGAL/CGAL.cmake", r"CGAL-([\d.]+)\.zip")),
        Library("native:clipper", "Clipper", "https://www.angusj.com/clipper2/Docs/Overview.htm", ["BSL-1.0"],
                "Copyright (c) 2010-2017 Angus Johnson."),
        Library("native:clipper2", "Clipper2", "https://github.com/AngusJohnson/Clipper2", ["BSL-1.0"],
                "Copyright (c) 2010-2024 Angus Johnson."),
        Library("native:draco", "Draco", "https://google.github.io/draco/", ["Apache-2.0"],
                version=recipe_version("Draco/Draco.cmake", r"tags/([\d.]+)\.zip")),
        Library("native:eigen", "Eigen", "https://eigen.tuxfamily.org", ["MPL-2.0", "eigen", "Apache-2.0"],
                version=recipe_version("Eigen/Eigen.cmake", r"eigen-([\d.]+)\.zip")),
        Library("native:expat", "Expat", "https://libexpat.github.io", ["expat"]),
        Library("native:fast-float", "fast_float", "https://github.com/fastfloat/fast_float", ["fast-float"]),
        Library("native:freetype", "FreeType", "https://freetype.org", ["freetype"],
                "Portions of this software are copyright © 2022 The FreeType Project (https://freetype.org). "
                "All rights reserved.",
                recipe_version("FREETYPE/FREETYPE.cmake", r"freetype-([\d.]+)\.tar\.gz")),
        # iOS and Android: libvgcode's OpenGL ES loader, which the Android notices lack.
        Library("native:glad", "glad (OpenGL ES loader)", "https://github.com/Dav1dde/glad", ["glad", "Apache-2.0"],
                "The OpenGL ES loader of the G-code preview (libvgcode)."),
        Library("native:glu-libtess", "GLU tesselator", "https://gitlab.freedesktop.org/mesa/glu", ["glu-libtess"]),
        Library("native:gmp", "GNU Multiple Precision Arithmetic Library", "https://gmplib.org", ["LGPL-3.0", "GPL-3.0"],
                version=recipe_version("GMP/GMP.cmake", r"gmp-([\d.]+)\.tar")),
        Library("native:libigl", "libigl", "https://libigl.github.io", ["MPL-2.0"]),
        Library("native:libjpeg-turbo", "libjpeg-turbo", "https://libjpeg-turbo.org", ["libjpeg-turbo"],
                "This software is based in part on the work of the Independent JPEG Group.",
                recipe_version("JPEG/JPEG.cmake", r"tags/([\d.]+)\.zip")),
        Library("native:libnest2d", "libnest2d", "https://github.com/tamasmeszaros/libnest2d", ["LGPL-3.0", "GPL-3.0"]),
        Library("native:libnoise", "libnoise", "https://libnoise.sourceforge.net", ["LGPL-2.1"],
                "Copyright (C) 2003, 2004 Jason Bevins. Licensed under the GNU LGPL version 2.1 or (at your option) "
                "any later version."),
        Library("native:libpng", "libpng", "http://www.libpng.org/pub/png/libpng.html", ["libpng"],
                version=recipe_version("PNG/PNG.cmake", r"GIT_TAG\s+v([\d.]+)")),
        Library("native:mcut", "MCUT", "https://github.com/cutdigital/mcut", ["mcut", "GPL-3.0"],
                "Used under the GNU General Public License option."),
        Library("native:miniz", "miniz", "https://github.com/richgel999/miniz", ["miniz"]),
        Library("native:mpfr", "GNU MPFR", "https://www.mpfr.org", ["LGPL-3.0", "GPL-3.0"],
                version=recipe_version("MPFR/MPFR.cmake", r"mpfr-([\d.]+)\.tar")),
        Library("native:nanosvg", "NanoSVG", "https://github.com/memononen/nanosvg", ["nanosvg"]),
        Library("native:nlohmann-json", "JSON for Modern C++", "https://github.com/nlohmann/json", ["nlohmann-json"]),
        Library("native:nlopt", "NLopt", "https://nlopt.readthedocs.io", ["nlopt", "LGPL-2.1"],
                version=recipe_version("NLopt/NLopt.cmake", r"archive/v([\d.]+)\.tar")),
        Library("native:occt", "Open CASCADE Technology", "https://dev.opencascade.org", ["LGPL-2.1", "occt-exception"],
                "Orcinus makes use of facilities provided by the Open CASCADE Technology software.",
                recipe_version("OCCT/OCCT.cmake", r"tags/V(\d+_\d+_\d+)\.zip").replace("_", ".")),
        Library("native:onetbb", "oneTBB", "https://github.com/uxlfoundation/oneTBB", ["Apache-2.0"],
                version=recipe_version("TBB/TBB.cmake", r"tags/v([\d.]+)\.zip")),
        # iOS: the OBJ colour dialog's OpenCV (ObjColorUtils), which both versions build and link.
        Library("native:opencv", "OpenCV", "https://opencv.org", ["Apache-2.0"],
                version=recipe_version("OpenCV/OpenCV.cmake", r"tags/([\d.]+)\.tar\.gz")),
        # iOS: OpenSSL in place of LibreSSL; its license asks for this acknowledgment.
        Library("native:openssl", "OpenSSL (libcrypto)", "https://www.openssl.org", ["openssl"],
                "This product includes software developed by the OpenSSL Project for use in the OpenSSL Toolkit "
                "(http://www.openssl.org/). This product includes cryptographic software written by Eric Young "
                "(eay@cryptsoft.com).",
                recipe_version("OpenSSL/OpenSSL.cmake", r"archive/OpenSSL_(\d+_\d+_\d+\w*)\.tar\.gz").replace("_", ".")),
        Library("native:qhull", "Qhull", "http://www.qhull.org", ["qhull"],
                version=recipe_version("Qhull/Qhull.cmake", r"archive/v([\d.]+)\.zip")),
        Library("native:qoi", "QOI", "https://qoiformat.org", ["qoi"]),
        Library("native:semver", "semver.c", "https://github.com/h2non/semver.c", ["semver"]),
        Library("native:shiny", "Shiny Profiler", "https://code.google.com/archive/p/shinyprofiler/", ["shiny"]),
        Library("native:stb-truetype", "stb_truetype", "https://github.com/nothings/stb", ["stb-truetype"]),
        Library("native:unordered-dense", "unordered_dense", "https://github.com/martinus/unordered_dense", ["unordered-dense"]),
        # iOS and Android: the script of OrcaSlicer's page the Device tab shows (web/homepage/js,
        # scripts/copy-orca-resources.py), which the Android notices lack.
        Library("web:jquery", "jQuery", "https://jquery.com", ["jquery"],
                "The script library of OrcaSlicer's web pages the Device tab shows.",
                re.search(r"jQuery v([\d.]+)", read(ORCA / "resources" / "web" / "homepage" / "js" / "jquery-3.6.0.min.js")[:200]).group(1),
                ["OpenJS Foundation and other contributors"]),
        Library("font:inter", "Inter", "https://rsms.me/inter/", ["inter"],
                "The user interface font, cut down to Latin and Cyrillic.", "4.1", ["The Inter Project Authors"]),
    ] + [
        Library(f"swiftpm:{package.identity}", SWIFT_PACKAGES[package.identity][0], package.location.removesuffix(".git"),
                [package.identity], SWIFT_PACKAGES[package.identity][3], package.version)
        for package in packages
    ]


def definitions() -> str:
    """aboutlibraries.json as the AboutLibraries plugin writes it: the libraries, and the licenses by id."""
    packages = swift_packages()
    license_list = licenses(packages)
    library_list = libraries(packages)
    known = {license.id for license in license_list}
    for library in library_list:
        unknown = set(library.licenses) - known
        if unknown:
            sys.exit(f"{library.id} refers to undefined licenses {sorted(unknown)}")
    value = {
        "libraries": [
            {
                "uniqueId": library.id,
                **({"artifactVersion": library.version} if library.version else {}),
                "name": library.name,
                "description": library.description,
                "website": library.website,
                "developers": [{"name": name} for name in library.developers],
                "licenses": library.licenses,
            }
            for library in library_list
        ],
        "licenses": {
            license.id: {
                "hash": license.id,
                "name": license.name,
                **({"url": license.url} if license.url else {}),
                "content": license.content,
            }
            for license in license_list
        },
    }
    print(f"{len(library_list)} components, {len(license_list)} license texts")
    return json.dumps(value, ensure_ascii=False, indent=2) + "\n"


def main() -> None:
    text = definitions()
    on_disk = OUTPUT.read_text(encoding="utf-8") if OUTPUT.is_file() else None
    if "--check" in sys.argv[1:]:
        if text != on_disk:
            sys.exit(f"{OUTPUT.relative_to(REPO)} is out of date: run scripts/update-notices.py")
        print(f"{OUTPUT.relative_to(REPO)} is up to date")
        return
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with open(OUTPUT, "w", encoding="utf-8", newline="\n") as output:
        output.write(text)
    print(f"-> {OUTPUT.relative_to(REPO)}")


if __name__ == "__main__":
    main()

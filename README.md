<div align="center">

<img src="store/graphics/banner.png" alt="Orcinus — 3D printing slicer for iPhone and iPad" width="100%">

### The complete OrcaSlicer engine, running natively on iPhone and iPad.

Prepare, slice, and send 3D prints from your phone or tablet.<br>
No computer, no cloud, and the same G-code as desktop OrcaSlicer.

[![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-blue)](LICENSE)
[![OrcaSlicer 2.5.3](https://img.shields.io/badge/OrcaSlicer-2.5.3-009688)](https://github.com/OrcaSlicer/OrcaSlicer/releases/tag/v2.5.3)
![Version 0.1.5](https://img.shields.io/badge/version-0.1.5-informational)
![iOS and iPadOS 18+](https://img.shields.io/badge/iOS_%7C_iPadOS-18%2B-000000?logo=apple&logoColor=white)
![arm64](https://img.shields.io/badge/arch-arm64-555)
![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?logo=swift&logoColor=white)

**English** · [Русский](README.ru.md)

[Screenshots](#screenshots) · [Features](#features) · [How it works](#how-it-works) · [Verification](#verified-against-desktop-orcaslicer) · [Building](#building-from-source) · [Contributing](#contributing)

**Looking for Android?** [Orcinus for Android](https://github.com/ArtLoz/-Orcinus)

</div>

---

## Overview

Orcinus is a full 3D-printing slicer for iPhone and iPad. Instead of
reimplementing a slicer or sending your models to a server, it compiles
**OrcaSlicer's own C++ engine** (`libslic3r`, its 18 dependencies, and the
system profiles of all 71 printer vendors) for iOS, and drives it from a
touch-first interface.

Every slicing decision comes from the OrcaSlicer code. A model sliced by
Orcinus produces the G-code that desktop OrcaSlicer 2.5.3 produces with the
same profiles, and an [automated comparison](#verified-against-desktop-orcaslicer)
checks this.

> [!NOTE]
> **Status: pre-release (0.1.5).** OrcaSlicer 2.5.3's FFF workflow is ported
> and checked in the iPhone and iPad simulators and on a real iPad. A real
> iPhone and a print sent from the app have not been checked yet. The app is
> not in the App Store yet; to build it yourself, see
> [below](#building-from-source).

## Screenshots

<p align="center">
  <img src="store/screenshots/en-US/ipad-1-prepare.png" alt="Prepare on an iPad: the sidebar with the printer, filament, and process beside the 3D view" width="49%">
  <img src="store/screenshots/en-US/ipad-3-layers.png" alt="Preview on an iPad: the sliced layers with the line type legend" width="49%">
</p>
<p align="center">
  <img src="store/screenshots/en-US/iphone-1-prepare.png" alt="Prepare on an iPhone" width="24%">
  <img src="store/screenshots/en-US/iphone-3-layers.png" alt="The sliced layers and the G-code window on an iPhone" width="24%">
  <img src="store/screenshots/en-US/iphone-4-legend.png" alt="The legend with the time and filament of each line type" width="24%">
  <img src="store/screenshots/en-US/iphone-5-sidebar.png" alt="The sidebar with the printer, filament, and process" width="24%">
</p>

## Features

### Prepare
- **Multi-plate workspace** with OrcaSlicer's 3D view: realistic shading with
  shadows and ambient occlusion, a view cube, object labels, overhang
  highlighting, and sequential-print clearances.
- **Open almost anything:** STL, OBJ, 3MF projects, STEP, AMF, glTF and GLB,
  FBX, DRC, SVG, and ZIP archives, from Files, from other apps, or by drag and
  drop. OrcaSlicer's handy models and test models are built in.
- **Colour from textures:** the texture of an OBJ (with its MTL file and
  images, or in a ZIP), glTF, GLB, or FBX model becomes painted filaments,
  with a preview of the original and of the result.
- **Mixed filaments:** new colours and gradients printed from the filaments
  you have, with a gradient curve editor, colour decomposition, and automatic
  CMYW and RYBW mixing.
- **Object tools:** move, rotate, scale, lay on face, auto-orient, arrange and
  fill the bed, cut with connectors, mesh booleans, text and SVG embossing,
  measure, brim ears, assembly view, simplify, repair, precise seam modifiers,
  the centre of mass, and the X-ray and section views.
- **Painting:** supports, seams, fuzzy skin, and multi-material colours.
- **Texture displacement:** relief textures painted onto the surface in
  layers, each with its own mapping, from planar to an unwrap you edit island
  by island in the UV editor; fast, checker, and distortion previews; and
  baking into the mesh.
- **Per-object control:** an object list with parts, modifiers, height ranges,
  and copies; per-object and per-plate settings; variable layer height; and
  OrcaSlicer's Parameter Table for every object's key settings at once.

### Slice and preview
- **Slicing in the background:** on iOS and iPadOS 26 and later a slice goes on
  after you leave the app, with its progress and Cancel shown by the system.
  Earlier versions give it about 30 seconds.
- **G-code preview** on OrcaSlicer's own `libvgcode`: layer and move sliders,
  16 legend views (line type, speed, flow, layer time, temperature, pressure
  advance, and more), the G-code window, and the tool position.
- **Warnings that help:** OrcaSlicer's slicing warnings and errors, each with
  *Jump to* the object or setting at fault.
- **Output:** save G-code or a sliced `.gcode.3mf`, export toolpaths as OBJ,
  share it from the share sheet, or open any existing `.gcode` and
  `.gcode.3mf`.

### Printers, filaments, and settings
- **OrcaSlicer's setup wizard** with the profiles of all 71 vendors, plus
  online profile updates (can be turned off).
- **More kinds of printers:** IDEX and IQEX printers with their copy and
  mirror modes, belt printers with their tilted view and infinite length,
  toolchangers with collision volumes, and dual-nozzle printers such as the
  Bambu Lab H2D, with a card for each nozzle.
- **The complete settings tabs** for printer, filament, and process: every
  page and option, with OrcaSlicer's validation, search, preset comparison,
  and the questions it asks before discarding or transferring changes.
- **Multi-material:** filament slots, flushing volumes, wipe tower, and
  ramming; OrcaSlicer's colour picker with gradients, palettes, Bambu Lab's
  official colours, and an eyedropper.
- **Calibration:** temperature, flow ratio, pressure advance, retraction,
  max flow rate, VFA, input shaping, and cornering, also on belt printers.

### Print
- **Send to 16 kinds of printer hosts:** OctoPrint/Klipper, Moonraker,
  PrusaLink, PrusaConnect, Duet, FlashAir, AstroBox, Repetier, MKS, ESP3D,
  CrealityPrint (with CFS material mapping), Flashforge, Elegoo Link, Obico,
  SimplyPrint, and 3DPrinterOS.
- **Printer discovery** on the local network, and an upload queue that keeps
  running after you leave the screen.

### Everywhere
- **Fully translated into OrcaSlicer's 22 languages**, with light and dark
  themes.
- **Speed Dial** finds any command or setting by its name.
- **iPhone and iPad:** touch-first controls on an iPhone; OrcaSlicer's desktop
  layout on an iPad, with its keyboard shortcuts and mouse or trackpad
  controls, in Split View and resizable windows too.
- **Projects:** autosave and recovery after a crash, recent projects, and
  OrcaSlicer's project info.
- **Privacy:** no accounts and no ads. Release builds send anonymous usage
  statistics and crash reports to Firebase, which Stealth mode turns off with
  every other online request; builds from source without a Firebase
  configuration send nothing. Otherwise Orcinus goes online only to check for
  profile updates, to reach the printers you add, and to run the network test
  when you start it. See the [privacy policy](docs/privacy-policy.md).

## How it works

```mermaid
flowchart LR
    subgraph app["App · Swift + SwiftUI"]
        direction TB
        ui["Feature screens<br/>Home · Prepare · Preview · Device · Project"]
        render["3D canvas · OpenGL ES<br/>libvgcode toolpaths"]
        domain["Domain use cases"]
        port["SlicerEngine port"]
        ui --> domain
        ui --> render
        domain --> port
    end
    subgraph engine["OrcaEngine.xcframework · its own thread"]
        direction TB
        bridge["Generated Swift–C++ bridge"] --> facade["C++ engine facade<br/>shared with Android"]
        facade --> orca["OrcaSlicer libslic3r 2.5.3<br/>PresetBundle · Model · Print · GCode"]
    end
    port --> bridge
    upstream[("upstream/OrcaSlicer<br/>pinned submodule")] -. "built by engine/" .-> orca
```

- **Upstream stays untouched.** OrcaSlicer is a pinned Git submodule. The
  `engine/` build reads its source lists and dependency recipes, so updating
  OrcaSlicer means moving the submodule and rebuilding, not porting code. A
  few small [patches](engine/patches), for OpenGL ES, memory, and two bugs, go
  onto copies in the build folder.
- **One engine for both versions.** The C++ facade over `libslic3r` is the
  Android version's, pinned in `upstream/android` together with its tests, and
  the Swift bridge is generated from its header.
- **A faithful port.** The desktop app's behaviour (its dialogs, menus,
  validation, and edge cases) comes function by function from OrcaSlicer's GUI
  code through the Android version. Modules and types keep the same names in
  Swift, and only the presentation follows iOS.
- **Clean architecture.** Screens are independent feature modules on top of
  domain use cases; the engine is reached only through a port. iOS has no
  second process for the engine, so the project is saved as you work and
  offered again after a crash. See [`docs/architecture.md`](docs/architecture.md).

<details>
<summary><b>Repository layout</b></summary>

| Path | Contents |
| --- | --- |
| [`app/`](app) | Application shell: dependency wiring, navigation, background work, UI scenarios |
| [`feature/`](feature) | Screens: `home`, `prepare`, `preview`, `device`, `project`, `sidebar`, `settings`, `setup`, `preferences`, `objecttable`, `about` |
| [`core/`](core) | `model` (pure Swift state), `designsystem` (OrcaSlicer's theme, icons, and components in SwiftUI), `ui` (shared dialogs and menus), `concurrency` |
| [`domain/`](domain) | Use cases: the application logic ported from OrcaSlicer's GUI |
| [`data/`](data) | Plate state repository and third-party license notices |
| [`render/`](render) | `scene`: the 3D canvas; `gcode`: OrcaSlicer's `libvgcode` |
| [`slicing/`](slicing) | `api`: the engine port; `native`: the bridge to the C++ facade and the engine thread |
| [`network/`](network) | Print host clients and printer discovery |
| [`storage/`](storage) | Projects, documents, and scene files on the device |
| [`engine/`](engine) | CMake build of OrcaSlicer and its dependencies for iOS arm64 |
| [`upstream/`](upstream) | OrcaSlicer, pinned in [`orca.lock.json`](upstream/orca.lock.json), and the code shared with Android, pinned in [`android.lock.json`](upstream/android.lock.json) |
| [`scripts/`](scripts) | Engine build, simulator tests, desktop comparison, generated code, license notices |
| [`strings-ios/`](strings-ios) | iOS wording of the few texts that name Android |
| [`docs/`](docs) | Architecture, work plan, release guide, App Store texts, privacy policy (mostly in Russian) |
| [`store/`](store) | Banner and screenshots |

</details>

## Verified against desktop OrcaSlicer

Every capability is reported at one of three levels: **C**, it compiles;
**R**, it runs and passes checks; **G**, its result matches desktop
OrcaSlicer. The engine is held to G.

| Check | Latest result in the iOS Simulator |
| --- | --- |
| OrcaSlicer's own `fff_print_tests` | 675 test cases, 646,336 assertions |
| OrcaSlicer's own `libslic3r_tests` | 1,390 test cases, 106,337 assertions |
| App ↔ engine integration (`orca_engine_adapter_tests`) | 181 test cases, 9,258 assertions |
| G-code vs. the official OrcaSlicer 2.5.3 build | 10 reference models: the same filament and print time; one layer of one model differs, within the tolerance |

The comparison slices the same models with the same profiles in the official
desktop build for macOS (its x86-64 part) and in the simulator, and compares
the G-code move by move, with the
[Android version's models and tolerances](https://github.com/ArtLoz/-Orcinus/blob/main/docs/golden-comparison.md).

## Building from source

### Requirements

- A Mac with Apple silicon and Xcode 26 or newer
- Native arm64 tools from Homebrew in `/opt/homebrew`:
  `brew install cmake ninja git autoconf automake libtool texinfo xcodegen`
- An iPhone or iPad with iOS or iPadOS 18 or newer, or a simulator

### Build and install

```sh
git clone --recurse-submodules https://github.com/ArtLoz/Orcinus-iOS.git
cd Orcinus-iOS

# OrcaSlicer's dependencies: once, about 10 minutes each on an M3 Pro
scripts/engine.sh --stage deps --platform simulator
scripts/engine.sh --stage deps --platform device

# The engine, packaged as slicing/Frameworks/OrcaEngine.xcframework
scripts/package-engine.sh

# The Xcode project
xcodegen generate
open Orcinus.xcodeproj
```

Choose the `Orcinus` scheme and a simulator, and run. For a real device, pick
your own team and a bundle identifier of your own under *Signing &
Capabilities*.

<details>
<summary><b>Run the tests</b></summary>

```sh
# OrcaSlicer's suites and the integration suite in the simulator
scripts/engine.sh --stage engine --target libslic3r_tests,fff_print_tests,orca_engine_adapter_tests
scripts/engine-test.sh fff_print_tests
scripts/engine-test.sh libslic3r_tests
scripts/engine-test.sh orca_engine_adapter_tests

# Unit tests of a Swift package: domain, storage, network, slicing, and so on
(cd slicing && xcodebuild test -scheme slicing-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro')

# UI scenarios on an iPhone and an iPad simulator, light and dark
scripts/ui-scenarios.sh

# G-code comparison with desktop OrcaSlicer 2.5.3 in /Applications
scripts/golden.sh
```

More in [`engine/README.md`](engine/README.md).
</details>

<details>
<summary><b>Update OrcaSlicer and the code shared with Android</b></summary>

```sh
scripts/update-orca.sh v2.5.4
scripts/update-android.sh main
scripts/verify-upstream.sh
```

Then rebuild the dependencies and the engine, and run the suites and the
desktop comparison. `scripts/port-status.sh` lists what changed in the Android
version and is not ported yet.
</details>

<details>
<summary><b>Build a release</b></summary>

```sh
xcodebuild archive -project Orcinus.xcodeproj -scheme Orcinus \
  -destination 'generic/platform=iOS' -archivePath build/Orcinus.xcarchive \
  -allowProvisioningUpdates DEVELOPMENT_TEAM=<your team>
```

Signing, symbols, and the upload are described in
[`docs/release.md`](docs/release.md).
</details>

## Not included

Some OrcaSlicer features depend on closed services or on a desktop and are
out of scope: Bambu Lab's cloud, device monitor, and AMS sync (they need
Bambu's closed network plug-in), Orca Cloud accounts, model downloads, and
plugins, the Design tab, desktop window and mouse settings, post-processing
scripts, and USD, ABC, and PLY import. The nozzle count of the Bambu Lab H2C
is not ported yet.

## Contributing

Issues and pull requests are welcome, in English or Russian. Start with
[`CONTRIBUTING.md`](CONTRIBUTING.md), and say in a pull request what you
verified on a device, what in the simulator, and what only compiles.

## License

Orcinus is free software under the [GNU Affero General Public License v3.0](LICENSE),
the license of OrcaSlicer, whose engine, profiles, and icons it includes.

Bundled libraries keep their own licenses; the About page in the app lists
every component with its full license text. The interface font is
[Inter](https://rsms.me/inter/) (SIL Open Font License 1.1).

## Acknowledgements

Orcinus stands on the work of [OrcaSlicer](https://github.com/OrcaSlicer/OrcaSlicer)
by SoftFever and contributors, which builds on
[Bambu Studio](https://github.com/bambulab/BambuStudio) by Bambu Lab,
[PrusaSlicer](https://github.com/prusa3d/PrusaSlicer) by Prusa Research, and
Slic3r by Alessandro Ranellucci and the RepRap community.

<sub>Orcinus is an independent project. It is not affiliated with or endorsed by the developers of OrcaSlicer, Bambu Studio, or PrusaSlicer. iPhone, iPad, and App Store are trademarks of Apple Inc.</sub>

# Contributing to Orcinus for iOS

Thank you for helping. Issues and pull requests are welcome in English or
Russian.

## Before you start

- Read [`docs/architecture.md`](docs/architecture.md): features depend on
  domain use cases and the design system, never on each other; the engine is
  reached only through `SlicingAPI`.
- This version follows the
  [Android version](https://github.com/ArtLoz/-Orcinus) function by function,
  with the same names; [`docs/porting-guide.md`](docs/porting-guide.md) says
  how. A change of behaviour that is not about iOS belongs there first.
- For anything larger than a fix, open an issue first so the approach can be
  agreed on.
- `upstream/OrcaSlicer` (a pinned submodule) and `upstream/android` (the code
  shared with Android) are never edited in place. What iOS needs lives in
  `engine/`, with patches applied to copies in the build folder.

## Making a change

1. Build the engine once and the app as described in
   [`README.md`](README.md).
2. Keep changes focused, and match the style of the surrounding code.
3. Run the tests of the packages you changed, and the UI scenarios of the
   screens you changed (`scripts/ui-scenarios.sh --only <Class>`). Engine
   changes also need OrcaSlicer's suites and the integration suite
   (`scripts/engine-test.sh`) and, when the G-code can change, the comparison
   with desktop OrcaSlicer (`scripts/golden.sh`).
4. Say in the pull request what you verified on a device, what in the
   simulator, and what only compiles.

## Dependencies and licenses

Orcinus is distributed under the GNU AGPL v3.0, so every dependency must have a
compatible license. When you add or update one, run
`/usr/bin/python3 -I scripts/update-notices.py`, which regenerates the notices
shown in the app.

## License of contributions

By submitting a contribution you agree that it is distributed under the GNU
Affero General Public License v3.0, the license of the project.

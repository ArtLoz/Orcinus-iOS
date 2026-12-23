#pragma once

namespace orcinus::bridge {

// Gives the memory a finished job no longer uses back to the system.
//
// Orca keeps its polygons in tbbmalloc, which holds on to what is freed for the
// next job: some 650 MB after a print of three million G-code lines. A computer
// swaps that out; an iPad counts it against the app and closes it, just as the
// Preview loads the same print's toolpaths.
void release_unused_memory();

}  // namespace orcinus::bridge

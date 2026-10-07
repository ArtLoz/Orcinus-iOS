#pragma once

// OrcaSlicer's G-code viewer (libvgcode) for the app: the toolpaths file the
// engine writes, read off the GL thread, and the viewer drawing them in the
// current OpenGL ES context.
//
// The part of the Android version's render/gcode toolpaths_bridge.cpp without
// JNI: read, create the viewer, load, draw. It moves to the shared C++ of the
// Android version once that file's logic is split from its JNI.

#include <array>
#include <cstdint>
#include <string>

namespace orcinus::bridge::toolpaths {

using Matrix = std::array<float, 16>;
// Minimum x, y, z, then maximum x, y, z of every move but no-ops.
using Bounds = std::array<float, 6>;

struct ReadResult {
    // 0 when the file could not be read.
    std::uintptr_t data{0};
    Bounds bounds{};
    std::string error;
};

ReadResult read(const std::string& path);
void destroy_data(std::uintptr_t data);

// GCodeViewer::init(): a viewer for the current context, showing feature
// types; 0 when the context cannot run it. Called on the GL thread.
std::uintptr_t create_viewer();
// GCodeViewer::load_as_gcode(): the viewer takes the data, which is then gone.
void load(std::uintptr_t viewer, std::uintptr_t data);
// GCodeViewer::render(): depth tested, over what the context drew before.
void render(std::uintptr_t viewer, const Matrix& view, const Matrix& projection);
void destroy_viewer(std::uintptr_t viewer);

// What the viewer holds, for diagnostics: vertices, layers and the ranges it shows.
std::string describe(std::uintptr_t viewer);

}  // namespace orcinus::bridge::toolpaths

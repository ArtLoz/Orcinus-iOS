#pragma once

// OrcaSlicer's G-code viewer (libvgcode) for the app: the toolpaths file the
// engine writes, read off the GL thread, and the viewer drawing them in the
// current OpenGL ES context.
//
// The Android version's render/gcode toolpaths_bridge.cpp without JNI, call
// for call. Its logic moves to the shared C++ of the Android version once
// that file is split from its JNI; until then it is carried over here.

#include <array>
#include <cstdint>
#include <string>
#include <vector>

namespace orcinus::bridge::toolpaths {

using Matrix = std::array<float, 16>;
// Minimum x, y, z, then maximum x, y, z of every move but no-ops.
using Bounds = std::array<float, 6>;
// A plane's a, b, c, d; a direction's or a point's x, y, z.
using Plane = std::array<float, 4>;
using Direction = std::array<float, 3>;
using IntList = std::vector<std::int32_t>;
using FloatList = std::vector<float>;
using DoubleList = std::vector<double>;
// Booleans, 0 or 1: std::vector<bool> is no container Swift reads.
using FlagList = std::vector<std::uint8_t>;

struct ReadResult {
    // 0 when the file could not be read.
    std::uintptr_t data{0};
    Bounds bounds{};
    std::string error;
};

// A belt G-code shows its designed (upright) view when designed, else its raw
// machine-frame G-code.
ReadResult read(const std::string& path, bool designed);
void destroy_data(std::uintptr_t data);

// The legend's figures of data that was read and not yet loaded: Statistics
// in toolpaths_file.hpp, as the Android version's NativeToolpathsStatistics.
struct DataStatistics {
    // Per libvgcode::ETimeMode.
    FloatList time;
    FloatList prepare_time;
    // libvgcode::EGCodeExtrusionRole of every used_filament_per_role entry,
    // and metres and grams per entry.
    IntList roles;
    DoubleList role_filament;
    // Metres and grams of the model, support, flushed and wipe tower filament.
    DoubleList filament;
    double total_used_filament{0};
    double total_weight{0};
    double total_cost{0};
    float total_travel_distance{0};
    std::int32_t total_travel_moves{0};
    float total_seam_distance{0};
    std::int32_t total_filament_changes{0};
    std::int32_t total_extruder_changes{0};
    float total_tool_change_time{0};
    // Per libvgcode::EMoveType; the times per move type, then per time mode.
    IntList move_counts;
    FloatList move_times;
    FloatList move_distances;
    // The extruders the volume maps list, which of the model, support,
    // flushed and wipe tower maps list each (bits 1, 2, 4, 8), and for each
    // extruder metres and grams of the four.
    IntList extruders;
    IntList extruder_listed;
    DoubleList extruder_filament;
};

DataStatistics statistics(std::uintptr_t data);

// The belt view of data that was read and not yet loaded, as the Android
// version's NativeToolpathsBelt; belt is false unless it is belt G-code with a
// tilt (GCodeViewer::is_belt_view()).
struct BeltView {
    bool belt{false};
    float angle{0};
    // Whether the designed view differs from the raw one.
    bool designed{false};
    // The tool marker's axis in the designed view, and the print Z of every layer.
    FloatList nozzle_axis;
    FloatList layer_zs;
};

BeltView belt(std::uintptr_t data);

// The masses of the center of mass markers of data that was read and not yet
// loaded (Mass in toolpaths_file.hpp), as the Android version's
// NativeToolpathsMasses: per mass its kind, whether it is an assembly, its box
// (six values, defined or not) and its count of layers; the sums, eleven values
// a layer, of every mass in turn. Empty for a file of none.
struct Masses {
    IntList kinds;
    FlagList assembly;
    FlagList box_defined;
    DoubleList boxes;
    IntList layer_counts;
    DoubleList sums;
};

Masses masses(std::uintptr_t data);

// GCodeViewer::init(): a viewer for the current context, showing feature
// types; 0 when the context cannot run it. Called on the GL thread.
std::uintptr_t create_viewer();
// GCodeViewer::load_as_gcode(): the viewer takes the data, which is then gone.
void load(std::uintptr_t viewer, std::uintptr_t data);
// GCodeViewer::render(): depth tested, over what the context drew before.
void render(std::uintptr_t viewer, const Matrix& view, const Matrix& projection);
// GCodeViewer::render_translucent_toolpaths(): the toolpaths of the translucent
// filaments render() left out, drawn over the scene once everything opaque is.
void render_translucent(std::uintptr_t viewer, const Matrix& view, const Matrix& projection);
// Viewer::has_translucent_toolpaths(): the last render() left some out.
bool has_translucent(std::uintptr_t viewer);
void destroy_viewer(std::uintptr_t viewer);

// What the viewer shows. On the GL thread: the changes upload textures.

// libvgcode::EViewType.
void set_view_type(std::uintptr_t viewer, std::int32_t type);
void set_layers_view_range(std::uintptr_t viewer, std::int32_t min, std::int32_t max);
// libvgcode::ETimeMode.
void set_time_mode(std::uintptr_t viewer, std::int32_t mode);
// Vertex ids of the first and last visible move.
void set_view_visible_range(std::uintptr_t viewer, std::int32_t first, std::int32_t last);
// At most budget of the segments shown are drawn, every n-th of them
// (Viewer::set_segments_stride()); 0 draws every one.
void set_segment_budget(std::uintptr_t viewer, std::int32_t budget);
// GCodeViewer::load(): "preview_translucent_filaments", "preview_dim_previous_layers" and its brightness.
void set_display(std::uintptr_t viewer, bool translucent, bool dim, float brightness);
// GCodeViewer::set_clipping_plane(): the section view's plane, as the shaders take it.
void set_clipping_plane(std::uintptr_t viewer, const Plane& plane);
// GCodeViewer::load_as_gcode()'s m_paths_bounding_box: the box of the
// extrusions of the editor's roles; its minimum is above its maximum when there are none.
Bounds paths_bounding_box(std::uintptr_t viewer);

// The realistic view. GCodeViewer::shadow_casters_signature(): changes whenever
// the toolpaths casting shadows do, with the paths' box and the section's
// plane, which the app keeps, and the segments' budget (set_segment_budget()),
// every n-th of which cast too.
std::int64_t shadow_casters_signature(std::uintptr_t viewer, const Bounds& paths_bounds, const Plane& clipping_plane, std::int32_t budget);
// GCodeViewer::render_shadow_casters(): the toolpaths as the light sees them,
// depth only, into the shadow map the caller has bound, with its state.
void render_shadow_casters(std::uintptr_t viewer, const Matrix& view, const Matrix& projection, const Direction& light_position);
// GCodeViewer::set_shadow_map(): the shadow map the toolpaths sample, in the given texture unit.
void set_shadow_map(std::uintptr_t viewer, std::int32_t texture_unit, const Matrix& light_view_projection, float intensity, float texel_size);
void set_tone(std::uintptr_t viewer, float exposure, float saturation);
void set_light_top_dir(std::uintptr_t viewer, const Direction& direction);
void set_gloss(std::uintptr_t viewer, bool gloss);

// libvgcode::EGCodeExtrusionRole.
void toggle_extrusion_role_visibility(std::uintptr_t viewer, std::int32_t role);
// libvgcode::EOptionType.
void toggle_option_visibility(std::uintptr_t viewer, std::int32_t option);

// What the viewer shows after the commands so far, as the Android version's
// NativeToolpathsSnapshot.
struct Snapshot {
    std::int32_t view_type{0};
    FloatList layers_zs;
    // Lower and upper visible layer.
    IntList layers_range;
    IntList roles;
    // RGB per role.
    IntList role_colors;
    FlagList role_visible;
    // Seconds per role, in the normal time mode.
    FloatList role_times;
    IntList options;
    IntList option_colors;
    FlagList option_visible;
    float travels_time{0};
    float estimated_time{0};
    // The colour range legend of the view type, when it has one.
    FloatList range_values;
    IntList range_palette;
    // Vertex ids of the first and last visible move.
    IntList visible_range;
    // Vertex id of every move of the top layer, one per G-code line, and the
    // G-code line id of every move.
    IntList moves;
    IntList move_lines;
    // ARGB per tool.
    IntList tool_colors;
    IntList used_extruders;
    // G-code line id of the current move (get_current_vertex()), 0 for none.
    std::int32_t current_line{0};
    // The current vertex's position, empty for none; whether the visible
    // range ends where the full one does.
    FloatList marker_position;
    bool at_end{true};
    // The vertex the position window describes: x, y, z, width, height,
    // feedrate, acceleration, jerk, volumetric rate, fan speed, temperature,
    // pressure advance, layer duration, estimated time at it, its own time;
    // and its move type, extrusion role, whether it extrudes, layer, extruder
    // and colour. Empty for none.
    FloatList vertex_values;
    IntList vertex_kinds;
    // The actual speed along the current move's line: position, speed and
    // whether the point is internal (1) for every point, empty for none; the
    // actual speed range, its levels and their colours (RGB).
    FloatList speed_profile;
    FloatList speed_range;
    FloatList speed_levels;
    IntList speed_level_colors;
    // libvgcode::ETimeMode, and the time of every layer in it (get_layers_estimated_times()).
    std::int32_t time_mode{0};
    FloatList layer_times;
    // GCodeViewer::can_export_toolpaths(): an extrusion among the visible moves.
    bool visible_extrusion{false};
};

Snapshot snapshot(std::uintptr_t viewer);

// GCodeViewer::export_toolpaths_to_obj(): what the viewer shows, written to
// path, and its colours to the materials file beside it; false when the OBJ
// file or its materials cannot be written.
bool export_to_obj(std::uintptr_t viewer, const std::string& path);

// What the viewer holds, for diagnostics: vertices, layers and the ranges it shows.
std::string describe(std::uintptr_t viewer);

}  // namespace orcinus::bridge::toolpaths

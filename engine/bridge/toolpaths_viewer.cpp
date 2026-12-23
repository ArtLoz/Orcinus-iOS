#include "toolpaths_viewer.hpp"

#include "toolpaths_moves.hpp"
#include "toolpaths_obj.hpp"

#include "libvgcode/include/ColorRange.hpp"
#include "libvgcode/include/Viewer.hpp"

#include <OpenGLES/ES3/gl.h>

#include <algorithm>
#include <cfloat>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <exception>
#include <functional>
#include <memory>
#include <string>
#include <utility>
#include <vector>

#include <sys/stat.h>

namespace orcinus::bridge::toolpaths {
namespace {

// iOS: the engine and the viewer are in one process, so the engine writes the files
// the viewer maps instead of reading them.
[[maybe_unused]] const bool maps_files = orcinus::toolpaths::mapped_files = true;

// A file of MovesFile with mapped_files, or else read_file_in_parts(). The vertices
// are the file's own pages, unless they are too few to be worth it.
bool map_file(
    const std::string& path,
    libvgcode::GCodeInputData& data,
    orcinus::toolpaths::Statistics& statistics,
    orcinus::toolpaths::Belt& belt,
    std::vector<orcinus::toolpaths::Mass>& masses
)
{
    namespace file_format = orcinus::toolpaths;
    const file_format::detail::File file{std::fopen(path.c_str(), "rb")};
    if (!file) {
        return false;
    }
    std::FILE* in = file.get();
    file_format::MappedHeader header;
    if (!file_format::detail::get(in, header) || header.magic != file_format::MAPPED_MAGIC) {
        return file_format::read_file_in_parts(path, data, statistics, belt, masses);
    }
    struct stat about {};
    // Of another build of the app, or cut short.
    if (header.version != file_format::MAPPED_VERSION || header.vertex_size != sizeof(libvgcode::PathVertex) ||
        header.vertices_offset != file_format::MAPPED_VERTICES_OFFSET || header.tail_offset < header.vertices_offset ||
        header.vertices_count != (header.tail_offset - header.vertices_offset) / sizeof(libvgcode::PathVertex) ||
        fstat(fileno(in), &about) != 0 || static_cast<std::uint64_t>(about.st_size) < header.tail_offset) {
        return false;
    }

    libvgcode::GCodeInputData result;
    result.spiral_vase_mode = header.spiral_vase_mode != 0;
    const std::size_t count = static_cast<std::size_t>(header.vertices_count);
    const off_t offset = static_cast<off_t>(header.vertices_offset);
    result.vertices = libvgcode::mapped_vector<libvgcode::PathVertex>(fileno(in), offset, count);
    if (result.vertices.size() != count) {
        result.vertices.resize(count);
        if (fseeko(in, offset, SEEK_SET) != 0 || std::fread(result.vertices.data(), sizeof(libvgcode::PathVertex), count, in) != count) {
            return false;
        }
    }
    return fseeko(in, static_cast<off_t>(header.tail_offset), SEEK_SET) == 0 &&
        file_format::detail::get_tail(in, std::move(result), data, statistics, belt, masses);
}

// PathVertex::layer_duration, which the viewer on OpenGL ES leaves alone: the vertices
// are the file's pages, and to write to them would take the memory of a copy.
float layer_duration(const libvgcode::Viewer& viewer, const libvgcode::PathVertex& vertex)
{
    const std::vector<float> durations = viewer.get_layers_estimated_times();
    return vertex.layer_id < durations.size() ? durations[vertex.layer_id] : 0.0f;
}

// A file's content until the viewer takes the moves.
struct ToolpathsData {
    libvgcode::GCodeInputData input;
    orcinus::toolpaths::Statistics statistics;
    orcinus::toolpaths::Belt belt;
    std::vector<orcinus::toolpaths::Mass> masses;
};

// GCodeProcessorResult::ObjectMass::transform(): a mass into the model's frame by a
// belt print's G-code back-transform [m], column-major; mass and volume stay as
// printed, and the box is the moves' box under the transform's linear part
// (belt_box), moved by its translation.
void transform(orcinus::toolpaths::Mass& mass, const std::array<double, 16>& m)
{
    const auto linear = [&m](std::size_t row, std::size_t column) { return m[column * 4 + row]; };
    const std::array<double, 3> translation{m[12], m[13], m[14]};
    for (std::array<double, 11>& sum : mass.printed_up_to_layer) {
        const double weight = sum[0];
        // The sum of m x x^T, from the second moments and the cross ones (xy, xz, yz).
        const double second[3][3] = {{sum[5], sum[8], sum[9]}, {sum[8], sum[6], sum[10]}, {sum[9], sum[10], sum[7]}};
        std::array<double, 3> moment{};
        for (std::size_t row = 0; row < 3; ++row) {
            for (std::size_t k = 0; k < 3; ++k) {
                moment[row] += linear(row, k) * sum[2 + k];
            }
        }
        double sums[3][3] = {};
        for (std::size_t row = 0; row < 3; ++row) {
            for (std::size_t column = 0; column < 3; ++column) {
                double value = 0.0;
                for (std::size_t i = 0; i < 3; ++i) {
                    for (std::size_t j = 0; j < 3; ++j) {
                        value += linear(row, i) * second[i][j] * linear(column, j);
                    }
                }
                sums[row][column] = value + moment[row] * translation[column] + translation[row] * moment[column] +
                    weight * translation[row] * translation[column];
            }
        }
        for (std::size_t axis = 0; axis < 3; ++axis) {
            sum[2 + axis] = moment[axis] + weight * translation[axis];
            sum[5 + axis] = sums[axis][axis];
        }
        sum[8] = sums[0][1];
        sum[9] = sums[0][2];
        sum[10] = sums[1][2];
    }
    mass.box_defined = mass.belt_box_defined;
    mass.box = mass.belt_box;
    if (mass.box_defined) {
        for (std::size_t axis = 0; axis < 3; ++axis) {
            mass.box[axis] += translation[axis];
            mass.box[axis + 3] += translation[axis];
        }
    }
}

libvgcode::Viewer& viewer_of(std::uintptr_t viewer)
{
    return *reinterpret_cast<libvgcode::Viewer*>(viewer);
}

std::int32_t to_rgb(const libvgcode::Color& color)
{
    return (static_cast<std::int32_t>(color[0]) << 16) | (static_cast<std::int32_t>(color[1]) << 8) | static_cast<std::int32_t>(color[2]);
}

// boost::hash_combine(), which GCodeViewer::shadow_casters_signature() folds its values with.
template<typename T>
void hash_combine(std::size_t& seed, const T& value)
{
    seed ^= std::hash<T>{}(value) + 0x9e3779b9 + (seed << 6) + (seed >> 2);
}

// The view types whose legend is a colour range (GCodeViewer::render_legend()'s append_range()).
bool has_color_range(libvgcode::EViewType type)
{
    switch (type) {
    case libvgcode::EViewType::Speed:
    case libvgcode::EViewType::ActualSpeed:
    case libvgcode::EViewType::Height:
    case libvgcode::EViewType::Width:
    case libvgcode::EViewType::VolumetricFlowRate:
    case libvgcode::EViewType::ActualVolumetricFlowRate:
    case libvgcode::EViewType::LayerTimeLinear:
    case libvgcode::EViewType::LayerTimeLogarithmic:
    case libvgcode::EViewType::FanSpeed:
    case libvgcode::EViewType::Temperature:
    case libvgcode::EViewType::PressureAdvance:
    case libvgcode::EViewType::Acceleration:
    case libvgcode::EViewType::Jerk:
        return true;
    default:
        return false;
    }
}

}  // namespace

ReadResult read(const std::string& path, bool designed)
{
    ReadResult result;
    auto data = std::make_unique<ToolpathsData>();
    try {
        if (!map_file(path, data->input, data->statistics, data->belt, data->masses)) {
            result.error = "Unable to read " + path;
            return result;
        }
    } catch (const std::exception& error) {
        result.error = error.what();
        return result;
    }
    // GCodeViewer::load_as_gcode(): the designed (upright) view of a belt G-code maps
    // every vertex's display position by the belt back-transform, as libvgcode::convert()
    // does with belt_xform; the raw view keeps the machine-frame positions.
    if (designed && data->belt.designed) {
        const std::array<double, 16>& m = data->belt.transform;
        for (libvgcode::PathVertex& vertex : data->input.vertices) {
            const double x = vertex.position[0];
            const double y = vertex.position[1];
            const double z = vertex.position[2];
            for (std::size_t row = 0; row < 3; ++row) {
                vertex.position[row] = static_cast<float>(m[row] * x + m[4 + row] * y + m[8 + row] * z + m[12 + row]);
            }
        }
        // GCodeViewer::load(): the masses into the toolpaths' frame.
        for (orcinus::toolpaths::Mass& mass : data->masses) {
            transform(mass, m);
        }
    }
    // Every move but no-ops, as Viewer::get_bounding_box() takes them.
    Bounds box{FLT_MAX, FLT_MAX, FLT_MAX, -FLT_MAX, -FLT_MAX, -FLT_MAX};
    for (const libvgcode::PathVertex& vertex : data->input.vertices) {
        if (vertex.type == libvgcode::EMoveType::Noop) {
            continue;
        }
        for (std::size_t axis = 0; axis < 3; ++axis) {
            box[axis] = std::min(box[axis], vertex.position[axis]);
            box[axis + 3] = std::max(box[axis + 3], vertex.position[axis]);
        }
    }
    if (box[0] > box[3]) {
        box.fill(0.0f);
    }
    result.bounds = box;
    result.data = reinterpret_cast<std::uintptr_t>(data.release());
    return result;
}

DataStatistics statistics(std::uintptr_t data)
{
    const orcinus::toolpaths::Statistics& statistics = reinterpret_cast<ToolpathsData*>(data)->statistics;
    DataStatistics result;
    result.time = {statistics.time[0], statistics.time[1]};
    result.prepare_time = {statistics.prepare_time[0], statistics.prepare_time[1]};
    for (const auto& [role, used] : statistics.used_filament_per_role) {
        result.roles.push_back(role);
        result.role_filament.push_back(used[0]);
        result.role_filament.push_back(used[1]);
    }
    result.filament = {
        statistics.model_filament[0], statistics.model_filament[1],
        statistics.support_filament[0], statistics.support_filament[1],
        statistics.flushed_filament[0], statistics.flushed_filament[1],
        statistics.wipe_tower_filament[0], statistics.wipe_tower_filament[1],
    };
    result.total_used_filament = statistics.total_used_filament;
    result.total_weight = statistics.total_weight;
    result.total_cost = statistics.total_cost;
    result.total_travel_distance = statistics.total_travel_distance;
    result.total_travel_moves = static_cast<std::int32_t>(statistics.total_travel_moves);
    result.total_seam_distance = statistics.total_seam_distance;
    result.total_filament_changes = static_cast<std::int32_t>(statistics.total_filament_changes);
    result.total_extruder_changes = static_cast<std::int32_t>(statistics.total_extruder_changes);
    result.total_tool_change_time = statistics.total_tool_change_time;
    result.move_counts.assign(statistics.move_counts.begin(), statistics.move_counts.end());
    for (const auto& times : statistics.move_times) {
        result.move_times.insert(result.move_times.end(), times.begin(), times.end());
    }
    result.move_distances.assign(statistics.move_distances.begin(), statistics.move_distances.end());
    for (std::size_t index = 0; index < statistics.filament_per_extruder.size(); ++index) {
        result.extruders.push_back(statistics.filament_per_extruder[index].first);
        result.extruder_listed.push_back(statistics.filament_listed[index]);
        const auto& values = statistics.filament_per_extruder[index].second;
        result.extruder_filament.insert(result.extruder_filament.end(), values.begin(), values.end());
    }
    return result;
}

BeltView belt(std::uintptr_t data)
{
    // GCodeViewer::is_belt_view(): belt G-code with a tilt.
    const orcinus::toolpaths::Belt& belt = reinterpret_cast<ToolpathsData*>(data)->belt;
    BeltView result;
    if (!belt.enabled || belt.angle <= 0.0f) {
        return result;
    }
    result.belt = true;
    result.angle = belt.angle;
    result.designed = belt.designed;
    result.nozzle_axis.assign(belt.nozzle_axis.begin(), belt.nozzle_axis.end());
    result.layer_zs = belt.layer_zs;
    return result;
}

Masses masses(std::uintptr_t data)
{
    Masses result;
    for (const orcinus::toolpaths::Mass& mass : reinterpret_cast<ToolpathsData*>(data)->masses) {
        result.kinds.push_back(mass.kind);
        result.assembly.push_back(mass.assembly ? 1 : 0);
        result.box_defined.push_back(mass.box_defined ? 1 : 0);
        result.boxes.insert(result.boxes.end(), mass.box.begin(), mass.box.end());
        result.layer_counts.push_back(static_cast<std::int32_t>(mass.printed_up_to_layer.size()));
        for (const std::array<double, 11>& sum : mass.printed_up_to_layer) {
            result.sums.insert(result.sums.end(), sum.begin(), sum.end());
        }
    }
    return result;
}

void destroy_data(std::uintptr_t data)
{
    delete reinterpret_cast<ToolpathsData*>(data);
}

std::uintptr_t create_viewer()
{
    try {
        // GCodeViewer::init(): the viewer for the current context, showing feature types.
        auto viewer = std::make_unique<libvgcode::Viewer>();
        viewer->init(reinterpret_cast<const char*>(glGetString(GL_VERSION)));
        viewer->set_view_type(libvgcode::EViewType::FeatureType);
        return reinterpret_cast<std::uintptr_t>(viewer.release());
    } catch (const std::exception&) {
        return 0;
    }
}

void load(std::uintptr_t viewer, std::uintptr_t data)
{
    // GCodeViewer::load_as_gcode(): the moves slider steps through the top layer
    // only, as OrcaSlicer's seq_top_layer_only defaults to, and the viewer takes the moves.
    const std::unique_ptr<ToolpathsData> input(reinterpret_cast<ToolpathsData*>(data));
    try {
        if (!viewer_of(viewer).is_top_layer_only_view_range()) {
            viewer_of(viewer).toggle_top_layer_only_view_range();
        }
        viewer_of(viewer).reset_default_extrusion_roles_colors();
        viewer_of(viewer).load(std::move(input->input));
    } catch (const std::exception&) {
    }
}

void render(std::uintptr_t viewer, const Matrix& view, const Matrix& projection)
{
    // GCodeViewer::render(): depth tested, over the bed.
    glEnable(GL_DEPTH_TEST);
    try {
        viewer_of(viewer).render(view, projection);
    } catch (const std::exception&) {
    }
    glDisable(GL_DEPTH_TEST);
}

// GCodeViewer::render_translucent_toolpaths(): the toolpaths of the translucent
// filaments render() left out, drawn over the scene once everything opaque is.
void render_translucent(std::uintptr_t viewer, const Matrix& view, const Matrix& projection)
{
    glEnable(GL_DEPTH_TEST);
    try {
        viewer_of(viewer).render_translucent(view, projection);
    } catch (const std::exception&) {
    }
    glDisable(GL_DEPTH_TEST);
}

bool has_translucent(std::uintptr_t viewer)
{
    return viewer_of(viewer).has_translucent_toolpaths();
}

void set_display(std::uintptr_t viewer, bool translucent, bool dim, float brightness)
{
    libvgcode::Viewer& shown = viewer_of(viewer);
    shown.set_translucent_filaments(translucent);
    shown.set_dim_previous_layers(dim);
    shown.set_dim_previous_layers_brightness(brightness);
}

void destroy_viewer(std::uintptr_t viewer)
{
    delete reinterpret_cast<libvgcode::Viewer*>(viewer);
}

void set_view_type(std::uintptr_t viewer, std::int32_t type)
{
    if (type >= 0 && type < static_cast<std::int32_t>(libvgcode::EViewType::COUNT)) {
        viewer_of(viewer).set_view_type(static_cast<libvgcode::EViewType>(type));
    }
}

void set_time_mode(std::uintptr_t viewer, std::int32_t mode)
{
    if (mode >= 0 && mode < static_cast<std::int32_t>(libvgcode::ETimeMode::COUNT)) {
        viewer_of(viewer).set_time_mode(static_cast<libvgcode::ETimeMode>(mode));
    }
}

void set_layers_view_range(std::uintptr_t viewer, std::int32_t min, std::int32_t max)
{
    viewer_of(viewer).set_layers_view_range(static_cast<libvgcode::Interval::value_type>(min), static_cast<libvgcode::Interval::value_type>(max));
}

void set_view_visible_range(std::uintptr_t viewer, std::int32_t first, std::int32_t last)
{
    viewer_of(viewer).set_view_visible_range(static_cast<libvgcode::Interval::value_type>(first), static_cast<libvgcode::Interval::value_type>(last));
}

void set_segment_budget(std::uintptr_t viewer, std::int32_t budget)
{
    // iOS: libvgcode chooses what to leave out (patches/libvgcode-ios-light-segments.patch),
    // where the Android version's bridge sets the stride of set_segments_stride().
    viewer_of(viewer).set_segments_budget(static_cast<uint32_t>(std::max<std::int32_t>(0, budget)));
}

// GCodeViewer::set_clipping_plane(): the section view's plane, as the shaders take it.
void set_clipping_plane(std::uintptr_t viewer, const Plane& plane)
{
    viewer_of(viewer).set_clipping_plane(plane);
}

Bounds paths_bounding_box(std::uintptr_t viewer)
{
    const libvgcode::AABox box = viewer_of(viewer).get_extrusion_bounding_box({
        libvgcode::EGCodeExtrusionRole::Perimeter, libvgcode::EGCodeExtrusionRole::ExternalPerimeter, libvgcode::EGCodeExtrusionRole::OverhangPerimeter,
        libvgcode::EGCodeExtrusionRole::InternalInfill, libvgcode::EGCodeExtrusionRole::SolidInfill, libvgcode::EGCodeExtrusionRole::TopSolidInfill,
        libvgcode::EGCodeExtrusionRole::Ironing, libvgcode::EGCodeExtrusionRole::BridgeInfill, libvgcode::EGCodeExtrusionRole::GapFill,
        libvgcode::EGCodeExtrusionRole::Skirt, libvgcode::EGCodeExtrusionRole::SupportMaterial, libvgcode::EGCodeExtrusionRole::SupportMaterialInterface,
        libvgcode::EGCodeExtrusionRole::WipeTower,
        // ORCA
        libvgcode::EGCodeExtrusionRole::BottomSurface, libvgcode::EGCodeExtrusionRole::InternalBridgeInfill, libvgcode::EGCodeExtrusionRole::Brim,
        libvgcode::EGCodeExtrusionRole::SupportTransition, libvgcode::EGCodeExtrusionRole::Mixed
    });
    return { box[0][0], box[0][1], box[0][2], box[1][0], box[1][1], box[1][2] };
}

std::int64_t shadow_casters_signature(std::uintptr_t viewer, const Bounds& paths_bounds, const Plane& clipping_plane, std::int32_t budget)
{
    const libvgcode::Viewer& source = viewer_of(viewer);
    std::size_t hash = source.get_vertices_count();
    const libvgcode::Interval& visible = source.get_view_visible_range();
    const libvgcode::Interval& layers = source.get_layers_view_range();
    for (std::size_t value : { std::size_t(visible[0]), std::size_t(visible[1]), std::size_t(layers[0]), std::size_t(layers[1]) })
        hash_combine(hash, value);
    for (float value : paths_bounds)
        hash_combine(hash, static_cast<double>(value));
    hash_combine(hash, source.is_top_layer_only_view_range());
    for (std::size_t i = 0; i < libvgcode::GCODE_EXTRUSION_ROLES_COUNT; ++i)
        hash_combine(hash, source.is_extrusion_role_visible(libvgcode::EGCodeExtrusionRole(i)));
    hash_combine(hash, source.is_option_visible(libvgcode::EOptionType::Travels));
    hash_combine(hash, source.is_option_visible(libvgcode::EOptionType::Wipes));
    for (float value : clipping_plane)
        hash_combine(hash, value);
    hash_combine(hash, static_cast<int>(budget));
    return static_cast<std::int64_t>(hash);
}

// GCodeViewer::render_shadow_casters()
void render_shadow_casters(std::uintptr_t viewer, const Matrix& view, const Matrix& projection, const Direction& light_position)
{
    try {
        viewer_of(viewer).render_shadow_casters(view, projection, light_position);
    } catch (const std::exception&) {
    }
}

// GCodeViewer::set_shadow_map()
void set_shadow_map(std::uintptr_t viewer, std::int32_t texture_unit, const Matrix& light_view_projection, float intensity, float texel_size)
{
    viewer_of(viewer).set_shadow_map(texture_unit, light_view_projection, intensity, texel_size);
}

// GCodeViewer::set_tone()
void set_tone(std::uintptr_t viewer, float exposure, float saturation)
{
    viewer_of(viewer).set_tone(exposure, saturation);
}

// GCodeViewer::set_light_top_dir()
void set_light_top_dir(std::uintptr_t viewer, const Direction& direction)
{
    viewer_of(viewer).set_light_top_dir(direction);
}

// GCodeViewer::set_gloss()
void set_gloss(std::uintptr_t viewer, bool gloss)
{
    viewer_of(viewer).set_gloss(gloss);
}

void toggle_extrusion_role_visibility(std::uintptr_t viewer, std::int32_t role)
{
    if (role >= 0 && role < static_cast<std::int32_t>(libvgcode::EGCodeExtrusionRole::COUNT)) {
        viewer_of(viewer).toggle_extrusion_role_visibility(static_cast<libvgcode::EGCodeExtrusionRole>(role));
    }
}

void toggle_option_visibility(std::uintptr_t viewer, std::int32_t option)
{
    if (option >= 0 && option < static_cast<std::int32_t>(libvgcode::EOptionType::COUNT)) {
        viewer_of(viewer).toggle_option_visibility(static_cast<libvgcode::EOptionType>(option));
    }
}

Snapshot snapshot(std::uintptr_t viewer)
{
    const libvgcode::Viewer& source = viewer_of(viewer);
    Snapshot result;
    result.view_type = static_cast<std::int32_t>(source.get_view_type());

    const std::vector<float> zs = source.get_layers_zs();
    result.layers_zs = zs;
    const libvgcode::Interval& layers_range = source.get_layers_view_range();
    result.layers_range = {static_cast<std::int32_t>(layers_range[0]), static_cast<std::int32_t>(layers_range[1])};

    for (const libvgcode::EGCodeExtrusionRole role : source.get_extrusion_roles()) {
        result.roles.push_back(static_cast<std::int32_t>(role));
        result.role_colors.push_back(to_rgb(source.get_extrusion_role_color(role)));
        result.role_visible.push_back(source.is_extrusion_role_visible(role) ? 1 : 0);
        result.role_times.push_back(source.get_extrusion_role_estimated_time(role));
    }

    for (const libvgcode::EOptionType option : source.get_options()) {
        result.options.push_back(static_cast<std::int32_t>(option));
        result.option_colors.push_back(to_rgb(source.get_option_color(option)));
        result.option_visible.push_back(source.is_option_visible(option) ? 1 : 0);
    }
    result.travels_time = source.get_travels_estimated_time();
    result.estimated_time = source.get_estimated_time();

    if (has_color_range(source.get_view_type())) {
        const libvgcode::ColorRange& range = source.get_color_range(source.get_view_type());
        result.range_values = range.get_values();
        for (const libvgcode::Color& color : range.get_palette()) {
            result.range_palette.push_back(to_rgb(color));
        }
    }

    // GCodeViewer::update_moves_slider(): the moves of the enabled range, one per
    // G-code line, as vertex ids; G2 and G3 lines keep their last vertex.
    const libvgcode::Interval& enabled = source.get_view_enabled_range();
    const libvgcode::Interval& visible = source.get_view_visible_range();
    result.visible_range = {static_cast<std::int32_t>(visible[0]), static_cast<std::int32_t>(visible[1])};
    if (source.get_vertices_count() > 0 && enabled[1] >= enabled[0]) {
        std::uint32_t last_gcode_id = source.get_vertex_at(enabled[0]).gcode_id;
        for (std::size_t i = enabled[0]; i <= enabled[1]; ++i) {
            const std::uint32_t gcode_id = source.get_vertex_at(i).gcode_id;
            if (i > enabled[0] && last_gcode_id == gcode_id) {
                result.moves.back() = static_cast<std::int32_t>(i);
                continue;
            }
            last_gcode_id = gcode_id;
            result.moves.push_back(static_cast<std::int32_t>(i));
            result.move_lines.push_back(static_cast<std::int32_t>(gcode_id));
        }
    }

    // ARGB: the legend shows a translucent filament over a checkerboard (GCodeViewer::shown_filament_color()).
    for (const libvgcode::ColorWithAlpha& color : source.get_tool_colors()) {
        result.tool_colors.push_back(static_cast<std::int32_t>((static_cast<std::uint32_t>(color[3]) << 24) | static_cast<std::uint32_t>(to_rgb({color[0], color[1], color[2]}))));
    }
    for (const std::uint8_t extruder : source.get_used_extruders_ids()) {
        result.used_extruders.push_back(static_cast<std::int32_t>(extruder));
    }

    // GCodeViewer::render(): the G-code line of the current move, which the G-code window shows.
    const bool has_vertices = source.get_vertices_count() > 0;
    result.current_line = has_vertices ? static_cast<std::int32_t>(source.get_current_vertex().gcode_id) : 0;
    // The tool marker stands at the current vertex once the visible range ends
    // before the full one (m_show_marker).
    if (has_vertices) {
        const libvgcode::PathVertex& current = source.get_current_vertex();
        result.marker_position = {current.position[0], current.position[1], current.position[2]};
        result.at_end = source.get_view_visible_range()[1] == source.get_view_full_range()[1];
        // Marker::render_position_window(): a seam's data may be arbitrary, so
        // outside the feature type view the last visible vertex before it speaks.
        libvgcode::PathVertex vertex = current;
        std::size_t vertex_id = source.get_current_vertex_id();
        if (source.get_view_type() != libvgcode::EViewType::FeatureType && vertex.type == libvgcode::EMoveType::Seam) {
            const libvgcode::Interval& visible_range = source.get_view_visible_range();
            if (visible_range[1] > 0) {
                vertex_id = static_cast<std::size_t>(visible_range[1]) - 1;
                vertex = source.get_vertex_at(vertex_id);
            }
        }
        result.vertex_values = {
            vertex.position[0], vertex.position[1], vertex.position[2], vertex.width, vertex.height, vertex.feedrate,
            vertex.acceleration, vertex.jerk, vertex.volumetric_rate(), vertex.fan_speed, vertex.temperature,
            vertex.pressure_advance, layer_duration(source, vertex), source.get_estimated_time_at(vertex_id),
            vertex.times[static_cast<std::size_t>(source.get_time_mode())],
        };
        result.vertex_kinds = {
            static_cast<std::int32_t>(vertex.type), static_cast<std::int32_t>(vertex.role), vertex.is_extrusion() ? 1 : 0,
            static_cast<std::int32_t>(vertex.layer_id), static_cast<std::int32_t>(vertex.extruder_id), static_cast<std::int32_t>(vertex.color_id),
        };
    }
    // GCodeViewer::update_sequential_view_current(): while the visible moves
    // end before the enabled ones, the actual speed along the current move's
    // G-code line, compressed as Orca compresses it, with the actual speed
    // range and its levels.
    if (has_vertices && enabled[1] != source.get_view_visible_range()[1]) {
        const libvgcode::PathVertex& curr_vertex = source.get_current_vertex();
        if (curr_vertex.is_extrusion() || curr_vertex.is_travel() || curr_vertex.is_wipe() || curr_vertex.type == libvgcode::EMoveType::Seam) {
            const libvgcode::ColorRange& color_range = source.get_color_range(libvgcode::EViewType::ActualSpeed);
            const std::array<float, 2>& interval = color_range.get_range();
            const std::size_t vertices_count = source.get_vertices_count();
            // collect vertices sharing the same gcode_id
            const std::size_t curr_id = source.get_current_vertex_id();
            std::size_t start_id = curr_id;
            while (start_id > 0) {
                --start_id;
                if (curr_vertex.gcode_id != source.get_vertex_at(start_id).gcode_id) {
                    break;
                }
            }
            std::size_t end_id = curr_id;
            while (end_id < vertices_count - 1) {
                ++end_id;
                if (curr_vertex.gcode_id != source.get_vertex_at(end_id).gcode_id) {
                    break;
                }
            }
            if (end_id > 0 && source.get_vertex_at(end_id - 1).type == libvgcode::EMoveType::Seam) {
                --end_id;
            }
            struct Item {
                float pos;
                float speed;
                bool internal;
            };
            std::vector<Item> data;
            float total_len = 0.0f;
            for (std::size_t i = start_id; i < end_id; ++i) {
                const libvgcode::PathVertex& v = source.get_vertex_at(i);
                float len = 0.0f;
                if (i > start_id) {
                    const libvgcode::PathVertex& previous = source.get_vertex_at(i - 1);
                    const float dx = v.position[0] - previous.position[0];
                    const float dy = v.position[1] - previous.position[1];
                    const float dz = v.position[2] - previous.position[2];
                    len = std::sqrt(dx * dx + dy * dy + dz * dz);
                }
                total_len += len;
                if (i == start_id || len > 1e-4f) {
                    data.push_back({total_len, v.actual_feedrate, v.times[0] == 0.0f});
                }
            }
            for (const float value : color_range.get_values()) {
                result.speed_levels.push_back(value);
                result.speed_level_colors.push_back(to_rgb(color_range.get_color_at(value)));
            }
            // ORCA Compress consecutive duplicate speeds with 0.1 precision
            const auto same_speed = [](float a, float b) {
                return static_cast<int>(std::roundf(a * 10.0f)) == static_cast<int>(std::roundf(b * 10.0f));
            };
            std::vector<Item> compressed;
            if (!data.empty()) {
                compressed.push_back(data[0]);
                for (int i = 1; i < static_cast<int>(data.size()); ++i) {
                    const bool same_as_prev = same_speed(data[i].speed, data[i - 1].speed);
                    const bool same_as_next = (i + 1 < static_cast<int>(data.size())) && same_speed(data[i].speed, data[i + 1].speed);
                    if (!same_as_prev) {
                        if (!same_speed(compressed.back().speed, data[i - 1].speed)) {
                            compressed.push_back(data[i - 1]);
                        }
                        compressed.push_back(data[i]);
                    } else if (!same_as_next) {
                        compressed.push_back(data[i]);
                    }
                }
                if (compressed.back().pos != data.back().pos) {
                    compressed.push_back(data.back());
                }
            }
            for (const Item& item : compressed) {
                result.speed_profile.push_back(item.pos);
                result.speed_profile.push_back(item.speed);
                result.speed_profile.push_back(item.internal ? 1.0f : 0.0f);
            }
            result.speed_range = {interval[0], interval[1]};
        }
    }
    result.time_mode = static_cast<std::int32_t>(source.get_time_mode());
    result.layer_times = source.get_layers_estimated_times();
    // GCodeViewer::can_export_toolpaths(): an extrusion among the visible moves.
    if (!zs.empty()) {
        const libvgcode::Interval& shown = source.get_view_visible_range();
        for (std::size_t i = shown[0]; i <= shown[1] && i < source.get_vertices_count(); ++i) {
            if (source.get_vertex_at(i).is_extrusion()) {
                result.visible_extrusion = true;
                break;
            }
        }
    }
    return result;
}

// GCodeViewer::export_toolpaths_to_obj(): what the viewer shows, written to
// path, and its colours to the materials file beside it.
bool export_to_obj(std::uintptr_t viewer, const std::string& path)
{
    orcinus::toolpaths::ToolpathsObjExporter exporter(viewer_of(viewer));
    return exporter.export_to(path);
}

std::string describe(std::uintptr_t viewer)
{
    const libvgcode::Viewer& v = viewer_of(viewer);
    const auto range = [](const libvgcode::Interval& interval) {
        return std::to_string(interval[0]) + "-" + std::to_string(interval[1]);
    };
    return "vertices " + std::to_string(v.get_vertices_count()) + ", layers " + std::to_string(v.get_layers_count()) +
        ", layers view " + range(v.get_layers_view_range()) + ", full " + range(v.get_view_full_range()) +
        ", enabled " + range(v.get_view_enabled_range()) + ", visible " + range(v.get_view_visible_range()) +
        ", view type " + std::to_string(static_cast<int>(v.get_view_type()));
}

}  // namespace orcinus::bridge::toolpaths

#include "toolpaths_viewer.hpp"

#include "toolpaths_file.hpp"

#include "libvgcode/include/Viewer.hpp"

#include <OpenGLES/ES3/gl.h>

#include <algorithm>
#include <cfloat>
#include <exception>
#include <memory>

namespace orcinus::bridge::toolpaths {
namespace {

// A file's content until the viewer takes the moves.
struct ToolpathsData {
    libvgcode::GCodeInputData input;
    orcinus::toolpaths::Statistics statistics;
};

libvgcode::Viewer& viewer_of(std::uintptr_t viewer)
{
    return *reinterpret_cast<libvgcode::Viewer*>(viewer);
}

}  // namespace

ReadResult read(const std::string& path)
{
    ReadResult result;
    auto data = std::make_unique<ToolpathsData>();
    try {
        if (!orcinus::toolpaths::read_file(path, data->input, data->statistics)) {
            result.error = "Unable to read " + path;
            return result;
        }
    } catch (const std::exception& error) {
        result.error = error.what();
        return result;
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

void destroy_data(std::uintptr_t data)
{
    delete reinterpret_cast<ToolpathsData*>(data);
}

std::uintptr_t create_viewer()
{
    try {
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
    // The moves slider steps through the top layer only, as OrcaSlicer's
    // seq_top_layer_only defaults to, and the viewer takes the moves.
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
    glEnable(GL_DEPTH_TEST);
    try {
        viewer_of(viewer).render(view, projection);
    } catch (const std::exception&) {
    }
    glDisable(GL_DEPTH_TEST);
}

void destroy_viewer(std::uintptr_t viewer)
{
    delete reinterpret_cast<libvgcode::Viewer*>(viewer);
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

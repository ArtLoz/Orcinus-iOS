#include "orcinus_bridge.hpp"

namespace orcinus::bridge {

orca::SliceResult slice(
    const std::string& job_id,
    const PlateObjects& objects,
    const std::string& output_path,
    const std::string& toolpaths_path,
    const orca::ProfileSelection& profiles,
    const orca::ModelSettings& plate_settings,
    ProgressFunction on_progress,
    void* context
)
{
    const orca::ProgressCallback progress = [on_progress, context](int percent, const std::string& message) {
        if (on_progress != nullptr) {
            on_progress(context, percent, message.c_str());
        }
    };
    return orca::slice(job_id, objects, output_path, toolpaths_path, profiles, plate_settings, progress);
}

}  // namespace orcinus::bridge

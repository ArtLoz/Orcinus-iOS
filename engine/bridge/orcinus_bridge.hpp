#pragma once

// What Swift needs on top of orca_engine_adapter.hpp, the facade shared with
// the Android version, to call it through C++ interop. The facade itself stays
// as the Android version has it; this header only fills the gaps of interop.

#include "orca_engine_adapter.hpp"

#include <string>
#include <vector>

namespace orcinus::bridge {

// Swift names specializations of class templates through aliases only.
using Strings = std::vector<std::string>;
using PlateObjects = std::vector<orca::PlateObject>;
using PresetItems = std::vector<orca::PresetItem>;

// Progress reaches Swift through a C function and its context: a
// std::function made from a Swift closure crashes (Swift 6.2).
using ProgressFunction = void (*)(void* context, int percent, const char* message);

// orca::slice() of the objects with the plate's settings, and nothing else of
// its optional parts, as the Android version's orca_engine_slice calls it.
orca::SliceResult slice(
    const std::string& job_id,
    const PlateObjects& objects,
    const std::string& output_path,
    const std::string& toolpaths_path,
    const orca::ProfileSelection& profiles,
    const orca::ModelSettings& plate_settings,
    ProgressFunction on_progress,
    void* context
);

}  // namespace orcinus::bridge

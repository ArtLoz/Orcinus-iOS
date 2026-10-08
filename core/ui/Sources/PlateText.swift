// Port of :core:ui PlateText.kt of the Android version.

import CoreModel

// Texts for plate models shared by the Prepare and Preview screens.

extension PlateObject {
    public func displayName() -> String {
        switch self {
        // An object written anew from the calibration cube has no name of its own either.
        case .importedModel(let model): model.file.displayName.ifEmpty(CoreUIStrings.calibrationCubeName)
        case .calibrationCube(let cube): cube.name ?? CoreUIStrings.calibrationCubeName
        }
    }
}

public func printTime(_ seconds: Int64) -> String {
    // Kotlin's Long.toInt() keeps the low 32 bits.
    let hours = Int(Int32(truncatingIfNeeded: seconds / 3_600))
    let minutes = Int(Int32(truncatingIfNeeded: (seconds % 3_600) / 60))
    return if hours > 0 {
        CoreUIStrings.durationHoursMinutes(hours, minutes)
    } else {
        CoreUIStrings.durationMinutes(minutes)
    }
}

public func filamentLength(_ millimeters: Double) -> String {
    CoreUIStrings.lengthMeters(formatFixed(millimeters / 1_000.0, 2))
}

extension PlateProblem {
    public func title(catalog: OrcaCatalog) -> String {
        switch kind {
        case .engineUnavailable: CoreUIStrings.problemEngineUnavailable
        case .importFailed: CoreUIStrings.problemImportFailed
        // The error's own text, which the engine translated.
        case .slicingError: detail ?? ""
        case .engineCrashed: CoreUIStrings.problemEngineCrashed
        case .placementFailed: CoreUIStrings.problemPlacementFailed
        case .presetsFailed: CoreUIStrings.problemPresetsFailed
        case .exportFailed: CoreUIStrings.problemExportFailed
        // The notification of Plater::export_stl() when the negative parts could not be taken out.
        case .exportWithoutNegativeVolumes:
            catalog.translate("Unable to perform boolean operation on model meshes. Only positive parts will be exported.")
        case .meshBooleanFailed: catalog.translate("Unable to perform boolean operation on selected parts")
        case .plateLockedArrange: catalog.translate("This plate is locked.\nCannot auto-arrange on this plate.")
        case .plateLockedOrient: catalog.translate("This plate is locked.\nCannot auto-orient on this plate.")
        case .selectionLockedArrange: catalog.translate("All the selected objects are on a locked plate.\nCannot auto-arrange these objects.")
        case .selectionLockedOrient: catalog.translate("All the selected objects are on a locked plate.\nCannot auto-orient these objects.")
        case .noArrangeableObjects: catalog.translate("No arrangeable objects are selected.")
        }
    }
}

/// OrcaSlicer shows a preset's alias: its name without the " @printer" suffix.
public func presetAlias(_ name: String) -> String { name.substringBefore(" @") }

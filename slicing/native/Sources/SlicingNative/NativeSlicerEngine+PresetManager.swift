import CoreModel
import NativeBridge
import SlicingAPI

// PresetManager of the Android version's NativeSlicerEngine.kt.
extension NativeSlicerEngine {
    public func presets() async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.describePresets().toOutcome()
        }
    }

    public func applyDefaultSetup() async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.applyDefaultSetup().toOutcome()
        }
    }
}

extension NativePresetState {
    func toOutcome() -> PresetsOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not select the presets")))
        }
        if asksUnsavedChanges {
            return .unsavedChanges(.init(
                presets: toPresets(),
                kind: PresetKind.allCases.getOrNull(Int(changedKind.rawValue)) ?? .print,
                changes: unsavedChanges.map { $0.toChange() },
                canTransfer: canTransfer,
                saveName: saveName,
                saveNameCopySuffix: saveNameCopySuffix,
                saveCanOverwrite: saveCanOverwrite,
                presetName: changedPreset,
                transferDropsVariants: transferDropsVariants,
                cancelSelects: cancelSelects
            ))
        }
        return .success(.init(presets: toPresets()))
    }

    func toPresets() -> Presets {
        Presets(
            selection: SlicingProfileSelection(
                printer: ProfileId(selection.printer),
                filament: ProfileId(selection.filament),
                process: ProfileId(selection.process),
                filaments: selection.filaments.map(ProfileId.init)
            ),
            setupRequired: setupRequired,
            printers: printers.map { $0.toItem() },
            filaments: filaments.map { $0.toItem() },
            processes: processes.map { $0.toItem() },
            tabPrinters: tabPrinters.map { $0.toItem() },
            tabFilaments: tabFilaments.map { $0.toItem() },
            filamentColors: filamentColors,
            filamentTypes: filamentTypes,
            filamentDisplayTypes: filamentDisplayTypes,
            nozzleDiameters: nozzleDiameters,
            nozzleDiameter: nozzleDiameter,
            bedTypes: zip(bedTypeValues, bedTypeLabels).map { BedTypeChoice(value: $0, label: $1) },
            bedType: bedType,
            bedTypeSelectable: bedTypeSelectable,
            plateBedTypeSelectable: plateBedTypeSelectable,
            multiMaterialButtons: multiMaterialButtons,
            i3Structure: i3Structure,
            sequentialPrint: sequentialPrint,
            minLayerHeights: minLayerHeights,
            printerCover: printerCover,
            nozzleType: nozzleType,
            extruderCount: Int(extruderCount),
            pelletPrinter: pelletPrinter
        )
    }
}

extension NativePresetItem {
    func toItem() -> PresetListItem {
        let group: PresetGroup = switch group {
        case .user: .user
        case .bundle: .bundle
        case .project: .project
        case .unsupported: .unsupported
        default: .system
        }
        return PresetListItem(
            name: name,
            label: label,
            group: group,
            subgroup: subgroup,
            selected: selected,
            subgroupMsgid: subgroupMsgid,
            color: color
        )
    }
}

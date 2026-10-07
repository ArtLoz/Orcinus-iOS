import CoreModel
import NativeBridge
import SlicingAPI

// PresetManager of the Android version's NativeSlicerEngine.kt, with the
// private mappers only it uses where the Kotlin class has them.
extension NativeSlicerEngine: PresetManager {
    public func presets() async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.describePresets().toOutcome()
        }
    }

    public func dirtyPresets() async -> DirtyPresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let dirty = try NativeBindings.dirtyPresets()
            if dirty.status != .success {
                return .failure(.init(message: dirty.message.ifBlank("OrcaSlicer could not list the modified presets")))
            }
            return .success(.init(presets: dirty.presets.map { preset in
                DirtyPreset(
                    kind: PresetKind.allCases.getOrNull(Int(preset.kind.rawValue)) ?? .print,
                    name: preset.name,
                    canOverwrite: preset.canOverwrite,
                    saveName: preset.saveName,
                    saveNameCopySuffix: preset.saveNameCopySuffix,
                    changes: preset.changes.map { $0.toChange() }
                )
            }))
        }
    }

    public func discardPresetChanges() async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.discardPresetChanges().toOutcome()
        }
    }

    public func selectBedType(value: String) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.selectBedType(value: value).toOutcome()
        }
    }

    public func updateSavedPresets() async {
        await whenReady({ _ in }) { () throws(NativeEngineError) in try NativeBindings.updateSavedPresets() }
    }

    public func resetProjectPresets() async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.resetProjectPresets().toOutcome()
        }
    }
}

private extension PresetChangeAction {
    /// PresetChangeAction in orca_engine_adapter.hpp.
    var native: NativePresetChangeAction {
        switch self {
        case .ask: .ask
        case .transfer: .transfer
        case .discard: .discard
        case .cancel: .cancel
        }
    }
}

extension NativeSlicerEngine {
    public func selectPreset(choice: PresetChoice, answers: [PresetChangeAction]) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let selection = answers.map(\.native)
            let state = switch choice {
            case .printer(let choice): try NativeBindings.selectPreset(choice: .printer, value: choice.preset.value, answers: selection)
            case .printerModel(let choice): try NativeBindings.selectPreset(choice: .printerModel, value: choice.model, answers: selection)
            case .nozzleDiameter(let choice): try NativeBindings.selectPreset(choice: .nozzleDiameter, value: choice.diameter, answers: selection)
            case .filament(let choice): try NativeBindings.selectPreset(choice: .filament, value: choice.preset.value, answers: selection)
            case .process(let choice): try NativeBindings.selectPreset(choice: .process, value: choice.preset.value, answers: selection)
            case .slotFilament(let choice): try NativeBindings.selectPreset(choice: .slotFilament, value: choice.preset.value, answers: selection)
            case .editFilament(let choice): try NativeBindings.selectPreset(choice: .editFilament, value: String(choice.slot), answers: selection)
            }
            return state.toOutcome()
        }
    }

    public func setupPrinters() async -> SetupPrintersOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.describeSetupPrinters()
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not list the printers")))
            }
            return .success(.init(models: result.models.map { model in
                SetupPrinterModel(
                    vendor: model.vendor,
                    id: model.model,
                    name: model.name,
                    nozzleDiameters: model.nozzleDiameters,
                    defaultMaterials: model.defaultMaterials,
                    cover: model.cover,
                    installedNozzles: model.installedNozzles
                )
            }))
        }
    }

    public func setupFilaments(models: [String]) async -> SetupFilamentsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.describeSetupFilaments(models: models)
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not list the filaments")))
            }
            return .success(.init(filaments: result.filaments.map { filament in
                SetupFilament(
                    name: filament.name,
                    vendor: filament.vendor,
                    type: filament.type,
                    models: filament.models.map { Int($0) },
                    selected: filament.selected
                )
            }))
        }
    }

    public func setupChangesInstallation(models: [String], filaments: [String]) async -> Bool {
        await whenReady({ _ in false }) { () throws(NativeEngineError) in
            try NativeBindings.setupChangesInstallation(models: models, filaments: filaments)
        }
    }

    public func applySetup(models: [String], filaments: [String], keepChanges: Bool) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.applySetup(models: models, filaments: filaments, keepChanges: keepChanges).toOutcome()
        }
    }

    public func applyDefaultSetup() async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.applyDefaultSetup().toOutcome()
        }
    }

    public func transferPresetOptions(kind: PresetKind, from: String, to: String, options: [String]) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.transferPresetOptions(kind: kind.native, from: from, to: to, options: options).toOutcome()
        }
    }

    public func createFilamentOptions(type: String, baseFilament: String) async -> CreateFilamentOptionsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.createFilamentOptions(type: type, baseFilament: baseFilament)
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not list the filaments")))
            }
            return .success(.init(
                vendors: result.vendors,
                types: result.types,
                baseFilaments: result.baseFilaments,
                presets: choices(result.presets),
                copyPresets: choices(result.copyPresets)
            ))
        }
    }
}

/// The printers and presets the check boxes of a filament dialog stand for.
/// The facade pairs them already; Kotlin gets them as two arrays and pairs
/// them up again.
private func choices(_ presets: [NativeFilamentPresetChoice]) -> [FilamentPresetChoice] {
    presets.map { FilamentPresetChoice(printer: $0.printer, preset: $0.preset) }
}

extension NativeSlicerEngine {
    public func createFilament(request: CreateFilamentRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            var native = NativeCreateFilamentRequest()
            native.vendor = request.vendor
            native.customVendor = request.customVendor
            native.type = request.type
            native.serial = request.serial
            native.presets = request.presets.map { choice in
                var native = NativeFilamentPresetChoice()
                native.printer = choice.printer
                native.preset = choice.preset
                return native
            }
            return try NativeBindings.createFilament(request: native, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func createPrinterOptions(request: CreatePrinterRequest) async -> CreatePrinterOptionsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.createPrinterOptions(request: request.toNative())
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not list the printers")))
            }
            return .success(.init(
                vendors: result.vendors,
                models: result.models,
                nozzleDiameters: result.nozzleDiameters,
                existingPrinters: result.existingPrinters,
                presetVendors: result.presetVendors,
                printerPresets: result.printerPresets,
                filamentPresets: result.filamentPresets,
                processPresets: result.processPresets,
                templateAllowed: result.templateAllowed,
                message: result.message
            ))
        }
    }

    public func checkPrinterPage(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.checkPrinterPage(request: request.toNative(), answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func createPrinter(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.createPrinter(request: request.toNative(), answers: answers.nativeAnswers()).toOutcome()
        }
    }
}

private extension CreatePrinterRequest {
    func toNative() -> NativeCreatePrinterRequest {
        var native = NativeCreatePrinterRequest()
        native.createNozzle = createNozzle
        native.customPrinter = customPrinter
        native.vendor = vendor
        native.model = model
        native.existingPrinter = existingPrinter
        native.nozzle = nozzle
        native.customNozzle = customNozzle
        native.customNozzleDiameter = customNozzleDiameter
        native.sizeX = sizeX
        native.sizeY = sizeY
        native.originX = originX
        native.originY = originY
        native.maxPrintHeight = maxPrintHeight
        native.customTexture = customTexture
        native.customModel = customModel
        native.presetVendor = presetVendor
        native.printerPreset = printerPreset
        native.fromTemplate = fromTemplate
        native.filamentPresets = filamentPresets
        native.processPresets = processPresets
        return native
    }
}

extension NativeSlicerEngine {
    public func customFilaments() async -> CustomFilamentsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.customFilaments()
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not list the filaments")))
            }
            return .success(.init(filaments: result.filaments.map { CustomFilament(id: $0.id, name: $0.name) }))
        }
    }

    public func filamentPresets(filamentId: String) async -> FilamentPresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.filamentPresets(filamentId: filamentId).toOutcome()
        }
    }

    public func filamentPresetSources(filamentId: String) async -> FilamentPresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.filamentPresetSources(filamentId: filamentId).toOutcome()
        }
    }
}

private extension NativeFilamentPresetList {
    /// NativeFilamentPresets.toOutcome() of the Kotlin class.
    func toOutcome() -> FilamentPresetsOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not list the presets")))
        }
        return .success(.init(filament: FilamentPresetList(name: name, vendor: vendor, type: type, serial: serial, presets: choices(presets))))
    }
}

extension NativeSlicerEngine {
    public func deleteFilamentPreset(preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.deleteFilamentPreset(presetName: preset, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func deleteFilament(filamentId: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.deleteFilament(filamentId: filamentId, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func addFilamentPreset(filamentId: String, printer: String, preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.addFilamentPreset(filamentId: filamentId, printer: printer, preset: preset, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func addFilament(color: String?) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.addFilament(color: color ?? "").toOutcome()
        }
    }

    public func removeFilament(index: Int) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.removeFilament(index: Int64(index)).toOutcome()
        }
    }

    public func selectFilament(index: Int, name: ProfileId, action: PresetChangeAction) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.selectFilament(index: Int64(index), name: name.value, action: action.native).toOutcome()
        }
    }

    public func finishFilamentEdit() async {
        await whenReady({ _ in }) { () throws(NativeEngineError) in try NativeBindings.finishFilamentEdit() }
    }

    public func takeConfigCorrupted() async -> Bool {
        await whenReady({ _ in false }) { () throws(NativeEngineError) in try NativeBindings.takeConfigCorrupted() }
    }

    public func setFilamentColor(index: Int, color: String) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setFilamentColor(index: Int64(index), color: color).toOutcome()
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

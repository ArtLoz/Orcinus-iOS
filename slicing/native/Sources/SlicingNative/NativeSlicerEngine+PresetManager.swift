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

    public func selectNozzleVolumeType(extruder: Int, volumeType: Int) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.selectNozzleVolumeType(extruder: Int32(extruder), volumeType: Int32(volumeType)).toOutcome()
        }
    }

    public func setExtruderAmsCount(extruder: Int, ams4: Int, ams1: Int) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setExtruderAmsCount(extruder: Int32(extruder), ams4: Int32(ams4), ams1: Int32(ams1)).toOutcome()
        }
    }

    public func resetProjectPresets(kept: LinkedHashMap<PresetKind, [String]>?) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.resetProjectPresets(kept: kept.map(unselectedOptions)).toOutcome()
        }
    }
}

/// The unticked changes of every preset kind (UnselectedOptions in
/// orca_engine_adapter.hpp); Kotlin hands the bridge no kind without one.
private func unselectedOptions(_ unticked: LinkedHashMap<PresetKind, [String]>) -> [NativePresetKind: [String]] {
    var options: [NativePresetKind: [String]] = [:]
    for (kind, ids) in unticked where !ids.isEmpty {
        options[kind.native] = ids
    }
    return options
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
    public func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer]) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let selection = answers.map { answer in
                var native = NativePresetChangeAnswer()
                native.action = answer.action.native
                native.unselected = answer.unticked
                return native
            }
            let (native, value): (NativePresetChoice, String) = switch choice {
            case .printer(let choice): (.printer, choice.preset.value)
            case .printerModel(let choice): (.printerModel, choice.model)
            case .nozzleDiameter(let choice): (.nozzleDiameter, choice.diameter)
            // EXTRUDER_DIAMETERS: the left and right diameters, separated by commas.
            case .extruderDiameters(let choice): (.extruderDiameters, choice.diameters.joined(separator: ","))
            case .filament(let choice): (.filament, choice.preset.value)
            case .process(let choice): (.process, choice.preset.value)
            case .slotFilament(let choice): (.slotFilament, choice.preset.value)
            case .editFilament(let choice): (.editFilament, String(choice.slot))
            }
            return try NativeBindings.selectPreset(choice: native, value: value, answers: selection).toOutcome()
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

    public func applySetup(
        models: [String],
        filaments: [String],
        keepChanges: Bool,
        unticked: LinkedHashMap<PresetKind, [String]>
    ) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.applySetup(
                models: models,
                filaments: filaments,
                keepChanges: keepChanges,
                unselected: unselectedOptions(unticked)
            ).toOutcome()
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

    public func addFilament(color: String?, preset: String?) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.addFilament(color: color ?? "", presetName: preset ?? "").toOutcome()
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

    public func addMixedFilament(mix: MixedFilament) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.addMixedFilament(mix: mix.toNative()).toOutcome()
        }
    }

    public func editMixedFilament(slot: Int, mix: MixedFilament) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.editMixedFilament(slot: Int64(slot), mix: mix.toNative()).toOutcome()
        }
    }

    public func previewMixedFilament(mix: MixedFilament) async -> MixedFilamentPreview? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            let preview = try NativeBindings.previewMixedFilament(mix: mix.toNative())
            if preview.status != .success {
                return nil
            }
            return MixedFilamentPreview(
                color: preview.color,
                ramp: preview.ramp,
                hasUnselected: preview.hasUnselected,
                mismatchedTypes: preview.mismatchedTypes,
                mismatchedSlots: preview.mismatchedSlots.map { $0.map { Int($0) } },
                recommendations: preview.recommendations.map { recommendation in
                    MixedFilamentRecommendation(
                        components: recommendation.components.map { Int($0) },
                        ratios: recommendation.ratios.map { Int($0) },
                        color: recommendation.color,
                        names: recommendation.names
                    )
                }
            )
        }
    }

    public func filamentColorCodes(index: Int) async -> FilamentColorCodesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.filamentColorCodes(filamentIndex: Int64(index))
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not read the official colours")))
            }
            return .success(.init(codes: FilamentColorCodes(
                filamentType: result.filamentType,
                official: result.official,
                currentColors: result.currentColors,
                currentType: FilamentColorType.allCases.getOrNull(Int(result.currentType)) ?? .single,
                codes: result.codes.map { code in
                    FilamentColorCode(
                        code: code.code,
                        colors: code.colors,
                        type: FilamentColorType.allCases.getOrNull(Int(code.type)) ?? .single,
                        names: LinkedHashMap(zip(code.nameLanguages, code.names))
                    )
                },
                currentCode: Int(result.currentCode)
            )))
        }
    }

    public func decomposeColor(slot: Int, target: String, preferredType: String) async -> ColorDecomposition? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            let dialog = try NativeBindings.decomposeColor(slot: Int64(slot), target: target, preferredType: preferredType)
            if dialog.status != .success {
                return nil
            }
            func baseColor(_ base: NativeDecomposeBaseColor) -> DecomposeBaseColor {
                DecomposeBaseColor.allCases.getOrNull(Int(base.rawValue)) ?? DecomposeBaseColor.none
            }
            return ColorDecomposition(
                target: dialog.target,
                colors: dialog.colors,
                names: dialog.names,
                types: dialog.types,
                official: dialog.official,
                source: Int(dialog.source),
                filamentCount: dialog.filamentCount,
                preferredType: dialog.preferredType,
                results: dialog.results.map { result in
                    ColorDecomposeResult(
                        mode: ColorDecomposeMode.allCases.getOrNull(Int(result.mode.rawValue)) ?? .materialList,
                        matchedColor: result.matchedColor,
                        components: result.components.map { component in
                            DecomposeComponent(
                                color: component.color,
                                ratio: Int(component.ratio),
                                filament: Int(component.filament),
                                base: baseColor(component.base)
                            )
                        },
                        newPhysical: result.newPhysical,
                        mix: result.mixable ? result.mix.toMix() : nil,
                        missing: result.missing.map { missing in
                            DecomposeMissingComponent(
                                component: missing.component,
                                color: missing.color,
                                preset: missing.preset,
                                base: baseColor(missing.base),
                                basicType: missing.basicType
                            )
                        }
                    )
                }
            )
        }
    }

    public func standardRecipes(colors: [String], mode: ColorDecomposeMode) async -> [StandardRecipe?]? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            try NativeBindings.standardRecipes(
                colors: colors,
                mode: NativeColorDecomposeMode(rawValue: Int64(mode.ordinal)) ?? .materialList
            ).map { recipe in
                recipe.valid
                    ? StandardRecipe(matchedColor: recipe.matchedColor, colors: recipe.colors, ratios: recipe.ratios.map { Int($0) })
                    : nil
            }
        }
    }

    public func setFilamentColor(index: Int, colors: [String], gradient: Bool) async -> PresetsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setFilamentColor(index: Int64(index), colors: colors, gradient: gradient).toOutcome()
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
                transferDropped: transferDropped,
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
            filamentMultiColors: filamentMultiColors,
            filamentColorTypes: filamentColourTypes,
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
            pelletPrinter: pelletPrinter,
            physicalFilaments: physicalFilaments,
            mixedFilaments: mixedFilaments.map { slot in
                MixedFilamentSlot(slot: slot.slot, mix: slot.mix.toMix(), broken: slot.broken, ramp: slot.ramp)
            },
            imexModes: imexModes.indices.map { index in
                ImexModeChoice(
                    name: imexModes[index],
                    kind: ImexModeKind.allCases.getOrNull(Int(imexModeKinds.getOrNull(index) ?? 0)) ?? .primary
                )
            },
            imexProcessMode: imexProcessMode,
            imexPhysicalExtruderMap: imexPhysicalExtruderMap.map { Int($0) },
            extruderCards: extruderCards.map { card in
                ExtruderCard(
                    extruder: Int(card.extruder),
                    title: card.title,
                    diameters: card.diameters,
                    diameter: card.diameter,
                    flowTypes: card.flowTypes.indices.map { index in
                        NozzleFlowType(value: Int(card.flowTypes[index]), label: card.flowLabels.getOrNull(index) ?? "")
                    },
                    flowType: Int(card.flowType),
                    flowShown: card.flowShown,
                    ams4: Int(card.ams4),
                    ams1: Int(card.ams1)
                )
            }
        )
    }
}

extension MixedFilament {
    func toNative() -> NativeMixedFilament {
        var native = NativeMixedFilament()
        native.components = components.map { Int32($0) }
        native.ratios = ratios.map { Int32($0) }
        native.gradient = gradient
        native.gradientDirection = Int32(gradientDirection)
        native.perPartGradient = perPartGradient
        native.gradientCurve = gradientCurve.map { point in
            var native = NativeGradientPoint()
            native.x = point.x
            native.y = point.y
            native.mIn = point.tangentIn
            native.mOut = point.tangentOut
            return native
        }
        return native
    }
}

extension NativeMixedFilament {
    func toMix() -> MixedFilament {
        MixedFilament(
            components: components.map { Int($0) },
            ratios: ratios.map { Int($0) },
            gradient: gradient,
            gradientDirection: Int(gradientDirection),
            perPartGradient: perPartGradient,
            gradientCurve: gradientCurve.map { GradientPoint(x: $0.x, y: $0.y, tangentIn: $0.mIn, tangentOut: $0.mOut) }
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

import CoreModel
import NativeBridge
import SlicingAPI

// PresetSettingsEditor of the Android version's NativeSlicerEngine.kt, with
// the private mappers only it uses where the Kotlin class has them.
extension NativeSlicerEngine: PresetSettingsEditor {
    public func settingsTab(kind: PresetKind) async -> SettingsTabOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.describeSettingDefinitions(kind: kind.native).toTabOutcome(kind)
        }
    }

    public func settings(
        kind: PresetKind,
        page: String,
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.describeSettings(
                kind: kind.native,
                page: page,
                answers: answers.nativeAnswers(),
                model: nativeModelRequest(model)
            ).toOutcome()
        }
    }

    public func changeSetting(
        kind: PresetKind,
        page: String,
        id: String,
        text: String,
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.changeSetting(
                kind: kind.native,
                page: page,
                id: id,
                text: text,
                answers: answers.nativeAnswers(),
                model: nativeModelRequest(model)
            ).toOutcome()
        }
    }

    public func resetSettings(
        kind: PresetKind,
        page: String,
        ids: [String],
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.resetSettings(
                kind: kind.native,
                page: page,
                ids: ids,
                answers: answers.nativeAnswers(),
                model: nativeModelRequest(model)
            ).toOutcome()
        }
    }

    public func pasteModelSettings(clipboard: ModelSettings, target: ModelSettings, parent: ModelSettings?) async -> ModelSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let answer = try NativeBindings.pasteModelSettings(
                clipboard: nativeSettings(clipboard),
                target: nativeSettings(target),
                part: parent != nil,
                object: nativeSettings(parent ?? ModelSettings())
            )
            if answer.status != .success {
                return .failure(.init(message: answer.message.ifBlank("OrcaSlicer could not paste the settings")))
            }
            return .success(.init(settings: modelSettings(answer.settings)))
        }
    }

    public func defaultLayerConfig(objectSettings: ModelSettings) async -> ModelSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let answer = try NativeBindings.defaultLayerConfig(object: nativeSettings(objectSettings))
            if answer.status != .success {
                return .failure(.init(message: answer.message.ifBlank("OrcaSlicer could not describe a height range")))
            }
            return .success(.init(settings: modelSettings(answer.settings)))
        }
    }

    public func setSettingOverride(
        kind: PresetKind,
        page: String,
        id: String,
        enabled: Bool,
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setSettingOverride(kind: kind.native, page: page, id: id, enabled: enabled, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func setCompatiblePresets(
        kind: PresetKind,
        page: String,
        key: String,
        presets: [String],
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setCompatiblePresets(kind: kind.native, page: page, key: key, presets: presets, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func printerConnection() async -> PrinterConnectionOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.printerConnection().toOutcome()
        }
    }

    public func savePrinterConnection(settings: ModelSettings, name: String) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.savePrinterConnection(settings: nativeSettings(settings), name: name).toOutcome()
        }
    }

    public func importPresets(paths: [String], answers: LinkedHashMap<String, ConfigOverwriteAnswer>) async -> ConfigTransferOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            // What the user answered about every preset the import would
            // replace; native_bridge.cpp keeps the first answer of a preset.
            let given = Dictionary(
                answers.map { ($0.key, NativeConfigOverwriteAnswer(rawValue: Int64($0.value.ordinal)) ?? .no) },
                uniquingKeysWith: { first, _ in first }
            )
            return try NativeBindings.importPresets(paths: paths, answers: given).toOutcome()
        }
    }

    public func configExportOptions(kind: ConfigExportKind) async -> ConfigExportOptionsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.configExportOptions(kind: NativeConfigExportKind(rawValue: Int64(kind.ordinal)) ?? .printerBundle)
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not list the presets")))
            }
            return .success(.init(
                entries: result.entries.map { ConfigExportEntry(name: $0.name, count: Int($0.count)) },
                note: result.note
            ))
        }
    }

    public func exportConfigs(kind: ConfigExportKind, names: [String], directory: String) async -> ConfigTransferOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.exportConfigs(
                kind: NativeConfigExportKind(rawValue: Int64(kind.ordinal)) ?? .printerBundle,
                names: names,
                directory: directory
            ).toOutcome()
        }
    }

    public func presetBundles() async -> PresetBundlesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.presetBundles().toOutcome("OrcaSlicer could not list the preset bundles")
        }
    }

    public func deletePresetBundle(id: String) async -> PresetBundlesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.deletePresetBundle(id: id).toOutcome("Failed to remove bundle.")
        }
    }
}

private extension NativePresetBundles {
    func toOutcome(_ failure: String) -> PresetBundlesOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank(failure)))
        }
        return .success(.init(bundles: bundles.map { bundle in
            PresetBundleInfo(
                id: bundle.id,
                name: bundle.name,
                type: PresetBundleType.allCases.getOrNull(Int(bundle.type.rawValue)) ?? .default,
                version: bundle.version,
                printers: bundle.printers,
                filaments: bundle.filaments,
                processes: bundle.processes,
                updateAvailable: bundle.updateAvailable,
                unauthorized: bundle.unauthorized
            )
        }))
    }
}

extension NativeSlicerEngine {
    public func comparePresets(left: ComparedPresets, right: ComparedPresets, showAll: Bool) async -> PresetComparisonOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.comparePresets(left: left.names(), right: right.names(), showAll: showAll).toComparison()
        }
    }
}

private extension ComparedPresets {
    /// The order the bridge passes the presets of a side in. The facade's
    /// ComparedPresets names them, as native_bridge.cpp's to_compared() reads
    /// them from Kotlin's array: the printer, the process and the filament.
    func names() -> NativeComparedPresets {
        var native = NativeComparedPresets()
        native.printer = printer
        native.print = print
        native.filament = filament
        return native
    }
}

private extension NativePresetComparison {
    /// PresetComparison in orca_engine_adapter.hpp.
    func toComparison() -> PresetComparisonOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not compare the presets")))
        }
        return .success(.init(kinds: kinds.map { compared in
            PresetKindComparison(
                kind: PresetKind.allCases.getOrNull(Int(compared.kind.rawValue)) ?? .print,
                leftPresets: compared.leftPresets.map { $0.toItem() },
                rightPresets: compared.rightPresets.map { $0.toItem() },
                left: compared.left,
                right: compared.right,
                problem: compared.problem,
                changes: compared.changes.map { $0.toChange() },
                edited: compared.edited,
                editedDirty: compared.editedDirty
            )
        }))
    }
}

extension NativeSlicerEngine {
    public func searchCatalog() async -> SearchCatalogOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.searchCatalog().toOutcome()
        }
    }

    public func gcodePlaceholders(kind: PresetKind, key: String) async -> GcodePlaceholdersOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.describeGcodePlaceholders(kind: kind.native, key: key).toOutcome()
        }
    }

    public func gcodePlaceholder(key: String, presets: Bool) async -> GcodePlaceholderInfo {
        await whenReady({ _ in GcodePlaceholderInfo(label: [], type: "", description: [], undefined: true) }) { () throws(NativeEngineError) in
            try NativeBindings.describeGcodePlaceholder(key: key, presets: presets).toInfo()
        }
    }

    public func editCustomGcode(
        kind: PresetKind,
        page: String,
        key: String,
        value: String,
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.editCustomGcode(kind: kind.native, page: page, key: key, value: value, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func setRammingParameters(
        kind: PresetKind,
        page: String,
        parameters: String,
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setRammingParameters(kind: kind.native, page: page, parameters: parameters, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func setImexModes(
        kind: PresetKind,
        page: String,
        names: [String],
        tools: [String],
        gcodes: [String],
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setImexModes(
                kind: kind.native,
                page: page,
                names: names,
                tools: tools,
                gcodes: gcodes,
                answers: answers.nativeAnswers()
            ).toOutcome()
        }
    }

    public func bedShape() async -> BedShapeOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.describeBedShape().toOutcome()
        }
    }

    public func loadBedShape(path: ModelPath) async -> BedShapeOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.loadBedShape(path: path.value).toOutcome()
        }
    }

    public func bedPreview(points: [Point2]) async -> BedPreview {
        // Without the engine's readiness, as the Kotlin class runs it; a C++
        // exception gives the empty preview.
        await thread.perform {
            bedPreviewOf(numbers: (try? NativeBindings.bedPreviewGrid(points: points.flatMap { [$0.x, $0.y] })) ?? [])
        }
    }

    public func setBedShape(shape: BedShape, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setBedShape(
                kind: NativeBedShapeKind(rawValue: Int64(shape.kind.ordinal)) ?? .rectangle,
                sizeX: shape.sizeX,
                sizeY: shape.sizeY,
                originX: shape.originX,
                originY: shape.originY,
                diameter: shape.diameter,
                customPoints: shape.points.flatMap { [$0.x, $0.y] },
                texture: shape.texture,
                model: shape.model,
                answers: answers.nativeAnswers()
            ).toOutcome()
        }
    }

    public func compatiblePresetChoices(kind: PresetKind, key: String) async -> PresetNamesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.compatiblePresetChoices(kind: kind.native, key: key).toOutcome()
        }
    }

    public func setSettingsMode(kind: PresetKind, mode: SettingsMode, model: ModelSettingsRequest) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setSettingsMode(kind: kind.native, mode: mode.native, model: nativeModelRequest(model)).toOutcome()
        }
    }

    public func setSettingsVariant(
        kind: PresetKind,
        page: String,
        variant: Int,
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setSettingsVariant(
                kind: kind.native,
                page: page,
                // native_bridge.cpp's static_cast<int>.
                variant: Int32(truncatingIfNeeded: variant),
                answers: answers.nativeAnswers(),
                model: nativeModelRequest(model)
            ).toOutcome()
        }
    }

    public func extruderSync(kind: PresetKind, page: String) async -> ExtruderSyncOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.extruderSync(kind: kind.native, page: page).toOutcome()
        }
    }

    public func syncExtruders(
        kind: PresetKind,
        page: String,
        copies: [ExtruderCopy],
        answers: LinkedHashMap<String, Bool>
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let selection = copies.map { copy in
                var native = NativeExtruderCopy()
                native.key = copy.key
                native.index = Int32(copy.index)
                return native
            }
            return try NativeBindings.syncExtruders(kind: kind.native, page: page, copies: selection, answers: answers.nativeAnswers()).toOutcome()
        }
    }

    public func settingTooltip(kind: PresetKind, id: String) async -> [OrcaText] {
        await whenReady({ _ in [] }) { () throws(NativeEngineError) in
            try NativeBindings.settingTooltip(kind: kind.native, id: id).map { $0.toText() }
        }
    }

    public func checkPresetName(kind: PresetKind, name: String) async -> PresetNameOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.checkPresetName(kind: kind.native, name: name).toOutcome()
        }
    }

    public func savePreset(
        kind: PresetKind,
        name: String,
        detach: Bool,
        saveToProject: Bool,
        unticked: [String]
    ) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.savePreset(
                kind: kind.native,
                name: name,
                detach: detach,
                saveToProject: saveToProject,
                unselected: unticked
            ).toOutcome()
        }
    }

    public func filamentTemperatureWarning() async -> FilamentTemperatureWarning? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) -> FilamentTemperatureWarning? in
            let warning = try NativeBindings.filamentTemperatureWarning()
            return warning.count == 2 ? FilamentTemperatureWarning(preset: warning[0], text: warning[1]) : nil
        }
    }

    public func suppressFilamentTemperatureWarning(preset: String) async {
        await whenReady({ _ in }) { () throws(NativeEngineError) in try NativeBindings.suppressFilamentTemperatureWarning(preset: preset) }
    }

    public func deletePreset(kind: PresetKind, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.deletePreset(kind: kind.native, answers: answers.nativeAnswers()).toOutcome()
        }
    }
}

/// What a request of an object's or the plate's settings carries, as the bridge
/// takes it: Kotlin passes the keys() and values() of model.settings,
/// model.plate and model.parent, which native_bridge.cpp's to_model_request()
/// puts together.
private func nativeModelRequest(_ model: ModelSettingsRequest) -> NativeModelSettingsRequest {
    var native = NativeModelSettingsRequest()
    native.settings = nativeSettings(model.settings)
    native.plate = nativeSettings(model.plate)
    native.parent = nativeSettings(model.parent)
    return native
}

import CoreConcurrency
import CoreModel
import Foundation
import SlicingAPI
import StorageAPI

/// Plater::load_gcode(): a G-code file opens on its own as a new project in the
/// preview-only mode of G-code (m_only_gcode). The Preview shows its moves, with
/// the time, filament and cost of its own configuration and the presets it
/// names; the project prints on its plate type and goes by the file's name. And
/// PartPlateList::load_gcode_files() of a project of no objects whose plates
/// carry their G-code (m_exported_file): each plate's G-code is its slice
/// result, which Print::export_gcode_from_previous_file() reads for the preview.
/// Either G-code is the plate's to export, send and print.
public final class LoadGcodeUseCase: Sendable {
    private let importModel: ImportModelUseCase
    private let inspector: any PlateInspector
    private let presetManager: any PresetManager
    private let platePresets: PresetsApplier
    private let outputs: GcodeOutputs
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    /// Plater::new_project(false, true) into the preview-only mode; false when the user stayed with the project before.
    private let newProject: @Sendable (PreviewOnly) async -> Bool
    /// The imported G-code copied to where the plate keeps it; false when it could not be.
    private let keepFile: @Sendable (ModelPath, OutputPath) async -> Bool

    public init(
        importModel: ImportModelUseCase,
        inspector: any PlateInspector,
        presetManager: any PresetManager,
        platePresets: @escaping PresetsApplier,
        outputs: @escaping GcodeOutputs,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        applicationScope: AppScope,
        newProject: @escaping @Sendable (PreviewOnly) async -> Bool,
        keepFile: @escaping @Sendable (ModelPath, OutputPath) async -> Bool
    ) {
        self.importModel = importModel
        self.inspector = inspector
        self.presetManager = presetManager
        self.platePresets = platePresets
        self.outputs = outputs
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
        self.newProject = newProject
        self.keepFile = keepFile
    }

    public func callAsFunction(_ reference: ExternalDocumentReference) {
        applicationScope.launch { [self] in await load(reference) }
    }

    /// Plater::load_gcode(filename) of the document [reference], already
    /// copied into app storage as [imported] when the caller read it.
    public func load(_ reference: ExternalDocumentReference, _ imported: ImportedModelFile? = nil) async {
        let opened = repository.state.value.previewOnly
        // m_last_loaded_gcode == filename && m_only_gcode
        if opened?.kind == .gcode && opened?.document == reference { return }
        let file: ImportedModelFile
        if let imported {
            file = imported
        } else {
            switch await importModel(reference) {
            case .success(let outcome):
                file = outcome.model
            case .failure(let outcome):
                notice(Self.errorDialog(outcome.message))
                return
            }
        }
        let name = file.displayName
        if !Self.isGcodeFile(name) { return }
        // BSS: create a new project when load_gcode, force close previous one
        if !(await newProject(PreviewOnly(kind: .gcode, fileName: name, document: reference))) { return }
        repository.update {
            $0.importing = true
            $0.problem = nil
        }
        let before = repository.state.value.profiles
        let gcode = outputs(String(name.dropLast(Self.gcodeExtension.count)))
        let outcome: GcodeLoadOutcome = if await keepFile(file.path, gcode) {
            await process(gcode, plateIndex: 0, plateCount: 1, applyBedType: true)
        } else {
            .failure(GcodeLoadOutcome.Failure(message: "Unable to copy the G-code file \(name)"))
        }
        // on_bed_type_change(): the presets show the G-code's plate type.
        if case .success(let success) = outcome, success.bedTypeChanged { await platePresets(before, presetManager.presets()) }
        repository.update { state in
            // The new project starts on the G-code's plate type, which leaves it clean.
            var loaded = state
            loaded.importing = false
            loaded.project.bedType = state.presets?.bedType ?? state.project.bedType
            switch outcome {
            // show_error()
            case .failure(let failure):
                loaded.plateNotices = state.plateNotices + [Self.errorDialog(failure.message)]
            // The project stays "Untitled" (set_project_filename(DEFAULT_PROJECT_NAME)).
            case .success(let success):
                if !success.valid {
                    loaded.plateNotices = state.plateNotices + [Self.invalidGcode(name)]
                } else {
                    loaded.result = success.toResult(gcode, name)
                    // set_project_filename(filename)
                    loaded.project.name = projectNameOf(name)
                }
            }
            state = loaded
        }
        keepToolpathsOfResults()
    }

    /// PartPlateList::load_gcode_files() of the exported file Plater::load_project()
    /// opened: the G-code of every plate that carries one ([plates], by index),
    /// read with its moves standing on that plate, becomes its slice result; the
    /// preview shows a plate once its G-code is read. [fileName] is the file's
    /// name, which the G-code is offered under.
    public func loadExportedPlates(_ plates: [OutputPath?], _ fileName: String) async {
        do {
            // Kotlin's finally.
            defer { repository.update { $0.importing = false } }
            for (index, gcode) in plates.enumerated() {
                guard let gcode else { continue }
                switch await process(gcode, plateIndex: index, plateCount: plates.count, applyBedType: false) {
                // export_gcode_from_previous_file()'s RuntimeError, a critical error of the
                // background process: show_error() (Plater::priv::on_process_completed()).
                case .failure(let outcome):
                    notice(Self.errorDialog("Failed to process the G-code file \(gcode.value) from previous 3mf\n\(outcome.message)"))
                case .success(let outcome):
                    if outcome.valid {
                        let result = outcome.toResult(gcode, Self.exportedName(fileName, index, plates.count))
                        // The codes on the plate's layers are the ones its G-code was sliced with.
                        repository.update { state in
                            var sliced = result
                            sliced.layerGcodes = state.partPlates().getOrNull(index)?.layerGcodes ?? []
                            state = state.withPlateResult(index, sliced)
                        }
                    }
                }
            }
        }
        keepToolpathsOfResults()
    }

    private func process(_ gcode: OutputPath, plateIndex: Int, plateCount: Int, applyBedType: Bool) async -> GcodeLoadOutcome {
        let toolpaths = sceneFiles.newToolpaths()
        // Kotlin turns an exception of loadGcode() into a Failure; the Swift port throws none.
        return await inspector.loadGcode(
            gcode: gcode, toolpaths: toolpaths, sliceInfo: sceneFiles.sliceInfoOf(toolpaths: toolpaths), plateIndex: plateIndex, plateCount: plateCount,
            applyBedType: applyBedType
        )
    }

    /// Only the toolpaths of the plates' results stay.
    private func keepToolpathsOfResults() {
        sceneFiles.deleteToolpathsExcept(keep: repository.state.value.partPlates().compactMap { $0.result?.toolpaths })
    }

    private func notice(_ dialog: SettingsDialog) { repository.update { $0.plateNotices = $0.plateNotices + [dialog] } }

    private static let gcodeExtension = ".gcode"
    private static let threeMfExtension = ".3mf"

    /// GCODEVIEWER_APP_NAME, which the desktop app writes as it is.
    private static let gcodeviewerAppName = "OrcaSlicer G-code Viewer"

    /// is_gcode_file(): load_gcode() opens a file that ends in ".gcode", and nothing else.
    private static func isGcodeFile(_ name: String) -> Bool { name.lowercased().hasSuffix(gcodeExtension) }

    private static func errorDialog(_ message: String) -> SettingsDialog {
        SettingsDialog(id: "gcode_load_error", icon: .error, title: [], text: [OrcaText(msgid: "%s", args: [message])], question: false, yes: nil, no: nil)
    }

    /// load_gcode()'s message when the preview has no layers to show.
    private static func invalidGcode(_ name: String) -> SettingsDialog {
        SettingsDialog(
            id: "gcode_invalid",
            icon: .warning,
            title: [OrcaText(msgid: "%s", args: ["\(gcodeviewerAppName) - "]), OrcaText(msgid: "Error occurs while loading G-code file")],
            text: [OrcaText(msgid: "The selected file"), OrcaText(msgid: "%s", args: [":\n\(name)\n"]), OrcaText(msgid: "does not contain valid G-code.")],
            question: false,
            yes: nil,
            no: nil
        )
    }

    /// The name a plate's G-code from an exported file is offered under:
    /// the file's without ".3mf" and ".gcode", with the plate's number when
    /// the file has several, as Plater::priv::get_export_gcode_filename()
    /// names a plate's.
    private static func exportedName(_ fileName: String, _ index: Int, _ count: Int) -> String {
        var base = fileName.hasSuffix(threeMfExtension) ? String(fileName.dropLast(threeMfExtension.count)) : fileName
        if base.lowercased().hasSuffix(gcodeExtension) { base = String(base.dropLast(gcodeExtension.count)) }
        return base + (count > 1 ? "_plate_\(index + 1)" : "") + gcodeExtension
    }
}

private extension GcodeLoadOutcome.Success {
    /// The plate's result of a G-code file read for the preview, offered under [name].
    func toResult(_ gcode: OutputPath, _ name: String) -> PlateSliceResult {
        PlateSliceResult(
            // UUID.randomUUID().toString(), which Java writes in lower case.
            jobId: SliceJobId(UUID().uuidString.lowercased()),
            objects: [],
            gcode: gcode,
            statistics: statistics,
            toolpaths: toolpaths,
            sliceInfo: sliceInfo,
            outputName: name,
            settingsIds: settingsIds
        )
    }
}

private extension PlateState {
    /// The state with [result] as the slice result of the plate at [index], the current one or another.
    func withPlateResult(_ index: Int, _ result: PlateSliceResult) -> PlateState {
        var state = self
        if index == currentPlate {
            state.result = result
        } else if plates.indices.contains(index) {
            state.plates[index].result = result
            state.plates[index].basis = nil
        }
        return state
    }
}

extension PlateState {
    /// BackgroundSlicingProcess::apply() in the G-code viewer mode: no change of
    /// the settings resets the G-code of a file the preview shows on its own, nor
    /// the G-code of an exported file's plates.
    var keepsGcode: Bool { previewOnly != nil }
}

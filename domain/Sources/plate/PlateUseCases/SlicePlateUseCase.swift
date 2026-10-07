// Port of :domain PlateUseCases.kt of the Android version, from
// SlicePlateUseCase to the end of the file: the slice of the plate, its
// cancel, the notifications the plate closes, and the helpers the use cases
// of PlateUseCases.kt share (withMesh, replaced, with).

import CoreConcurrency
import CoreModel
import Foundation
import StorageAPI

/// Slices the objects on the plate with the selected profiles into the plate's G-code file.
public final class SlicePlateUseCase: Sendable {
    private let sliceModel: SliceModelUseCase
    private let renderThumbnails: RenderThumbnailsUseCase
    private let outputs: GcodeOutputs
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope
    /// ModelInfo::model_name of the project whose information sits in the directory; "" for none.
    private let projectModelName: @Sendable (ScenePath) async -> String

    public init(
        sliceModel: SliceModelUseCase,
        renderThumbnails: RenderThumbnailsUseCase,
        outputs: @escaping GcodeOutputs,
        sceneFiles: any SceneFiles,
        repository: any PlateRepository,
        applicationScope: AppScope,
        projectModelName: @escaping @Sendable (ScenePath) async -> String = { _ in "" }
    ) {
        self.sliceModel = sliceModel
        self.renderThumbnails = renderThumbnails
        self.outputs = outputs
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
        self.projectModelName = projectModelName
    }

    public func callAsFunction() {
        guard let job = start({ $0.canSlice }) else { return }
        applicationScope.launch { _ = await job() }
    }

    /// "Slice all"'s turn at the current plate: its outcome once it ends; null when it could not start.
    // Also null when the task was cancelled, where Kotlin's job throws CancellationException.
    internal func sliceForAll() async -> SliceOutcome? {
        guard let job = start({ $0.plateSliceable }) else { return nil }
        return await job()
    }

    /// The slice of the current plate when it is [ready] for one, which the returned job runs to its outcome.
    // The job gives nil where Kotlin's throws CancellationException: once the
    // task is cancelled, it stops after the await that was running.
    private func start(_ ready: (PlateState) -> Bool) -> (@Sendable () async -> SliceOutcome?)? {
        let jobId = SliceJobId(UUID().uuidString.lowercased())
        var started: PlateState?
        repository.update { state in
            started = nil
            if !ready(state) || state.profiles == nil { return }
            started = state
            state.slicing = PlateSlicing(jobId: jobId)
            state.problem = nil
        }
        guard let plate = started else { return nil }
        let objects = plate.objects
        guard let profiles = plate.profiles else { return nil }
        let plateSettings = plate.plateSettings
        let layerGcodes = plate.layerGcodes
        // Plater::priv::get_export_gcode_filename(): the plate's name follows the
        // name, or with several plates, its number.
        let plateName = plate.plates.getOrNull(plate.currentPlate)?.name ?? ""
        let calibration = plate.plates.getOrNull(plate.currentPlate)?.calibration
        let paPattern = plate.paPattern
        let plateSuffix = if !plateName.isEmpty {
            "_\(plateName)"
        } else if plate.plates.count > 1 {
            "_plate_\(plate.currentPlate + 1)"
        } else {
            ""
        }
        // Plater::export_gcode(): the project's name once the project has a file.
        let filenameBase = (plate.project.document != nil ? plate.project.name : nil) ?? ""
        let projectInfo = plate.project.info

        return { [self] in
            let toolpaths = sceneFiles.newToolpaths()
            let thumbnails = await renderThumbnails(objects, plate.plate, plate.plateOrigin, plate.presets?.filamentColors ?? [], profiles, toolpaths)
            if Task.isCancelled { return nil }
            // The project's model name is asked first: Swift cannot await within the arguments below.
            var modelName = ""
            if let projectInfo {
                modelName = await projectModelName(projectInfo)
                if Task.isCancelled { return nil }
            }
            let request = SliceRequest(
                jobId: jobId,
                objects: objects.map { $0.placed() },
                output: outputs(objects.outputName() + plateSuffix),
                toolpaths: toolpaths,
                wipeTower: sceneFiles.wipeTowerMeshOf(toolpaths: toolpaths),
                sliceInfo: sceneFiles.sliceInfoOf(toolpaths: toolpaths),
                printerProfile: profiles.printer,
                filamentProfile: profiles.filament,
                filamentProfiles: profiles.allFilaments,
                processProfile: profiles.process,
                plateSettings: plateSettings,
                thumbnails: thumbnails,
                layerGcodes: layerGcodes,
                calibration: calibration,
                paPattern: paPattern,
                naming: SliceOutputNaming(filenameBase: filenameBase, plateName: plateName, modelName: modelName)
            )
            let outcome = await sliceModel(request) { [repository] progress in
                repository.update { state in
                    state = state.withJob(jobId) { job in
                        var job = job
                        job.progress = progress
                        return job
                    }
                }
            }
            // Kotlin's catch of CancellationException: the job ends without an outcome.
            if Task.isCancelled {
                repository.update { state in state = state.withJob(jobId) { _ in nil } }
                return nil
            }
            // Plater::_calib_pa_pattern_gen_gcode(): the plate keeps the codes the PA pattern gave it.
            let patternGcodes: [LayerGcode]? = if case .success(let success) = outcome { success.patternGcodes } else { nil }
            let sliced = patternGcodes ?? layerGcodes
            repository.update { state in
                // Kotlin's `sliced !== layerGcodes`: the PA pattern gave the codes.
                var kept = state
                if patternGcodes != nil && state.slicing?.jobId == outcome.jobId { kept.layerGcodes = sliced }
                state = kept.withOutcome(objects, sliced, outcome)
            }
            // Only the toolpaths of the plates' results stay; a failed or replaced job leaves none.
            sceneFiles.deleteToolpathsExcept(keep: repository.state.value.partPlates().compactMap { $0.result?.toolpaths })
            return outcome
        }
    }

    /// show_error() of a critical error: its message alone.
    fileprivate static func criticalError(_ message: String) -> SettingsDialog {
        SettingsDialog(
            id: "slicing_error",
            icon: .error,
            title: [],
            text: [OrcaText(msgid: "%s", args: [message])],
            question: false,
            yes: nil,
            no: nil
        )
    }
}

// SlicePlateUseCase's private member extensions.
fileprivate extension Array where Element == PlateObject {
    /// PrintBase::update_object_placeholders(): the G-code is named after the
    /// file of the first object the plate prints (input_filename_base).
    func outputName() -> String {
        guard let named = first(where: { object in object.instances.contains { $0.inspection.fit == .inside } }) else {
            preconditionFailure("Collection contains no element matching the predicate.")
        }
        switch named {
        case .importedModel(let named):
            // Kotlin's substringBeforeLast('.').
            return named.inputName.lastIndex(of: ".").map { String(named.inputName[..<$0]) } ?? named.inputName
        case .calibrationCube:
            return calibrationCube
        }
    }
}

fileprivate extension PlateState {
    func withOutcome(_ objects: [PlateObject], _ sliced: [LayerGcode], _ outcome: SliceOutcome) -> PlateState {
        if slicing?.jobId != outcome.jobId { return self } // a newer job replaced this one
        var state = self
        switch outcome {
        case .success(let outcome):
            state.slicing = nil
            state.slicesCompleted = slicesCompleted + 1
            state.result = PlateSliceResult(
                jobId: outcome.jobId,
                objects: objects,
                gcode: outcome.gcodePath,
                statistics: outcome.statistics,
                toolpaths: outcome.toolpaths,
                wipeTower: outcome.wipeTower,
                sliceInfo: outcome.sliceInfo,
                layerGcodes: sliced,
                layerGcodeRules: outcome.layerGcodeRules,
                outputName: outcome.outputName,
                outputNameError: outcome.outputNameError,
                notices: outcome.notices,
                printReady: outcome.printReady,
                postProcessSkipped: outcome.postProcessSkipped,
                primeTowerOutside: outcome.primeTowerOutside,
                addLineNumber: outcome.addLineNumber
            )
            // IMSlider::SetTicksValues(): the codes this print does not allow go.
            state.layerGcodes = layerGcodes.allowedBy(outcome.layerGcodeRules, sliderSpiralVase)
            state.sliderSpiralVase = outcome.layerGcodeRules.spiralVase

        // Plater::priv::on_process_completed(): a SlicingError becomes a notification
        // with "Jump to" the objects it names, a critical error show_error()'s
        // message box; the engine's crash is the app's own.
        case .failure(let outcome):
            switch outcome.code {
            case .slicingError:
                state.slicing = nil
                state.problem = PlateProblem(
                    kind: .slicingError,
                    detail: outcome.message,
                    objects: outcome.objectIndices.compactMap { objects.getOrNull($0)?.mesh }
                )
            case .engineCrashed:
                state.slicing = nil
                state.problem = PlateProblem(kind: .engineCrashed, detail: outcome.message)
            default:
                state.slicing = nil
                state.plateNotices = plateNotices + [SlicePlateUseCase.criticalError(outcome.message)]
            }

        // NotificationManager::set_slicing_progress_canceled(_u8L("Slicing Canceled"))
        case .cancelled:
            state.slicing = nil
            state.slicesCancelled = slicesCancelled + 1
        }
        return state
    }
}

public final class CancelPlateSlicingUseCase: Sendable {
    private let cancelSlice: CancelSliceUseCase
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(cancelSlice: CancelSliceUseCase, repository: any PlateRepository, applicationScope: AppScope) {
        self.cancelSlice = cancelSlice
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func callAsFunction() {
        guard let jobId = repository.state.value.slicing?.jobId else { return }
        applicationScope.launch { [self] in
            let cancelled = await cancelSlice(jobId)
            // Kotlin's job would have stopped at the cancelled call.
            if Task.isCancelled { return }
            if cancelled {
                repository.update { state in
                    state = state.withJob(jobId) { job in
                        var job = job
                        job.cancelling = true
                        return job
                    }
                }
            }
        }
    }
}

public final class DismissPlateProblemUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction() {
        repository.update { $0.problem = nil }
    }

    /// The close button of the advice to arrange a plate printed by object (BBLSeqPrintInfo).
    public func seqPrintInfo() {
        repository.update { state in if state.seqPrintInfo { state.seqPrintInfo = false } }
    }

    /// The export's notification closes, by its button or after its time.
    public func exportFinished() {
        repository.update { state in if state.exportFinished != nil { state.exportFinished = nil } }
    }

    /// A notice the 3D view shows as a notification (SettingsDialog.notificationLevel) closes, by its button or after its time.
    public func notice(_ notice: SettingsDialog) {
        // Kotlin's `plateNotices - notice` takes out its first occurrence.
        repository.update { state in
            if let index = state.plateNotices.firstIndex(of: notice) { state.plateNotices.remove(at: index) }
        }
    }

    /// The close button of the advice to simplify the object of [mesh].
    public func simplifySuggestion(_ mesh: ScenePath) {
        repository.update { state in
            if let index = state.simplifySuggestions.firstIndex(of: mesh) { state.simplifySuggestions.remove(at: index) }
        }
    }

    /// "Configuration can update now." closes: by its "Detail.", which opens
    /// MsgUpdateConfig ([detail]), or by its close button.
    public func profileUpdates(_ detail: Bool) {
        repository.update { state in
            guard var updates = state.profileUpdates else { return }
            updates.notified = false
            updates.confirming = detail
            state.profileUpdates = updates
        }
    }

    /// The close button of "Configuration package: ... updated to ...".
    public func profileUpdateInstalled(_ update: ProfileUpdate) {
        repository.update { state in
            if let index = state.profileUpdatesInstalled.firstIndex(of: update) { state.profileUpdatesInstalled.remove(at: index) }
        }
    }

    /// "Arranging..." of the job numbered [job] closes, by its close button or after its time.
    public func arrangeOngoing(_ job: Int64) {
        repository.update { state in if state.arrangeOngoing == job { state.arrangeOngoing = nil } }
    }

    /// The close button of the warning of the object without area at [index] among them.
    public func zeroSizeObject(_ index: Int) {
        repository.update { state in
            if !state.zeroSizeObjects.indices.contains(index) { return }
            state.zeroSizeObjects.remove(at: index)
        }
    }
}

extension PlateState {
    /// Changes the running job when it is still [jobId]; a null result ends it.
    internal func withJob(_ jobId: SliceJobId, _ change: (PlateSlicing) -> PlateSlicing?) -> PlateState {
        guard let job = slicing, job.jobId == jobId else { return self }
        var state = self
        state.slicing = change(job)
        return state
    }
}

extension Array where Element == PlateObject {
    internal func withMesh(_ mesh: ScenePath) -> PlateObject? { first { $0.mesh == mesh } }

    /// The list with [plateObject] in place of the object with its mesh file.
    internal func replaced(_ plateObject: PlateObject) -> [PlateObject] {
        map { $0.mesh == plateObject.mesh ? plateObject : $0 }
    }
}

extension PlateObject {
    /// The object with one of its copies placed anew, and whether it is still being placed.
    internal func with(_ index: Int, _ inspection: ModelInspection, placing: Bool) -> PlateObject {
        guard var copy = instances.getOrNull(index) else { return self }
        copy.inspection = inspection
        copy.placing = placing
        return withInstance(index, copy)
    }
}

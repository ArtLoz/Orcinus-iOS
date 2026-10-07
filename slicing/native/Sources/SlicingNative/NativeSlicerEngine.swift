import CoreModel
import Foundation
import NativeBridge
import SlicingAPI

/// OrcaSlicer's engine through the facade the app shares with the Android
/// version (orca_engine_adapter), as the Android version's NativeSlicerEngine:
/// it turns the ports' requests into NativeBindings calls and their answers
/// into the app's model.
///
/// Every engine call runs on one `EngineThread`, in the order it was made.
/// Cancellation does not queue: the facade's cancel() is safe from any thread.
public actor NativeSlicerEngine: SlicerEngine, PresetManager {
    /// What the facade reports as the slice's percentage when the G-code
    /// export begins; the Android version's GCODE_EXPORT_PERCENT.
    private static let gcodeExportPercent = 80

    private let directories: EngineDirectories
    private let thread = EngineThread()
    private var started: EngineStatus?

    public init(directories: EngineDirectories) {
        self.directories = directories
    }

    public func status() async -> EngineStatus {
        if let started {
            return started
        }
        let directories = directories
        // The facade starts the engine once per process; a second call returns the first answer.
        let status = await thread.perform {
            let error = NativeBindings.initialize(
                dataDir: Self.fileSystemPath(directories.data),
                resourcesDir: Self.fileSystemPath(directories.resources),
                temporaryDir: Self.fileSystemPath(directories.temporary)
            )
            return EngineStatus(version: EngineVersion(NativeBindings.engineVersion()), ready: error == nil, message: error)
        }
        started = status
        return status
    }

    public func slice(_ request: SliceRequest, progress: @escaping @Sendable (SliceProgress) -> Void) async -> SliceOutcome {
        let engine = await status()
        guard engine.ready else {
            return Self.failure(request, .engineUnavailable, engine.message ?? "OrcaSlicer engine is not ready", recoverable: false)
        }
        progress(SliceProgress(jobId: request.jobId, fraction: 0, stage: .preparing))
        let cancellation = CancellationFlag()
        return await withTaskCancellationHandler {
            await thread.perform {
                // The facade cancels only the running job; one still queued stops here.
                if cancellation.isSet {
                    return .cancelled(request.jobId)
                }
                let result = NativeBindings.slice(
                    jobId: request.jobId.value,
                    plate: request.objects.map(Self.nativeObject),
                    outputPath: request.output.value,
                    toolpathsPath: request.toolpaths?.value,
                    printerProfile: request.printerProfile.value,
                    filamentProfile: request.filamentProfile.value,
                    filamentProfiles: request.filamentProfiles.map(\.value),
                    processProfile: request.processProfile.value,
                    progressListener: { percent, message in progress(Self.progress(request.jobId, percent, message)) }
                )
                return Self.outcome(request, result)
            }
        } onCancel: {
            cancellation.set()
            _ = NativeBindings.cancel(jobId: request.jobId.value)
        }
    }

    public func cancel(_ jobId: SliceJobId) async -> Bool {
        NativeBindings.cancel(jobId: jobId.value)
    }

    public func presets() async -> PresetsOutcome {
        let engine = await status()
        guard engine.ready else {
            return .failure(message: engine.message ?? "OrcaSlicer engine is not ready")
        }
        return await thread.perform { Self.presetsOutcome(NativeBindings.describePresets()) }
    }

    public func applyDefaultSetup() async -> PresetsOutcome {
        let engine = await status()
        guard engine.ready else {
            return .failure(message: engine.message ?? "OrcaSlicer engine is not ready")
        }
        return await thread.perform { Self.presetsOutcome(NativeBindings.applyDefaultSetup()) }
    }

    private static func nativeObject(_ object: PlacedModel) -> NativePlateObject {
        switch object.model {
        case .localFile(let path): NativePlateObject(modelPath: path.value)
        case .builtIn(.calibrationCube20Mm): NativePlateObject(modelPath: "")
        }
    }

    private static func progress(_ jobId: SliceJobId, _ percent: Int, _ message: String) -> SliceProgress {
        let clamped = min(max(percent, 0), 100)
        let stage: SliceStage = switch clamped {
        case 100...: .completed
        case gcodeExportPercent...: .generatingGcode
        default: .slicing
        }
        return SliceProgress(jobId: jobId, fraction: Float(clamped) / 100, stage: stage, detail: message.isEmpty ? nil : message)
    }

    private static func outcome(_ request: SliceRequest, _ result: NativeSliceResult) -> SliceOutcome {
        switch result.status {
        case .success:
            .success(.init(
                jobId: request.jobId,
                gcodePath: request.output,
                statistics: SliceStatistics(
                    layerCount: result.layerCount,
                    estimatedPrintTimeSeconds: result.estimatedPrintTimeSeconds,
                    filamentMillimeters: Double(result.filamentMicrometers) / 1_000,
                    cost: result.totalCost,
                    stealthPrintTimeSeconds: result.stealthPrintTimeSeconds
                ),
                toolpaths: result.toolpathsWritten ? request.toolpaths : nil,
                outputName: result.outputName,
                outputNameError: result.outputNameError,
                printReady: result.printReady
            ))
        case .cancelled: .cancelled(request.jobId)
        case .busy: failure(request, .engineBusy, result.message, recoverable: true)
        case .outputWriteFailed: failure(request, .outputWriteFailed, result.message, recoverable: true)
        case .profileNotFound: failure(request, .profileNotFound, result.message, recoverable: true)
        case .modelReadFailed: failure(request, .modelReadFailed, result.message, recoverable: true)
        case .invalidPrint: failure(request, .invalidPrint, result.message, recoverable: true)
        case .engineNotReady: failure(request, .engineUnavailable, result.message, recoverable: false)
        case .slicingError:
            failure(request, .slicingError, result.message, recoverable: true, objectIndices: result.errorObjects)
        case .slicingFailed: failure(request, .slicingFailed, result.message, recoverable: false)
        }
    }

    private static func failure(
        _ request: SliceRequest,
        _ code: SliceFailureCode,
        _ message: String,
        recoverable: Bool,
        objectIndices: [Int] = []
    ) -> SliceOutcome {
        .failure(.init(jobId: request.jobId, code: code, message: message, recoverable: recoverable, objectIndices: objectIndices))
    }

    private static func presetsOutcome(_ state: NativePresetState) -> PresetsOutcome {
        guard state.status == .success else {
            return .failure(message: state.message)
        }
        return .success(Presets(
            selection: SlicingProfileSelection(
                printer: ProfileId(state.printer),
                filament: ProfileId(state.filament),
                process: ProfileId(state.process),
                filaments: state.filaments.map(ProfileId.init)
            ),
            setupRequired: state.setupRequired
        ))
    }

    /// The path of a file URL as the engine takes it, without a trailing slash.
    private static func fileSystemPath(_ url: URL) -> String {
        url.withUnsafeFileSystemRepresentation { String(cString: $0!) }
    }
}

/// Set when the task waiting for a job is cancelled, which a job still queued
/// behind another sees as it starts.
final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isSet: Bool {
        lock.withLock { cancelled }
    }

    func set() {
        lock.withLock { cancelled = true }
    }
}

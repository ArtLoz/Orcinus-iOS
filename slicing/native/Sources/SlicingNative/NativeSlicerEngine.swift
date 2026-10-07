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
/// A C++ exception that escaped the facade becomes a failure of its request,
/// as a remote exception does in the Android version's RemoteSlicerEngine.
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
        let status = await thread.perform { Self.start(directories) }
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
                do throws(NativeEngineError) {
                    let result = try NativeBindings.slice(
                        jobId: request.jobId.value,
                        objects: request.objects.map(Self.nativeObject),
                        outputPath: request.output.value,
                        toolpathsPath: request.toolpaths?.value ?? "",
                        profiles: Self.nativeProfiles(request),
                        plateSettings: NativeModelSettings(),
                        onProgress: { percent, message in progress(Self.progress(request.jobId, Int(percent), message)) }
                    )
                    return Self.outcome(request, result)
                } catch {
                    return Self.failure(request, .slicingFailed, error.message, recoverable: false)
                }
            }
        } onCancel: {
            cancellation.set()
            _ = try? NativeBindings.cancel(jobId: request.jobId.value)
        }
    }

    public func cancel(_ jobId: SliceJobId) async -> Bool {
        (try? NativeBindings.cancel(jobId: jobId.value)) ?? false
    }

    public func presets() async -> PresetsOutcome {
        let engine = await status()
        guard engine.ready else {
            return .failure(message: engine.message ?? "OrcaSlicer engine is not ready")
        }
        return await thread.perform { Self.presetsOutcome { () throws(NativeEngineError) in try NativeBindings.describePresets() } }
    }

    public func applyDefaultSetup() async -> PresetsOutcome {
        let engine = await status()
        guard engine.ready else {
            return .failure(message: engine.message ?? "OrcaSlicer engine is not ready")
        }
        return await thread.perform { Self.presetsOutcome { () throws(NativeEngineError) in try NativeBindings.applyDefaultSetup() } }
    }

    private static func start(_ directories: EngineDirectories) -> EngineStatus {
        let version = EngineVersion((try? NativeBindings.engineVersion()) ?? "")
        var native = NativeEngineDirectories()
        native.dataDir = fileSystemPath(directories.data)
        native.resourcesDir = fileSystemPath(directories.resources)
        native.temporaryDir = fileSystemPath(directories.temporary)
        do throws(NativeEngineError) {
            let initialization = try NativeBindings.initialize(directories: native)
            return EngineStatus(version: version, ready: initialization.ready, message: initialization.ready ? nil : initialization.message)
        } catch {
            return EngineStatus(version: version, ready: false, message: error.message)
        }
    }

    private static func nativeObject(_ object: PlacedModel) -> NativePlateObject {
        var native = NativePlateObject()
        switch object.model {
        case .localFile(let path): native.modelPath = path.value
        // An empty path is the engine's built-in 20 mm calibration cube.
        case .builtIn(.calibrationCube20Mm): native.modelPath = ""
        }
        return native
    }

    private static func nativeProfiles(_ request: SliceRequest) -> NativeProfileSelection {
        var profiles = NativeProfileSelection()
        profiles.printer = request.printerProfile.value
        profiles.filament = request.filamentProfile.value
        profiles.process = request.processProfile.value
        profiles.filaments = request.filamentProfiles.map(\.value)
        return profiles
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
                    layerCount: Int(result.layerCount),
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
            failure(request, .slicingError, result.message, recoverable: true, objectIndices: result.errorObjects.map(Int.init))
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

    private static func presetsOutcome(_ call: () throws(NativeEngineError) -> NativePresetState) -> PresetsOutcome {
        let state: NativePresetState
        do throws(NativeEngineError) {
            state = try call()
        } catch {
            return .failure(message: error.message)
        }
        guard state.status == .success else {
            return .failure(message: state.message)
        }
        return .success(Presets(
            selection: SlicingProfileSelection(
                printer: ProfileId(state.selection.printer),
                filament: ProfileId(state.selection.filament),
                process: ProfileId(state.selection.process),
                filaments: state.selection.filaments.map(ProfileId.init)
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

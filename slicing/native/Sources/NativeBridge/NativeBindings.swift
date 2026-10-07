internal import CxxStdlib
import Foundation
internal import OrcaEngine

/// The facade's calls with Swift values, as the Android version's
/// NativeBindings.kt with its JNI bridge: the only Swift that sees C++. The
/// values it returns mirror the facade's structures (the Android version's
/// Native* classes); SlicingNative turns them into the app's model.
public enum NativeBindings {
    public static func engineVersion() -> String {
        String(orcinus.orca.engine_version())
    }

    /// Starts the engine once per process; nil when it is ready, otherwise why not.
    public static func initialize(dataDir: String, resourcesDir: String, temporaryDir: String) -> String? {
        var directories = orcinus.orca.EngineDirectories()
        directories.data_dir = std.string(dataDir)
        directories.resources_dir = std.string(resourcesDir)
        directories.temporary_dir = std.string(temporaryDir)
        let result = orcinus.orca.initialize(directories)
        return result.ready ? nil : String(result.message)
    }

    /// True only when `jobId` is the active job and cancellation was requested. Safe from any thread.
    public static func cancel(jobId: String) -> Bool {
        orcinus.orca.cancel(std.string(jobId))
    }

    public static func describePresets() -> NativePresetState {
        NativePresetState(orcinus.orca.describe_presets())
    }

    public static func applyDefaultSetup() -> NativePresetState {
        NativePresetState(orcinus.orca.apply_default_setup())
    }

    public static func slice(
        jobId: String,
        plate: [NativePlateObject],
        outputPath: String,
        toolpathsPath: String?,
        printerProfile: String,
        filamentProfile: String,
        filamentProfiles: [String],
        processProfile: String,
        progressListener: @escaping @Sendable (_ percent: Int, _ message: String) -> Void
    ) -> NativeSliceResult {
        var objects = orcinus.bridge.PlateObjects()
        for object in plate {
            var native = orcinus.orca.PlateObject()
            native.model_path = std.string(object.modelPath)
            objects.push_back(native)
        }
        var profiles = orcinus.orca.ProfileSelection()
        profiles.printer = std.string(printerProfile)
        profiles.filament = std.string(filamentProfile)
        profiles.process = std.string(processProfile)
        for filament in filamentProfiles {
            profiles.filaments.push_back(std.string(filament))
        }

        // A C function and its context carry the progress: a std::function made
        // from a Swift closure crashes (engine/bridge/orcinus_bridge.hpp).
        let listener = Unmanaged.passRetained(ProgressListener(progressListener))
        defer { listener.release() }
        let result = orcinus.bridge.slice(
            std.string(jobId),
            objects,
            std.string(outputPath),
            std.string(toolpathsPath ?? ""),
            profiles,
            orcinus.orca.ModelSettings(),
            { context, percent, message in
                Unmanaged<ProgressListener>.fromOpaque(context!).takeUnretainedValue()
                    .call(Int(percent), message.map { String(cString: $0) } ?? "")
            },
            listener.toOpaque()
        )
        return NativeSliceResult(result)
    }
}

private final class ProgressListener {
    let call: @Sendable (Int, String) -> Void

    init(_ call: @escaping @Sendable (Int, String) -> Void) {
        self.call = call
    }
}

/// An object of the plate as the facade loads it (orca::PlateObject).
public struct NativePlateObject: Sendable {
    /// The model file; empty for the engine's built-in 20 mm calibration cube.
    public let modelPath: String

    public init(modelPath: String) {
        self.modelPath = modelPath
    }
}

/// orca::SceneStatus.
public enum NativeSceneStatus: Sendable {
    case success
    case engineNotReady
    case profileNotFound
    case modelReadFailed
    case writeFailed
}

/// orca::PresetState, the part the app uses so far.
public struct NativePresetState: Sendable {
    public let status: NativeSceneStatus
    public let message: String
    public let setupRequired: Bool
    public let printer: String
    public let filament: String
    public let process: String
    public let filaments: [String]

    init(_ state: orcinus.orca.PresetState) {
        status = switch state.status {
        case .success: .success
        case .engine_not_ready: .engineNotReady
        case .profile_not_found: .profileNotFound
        case .model_read_failed: .modelReadFailed
        default: .writeFailed
        }
        message = String(state.message)
        setupRequired = state.setup_required
        printer = String(state.selection.printer)
        filament = String(state.selection.filament)
        process = String(state.selection.process)
        filaments = state.selection.filaments.map { String($0) }
    }
}

/// orca::SliceStatus.
public enum NativeSliceStatus: Sendable {
    case success
    case cancelled
    case busy
    case outputWriteFailed
    case slicingFailed
    case profileNotFound
    case modelReadFailed
    case engineNotReady
    case invalidPrint
    case slicingError
}

/// orca::SliceResult, the part the app uses so far.
public struct NativeSliceResult: Sendable {
    public let status: NativeSliceStatus
    public let message: String
    public let layerCount: Int
    public let estimatedPrintTimeSeconds: Int64
    public let stealthPrintTimeSeconds: Int64
    public let filamentMicrometers: Int64
    public let totalCost: Double
    public let toolpathsWritten: Bool
    public let outputName: String
    public let outputNameError: String
    public let printReady: Bool
    public let errorObjects: [Int]

    init(_ result: orcinus.orca.SliceResult) {
        status = switch result.status {
        case .success: .success
        case .cancelled: .cancelled
        case .busy: .busy
        case .output_write_failed: .outputWriteFailed
        case .profile_not_found: .profileNotFound
        case .model_read_failed: .modelReadFailed
        case .engine_not_ready: .engineNotReady
        case .invalid_print: .invalidPrint
        case .slicing_error: .slicingError
        default: .slicingFailed
        }
        message = String(result.message)
        layerCount = Int(result.layer_count)
        estimatedPrintTimeSeconds = result.estimated_print_time_seconds
        stealthPrintTimeSeconds = result.stealth_print_time_seconds
        filamentMicrometers = result.filament_micrometers
        totalCost = result.total_cost
        toolpathsWritten = result.toolpaths_written
        outputName = String(result.output_name)
        outputNameError = String(result.output_name_error)
        printReady = result.print_ready
        errorObjects = result.error_objects.map { Int($0) }
    }
}

// Port of the Android version's :core:model SlicingModels.kt: the engine's
// status, a slice request with its progress and outcome, and the profiles it
// slices with. Only the part the app uses so far is ported; the rest of a type
// comes with the feature that needs it, under the same names.

import Foundation

/// The engine's own version, such as "orca-upstream/2.4.2 bridge/1.0".
public struct EngineVersion: Hashable, Sendable {
    public let value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct EngineStatus: Hashable, Sendable {
    public let version: EngineVersion
    public let ready: Bool
    /// Why the engine is not ready; nil when it is.
    public let message: String?

    public init(version: EngineVersion, ready: Bool, message: String? = nil) {
        self.version = version
        self.ready = ready
        self.message = message
    }
}

public struct SliceJobId: Hashable, Sendable {
    public let value: String

    public init(_ value: String) {
        precondition(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Slice job id must not be blank")
        self.value = value
    }
}

public struct ModelPath: Hashable, Sendable {
    public let value: String

    public init(_ value: String) {
        self.value = value
    }
}

/// Where the engine writes the G-code of a slice.
public struct OutputPath: Hashable, Sendable {
    public let value: String

    public init(_ value: String) {
        self.value = value
    }
}

/// A file the engine writes for the 3D view: a mesh, the toolpaths of a slice.
public struct ScenePath: Hashable, Sendable {
    public let value: String

    public init(_ value: String) {
        self.value = value
    }
}

/// A preset by its name, as OrcaSlicer's preset bundle knows it.
public struct ProfileId: Hashable, Sendable {
    public let value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct SlicingProfileSelection: Hashable, Sendable {
    public let printer: ProfileId
    /// The first filament, which an object prints with unless it says otherwise.
    public let filament: ProfileId
    public let process: ProfileId
    /// PresetBundle::filament_presets: every filament of the plate, in the
    /// order the sidebar lists them. Empty means the one `filament` names.
    public let filaments: [ProfileId]

    public init(printer: ProfileId, filament: ProfileId, process: ProfileId, filaments: [ProfileId] = []) {
        self.printer = printer
        self.filament = filament
        self.process = process
        self.filaments = filaments
    }

    /// The filaments of the plate, always at least one.
    public var allFilaments: [ProfileId] {
        filaments.isEmpty ? [filament] : filaments
    }
}

public enum BuiltInModel: Hashable, Sendable {
    case calibrationCube20Mm
}

public enum ModelSource: Hashable, Sendable {
    case localFile(ModelPath)
    case builtIn(BuiltInModel)
}

/// An object on the plate as the engine loads it. Without copies the engine
/// places it as the desktop app places an object added to the plate.
/// (PlacedModel's mesh, instances, settings, parts and height ranges come with
/// the plate.)
public struct PlacedModel: Hashable, Sendable {
    public let model: ModelSource

    public init(model: ModelSource) {
        self.model = model
    }
}

public struct SliceRequest: Hashable, Sendable {
    public let jobId: SliceJobId
    /// The objects on the plate; those entirely off it are not printed.
    public let objects: [PlacedModel]
    public let output: OutputPath
    /// Where the engine also writes the G-code's toolpaths for the preview; nil writes none.
    public let toolpaths: ScenePath?
    public let printerProfile: ProfileId
    public let filamentProfile: ProfileId
    /// Every filament of the plate; empty prints with `filamentProfile` alone.
    public let filamentProfiles: [ProfileId]
    public let processProfile: ProfileId

    public init(
        jobId: SliceJobId,
        objects: [PlacedModel],
        output: OutputPath,
        toolpaths: ScenePath? = nil,
        printerProfile: ProfileId,
        filamentProfile: ProfileId,
        filamentProfiles: [ProfileId] = [],
        processProfile: ProfileId
    ) {
        self.jobId = jobId
        self.objects = objects
        self.output = output
        self.toolpaths = toolpaths
        self.printerProfile = printerProfile
        self.filamentProfile = filamentProfile
        self.filamentProfiles = filamentProfiles
        self.processProfile = processProfile
    }
}

public enum SliceStage: Hashable, Sendable {
    case preparing
    case loadingModel
    case applyingProfiles
    case slicing
    case generatingGcode
    case writingOutput
    case completed
}

public struct SliceProgress: Hashable, Sendable {
    public let jobId: SliceJobId
    public let fraction: Float
    public let stage: SliceStage
    public let detail: String?

    public init(jobId: SliceJobId, fraction: Float, stage: SliceStage, detail: String? = nil) {
        precondition((0...1).contains(fraction), "Progress fraction must be between 0 and 1")
        self.jobId = jobId
        self.fraction = fraction
        self.stage = stage
        self.detail = detail
    }
}

public struct SliceStatistics: Hashable, Sendable {
    public let layerCount: Int
    public let estimatedPrintTimeSeconds: Int64
    public let filamentMillimeters: Double
    /// PrintStatistics::total_cost.
    public let cost: Double
    /// The print's time in the stealth mode; 0 for a printer without it.
    public let stealthPrintTimeSeconds: Int64

    public init(
        layerCount: Int,
        estimatedPrintTimeSeconds: Int64,
        filamentMillimeters: Double,
        cost: Double = 0,
        stealthPrintTimeSeconds: Int64 = 0
    ) {
        precondition(layerCount >= 0, "Layer count must not be negative")
        precondition(estimatedPrintTimeSeconds >= 0, "Print time must not be negative")
        precondition(filamentMillimeters >= 0, "Filament length must not be negative")
        self.layerCount = layerCount
        self.estimatedPrintTimeSeconds = estimatedPrintTimeSeconds
        self.filamentMillimeters = filamentMillimeters
        self.cost = cost
        self.stealthPrintTimeSeconds = stealthPrintTimeSeconds
    }
}

public enum SliceFailureCode: Hashable, Sendable {
    case invalidRequest
    case engineBusy
    case engineUnavailable
    case modelReadFailed
    case profileNotFound
    /// The print failed Orca's validation, for example an object outside the bed.
    case invalidPrint
    case outputWriteFailed
    case slicingFailed
    /// The engine terminated during the job. On iOS the engine runs in the
    /// app's own process, so this never reaches the app; it stays for the
    /// contract the Android version shares.
    case engineCrashed
    /// Slic3r::SlicingError: the slice stopped at what it cannot print, which
    /// the notification center shows; every other failure is a critical error.
    case slicingError
}

public enum SliceOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)
    case cancelled(SliceJobId)

    public struct Success: Hashable, Sendable {
        public let jobId: SliceJobId
        public let gcodePath: OutputPath
        public let statistics: SliceStatistics
        /// The requested toolpaths file, or nil when none was written.
        public let toolpaths: ScenePath?
        /// The name Export G-code and Send offer the G-code under
        /// (Print::output_filename() folded to ASCII); empty, with
        /// `outputNameError`, when the template could not be processed.
        public let outputName: String
        public let outputNameError: String
        /// PartPlate::is_slice_result_ready_for_print(): the G-code may be printed, sent and exported.
        public let printReady: Bool

        public init(
            jobId: SliceJobId,
            gcodePath: OutputPath,
            statistics: SliceStatistics,
            toolpaths: ScenePath? = nil,
            outputName: String = "",
            outputNameError: String = "",
            printReady: Bool = true
        ) {
            self.jobId = jobId
            self.gcodePath = gcodePath
            self.statistics = statistics
            self.toolpaths = toolpaths
            self.outputName = outputName
            self.outputNameError = outputNameError
            self.printReady = printReady
        }
    }

    public struct Failure: Hashable, Sendable {
        public let jobId: SliceJobId
        public let code: SliceFailureCode
        public let message: String
        public let recoverable: Bool
        /// The objects of the plate, by index among the sliced ones, a `slicingError` names.
        public let objectIndices: [Int]

        public init(jobId: SliceJobId, code: SliceFailureCode, message: String, recoverable: Bool, objectIndices: [Int] = []) {
            self.jobId = jobId
            self.code = code
            self.message = message
            self.recoverable = recoverable
            self.objectIndices = objectIndices
        }
    }

    public var jobId: SliceJobId {
        switch self {
        case .success(let success): success.jobId
        case .failure(let failure): failure.jobId
        case .cancelled(let jobId): jobId
        }
    }
}

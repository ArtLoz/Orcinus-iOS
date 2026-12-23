import CoreModel
import Foundation
import NativeBridge
import SlicingAPI
import Synchronization

/// OrcaSlicer engine running in this process through the facade the app shares
/// with the Android version (orca_engine_adapter): the Android version's
/// NativeSlicerEngine. It turns the ports' requests into NativeBindings calls
/// and their answers into the app's model.
///
/// The Kotlin class is one file of 3,400 lines implementing every port; here
/// it is this file (the engine, its start and SlicerEngine) and one extension
/// file per port, NativeSlicerEngine+<Port>.swift, with the file-level helpers
/// of the Kotlin file in NativeMapping.swift.
///
/// Every engine call runs on one `EngineThread`, in the order it was made, as
/// the Android version runs them on the dispatcher of its :slicer process.
/// Cancellation does not queue: the facade's cancel() is safe from any thread.
/// A C++ exception that escaped the facade becomes a failure of its request.
public actor NativeSlicerEngine: SlicerEngine {
    let directories: EngineDirectories
    let thread = EngineThread()
    private var started: EngineStatus?

    /// The Cancel of the progress dialog of the load that runs, until the next load starts.
    let loadCancelled = CancellationFlag()

    /// iOS: the plate the engine knows as the current one, on whose place in the list its tower goes (nativePrintSettings).
    let plateIndex = Mutex(0)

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

    public func slice(request: SliceRequest, progressListener: @escaping SliceProgressListener) async -> SliceOutcome {
        let engineStatus = await status()
        if !engineStatus.ready {
            return Self.failure(
                request,
                .engineUnavailable,
                engineStatus.message ?? "OrcaSlicer engine is not ready",
                recoverable: false
            )
        }
        let plate = nativePlate(request.objects)

        progressListener(SliceProgress(jobId: request.jobId, fraction: 0, stage: .preparing))
        let cancellation = CancellationFlag()
        let result = await withTaskCancellationHandler {
            await thread.perform { () -> Result<NativeSliceResult, NativeEngineError> in
                let plateSettings = nativePrintSettings(request.plateSettings, plate: self.plateIndex.withLock { $0 })
                // Before the Preview loads the print's toolpaths, which takes as much again.
                defer { NativeBindings.releaseUnusedMemory() }
                // The facade cancels only the running job; one still queued stops here.
                if cancellation.isSet {
                    var cancelled = NativeSliceResult()
                    cancelled.status = .cancelled
                    return .success(cancelled)
                }
                return Result { () throws(NativeEngineError) in
                    try NativeBindings.slice(
                        jobId: request.jobId.value,
                        objects: plate,
                        outputPath: request.output.value,
                        toolpathsPath: request.toolpaths?.value ?? "",
                        profiles: nativeProfiles(
                            printer: request.printerProfile,
                            filament: request.filamentProfile,
                            filaments: request.filamentProfiles,
                            process: request.processProfile
                        ),
                        plateSettings: plateSettings,
                        onProgress: { percent, message in
                            progressListener(Self.progress(request.jobId, Int(percent), message))
                        },
                        wipeTowerMeshPath: request.wipeTower?.value ?? "",
                        thumbnails: request.thumbnails.map(nativeThumbnail),
                        layerGcodes: request.layerGcodes.map(nativeLayerGcode),
                        calibration: request.calibration.map(nativeCalibration) ?? NativeCalibrationParams(),
                        paPattern: request.paPattern.map(nativeCalibration) ?? NativeCalibrationParams(),
                        sliceInfoPath: request.sliceInfo?.value ?? "",
                        naming: nativeNaming(request.naming)
                    )
                }
            }
        } onCancel: {
            // The call cannot be interrupted; Orca stops at its next
            // cancellation check and the job returns.
            cancellation.set()
            _ = try? NativeBindings.cancel(jobId: request.jobId.value)
        }
        switch result {
        case .success(let result):
            return Self.outcome(request, result)
        case .failure(let error):
            return Self.failure(request, .slicingFailed, error.message, recoverable: false)
        }
    }

    public func cancel(jobId: SliceJobId) async -> Bool {
        (try? NativeBindings.cancel(jobId: jobId.value)) ?? false
    }

    /// GUI_App::load_language(): libslic3r translates its own messages with the
    /// catalogue the app ships as orca/i18n/<catalog>.po; English and a language
    /// without one leave them as they are.
    public func setLanguage(catalog: String) async {
        let translations = directories.translations
        await thread.perform {
            let po: String = if catalog == englishCatalog {
                ""
            } else {
                (try? String(contentsOf: translations.appending(path: "\(catalog).po"), encoding: .utf8)) ?? ""
            }
            try? NativeBindings.setTranslations(po: po)
        }
    }

    public func thumbnailSizes(profiles: SlicingProfileSelection) async -> ThumbnailSizesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            // The one call of the Kotlin class that passes the selection's own filaments.
            let result = try NativeBindings.thumbnailSizes(profiles: nativeProfiles(
                printer: profiles.printer,
                filament: profiles.filament,
                filaments: profiles.filaments,
                process: profiles.process
            ))
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not read the thumbnails of the printer")))
            }
            let sizes = stride(from: 0, to: result.sizes.count - 1, by: 2).map { index in
                ThumbnailSize(width: Int(result.sizes[index]), height: Int(result.sizes[index + 1]))
            }
            return .success(.init(sizes: sizes))
        }
    }

    /// Runs `block` on the engine thread once the engine is ready, or answers
    /// with `failure` of why it is not, or of the C++ exception the call threw.
    func whenReady<T: Sendable>(
        _ failure: @escaping @Sendable (String) -> T,
        _ block: @escaping @Sendable () throws(NativeEngineError) -> T
    ) async -> T {
        let engineStatus = await status()
        guard engineStatus.ready else {
            return failure(engineStatus.message ?? "OrcaSlicer engine is not ready")
        }
        return await thread.perform {
            do throws(NativeEngineError) {
                return try block()
            } catch {
                return failure(error.message)
            }
        }
    }

    private static func start(_ directories: EngineDirectories) -> EngineStatus {
        // iOS: Orca's rendezvous of its threads, which may otherwise hang the first slice.
        NativeBindings.prepareThreadPool()
        // iOS: bundles the app was closed in the middle of installing.
        OrcaAssets.removeUnfinishedBundles(directories)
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

    static func progress(_ jobId: SliceJobId, _ percent: Int, _ message: String) -> SliceProgress {
        let clamped = min(max(percent, 0), 100)
        let stage: SliceStage = if clamped >= 100 {
            .completed
        } else if clamped >= gcodeExportPercent {
            .generatingGcode
        } else {
            .slicing
        }
        return SliceProgress(jobId: jobId, fraction: Float(clamped) / 100, stage: stage, detail: message.isBlank ? nil : message)
    }

    static func outcome(_ request: SliceRequest, _ result: NativeSliceResult) -> SliceOutcome {
        switch result.status {
        case .success:
            return .success(.init(
                jobId: request.jobId,
                gcodePath: OutputPath(request.output.value),
                statistics: SliceStatistics(
                    layerCount: Int(result.layerCount),
                    estimatedPrintTimeSeconds: result.estimatedPrintTimeSeconds,
                    filamentMillimeters: Double(result.filamentMicrometers) / 1_000.0,
                    cost: result.totalCost,
                    filaments: filamentUsagesOf(
                        filaments: result.filaments.map { Int($0.filament) },
                        amounts: result.filaments.flatMap { $0.model + $0.support + $0.flushed + $0.wipeTower }
                    ),
                    stealthPrintTimeSeconds: result.stealthPrintTimeSeconds
                ),
                toolpaths: result.toolpathsWritten ? request.toolpaths : nil,
                wipeTower: result.wipeTowerWritten ? request.wipeTower : nil,
                sliceInfo: result.sliceInfoWritten ? request.sliceInfo : nil,
                layerGcodeRules: LayerGcodeRules(
                    sequential: result.sequential,
                    canChangeFilament: result.canChangeFilament,
                    hasTemplate: result.hasTemplate,
                    spiralVase: result.spiralVase,
                    topZ: result.topZ
                ),
                outputName: result.outputName,
                outputNameError: result.outputNameError,
                notices: result.notices.map { notice in
                    SliceNotice(
                        level: SliceNoticeLevel.allCases.getOrNull(Int(notice.level.rawValue)) ?? .warning,
                        text: notice.text.map { $0.toText() },
                        objectIndex: Int(notice.objectIndex),
                        instanceIndex: Int(notice.instanceIndex),
                        stepWarning: notice.stepWarning
                    )
                },
                printReady: result.printReady,
                postProcessSkipped: result.postProcessSkipped,
                primeTowerOutside: result.primeTowerOutside,
                addLineNumber: result.addLineNumber,
                patternGcodes: result.patternGcodesSet ? result.plateGcodes.map { $0.toLayerGcode() } : nil
            ))
        case .cancelled:
            return .cancelled(.init(jobId: request.jobId))
        case .busy:
            return failure(request, .engineBusy, result.message, recoverable: true)
        case .outputWriteFailed:
            return failure(request, .outputWriteFailed, result.message, recoverable: true)
        case .profileNotFound:
            return failure(request, .profileNotFound, result.message, recoverable: true)
        case .modelReadFailed:
            return failure(request, .modelReadFailed, result.message, recoverable: true)
        case .invalidPrint:
            return failure(request, .invalidPrint, result.message, recoverable: true)
        case .engineNotReady:
            return failure(request, .engineUnavailable, result.message, recoverable: false)
        case .slicingError:
            return failure(request, .slicingError, result.message, recoverable: true, objectIndices: result.errorObjects.map { Int($0) })
        case .slicingFailed:
            return failure(request, .slicingFailed, result.message, recoverable: false)
        }
    }

    static func failure(
        _ request: SliceRequest,
        _ code: SliceFailureCode,
        _ message: String,
        recoverable: Bool,
        objectIndices: [Int] = []
    ) -> SliceOutcome {
        .failure(.init(
            jobId: request.jobId,
            code: code,
            message: message.ifBlank(code.name),
            recoverable: recoverable,
            objectIndices: objectIndices
        ))
    }

    /// Print::export_gcode reports 80 % when G-code generation starts.
    private static let gcodeExportPercent = 80

    /// Orca's resources/handy_models.
    static let handyModels = "handy_models"

    /// decode_color() in OrcaSlicer's libslic3r/Color.cpp: "#RRGGBB" or
    /// "#RRGGBBAA"; anything else is the default filament colour, #F2754E.
    static func decodeColor(_ hex: String) -> ColorRgba {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard hex.hasPrefix("#"), digits.count == 6 || digits.count == 8, digits.allSatisfy(\.isHexDigit) else {
            return decodeColor(defaultFilamentColour)
        }
        let characters = Array(digits)
        func channel(_ index: Int) -> Float {
            Float(Int(String(characters[(index * 2)..<(index * 2 + 2)]), radix: 16) ?? 0) / 255
        }
        return ColorRgba(red: channel(0), green: channel(1), blue: channel(2), alpha: digits.count == 8 ? channel(3) : 1)
    }

    private static let defaultFilamentColour = "#F2754E"
}

/// OrcaSlicer's messages are written in English, which has no catalogue.
let englishCatalog = "en"

/// The path of a file URL as the engine takes it, without a trailing slash.
func fileSystemPath(_ url: URL) -> String {
    url.withUnsafeFileSystemRepresentation { String(cString: $0!) }
}

/// Set when the task waiting for a job is cancelled, which a job still queued
/// behind another sees as it starts; the Android version's @Volatile flags.
final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isSet: Bool {
        lock.withLock { cancelled }
    }

    func set() {
        lock.withLock { cancelled = true }
    }

    func reset() {
        lock.withLock { cancelled = false }
    }
}

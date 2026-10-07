import CoreModel
import Foundation
import OSLog
import SlicingAPI
import SlicingNative
import SwiftUI

// A temporary screen of the first stage: it proves the engine works in the app
// (OrcaSlicer's profiles load, the first run installs the default printer, the
// built-in 20 mm calibration cube slices with progress and Cancel). The real
// screens replace it.

@MainActor
@Observable
final class EngineCheckModel {
    private(set) var status: EngineStatus?
    private(set) var presets: Presets?
    private(set) var progress: SliceProgress?
    private(set) var outcome: SliceOutcome?
    private(set) var gcodeBytes: Int?
    private(set) var duration: Duration?
    private(set) var error: String?
    private(set) var running = false

    private let slicerEngine: any SlicerEngine
    private let presetManager: NativeSlicerEngine
    private var task: Task<Void, Never>?
    private let log = Logger(subsystem: "app.orcinus", category: "EngineCheck")

    init(slicerEngine: any SlicerEngine, presetManager: NativeSlicerEngine) {
        self.slicerEngine = slicerEngine
        self.presetManager = presetManager
    }

    func sliceCube() {
        guard !running else { return }
        running = true
        progress = nil
        outcome = nil
        error = nil
        task = Task {
            defer { running = false }
            let status = await slicerEngine.status()
            self.status = status
            guard status.ready else {
                fail("The engine is not ready: \(status.message ?? "")")
                return
            }
            var presetsOutcome = await presetManager.presets()
            // GUI_App::config_wizard_startup(): closing the Setup Wizard on the
            // first run installs OrcaSlicer's default printer.
            if case .success(let success) = presetsOutcome, success.presets.setupRequired {
                presetsOutcome = await presetManager.applyDefaultSetup()
            }
            guard case .success(let success) = presetsOutcome else {
                fail("Presets: \(presetsOutcome)")
                return
            }
            let presets = success.presets
            self.presets = presets

            let output = FileManager.default.temporaryDirectory.appending(path: "cube.gcode")
            let request = SliceRequest(
                jobId: SliceJobId("cube-\(UUID().uuidString)"),
                objects: [PlacedModel(model: .builtIn(.init(model: .calibrationCube20Mm)), mesh: ScenePath(""), instances: [])],
                output: OutputPath(output.path(percentEncoded: false)),
                printerProfile: presets.selection.printer,
                filamentProfile: presets.selection.filament,
                filamentProfiles: presets.selection.filaments,
                processProfile: presets.selection.process
            )
            let started = ContinuousClock.now
            let outcome = await slicerEngine.slice(request: request) { progress in
                Task { @MainActor in self.progress = progress }
            }
            duration = ContinuousClock.now - started
            self.outcome = outcome
            if case .success(let success) = outcome {
                gcodeBytes = (try? FileManager.default.attributesOfItem(atPath: success.gcodePath.value)[.size] as? Int) ?? nil
                log.notice("""
                    Engine check: sliced the 20 mm cube with \(presets.selection.printer.value, privacy: .public) in \
                    \(self.duration?.description ?? "", privacy: .public): \(success.statistics.layerCount) layers, \
                    \(success.statistics.estimatedPrintTimeSeconds) s, \
                    \(success.statistics.filamentMillimeters) mm, \(self.gcodeBytes ?? 0) bytes
                    """)
            } else {
                log.error("Engine check: \(String(describing: outcome), privacy: .public)")
            }
        }
    }

    func cancel() {
        task?.cancel()
    }

    private func fail(_ message: String) {
        error = message
        log.error("Engine check: \(message, privacy: .public)")
    }
}

struct EngineCheckScreen: View {
    @State private var model: EngineCheckModel

    init(slicerEngine: any SlicerEngine, presetManager: NativeSlicerEngine) {
        _model = State(initialValue: EngineCheckModel(slicerEngine: slicerEngine, presetManager: presetManager))
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Engine") {
                    LabeledContent("Version", value: model.status?.version.value ?? "—")
                    LabeledContent("Ready", value: model.status.map { $0.ready ? "Yes" : "No" } ?? "—")
                }
                if let presets = model.presets {
                    Section("Presets") {
                        LabeledContent("Printer", value: presets.selection.printer.value)
                        LabeledContent("Filament", value: presets.selection.filament.value)
                        LabeledContent("Process", value: presets.selection.process.value)
                    }
                }
                Section("20 mm calibration cube") {
                    if model.running {
                        ProgressView(value: Double(model.progress?.fraction ?? 0)) {
                            Text(model.progress?.detail ?? "Starting the engine…")
                        }
                        Button("Cancel", role: .destructive) { model.cancel() }
                    } else {
                        Button("Slice") { model.sliceCube() }
                    }
                    if let error = model.error {
                        Text(error).foregroundStyle(.red)
                    }
                    if let outcome = model.outcome {
                        OutcomeRows(outcome: outcome, gcodeBytes: model.gcodeBytes, duration: model.duration)
                    }
                }
            }
            .navigationTitle("Orcinus")
        }
        .task {
            if ProcessInfo.processInfo.arguments.contains("-OrcinusEngineCheck") {
                model.sliceCube()
            }
        }
    }
}

private struct OutcomeRows: View {
    let outcome: SliceOutcome
    let gcodeBytes: Int?
    let duration: Duration?

    var body: some View {
        switch outcome {
        case .success(let success):
            LabeledContent("Layers", value: "\(success.statistics.layerCount)")
            LabeledContent("Print time", value: Duration.seconds(success.statistics.estimatedPrintTimeSeconds)
                .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated)))
            LabeledContent("Filament", value: "\(success.statistics.filamentMillimeters.formatted(.number.precision(.fractionLength(1)))) mm")
            if let gcodeBytes {
                LabeledContent("G-code", value: gcodeBytes.formatted(.byteCount(style: .file)))
            }
            if let duration {
                LabeledContent("Sliced in", value: duration.formatted(.units(allowed: [.seconds, .milliseconds], width: .abbreviated)))
            }
        case .failure(let failure):
            Text("\(String(describing: failure.code)): \(failure.message)").foregroundStyle(.red)
        case .cancelled:
            Text("Cancelled")
        }
    }
}

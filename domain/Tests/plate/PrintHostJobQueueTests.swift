// Port of :domain plate/PrintHostJobQueueTest.kt of the Android version.

import CoreConcurrency
import CoreModel
@testable import Domain
import Synchronization
import Testing

// Kotlin's queue runs on runBlocking's own scope, whose launches go in turn
// once the test waits; an immediate scope runs each at once, in the same turn.
@Suite struct PrintHostJobQueueTests {
    @Test func uploadsGoOneAfterAnotherAndACancelledOneEndsCancelledWithoutItsFile() async throws {
        let sender = HeldSender()
        let files = Files()
        let queue = PrintHostJobQueue(sender: sender, files: files, scope: AppScope(immediate: true))

        queue.enqueue(Self.printer, startPrint: false, options("one.gcode")) { .success($0.newUpload(suffix: ".gcode")) }
        queue.enqueue(Self.printer, startPrint: false, options("two.gcode")) { .success($0.newUpload(suffix: ".gcode")) }
        queue.enqueue(Self.printer, startPrint: false, options("three.gcode")) { .success($0.newUpload(suffix: ".gcode")) }
        try #require(await withTimeoutOrNull(.seconds(5)) { await sender.started.value })

        // The first is going out, the others wait; a waiting one is dropped with its file.
        #expect(queue.jobs.value.map(\.state) == [.uploading, .queued, .queued])
        queue.cancel(2)
        // The one going out is aborted.
        queue.cancel(1)
        let ended = try #require(
            await withTimeoutOrNull(.seconds(5)) { try await queue.jobs.first { jobs in !jobs.contains { $0.state.cancellable } } }
        )

        #expect(ended.map(\.state) == [.cancelled, .cancelled, .completed])
        #expect(files.deleted == ["/uploads/2.gcode", "/uploads/1.gcode", "/uploads/3.gcode"])
        #expect(sender.sent == ["/uploads/1.gcode", "/uploads/3.gcode"])
        #expect(ended[2].progress == 100)
    }

    @Test func anUploadThatFailsKeepsTheHostsMessageAfterOrcasOwnAndAFileThatCouldNotBeWrittenItsMessageAlone() async throws {
        let sender = HeldSender(
            hold: false,
            outcome: .failure(PrintHostUploadOutcome.Failure(message: "HTTP 500: busy", text: [OrcaText(msgid: "HTTP 500: busy")]))
        )
        let queue = PrintHostJobQueue(sender: sender, files: Files(), scope: AppScope(immediate: true))

        queue.enqueue(Self.printer, startPrint: true, options("one.gcode")) { .success($0.newUpload(suffix: ".gcode")) }
        queue.enqueue(Self.printer, startPrint: true, options("two.gcode")) { _ in
            .failure(IllegalStateException("Abnormal print file data. Please slice again"))
        }
        let ended = try #require(
            await withTimeoutOrNull(.seconds(5)) {
                try await queue.jobs.first { jobs in jobs.count == 2 && jobs.allSatisfy { $0.state == .error } }
            }
        )

        #expect(ended[0].error == [OrcaText(msgid: "Error uploading to print host"), OrcaText(msgid: ":\n"), OrcaText(msgid: "HTTP 500: busy")])
        #expect(ended[1].error == [OrcaText(msgid: "Abnormal print file data. Please slice again")])
        #expect(ended[1].size == -1)
        queue.acknowledge(1)
        #expect(queue.jobs.value.map(\.reported) == [true, false])
    }

    private func options(_ path: String) -> PrintOptions { PrintOptions(uploadPath: path) }

    /// Sends every file it is given; the first one waits until it is cancelled when [hold].
    private final class HeldSender: GcodeSender, @unchecked Sendable {
        private let hold: Bool
        private let outcome: PrintHostUploadOutcome
        let started = Deferred<Void>()
        var sent: [String] = []

        init(hold: Bool = true, outcome: PrintHostUploadOutcome = .success(PrintHostUploadOutcome.Success(path: ""))) {
            self.hold = hold
            self.outcome = outcome
        }

        func send(
            printer: PhysicalPrinter,
            gcode: OutputPath,
            startPrint: Bool,
            options: PrintOptions,
            onProgress: @escaping @Sendable (Float) -> Void
        ) async -> PrintHostUploadOutcome {
            sent.append(gcode.value)
            onProgress(0.5)
            // awaitCancellation(), which throws where the Swift sender returns once cancelled.
            if hold && started.complete(()) {
                while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
            }
            return outcome
        }

        func slots(printer: PhysicalPrinter) async -> PrinterSlotsOutcome { .success(PrinterSlotsOutcome.Success(slots: [])) }

        func flashforgeSlots(printer: PhysicalPrinter) async -> FlashforgeSlotsOutcome { .failure(FlashforgeSlotsOutcome.Failure(message: "")) }

        func printer3dOsLists(printer: PhysicalPrinter) async -> Printer3dOsListsOutcome { .failure(Printer3dOsListsOutcome.Failure(message: "")) }

        func test(printer: PhysicalPrinter) async -> PrintHostTestOutcome { .success(PrintHostTestOutcome.Success(description: "")) }

        func printers(printer: PhysicalPrinter) async -> HostPrintersOutcome { .success(HostPrintersOutcome.Success(printers: [])) }

        func serialNumber(printer: PhysicalPrinter, lookUp: Bool) async -> String { "" }

        func cloudLogin(printer: PhysicalPrinter, openPage: @escaping @Sendable (String) -> Void) async -> CloudLoginOutcome {
            .failure(CloudLoginOutcome.Failure(message: ""))
        }

        func isLoggedIn(printer: PhysicalPrinter) async -> Bool { false }

        func logOut(printer: PhysicalPrinter) async {}
    }

    private final class Files: UploadFiles, @unchecked Sendable {
        private var next = 0
        var deleted: [String] = []

        func newUpload(suffix: String) -> OutputPath {
            next += 1
            return OutputPath("/uploads/\(next)\(suffix)")
        }

        func copy(source: OutputPath, target: OutputPath) -> Bool { true }

        func sizeOf(file: OutputPath) -> Int64 { 1_000 }

        func delete(file: OutputPath) {
            deleted.append(file.value)
        }
    }

    /// Kotlin's CompletableDeferred: `value` is what complete() gave, waited for until then.
    private final class Deferred<Value: Sendable>: Sendable {
        private struct State {
            var value: Value?
            var waiting: [CheckedContinuation<Value, Never>] = []
        }

        private let state = Mutex(State())

        /// False when it was completed already.
        @discardableResult
        func complete(_ value: Value) -> Bool {
            let waiting = state.withLock { state -> [CheckedContinuation<Value, Never>]? in
                if state.value != nil { return nil }
                state.value = value
                defer { state.waiting = [] }
                return state.waiting
            }
            guard let waiting else { return false }
            for continuation in waiting {
                continuation.resume(returning: value)
            }
            return true
        }

        var value: Value {
            get async {
                await withCheckedContinuation { continuation in
                    let value = state.withLock { state -> Value? in
                        if let value = state.value { return value }
                        state.waiting.append(continuation)
                        return nil
                    }
                    if let value { continuation.resume(returning: value) }
                }
            }
        }
    }

    private static let printer = PhysicalPrinter(name: "K2", settings: ModelSettings(["host_type": "octoprint", "print_host": "192.168.1.5"]))
}

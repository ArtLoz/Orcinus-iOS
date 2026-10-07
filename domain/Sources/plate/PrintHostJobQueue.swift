import CoreConcurrency
import CoreModel
import Synchronization

/// Where an upload's file waits for its turn: BackgroundSlicingProcess::
/// prepare_upload() copies the G-code to a temporary file of its own, which
/// the queue removes once the job is done (PrintHostJobQueue::remove_source()).
public protocol UploadFiles: Sendable {
    /// A new file for an upload, ending in [suffix] (".gcode", ".gcode.3mf").
    func newUpload(suffix: String) -> OutputPath

    /// copy_file(): false when the copy could not be made.
    func copy(source: OutputPath, target: OutputPath) -> Bool

    /// The file's size in bytes; -1 when it cannot be read.
    func sizeOf(file: OutputPath) -> Int64

    func delete(file: OutputPath)
}

/// PrintHostJobQueue: the uploads the user sent go out one after another, on
/// [scope], which outlives the screen, while [keep] holds the network for
/// them; [jobs] is what PrintHostQueueDialog lists, and [cancel] its "Cancel
/// selected" and the notification's cancel button.
public final class PrintHostJobQueue: Sendable {
    private let sender: any GcodeSender
    private let files: any UploadFiles
    private let scope: AppScope
    /// What keeps the network while jobs run (the app's foreground service).
    private let keep: @Sendable (_ work: @escaping @Sendable () async -> Void) async -> Void

    public init(
        sender: any GcodeSender,
        files: any UploadFiles,
        scope: AppScope,
        keep: @escaping @Sendable (_ work: @escaping @Sendable () async -> Void) async -> Void = { await $0() }
    ) {
        self.sender = sender
        self.files = files
        self.scope = scope
        self.keep = keep
    }

    private let state = StateFlow<[PrintHostJob]>([])

    /// The jobs since the app started, by their ID.
    public var jobs: StateFlow<[PrintHostJob]> { state }

    /// The job's printhost and upload_data: what goes where, and the file that goes.
    private final class Upload: Sendable {
        let printer: PhysicalPrinter
        let source: OutputPath
        let startPrint: Bool
        let options: PrintOptions

        init(printer: PhysicalPrinter, source: OutputPath, startPrint: Bool, options: PrintOptions) {
            self.printer = printer
            self.source = source
            self.startPrint = startPrint
            self.options = options
        }
    }

    // The fields `synchronized(lock)` guards.
    private struct Fields {
        var lastId = 0
        var waiting = LinkedHashMap<Int, Upload>()
        var draining = false
        var current: Int?
        var currentJob: Task<Void, Never>?
        var currentCancelled = false
    }

    private let lock = Mutex(Fields())

    // Kotlin's prepare may also throw, which ends the job the same way; the
    // Swift closure gives every error in its Result.
    /// BackgroundSlicingProcess::prepare_upload() and enqueue(): [prepare]
    /// writes the file that goes at once, so a later slice does not change
    /// it; the job then waits as "Queued" for the ones before it. A file that
    /// could not be written ends the job with its error.
    public func enqueue(
        _ printer: PhysicalPrinter,
        startPrint: Bool,
        _ options: PrintOptions,
        _ prepare: @escaping @Sendable (any UploadFiles) async -> Result<OutputPath, any Error>
    ) {
        scope.launch {
            let prepared = await prepare(self.files)
            let source = try? prepared.get()
            let failure: String = if case .failure(let error) = prepared { error.localizedDescription } else { "" }
            let job = PrintHostJob(
                id: 0,
                host: printer.host,
                uploadPath: options.uploadPath,
                size: source.map { self.files.sizeOf(file: $0) } ?? -1,
                state: source == nil ? .error : .queued,
                // Plater shows a file it could not write as it is, not as an upload's error.
                error: source == nil ? [OrcaText(msgid: failure)] : [],
                switchToDeviceTab: options.switchToDeviceTab
            )
            self.lock.withLock { fields in
                fields.lastId += 1
                let id = fields.lastId
                var numbered = job
                numbered.id = id
                self.state.update { $0.append(numbered) }
                if let source { fields.waiting[id] = Upload(printer: printer, source: source, startPrint: startPrint, options: options) }
            }
            if source != nil { self.drainLater() }
        }
    }

    /// PrintHostJobQueue::cancel(): a job that waits is dropped with its file,
    /// the one going out is aborted; either ends "Canceled". A job that has
    /// ended stays as it ended.
    public func cancel(_ id: Int) {
        let running: Task<Void, Never>? = lock.withLock { fields in
            if let upload = fields.waiting.removeValue(forKey: id) {
                files.delete(file: upload.source)
                update(id) {
                    $0.state = .cancelled
                    $0.progress = 0
                }
                return nil
            }
            if fields.current != id { return nil }
            fields.currentCancelled = true
            return fields.currentJob
        }
        running?.cancel()
    }

    /// The screen has shown how the job ended.
    public func acknowledge(_ id: Int) {
        update(id) { $0.reported = true }
    }

    /// bg_thread_main(): one job after another, while any waits.
    private func drainLater() {
        let draining = lock.withLock { fields in
            if fields.draining { return true }
            fields.draining = true
            return false
        }
        if draining { return }
        scope.launch {
            await self.keep {
                while true {
                    guard case let (id, upload)? = self.next() else { break }
                    await self.perform(id, upload)
                }
            }
        }
    }

    private func next() -> (Int, Upload)? {
        lock.withLock { fields in
            guard let first = fields.waiting.elements.first else {
                fields.draining = false
                return nil
            }
            fields.waiting.removeValue(forKey: first.key)
            fields.current = first.key
            fields.currentJob = nil
            fields.currentCancelled = false
            return (first.key, first.value)
        }
    }

    /// perform_job(): the job is "Uploading" from 0 % (emit_progress(0)), its
    /// progress follows the file, and it ends completed, with the host's error
    /// or cancelled; its file is removed either way.
    private func perform(_ id: Int, _ upload: Upload) async {
        update(id) {
            $0.state = .uploading
            $0.progress = 0
        }
        // Set by the job, and read once it has ended, as Kotlin's var.
        nonisolated(unsafe) var outcome: PrintHostUploadOutcome?
        // CoroutineStart.LAZY: cancel() knows the job before it starts, and a
        // job cancelled by then never starts. A Swift task starts as it is
        // made, so it is made only when not cancelled yet, and cancelled at
        // once when cancel() came between.
        let cancelled = lock.withLock { $0.currentCancelled }
        if !cancelled {
            let running = scope.launch {
                // bg_thread_main(): what a host throws is the job's error; the
                // Swift port of the sender answers without throwing.
                let sent = await self.sender.send(
                    printer: upload.printer,
                    gcode: upload.source,
                    startPrint: upload.startPrint,
                    options: upload.options
                ) { part in self.progress(id, part) }
                // Kotlin's CancellationException: the job ends cancelled.
                if Task.isCancelled { return }
                outcome = sent
            }
            let cancelledMeanwhile = lock.withLock { fields in
                fields.currentJob = running
                return fields.currentCancelled
            }
            if cancelledMeanwhile { running.cancel() }
            await running.value
        }
        lock.withLock { fields in
            fields.current = nil
            fields.currentJob = nil
        }
        files.delete(file: upload.source)
        switch outcome {
        case .success(let ended)?:
            update(id) {
                $0.state = .completed
                $0.progress = 100
                $0.openUrl = ended.openUrl
            }
        // on_error(): "Error uploading to print host:" and the host's message.
        case .failure(let ended)?:
            update(id) {
                $0.state = .error
                $0.progress = 0
                $0.error = [OrcaText(msgid: "Error uploading to print host"), OrcaText(msgid: ":\n")] +
                    (ended.text.isEmpty ? [OrcaText(msgid: ended.message)] : ended.text)
            }
        case nil:
            update(id) {
                $0.state = .cancelled
                $0.progress = 0
            }
        }
    }

    /// progress_fn(): the percentage, sent on when it changes.
    private func progress(_ id: Int, _ part: Float) {
        let percent = min(max((part * 100).toInt(), 0), 100)
        update(id) { job in if job.state == .uploading && job.progress != percent { job.progress = percent } }
    }

    private func update(_ id: Int, _ change: (inout PrintHostJob) -> Void) {
        state.update { jobs in
            for index in jobs.indices where jobs[index].id == id { change(&jobs[index]) }
        }
    }
}

import Foundation
import MetricKit
import OSLog

/// The diagnostics iOS gathers of the app's runs (MetricKit: crashes with
/// their call stacks, hangs, CPU and disk exceptions), kept as the JSON iOS
/// delivers them, the newest `limit` of them, for the troubleshooting export.
/// The Android version runs the engine in a process of its own, whose crash
/// leaves the app running; here a crash of the engine ends the app, and these
/// reports tell what happened once it starts again. iOS delivers them a day
/// late at most, and right away for a crash on iOS 15 and later.
final class DiagnosticReports: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = DiagnosticReports()

    private let limit = 20
    private let lock = NSLock()
    private let logger = Logger(subsystem: "app.orcinus", category: "Diagnostics")

    /// Application Support/diagnostics, left out of the device's backups.
    let directory: URL? = {
        guard let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else {
            return nil
        }
        var directory = support.appending(path: "diagnostics", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        return directory
    }()

    /// Subscribes once the app starts, and keeps what iOS delivered before.
    func start() {
        MXMetricManager.shared.add(self)
        keep(MXMetricManager.shared.pastDiagnosticPayloads)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        keep(payloads)
    }

    /// The kept reports, the newest first.
    var reports: [URL] {
        guard let directory else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func keep(_ payloads: [MXDiagnosticPayload]) {
        guard let directory, !payloads.isEmpty else { return }
        lock.withLock {
            for payload in payloads {
                let ending = Int(payload.timeStampEnd.timeIntervalSince1970)
                let crashes = payload.crashDiagnostics?.count ?? 0
                let file = directory.appending(path: "diagnostic-\(ending)-\(crashes)c.json")
                do {
                    try payload.jsonRepresentation().write(to: file, options: .atomic)
                    logger.notice("Kept a MetricKit report ending \(payload.timeStampEnd, privacy: .public) with \(crashes) crashes")
                } catch {
                    logger.error("Could not keep a MetricKit report: \(error.localizedDescription, privacy: .public)")
                }
            }
            for old in reports.dropFirst(limit) {
                try? FileManager.default.removeItem(at: old)
            }
        }
    }
}

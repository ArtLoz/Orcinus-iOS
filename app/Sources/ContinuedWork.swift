// iOS: what the Android version's foreground services show while they keep
// work going once the app is left — the slicing service's notification
// (SliceNotifications) and the network service's upload notification
// (NetworkWorkService) — with the progress and the Cancel button of each.
// iOS 26 has BGContinuedProcessingTask for that: work the user started goes on
// in the background while the system shows its progress, and the system's
// Cancel ends it. Before iOS 26 there is none, and UIApplication's background
// task alone keeps the app running for about 30 seconds (SlicingBackgroundTask,
// NetworkWork).

import BackgroundTasks
import CoreConcurrency
import CoreModel
import CoreUI
import Domain
import os
import UIKit

/// A piece of work the user started, which goes on once the app is left, as a
/// foreground service keeps it going with its notification: on iOS 26 a
/// continued processing task, whose title, subtitle and progress are the
/// notification's, and whose end by the system — the user's Cancel, or the
/// system taking the time back — cancels the work ([onCancel]). Before iOS 26
/// it does nothing.
///
/// The work shows from [show] to [end]. The request is submitted as it starts,
/// while the app is in front, as the system allows; one it cannot run at once
/// is given up (the fail strategy), and the work goes on as without it.
@MainActor
final class ContinuedWork {
    /// What the work is, which names the identifiers of its requests.
    enum Kind: String {
        case slicing
        case upload
    }

    private let kind: Kind
    private let onCancel: () -> Void
    /// Whether the work shows, from show() to end(): its request is submitted
    /// once, whether the system takes it or not.
    private var showing = false
    /// The identifier of the request of the work showing; nil while none
    /// shows, or the system did not take it or has ended it.
    private var identifier: String?
    /// The system's task of that request, once the system runs it (a BGContinuedProcessingTask).
    private var task: AnyObject?
    private var title = ""
    private var subtitle = ""
    /// The percentage done, nil while it is not known yet.
    private var percent: Int?

    init(_ kind: Kind, onCancel: @escaping () -> Void) {
        self.kind = kind
        self.onCancel = onCancel
    }

    /// The work shows, or shows anew: what the notification would say, and how far it has gone.
    func show(title: String, subtitle: String, percent: Int?) {
        guard #available(iOS 26.0, *) else { return }
        self.title = title
        self.subtitle = subtitle
        self.percent = percent
        if !showing {
            showing = true
            submit()
        } else if let task = task as? BGContinuedProcessingTask {
            report(task)
        }
    }

    /// The work has ended: the system's task is done, or its request taken back.
    func end(success: Bool) {
        showing = false
        guard #available(iOS 26.0, *), let identifier else { return }
        self.identifier = nil
        Self.works[identifier] = nil
        if let task = task as? BGContinuedProcessingTask {
            task.progress.completedUnitCount = task.progress.totalUnitCount
            task.setTaskCompleted(success: success)
            Self.log.notice("\(identifier, privacy: .public) completed")
        } else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        }
        task = nil
    }

    // MARK: The system's task

    /// The work of each request submitted and not ended, by the request's identifier.
    private static var works: [String: ContinuedWork] = [:]
    private static let log = Logger(subsystem: "app.orcinus", category: "ContinuedWork")

    /// The prefix of the identifiers of the kind's requests, which Info.plist's
    /// BGTaskSchedulerPermittedIdentifiers permits with its wildcard.
    private var prefix: String { "\(Bundle.main.bundleIdentifier ?? "app.orcinus.shadow").\(kind.rawValue)." }

    /// The request's launch handler is registered with its own identifier, as
    /// it is submitted: a continued processing task is registered when it is
    /// needed, unlike the others, and under the identifier it is submitted with,
    /// which the wildcard permits (the system rejects the wildcard itself).
    @available(iOS 26.0, *)
    private func submit() {
        let identifier = prefix + UUID().uuidString
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            MainActor.assumeIsolated { Self.launched(task) }
        }
        if !registered {
            Self.log.error("\(identifier, privacy: .public) is not permitted")
            return
        }
        let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: title, subtitle: subtitle)
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // The simulator, a system under load, background work turned off: the work goes on without it.
            Self.log.notice("\(identifier, privacy: .public) not submitted: \(error.localizedDescription, privacy: .public)")
            return
        }
        Self.log.notice("\(identifier, privacy: .public) submitted")
        self.identifier = identifier
        Self.works[identifier] = self
    }

    /// The system runs a request: the work it was made for takes the task, and
    /// a request of work that has ended meanwhile is done at once.
    @available(iOS 26.0, *)
    private static func launched(_ task: BGTask) {
        guard let task = task as? BGContinuedProcessingTask, let work = works[task.identifier] else {
            task.setTaskCompleted(success: true)
            return
        }
        log.notice("\(task.identifier, privacy: .public) started")
        work.task = task
        let identifier = task.identifier
        task.expirationHandler = {
            Task { @MainActor in works[identifier]?.expired() }
        }
        work.report(task)
    }

    /// The system has ended the task, by the user's Cancel or as it takes the
    /// time back: the work is cancelled, as the notification's Cancel cancels it.
    @available(iOS 26.0, *)
    private func expired() {
        guard let identifier, let task = task as? BGContinuedProcessingTask else { return }
        Self.log.notice("\(identifier, privacy: .public) expired")
        self.identifier = nil
        Self.works[identifier] = nil
        self.task = nil
        task.setTaskCompleted(success: false)
        onCancel()
    }

    /// The notification's words and bar, as the system shows them.
    @available(iOS 26.0, *)
    private func report(_ task: BGContinuedProcessingTask) {
        if task.title != title || task.subtitle != subtitle { task.updateTitle(title, subtitle: subtitle) }
        task.progress.totalUnitCount = 100
        task.progress.completedUnitCount = Int64(percent ?? 0)
    }
}

/// UploadNotification: the job the network service's notification shows while
/// uploads go out, as Orca's PrintHostUploadNotification shows it, through
/// [work]: "<file> -> <host>", the percentage and the megabytes uploaded, or
/// "Queued". The system's Cancel cancels that job and those that wait after
/// it: the system's task ends with it, and iOS lets an app start another only
/// while it is in front.
@MainActor
final class UploadBackgroundTask {
    private var work: ContinuedWork?

    func start(queue: PrintHostJobQueue, scope: AppScope) {
        let work = ContinuedWork(.upload) {
            for job in queue.jobs.value where job.state == .uploading || job.state == .queued { queue.cancel(job.id) }
        }
        self.work = work
        let shown = queue.jobs.changes { jobs in jobs.first { $0.state == .uploading } ?? jobs.first { $0.state == .queued } }
        scope.launch { @MainActor in
            for await job in shown {
                guard let job else {
                    work.end(success: true)
                    continue
                }
                let catalog = (UIApplication.shared as? OrcinusApplication)?.catalog ?? .empty
                // get_upload_job_text()
                let title = "\(job.uploadPath) -> \(job.host)"
                if job.state == .uploading {
                    // render_bar(): "45% - 1.23 of 2.71MB uploaded", untranslated in Orca.
                    let size = Double(max(job.size, 0)) / (1024.0 * 1024.0)
                    let subtitle = String(format: "%d%% - %.2f of %.2fMB uploaded", locale: Locale(identifier: "en_US_POSIX"), job.progress, size * Double(job.progress) / 100, size)
                    work.show(title: title, subtitle: subtitle, percent: job.progress)
                } else {
                    work.show(title: title, subtitle: catalog.translate("Queued"), percent: nil)
                }
            }
        }
    }
}

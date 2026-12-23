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
/// The work shows from [show] to [end], and the system shows it only while the
/// app is left: its banner would stand over the app's own page, which shows the
/// progress itself. The request is submitted as the app is about to leave the
/// screen (one submitted in the background is taken and never run), and its
/// task is done as the app comes back. One the system cannot run at once is
/// given up (the fail strategy), and the work goes on as without it.
@MainActor
final class ContinuedWork {
    /// What the work is, which names the identifiers of its requests.
    enum Kind: String {
        case slicing
        case upload
    }

    private let kind: Kind
    private let onCancel: () -> Void
    /// Whether the work shows, from show() to end().
    private var showing = false
    /// The app is not in front: it is about to leave the screen, or has left it.
    private var away = false
    /// The request of the work showing is submitted, once while the app is
    /// left, whether the system takes it or not.
    private var submitted = false
    /// The identifier of the request of the work showing; nil while none
    /// shows, or the system did not take it or has ended it.
    private var identifier: String?
    /// The system's task of that request, once the system runs it (a BGContinuedProcessingTask).
    private var task: AnyObject?
    private var title = ""
    private var subtitle = ""
    /// The percentage done, nil while it is not known yet.
    private var percent: Int?
    private var progress = TaskProgress()

    init(_ kind: Kind, onCancel: @escaping () -> Void) {
        self.kind = kind
        self.onCancel = onCancel
        guard #available(iOS 26.0, *) else { return }
        observe(UIApplication.willResignActiveNotification) { $0.appLeaves() }
        // The banner goes with the first; the second is for an app that was covered, not left.
        observe(UIApplication.willEnterForegroundNotification) { $0.appIsBack() }
        observe(UIApplication.didBecomeActiveNotification) { $0.appIsBack() }
    }

    private func observe(_ name: Notification.Name, _ action: @escaping @MainActor (ContinuedWork) -> Void) {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
    }

    private func appLeaves() {
        guard #available(iOS 26.0, *) else { return }
        away = true
        submitOnce()
    }

    private func appIsBack() {
        guard #available(iOS 26.0, *) else { return }
        away = false
        submitted = false
        finishTask(success: true)
    }

    /// The work shows, or shows anew: what the notification would say, and how far it has gone.
    func show(title: String, subtitle: String, percent: Int?) {
        guard #available(iOS 26.0, *) else { return }
        self.title = title
        self.subtitle = subtitle
        self.percent = percent
        showing = true
        submitOnce()
        if let task = task as? BGContinuedProcessingTask { report(task) }
    }

    /// The work has ended: the system's task is done, or its request taken back.
    func end(success: Bool) {
        showing = false
        submitted = false
        guard #available(iOS 26.0, *) else { return }
        finishTask(success: success)
    }

    /// The system's task is done, or its request taken back, if there is one.
    @available(iOS 26.0, *)
    private func finishTask(success: Bool) {
        guard let identifier else { return }
        self.identifier = nil
        Self.works[identifier] = nil
        let running = task as? BGContinuedProcessingTask
        task = nil
        Self.tellHolds()
        if let task = running {
            task.progress.completedUnitCount = task.progress.totalUnitCount
            task.setTaskCompleted(success: success)
            Self.log.notice("\(identifier, privacy: .public) completed")
        } else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        }
    }

    /// Whether the system runs a task of the app, which the background tasks of UIApplication give way to.
    private static func tellHolds() {
        BackgroundHold.continued = works.values.contains { $0.task != nil }
    }

    // MARK: The system's task

    /// The work of each request submitted and not ended, by the request's identifier.
    private static var works: [String: ContinuedWork] = [:]
    private static let log = Logger(subsystem: "app.orcinus", category: "ContinuedWork")

    /// The prefix of the identifiers of the kind's requests, which Info.plist's
    /// BGTaskSchedulerPermittedIdentifiers permits with its wildcard.
    private var prefix: String { "\(Bundle.main.bundleIdentifier ?? "app.orcinus.shadow").\(kind.rawValue)." }

    /// The request of the work showing, once the app is left.
    @available(iOS 26.0, *)
    private func submitOnce() {
        guard showing, away, !submitted else { return }
        submitted = true
        submit()
    }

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
        tellHolds()
        let identifier = task.identifier
        task.expirationHandler = {
            Task { @MainActor in works[identifier]?.expired() }
        }
        work.keepReporting(task)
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
        Self.tellHolds()
        task.setTaskCompleted(success: false)
        onCancel()
    }

    /// The notification's words and bar, as the system shows them.
    @available(iOS 26.0, *)
    private func report(_ task: BGContinuedProcessingTask) {
        if task.title != title || task.subtitle != subtitle { task.updateTitle(title, subtitle: subtitle) }
        task.progress.totalUnitCount = 100 * TaskProgress.unitsOfPercent
        task.progress.completedUnitCount = progress.units(percent: percent ?? 0, at: .now)
    }

    /// Reports the progress each second, while the system runs [task].
    @available(iOS 26.0, *)
    private func keepReporting(_ task: BGContinuedProcessingTask) {
        progress = TaskProgress()
        Task { [weak self] in
            while let self, self.task === task {
                self.report(task)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

/// The progress the system is told of. It ends a task whose progress stands
/// still, and with it the work, while the engine tells whole percents, the same
/// one for a minute on the supports of a large print, and may tell a lower one
/// for the next object. So the progress never falls, and moves on with the time
/// within a percent, ever slower, without reaching the next.
struct TaskProgress {
    static let unitsOfPercent: Int64 = 10_000

    private var percent = 0
    private var since: ContinuousClock.Instant?

    mutating func units(percent told: Int, at now: ContinuousClock.Instant) -> Int64 {
        // Half of it and less is the next plate, or the next file, which starts anew.
        if told > percent || told < percent / 2 || since == nil {
            percent = told
            since = now
        }
        let waited = since.map { (now - $0) / .seconds(1) } ?? 0
        let within = Double(Self.unitsOfPercent - 1) * waited / (waited + 60)
        return Int64(min(max(percent, 0), 99)) * Self.unitsOfPercent + Int64(within)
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

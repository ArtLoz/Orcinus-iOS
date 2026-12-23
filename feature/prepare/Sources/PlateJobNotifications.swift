// Port of :feature:prepare PlateJobNotifications.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// NotificationProgressIndicator of ArrangeJob, OrientJob and FillBedJob: the
/// status the job tells (Ctl::update_status()), "Arranging", "Orienting..." or
/// "Filling" at its start and with the name of the object it got to after,
/// the bar with its percent, and Cancel. Its last status closes it at once
/// (ProgressIndicatorNotification::init() of PIS_COMPLETED), so "Arranging
/// done." and the job's other last words never show.
struct PlateJobNotification: View {
    private let progress: PlateJobProgress
    private let onCancel: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    init(progress: PlateJobProgress, onCancel: @escaping () -> Void) {
        self.progress = progress
        self.onCancel = onCancel
    }

    var body: some View {
        let name = progress.name
        let status = switch progress.job {
        // ArrangeJob::process(): the name follows "Arranging" directly.
        case .arrange: catalog.translate("Arranging") + name
        case .orient: name.isEmpty ? catalog.translate("Orienting...") : catalog.format(OrcaText(msgid: "Orienting %1%", args: [name]))
        case .fillBed: name.isEmpty ? catalog.translate("Filling") : catalog.translate("Filling") + " " + name
        }
        OrcaProgressNotification(
            status,
            // ProgressBarNotification::render_bar(): the percent under the bar.
            detail: "\(progress.percent)%",
            progress: Float(progress.percent) / 100,
            cancelLabel: catalog.translate("Cancel"),
            onCancel: onCancel
        )
    }
}

/// NotificationType::ArrangeOngoing, "Arranging...", which ArrangeJob::prepare()
/// pushes: a regular notification, gone after its ten seconds
/// (get_standard_duration()) unless the arrangement's finalize() closes it
/// first, or its close button.
struct ArrangeOngoingNotification: View {
    private let job: Int64
    private let onClose: (Int64) -> Void
    @Environment(\.orcaCatalog) private var catalog

    init(job: Int64, onClose: @escaping (Int64) -> Void) {
        self.job = job
        self.onClose = onClose
    }

    var body: some View {
        OrcaNotification(onClose: { onClose(job) }) {
            OrcaNotificationText(catalog.translate("Arranging..."))
        }
        // LaunchedEffect(job)
        .task(id: job) {
            do { try await Task.sleep(for: .milliseconds(regularNotificationMillis)) } catch { return }
            onClose(job)
        }
    }
}

/// ArrangeJob::check_unprintable()'s warning (BBLPlateInfo) of the object [name], which has no area.
struct ZeroSizeObjectNotification: View {
    private let name: String
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    init(name: String, onClose: @escaping () -> Void) {
        self.name = name
        self.onClose = onClose
    }

    var body: some View {
        OrcaNotification(level: .warning, onClose: onClose) {
            OrcaNotificationText(catalog.format(OrcaText(msgid: "Object %s has zero size and can't be arranged.", args: [name])))
        }
    }
}

/// get_standard_duration() of RegularNotificationLevel: ten seconds.
private let regularNotificationMillis: Int64 = 10_000

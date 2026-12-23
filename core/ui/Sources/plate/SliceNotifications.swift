// Port of :core:ui plate/SliceNotifications.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// The labels of every notification in `content`, in the app's language:
/// OrcaSlicer's "Close" and "More", and the minimize button's own.
public struct ProvideOrcaNotificationLabels<Content: View>: View {
    private let content: Content
    @Environment(\.orcaCatalog) private var catalog

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content.environment(
            \.orcaNotificationLabels,
            OrcaNotificationLabels(
                close: catalog.translate("Close"),
                more: catalog.translate("More"),
                minimize: CoreUIStrings.notificationMinimize
            )
        )
    }
}

/// SlicingProgressNotification's completed state: the complete icon and
/// "Slice complete" in bold, for three seconds (get_duration()) after every slice
/// that went through (`completions` counts them), with its close button. A
/// slice that finished before the canvas showed is not announced again. It
/// stays composed while a slice runs (`sliceRunning`), when the progress takes
/// its place, so the slice that ends is announced. Hovering it starts its time
/// again (EState::Hovered); on a touch screen a touch does, so the daily tips
/// under it can be read.
public struct SliceCompletedNotification<Tips: View>: View {
    private let completions: Int
    private let sliceRunning: Bool
    private let tips: Tips
    @Environment(\.orcaCatalog) private var catalog

    public init(completions: Int, sliceRunning: Bool = false, @ViewBuilder tips: () -> Tips = { EmptyView() }) {
        self.completions = completions
        self.sliceRunning = sliceRunning
        self.tips = tips()
    }

    public var body: some View {
        SliceEndedNotification(count: completions, sliceRunning: sliceRunning, tips: tips) {
            HStack(alignment: .center, spacing: 0) {
                OrcaIconView(.notificationSlicingComplete, size: 24)
                OrcaNotificationText(catalog.translate("Slice complete"), emphasized: true)
                    .padding(.leading, 6)
            }
        }
    }
}

/// SlicingProgressNotification's cancelled state (set_slicing_progress_canceled()):
/// "Slicing Canceled" in bold for three seconds after every slice that was
/// cancelled (`cancellations` counts them), as the completed state shows.
public struct SliceCancelledNotification<Tips: View>: View {
    private let cancellations: Int
    private let sliceRunning: Bool
    private let tips: Tips
    @Environment(\.orcaCatalog) private var catalog

    public init(cancellations: Int, sliceRunning: Bool = false, @ViewBuilder tips: () -> Tips = { EmptyView() }) {
        self.cancellations = cancellations
        self.sliceRunning = sliceRunning
        self.tips = tips()
    }

    public var body: some View {
        SliceEndedNotification(count: cancellations, sliceRunning: sliceRunning, tips: tips) {
            OrcaNotificationText(catalog.translate("Slicing Canceled"), emphasized: true)
        }
    }
}

/// The slices that ended so, as SliceEndedNotification counts them: the count
/// it last announced, and since when it shows, its three seconds starting
/// again with every touch; nil while it does not show.
private final class SliceEndings {
    private var announced: Int
    var shownSince: ContinuousClock.Instant?

    init(_ count: Int) {
        announced = count
    }

    /// LaunchedEffect(count) and LaunchedEffect(shown, touches): a slice that
    /// ended so since the last is announced, for its three seconds.
    func shown(_ count: Int, at now: ContinuousClock.Instant) -> Bool {
        if count != announced {
            announced = count
            shownSince = now
        }
        guard let shownSince else { return false }
        return now < shownSince + .milliseconds(sliceEndedMillis)
    }
}

/// The completed and the cancelled state of SlicingProgressNotification, after every slice that ended so (`count`).
///
/// Its time runs while a slice hides it, as the Android version's effects do;
/// it shows while the time has not run out.
private struct SliceEndedNotification<Tips: View, Content: View>: View {
    let count: Int
    let sliceRunning: Bool
    let tips: Tips
    let content: Content
    @State private var endings: SliceEndings
    @State private var redraws = 0
    @GestureState private var touching = false

    init(count: Int, sliceRunning: Bool, tips: Tips, @ViewBuilder content: () -> Content) {
        self.count = count
        self.sliceRunning = sliceRunning
        self.tips = tips
        self.content = content()
        _endings = State(initialValue: SliceEndings(count))
    }

    var body: some View {
        let _ = redraws
        if endings.shown(count, at: .now) && !sliceRunning {
            OrcaNotification(onClose: { endings.shownSince = nil; redraws += 1 }, collapsible: false) {
                content
                // The daily tips stay under the completed and the cancelled state.
                tips
            }
            // Every touch, whatever takes it, starts the time again.
            .simultaneousGesture(DragGesture(minimumDistance: 0).updating($touching) { _, touching, _ in touching = true })
            .onChange(of: touching) {
                if touching {
                    endings.shownSince = .now
                    redraws += 1
                }
            }
            .task(id: endings.shownSince) {
                guard let since = endings.shownSince else { return }
                do { try await Task.sleep(until: since + .milliseconds(sliceEndedMillis), clock: .continuous) } catch { return }
                redraws += 1
            }
        }
    }
}

/// SlicingProgressNotification while a slice runs: its status and progress
/// with Cancel, and DailyTipsPanel under them (`showHints`, show_hints, and
/// its keeping). Every slice that begins draws another hint.
public struct SlicingNotification: View {
    private let job: AnyHashable
    private let title: String
    private let detail: String?
    private let progress: Float
    private let cancelLabel: String
    private let onCancel: () -> Void
    private let showHints: Bool
    private let onShowHints: (Bool) -> Void

    public init(
        job: AnyHashable,
        title: String,
        detail: String?,
        progress: Float,
        cancelLabel: String,
        onCancel: @escaping () -> Void,
        showHints: Bool,
        onShowHints: @escaping (Bool) -> Void
    ) {
        self.job = job
        self.title = title
        self.detail = detail
        self.progress = progress
        self.cancelLabel = cancelLabel
        self.onCancel = onCancel
        self.showHints = showHints
        self.onShowHints = onShowHints
    }

    public var body: some View {
        OrcaProgressNotification(
            title,
            detail: detail,
            progress: progress,
            cancelLabel: cancelLabel,
            onCancel: onCancel,
            below: {
                WidthAtMost(maxWidth: 280) {
                    DailyTipsPanel(expanded: showHints, onExpand: onShowHints)
                }
            }
        )
        .task(id: job) {
            if let count = OrcaHintsFile.loaded?.count { DailyTips.random(count) }
        }
    }
}

/// NotificationManager::push_exporting_finished_notification(): "Exported
/// successfully" and the file's `name`, for 20 seconds, with its close button.
/// Its "Open Folder." has no counterpart: Android has no common way to show the
/// folder of a document.
public struct ExportFinishedNotification: View {
    private let name: String
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(name: String, onClose: @escaping () -> Void) {
        self.name = name
        self.onClose = onClose
    }

    public var body: some View {
        OrcaNotification(onClose: onClose, collapsible: false) {
            OrcaNotificationText(catalog.translate("Exported successfully"))
            OrcaNotificationText(name)
        }
        .task(id: name) {
            do { try await Task.sleep(for: .milliseconds(exportFinishedMillis)) } catch { return }
            onClose()
        }
    }
}

/// NotificationManager::bbl_show_seqprintinfo_notification(): the plate prints
/// by object, so arranging it keeps the nozzle off the printed objects. It
/// stays until its close button.
public struct SeqPrintInfoNotification: View {
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    public var body: some View {
        OrcaNotification(onClose: onClose) {
            OrcaNotificationText(catalog.translate("Print By Object:\nWe suggest using auto-arrange to avoid collisions when printing."))
        }
    }
}

/// NotificationManager::push_simplify_suggestion_notification(): the object
/// `name` is slow to process; "Simplify model" opens the Simplify gizmo on it
/// (`onSimplify`) and closes the notification. It stays until then or its
/// close button.
public struct SimplifySuggestionNotification: View {
    private let name: String
    private let onSimplify: () -> Void
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(name: String, onSimplify: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.name = name
        self.onSimplify = onSimplify
        self.onClose = onClose
    }

    public var body: some View {
        OrcaNotification(onClose: onClose) {
            OrcaNotificationText(
                catalog.format(
                    OrcaText(
                        msgid: "Processing model '%1%' with more than 1M triangles could be slow. It is highly recommended to simplify the model.",
                        args: [name]
                    )
                )
            )
            OrcaNotificationLink(catalog.translate("Simplify model"), onClick: onSimplify)
        }
    }
}

/// The loads UpdatedItemsInfoNotification tells of: the count it told last,
/// and since when it shows; nil while it does not show.
private final class LoadReports {
    private var told: Int
    var shownSince: ContinuousClock.Instant?

    init(_ loads: Int) {
        told = loads
    }

    /// LaunchedEffect(loads): a load that told of cut parts since the last is told, for ten seconds.
    func shown(_ loads: Int, at now: ContinuousClock.Instant) -> Bool {
        if loads != told {
            told = loads
            shownSince = now
        }
        guard let shownSince else { return false }
        return now < shownSince + .milliseconds(updatedItemsInfoMillis)
    }
}

/// NotificationManager::UpdatedItemsInfoNotification of the objects a load
/// brought as parts of a cut object (`count`, 0 for none): "%1$d object was
/// loaded as a part of cut object.", for ten seconds after every load that
/// told of them (`loads`), with its close button. One that told before the
/// canvas showed is not told again.
public struct UpdatedItemsInfoNotification: View {
    private let count: Int
    private let loads: Int
    @State private var reports: LoadReports
    @State private var redraws = 0
    @Environment(\.orcaCatalog) private var catalog

    public init(count: Int, loads: Int) {
        self.count = count
        self.loads = loads
        _reports = State(initialValue: LoadReports(loads))
    }

    public var body: some View {
        let _ = redraws
        if reports.shown(loads, at: .now) && count > 0 {
            OrcaNotification(onClose: { reports.shownSince = nil; redraws += 1 }) {
                OrcaNotificationText(
                    catalog.format(
                        OrcaText(
                            msgid: "%1$d object was loaded as a part of cut object.",
                            args: [String(count)],
                            msgidPlural: "%1$d objects were loaded as parts of cut object.",
                            count: Int64(count)
                        )
                    )
                )
            }
            .task(id: reports.shownSince) {
                guard let since = reports.shownSince else { return }
                do { try await Task.sleep(until: since + .milliseconds(updatedItemsInfoMillis), clock: .continuous) } catch { return }
                redraws += 1
            }
        }
    }
}

/// NotificationType::PresetUpdateAvailable: "A new configuration is available. Update now?",
/// whose "More" opens MsgUpdateConfig (`onDetail`) and closes it. It stays
/// until then or its close button.
public struct ProfileUpdateAvailableNotification: View {
    private let onDetail: () -> Void
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(onDetail: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.onDetail = onDetail
        self.onClose = onClose
    }

    public var body: some View {
        OrcaNotification(onClose: onClose) {
            OrcaNotificationText(catalog.translate("A new configuration is available. Update now?"))
            OrcaNotificationLink(catalog.translate("More"), onClick: onDetail)
        }
    }
}

/// NotificationType::PresetUpdateFinished of a forced update: the `vendor`'s
/// configuration package and the `version` it was updated to, until its close
/// button.
public struct ProfileUpdateFinishedNotification: View {
    private let vendor: String
    private let version: String
    private let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    public init(vendor: String, version: String, onClose: @escaping () -> Void) {
        self.vendor = vendor
        self.version = version
        self.onClose = onClose
    }

    public var body: some View {
        OrcaNotification(onClose: onClose) {
            OrcaNotificationText(catalog.format(OrcaText(msgid: "Configuration package: %1% updated to %2%", args: [vendor, version])))
        }
    }
}

/// SlicingProgressNotification::get_duration() of the completed and the cancelled state.
private let sliceEndedMillis = 3_000

/// push_updated_item_info_notification()'s 10 seconds.
private let updatedItemsInfoMillis = 10_000

/// ExportFinishedNotification's 20 seconds, for a file that is not on a removable drive.
private let exportFinishedMillis = 20_000

/// NotificationManager::push_slicing_warning_notification(),
/// push_slicing_serious_warning_notification() and
/// push_slicing_error_notification() of the sliced plate: "Warning:",
/// "Serious warning:" or "Error:" above the text, and "Jump to [object]" when
/// the notice names an object that is still on the plate (`objectName`).
/// Closed, it stays away until the next slice pushes it again.
public struct SliceNoticeNotification: View {
    private let notice: SliceNotice
    private let objectName: String?
    private let onJumpTo: () -> Void
    @State private var closed = Remembered(false)
    @State private var redraws = 0
    @Environment(\.orcaCatalog) private var catalog

    public init(notice: SliceNotice, objectName: String?, onJumpTo: @escaping () -> Void) {
        self.notice = notice
        self.objectName = objectName
        self.onJumpTo = onJumpTo
    }

    public var body: some View {
        let keys: [AnyHashable?] = [notice]
        let _ = redraws
        if !closed.value(keys) {
            let (level, title): (OrcaNotificationLevel, String) = switch notice.level {
            case .warning: (.warning, catalog.translate("Warning:"))
            case .seriousWarning: (.seriousWarning, catalog.translate("Serious warning:"))
            case .error: (.error, catalog.translate("Error:"))
            }
            OrcaNotification(level: level, onClose: { closed.set(true, keys); redraws += 1 }) {
                OrcaNotificationText(title, emphasized: true)
                OrcaNotificationText(catalog.format(notice.text).trimEnd())
                if let objectName { OrcaNotificationLink(catalog.translate("Jump to") + " [\(objectName)]", onClick: onJumpTo) }
            }
        }
    }
}

/// The process names post-processing scripts (post_process), which the
/// desktop app runs on the G-code it exports and sends
/// (run_post_process_scripts()); the app cannot run them, and says so until
/// its close button, as a slicing warning.
public struct PostProcessSkippedNotification: View {
    @State private var closed = false
    @Environment(\.orcaCatalog) private var catalog

    public init() {}

    public var body: some View {
        if !closed {
            OrcaNotification(level: .warning, onClose: { closed = true }) {
                OrcaNotificationText(catalog.translate("Warning:"), emphasized: true)
                OrcaNotificationText(CoreUIStrings.postProcessSkipped)
            }
        }
    }
}

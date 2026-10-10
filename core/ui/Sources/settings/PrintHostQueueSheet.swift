// Port of :core:ui settings/PrintHostQueueSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// The way to the upload queue where the G-code is sent from: Orca's
/// PrintHostQueueDialog opens with Ctrl+J. While an upload goes out, a ring
/// around the button shows how far it got.
///
/// The ring is Material's CircularProgressIndicator as the Android version
/// draws it (ProgressRing): iOS's ProgressView shows no progress in a ring.
public struct PrintHostQueueButton: View {
    private let jobs: [PrintHostJob]
    private let onClick: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    public init(jobs: [PrintHostJob], onClick: @escaping () -> Void) {
        self.jobs = jobs
        self.onClick = onClick
    }

    public var body: some View {
        let colors = theme.colors
        let uploading = jobs.first { $0.state == .uploading }
        ZStack(alignment: .center) {
            if let uploading {
                ProgressRing(progress: Float(uploading.progress) / 100, color: colors.accent, trackColor: colors.separator)
                    .frame(width: 34, height: 34)
            } else if jobs.contains(where: { $0.state == .queued }) {
                ProgressRing(progress: nil, color: colors.accent, trackColor: .clear)
                    .frame(width: 34, height: 34)
            }
            OrcaIconButton(
                .printer,
                contentDescription: catalog.translate("Print host upload queue"),
                onClick: onClick,
                tint: jobs.contains { $0.state == .error } ? colors.error : colors.textSide
            )
        }
    }
}

/// PrintHostQueueDialog as a sheet on a phone, and as the dialog, 60 em wide
/// (wxSize(HEIGHT * em, WIDTH * em)), on a larger window: every upload since the app started, its
/// file, host and size, its status and progress; one that waits or goes out
/// can be cancelled, and one that failed shows its error message.
///
/// Shown while `isPresented`: on a phone a bottom sheet at half the screen or
/// all of it, on a larger window a dialog 600 points wide in its middle, as
/// tall as the queue within the window; a swipe down, or a tap beside the
/// dialog, is `onDismiss`. The error is iOS's alert over it. `above` is what
/// the caller shows over the sheet, such as PrintHostJobsReport: iOS presents
/// an alert or a sheet over this one only from within it.
public struct PrintHostQueueSheet<Above: ViewModifier>: ViewModifier {
    let isPresented: Bool
    let jobs: [PrintHostJob]
    let onCancel: (Int) -> Void
    let onDismiss: () -> Void
    let above: Above

    public init(isPresented: Bool, jobs: [PrintHostJob], onCancel: @escaping (Int) -> Void, onDismiss: @escaping () -> Void, above: Above) {
        self.isPresented = isPresented
        self.jobs = jobs
        self.onCancel = onCancel
        self.onDismiss = onDismiss
        self.above = above
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(isPresented: isPresented, onDismissRequest: onDismiss, dialogWidth: queueDialogWidth) {
            PrintHostQueueContent(jobs: jobs, onCancel: onCancel)
                .modifier(above)
        }
    }
}

extension PrintHostQueueSheet where Above == EmptyModifier {
    public init(isPresented: Bool, jobs: [PrintHostJob], onCancel: @escaping (Int) -> Void, onDismiss: @escaping () -> Void) {
        self.init(isPresented: isPresented, jobs: jobs, onCancel: onCancel, onDismiss: onDismiss, above: EmptyModifier())
    }
}

extension View {
    /// PrintHostQueueSheet while `isPresented`.
    public func printHostQueueSheet(isPresented: Bool, jobs: [PrintHostJob], onCancel: @escaping (Int) -> Void, onDismiss: @escaping () -> Void) -> some View {
        modifier(PrintHostQueueSheet(isPresented: isPresented, jobs: jobs, onCancel: onCancel, onDismiss: onDismiss))
    }

    /// PrintHostQueueSheet while `isPresented`, with what the caller shows over it.
    public func printHostQueueSheet<Above: ViewModifier>(
        isPresented: Bool,
        jobs: [PrintHostJob],
        onCancel: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void,
        above: Above
    ) -> some View {
        modifier(PrintHostQueueSheet(isPresented: isPresented, jobs: jobs, onCancel: onCancel, onDismiss: onDismiss, above: above))
    }
}

private struct PrintHostQueueContent: View {
    let jobs: [PrintHostJob]
    let onCancel: (Int) -> Void
    @State private var shownError: [OrcaText]?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Print host upload queue"))
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.head16)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // The newest first, where the user just sent it.
                    ForEach(jobs.reversed(), id: \.id) { job in
                        JobRow(job: job, onCancel: { onCancel(job.id) }, onShowError: { shownError = job.error })
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .printHostErrorDialog(error: shownError, onDismiss: { shownError = nil })
    }
}

/// A row of the queue: the ID, Filename, Host, Size, Status and Progress columns.
private struct JobRow: View {
    let job: PrintHostJob
    let onCancel: () -> Void
    let onShowError: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(job.id). \(job.uploadPath)")
                        .foregroundStyle(colors.text)
                        .font(theme.typography.body14)
                        .lineLimit(1)
                    Text(job.host + " · " + sizeText(job.size) + " · " + statusText(job, catalog))
                        .foregroundStyle(job.state == .error ? colors.error : colors.textSide)
                        .font(theme.typography.body12)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if job.state.cancellable {
                    OrcaIconButton(.notificationClose, contentDescription: catalog.translate("Cancel upload"), onClick: onCancel)
                } else if job.state == .error {
                    OrcaButton(catalog.translate("Show error message"), onClick: onShowError, style: .regular, size: .compact)
                }
            }
            if job.state == .uploading {
                OrcaLinearProgress(progress: Float(job.progress) / 100, color: colors.accent, trackColor: colors.separator)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// set_state(): the Status column, with the Progress column's percentage while the file goes out.
private func statusText(_ job: PrintHostJob, _ catalog: OrcaCatalog) -> String {
    switch job.state {
    case .queued: catalog.translate("Queued")
    case .uploading: catalog.translate("Uploading") + " \(job.progress)%"
    case .error: catalog.translate("Error")
    case .cancelled: catalog.translate("Canceled")
    case .completed: catalog.translate("Completed")
    }
}

/// append_job(): the file's size as "%.2fMB", "unknown" when it could not be read.
private func sizeText(_ size: Int64) -> String { size < 0 ? "unknown" : formatFixed(Double(size) / 1024.0 / 1024.0, 2) + "MB" }

/// show_error() of an upload: on_error()'s "Error uploading to print host:" and the host's message.
///
/// iOS's alert, shown while `error` is set: "Error", the message, and OK.
public struct PrintHostErrorDialog: ViewModifier {
    let error: [OrcaText]?
    let onDismiss: () -> Void

    public init(error: [OrcaText]?, onDismiss: @escaping () -> Void) {
        self.error = error
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.modifier(UploadErrorAlert(value: error, error: { $0 }, onDismiss: onDismiss))
    }
}

extension View {
    /// PrintHostErrorDialog while `error` is set.
    public func printHostErrorDialog(error: [OrcaText]?, onDismiss: @escaping () -> Void) -> some View {
        modifier(PrintHostErrorDialog(error: error, onDismiss: onDismiss))
    }
}

/// PrintHostErrorDialog of the error `value` holds, while `value` is set; a
/// value of its own tells apart two uploads that failed with the same words.
private struct UploadErrorAlert<Value: Equatable>: ViewModifier {
    let value: Value?
    let error: (Value) -> [OrcaText]
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.dialogAlert(catalog.translate("Error"), value: value) { _ in
            Button(catalog.translate("OK"), action: onDismiss)
        } message: { value in
            Text(catalog.format(error(value)))
        }
    }
}

/// What the queue's ends do on the screen, once each: an upload that failed
/// shows its error (PrintHostQueueDialog::on_error()), one that went through
/// runs `onCompleted` — the Device tab, a page the host opens — as
/// PrintHostJobQueue::priv::perform_job() does, and a cancelled one is only
/// noted.
///
/// The error is iOS's alert, which waits for a sheet over the view to close.
public struct PrintHostJobsReport: ViewModifier {
    let jobs: [PrintHostJob]
    let onAcknowledge: (Int) -> Void
    let onCompleted: (PrintHostJob) -> Void

    public init(jobs: [PrintHostJob], onAcknowledge: @escaping (Int) -> Void, onCompleted: @escaping (PrintHostJob) -> Void) {
        self.jobs = jobs
        self.onAcknowledge = onAcknowledge
        self.onCompleted = onCompleted
    }

    public func body(content: Content) -> some View {
        let ended = jobs.first { !$0.reported && !$0.state.cancellable }
        content
            .task(id: EndedKey(id: ended?.id, state: ended?.state)) {
                guard let job = ended else { return }
                switch job.state {
                case .completed:
                    onAcknowledge(job.id)
                    onCompleted(job)
                case .cancelled:
                    onAcknowledge(job.id)
                default:
                    break
                }
            }
            // The job itself is the alert's value: two uploads may fail with the same words.
            .modifier(UploadErrorAlert(value: ended?.state == .error ? ended : nil, error: \.error) {
                if let ended { onAcknowledge(ended.id) }
            })
    }
}

extension View {
    /// PrintHostJobsReport of `jobs`.
    public func printHostJobsReport(jobs: [PrintHostJob], onAcknowledge: @escaping (Int) -> Void, onCompleted: @escaping (PrintHostJob) -> Void) -> some View {
        modifier(PrintHostJobsReport(jobs: jobs, onAcknowledge: onAcknowledge, onCompleted: onCompleted))
    }
}

/// LaunchedEffect(ended?.id, ended?.state)
private struct EndedKey: Hashable {
    let id: Int?
    let state: PrintHostJobState?
}

/// PrintHostQueueDialog: HEIGHT (60) em wide.
private let queueDialogWidth: CGFloat = 600

/// Material 3's CircularProgressIndicator as the Android version draws it
/// around the queue's button: a 2 point ring, the progress from the top in
/// `color` and, past a gap, the rest of the track in `trackColor`, with round
/// ends; without a progress (nil), an arc that turns.
private struct ProgressRing: View {
    let progress: Float?
    let color: Color
    let trackColor: Color
    @State private var turning = false

    var body: some View {
        let stroke = StrokeStyle(lineWidth: ringStroke, lineCap: .round)
        if let progress {
            let value = CGFloat(min(max(progress, 0), 1))
            GeometryReader { geometry in
                // CircularIndicatorTrackGapSize, widened by the round ends, as a part of the circle.
                let gap = min(value, (4 + ringStroke) / (.pi * max(geometry.size.width - ringStroke, 1)))
                ZStack {
                    if value + gap < 1 - gap {
                        Circle().trim(from: value + gap, to: 1 - gap).stroke(trackColor, style: stroke)
                    }
                    Circle().trim(from: 0, to: value).stroke(color, style: stroke)
                }
                .rotationEffect(.degrees(-90))
            }
            .padding(ringStroke / 2)
            .accessibilityElement()
            .accessibilityValue(Text(Double(value), format: .percent.precision(.fractionLength(0))))
        } else {
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(color, style: stroke)
                .rotationEffect(.degrees(turning ? 270 : -90))
                .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: turning)
                .padding(ringStroke / 2)
                .onAppear { turning = true }
        }
    }
}

/// strokeWidth = 2.dp of the ring.
private let ringStroke: CGFloat = 2

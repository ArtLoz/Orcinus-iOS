// Port of :feature:home HomeScreen.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// iOS: the Android version's OpenDocument launcher is iOS's document
/// picker, whose document becomes a reference by the `documentReference`
/// environment value the app's root sets. LifecycleResumeEffect is the page
/// appearing and the app coming back to the front while it shows.
struct HomeRoute: View {
    let viewModel: HomeViewModel
    let onShowPrepare: () -> Void
    // GUI_App::load_project()'s file dialog.
    @State private var openPicking = false
    @Environment(\.documentReference) private var documentReference
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let viewModel = self.viewModel
        let onShowPrepare = self.onShowPrepare
        let state = viewModel.state
        HomeScreen(
            state: state,
            onNewProject: { viewModel.newProject() },
            onOpenProject: { if viewModel.mayOpenProject() { openPicking = true } },
            onOpenRecent: { viewModel.openRecent($0) },
            onRemove: { viewModel.remove($0) },
            onClearAll: { viewModel.clearAll() }
        )
        // LaunchedEffect(viewModel)
        .task(id: ObjectIdentifier(viewModel)) {
            for await _ in viewModel.showPrepare { onShowPrepare() }
        }
        // The page asks for the list whenever it shows (get_recent_projects).
        .onAppear { viewModel.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { viewModel.refresh() }
        }
        .fileImporter(isPresented: $openPicking, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { viewModel.openProject(documentReference(url)) }
        }
        .settingsNoticeDialog(dialog: state.message, onDismiss: { viewModel.dismissMessage() })
    }
}

/// homepage/index.html: the "Recent" board, the only one the left board has
/// without Orca's cloud, with "New Project" and "Open Project" over the
/// recently opened files, which show their pictures, names and times. A long
/// press opens a file's context menu, as the right button does.
///
/// iOS: the grid's items that span its lines are rows over it; the context
/// menu is iOS's, which a long press opens.
private struct HomeScreen: View {
    let state: HomeUiState
    let onNewProject: () -> Void
    let onOpenProject: () -> Void
    let onOpenRecent: (RecentFile) -> Void
    let onRemove: (RecentFile) -> Void
    let onClearAll: () -> Void
    @Environment(\.orcaWebText) private var text
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let missing = catalog.translate("File is missing")
        let remove = text("t88", "clear")
        ZStack(alignment: .top) {
            // The safe area keeps the grid off the home indicator and the screen's sides.
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // The sidebar's button stands in the corner, as over the other tabs.
                    Text(text("t28", "recent"))
                        .foregroundStyle(colors.text)
                        .font(theme.typography.head18)
                        .orcaFirstLine()
                        .padding(.leading, OrcaSidebarToggleSpace - 16)
                        .frame(height: OrcaSidebarToggleSpace)
                    HStack(alignment: .top, spacing: 12) {
                        MenuItem(icon: "homepage_i4", title: text("t31", "new project"), description: text("t32", "create new project"), onClick: onNewProject)
                        MenuItem(icon: "homepage_i5", title: text("t33", "open project"), description: "3mf", onClick: onOpenProject)
                    }
                    .frame(maxWidth: menuMaxWidth)
                    HStack(spacing: 0) {
                        Text(text("t35", "recent open"))
                            .foregroundStyle(colors.text)
                            .font(theme.typography.head16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        // UpdateRecentClearBtnDisplay(): only while there are files.
                        if !state.files.isEmpty {
                            OrcaButton(text("t12", "Clear all"), onClick: onClearAll, style: .regular)
                        }
                    }
                    .padding(.top, 12)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: fileMinWidth), spacing: 12, alignment: .top)], spacing: 12) {
                        ForEach(state.files, id: \.document.value) { file in
                            RecentFileItem(
                                file: file,
                                time: file.missing ? missing : file.modified.map(formatTime) ?? "",
                                removeText: remove,
                                onOpen: { onOpenRecent(file) },
                                onRemove: { onRemove(file) }
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            if state.loading {
                IndeterminateLinearProgress(color: colors.accent, trackColor: colors.accentSubtle)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.window)
    }
}

/// A .MenuItem of #MenuArea: its picture, its name and what it does. It
/// takes the width it is given, as the Android version's weight(1f) gives it.
private struct MenuItem: View {
    /// R.drawable.homepage_<name>, in Resources/HomeImages.xcassets.
    let icon: String
    let title: String
    let description: String
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shape = theme.shapes.window
        Button(action: onClick) {
            HStack(spacing: 0) {
                Image(icon, bundle: .module)
                    .resizable()
                    .scaledToFit()
                    .frame(width: menuIconSize, height: menuIconSize)
                    .accessibilityHidden(true)
                Spacer()
                    .frame(width: 12)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .foregroundStyle(colors.text)
                        .font(theme.typography.head15)
                        .lineLimit(2)
                    Text(description)
                        .foregroundStyle(colors.textDimmed)
                        .font(theme.typography.body13)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(shape.strokeBorder(colors.border, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.clickable(in: shape))
    }
}

/// A .FileItem of #FileList: its picture, or the page's own (img/d.png), its name and its time.
private struct RecentFileItem: View {
    let file: RecentFile
    let time: String
    let removeText: String
    let onOpen: () -> Void
    let onRemove: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                colors.buttonBackground
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        Group {
                            if let thumbnail = file.thumbnail {
                                Image(uiImage: thumbnail).resizable()
                            } else {
                                Image("homepage_d", bundle: .module).resizable()
                            }
                        }
                        .scaledToFill()
                        .accessibilityHidden(true)
                    }
                    .clipShape(thumbnailShape)
                    // The whole item takes the tap, and the picture, the card that shows, ripples.
                    .indication(in: thumbnailShape)
                Text(file.name)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .lineLimit(1)
                    .padding(.top, 6)
                Text(time)
                    .foregroundStyle(colors.textDimmed)
                    .font(theme.typography.body12)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(theme.shapes.compact)
        }
        .buttonStyle(.orcaPlain)
        // #recnet_context_menu: "Remove"; "Open Containing Folder" has no place on Android.
        .orcaContextMenu {
            OrcaMenuItem(removeText, onClick: onRemove)
        }
    }
}

/// wxDateTime::FormatISOCombined(' ') of the local time.
@MainActor
private func formatTime(_ millis: Int64) -> String { timeFormat.string(from: Date(timeIntervalSince1970: Double(millis) / 1000)) }

/// DateTimeFormatter.ofPattern() in the zone of the device when it is made, with Java's digits and calendar.
@MainActor
private let timeFormat: DateFormatter = {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.calendar = Calendar(identifier: .gregorian)
    format.timeZone = TimeZone.current
    format.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return format
}()

/// .FileItem is 184 px wide on the desktop; a phone fits two in a row.
private let fileMinWidth: CGFloat = 150
private let menuMaxWidth: CGFloat = 560
private let menuIconSize: CGFloat = 40
private let thumbnailShape = RoundedRectangle(cornerRadius: 8, style: .circular)

// MARK: - iOS

/// Material 3's indeterminate LinearProgressIndicator as the Android version
/// draws it: a 4 point line with round ends, two bars running along it in
/// `color` over the track in `trackColor`, 4 points and the round ends apart,
/// one cycle of 1.8 seconds after another. It fills the width it is given.
/// The same as feature/prepare's SimplifyPanel draws, which keeps it private.
private struct IndeterminateLinearProgress: View {
    let color: Color
    let trackColor: Color

    var body: some View {
        let color = color
        let trackColor = trackColor
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: linearAnimationDuration)
            Canvas { context, size in
                let strokeWidth = size.height
                let y = size.height / 2
                // drawLinearIndicator(): a line between two fractions, its round ends kept inside.
                func line(_ startFraction: CGFloat, _ endFraction: CGFloat, _ lineColor: Color) {
                    guard abs(endFraction - startFraction) > 0 else { return }
                    let cap = strokeWidth / 2
                    let start = min(max(startFraction * size.width, cap), size.width - cap)
                    let end = min(max(endFraction * size.width, cap), size.width - cap)
                    var path = Path()
                    path.move(to: CGPoint(x: start, y: y))
                    path.addLine(to: CGPoint(x: end, y: y))
                    context.stroke(path, with: .color(lineColor), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round))
                }
                let firstLineHead = keyframe(time, 0, 0.750, (0.2, 0, 0.8, 1))
                let firstLineTail = keyframe(time, 0.333, 0.850, (0.4, 0, 1, 1))
                let secondLineHead = keyframe(time, 1.000, 0.567, (0, 0, 0.65, 1))
                let secondLineTail = keyframe(time, 1.267, 0.533, (0.1, 0, 0.45, 1))
                // LinearIndicatorTrackGapSize, widened by the round ends.
                let gap = (4 + strokeWidth) / size.width
                if firstLineHead < 1 - gap {
                    line(firstLineHead > 0 ? firstLineHead + gap : 0, 1, trackColor)
                }
                if firstLineHead - firstLineTail > 0 {
                    line(firstLineHead, firstLineTail, color)
                }
                if firstLineTail > gap {
                    line(secondLineHead > 0 ? secondLineHead + gap : 0, firstLineTail < 1 ? firstLineTail - gap : 1, trackColor)
                }
                if secondLineHead - secondLineTail > 0 {
                    line(secondLineHead, secondLineTail, color)
                }
                if secondLineTail > gap {
                    line(0, secondLineTail < 1 ? secondLineTail - gap : 1, trackColor)
                }
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// The value of one of the indicator's keyframe animations at `time` of the
/// cycle: 0 until `delay`, then 0 to 1 over `duration` along the cubic Bézier
/// `easing` (CubicBezierEasing), then 1.
private func keyframe(_ time: Double, _ delay: Double, _ duration: Double, _ easing: (Double, Double, Double, Double)) -> CGFloat {
    if time <= delay { return 0 }
    if time >= delay + duration { return 1 }
    let fraction = (time - delay) / duration
    let (a, b, c, d) = easing
    func bezier(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        3 * (1 - t) * (1 - t) * t * p1 + 3 * (1 - t) * t * t * p2 + t * t * t
    }
    // The curve's parameter whose x is the fraction, by bisection: x grows with it.
    var low = 0.0
    var high = 1.0
    for _ in 0..<24 {
        let middle = (low + high) / 2
        if bezier(middle, a, c) < fraction { low = middle } else { high = middle }
    }
    return CGFloat(bezier((low + high) / 2, b, d))
}

/// LinearAnimationDuration of Material 3's indicator, in seconds.
private let linearAnimationDuration = 1.8

// Port of :feature:about TroubleshootScreen.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import SwiftUI
import UIKit

/// What the Troubleshoot Center's buttons do.
final class TroubleshootActions {
    let toggleSystem: () -> Void
    let copySystem: (String) -> Void
    let openUrl: (String) -> Void
    let pack: () -> Void
    let cleanSystemProfiles: () -> Void
    let exportProfilesOverview: () -> Void
    let setLogLevel: (String) -> Void

    init(
        toggleSystem: @escaping () -> Void,
        copySystem: @escaping (String) -> Void,
        openUrl: @escaping (String) -> Void,
        pack: @escaping () -> Void,
        cleanSystemProfiles: @escaping () -> Void,
        exportProfilesOverview: @escaping () -> Void,
        setLogLevel: @escaping (String) -> Void
    ) {
        self.toggleSystem = toggleSystem
        self.copySystem = copySystem
        self.openUrl = openUrl
        self.pack = pack
        self.cleanSystemProfiles = cleanSystemProfiles
        self.exportProfilesOverview = exportProfilesOverview
        self.setLogLevel = setLogLevel
    }
}

/// OrcaSlicer's Troubleshoot Center (GUI_App::troubleshoot()) as a page: its
/// message boxes over it, and its file dialogs the system's document picker.
/// No of the save question closes the page so the project can be reviewed, as
/// the desktop dialog closes.
///
/// iOS: the file dialogs are iOS's exports, which create the document the
/// pack or the overview is then written into (documentLaunches); Copy puts
/// the text on the pasteboard.
struct TroubleshootRoute<Logo: View>: View {
    let viewModel: TroubleshootViewModel
    let logo: () -> Logo
    let onBack: () -> Void
    /// The file dialog that waits to show, or for its document.
    @State private var launch: DocumentLaunch?
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let state = viewModel.state
        let packPicker = DocumentLauncher(contract: .createDocument(mimeType: zipMimeType), launches: $launch) { documents in
            viewModel.picked(.pack, documents.first)
        }
        let overviewPicker = DocumentLauncher(contract: .createDocument(mimeType: jsonMimeType), launches: $launch) { documents in
            viewModel.picked(.profilesOverview, documents.first)
        }
        TroubleshootScreen(
            state: state,
            logLevel: viewModel.logLevel,
            logo: logo,
            actions: TroubleshootActions(
                toggleSystem: { viewModel.toggleSystem() },
                copySystem: { text in UIPasteboard.general.string = text },
                openUrl: { openInBrowser(openURL, $0) },
                pack: { viewModel.pack() },
                cleanSystemProfiles: { viewModel.cleanSystemProfiles() },
                exportProfilesOverview: { viewModel.exportProfilesOverview() },
                setLogLevel: { viewModel.setLogLevel($0) }
            )
        )
        .documentLaunches($launch)
        .onChange(of: state.picker, initial: true) {
            guard let picker = viewModel.state.picker else { return }
            viewModel.pickerShown()
            switch picker.target {
            case .pack: packPicker.launch(picker.name)
            case .profilesOverview: overviewPicker.launch(picker.name)
            }
        }
        .troubleshootMessage(prompt: state.prompt) { prompt in
            switch prompt {
            case .saveChanges:
                TroubleshootMessageContent(
                    title: catalog.translate("Save"),
                    text: catalog.translate("The current project has unsaved changes. Would you like to save before continuing?") + "\n\n" +
                        AboutStrings.troubleshootReviewProject,
                    buttons: [
                        (catalog.translate("Yes"), { viewModel.answerSaveChanges(true) }),
                        (catalog.translate("No"), {
                            viewModel.answerSaveChanges(false)
                            onBack()
                        }),
                        (catalog.translate("Cancel"), { viewModel.answerSaveChanges(false) }),
                    ]
                )
            case .noProject:
                TroubleshootMessageContent(
                    title: nil,
                    text: AboutStrings.troubleshootNoProject,
                    buttons: [(catalog.translate("OK"), { viewModel.packWithoutProject() })]
                )
            case .cleanSystemProfiles:
                TroubleshootMessageContent(
                    title: catalog.translate("Restart Required"),
                    text: AboutStrings.troubleshootCleanNextStart + "\n" + catalog.translate("Do you want to continue?"),
                    buttons: [
                        (catalog.translate("OK"), { viewModel.answerCleanSystemProfiles(true) }),
                        (catalog.translate("Cancel"), { viewModel.answerCleanSystemProfiles(false) }),
                    ]
                )
            case .cleanFailed:
                TroubleshootMessageContent(
                    title: catalog.translate("Error"),
                    text: AboutStrings.troubleshootCleanFailed,
                    buttons: [(catalog.translate("OK"), { viewModel.dismissPrompt() })]
                )
            case .exported(let exported):
                TroubleshootMessageContent(
                    title: nil,
                    text: exported.written ? catalog.translate("Export successful") : AboutStrings.troubleshootExportFailed,
                    buttons: [(catalog.translate("OK"), { viewModel.dismissPrompt() })]
                )
            }
        }
    }
}

/// TroubleshootDialog's two columns: side by side on a large window, as the
/// desktop dialog has them (left_sizer and right_sizer), and one after the
/// other otherwise: the logo, the version and the system information first,
/// then Information, Profiles and More.
struct TroubleshootScreen<Logo: View>: View {
    let state: TroubleshootUiState
    let logLevel: String?
    let logo: () -> Logo
    let actions: TroubleshootActions
    @Environment(\.orcaWindowLayout) private var layout

    var body: some View {
        let sideBySide = layout == .expanded
        AboutPage(title: AboutStrings.troubleshootTitle) {
            if state.busy {
                BusyIndicator()
                    .pageContent()
            }
            if sideBySide {
                HStack(alignment: .top, spacing: 0) {
                    SystemHeader(system: state.system, shown: state.systemShown, logo: logo, actions: actions)
                        .frame(width: leftColumnWidth)
                    VStack(spacing: 0) {
                        TroubleshootSections(state: state, logLevel: logLevel, actions: actions)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                }
                .frame(maxWidth: leftColumnWidth + OrcaPageWidth.text)
            } else {
                SystemHeader(system: state.system, shown: state.systemShown, logo: logo, actions: actions)
                    .pageContent()
                VStack(spacing: 0) {
                    TroubleshootSections(state: state, logLevel: logLevel, actions: actions)
                }
                .pageContent()
            }
        }
    }
}

/// The right column of the dialog: Information, Profiles and More.
private struct TroubleshootSections: View {
    let state: TroubleshootUiState
    let logLevel: String?
    let actions: TroubleshootActions
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        SectionTitle(catalog.translate("Information"))
        BodyText(AboutStrings.troubleshootInfoNeeded)
        BodyText(AboutStrings.troubleshootInfoPack)
        BodyText(AboutStrings.troubleshootInfoExamples)
        HStack(spacing: 0) {
            if let url = state.reportIssueUrl {
                OrcaLink(AboutStrings.troubleshootReportIssue, onClick: { actions.openUrl(url) })
            }
            Spacer(minLength: 0)
            OrcaButton(AboutStrings.troubleshootPack + dots, onClick: actions.pack, style: .regular, enabled: !state.busy)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .pageContent()

        SectionTitle(AboutStrings.troubleshootProfiles)
        let cleaned = state.profiles?.systemCleaned == true
        ActionRow(
            title: AboutStrings.troubleshootCleanSystem,
            details: cleaned ? AboutStrings.troubleshootCleanPending : AboutStrings.troubleshootCleanSystemTip
        ) {
            OrcaButton(
                AboutStrings.troubleshootClean,
                onClick: actions.cleanSystemProfiles,
                style: .regular,
                enabled: state.profiles != nil && !cleaned
            )
        }
        ActionRow(title: AboutStrings.troubleshootLoadedProfiles, details: AboutStrings.troubleshootLoadedProfilesTip) {
            OrcaButton(
                catalog.translate("Export") + dots,
                onClick: actions.exportProfilesOverview,
                style: .regular,
                enabled: state.profiles != nil && !state.busy
            )
        }
        ProfileCountsTable(profiles: state.profiles)

        SectionTitle(catalog.translate("More"))
        let labels = LinkedHashMap(AppConfigKeys.logSeverityLevels.map { ($0, catalog.translate($0)) })
        ActionRow(title: AboutStrings.troubleshootLogLevel) {
            OrcaComboBox(
                items: AppConfigKeys.logSeverityLevels,
                selected: logLevel ?? "",
                label: { labels[$0] ?? $0 },
                onSelect: actions.setLogLevel,
                enabled: logLevel != nil
            )
            .frame(width: comboWidth)
        }
    }
}

/// The left column of the dialog: logo, version, the build's commit, and the system information with Hide/Show and Copy.
private struct SystemHeader<Logo: View>: View {
    let system: SystemInformation?
    let shown: Bool
    let logo: () -> Logo
    let actions: TroubleshootActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(spacing: 0) {
            logo()
            if let system {
                Text(system.version)
                    .font(theme.typography.head20)
                    .foregroundStyle(colors.text)
                    .padding(.top, 12)
                Text(AboutStrings.appEngine(system.engine))
                    .font(theme.typography.body14)
                    .foregroundStyle(colors.textSide)
                if let build = system.build, let buildUrl = system.buildUrl {
                    OrcaButton(build, onClick: { actions.openUrl(buildUrl) }, style: .regular, size: .compact)
                        .padding(.top, 4)
                }
                let lines = shown ? system.lines : [system.osType]
                ForEach(lines.indices, id: \.self) { index in
                    Text(lines[index])
                        .font(theme.typography.body13)
                        .foregroundStyle(colors.text)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)
                }
                HStack(spacing: 0) {
                    OrcaButton(catalog.translate(shown ? "Hide" : "Show"), onClick: actions.toggleSystem, style: .regular)
                    Spacer(minLength: 0)
                    OrcaButton(catalog.translate("Copy"), onClick: { actions.copySystem(system.text) }, style: .regular)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
            } else {
                Loading()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 24)
    }
}

/// A line of the right column: its label, what it does, and its control.
private struct ActionRow<Control: View>: View {
    let title: String
    let details: String?
    @ViewBuilder let control: () -> Control
    @Environment(\.orcaTheme) private var theme

    init(title: String, details: String? = nil, @ViewBuilder control: @escaping () -> Control) {
        self.title = title
        self.details = details
        self.control = control
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(theme.typography.body15)
                    .foregroundStyle(theme.colors.text)
                if let details {
                    Text(details)
                        .font(theme.typography.body12)
                        .foregroundStyle(theme.colors.textSide)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 12)
            control()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .pageContent()
    }
}

/// create_item_loaded_profiles(): Active / System + User of the printers, filaments and processes.
private struct ProfileCountsTable: View {
    let profiles: ProfilesOverview?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if let profiles {
            VStack(spacing: 0) {
                CountsRow(
                    label: "",
                    cells: [AboutStrings.troubleshootActive, "", catalog.translate("System"), "", catalog.translate("User")],
                    header: true
                )
                Rectangle()
                    .fill(theme.colors.separator)
                    .frame(height: 1)
                    .padding(.vertical, 4)
                CountsRow(label: AboutStrings.troubleshootPrinters, cells: profiles.printers.cells())
                CountsRow(label: catalog.translate("Filaments"), cells: profiles.filaments.cells())
                CountsRow(label: AboutStrings.troubleshootProcesses, cells: profiles.processes.cells())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .pageContent()
        } else {
            Loading()
        }
    }
}

private extension ProfileCounts {
    func cells() -> [String] { [String(active), "/", String(system), "+", String(user)] }
}

private struct CountsRow: View {
    let label: String
    let cells: [String]
    var header = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let typography = theme.typography
        // A heading longer than its column ("Пользовательские") breaks over two lines with a hyphen.
        let style = header ? typography.body12 : typography.body14
        HStack(spacing: 0) {
            Text(label)
                .font(typography.body14)
                .foregroundStyle(colors.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(cells.indices, id: \.self) { index in
                // Every other cell is the "/" or "+" between the counts.
                let separator = index % 2 == 1
                Text(header && !separator ? hyphenated(cells[index], appLocale()) : cells[index])
                    .font(separator ? typography.body12 : style)
                    .foregroundStyle(header || separator ? colors.textSide : colors.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(header ? 2 : 1)
                    .frame(width: separator ? separatorWidth : countWidth)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
    }
}

/// iOS: Compose's Hyphens.Auto, which SwiftUI's Text has not: a soft hyphen
/// wherever the system's hyphenation of `locale` would break a word of
/// `text`, so a word too long for its line breaks there with a hyphen.
private func hyphenated(_ text: String, _ locale: Locale) -> String {
    let string = text as NSString
    let language = locale as CFLocale
    guard CFStringIsHyphenationAvailableForLocale(language) else { return text }
    var units = Array(text.utf16)
    var before = string.length
    while before > 0 {
        let location = CFStringGetHyphenationLocationBeforeIndex(string, before, CFRange(location: 0, length: string.length), 0, language, nil)
        if location == kCFNotFound || location <= 0 || location >= before { break }
        // From the end, so the places still to come keep their indices.
        units.insert(softHyphen, at: location)
        before = location
    }
    return String(decoding: units, as: UTF16.self)
}

/// U+00AD SOFT HYPHEN, which shows only where the line breaks.
private let softHyphen: UInt16 = 0xAD

/// The message of a TroubleshootMessage: its title, text and buttons.
private struct TroubleshootMessageContent {
    let title: String?
    let text: String
    let buttons: [(String, () -> Void)]
}

/// A MessageDialog of the dialog: three buttons stack in the desktop's order, two stand side by side.
///
/// iOS's alert, shown while `prompt` is set, with the message `content` gives
/// for it. The last of two or three buttons is the alert's cancel button,
/// which iOS puts before the other of two and under the others of three, where
/// Android's dialog has its dismiss button and its Cancel. The text is in the
/// alert's own colour, where Android writes an error (`error`) in the error colour;
/// the alert closes with its buttons alone, which Android's back button does
/// as their Cancel (`onDismiss`), and a tap outside it does not, as on Android.
private struct TroubleshootMessage: ViewModifier {
    let prompt: TroubleshootPrompt?
    let content: (TroubleshootPrompt) -> TroubleshootMessageContent
    /// The prompt shown last, whose title the alert keeps while it goes away.
    @State private var shown: TroubleshootPrompt?

    func body(content view: Content) -> some View {
        view
            .dialogAlert((prompt ?? shown).flatMap { content($0).title } ?? "", value: prompt) { prompt in
                let buttons = content(prompt).buttons
                ForEach(buttons.indices, id: \.self) { index in
                    Button(buttons[index].0, role: buttons.count > 1 && index == buttons.count - 1 ? .cancel : nil, action: buttons[index].1)
                }
            } message: { prompt in
                Text(content(prompt).text)
            }
            .onChange(of: prompt, initial: true) {
                if let prompt { shown = prompt }
            }
    }
}

private extension View {
    /// TroubleshootMessage while `prompt` is set.
    func troubleshootMessage(prompt: TroubleshootPrompt?, content: @escaping (TroubleshootPrompt) -> TroubleshootMessageContent) -> some View {
        modifier(TroubleshootMessage(prompt: prompt, content: content))
    }
}

/// LinearProgressIndicator without a progress: a segment in the accent colour
/// that sweeps along a track, which iOS's ProgressView does not draw.
private struct BusyIndicator: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        TimelineView(.animation) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: busyPeriod) / busyPeriod
            Canvas { context, size in
                let y = size.height / 2
                func line(_ start: CGFloat, _ end: CGFloat, _ color: Color) {
                    var path = Path()
                    path.move(to: CGPoint(x: start, y: y))
                    path.addLine(to: CGPoint(x: end, y: y))
                    context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: size.height, lineCap: .round))
                }
                let cap = size.height / 2
                line(cap, size.width - cap, colors.separator)
                // The segment enters at the start and leaves at the end, a third of the track long.
                let segment = size.width / 3
                let head = CGFloat(phase) * (size.width + segment)
                let start = min(max(head - segment, cap), size.width - cap)
                let end = min(max(head, cap), size.width - cap)
                if end > start { line(start, end, colors.accent) }
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityLabel(Text(AboutStrings.loading))
    }
}

/// The time the busy indicator's segment takes along the track.
private let busyPeriod = 1.8

// GUI_App's dots, which follow the label of a button that opens a file dialog.
private let dots = "..."
private let zipMimeType = "application/zip"
private let jsonMimeType = "application/json"
private let comboWidth: CGFloat = 140

/// The left column (left_sizer) beside the right one, whose texts TroubleshootDialog wraps at 400 px.
private let leftColumnWidth: CGFloat = 320
private let countWidth: CGFloat = 72
private let separatorWidth: CGFloat = 16

private let previewSystem = SystemInformation(
    version: "Orcinus 0.1.0",
    engine: "2.4.2",
    build: "8500fcd",
    buildUrl: "https://github.com/OrcaSlicer/OrcaSlicer/commit/8500fcd",
    lines: ["iOS 18.6", "iPhone16,2", "Local Build", "7.5 GB RAM"],
    osType: "iOS",
    text: ""
)

#Preview("Troubleshoot Center", traits: .fixedLayout(width: 400, height: 1400)) {
    troubleshootPreview()
        .orcinusTheme(darkTheme: false)
}

#Preview("Troubleshoot Center dark", traits: .fixedLayout(width: 400, height: 1400)) {
    troubleshootPreview()
        .orcinusTheme(darkTheme: true)
}

@MainActor
private func troubleshootPreview() -> some View {
    NavigationStack {
        TroubleshootScreen(
            state: TroubleshootUiState(
                system: previewSystem,
                reportIssueUrl: "https://example.org/issues/new",
                profiles: ProfilesOverview(
                    printers: ProfileCounts(active: 1, system: 12, user: 1),
                    filaments: ProfileCounts(active: 48, system: 950, user: 2),
                    processes: ProfileCounts(active: 15, system: 420, user: 0),
                    json: "{}"
                )
            ),
            logLevel: "warning",
            logo: { EmptyView() },
            actions: TroubleshootActions(
                toggleSystem: {},
                copySystem: { _ in },
                openUrl: { _ in },
                pack: {},
                cleanSystemProfiles: {},
                exportProfilesOverview: {},
                setLogLevel: { _ in }
            )
        )
    }
}

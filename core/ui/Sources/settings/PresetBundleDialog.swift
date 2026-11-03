// Port of :core:ui settings/PresetBundleDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// OrcaSlicer's PresetBundleDialog, which its top menu opens as "Preset
/// Bundle": the bundles the user has — those an import brought (an
/// .orca_bundle or .orca_printer with its bundle_structure.json) and those
/// OrcaCloud keeps — with their name, type, version and update, and under them
/// the presets of the selected one, the first at the start. A long press on a
/// bundle opens the page's context menu (its right click), whose "Delete
/// bundle" asks first. The page's own words stay English, as the desktop page
/// does not translate them.
///
/// Shown while `isPresented`: on a phone a cover of the whole screen, on a
/// larger window a sheet of 860 × 700 points in its middle, with Cancel in its
/// bar and Close under the lists; on a larger window a swipe down, or a tap
/// beside it, closes it. The menu is iOS's, at the bundle's row; the question
/// and the failure are iOS's alerts.
public struct PresetBundleDialog: ViewModifier {
    let isPresented: Bool
    let load: @MainActor () async -> PresetBundlesOutcome
    let delete: @MainActor (String) async -> PresetBundlesOutcome
    let onDismiss: () -> Void

    public init(
        isPresented: Bool,
        load: @escaping @MainActor () async -> PresetBundlesOutcome,
        delete: @escaping @MainActor (String) async -> PresetBundlesOutcome,
        onDismiss: @escaping () -> Void
    ) {
        self.isPresented = isPresented
        self.load = load
        self.delete = delete
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        // PresetBundleDialog::PresetBundleDialog(): SetSize(FromDIP(wxSize(820, 660))), its two
        // panes one over the other as there.
        content.orcaFullScreenDialog(isPresented: isPresented, onDismissRequest: onDismiss, width: 860, height: 700) {
            PresetBundleContent(load: load, delete: delete, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// PresetBundleDialog while `isPresented`.
    public func presetBundleDialog(
        isPresented: Bool,
        load: @escaping @MainActor () async -> PresetBundlesOutcome,
        delete: @escaping @MainActor (String) async -> PresetBundlesOutcome,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(PresetBundleDialog(isPresented: isPresented, load: load, delete: delete, onDismiss: onDismiss))
    }
}

private struct PresetBundleContent: View {
    let load: @MainActor () async -> PresetBundlesOutcome
    let delete: @MainActor (String) async -> PresetBundlesOutcome
    let onDismiss: () -> Void
    @State private var outcome: PresetBundlesOutcome?
    @State private var selectedId: String?
    @State private var menu: PresetBundleInfo?
    @State private var deleting: PresetBundleInfo?
    @State private var failed = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let bundles: [PresetBundleInfo] = if case .success(let success)? = outcome { success.bundles } else { [] }
        // autoSelectFirstBundle(): the bundle selected before while it is there, else the first.
        let selected = bundles.first { $0.id == selectedId } ?? bundles.first
        FullScreenDialog {
            FullScreenDialogTopBar(
                title: "Preset Bundle",
                okEnabled: false,
                onCancel: onDismiss,
                onOk: {},
                showOk: false
            )
            // The top pane: Name, Type, Version and Update.
            HeaderRow {
                Cell(width: statusWidth) { EmptyView() }
                HeaderText(text: "Name")
                    .frame(maxWidth: .infinity, alignment: .leading)
                HeaderText(text: "Type")
                    .frame(width: typeWidth, alignment: .leading)
                HeaderText(text: "Version")
                    .frame(width: versionWidth, alignment: .leading)
                HeaderText(text: "Update")
                    .frame(width: updateWidth, alignment: .leading)
            }
            Group {
                switch outcome {
                case nil:
                    ProgressView()
                        .tint(colors.accent)
                        .padding(16)
                case .failure(let failure)?:
                    Text(failure.message)
                        .foregroundStyle(colors.error)
                        .font(theme.typography.body13)
                        .padding(16)
                case .success(let success)?:
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(success.bundles, id: \.id) { bundle in
                                BundleRow(
                                    bundle: bundle,
                                    selected: bundle.id == selected?.id,
                                    onSelect: { selectedId = bundle.id },
                                    onMenu: {
                                        selectedId = bundle.id
                                        // The menu of a subscribed bundle unsubscribes it, which needs OrcaCloud;
                                        // "Open folder in explorer" has no explorer to open on a phone.
                                        if bundle.type != .subscribed { menu = bundle }
                                    }
                                )
                                // Under the row it was opened on.
                                .orcaContextMenu(expanded: menu?.id == bundle.id, position: .zero, onDismissRequest: { menu = nil }) {
                                    OrcaMenuItem("Delete bundle", onClick: { deleting = bundle })
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
            // The bottom pane: the selected bundle's printers, filaments and processes.
            HeaderRow {
                HeaderText(text: "Name")
                    .frame(maxWidth: .infinity, alignment: .leading)
                HeaderText(text: "Type")
                    .frame(width: typeWidth, alignment: .leading)
            }
            let rows: [(String, String)] = selected.map { bundle in
                bundle.printers.map { ($0, "Printer") } + bundle.filaments.map { ($0, "Filament") } + bundle.processes.map { ($0, "Process") }
            } ?? []
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows.indices, id: \.self) { index in
                        let (name, type) = rows[index]
                        HStack(alignment: .top, spacing: 0) {
                            BodyText(text: name)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            BodyText(text: type)
                                .frame(width: typeWidth, alignment: .leading)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                OrcaButton("Close", onClick: onDismiss, style: .regular)
            }
            .padding(12)
        }
        .task { outcome = await load() }
        // PresetBundleDialog::DeleteBundle(): wxYES_NO | wxNO_DEFAULT | wxICON_WARNING.
        .settingsQuestionDialog(dialog: deleting.map { _ in deleteBundle }) { yes in
            let bundle = deleting
            deleting = nil
            if yes, let bundle {
                Task { @MainActor in
                    switch await delete(bundle.id) {
                    case .success(let result): outcome = .success(result)
                    case .failure: failed = true
                    }
                }
            }
        }
        .settingsNoticeDialog(dialog: failed ? removeFailed : nil, onDismiss: { failed = false })
    }
}

private let deleteBundle = SettingsDialog(
    id: "delete_bundle",
    icon: .warning,
    title: [OrcaText(msgid: "Delete Bundle")],
    text: [OrcaText(msgid: "Delete selected bundle from folder and all presets loaded from it?")],
    question: true,
    yes: nil,
    no: nil
)

private let removeFailed = SettingsDialog(
    id: "remove_bundle",
    icon: .error,
    title: [OrcaText(msgid: "Remove Bundle")],
    text: [OrcaText(msgid: "Failed to remove bundle.")],
    question: false,
    yes: nil,
    no: nil
)

/// renderTop()'s row: the status icon (an update, or a bundle OrcaCloud
/// refuses), the name, the type, the version and "Update", which only OrcaCloud
/// makes available. A tap selects the bundle, a long press opens its menu.
private struct BundleRow: View {
    let bundle: PresetBundleInfo
    let selected: Bool
    let onSelect: () -> Void
    let onMenu: () -> Void
    /// combinedClickable's press, which the long press's own gesture reports.
    @State private var pressed = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            Cell(width: statusWidth) {
                if bundle.unauthorized {
                    StatusIcon(mark: "!", tooltip: unauthorizedTooltip, color: colors.error)
                } else if bundle.updateAvailable {
                    StatusIcon(mark: "↑", tooltip: updateTooltip, color: colors.accent)
                }
            }
            BodyText(text: bundle.name)
                .frame(maxWidth: .infinity, alignment: .leading)
            BodyText(text: bundle.type.label)
                .frame(width: typeWidth, alignment: .leading)
            BodyText(text: bundle.version)
                .frame(width: versionWidth, alignment: .leading)
            // sendUpdateBundleCommand() asks OrcaCloud, for which the app has no
            // account, so no bundle here ever has an update to take.
            OrcaButton(
                "Update",
                onClick: {},
                style: .regular,
                size: .compact,
                enabled: !bundle.unauthorized && bundle.updateAvailable
            )
            .frame(width: updateWidth, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? colors.accentSubtle : Color.clear)
        .contentShape(Rectangle())
        .indication(pressed: pressed)
        .onTapGesture(perform: onSelect)
        .onLongPressGesture(perform: onMenu, onPressingChanged: { pressed = $0 })
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct HeaderRow<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            content
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.colors.tabBar)
    }
}

private struct Cell<Content: View>: View {
    let width: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .leading) {
            content
        }
        .frame(width: width, alignment: .leading)
    }
}

private struct HeaderText: View {
    let text: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.onTabBar)
            // Body13 in bold is Head13.
            .font(theme.typography.head13)
            .lineLimit(1)
    }
}

private struct BodyText: View {
    let text: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(text)
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.body13)
            .lineLimit(1)
    }
}

private struct StatusIcon: View {
    let mark: String
    let tooltip: String
    let color: Color
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(mark)
            .foregroundStyle(color)
            // Body13 in bold is Head13.
            .font(theme.typography.head13)
            .accessibilityLabel(tooltip)
    }
}

/// index.js's tooltips of the status icons.
private let updateTooltip = "Update available"
private let unauthorizedTooltip = "Unauthorized bundle"

private let statusWidth: CGFloat = 16
private let typeWidth: CGFloat = 72
private let versionWidth: CGFloat = 64
private let updateWidth: CGFloat = 76

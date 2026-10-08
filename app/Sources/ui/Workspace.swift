import CoreDesignSystem
import CoreUI
import FeaturePrepare
import FeaturePreview
import FeatureSidebar
import SwiftUI

/// The workspace's tabs, in the order of MainFrame's notebook.
enum WorkspaceTab: Hashable, CaseIterable {
    case home
    case prepare
    case preview
    /// MainFrame::show_device(): the Device tab, after the preview.
    case device
    /// MainFrame's Project tab (ProjectPanel), after the device.
    case project
}

/// OrcaSlicer's tab bar over the feature destinations, and its sidebar, which
/// Prepare and Preview share. On a phone the sidebar is a drawer over the
/// whole screen; in a wide window it is docked under the tab bar. Features do
/// not know each other; the workspace opens Preview when a slice finishes, and
/// Prepare when a project is created or opened, as OrcaSlicer does.
///
/// Every tab stays alive while another one shows, so the 3D views of Prepare
/// and Preview keep their scenes; the Android version keeps Prepare under the
/// other tabs of its back stack, which iOS's tab bar does not have.
struct Workspace: View {
    let container: AppContainer
    let onOpenPage: (AppPage) -> Void
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaCatalog) private var catalog
    // GUI_App::on_init_inner() selects the Home tab first (MainFrame::tpHome);
    // -OrcinusTab <tab> opens another one, for screenshots in the simulator.
    @State private var shownTab: WorkspaceTab = Self.launchTab ?? .home
    @State private var sidebarVisible = false
    /// How many times Prepare was switched to from another tab, which its page counts its shows by.
    @State private var prepareShown = 0
    /// The assembly view of Prepare is open, which hides the tab bar's tools as OrcaSlicer does.
    @State private var assemblyShown = false

    private var tabs: [OrcaTab] {
        [
            // MainFrame's Home tab has its icon alone.
            OrcaTab("", icon: .tabHomeActive, description: catalog.translate("Home")),
            OrcaTab(PrepareStrings.prepareTitle, icon: .tab3dActive),
            OrcaTab(PreviewStrings.previewTitle, icon: .tabPreviewActive),
            // MainFrame::show_device(): the Device tab, after the preview.
            OrcaTab(catalog.translate("Device"), icon: .tabMonitorActive),
            // MainFrame's Project tab (ProjectPanel), after the device.
            OrcaTab(catalog.translate("Project"), icon: .tabAuxiliaryActive),
        ]
    }

    var body: some View {
        OrcaSidebarLayout(
            layout: layout,
            sidebarVisible: $sidebarVisible,
            toggleDescription: sidebarVisible ? SidebarStrings.collapseSidebar : SidebarStrings.expandSidebar
        ) {
            OrcaTabBar(
                tabs: tabs,
                selectedIndex: WorkspaceTab.allCases.firstIndex(of: shownTab) ?? 0,
                onSelect: { select(WorkspaceTab.allCases[$0]) },
                fillWidth: layout == .compact
            )
        } sidebar: {
            SidebarPlaceholder(onOpenAbout: {
                // The drawer of a phone is closed when the page comes back.
                if layout == .compact { sidebarVisible = false }
                onOpenPage(.about)
            })
        } content: {
            ZStack {
                ForEach(WorkspaceTab.allCases, id: \.self) { tab in
                    let shown = tab == shownTab
                    page(tab)
                        .opacity(shown ? 1 : 0)
                        .allowsHitTesting(shown)
                        .accessibilityHidden(!shown)
                }
            }
        }
        // The sidebar is docked open in a wide window and closed on a phone,
        // whenever the window changes between them.
        .onChange(of: layout, initial: true) { sidebarVisible = layout == .wide }
    }

    @ViewBuilder
    private func page(_ tab: WorkspaceTab) -> some View {
        switch tab {
        case .prepare:
            prepareEntry(
                createViewModel: { [container] in container.prepareViewModel() },
                shown: prepareShown,
                // A slice the page asks for shows its result in Preview, as the desktop's Slice button does.
                onSliceRequested: { select(.preview) },
                onOpenSidebar: { sidebarVisible = true },
                onAssemblyViewChange: { assemblyShown = $0 }
            )
        case .preview:
            // Drawn only while it shows, as the Android version's back stack
            // keeps Preview's entry only then: what it set up (the File menu's
            // toolpaths export, an upload's alert, its sheets) goes with it.
            if shownTab == .preview {
                previewEntry(
                    createViewModel: { [container] in container.previewViewModel() },
                    onSliceRequested: {},
                    onOpenDevice: { select(.device) },
                    onOpenPrepare: { select(.prepare) }
                )
            } else {
                TabPlaceholder(tab: tab)
            }
        default:
            TabPlaceholder(tab: tab)
        }
    }

    private static var launchTab: WorkspaceTab? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-OrcinusTab"), index + 1 < arguments.count else { return nil }
        return WorkspaceTab.allCases.first { "\($0)" == arguments[index + 1] }
    }

    private func select(_ tab: WorkspaceTab) {
        if tab == .prepare, shownTab != .prepare { prepareShown += 1 }
        shownTab = tab
    }
}

/// The sidebar until stage M2 brings PlateSidebar.
private struct SidebarPlaceholder: View {
    let onOpenAbout: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "Sidebar")
                .font(theme.typography.head14)
                .foregroundStyle(theme.colors.text)
            OrcaButton("About", onClick: onOpenAbout, style: .regular)
            Spacer()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A tab until its feature arrives.
private struct TabPlaceholder: View {
    let tab: WorkspaceTab
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(verbatim: "\(tab)")
            .font(theme.typography.body14)
            .foregroundStyle(theme.colors.textSide)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(tab == .prepare || tab == .preview ? theme.colors.canvas : theme.colors.window)
    }
}

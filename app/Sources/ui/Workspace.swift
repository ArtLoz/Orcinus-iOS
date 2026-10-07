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
    // GUI_App::on_init_inner() selects the Home tab first (MainFrame::tpHome).
    @State private var shownTab: WorkspaceTab = .home
    @State private var sidebarVisible = false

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
                onSelect: { shownTab = WorkspaceTab.allCases[$0] },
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
                    TabPlaceholder(tab: tab)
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

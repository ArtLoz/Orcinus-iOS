import CoreDesignSystem
import SwiftUI

/// A page opened over the whole window on top of the workspace, as the Android
/// version's keys of the root back stack (AboutNavKey, PreferencesNavKey, ...).
/// The pages arrive with their features; `about` stands for them meanwhile.
enum AppPage: Hashable {
    case about
}

/// The app: the workspace at the root of a navigation stack, and pages pushed
/// over the whole window on top of it. The workspace stays alive under them,
/// so its 3D view keeps its OpenGL context and scene, as the Android version's
/// PageOverlaySceneStrategy keeps the workspace composed under a page. The
/// pages have the system's navigation bar in the colours of OrcaSlicer's tab
/// bar, which OrcaPageTopBar draws on Android, and its back gesture.
struct OrcinusApp: View {
    let container: AppContainer
    @State private var backStack: [AppPage] = []

    var body: some View {
        NavigationStack(path: $backStack) {
            Workspace(container: container, onOpenPage: { backStack.append($0) })
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AppPage.self) { page in
                    OrcaPage(title: page.title) {
                        PagePlaceholder(page: page)
                    }
                }
        }
    }
}

private extension AppPage {
    var title: String {
        switch self {
        case .about: "About"
        }
    }
}

/// A page over the workspace: the Android version's OrcaPageTopBar is iOS's
/// navigation bar, in the tab bar's colours, with the system's back button.
struct OrcaPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.window)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(theme.colors.tabBar, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

private struct PagePlaceholder: View {
    let page: AppPage
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(verbatim: "\(page)")
            .font(theme.typography.body14)
            .foregroundStyle(theme.colors.textSide)
    }
}

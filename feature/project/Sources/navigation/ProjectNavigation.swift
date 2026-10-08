// Port of :feature:project navigation/ProjectNavigation.kt of the Android version.

import SwiftUI

/// OrcaSlicer's Project tab (MainFrame::tpProject): ProjectPanel.
///
/// iOS: the key of the page in the app's navigation, where the Android
/// version's Navigation 3 back stack holds it. The workspace's tabs are no
/// back stack on iOS: the app shows the page in its Project tab
/// (Workspace's WorkspaceTab.project).
public struct ProjectNavKey: Hashable, Sendable, Codable {
    public init() {}
}

/// Registers the Project tab; [createViewModel] builds its view model from the app's dependencies.
///
/// iOS: the page itself, which the workspace places in its Project tab, as
/// the Android version's NavDisplay draws the entry of ProjectNavKey. The view
/// model is made once, the first time the page is drawn, and lives as long as
/// the page, as Navigation 3's entry keeps it in its ViewModelStore. The
/// documents the editor's file dialog hands it become references by the
/// `documentReference` environment value the app's root sets.
@MainActor
public func projectEntry(createViewModel: @escaping @MainActor () -> ProjectViewModel) -> some View {
    ProjectEntry(createViewModel: createViewModel)
}

/// The entry of ProjectNavKey: ProjectRoute with the view model its store keeps.
private struct ProjectEntry: View {
    let createViewModel: @MainActor () -> ProjectViewModel
    /// viewModel { createViewModel() }
    @State private var store = ViewModelStore()

    var body: some View {
        ProjectRoute(viewModel: store.viewModel(createViewModel))
    }
}

/// The ViewModelStore of the entry: the view model made the first time it is asked for, kept after.
@MainActor
private final class ViewModelStore {
    private var made: ProjectViewModel?

    func viewModel(_ create: @MainActor () -> ProjectViewModel) -> ProjectViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

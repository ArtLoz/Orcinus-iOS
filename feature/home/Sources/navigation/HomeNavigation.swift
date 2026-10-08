// Port of :feature:home navigation/HomeNavigation.kt of the Android version.

import SwiftUI

/// OrcaSlicer's Home tab (MainFrame::tpHome): the home page (WebViewPanel).
///
/// iOS: the key of the page in the app's navigation, where the Android
/// version's Navigation 3 back stack holds it. The workspace's tabs are no
/// back stack on iOS: the app shows the page in its Home tab
/// (Workspace's WorkspaceTab.home).
public struct HomeNavKey: Hashable, Sendable, Codable {
    public init() {}
}

/// Registers the Home tab; [createViewModel] builds its view model from the
/// app's dependencies, and [onShowPrepare] shows the Prepare tab, where a
/// project that could not be opened tells why.
///
/// iOS: the page itself, which the workspace places in its Home tab, as the
/// Android version's NavDisplay draws the entry of HomeNavKey. The view model
/// is made once, the first time the page is drawn, and lives as long as the
/// page, as Navigation 3's entry keeps it in its ViewModelStore. The document
/// the page's file dialog hands it becomes a reference by the
/// `documentReference` environment value the app's root sets.
@MainActor
public func homeEntry(createViewModel: @escaping @MainActor () -> HomeViewModel, onShowPrepare: @escaping () -> Void) -> some View {
    HomeEntry(createViewModel: createViewModel, onShowPrepare: onShowPrepare)
}

/// The entry of HomeNavKey: HomeRoute with the view model its store keeps.
private struct HomeEntry: View {
    let createViewModel: @MainActor () -> HomeViewModel
    let onShowPrepare: () -> Void
    /// viewModel { createViewModel() }
    @State private var store = ViewModelStore()

    var body: some View {
        HomeRoute(viewModel: store.viewModel(createViewModel), onShowPrepare: onShowPrepare)
    }
}

/// The ViewModelStore of the entry: the view model made the first time it is asked for, kept after.
@MainActor
private final class ViewModelStore {
    private var made: HomeViewModel?

    func viewModel(_ create: @MainActor () -> HomeViewModel) -> HomeViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

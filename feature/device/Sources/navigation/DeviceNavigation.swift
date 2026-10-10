// Port of :feature:device navigation/DeviceNavigation.kt of the Android version.

import SwiftUI

/// OrcaSlicer's Device tab: the page of the printer's host.
///
/// iOS: the key of the page in the app's navigation, where the Android
/// version's Navigation 3 back stack holds it. The workspace's tabs are no
/// back stack on iOS: the app shows the page in its Device tab
/// (Workspace's WorkspaceTab.device).
public struct DeviceNavKey: Hashable, Sendable, Codable {
    public init() {}
}

/// Registers the Device tab; [createViewModel] builds its view model from the app's dependencies.
///
/// iOS: the page itself, which the workspace places in its Device tab, as the
/// Android version's NavDisplay draws the entry of DeviceNavKey. The view
/// model is made once, the first time the page is drawn, and lives as long as
/// the page, as Navigation 3's entry keeps it in its ViewModelStore.
@MainActor
public func deviceEntry(createViewModel: @escaping @MainActor () -> DeviceViewModel) -> some View {
    DeviceEntry(createViewModel: createViewModel)
}

/// The entry of DeviceNavKey: DeviceRoute with the view model its store keeps.
private struct DeviceEntry: View {
    let createViewModel: @MainActor () -> DeviceViewModel
    /// viewModel { createViewModel() }
    @State private var store = ViewModelStore()

    var body: some View {
        DeviceRoute(viewModel: store.viewModel(createViewModel))
    }
}

/// The ViewModelStore of the entry: the view model made the first time it is asked for, kept after.
@MainActor
private final class ViewModelStore {
    private var made: DeviceViewModel?

    func viewModel(_ create: @MainActor () -> DeviceViewModel) -> DeviceViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

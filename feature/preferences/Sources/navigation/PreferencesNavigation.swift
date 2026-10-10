// Port of :feature:preferences navigation/PreferencesNavigation.kt of the Android version.

import SwiftUI

/// OrcaSlicer's Preferences, opened over the whole window.
public struct PreferencesNavKey: Hashable, Sendable, Codable {
    public init() {}
}

/// Registers the Preferences page. [createViewModel] builds its view model from
/// the app's dependencies; [onBack] closes the page, and [onOpenNetworkTest]
/// opens the Network Test its "Network test" offers.
///
/// iOS: the page of PreferencesNavKey, which the app's navigationDestination
/// draws, as Navigation 3 draws the entry of the key. The view model is made
/// the first time the page is drawn and goes with the page, as the entry's
/// ViewModelStore keeps it. The navigation bar's back button and gesture close
/// the page, which is what `onBack` does on Android. The page covers the
/// workspace, which stays alive under it, as the desktop app opens its dialog
/// over the plater, so it needs no overlayPageMetadata.
@MainActor
public func preferencesEntry(
    createViewModel: @escaping @MainActor () -> PreferencesViewModel,
    onBack: @escaping () -> Void,
    onOpenNetworkTest: @escaping () -> Void = {}
) -> some View {
    PreferencesEntry(createViewModel: createViewModel, onBack: onBack, onOpenNetworkTest: onOpenNetworkTest)
}

/// The entry of PreferencesNavKey: PreferencesRoute with the view model its store keeps.
private struct PreferencesEntry: View {
    let createViewModel: @MainActor () -> PreferencesViewModel
    let onBack: () -> Void
    let onOpenNetworkTest: () -> Void
    /// viewModel { createViewModel() }
    @State private var store = ViewModelStore()

    var body: some View {
        PreferencesRoute(viewModel: store.viewModel(createViewModel), onBack: onBack, onOpenNetworkTest: onOpenNetworkTest)
    }
}

/// The ViewModelStore of the entry: the view model made the first time it is asked for, kept after.
@MainActor
private final class ViewModelStore {
    private var made: PreferencesViewModel?

    func viewModel(_ create: @MainActor () -> PreferencesViewModel) -> PreferencesViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

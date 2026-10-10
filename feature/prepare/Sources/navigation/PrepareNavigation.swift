// Port of :feature:prepare navigation/PrepareNavigation.kt of the Android version.

import CoreModel
import SwiftUI

/// OrcaSlicer's Prepare page: the plate and the settings used to slice it.
///
/// iOS: the key of the page in the app's navigation, where the Android
/// version's Navigation 3 back stack holds it. The workspace's tabs are no
/// back stack on iOS: the app shows the page in its Prepare tab, which it
/// keeps alive under the others (Workspace's WorkspaceTab.prepare).
public struct PrepareNavKey: Hashable, Sendable, Codable {
    public init() {}
}

/// Registers the Prepare page. [createViewModel] builds its view model from the
/// app's dependencies; [onSliceRequested] runs before a slice starts.
///
/// iOS: the page itself, which the workspace places in its Prepare tab, as
/// the Android version's NavDisplay draws the entry of PrepareNavKey. The view
/// model is made once, the first time the page is drawn, and lives as long as
/// the page, as Navigation 3's entry keeps it in its ViewModelStore. The
/// documents the page's pickers hand it become references by the
/// `documentReference` environment value the app's root sets. The workspace
/// keeps the page under its other tabs, where the Android version's back stack
/// composes it only while it shows, so it tells the page whether it is the
/// tab shown (`visible`): the page takes OrcaSlicer's keys, and its canvas the
/// keyboard focus, only then.
@MainActor
public func prepareEntry(
    createViewModel: @escaping @MainActor () -> PrepareViewModel,
    /// How many times the workspace switched to the page, which then shows the 3D view.
    shown: Int = 0,
    onSliceRequested: @escaping () -> Void,
    onOpenSidebar: @escaping () -> Void = {},
    /// A setting a validation notification jumps to opens on its tab's page.
    onOpenSetting: @escaping (SearchOption) -> Void = { _ in },
    /// The object menus' "Edit in Parameter Table": the table opens on the row of the item, or on none.
    onOpenObjectTable: @escaping (SettingsItem?) -> Void = { _ in },
    /// The assembly view shows in the 3D view's place, or no longer (Plater::is_view3D_shown()).
    onAssemblyViewChange: @escaping (Bool) -> Void = { _ in },
    /// iOS: the page is the workspace's tab shown.
    visible: Bool = true
) -> some View {
    PrepareEntry(
        createViewModel: createViewModel,
        shown: shown,
        onSliceRequested: onSliceRequested,
        onOpenSidebar: onOpenSidebar,
        onOpenSetting: onOpenSetting,
        onOpenObjectTable: onOpenObjectTable,
        onAssemblyViewChange: onAssemblyViewChange,
        visible: visible
    )
}

/// The entry of PrepareNavKey: PrepareRoute with the view model its store keeps.
private struct PrepareEntry: View {
    let createViewModel: @MainActor () -> PrepareViewModel
    let shown: Int
    let onSliceRequested: () -> Void
    let onOpenSidebar: () -> Void
    let onOpenSetting: (SearchOption) -> Void
    let onOpenObjectTable: (SettingsItem?) -> Void
    let onAssemblyViewChange: (Bool) -> Void
    let visible: Bool
    /// viewModel { createViewModel() }
    @State private var store = ViewModelStore()

    var body: some View {
        PrepareRoute(
            viewModel: store.viewModel(createViewModel),
            shown: shown,
            onSliceRequested: onSliceRequested,
            onOpenSidebar: onOpenSidebar,
            onOpenSetting: onOpenSetting,
            onOpenObjectTable: onOpenObjectTable,
            onAssemblyViewChange: onAssemblyViewChange,
            visible: visible
        )
    }
}

/// The ViewModelStore of the entry: the view model made the first time it is asked for, kept after.
@MainActor
private final class ViewModelStore {
    private var made: PrepareViewModel?

    func viewModel(_ create: @MainActor () -> PrepareViewModel) -> PrepareViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

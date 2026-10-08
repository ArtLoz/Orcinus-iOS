// Port of :feature:preview navigation/PreviewNavigation.kt of the Android version.

import CoreModel
import SwiftUI

/// OrcaSlicer's Preview page: the result of slicing the plate.
///
/// iOS: the key of the page in the app's navigation, where the Android
/// version's Navigation 3 back stack holds it. The workspace's tabs are no
/// back stack on iOS: the app shows the page in its Preview tab
/// (Workspace's WorkspaceTab.preview).
public struct PreviewNavKey: Hashable, Sendable, Codable {
    public init() {}
}

/// Registers the Preview page. [createViewModel] builds its view model from the
/// app's dependencies; [onSliceRequested] runs before a slice starts.
///
/// iOS: the page itself, which the workspace places in its Preview tab, as
/// the Android version's NavDisplay draws the entry of PreviewNavKey. The view
/// model is made once, the first time the page is drawn, and lives as long as
/// the page, as Navigation 3's entry keeps it in its ViewModelStore. The
/// documents the page's file dialogs create become references by the
/// `documentReference` environment value the app's root sets.
@MainActor
public func previewEntry(
    createViewModel: @escaping @MainActor () -> PreviewViewModel,
    onSliceRequested: @escaping () -> Void,
    /// MainFrame::request_select_tab(tpMonitor), once an upload went through with "Switch to Device tab after upload.".
    onOpenDevice: @escaping () -> Void = {},
    /// select_tab(MainFrame::tp3DEditor) of a slicing notification's "Jump to".
    onOpenPrepare: @escaping () -> Void = {},
    /// Sidebar::jump_to_option() of a validation error's "Jump to": the page of the setting it names.
    onOpenSetting: @escaping (SearchOption) -> Void = { _ in }
) -> some View {
    PreviewEntry(
        createViewModel: createViewModel,
        onSliceRequested: onSliceRequested,
        onOpenDevice: onOpenDevice,
        onOpenPrepare: onOpenPrepare,
        onOpenSetting: onOpenSetting
    )
}

/// The entry of PreviewNavKey: PreviewRoute with the view model its store keeps.
private struct PreviewEntry: View {
    let createViewModel: @MainActor () -> PreviewViewModel
    let onSliceRequested: () -> Void
    let onOpenDevice: () -> Void
    let onOpenPrepare: () -> Void
    let onOpenSetting: (SearchOption) -> Void
    /// viewModel { createViewModel() }
    @State private var store = ViewModelStore()

    var body: some View {
        PreviewRoute(
            viewModel: store.viewModel(createViewModel),
            onSliceRequested: onSliceRequested,
            onOpenDevice: onOpenDevice,
            onOpenPrepare: onOpenPrepare,
            onOpenSetting: onOpenSetting
        )
    }
}

/// The ViewModelStore of the entry: the view model made the first time it is asked for, kept after.
@MainActor
private final class ViewModelStore {
    private var made: PreviewViewModel?

    func viewModel(_ create: @MainActor () -> PreviewViewModel) -> PreviewViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

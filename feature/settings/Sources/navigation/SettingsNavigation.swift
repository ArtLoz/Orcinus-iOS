// Port of :feature:settings navigation/SettingsNavigation.kt of the Android version.

import CoreModel
import SwiftUI

/// The settings of one preset kind, opened over the whole window from the
/// sidebar. [option] is the setting the search found, which the page opens on
/// its [page] and marks (Tab::activate_option). EditFilamentPresetDialog opens
/// the filament tab on [editedPreset] of the filament [editingFilament]
/// (ParamsDialog::set_editing_filament_id()), which it edits alone.
///
/// iOS: the key of the page in the app's navigation stack. It is not Codable:
/// Kotlin's key is @Serializable for Navigation 3 to save the back stack,
/// which the app's stack does not do, and PresetKind is not Codable.
public struct PresetSettingsNavKey: Hashable, Sendable {
    public var kind: PresetKind
    public var option: String?
    public var page: String?
    public var editingFilament: String?
    public var editedPreset: String?

    public init(kind: PresetKind, option: String? = nil, page: String? = nil, editingFilament: String? = nil, editedPreset: String? = nil) {
        self.kind = kind
        self.option = option
        self.page = page
        self.editingFilament = editingFilament
        self.editedPreset = editedPreset
    }
}

/// Registers the settings page. [createViewModel] builds its view model from the
/// app's dependencies; [onBack] closes the page.
///
/// iOS: the page of `key`, which the app's navigationDestination draws for a
/// PresetSettingsNavKey of its back stack, as Navigation 3 draws the entry of a
/// key. The view model is made the first time the page is drawn and goes with
/// the page, as the entry's ViewModelStore keeps it. The page covers the
/// workspace, which stays alive under it, as the desktop app opens its
/// ParamsDialog over the plater, so it needs no overlayPageMetadata.
@MainActor
public func presetSettingsEntry(
    _ key: PresetSettingsNavKey,
    createViewModel: @escaping @MainActor (PresetKind) -> PresetSettingsViewModel,
    onBack: @escaping () -> Void,
    /// A setting the search found on another tab opens that tab's page on it.
    onOpenTab: @escaping (SearchOption) -> Void = { _ in }
) -> some View {
    PresetSettingsEntry(key: key, createViewModel: createViewModel, onBack: onBack, onOpenTab: onOpenTab)
}

/// The entry of PresetSettingsNavKey: PresetSettingsRoute with the view model its store keeps.
private struct PresetSettingsEntry: View {
    let key: PresetSettingsNavKey
    let createViewModel: @MainActor (PresetKind) -> PresetSettingsViewModel
    let onBack: () -> Void
    let onOpenTab: (SearchOption) -> Void
    /// viewModel { createViewModel(key.kind) }
    @State private var store = ViewModelStore()

    var body: some View {
        PresetSettingsRoute(
            viewModel: store.viewModel(key) { createViewModel(key.kind) },
            onBack: onBack,
            onOpenTab: onOpenTab,
            openOption: key.option,
            openPage: key.page,
            editedPreset: key.editingFilament != nil ? key.editedPreset : nil
        )
    }
}

/// The ViewModelStore of the entry: the view model made once for its key, the
/// first time it is asked for, and kept after; a view's @State keeps the store
/// and drops it with the page.
@MainActor
private final class ViewModelStore {
    private var key: PresetSettingsNavKey?
    private var made: PresetSettingsViewModel?

    func viewModel(_ key: PresetSettingsNavKey, _ create: @MainActor () -> PresetSettingsViewModel) -> PresetSettingsViewModel {
        if let made, self.key == key { return made }
        let viewModel = create()
        self.key = key
        made = viewModel
        return viewModel
    }
}

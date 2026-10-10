// Port of :feature:objecttable navigation/ObjectTableNavigation.kt of the Android version.

import CoreModel
import SwiftUI

/// OrcaSlicer's Parameter Table (ObjectTableDialog), opened over the whole
/// window. Plater::PopupObjectTable() selects the row of the object [mesh], or
/// of its volume [volume]; none for null.
///
/// iOS: the key of the page in the app's navigation stack; Codable as Kotlin's
/// is @Serializable.
public struct ObjectTableNavKey: Hashable, Sendable, Codable {
    public var mesh: String?
    public var volume: Int?

    public init(mesh: String? = nil, volume: Int? = nil) {
        self.mesh = mesh
        self.volume = volume
    }

    /// The row the table opens on.
    public var item: SettingsItem? {
        mesh.map { ScenePath($0) }.map { path in
            volume.map { .volume(SettingsItem.Volume(id: ObjectPartId(mesh: path, index: $0))) } ?? .object(SettingsItem.Object(mesh: path))
        }
    }

    // The companion object.

    /// The table opened on [item]'s row, or on none.
    public static func of(_ item: SettingsItem?) -> ObjectTableNavKey {
        switch item {
        case .object(let item): ObjectTableNavKey(mesh: item.mesh.value)
        case .volume(let item): ObjectTableNavKey(mesh: item.id.mesh.value, volume: item.id.index)
        default: ObjectTableNavKey()
        }
    }
}

/// Registers the Parameter Table. [createViewModel] builds its view model from
/// the app's dependencies; [onBack] closes it.
///
/// iOS: the page of `key`, which the app's navigationDestination draws for an
/// ObjectTableNavKey of its back stack, as Navigation 3 draws the entry of a
/// key. The view model is made the first time the page is drawn and goes with
/// the page, as the entry's ViewModelStore keeps it. The navigation bar's back
/// button and gesture close the page, which is what `onBack` does on Android.
@MainActor
public func objectTableEntry(
    _ key: ObjectTableNavKey,
    createViewModel: @escaping @MainActor () -> ObjectTableViewModel,
    onBack: @escaping () -> Void
) -> some View {
    // The table opens over the workspace, as the desktop app's modal dialog over the plater.
    // iOS: a page of the navigation stack covers the workspace, which stays
    // alive under it, so it needs no overlayPageMetadata.
    ObjectTableEntry(key: key, createViewModel: createViewModel, onBack: onBack)
}

/// The entry of ObjectTableNavKey: ObjectTableRoute with the view model its store keeps.
private struct ObjectTableEntry: View {
    let key: ObjectTableNavKey
    let createViewModel: @MainActor () -> ObjectTableViewModel
    let onBack: () -> Void
    /// viewModel { createViewModel() }
    @State private var store = ViewModelStore()

    var body: some View {
        ObjectTableRoute(viewModel: store.viewModel(createViewModel), onBack: onBack, openOn: key.item)
    }
}

/// The ViewModelStore of the entry: the view model made the first time it is asked for, kept after.
@MainActor
private final class ViewModelStore {
    private var made: ObjectTableViewModel?

    func viewModel(_ create: @MainActor () -> ObjectTableViewModel) -> ObjectTableViewModel {
        if let made { return made }
        let viewModel = create()
        made = viewModel
        return viewModel
    }
}

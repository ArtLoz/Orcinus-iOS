// Port of :core:ui navigation/OverlayPage.kt of the Android version.

import CoreModel

/// A page that covers the window but leaves the page under it composed, the way
/// OrcaSlicer opens its dialogs over the plater: the 3D view keeps its OpenGL
/// surface and scene, so coming back draws the plate at once. A feature marks
/// its entry with this; the app shell renders it over the workspace.
/// (AnyHashable is not Sendable, so the map is made where it is read.)
public var overlayPageMetadata: LinkedHashMap<String, AnyHashable> { [overlayPage: true] }

extension LinkedHashMap where Key == String, Value == AnyHashable {
    /// Whether an entry's metadata marks it as a page over the one below it.
    public func isOverlayPage() -> Bool { self[overlayPage]?.base as? Bool == true }
}

private let overlayPage = "app.orcinus.shadow.navigation.overlayPage"

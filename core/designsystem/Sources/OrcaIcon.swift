import SwiftUI

/// OrcaSlicer's icons, by the names OrcaSlicer gives them, light and dark as
/// it draws them (core/designsystem/Resources/OrcaIcons.xcassets, from
/// scripts/generate-orca-icons.py): the Android version's orcaIcon(name).
public enum OrcaIcon {
    private static let shipped = Set(names)

    /// The icon named `name` in OrcaSlicer; nil for one the app does not ship.
    public static func image(_ name: String) -> Image? {
        shipped.contains(name) ? Image("orca/\(name)", bundle: .module) : nil
    }
}

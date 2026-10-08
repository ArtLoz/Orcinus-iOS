// Port of :core:ui settings/SettingsPages.kt of the Android version, in part.

import CoreModel
import SwiftUI

// Left for the stage of settings/: the composables of SettingsPages.kt. Its
// parseColor() is here already, as preset/PresetListSheet.kt reads colours with it.

/// "#RRGGBB" as OrcaSlicer writes a colour; nil when the value is not one.
func parseColor(_ value: String) -> Color? {
    let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
    if hex.utf16.count < 6 { return nil }
    guard let rgb = Int64(hex.take(6), radix: 16) else { return nil }
    return Color(
        .sRGB,
        red: Double((rgb >> 16) & 0xFF) / 255,
        green: Double((rgb >> 8) & 0xFF) / 255,
        blue: Double(rgb & 0xFF) / 255,
        opacity: 1
    )
}

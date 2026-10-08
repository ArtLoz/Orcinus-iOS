// Port of :core:ui plate/VolumeNames.kt of the Android version.

import CoreModel

extension PlateObject {
    /// ObjectDataViewModel names a volume of the object by its own name, the one
    /// at `at` here; the object's own mesh is named after the object unless the
    /// file named it.
    public func volumeName(at: Int) -> String {
        guard let part = volumeAt(at) else { return displayName() }
        return if at == 0 {
            part.name.ifEmpty(displayName())
        } else if part.shape.isEmpty {
            // A volume of no shape that has no name of its own goes by its object's.
            part.name.ifEmpty(displayName())
        } else {
            part.name.ifEmpty(partName(part.type)(shapeName(part.shape)))
        }
    }
}

/// What a row of the list calls a part of an object (ObjectDataViewModel).
private func partName(_ type: VolumeType) -> (String) -> String {
    switch type {
    case .part: CoreUIStrings.objectPartName
    case .negative: CoreUIStrings.objectPartNegative
    case .modifier: CoreUIStrings.objectPartModifier
    case .supportBlocker: CoreUIStrings.objectPartSupportBlocker
    case .supportEnforcer: CoreUIStrings.objectPartSupportEnforcer
    }
}

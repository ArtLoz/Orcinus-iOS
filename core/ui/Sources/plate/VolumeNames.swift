// Port of :core:ui plate/VolumeNames.kt of the Android version.

import CoreModel

extension PlateObject {
    /// ObjectDataViewModel names a volume of the object by its own name, the one
    /// at `at` here; the object's own mesh is named after the object unless the
    /// file named it. `catalog` names a Precise Seam modifier's subtype.
    public func volumeName(at: Int, catalog: OrcaCatalog) -> String {
        guard let part = volumeAt(at) else { return displayName() }
        return if at == 0 {
            part.name.ifEmpty(displayName())
        } else if part.shape.isEmpty {
            // A volume of no shape that has no name of its own goes by its object's.
            part.name.ifEmpty(displayName())
        } else {
            part.name.ifEmpty(partName(part.type, shapeName(part.shape), catalog))
        }
    }
}

/// What a row of the list calls a part of an object (ObjectDataViewModel) of the `shape` named so.
private func partName(_ type: VolumeType, _ shape: String, _ catalog: OrcaCatalog) -> String {
    switch type {
    case .part: CoreUIStrings.objectPartName(shape)
    case .negative: CoreUIStrings.objectPartNegative(shape)
    case .modifier: CoreUIStrings.objectPartModifier(shape)
    case .supportBlocker: CoreUIStrings.objectPartSupportBlocker(shape)
    case .supportEnforcer: CoreUIStrings.objectPartSupportEnforcer(shape)
    // A Precise Seam modifier by its subtype, as the "Precise Seam Type" submenu names it.
    case .preciseSeamCenter, .preciseSeamLeft, .preciseSeamRight, .preciseSeamEnforced, .preciseSeamBlocked, .preciseSeamNeutral:
        "\(catalog.translate(preciseSeamTypes.first { $0.0 == type }!.1)) (\(shape))"
    }
}

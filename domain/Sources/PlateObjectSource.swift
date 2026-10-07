import CoreModel

extension PlateObject {
    /// What the engine loads for the object.
    func source() -> ModelSource {
        switch self {
        case .importedModel(let model): .localFile(ModelSource.LocalFile(path: model.file.path))
        case .calibrationCube: .builtIn(ModelSource.BuiltIn(model: .calibrationCube20Mm))
        }
    }

    /// The object as the engine loads it for the plate: its model, mesh, copies,
    /// settings, the parts added to it and its height ranges, which all reach the
    /// print (ModelObject::volumes and layer_config_ranges).
    func placed() -> PlacedModel {
        let frame: Transform3? = if case .importedModel(let model) = self { model.frame } else { nil }
        let name = switch self {
        case .importedModel(let model): model.file.displayName
        case .calibrationCube(let cube): cube.name ?? ""
        }
        return PlacedModel(
            model: source(),
            mesh: mesh,
            instances: instances.map {
                PlacedInstance(placement: $0.inspection.placement, autoDrop: $0.autoDrop, printable: $0.printable, assemble: $0.assemble, offsetToAssembly: $0.offsetToAssembly)
            },
            settings: settings,
            parts: parts,
            layerRanges: layerRanges,
            painted: painted,
            frame: frame,
            volume: volume,
            name: name,
            // Kotlin names cutId before layerHeightProfile; Swift takes the arguments in the fields' order.
            layerHeightProfile: layerHeightProfile,
            cutId: cutId,
            brimPoints: brimPoints,
            originTranslation: originTranslation
        )
    }
}

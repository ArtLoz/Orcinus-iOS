import CoreModel
import NativeBridge
import SlicingAPI

// TextureDisplacementEditor of the Android version's NativeSlicerEngine.kt,
// with the private mappers only it uses. Where Kotlin hands the bridge no
// settings or options, native_bridge.cpp takes the facade's defaults, which
// the bridge's structures hold here.
extension NativeSlicerEngine: TextureDisplacementEditor {
    public func textureDisplacement(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> TextureDisplacementOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.textureDisplacementState(
                object: nativeObject(plateObject),
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func editTextureDisplacement(
        plateObject: PlacedModel,
        edit: TextureLayerEdit,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> TextureDisplacementOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.editTextureDisplacement(
                object: nativeObject(plateObject),
                edit: edit.toNative(),
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func previewTextureDisplacement(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void,
        job: TextureJob
    ) async -> TextureDisplacementPreviewOutcome {
        let shown = ShownProgress()
        return await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let preview = try NativeBindings.previewTextureDisplacement(
                object: nativeObject(plateObject),
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value,
                progress: { shown.tell(Int($0), progress) },
                job: job.toNative()
            )
            if preview.status != .success {
                return .failure(.init(message: preview.message.ifBlank("OrcaSlicer could not preview the texture displacement")))
            }
            if preview.cancelled {
                return .cancelled
            }
            return .success(.init(
                meshes: preview.meshes.map(ScenePath.init),
                volumes: preview.volumes.map { Int($0) },
                triangles: Int(preview.triangles),
                image: preview.image.isEmpty ? nil : ScenePath(preview.image),
                colors: preview.colorMeshes.indices.map { index in
                    TexturePreviewColor(
                        volume: Int(preview.colorVolumes[index]),
                        mesh: ScenePath(preview.colorMeshes[index]),
                        color: preview.colorValues[index]
                    )
                }
            ))
        }
    }

    public func bakeTextureDisplacement(
        plate: [PlacedModel],
        index: Int,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void,
        job: TextureJob
    ) async -> ModelLoadOutcome {
        let shown = ShownProgress()
        return await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.bakeTextureDisplacement(
                plate: nativePlate(plate),
                // native_bridge.cpp: a negative index lies past the plate, which the bake reports.
                objectIndex: index < 0 ? plate.count : index,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value,
                progress: { shown.tell(Int($0), progress) },
                job: job.toNative()
            ).toOutcome()
        }
    }

    // Not on the engine thread's queue behind the preview or bake it stops.
    public nonisolated func cancelTextureDisplacement() {
        _ = try? NativeBindings.cancelTextureDisplacement()
    }

    public func textureLibrary() async -> [TextureLibraryEntry] {
        await whenReady({ _ in [] }) { () throws(NativeEngineError) in
            try NativeBindings.textureLibrary().map { $0.toEntry() }
        }
    }

    public func importTexture(source: String, name: String) async -> TextureImportOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            var error = ""
            let entry = try NativeBindings.importTextureToLibrary(source: source, name: name, error: &error)
            if !error.isEmpty || entry.path.isEmpty {
                return .failure(.init(message: error.ifBlank("Failed to save the imported texture.")))
            }
            return .success(.init(entry: entry.toEntry()))
        }
    }

    public func removeUserTexture(path: String) async -> String? {
        await whenReady({ $0 }) { () throws(NativeEngineError) in
            var error = ""
            return try NativeBindings.removeUserTexture(path: path, error: &error) ? nil : error.ifBlank("Could not remove the texture.")
        }
    }
}

private extension NativeTextureDisplacementState {
    /// TextureDisplacementState in orca_engine_adapter.hpp.
    func toOutcome() -> TextureDisplacementOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not read the texture displacement")))
        }
        return .success(.init(state: TextureDisplacementState(
            layers: layers.map { layer in
                TextureLayerState(
                    settings: layer.settings.toSettings(),
                    image: layer.image.isEmpty ? nil : ScenePath(layer.image),
                    painted: layer.painted,
                    hasColor: layer.hasColor,
                    anchor: textureAnchor(layer.anchor),
                    aspect: layer.aspect
                )
            },
            refineMm: refineMm,
            budgetK: Int(budgetK),
            recommendedRefineMm: recommendedRefineMm,
            recommendedBudgetK: Int(recommendedBudgetK),
            baseTriangles: Int(baseTriangles),
            facets: PaintedFacets(facets),
            partFacets: partFacets.map { PaintedFacets($0) },
            options: options.toOptions(),
            meanEdgeMm: meanEdgeMm,
            paintedAreaMm2: paintedAreaMm2,
            hasModelUv: hasModelUv,
            notices: notices.map { $0.toDialog() },
            colors: colors,
            printableColors: Int(printableColors),
            colorFilaments: Int(colorFilaments),
            maxMixes: Int(maxMixes),
            ownerVolume: Int(ownerVolume),
            handleHalf: handleHalf
        )))
    }
}

private extension TextureLayerEdit {
    func toNative() -> NativeTextureLayerEdit {
        var native = NativeTextureLayerEdit()
        switch self {
        case .add(let edit):
            native.kind = .add
            native.texture = edit.texture ?? ""
        case .remove(let edit):
            native.kind = .remove
            native.slot = Int32(edit.slot)
        case .swap(let edit):
            native.kind = .swap
            native.slot = Int32(edit.slot)
            native.otherSlot = Int32(edit.otherSlot)
        case .setTexture(let edit):
            native.kind = .setTexture
            native.slot = Int32(edit.slot)
            native.texture = edit.texture
        case .setSettings(let edit):
            native.kind = .setSettings
            native.slot = Int32(edit.settings.slot)
            native.settings = edit.settings.toNative()
        case .setQuality(let edit):
            native.kind = .setQuality
            native.refineMm = edit.refineMm
            native.budgetK = Int32(edit.budgetK)
        case .setOptions(let edit):
            native.kind = .setOptions
            native.options = edit.options.toNative()
        case .selectWholeModel(let edit):
            native.kind = .selectWholeModel
            native.slot = Int32(edit.slot)
        case .projectView(let edit):
            native.kind = .projectView
            native.slot = Int32(edit.slot)
            if let settings = edit.settings {
                native.settings = settings.toNative()
            }
            native.view.view = edit.camera.view
            native.view.projection = edit.camera.projection
            native.view.viewport = edit.camera.viewport
            native.view.frameRect = edit.frameRect ?? []
            native.view.capture = edit.capture
            native.view.visibleOnly = edit.visibleOnly
            native.view.frame = edit.frameRect != nil
            native.instance = Int32(edit.instance)
        case .adjustImage(let edit):
            native.kind = .adjustImage
            native.slot = Int32(edit.slot)
            native.adjust = edit.adjust.toNative()
        case .move(let edit):
            native.kind = .move
            native.slot = Int32(edit.slot)
            native.otherSlot = Int32(edit.to)
        case .uv(let edit):
            native.kind = .uv
            native.slot = Int32(edit.slot)
            native.instance = Int32(edit.instance)
            native.uv.command = NativeTextureUvCommand(rawValue: Int64(edit.command.ordinal)) ?? .unwrap
            native.uv.island = Int32(edit.island)
            native.uv.selection = edit.selection.map { Int32($0) }
            native.uv.offsetU = edit.offsetU
            native.uv.offsetV = edit.offsetV
            native.uv.rotation = edit.rotation
            native.uv.scale = edit.scale
            native.uv.vertices = edit.vertices.map { Int32($0) }
            native.uv.vertexUvs = edit.vertexUvs
            native.uv.value = edit.value
            native.uv.ray = edit.ray?.toNative() ?? []
            native.uv.anchor = Int32(edit.anchor)
        }
        return native
    }
}

private extension TextureLayerSettings {
    /// TextureLayerSettings as the bridge takes it: the enums by their order, which is the engine's.
    func toNative() -> NativeTextureLayerSettings {
        var native = NativeTextureLayerSettings()
        native.slot = Int32(slot)
        native.name = name
        native.depth = depth
        native.tileSize = tileSize
        native.rotation = rotation
        native.midlevel = midlevel
        native.smoothing = smoothing
        native.edgeFade = edgeFade
        native.edgeFadeAmount = edgeFadeAmount
        native.invert = invert
        native.tile = tile
        native.tileMethod = Int32(tileMethod.ordinal)
        native.projection = Int32(projection.ordinal)
        native.blend = Int32(blend.ordinal)
        native.viewProjective = viewProjective
        native.color = color
        native.offsetU = offsetU
        native.offsetV = offsetV
        return native
    }
}

private extension NativeTextureLayerSettings {
    func toSettings() -> TextureLayerSettings {
        TextureLayerSettings(
            slot: Int(slot),
            name: name,
            depth: depth,
            tileSize: tileSize,
            rotation: rotation,
            midlevel: midlevel,
            smoothing: smoothing,
            edgeFade: edgeFade,
            edgeFadeAmount: edgeFadeAmount,
            invert: invert,
            tile: tile,
            tileMethod: TextureTileMethod.allCases.getOrNull(Int(tileMethod)) ?? .repeat,
            projection: TextureProjection.allCases.getOrNull(Int(projection)) ?? .triplanar,
            blend: TextureBlend.allCases.getOrNull(Int(blend)) ?? .add,
            viewProjective: viewProjective,
            color: color,
            offsetU: offsetU,
            offsetV: offsetV
        )
    }
}

/// TextureLayerState's anchor: its plane point, u, v and normal, three values each; none when it is empty.
private func textureAnchor(_ values: [Double]) -> TextureAnchor? {
    guard values.count >= 12 else { return nil }
    func vector(_ at: Int) -> Vector3 { Vector3(x: values[at], y: values[at + 1], z: values[at + 2]) }
    return TextureAnchor(plane: vector(0), u: vector(3), v: vector(6), normal: vector(9))
}

private extension TextureStackOptions {
    func toNative() -> NativeTextureStackOptions {
        var native = NativeTextureStackOptions()
        native.displaceBorder = displaceBorder
        native.smoothEnabled = smoothEnabled
        native.smoothStrength = smoothStrength
        native.smoothIterations = Int32(smoothIterations)
        native.smoothSkipBorder = smoothSkipBorder
        native.pipelineV2 = pipelineV2
        native.panelMode = Int32(panelMode)
        native.activeSlot = Int32(activeSlot)
        native.colorMix = colorMix
        native.colorMixCount = Int32(colorMixCount)
        native.colorDespeckle = Int32(colorDespeckle)
        return native
    }
}

private extension NativeTextureStackOptions {
    func toOptions() -> TextureStackOptions {
        TextureStackOptions(
            displaceBorder: displaceBorder,
            smoothEnabled: smoothEnabled,
            smoothStrength: smoothStrength,
            smoothIterations: Int(smoothIterations),
            smoothSkipBorder: smoothSkipBorder,
            pipelineV2: pipelineV2,
            panelMode: Int(panelMode),
            activeSlot: Int(activeSlot),
            colorMix: colorMix,
            colorMixCount: Int(colorMixCount),
            colorDespeckle: Int(colorDespeckle)
        )
    }
}

private extension TextureImageAdjust {
    /// TextureImageAdjust as the bridge takes it.
    func toNative() -> NativeTextureImageAdjust {
        var native = NativeTextureImageAdjust()
        native.brightness = brightness
        native.contrast = contrast
        native.sharpness = sharpness
        native.blur = blur
        native.hueDeg = hue
        return native
    }
}

private extension TextureJob {
    /// TextureJob as the bridge takes it (TextureJobKind).
    func toNative() -> NativeTextureJob {
        var native = NativeTextureJob()
        switch self {
        case .bake(let job):
            native.kind = .bake
            native.adjustSlot = Int32(job.adjustSlot)
            native.adjust = job.adjust.toNative()
            if let layer = job.layer {
                native.layer = layer.toNative()
            }
            if let options = job.options {
                native.hasOptions = true
                native.options = options.toNative()
            }
            native.hasQuality = job.refineMm != nil || job.budgetK != nil
            native.refineMm = job.refineMm ?? 0.0
            native.budgetK = Int32(job.budgetK ?? -1)
        case .remesh(let job):
            native.kind = .remesh
            native.remeshEdgeMm = job.edgeMm
            native.remeshSharpDeg = job.sharpDeg
        case .subdivide(let job):
            native.kind = .subdivide
            native.subdivideCount = Int32(job.count)
        case .subdivideAdaptive(let job):
            native.kind = .subdivideAdaptive
            native.subdivTargetMm = job.targetMm
            native.subdivDetailMm = job.detailMm
            native.subdivMinEdgeMm = job.minEdgeMm
            native.subdivBorderMm = job.borderMm
            native.subdivFeature = job.feature
            native.subdivBudgetK = Int32(job.budgetK)
            native.subdivColorMm = job.colorMm
        case .smooth:
            native.kind = .smooth
        case .adjustImage(let job):
            native.kind = .adjustImage
            native.adjustSlot = Int32(job.slot)
            native.adjust = job.adjust.toNative()
        case .view(let job):
            native.kind = switch job.kind {
            case .fast: .fast
            case .checker: .checker
            case .distortion: .distortion
            }
            if let layer = job.layer {
                native.layer = layer.toNative()
            }
            native.slot = Int32(job.slot)
        case .uvEditor(let job):
            native.kind = .uvEditor
            native.slot = Int32(job.slot)
            native.uvPane = job.pane
            native.uvGeneration = job.generation
            native.uvRay = job.pick?.toNative() ?? []
            native.uvInstance = Int32(job.instance)
            native.uvAnchor = Int32(job.anchor)
        }
        return native
    }
}

private extension PaintRay {
    /// A ray as TextureUvEdit::ray and TextureJob::uv_ray take it: its origin, then its direction.
    func toNative() -> [Double] {
        [origin.x, origin.y, origin.z, direction.x, direction.y, direction.z]
    }
}

private extension NativeTextureLibraryEntry {
    func toEntry() -> TextureLibraryEntry {
        TextureLibraryEntry(name: name, path: path, user: user)
    }
}

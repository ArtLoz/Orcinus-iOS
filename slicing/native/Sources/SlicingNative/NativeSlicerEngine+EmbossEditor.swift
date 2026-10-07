import CoreModel
import NativeBridge
import SlicingAPI

// EmbossEditor of the Android version's NativeSlicerEngine.kt, with the
// file-level helpers of the Kotlin file the text and SVG tools use.
extension NativeSlicerEngine: EmbossEditor {
    public func describeFonts(paths: [String]) async -> [FontFace] {
        await thread.perform {
            ((try? NativeBindings.describeFonts(paths: paths)) ?? []).map { face in
                FontFace(
                    path: face.path,
                    index: Int(face.index),
                    family: face.family,
                    subfamily: face.subfamily,
                    weight: Int(face.weight),
                    italic: face.italic,
                    ascent: Int(face.ascent)
                )
            }
        }
    }

    public func createText(
        plate: [PlacedModel],
        placement: EmbossPlacement,
        type: VolumeType,
        text: String,
        style: TextStyle,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.createText(
                plate: nativePlate(plate),
                placement: nativeEmbossPlacement(placement),
                type: NativeVolumeType(rawValue: Int64(type.ordinal)) ?? .part,
                text: text,
                style: style.toNative(),
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func updateText(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        text: String,
        style: TextStyle,
        placement: Transform3?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.updateText(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                text: text,
                style: style.toNative(),
                matrix: placement?.columns ?? [],
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func createSvg(
        plate: [PlacedModel],
        placement: EmbossPlacement,
        type: VolumeType,
        svg: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.createSvg(
                plate: nativePlate(plate),
                placement: nativeEmbossPlacement(placement),
                type: NativeVolumeType(rawValue: Int64(type.ordinal)) ?? .part,
                svgPath: svg.value,
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func updateSvg(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        depth: Double,
        useSurface: Bool,
        svg: ModelPath?,
        placement: Transform3?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.updateSvg(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                depth: depth,
                useSurface: useSurface,
                svgPath: svg?.value ?? "",
                matrix: placement?.columns ?? [],
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func transformEmboss(
        plate: [PlacedModel],
        index: Int,
        instance: Int,
        volume: Int,
        transform: EmbossTransform,
        text: String,
        style: TextStyle,
        reEmboss: Bool,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            var native = NativeEmbossTransform()
            native.rotate = transform.rotate
            native.move = transform.move
            native.cameraPosition = nativeVector(transform.cameraPosition)
            native.cameraForward = nativeVector(transform.cameraForward)
            native.perspective = transform.perspective
            native.keepUp = transform.keepUp
            native.scale = nativeVector(transform.scale)
            native.mirror = Int32(transform.mirror?.ordinal ?? -1)
            return try NativeBindings.transformEmboss(
                plate: nativePlate(plate),
                objectIndex: index,
                instanceIndex: instance,
                volumeIndex: volume,
                transform: native,
                text: text,
                style: style.toNative(),
                reEmboss: reEmboss,
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func previewSvg(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        picture: ScenePath,
        maxSize: Int,
        profiles: SlicingProfileSelection
    ) async -> SvgPreviewOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let preview = try NativeBindings.previewSvg(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                pngPath: picture.value,
                maxSizePx: Int32(maxSize),
                profiles: nativeProfilesWithAllFilaments(profiles)
            )
            if preview.status != .success {
                return .failure(.init(message: preview.message.ifBlank("The SVG can't be shown")))
            }
            return .success(.init(preview: SvgPreview(
                picture: picture,
                width: Int(preview.width),
                height: Int(preview.height),
                svgPath: preview.svgPath,
                warnings: preview.warnings.map { SvgWarning(text: $0.text.toText(), unsupported: $0.unsupported.map { $0.toText() }) },
                points: preview.points
            )))
        }
    }

    public func editSvgFile(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        edit: SvgFileEdit,
        path: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.editSvgFile(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                edit: NativeSvgFileEdit(rawValue: Int64(edit.ordinal)) ?? .forgetPath,
                path: path,
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func renameTextStyle(
        plate: [PlacedModel],
        index: Int,
        oldName: String,
        newName: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.renameTextStyle(
                plate: nativePlate(plate),
                objectIndex: index,
                oldName: oldName,
                newName: newName,
                profiles: nativeProfilesWithAllFilaments(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func textStyles() async -> TextStylesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.loadTextStyles().toOutcome()
        }
    }

    public func storeTextStyles(styles: [TextStyle], active: Int?) async -> TextStylesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.storeTextStyles(styles: styles.map { $0.toNative() }, active: Int64(active ?? -1)).toOutcome()
        }
    }
}

extension NativeTextStyles {
    fileprivate func toOutcome() -> TextStylesOutcome {
        if status != .success { return .failure(.init(message: message.ifBlank("OrcaSlicer could not keep the text styles"))) }
        return .success(.init(stored: StoredTextStyles(styles: styles.map { $0.toStyle() }, active: active >= 0 ? Int(active) : nil)))
    }
}

extension NativeSlicerEngine {
    public func describeEmboss(plate: [PlacedModel], index: Int, volume: Int, profiles: SlicingProfileSelection) async -> EmbossVolumeOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let described = try NativeBindings.describeEmboss(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                profiles: nativeProfilesWithAllFilaments(profiles)
            )
            let kind: EmbossKind? = switch described.kind {
            case embossText: .text
            case embossSvg: .svg
            default: nil
            }
            guard described.status == .success, let kind else {
                return .failure(.init(message: described.message.ifBlank("The volume is neither text nor SVG")))
            }
            return .success(.init(volume: EmbossVolume(
                kind: kind,
                text: described.text,
                style: described.style.toStyle(),
                svgName: described.svgName,
                svgReloadable: described.svgReloadable,
                width: described.width,
                height: described.height,
                type: VolumeType.allCases[Int(described.type.rawValue)],
                onlyPart: described.onlyPart,
                scaleHeight: described.scaleHeight,
                scaleDepth: described.scaleDepth,
                scaleWidth: described.scaleWidth,
                fix: described.fix.count == 16 ? Transform3(columns: described.fix) : nil
            )))
        }
    }

    /// A text or SVG edit, once the engine is ready.
    private func emboss(_ call: @escaping @Sendable () throws(NativeEngineError) -> NativeImportedModels) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try call().toEditOutcome()
        }
    }
}

/// The text or the SVG a volume was embossed from, as the bridge hands it over (EmbossKind of orca_engine_adapter.hpp).
func embossData(_ file: String, _ kind: NativeEmbossKind) -> EmbossData? {
    if file.isEmpty { return nil }
    return switch kind {
    case embossText: EmbossData(file: ScenePath(file), kind: .text)
    case embossSvg: EmbossData(file: ScenePath(file), kind: .svg)
    default: nil
    }
}

private let embossText = NativeEmbossKind.text
private let embossSvg = NativeEmbossKind.svg

extension TextStyle {
    /// NativeTextStyle as native_bridge.cpp's to_text_style() reads Kotlin's,
    /// whose NaN numbers are unset.
    fileprivate func toNative() -> NativeTextStyle {
        var native = NativeTextStyle()
        native.name = name
        native.fontPath = fontPath
        native.sizeInMm = sizeInMm
        native.perGlyph = perGlyph
        native.horizontalAlign = Int32(horizontalAlign.ordinal)
        native.verticalAlign = Int32(verticalAlign.ordinal)
        native.charGap = charGap.map { Int32($0) }
        native.lineGap = lineGap.map { Int32($0) }
        native.boldness = boldness?.orNull()
        native.skew = skew?.orNull()
        native.collectionNumber = collectionNumber.map { Int32($0) }
        native.family = family
        native.faceName = faceName
        native.style = style
        native.weight = weight
        native.depth = depth
        native.useSurface = useSurface
        native.angle = angle?.orNull()
        native.distance = distance?.orNull()
        return native
    }
}

extension Double {
    fileprivate func orNull() -> Double? { isNaN ? nil : self }
}

extension NativeTextStyle {
    fileprivate func toStyle() -> TextStyle {
        TextStyle(
            name: name,
            fontPath: fontPath,
            sizeInMm: sizeInMm,
            perGlyph: perGlyph,
            horizontalAlign: TextHorizontalAlign.allCases.getOrNull(Int(horizontalAlign)) ?? .center,
            verticalAlign: TextVerticalAlign.allCases.getOrNull(Int(verticalAlign)) ?? .center,
            charGap: charGap.map { Int($0) },
            lineGap: lineGap.map { Int($0) },
            boldness: boldness?.orNull(),
            skew: skew?.orNull(),
            collectionNumber: collectionNumber.map { Int($0) },
            family: family,
            faceName: faceName,
            style: style,
            weight: weight,
            depth: depth,
            useSurface: useSurface,
            angle: angle?.orNull(),
            distance: distance?.orNull()
        )
    }
}

/// EmbossPlacement as the bridge takes it (to_placement() of
/// native_bridge.cpp): empty arrays for what it leaves out.
private func nativeEmbossPlacement(_ placement: EmbossPlacement) -> NativeEmbossPlacement {
    var native = NativeEmbossPlacement()
    native.objectIndex = Int32(placement.objectIndex)
    native.instanceIndex = Int32(placement.instanceIndex)
    native.position = nativeVector(placement.position)
    native.normal = nativeVector(placement.normal)
    native.bedPoint = nativePoint(placement.bedPoint)
    return native
}

/// The profiles of a request as the Kotlin class hands them to the bridge in
/// every call that takes a SlicingProfileSelection but thumbnailSizes(): with
/// every filament of the plate, at least the first
/// (SlicingProfileSelection.allFilaments), where nativeProfiles(_:) passes
/// SlicingProfileSelection.filaments as thumbnailSizes() does.
func nativeProfilesWithAllFilaments(_ profiles: SlicingProfileSelection) -> NativeProfileSelection {
    nativeProfiles(printer: profiles.printer, filament: profiles.filament, filaments: profiles.allFilaments, process: profiles.process)
}

// MARK: - ImportedModels

// NativeImportedModels.toOutcome() of the Kotlin class, with the mappers it
// uses (and NativeSettingsDialog.toDialog() of NativeSettingsMapping.kt),
// which PlateInspector's port owns: the text, SVG and measuring tools answer
// with the objects they wrote, as an edit of objects does. Named apart for
// integration to replace them with PlateInspector's. `bridgeValues()`
// flattens the cut info, the origins, the mesh errors and the cut id as
// native_bridge.cpp's to_java_imported() does, for the model's of() to read
// them as Kotlin does.

extension NativeImportedModels {
    /// ImportedModels in orca_engine_adapter.hpp.
    func toEditOutcome() -> ModelLoadOutcome {
        let shown = notices.map { $0.toEditDialog() }
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not load the file"), notices: shown))
        }
        if cancelled {
            return .cancelled(.init(notices: shown))
        }
        if hasQuestion {
            return .question(.init(question: question.toEditDialog(), notices: shown))
        }
        if stepMesh {
            return .stepMesh(.init(
                options: StepMeshOptions(linearDeflection: stepLinearDeflection, angleDeflection: stepAngleDeflection, splitCompound: stepSplitCompound),
                notices: shown,
                file: Int(stepFile)
            ))
        }
        if objColors {
            return .objColors(.init(
                question: ObjColorQuestion(
                    lostMaterialName: objColor.lostMaterialName,
                    someFaceNoColor: objColor.someFaceNoColor,
                    clusterColors: objColor.clusterColors,
                    recommended: Int(objColor.recommended)
                ),
                notices: shown,
                file: Int(objColorFile)
            ))
        }
        return .success(.init(
            objects: objects.map { $0.toEditedObject() },
            notices: shown,
            appended: appended,
            selectedVolume: selectedVolume >= 0 ? Int(selectedVolume) : nil,
            project: project
                ? LoadedProject(
                    plates: plates.isEmpty ? [ProjectPlate()] : plates.map { $0.toEditedPlate() },
                    info: projectInfo.isEmpty ? nil : ScenePath(projectInfo)
                )
                : nil,
            presetsChanged: presetsChanged,
            // native_bridge.cpp hands over no calibration for CalibrationMode::none.
            calibration: calibration.mode == .none ? nil : calibration.toEditedCalibration(),
            plateCount: Int(plateCount),
            splitToObjects: splitToObjects,
            failed: failed
        ))
    }
}

extension NativeCalibrationParams {
    fileprivate func toEditedCalibration() -> CalibrationParams {
        CalibrationParams(
            mode: CalibrationMode.allCases[Int(mode.rawValue)],
            start: start,
            end: end,
            step: step,
            printNumbers: printNumbers,
            freqStartX: freqStartX,
            freqEndX: freqEndX,
            freqStartY: freqStartY,
            freqEndY: freqEndY,
            testModel: Int(testModel),
            shaperType: shaperType,
            accelerations: accelerations,
            speeds: speeds,
            extruderId: Int(extruderId)
        )
    }
}

extension NativeProjectPlate {
    /// The plate without its pictures and slice, as Kotlin reads it.
    fileprivate func toEditedPlate() -> ProjectPlate {
        ProjectPlate(
            name: name,
            locked: locked,
            settings: modelSettings(settings),
            layerGcodes: layerGcodes.map { $0.toLayerGcode() },
            // A plate of a project of no objects with its G-code (load_gcode_files()).
            gcode: gcodePath.isEmpty ? nil : OutputPath(gcodePath)
        )
    }
}

extension NativeImportedObject {
    fileprivate func toEditedObject() -> LoadedObject {
        let mesh = ScenePath(meshPath)
        return LoadedObject(
            name: name,
            source: ModelPath(modelPath),
            frame: Transform3(columns: matrix),
            parts: parts.map { part in
                ObjectPart(
                    shape: "",
                    type: VolumeType.allCases[Int(part.type.rawValue)],
                    mesh: ScenePath(part.modelPath),
                    placement: Transform3(columns: part.matrix),
                    settings: modelSettings(part.settings),
                    painted: PaintedFacets(part.painted),
                    source: ModelPath(part.modelPath),
                    name: part.name,
                    splittable: part.splittable,
                    convertedFromInches: part.fromInches,
                    convertedFromMeters: part.fromMeters,
                    inputFile: part.inputFile,
                    cutInfo: CutInfo.of(part.cutInfo.bridgeValues()),
                    emboss: embossData(part.emboss, part.embossKind),
                    origin: VolumeOrigin.of(part.origin.bridgeValues()),
                    meshErrors: MeshErrors.of(part.meshErrors.bridgeValues())
                )
            },
            settings: modelSettings(settings),
            volume: ObjectVolume(
                name: volumeName,
                settings: modelSettings(volumeSettings),
                splittable: volumeSplittable,
                convertedFromInches: volumeFromInches,
                convertedFromMeters: volumeFromMeters,
                inputFile: volumeInputFile,
                cutInfo: CutInfo.of(volumeCutInfo.bridgeValues()),
                emboss: embossData(volumeEmboss, volumeEmbossKind),
                origin: VolumeOrigin.of(volumeOrigin.bridgeValues()),
                meshErrors: MeshErrors.of(volumeMeshErrors.bridgeValues())
            ),
            instances: instances.enumerated().map { index, instance in
                // native_bridge.cpp: a copy's place in the assembly when it has
                // 16 numbers, and its offset to it when it has 3, zeros otherwise.
                let assemble = assembleMatrices.getOrNull(index) ?? []
                let offset = offsetsToAssembly.getOrNull(index) ?? []
                let offsetToAssembly = offset.count == 3 ? Vector3(x: offset[0], y: offset[1], z: offset[2]) : Vector3(x: 0.0, y: 0.0, z: 0.0)
                return PlateInstance(
                    inspection: instance.toEditedInspection(mesh),
                    autoDrop: autoDrops[index],
                    printable: printables[index],
                    assemble: assemble.count == 16 ? Transform3(columns: assemble) : nil,
                    offsetToAssembly: offsetToAssembly == Vector3(x: 0.0, y: 0.0, z: 0.0) ? nil : offsetToAssembly
                )
            },
            painted: PaintedFacets(painted),
            layerRanges: layerRanges.map { range in
                LayerRange(bottom: range.bottom, top: range.top, settings: modelSettings(range.settings))
            },
            cutId: CutId.of(cutId.bridgeValues()),
            inputFile: inputFile,
            layerHeightProfile: layerHeightProfile,
            brimPoints: BrimPoint.of(brimPoints),
            originTranslation: originTranslation.count == 3
                ? Vector3(x: originTranslation[0], y: originTranslation[1], z: originTranslation[2])
                : Vector3(x: 0.0, y: 0.0, z: 0.0)
        )
    }
}

extension NativeModelInspection {
    fileprivate func toEditedInspection(_ mesh: ScenePath) -> ModelInspection {
        let fit: BuildVolumeFit = switch volumeState {
        case .inside: .inside
        case .partlyOutside: .partlyOutside
        default: .outside
        }
        return ModelInspection(
            facetCount: facetCount,
            dimensions: ModelDimensions(widthMillimeters: sizeX, depthMillimeters: sizeY, heightMillimeters: sizeZ),
            boxCenter: vector3(boxCenter),
            mesh: mesh,
            placement: Transform3(columns: instanceMatrix),
            fit: fit,
            boundingSphere: BoundingSphere(center: vector3(sphereCenter), radius: sphereRadius),
            rotationDegrees: vector3(rotationDegrees),
            unscaledDimensions: ModelDimensions(widthMillimeters: unscaledSize[0], depthMillimeters: unscaledSize[1], heightMillimeters: unscaledSize[2]),
            openEdges: openEdges,
            volume: volume,
            localDimensions: ModelDimensions(widthMillimeters: localSize[0], depthMillimeters: localSize[1], heightMillimeters: localSize[2])
        )
    }
}

extension NativeSettingsDialog {
    fileprivate func toEditDialog() -> SettingsDialog {
        SettingsDialog(
            id: id,
            icon: DialogIcon.allCases.getOrNull(Int(icon.rawValue)) ?? .warning,
            title: title.map { $0.toText() },
            text: text.map { $0.toText() },
            question: question,
            yes: yes.msgid.isEmpty ? nil : yes.toText(),
            no: no.msgid.isEmpty ? nil : no.toText(),
            checkbox: checkbox.msgid.isEmpty ? nil : checkbox.toText(),
            checked: checked
        )
    }
}

extension NativeVolumeCutInfo {
    fileprivate func bridgeValues() -> [Double] {
        [fromUpper ? 1.0 : 0.0, connector ? 1.0 : 0.0, processed ? 1.0 : 0.0, Double(connectorType), radiusTolerance, heightTolerance]
    }
}

extension NativeVolumeOrigin {
    fileprivate func bridgeValues() -> [Double] {
        [Double(objectIdx), Double(volumeIdx), meshOffset[0], meshOffset[1], meshOffset[2]]
    }
}

extension NativeMeshErrors {
    fileprivate func bridgeValues() -> [Int64] {
        [openEdges, Int64(edgesFixed), Int64(degenerateFacets), Int64(facetsRemoved), Int64(facetsReversed), Int64(backwardsEdges)]
    }
}

extension NativeObjectCutId {
    fileprivate func bridgeValues() -> [Int64] {
        [Int64(bitPattern: id), Int64(bitPattern: checkSum), Int64(bitPattern: connectorsCnt)]
    }
}

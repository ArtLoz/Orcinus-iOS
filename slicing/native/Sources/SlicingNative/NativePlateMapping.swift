import CoreModel
import NativeBridge

// The private mappers of the Android version's NativeSlicerEngine.kt that
// PlateInspector uses, with its file-level embossData() and ObjectCut.flags():
// the facade's answers as the app's model. Where Kotlin hands the bridge flat
// arrays, the helpers here fill the facade's structures the way
// native_bridge.cpp fills them from those arrays.

/// The profiles a request names with every filament of the plate
/// (SlicingProfileSelection.allFilaments), as the Kotlin class passes them to
/// every call but thumbnailSizes().
func nativeProfilesWithAllFilaments(_ profiles: SlicingProfileSelection) -> NativeProfileSelection {
    nativeProfiles(printer: profiles.printer, filament: profiles.filament, filaments: profiles.allFilaments, process: profiles.process)
}

/// The answers to the questions of a load or an edit, by dialog id in their
/// order (Kotlin's answerIds and answers, which to_answers() of
/// native_bridge.cpp pairs).
func nativeDialogAnswers(_ answers: LinkedHashMap<String, Bool>) -> [(String, Bool)] {
    answers.map { ($0.key, $0.value) }
}

/// StepMeshDialog's answer as the bridge passes it (to_step_mesh() of
/// native_bridge.cpp): not chosen and zeros for none.
func nativeStepMesh(_ options: StepMeshOptions?) -> NativeStepMeshChoice {
    var native = NativeStepMeshChoice()
    native.chosen = options != nil
    native.linearDeflection = options?.linearDeflection ?? 0.0
    native.angleDeflection = options?.angleDeflection ?? 0.0
    native.splitCompound = options?.splitCompound ?? false
    return native
}

/// ObjColorDialog's answer as the bridge passes it: not chosen and no
/// filaments for none.
func nativeObjColor(_ choice: ObjColorChoice?) -> NativeObjColorChoice {
    var native = NativeObjColorChoice()
    native.chosen = choice != nil
    native.clusterFilaments = (choice?.clusterFilaments ?? []).map { Int32($0) }
    return native
}

/// GLGizmoSimplify::Configuration as the bridge passes it.
func nativeSimplify(_ config: SimplifyConfig) -> NativeSimplifyConfig {
    var native = NativeSimplifyConfig()
    native.useCount = config.useCount
    native.wantedCount = Int64(config.wantedCount)
    native.decimateRatio = config.decimateRatio
    native.maxError = config.maxError
    return native
}

/// A connector as to_connectors() of native_bridge.cpp reads it from
/// connectorValues() and connectorKinds().
func nativeConnector(_ connector: CutConnector) -> NativeCutConnectorData {
    var native = NativeCutConnectorData()
    native.position = [connector.position.x, connector.position.y, connector.position.z]
    native.radius = connector.radius
    native.height = connector.height
    native.radiusTolerance = connector.radiusTolerance
    native.heightTolerance = connector.heightTolerance
    native.zAngle = connector.zAngle
    native.type = Int32(connector.type.ordinal)
    native.style = Int32(connector.style.ordinal)
    native.shape = Int32(connector.shape.ordinal)
    return native
}

/// The grooves as to_groove() of native_bridge.cpp reads CutGroove.values().
func nativeGroove(_ groove: CutGroove) -> NativeCutGroove {
    var native = NativeCutGroove()
    native.depth = groove.depth
    native.width = groove.width
    native.flapsAngle = groove.flapsAngle
    native.angle = groove.angle
    native.depthTolerance = groove.depthTolerance
    native.widthTolerance = groove.widthTolerance
    native.count = Int32(groove.count)
    native.gap = groove.gap
    return native
}

/// The cut editObject() makes, as the Kotlin class hands it over and
/// native_bridge.cpp's editObject() fills it: the defaults of ObjectCut for
/// none, the facade's own flags among them.
func nativeCut(_ cut: ObjectCut?) -> NativeObjectCut {
    var native = NativeObjectCut()
    native.instance = Int32(cut?.instance ?? 0)
    native.plane = cut?.plane.columns ?? []
    native.connectors = (cut?.connectors ?? []).map(nativeConnector)
    native.snapSpace = cut?.snapSpace ?? 0.3
    native.snapBulge = cut?.snapBulge ?? 0.15
    native.connectorName = cut?.connectorName ?? "Connector"
    native.dovetail = cut?.dovetail == true
    native.groove = nativeGroove(cut?.groove ?? CutGroove())
    native.radius = cut?.radius ?? 0.0
    native.partsPlane = cut?.parts?.plane.columns ?? []
    native.parts = (cut?.parts?.selected ?? []).map { $0 ? 1 : 0 }
    // keep_upper, keep_lower, keep_as_parts, place_on_cut_upper,
    // place_on_cut_lower, flip_upper, flip_lower
    let flags = cut?.flags() ?? []
    if flags.count == 7 {
        native.keepUpper = flags[0]
        native.keepLower = flags[1]
        native.keepAsParts = flags[2]
        native.placeOnCutUpper = flags[3]
        native.placeOnCutLower = flags[4]
        native.flipUpper = flags[5]
        native.flipLower = flags[6]
    }
    return native
}

extension NativeSettingsDialog {
    /// NativeSettingsMapping.kt's toDialog(), which NativeSettingsMapping.swift
    /// does not have yet: a message box of a load or an edit.
    func toLoadDialog() -> SettingsDialog {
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

extension NativeModelInspection {
    func toOutcome(_ mesh: ScenePath) -> ModelInspectionOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not read the model")))
        }
        return .success(.init(inspection: toInspection(mesh)))
    }

    func toInspection(_ mesh: ScenePath) -> ModelInspection {
        let fit: BuildVolumeFit = switch volumeState {
        case .inside: .inside
        case .partlyOutside: .partlyOutside
        case .outside: .outside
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
            unscaledDimensions: ModelDimensions(
                widthMillimeters: unscaledSize[0],
                depthMillimeters: unscaledSize[1],
                heightMillimeters: unscaledSize[2]
            ),
            openEdges: openEdges,
            volume: volume,
            localDimensions: ModelDimensions(widthMillimeters: localSize[0], depthMillimeters: localSize[1], heightMillimeters: localSize[2])
        )
    }
}

extension NativeImportedModels {
    /// ImportedModels in orca_engine_adapter.hpp.
    func toOutcome() -> ModelLoadOutcome {
        let shown = notices.map { $0.toLoadDialog() }
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not load the file"), notices: shown))
        }
        if cancelled {
            return .cancelled(.init(notices: shown))
        }
        if hasQuestion {
            return .question(.init(question: question.toLoadDialog(), notices: shown))
        }
        if stepMesh {
            return .stepMesh(.init(
                options: StepMeshOptions(
                    linearDeflection: stepLinearDeflection,
                    angleDeflection: stepAngleDeflection,
                    splitCompound: stepSplitCompound
                ),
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
        let projectPlates = plates.map { $0.toProjectPlate() }
        return .success(.init(
            objects: objects.map { $0.toLoadedObject() },
            notices: shown,
            appended: appended,
            selectedVolume: selectedVolume >= 0 ? Int(selectedVolume) : nil,
            project: !project
                ? nil
                : LoadedProject(
                    plates: projectPlates.isEmpty ? [ProjectPlate()] : projectPlates,
                    info: projectInfo.isEmpty ? nil : ScenePath(projectInfo)
                ),
            presetsChanged: presetsChanged,
            // native_bridge.cpp hands over no calibration for CalibrationMode::none.
            calibration: calibration.mode == .none ? nil : calibration.toParams(),
            plateCount: Int(plateCount),
            splitToObjects: splitToObjects,
            failed: failed
        ))
    }
}

extension NativeCalibrationParams {
    func toParams() -> CalibrationParams {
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

extension ProjectPlate {
    /// ProjectPlate in orca_engine_adapter.hpp.
    func toNative() -> NativeProjectPlate {
        var native = NativeProjectPlate()
        native.name = name
        native.locked = locked
        native.settings = nativeSettings(settings)
        native.layerGcodes = layerGcodes.map(nativeLayerGcode)
        native.thumbnail.width = Int32(thumbnail?.size.width ?? 0)
        native.thumbnail.height = Int32(thumbnail?.size.height ?? 0)
        native.thumbnail.path = thumbnail?.path.value ?? ""
        // The other pictures are as large as the plate's picture (to_project_plates() of native_bridge.cpp).
        native.noLightThumbnail = Self.picture(noLightThumbnail, sized: native.thumbnail)
        native.topThumbnail = Self.picture(topThumbnail, sized: native.thumbnail)
        native.pickThumbnail = Self.picture(pickThumbnail, sized: native.thumbnail)
        native.sliceInfoPath = sliceInfo?.value ?? ""
        native.gcodePath = gcode?.value ?? ""
        return native
    }

    private static func picture(_ image: ThumbnailImage?, sized thumbnail: NativeThumbnailImage) -> NativeThumbnailImage {
        var native = NativeThumbnailImage()
        native.width = thumbnail.width
        native.height = thumbnail.height
        native.path = image?.path.value ?? ""
        return native
    }
}

extension NativeProjectPlate {
    func toProjectPlate() -> ProjectPlate {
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
    func toLoadedObject() -> LoadedObject {
        let mesh = ScenePath(meshPath)
        // native_bridge.cpp hands the cut info, the origin and the mesh errors
        // of every volume over flattened, as the model's of() reads them.
        func cutInfo(_ info: NativeVolumeCutInfo) -> CutInfo {
            CutInfo.of([
                info.fromUpper ? 1.0 : 0.0,
                info.connector ? 1.0 : 0.0,
                info.processed ? 1.0 : 0.0,
                Double(info.connectorType),
                info.radiusTolerance,
                info.heightTolerance,
            ])
        }
        func origin(_ origin: NativeVolumeOrigin) -> VolumeOrigin {
            VolumeOrigin.of([Double(origin.objectIdx), Double(origin.volumeIdx)] + origin.meshOffset)
        }
        func meshErrors(_ errors: NativeMeshErrors) -> MeshErrors {
            MeshErrors.of([
                errors.openEdges,
                Int64(errors.edgesFixed),
                Int64(errors.degenerateFacets),
                Int64(errors.facetsRemoved),
                Int64(errors.facetsReversed),
                Int64(errors.backwardsEdges),
            ])
        }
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
                    cutInfo: cutInfo(part.cutInfo),
                    emboss: embossData(part.emboss, part.embossKind),
                    origin: origin(part.origin),
                    meshErrors: meshErrors(part.meshErrors)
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
                cutInfo: cutInfo(volumeCutInfo),
                emboss: embossData(volumeEmboss, volumeEmbossKind),
                origin: origin(volumeOrigin),
                meshErrors: meshErrors(volumeMeshErrors)
            ),
            instances: instances.enumerated().map { index, instance in
                // native_bridge.cpp: a copy without its 16 values has no place
                // in the assembly view, and one without its 3 offsets no offset.
                let offset = index < offsetsToAssembly.count && offsetsToAssembly[index].count == 3
                    ? vector3(offsetsToAssembly[index])
                    : Vector3(x: 0.0, y: 0.0, z: 0.0)
                return PlateInstance(
                    inspection: instance.toInspection(mesh),
                    autoDrop: autoDrops[index],
                    printable: printables[index],
                    assemble: index < assembleMatrices.count && assembleMatrices[index].count == 16
                        ? Transform3(columns: assembleMatrices[index])
                        : nil,
                    offsetToAssembly: offset == Vector3(x: 0.0, y: 0.0, z: 0.0) ? nil : offset
                )
            },
            painted: PaintedFacets(painted),
            layerRanges: layerRanges.map { range in
                LayerRange(bottom: range.bottom, top: range.top, settings: modelSettings(range.settings))
            },
            cutId: CutId.of([Int64(bitPattern: cutId.id), Int64(bitPattern: cutId.checkSum), Int64(bitPattern: cutId.connectorsCnt)]),
            inputFile: inputFile,
            layerHeightProfile: layerHeightProfile,
            brimPoints: BrimPoint.of(brimPoints),
            originTranslation: originTranslation.count == 3 ? vector3(originTranslation) : Vector3(x: 0.0, y: 0.0, z: 0.0)
        )
    }
}

extension NativeFlushVolumes {
    /// FlushVolumes and FlushVolumesUpdate in orca_engine_adapter.hpp. The
    /// facade's FlushVolumesUpdate carries `updated` beside its volumes, which
    /// native_bridge.cpp hands over as false for the volumes described.
    func toOutcome(updated: Bool = false) -> FlushVolumesOutcome {
        if status != .success {
            return .failure(.init(message: message))
        }
        return .success(.init(
            volumes: FlushVolumes(
                filaments: Int(filaments),
                nozzles: Int(nozzles),
                matrix: matrix,
                automatic: automatic,
                multipliers: multipliers,
                modified: modified
            ),
            updated: updated
        ))
    }
}

extension NativeFlushVolumesUpdate {
    func toOutcome() -> FlushVolumesOutcome {
        volumes.toOutcome(updated: updated)
    }
}

extension NativeSlicerEngine {
    static func painting(_ state: NativePaintingState) -> PaintingOutcome {
        if state.status != .success {
            return .failure(.init(message: state.message))
        }
        return .success(.init(surface: PaintedSurface(
            hit: state.hit,
            states: state.states.map { Int($0) },
            meshes: state.meshes.map(ScenePath.init),
            volumes: state.volumes.map { Int($0) },
            facets: PaintedFacets(state.facets),
            partFacets: state.partFacets.map { PaintedFacets($0) },
            canUndo: state.canUndo,
            canRedo: state.canRedo
        )))
    }

    static func validationMessage(_ text: String, _ objectIndex: Int, _ instanceIndex: Int, _ option: String) -> PlateValidationMessage? {
        text.isEmpty ? nil : PlateValidationMessage(text: text, objectIndex: objectIndex, instanceIndex: instanceIndex, option: option)
    }

    /// Outlines given as their point counts and the points' x and y, one after another.
    static func outlines(_ counts: [Int32], _ points: [Double]) -> [[Point2]] {
        var at = 0
        return counts.map { count in
            let outline = (0..<Int(count)).map { point in
                Point2(x: points[(at + point) * 2], y: points[(at + point) * 2 + 1])
            }
            at += Int(count)
            return outline
        }
    }
}

/// The text or the SVG a volume was embossed from, as the bridge hands it over (EmbossKind of orca_engine_adapter.hpp).
func embossData(_ file: String, _ kind: NativeEmbossKind) -> EmbossData? {
    let data: EmbossData? = switch kind {
    case .text: EmbossData(file: ScenePath(file), kind: .text)
    case .svg: EmbossData(file: ScenePath(file), kind: .svg)
    case .none: nil
    }
    return file.isEmpty ? nil : data
}

extension ObjectCut {
    /// ObjectCut's flags in the order the native bridge reads them.
    func flags() -> [Bool] {
        [keepUpper, keepLower, keepAsParts, placeOnCutUpper, placeOnCutLower, flipUpper, flipLower]
    }
}

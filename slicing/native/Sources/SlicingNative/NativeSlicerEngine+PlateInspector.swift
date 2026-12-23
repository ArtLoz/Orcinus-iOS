import CoreModel
import Foundation
import NativeBridge
import SlicingAPI

// PlateInspector of the Android version's NativeSlicerEngine.kt, in the order
// of the Kotlin class; its mappers are in NativePlateMapping.swift.
extension NativeSlicerEngine: PlateInspector {
    public func describePlate(profiles: SlicingProfileSelection, directory: ScenePath) async -> PlateDescriptionOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let plate = try NativeBindings.describePlate(profiles: nativeProfiles(profiles), outputDir: directory.value)
            if plate.status != .success {
                return .failure(.init(message: plate.message.ifBlank("OrcaSlicer could not describe the plate")))
            }
            return .success(.init(description: PlateDescription(
                geometry: PlateGeometry(
                    printableArea: points(plate.printableArea),
                    printableHeight: plate.printableHeight,
                    plateTriangles: points(plate.plateTriangles.map(Double.init)),
                    excludeTriangles: points(plate.excludeTriangles.map(Double.init)),
                    thinGridLines: points(plate.thinGridLines.map(Double.init)),
                    boldGridLines: points(plate.boldGridLines.map(Double.init)),
                    bedModel: plate.bedModelMesh.isBlank ? nil : ScenePath(plate.bedModelMesh),
                    bedTexture: plate.bedTexture.isBlank ? nil : ScenePath(plate.bedTexture),
                    buildVolumeShape: BuildVolumeShape.allCases.getOrNull(Int(plate.buildVolumeType)) ?? .custom,
                    circle: Int(plate.buildVolumeType) == BuildVolumeShape.circle.ordinal
                        ? PlateCircle(center: Point2(x: plate.circleCenterX, y: plate.circleCenterY), radius: plate.circleRadius)
                        : nil,
                    defaultBed: plate.defaultBed,
                    bedTypeLogo: plate.bedTypeLogo,
                    bedLogos: plate.logoKinds.indices.compactMap { index in
                        BedLogoKind.allCases.getOrNull(Int(plate.logoKinds[index])).map { kind in
                            BedLogo(
                                kind: kind,
                                bedType: plate.logoBedTypes[index],
                                texture: ScenePath(plate.logoTextures[index]),
                                x: plate.logoRects[index * 4],
                                y: plate.logoRects[index * 4 + 1],
                                width: plate.logoRects[index * 4 + 2],
                                height: plate.logoRects[index * 4 + 3]
                            )
                        }
                    },
                    imexZones: imexZones(plate),
                    imexTheme: ImexVizTheme.allCases.getOrNull(Int(plate.imexVizTheme)) ?? .standard,
                    imexMarkerPlans: imexMarkerPlans(plate),
                    imexGhostHeads: plate.imexGhostHeads.indices.map { index in
                        ImexGhostHead(
                            mode: plate.imexGhostModes[index],
                            head: Int(plate.imexGhostHeads[index]),
                            transform: Transform3(columns: Array(plate.imexGhostTransforms[(index * 16)..<(index * 16 + 16)]))
                        )
                    },
                    exclusionVolumes: exclusionVolumesOf(
                        plate.exclusionVolumeExtruders.map { Int($0) },
                        plate.exclusionVolumeRanges,
                        plate.exclusionVolumeCounts.map { Int($0) },
                        points(plate.exclusionVolumePoints.map(Double.init))
                    ),
                    exclusionColors: colorsOf(plate.exclusionExtruderColors),
                    beltOpenY: plate.beltOpenY,
                    gravityUp: plate.gravityUp.count == 3 ? vector3(plate.gravityUp) : nil
                ),
                filamentColor: Self.decodeColor(plate.filamentColour),
                hotendModel: plate.hotendModelMesh.isBlank ? nil : ScenePath(plate.hotendModelMesh)
            )))
        }
    }

    public func inspect(
        model: ModelSource,
        profiles: SlicingProfileSelection,
        mesh: ScenePath,
        plate: [PlacedModel]
    ) async -> ModelInspectionOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.inspectModel(
                modelPath: model.nativePath,
                profiles: nativeProfiles(profiles),
                meshPath: mesh.value,
                plate: nativePlate(plate)
            ).toOutcome(mesh)
        }
    }

    public func load(
        sources: [ModelPath],
        profiles: SlicingProfileSelection,
        plate: [PlacedModel],
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>,
        load: ModelLoad,
        chosen: Bool,
        stepMeshes: LinkedHashMap<Int, StepMeshOptions>,
        askMulti: Bool,
        textures: LinkedHashMap<Int, TextureImportChoice>,
        progress: @escaping @Sendable (_ percent: Int, _ file: String) -> Void
    ) async -> ModelLoadOutcome {
        let engineStatus = await status()
        if !engineStatus.ready {
            return .failure(.init(message: engineStatus.message ?? "OrcaSlicer engine is not ready"))
        }
        let stepMesh = sources.indices.map { stepMeshes[$0] }
        let texture = sources.indices.map { textures[$0] }
        loadCancelled.reset()
        // The dialog changes only when what it shows does.
        let shown = ShownProgress()
        let loadCancelled = loadCancelled
        return await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.importModels(
                sourcePaths: sources.map(\.value),
                profiles: nativeProfiles(profiles),
                plate: nativePlate(plate),
                outputPrefix: prefix.value,
                answers: answers.nativeAnswers(),
                load: NativeModelLoad(rawValue: Int64(load.ordinal)) ?? .geometry,
                chosen: chosen,
                stepMeshes: stepMesh.map(nativeStepMesh),
                askMulti: askMulti,
                textures: texture.map(nativeTextureChoice),
                progress: { percent, file in
                    if shown.changes(to: Int(percent), file) {
                        progress(Int(percent), file)
                    }
                    return !loadCancelled.isSet
                }
            ).toOutcome()
        }
    }

    public nonisolated func cancelLoad() {
        loadCancelled.set()
    }

    public func loadGcode(
        gcode: OutputPath,
        toolpaths: ScenePath,
        sliceInfo: ScenePath?,
        plateIndex: Int,
        plateCount: Int,
        applyBedType: Bool
    ) async -> GcodeLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.loadGcode(
                gcodePath: gcode.value,
                toolpathsPath: toolpaths.value,
                sliceInfoPath: sliceInfo?.value ?? "",
                plateIndex: Int32(plateIndex),
                plateCount: Int32(plateCount),
                applyBedType: applyBedType
            )
            if result.status != .success {
                return .failure(.init(message: result.message))
            }
            return .success(.init(
                statistics: SliceStatistics(
                    layerCount: Int(result.layerCount),
                    estimatedPrintTimeSeconds: result.estimatedPrintTimeSeconds,
                    filamentMillimeters: Double(result.filamentMicrometers) / 1_000.0,
                    cost: result.totalCost,
                    filaments: filamentUsagesOf(
                        filaments: result.filaments.map { Int($0.filament) },
                        amounts: result.filaments.flatMap { $0.model + $0.support + $0.flushed + $0.wipeTower }
                    )
                ),
                toolpaths: result.toolpathsWritten ? toolpaths : nil,
                sliceInfo: result.sliceInfoWritten ? sliceInfo : nil,
                settingsIds: GcodeSettingsIds(printer: result.printerSettings, print: result.printSettings, filaments: result.filamentSettings),
                valid: result.valid,
                bedTypeChanged: result.bedTypeChanged
            ))
        }
    }

    public func editObjects(
        plate: [PlacedModel],
        indexes: [Int],
        edit: ObjectEdit,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>,
        volumes: [Int]
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.editObjects(
                plate: nativePlate(plate),
                objects: indexes,
                edit: NativeObjectEdit(rawValue: Int64(edit.ordinal)) ?? .splitToObjects,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value,
                answers: answers.nativeAnswers(),
                volumes: volumes.map { Int32($0) }
            ).toOutcome()
        }
    }

    public func edit(
        plate: [PlacedModel],
        index: Int,
        edit: ObjectEdit,
        volume: Int?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        answers: LinkedHashMap<String, Bool>,
        cut: ObjectCut?
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.editObject(
                plate: nativePlate(plate),
                object: index,
                edit: NativeObjectEdit(rawValue: Int64(edit.ordinal)) ?? .splitToObjects,
                volume: Int32(volume ?? -1),
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value,
                answers: answers.nativeAnswers(),
                cut: nativeCut(cut)
            ).toOutcome()
        }
    }

    public func beginCut(plateObject: PlacedModel, instance: Int, profiles: SlicingProfileSelection) async -> CutObjectOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let cut = try NativeBindings.beginCut(
                object: nativeObject(plateObject),
                instance: Int32(instance),
                profiles: nativeProfiles(profiles)
            )
            if cut.status != .success {
                return .failure(.init(message: cut.message))
            }
            return .success(.init(min: vector3(cut.min), max: vector3(cut.max)))
        }
    }

    public func describeCutPlane(
        plane: Transform3,
        connectors: [CutConnector],
        snapSpace: Double,
        snapBulge: Double,
        groove: CutGroove?,
        preview: Bool,
        parts: CutPartSelection?,
        meshPrefix: ScenePath
    ) async -> CutPlaneOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let described = try NativeBindings.describeCutPlane(
                plane: plane.columns,
                connectors: connectors.map(nativeConnector),
                snapSpace: snapSpace,
                snapBulge: snapBulge,
                dovetail: groove != nil,
                groove: nativeGroove(groove ?? CutGroove()),
                preview: preview,
                meshPrefix: meshPrefix.value,
                partsPlane: parts?.plane.columns ?? [],
                parts: (parts?.selected ?? []).map { $0 ? 1 : 0 }
            )
            if described.status != .success {
                return .failure(.init(message: described.message))
            }
            return .success(.init(plane: CutPlaneDescription(
                min: vector3(described.min),
                max: vector3(described.max),
                validContour: described.validContour,
                contour: described.contour.isEmpty ? nil : ScenePath(described.contour),
                section: described.section.isEmpty ? nil : ScenePath(described.section),
                invalidConnectors: described.invalidConnectors.map { Int($0) },
                outsideCutContour: Int(described.outsideCutContour),
                outsideBoundingBox: Int(described.outsideBoundingBox),
                overlap: described.overlap,
                connectorMeshes: described.connectorMeshes.map(ScenePath.init),
                groovePlane: described.groovePlane.isEmpty ? nil : ScenePath(described.groovePlane),
                validGroove: described.validGroove,
                previewParts: described.previewParts.map { part in
                    CutPreviewPart(mesh: ScenePath(part.mesh), upper: part.upper, modifier: part.modifier)
                }
            )))
        }
    }

    public func selectCutPart(parts: CutPartSelection, origin: Vector3, direction: Vector3, meshPrefix: ScenePath) async -> CutPartsOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let selection = try NativeBindings.selectCutPart(
                partsPlane: parts.plane.columns,
                selected: parts.selected.map { $0 ? 1 : 0 },
                origin: [origin.x, origin.y, origin.z],
                direction: [direction.x, direction.y, direction.z],
                meshPrefix: meshPrefix.value
            )
            if selection.status != .success {
                return .failure(.init(message: selection.message))
            }
            return .success(.init(parts: selection.parts.map { part in
                CutPreviewPart(mesh: ScenePath(part.mesh), upper: part.upper, modifier: part.modifier)
            }))
        }
    }

    public func endCut() async {
        await thread.perform { _ = try? NativeBindings.endCut() }
    }

    public func saveProject(
        path: ScenePath,
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plates: [ProjectPlate],
        projectInfo: ScenePath?,
        currentPlate: Int,
        sliced: SlicedPlates
    ) async -> ProjectSaveOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let saved = try NativeBindings.saveProject(
                path: path.value,
                plate: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plates: plates.map { $0.toNative() },
                projectInfo: projectInfo?.value ?? "",
                currentPlate: Int32(currentPlate),
                sliced: NativeSlicedPlates(rawValue: Int64(sliced.ordinal)) ?? NativeSlicedPlates.none
            )
            if saved.status == .success {
                return .success
            }
            return .failure(.init(message: saved.message.ifBlank("OrcaSlicer could not save the project")))
        }
    }

    public func exportMesh(
        plate: [PlacedModel],
        index: Int,
        format: MeshFormat,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> MeshExportOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let exported = try NativeBindings.exportObjectMesh(
                plate: nativePlate(plate),
                objectIndex: index,
                format: NativeMeshFormat(rawValue: Int64(format.ordinal)) ?? .stl,
                profiles: nativeProfiles(profiles),
                path: path.value
            )
            if exported.status != .success {
                return .failure(.init(message: exported.message.ifBlank("OrcaSlicer could not export the object")))
            }
            return .success(.init(warning: exported.warning.isBlank ? nil : exported.warning))
        }
    }

    public func exportMeshes(
        plate: [PlacedModel],
        copies: [SelectedCopy],
        multi: Bool,
        format: MeshFormat,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> MeshExportOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let exported = try NativeBindings.exportMeshes(
                plate: nativePlate(plate),
                copies: copies.map { (Int32($0.objectIndex), Int32($0.instanceIndex)) },
                multi: multi,
                format: NativeMeshFormat(rawValue: Int64(format.ordinal)) ?? .stl,
                profiles: nativeProfiles(profiles),
                path: path.value
            )
            if exported.status != .success {
                return .failure(.init(message: exported.message.ifBlank("OrcaSlicer could not export the objects")))
            }
            // native_bridge.cpp names a file the facade gave no name "".
            let files = exported.paths.indices.map { index in
                ExportedMesh(name: exported.names.getOrNull(index) ?? "", path: ScenePath(exported.paths[index]))
            }
            return .success(.init(warning: exported.warning.isBlank ? nil : exported.warning, files: files))
        }
    }

    public func simplifyVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        config: SimplifyConfig,
        profiles: SlicingProfileSelection,
        path: ScenePath
    ) async -> SimplifyOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let simplified = try NativeBindings.simplifyVolume(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                config: nativeSimplify(config),
                profiles: nativeProfiles(profiles),
                path: path.value
            )
            if simplified.status != .success {
                return .failure(.init(message: simplified.message.ifBlank("OrcaSlicer could not simplify the model")))
            }
            return .success(.init(triangles: simplified.triangleCount, original: simplified.originalCount))
        }
    }

    public func setVolumeType(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.setVolumeType(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                type: NativeVolumeType(rawValue: Int64(type.ordinal)) ?? .part,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func applySimplify(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        config: SimplifyConfig,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.applySimplify(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                config: nativeSimplify(config),
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func replaceVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        source: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        stepMesh: StepMeshOptions?
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.replaceVolume(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                sourcePath: source.value,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value,
                stepMesh: nativeStepMesh(stepMesh)
            ).toOutcome()
        }
    }

    public func placeVolume(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        matrix: Transform3,
        manipulation: VolumeManipulation,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        inAssembly: Bool
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.placeVolume(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                matrix: matrix.columns,
                // Manipulation::move, rotate and scale of orca_engine_adapter.hpp.
                manipulation: NativeManipulation(rawValue: Int64(manipulation.ordinal)) ?? .move,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value,
                inAssembly: inAssembly
            ).toOutcome()
        }
    }

    public func meshBoolean(
        plate: [PlacedModel],
        index: Int,
        source: Int,
        tool: Int,
        operation: MeshBooleanOperation,
        deleteInput: Bool,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.meshBoolean(
                plate: nativePlate(plate),
                objectIndex: index,
                source: Int32(source),
                tool: Int32(tool),
                operation: NativeMeshBooleanOperation(rawValue: Int64(operation.ordinal)) ?? .union,
                deleteInput: deleteInput,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func moveVolume(
        plate: [PlacedModel],
        index: Int,
        from: Int,
        to: Int,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.moveVolume(
                plate: nativePlate(plate),
                objectIndex: index,
                from: Int32(from),
                to: Int32(to),
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func reloadVolumes(
        plate: [PlacedModel],
        index: Int,
        volumes: [Int],
        source: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.reloadVolumes(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndices: volumes.map { Int32($0) },
                sourcePath: source.value,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func loadVolume(
        plate: [PlacedModel],
        index: Int,
        source: ModelPath,
        name: String,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        stepMesh: StepMeshOptions?
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.loadVolume(
                plate: nativePlate(plate),
                objectIndex: index,
                sourcePath: source.value,
                name: name,
                type: NativeVolumeType(rawValue: Int64(type.ordinal)) ?? .part,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value,
                stepMesh: nativeStepMesh(stepMesh)
            ).toOutcome()
        }
    }

    public func stepTriangleCount(source: ModelPath, linearDeflection: Double, angleDeflection: Double) async -> Int64 {
        await thread.perform {
            (try? NativeBindings.stepTriangleCount(path: source.value, linearDeflection: linearDeflection, angleDeflection: angleDeflection)) ?? 0
        }
    }

    // Not on the engine thread's queue behind the count it stops.
    public nonisolated func stopStepTriangleCount() async {
        _ = try? NativeBindings.stopStepTriangleCount()
    }

    public func releaseStepFile() async {
        await thread.perform { _ = try? NativeBindings.releaseStepFile() }
    }

    public func texturePainting(
        source: ModelPath,
        request: TexturePaintingRequest,
        prefix: ScenePath,
        progress: @escaping @Sendable (_ percent: Int) -> Void
    ) async -> TexturePaintingOutcome {
        let shown = ShownProgress()
        return await onEngineThread({ _ in .failed }) { () throws(NativeEngineError) in
            var native = NativeTexturePaintingRequest()
            native.colorCount = Int32(request.colorCount)
            native.smooth = Int32(request.smooth)
            native.repair = NativeTextureMeshRepair(rawValue: Int64(request.repair.ordinal)) ?? .ask
            let painting = try NativeBindings.texturePainting(
                path: source.value,
                request: native,
                outputPrefix: prefix.value,
                progress: { shown.tell(Int($0), progress) }
            )
            if painting.cancelled {
                return .cancelled
            }
            if painting.repairRequired {
                return .repairRequired
            }
            if !painting.ok {
                return .failed
            }
            return .painted(.init(
                clusterColors: painting.clusterColors,
                mesh: ScenePath(painting.paintedMesh),
                colors: ScenePath(painting.paintedColors)
            ))
        }
    }

    // Not on the engine thread's queue behind the computation it stops.
    public nonisolated func cancelTexturePainting() {
        _ = try? NativeBindings.cancelTexturePainting()
    }

    public func releaseTextures() async {
        await thread.perform { _ = try? NativeBindings.releaseTextures() }
    }

    public func addPrimitive(
        plate: [PlacedModel],
        shape: String,
        name: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath,
        size: [Double]
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.addPrimitive(
                plate: nativePlate(plate),
                shape: shape,
                name: name,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value,
                size: size
            ).toOutcome()
        }
    }

    public func prepareCalibration(
        params: CalibrationParams,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.prepareCalibration(
                params: nativeCalibration(params),
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func describeCalibrationPrinter(profiles: SlicingProfileSelection) async -> CalibrationPrinterOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let printer = try NativeBindings.describeCalibrationPrinter(profiles: nativeProfiles(profiles))
            if printer.status != .success {
                return .failure(.init(message: printer.message))
            }
            return .success(.init(printer: CalibrationPrinter(
                gcodeFlavor: printer.gcodeFlavor,
                junctionDeviation: printer.junctionDeviation,
                shaperTypes: printer.shaperTypes,
                beltPrinter: printer.beltPrinter,
                beltTilted: printer.beltTilted,
                beltTempTowers: stride(from: 0, to: printer.beltTempTowers.count - 1, by: 2).map { index in
                    BeltTempTower(start: Int(printer.beltTempTowers[index]), end: Int(printer.beltTempTowers[index + 1]))
                }
            )))
        }
    }

    public func prepareFlowRateCalibration(
        test: FlowRateCalibration,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.prepareFlowRateCalibration(
                linear: test.linear,
                pass: Int32(test.pass),
                topSurfacePattern: test.topSurfacePattern,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    // A file of the resources, which waits for no engine call.
    public nonisolated func handyModel(file: String) async -> ModelPath? {
        // resources/handy_models, which the app packs with the profiles.
        let model = directories.resources.appending(path: "\(Self.handyModels)/\(file)")
        var directory: ObjCBool = false
        let isFile = FileManager.default.fileExists(atPath: fileSystemPath(model), isDirectory: &directory) && !directory.boolValue
        return isFile && model.deletingLastPathComponent().lastPathComponent == Self.handyModels ? ModelPath(fileSystemPath(model)) : nil
    }

    public func pasteVolumes(
        plate: [PlacedModel],
        index: Int,
        instance: Int,
        source: PlacedModel,
        volumes: [Int],
        sameInputFile: Bool,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.pasteVolumes(
                plate: nativePlate(plate),
                objectIndex: index,
                instance: instance,
                source: nativeObject(source),
                volumes: volumes.map { Int32($0) },
                sameInputFile: sameInputFile,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func copy(
        plate: [PlacedModel],
        sources: [PlacedModel],
        count: Int,
        placement: CopyPlacement,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.copyObjects(
                plate: nativePlate(plate),
                sources: nativePlate(sources),
                count: Int32(count),
                placement: NativeCopyPlacement(rawValue: Int64(placement.ordinal)) ?? .keep,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            ).toOutcome()
        }
    }

    public func place(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        previous: Transform3,
        placement: Transform3,
        autoDrop: Bool,
        manipulation: Manipulation,
        instance: Int
    ) async -> ModelInspectionOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let code: Int64 = switch manipulation {
            case .move: 0
            case .rotate: 1
            case .scale: 2
            case .resetRotation: 3
            case .layOnFace: 4
            case .ensureOnBed: 5
            case .mirror(let mirror): 6 + Int64(mirror.axis.ordinal)
            case .center: 9
            case .drop: 10
            case .objectChanged: 11
            }
            var faceNormal: [Double] = []
            if case .layOnFace(let face) = manipulation {
                faceNormal = [face.normal.x, face.normal.y, face.normal.z]
            }
            let placed = try NativeBindings.placeInstance(
                object: nativeObject(plateObject),
                // native_bridge.cpp takes no copy before the first.
                instance: max(instance, 0),
                profiles: nativeProfiles(profiles),
                previousPlacement: previous.columns,
                placement: placement.columns,
                autoDrop: autoDrop,
                manipulation: NativeManipulation(rawValue: code) ?? .move,
                faceNormal: faceNormal
            )
            // native_bridge.cpp reports a placement that failed as its inspection.
            var inspection = placed.inspection
            if placed.status != .success {
                inspection.status = placed.status
                inspection.message = placed.message
            }
            switch inspection.toOutcome(plateObject.mesh) {
            case .failure(let failure):
                return .failure(failure)
            case .success(var success):
                success.synchronized = LinkedHashMap(placed.synchronizedIndexes.indices.map { index in
                    (Int(placed.synchronizedIndexes[index]), placed.synchronized[index].toInspection(plateObject.mesh))
                })
                return .success(success)
            }
        }
    }

    public func describeWipeTower(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings
    ) async -> WipeTowerOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let tower = try NativeBindings.describeWipeTower(
                plate: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plateSettings: nativeSettings(plateSettings)
            )
            if tower.status != .success {
                return .failure(.init(message: tower.message))
            }
            var flushInto = Set<FlushOption>()
            if tower.flushIntoInfill { flushInto.insert(.infill) }
            if tower.flushIntoObjects { flushInto.insert(.objects) }
            if tower.flushIntoSupport { flushInto.insert(.support) }
            return .success(.init(tower: WipeTower(
                shown: tower.shown,
                x: tower.x,
                y: tower.y,
                width: tower.width,
                depth: tower.depth,
                height: tower.height,
                rotation: tower.rotation,
                brimWidth: tower.brimWidth,
                filaments: tower.filaments.map { Int($0) },
                primeTower: tower.primeTower,
                flushInto: flushInto
            )))
        }
    }

    public func ensureBeltPurgeTower(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings,
        signatures: [Int64],
        prefix: ScenePath
    ) async -> BeltPurgeTowerOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let towers = try NativeBindings.ensureBeltPurgeTower(
                plate: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plateSettings: nativeSettings(plateSettings),
                signatures: signatures,
                outputPrefix: prefix.value
            )
            if towers.status != .success {
                return .failure(.init(message: towers.message))
            }
            guard case .success(let added) = towers.added.toOutcome() else {
                return .failure(.init(message: towers.message))
            }
            return .success(.init(removed: towers.removed.map { Int($0) }, added: added.objects, signatures: towers.signatures))
        }
    }

    public func describeFlushVolumes(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings
    ) async -> FlushVolumesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.describeFlushVolumes(
                plate: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plateSettings: nativeSettings(plateSettings)
            ).toOutcome()
        }
    }

    public func updateFlushVolumes(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: ModelSettings,
        change: FlushVolumesChange,
        index: Int
    ) async -> FlushVolumesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.updateFlushVolumes(
                plate: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plateSettings: nativeSettings(plateSettings),
                change: NativeFlushVolumesChange(rawValue: Int64(change.ordinal)) ?? .filamentAdded,
                index: Int64(index)
            ).toOutcome()
        }
    }

    public func paintedColors(plateObject: PlacedModel, profiles: SlicingProfileSelection, meshPrefix: ScenePath) async -> PaintingOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.paintedColors(
                object: nativeObject(plateObject),
                profiles: nativeProfiles(profiles),
                meshPrefix: meshPrefix.value
            ))
        }
    }

    public func shiftPaintedFilaments(
        plateObject: PlacedModel,
        firstFilament: Int,
        profiles: SlicingProfileSelection,
        outputPrefix: ScenePath
    ) async -> PaintingOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.shiftPaintedFilaments(
                object: nativeObject(plateObject),
                firstFilament: Int32(firstFilament),
                profiles: nativeProfiles(profiles),
                outputPrefix: outputPrefix.value
            ))
        }
    }

    public func renumberPaintedFilaments(
        plateObject: PlacedModel,
        filamentCount: Int,
        deletedFilament: Int,
        replaceFilament: Int,
        profiles: SlicingProfileSelection,
        outputPrefix: ScenePath
    ) async -> PaintingOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.renumberPaintedFilaments(
                object: nativeObject(plateObject),
                filamentCount: Int32(filamentCount),
                deletedFilament: Int32(deletedFilament),
                replaceFilament: Int32(replaceFilament),
                profiles: nativeProfiles(profiles),
                outputPrefix: outputPrefix.value
            ))
        }
    }

    public func beginPainting(
        plateObject: PlacedModel,
        kind: PaintKind,
        profiles: SlicingProfileSelection,
        meshPrefix: ScenePath,
        placement: PaintPlacement
    ) async -> PaintingOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            var paintPlacement = NativePaintPlacement()
            paintPlacement.instance = Int32(placement.instance)
            paintPlacement.assemblyView = placement.assemblyView
            paintPlacement.explosionRatio = placement.explosionRatio
            paintPlacement.textureSlot = Int32(placement.textureSlot)
            return Self.painting(try NativeBindings.beginPainting(
                object: nativeObject(plateObject),
                kind: NativePaintKind(rawValue: Int64(kind.ordinal)) ?? .supports,
                profiles: nativeProfiles(profiles),
                meshPrefix: meshPrefix.value,
                placement: paintPlacement
            ))
        }
    }

    public func assemblySection(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        normal: Vector3,
        offset: Double,
        explosionRatio: Double,
        meshPath: ScenePath
    ) async -> ScenePath? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            let section = try NativeBindings.assemblySection(
                plate: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plane: [normal.x, normal.y, normal.z, offset],
                explosionRatio: explosionRatio,
                meshPath: meshPath.value
            )
            return section.mesh.isEmpty ? nil : ScenePath(section.mesh)
        }
    }

    public func fuzzySkinDisabled(plateObject: PlacedModel, profiles: SlicingProfileSelection) async -> Bool {
        await whenReady({ _ in false }) { () throws(NativeEngineError) in
            try NativeBindings.fuzzySkinDisabled(object: nativeObject(plateObject), profiles: nativeProfiles(profiles))
        }
    }

    public func paint(stroke: PaintStroke, meshPrefix: ScenePath) async -> PaintingOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            var native = NativePaintStroke()
            native.origin = [stroke.origin.x, stroke.origin.y, stroke.origin.z]
            native.direction = [stroke.direction.x, stroke.direction.y, stroke.direction.z]
            native.path = stroke.pathValues()
            native.state = Int32(stroke.state)
            native.radius = stroke.radius
            native.tool = NativePaintTool(rawValue: Int64(stroke.tool.ordinal)) ?? .brush
            native.angle = stroke.angle
            native.overhangAngle = stroke.overhangAngle
            native.starts = stroke.startsStroke
            native.cursorHeight = stroke.cursorHeight
            native.clippingPlane = stroke.clipping.values()
            native.sinkingLimit = stroke.sinkingLimit
            return Self.painting(try NativeBindings.paint(stroke: native, meshPrefix: meshPrefix.value))
        }
    }

    public func paintingSection(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3,
        plane: ClippingPlane,
        meshPath: ScenePath
    ) async -> ScenePath? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            let section = try NativeBindings.paintingSection(
                object: nativeObject(plateObject),
                profiles: nativeProfiles(profiles),
                placement: placement.columns,
                plane: Optional(plane).values(),
                meshPath: meshPath.value
            )
            return section.mesh.isEmpty ? nil : ScenePath(section.mesh)
        }
    }

    public func sectionViewCut(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plane: ClippingPlane,
        meshPath: ScenePath
    ) async -> ScenePath? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            let section = try NativeBindings.sectionViewCut(
                plate: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plane: Optional(plane).values(),
                meshPath: meshPath.value
            )
            return section.mesh.isEmpty ? nil : ScenePath(section.mesh)
        }
    }

    public func undoPainting(meshPrefix: ScenePath) async -> PaintingOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.undoPainting(meshPrefix: meshPrefix.value))
        }
    }

    public func redoPainting(meshPrefix: ScenePath) async -> PaintingOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.redoPainting(meshPrefix: meshPrefix.value))
        }
    }

    public func clearPainting(meshPrefix: ScenePath) async -> PaintingOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.clearPainting(meshPrefix: meshPrefix.value))
        }
    }

    public func remapPainting(remap: [Int], meshPrefix: ScenePath) async -> PaintingOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.remapPainting(remap: remap.map { Int32($0) }, meshPrefix: meshPrefix.value))
        }
    }

    public func setGapFill(gapArea: Double?, meshPrefix: ScenePath) async -> PaintingOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.setGapFill(gapArea: gapArea ?? -1.0, meshPrefix: meshPrefix.value))
        }
    }

    public func fillGaps(meshPrefix: ScenePath) async -> PaintingOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.fillGaps(meshPrefix: meshPrefix.value))
        }
    }

    public func endPainting() async -> PaintingOutcome {
        await onEngineThread({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            Self.painting(try NativeBindings.endPainting())
        }
    }

    public func placeObjects(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        manipulation: PlateManipulation
    ) async -> PlateInspectionOutcome {
        await placeJob(plate, profiles, manipulation, job: 0, progress: nil)
    }

    public func placeObjects(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        manipulation: PlateManipulation,
        job: Int64,
        progress: @escaping @Sendable (PlateJobProgress) -> Void
    ) async -> PlateInspectionOutcome {
        await placeJob(plate, profiles, manipulation, job: job, progress: progress)
    }

    public nonisolated func cancelPlacement(job: Int64) {
        _ = try? NativeBindings.cancelPlacement(job: job)
    }

    private func placeJob(
        _ plate: [PlacedModel],
        _ profiles: SlicingProfileSelection,
        _ manipulation: PlateManipulation,
        job: Int64,
        progress: (@Sendable (PlateJobProgress) -> Void)?
    ) async -> PlateInspectionOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let selected: Set<ScenePath> = switch manipulation {
            case .autoOrient(let autoOrient): autoOrient.selected
            case .fillBed(let fillBed): [fillBed.mesh]
            default: []
            }
            let arrange: ArrangeSettings = switch manipulation {
            case .arrange(let all): all.settings
            case .arrangePlate(let arrangePlate): arrangePlate.settings
            case .fillBed(let fillBed): fillBed.settings
            default: ArrangeSettings()
            }
            let code: Int64 = switch manipulation {
            case .autoOrient: 0
            case .arrange: 1
            case .updatePrintVolume: 2
            case .arrangePlate: 3
            case .fillBed: 4
            }
            let selectedInstance: Int = switch manipulation {
            case .fillBed(let fillBed): fillBed.instance ?? -1
            default: -1
            }
            var arrangeSettings = NativeArrangeSettings()
            arrangeSettings.distance = arrange.distance
            arrangeSettings.enableRotation = arrange.enableRotation
            arrangeSettings.allowMultiMaterialsOnSamePlate = arrange.allowMultiMaterialsOnSamePlate
            arrangeSettings.alignToYAxis = arrange.alignToYAxis
            arrangeSettings.avoidExtrusionCaliRegion = arrange.avoidExtrusionCaliRegion
            let locked = manipulation.lockedPlates
            var tell: (@Sendable (NativePlateJob, Int32, String) -> Void)?
            if let progress {
                tell = { kind, percent, name in
                    progress(PlateJobProgress(job: PlateJob.allCases[Int(kind.rawValue)], percent: Int(percent), name: name))
                }
            }
            let result = try NativeBindings.placeObjects(
                plate: nativePlate(plate),
                selected: plate.map { selected.contains($0.mesh) },
                profiles: nativeProfiles(profiles),
                manipulation: NativePlateManipulation(rawValue: code) ?? .autoOrient,
                arrangeSettings: arrangeSettings,
                selectedInstance: Int32(selectedInstance),
                lockedPlates: (0..<((locked.max() ?? -1) + 1)).map { locked.contains($0) },
                plateSettings: nativeSettings(manipulation.plateSettings),
                progress: tell,
                job: job
            )
            if result.status == .success && result.canceled {
                return .cancelled
            }
            if result.status != .success || result.objects.count != plate.count {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not place the objects")))
            }
            return .success(.init(
                inspections: result.objects.enumerated().map { index, copies in
                    copies.instances.map { $0.toInspection(plate[index].mesh) }
                },
                plates: Int(result.plateCount),
                objectOrder: result.objectOrder.map { Int($0) },
                zeroSizeObjects: result.zeroSizeObjects
            ))
        }
    }

    public func addPart(
        plateObject: PlacedModel,
        shape: String,
        type: VolumeType,
        profiles: SlicingProfileSelection,
        mesh: ScenePath,
        size: [Double]
    ) async -> ModelInspectionOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.addObjectPart(
                object: nativeObject(plateObject),
                shape: shape,
                type: NativeVolumeType(rawValue: Int64(type.ordinal)) ?? .part,
                profiles: nativeProfiles(profiles),
                meshPath: mesh.value,
                shapeSize: size
            ).toOutcome(mesh)
        }
    }

    public func flatteningPlanes(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3
    ) async -> FlatteningPlanesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.describeFlatteningPlanes(
                object: nativeObject(plateObject),
                profiles: nativeProfiles(profiles),
                placement: placement.columns
            )
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not find the faces")))
            }
            return .success(.init(planes: result.planes.map { plane in
                // native_bridge.cpp counts a plane's points as a third of its vertices' values.
                let polygon = (0..<(plane.vertices.count / 3)).map { point in
                    Vector3(
                        x: Double(plane.vertices[point * 3]),
                        y: Double(plane.vertices[point * 3 + 1]),
                        z: Double(plane.vertices[point * 3 + 2])
                    )
                }
                return FlatteningPlane(normal: vector3(plane.normal), polygon: polygon)
            }))
        }
    }

    public func describeVolume(
        plateObject: PlacedModel,
        profiles: SlicingProfileSelection,
        placement: Transform3,
        volume: Int
    ) async -> VolumeDescriptionOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let result = try NativeBindings.describeVolume(
                object: nativeObject(plateObject),
                profiles: nativeProfiles(profiles),
                placement: placement.columns,
                volumeIndex: volume
            )
            if result.status != .success {
                return .failure(.init(message: result.message.ifBlank("OrcaSlicer could not describe the volume")))
            }
            // As native_bridge.cpp hands it over: the sphere's centre and radius,
            // then size and centre per reference system, then the volume, the
            // triangles and the open edges.
            var values = result.sphereCenter + [result.sphereRadius]
            for type in result.boxSizes.indices {
                values += result.boxSizes[type] + result.boxCenters[type]
            }
            values += [result.meshVolume, Double(result.facetCount), Double(result.openEdges)]
            return .success(.init(description: VolumeDescription.of(values)))
        }
    }

    // The plate is the engine's to remember whether or not it has loaded yet.
    public func selectPlate(index: Int, count: Int) async {
        await thread.perform {
            _ = try? NativeBindings.selectPlate(index: Int32(index), count: Int32(count))
            self.plateIndex.withLock { $0 = max(0, min(index, count - 1)) }
        }
    }

    public func validatePlate(plate: [PlacedModel], profiles: SlicingProfileSelection, plateSettings: ModelSettings) async -> PlateValidation? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            let result = try NativeBindings.validatePlate(
                plate: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plateSettings: nativePrintSettings(plateSettings, plate: self.plateIndex.withLock { $0 })
            )
            if !result.read {
                return nil
            }
            return PlateValidation(
                error: Self.validationMessage(result.error.text, Int(result.error.object), Int(result.error.instance), result.error.option),
                warnings: result.warnings.compactMap { warning in
                    Self.validationMessage(warning.text, Int(warning.object), Int(warning.instance), warning.option)
                },
                notices: result.noticeKinds.indices.compactMap { index in
                    PlateNoticeKind.allCases.getOrNull(Int(result.noticeKinds[index])).map { PlateNotice(kind: $0, text: result.noticeTexts[index]) }
                },
                clearance: Self.outlines(result.clearanceCounts, result.clearance),
                clearanceFill: (0..<(result.clearanceFill.count / 2)).map { point in
                    Point2(x: result.clearanceFill[point * 2], y: result.clearanceFill[point * 2 + 1])
                },
                heightLimitFill: (0..<(result.heightFill.count / 3)).map { point in
                    Vector3(x: result.heightFill[point * 3], y: result.heightFill[point * 3 + 1], z: result.heightFill[point * 3 + 2])
                },
                sequence: result.sequence.map { Int($0) },
                printObjects: result.printObjects.indices.map { index in
                    PrintedObject(objectIndex: Int(result.printObjects[index]), printZMin: result.printZMin[index])
                },
                copyClearances: Self.outlines(result.copyHullCounts, result.copyHulls).enumerated().map { index, outline in
                    CopyClearance(outline: outline, top: result.copyTops.getOrNull(index) ?? 0.0)
                },
                imexConflict: result.imexConflict,
                exclusionHeights: result.exclusionHeights,
                exclusionIntersections: (0..<(result.exclusionIntersections.count / 3)).map { point in
                    Vector3(
                        x: Double(result.exclusionIntersections[point * 3]),
                        y: Double(result.exclusionIntersections[point * 3 + 1]),
                        z: Double(result.exclusionIntersections[point * 3 + 2])
                    )
                },
                exclusionColliding: result.exclusionCollidingObjects.indices.map { index in
                    CopyIndex(
                        objectIndex: Int(result.exclusionCollidingObjects[index]),
                        instanceIndex: Int(result.exclusionCollidingInstances[index])
                    )
                },
                exclusionColors: colorsOf(result.exclusionExtruderColors)
            )
        }
    }

    public func imexPreSliceWarnings(
        plate: [PlacedModel],
        profiles: SlicingProfileSelection,
        plateSettings: [ModelSettings],
        plates: [Int]
    ) async -> [[String]] {
        await whenReady({ _ in plates.map { _ in [] } }) { () throws(NativeEngineError) in
            try NativeBindings.imexPreSliceWarnings(
                objects: nativePlate(plate),
                profiles: nativeProfiles(profiles),
                plateSettings: nativeSettings(plateSettings),
                plates: plates.map { Int32($0) }
            )
        }
    }

    public func overhangNormalZ(profiles: SlicingProfileSelection) async -> Float? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            let normalZ = try NativeBindings.overhangNormalZ(profiles: nativeProfiles(profiles))
            return normalZ.isNaN ? nil : Float(normalZ)
        }
    }

    public func objectMasses(plate: [PlacedModel], profiles: SlicingProfileSelection) async -> [ObjectMass]? {
        await whenReady({ _ in nil }) { () throws(NativeEngineError) in
            let result = try NativeBindings.describeObjectMasses(objects: nativePlate(plate), profiles: nativeProfiles(profiles))
            if !result.read {
                return nil
            }
            var solid = 0
            var hullPoint = 0
            return result.solidCounts.enumerated().map { index, count in
                ObjectMass(
                    assembly: result.assembly[index] != 0,
                    solids: (0..<Int(count)).map { _ in
                        let at = solid * objectMassValues
                        let hull = (0..<Int(result.hullCounts[solid])).map { point in
                            Point2(x: result.hulls[(hullPoint + point) * 2], y: result.hulls[(hullPoint + point) * 2 + 1])
                        }
                        hullPoint += hull.count
                        defer { solid += 1 }
                        return SolidMass(
                            mass: result.solids[at],
                            volume: result.solids[at + 1],
                            center: Vector3(x: result.solids[at + 2], y: result.solids[at + 3], z: result.solids[at + 4]),
                            spread: Array(result.solids[(at + 5)..<(at + 14)]),
                            hull: hull,
                            zMin: result.zRanges[solid * 2],
                            zMax: result.zRanges[solid * 2 + 1]
                        )
                    }
                )
            }
        }
    }

    /// Runs `block` on the engine thread whether or not the engine is ready,
    /// as the Kotlin class's calls in withContext(Dispatchers.IO) alone run, or
    /// answers with `failure` of the C++ exception the call threw.
    private func onEngineThread<T: Sendable>(
        _ failure: @escaping @Sendable (String) -> T,
        _ block: @escaping @Sendable () throws(NativeEngineError) -> T
    ) async -> T {
        await thread.perform {
            do throws(NativeEngineError) {
                return try block()
            } catch {
                return failure(error.message)
            }
        }
    }
}

/// The values describe_object_masses() gives each solid: mass, volume, center and spread.
private let objectMassValues = 14

/// GCodeViewer::resolve_imex_marker_plan() of the plate's modes, each its carriages from the carriages one after another.
private func imexMarkerPlans(_ plate: NativePlateDescription) -> [ImexMarkerPlan] {
    var at = 0
    return plate.imexMarkerModes.indices.map { index in
        let count = Int(plate.imexMarkerCounts[index])
        let carriages = (0..<count).map { carriage in
            let values = plate.imexMarkerCarriages
            let base = (at + carriage) * 6
            return ImexCarriage(
                head: Int(plate.imexMarkerHeads[at + carriage]),
                mirrorX: values[base] != 0,
                mirrorY: values[base + 1] != 0,
                xTerm: Double(values[base + 2]),
                yTerm: Double(values[base + 3]),
                boxOffsetX: Double(values[base + 4]),
                boxOffsetY: Double(values[base + 5])
            )
        }
        at += count
        return ImexMarkerPlan(
            mode: plate.imexMarkerModes[index],
            primaryHead: Int(plate.imexMarkerPrimaryHeads[index]),
            primaryBoxOffsetX: Double(plate.imexMarkerBoxes[index * 4]),
            primaryBoxOffsetY: Double(plate.imexMarkerBoxes[index * 4 + 1]),
            boxWidthX: Double(plate.imexMarkerBoxes[index * 4 + 2]),
            boxWidthY: Double(plate.imexMarkerBoxes[index * 4 + 3]),
            carriages: carriages
        )
    }
}

/// The IDEX/IQEX zones of the plate's modes, each its corners from the triangles one after another.
private func imexZones(_ plate: NativePlateDescription) -> [ImexZone] {
    var at = 0
    return plate.imexZoneCounts.indices.compactMap { index in
        let count = Int(plate.imexZoneCounts[index])
        let corners = (0..<count).map { corner in
            Point2(
                x: Double(plate.imexZoneTriangles[(at + corner) * 2]),
                y: Double(plate.imexZoneTriangles[(at + corner) * 2 + 1])
            )
        }
        at += count
        return ImexZoneKind.allCases.getOrNull(Int(plate.imexZoneKinds[index])).map { kind in
            ImexZone(mode: plate.imexZoneModes[index], kind: kind, triangles: corners)
        }
    }
}

/// What a progress dialog shows, which it is told again only when it changes.
final class ShownProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var shown: (percent: Int, file: String)?

    /// Whether `percent` and `file` change what the dialog shows, which they then are.
    func changes(to percent: Int, _ file: String) -> Bool {
        lock.withLock {
            if let shown, shown.percent == percent, shown.file == file {
                return false
            }
            shown = (percent, file)
            return true
        }
    }

    /// Tells `progress` the `percent` done when it changes, as native_bridge.cpp's texture computations do.
    func tell(_ percent: Int, _ progress: @Sendable (Int) -> Void) {
        if changes(to: percent, "") {
            progress(percent)
        }
    }
}

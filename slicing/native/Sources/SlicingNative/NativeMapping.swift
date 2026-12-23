import CoreModel
import NativeBridge

// The file-level helpers of the Android version's NativeSlicerEngine.kt, and
// what every port's extension shares. Kotlin hands the bridge parallel arrays
// (NativePlate), which native_bridge.cpp turns into the facade's structures;
// the generated bridge takes the structures themselves, so the helpers here
// fill them the way native_bridge.cpp does.

extension ModelSource {
    /// The bridge takes an empty path for the built-in calibration cube.
    var nativePath: String {
        switch self {
        case .localFile(let file): file.path.value
        case .builtIn: ""
        }
    }
}

/// The objects of a plate as the bridge takes them (nativePlate() and native_bridge.cpp's to_plate()).
func nativePlate(_ objects: [PlacedModel]) -> [NativePlateObject] {
    objects.map(nativeObject)
}

/// One object of the plate, with its parts, copies and ranges.
func nativeObject(_ object: PlacedModel) -> NativePlateObject {
    var native = NativePlateObject()
    native.modelPath = object.model.nativePath
    native.name = object.name
    native.volumeName = object.volume.name
    // No transformation has a zero last row, so zeros stand for none.
    if let frame = object.frame, frame.columns.contains(where: { $0 != 0 }) {
        native.matrix = frame.columns
    }
    native.parts = object.parts.map(nativePart)
    native.instances = object.instances.map(nativePlacement)
    native.settings = nativeSettings(object.settings)
    native.layerRanges = object.layerRanges.map { range in
        var native = NativeLayerRange()
        native.bottom = range.bottom
        native.top = range.top
        native.settings = nativeSettings(range.settings)
        return native
    }
    native.layerHeightProfile = object.layerHeightProfile
    native.brimPoints = object.brimPoints.values()
    native.painted = object.painted.value
    native.volumeSettings = nativeSettings(object.volume.settings)
    native.volumeFromInches = object.volume.convertedFromInches
    native.volumeFromMeters = object.volume.convertedFromMeters
    native.volumeInputFile = object.volume.inputFile
    native.volumeOrigin = nativeOrigin(object.volume.origin)
    native.volumeMeshErrors = nativeMeshErrors(object.volume.meshErrors)
    native.originTranslation = [object.originTranslation.x, object.originTranslation.y, object.originTranslation.z]
    native.cutId = nativeCutId(object.cutId)
    native.volumeCutInfo = nativeCutInfo(object.volume.cutInfo)
    native.volumeEmboss = object.volume.emboss?.file.value ?? ""
    return native
}

/// A part of an object (ModelVolume), in the object's coordinates.
func nativePart(_ part: ObjectPart) -> NativeObjectPart {
    var native = NativeObjectPart()
    native.shape = part.shape
    native.size = part.shapeSize
    native.modelPath = part.source?.value ?? ""
    native.name = part.name
    native.type = NativeVolumeType(rawValue: Int64(part.type.ordinal)) ?? .part
    native.matrix = part.placement.columns
    native.settings = nativeSettings(part.settings)
    native.painted = part.painted.value
    native.fromInches = part.convertedFromInches
    native.fromMeters = part.convertedFromMeters
    native.inputFile = part.inputFile
    native.origin = nativeOrigin(part.origin)
    native.cutInfo = nativeCutInfo(part.cutInfo)
    native.emboss = part.emboss?.file.value ?? ""
    native.meshErrors = nativeMeshErrors(part.meshErrors)
    return native
}

/// A copy of an object: its transformation, and its place in the assembly view when it has one.
func nativePlacement(_ instance: PlacedInstance) -> NativeObjectPlacement {
    var native = NativeObjectPlacement()
    native.matrix = instance.placement.columns
    native.autoDrop = instance.autoDrop
    native.printable = instance.printable
    native.assembleMatrix = instance.assemble?.columns ?? []
    // The bridge takes no offset for a zero one, as none.
    if let offset = instance.offsetToAssembly, offset.x != 0 || offset.y != 0 || offset.z != 0 {
        native.offsetToAssembly = [offset.x, offset.y, offset.z]
    }
    return native
}

/// The overrides of an object or of the plate, keys and values in their order.
func nativeSettings(_ settings: ModelSettings) -> NativeModelSettings {
    var native = NativeModelSettings()
    native.keys = Array(settings.values.keys)
    native.values = Array(settings.values.values)
    return native
}

/// The settings of the plate at index [plate] for its print.
///
/// iOS: wipe_tower_x and wipe_tower_y are lists by plate in OrcaSlicer, and
/// Print::apply() compares only the value at the print's own plate. The app
/// keeps the plate's own value alone, which a print of any plate but the first
/// did not find: its tower stood at the options' default (15, 220) instead. The
/// Android version hands that single value over (docs/android-bugs.md, 44).
func nativePrintSettings(_ settings: ModelSettings, plate: Int) -> NativeModelSettings {
    var native = nativeSettings(settings)
    for index in native.keys.indices where native.keys[index] == "wipe_tower_x" || native.keys[index] == "wipe_tower_y" {
        native.values[index] = Array(repeating: native.values[index], count: plate + 1).joined(separator: ",")
    }
    return native
}

/// The overrides of every selected object, one pair of lists each.
func nativeSettings(_ settings: [ModelSettings]) -> [NativeModelSettings] {
    settings.map(nativeSettings)
}

func modelSettings(_ native: NativeModelSettings) -> ModelSettings {
    ModelSettings(LinkedHashMap(zip(native.keys, native.values)))
}

func nativeOrigin(_ origin: VolumeOrigin) -> NativeVolumeOrigin {
    var native = NativeVolumeOrigin()
    native.objectIdx = Int32(origin.objectIndex)
    native.volumeIdx = Int32(origin.volumeIndex)
    native.meshOffset = [origin.meshOffset.x, origin.meshOffset.y, origin.meshOffset.z]
    return native
}

func nativeCutInfo(_ info: CutInfo) -> NativeVolumeCutInfo {
    var native = NativeVolumeCutInfo()
    native.fromUpper = info.fromUpper
    native.connector = info.connector
    native.processed = info.processed
    native.connectorType = Int32(info.connectorType.ordinal)
    native.radiusTolerance = info.radiusTolerance
    native.heightTolerance = info.heightTolerance
    return native
}

func nativeMeshErrors(_ errors: MeshErrors) -> NativeMeshErrors {
    var native = NativeMeshErrors()
    native.openEdges = errors.openEdges
    native.edgesFixed = Int32(errors.edgesFixed)
    native.degenerateFacets = Int32(errors.degenerateFacets)
    native.facetsRemoved = Int32(errors.facetsRemoved)
    native.facetsReversed = Int32(errors.facetsReversed)
    native.backwardsEdges = Int32(errors.backwardsEdges)
    return native
}

/// The cut an object is a part of; zeros for none, as the Android version hands it over.
func nativeCutId(_ cutId: CutId?) -> NativeObjectCutId {
    var native = NativeObjectCutId()
    native.id = UInt64(bitPattern: cutId?.id ?? 0)
    native.checkSum = UInt64(bitPattern: cutId?.checkSum ?? 0)
    native.connectorsCnt = UInt64(bitPattern: cutId?.connectorsCount ?? 0)
    return native
}

/// The profiles a request names, with every filament of the plate
/// (SlicingProfileSelection.allFilaments), as the Kotlin class passes them to
/// every call but thumbnailSizes().
func nativeProfiles(_ profiles: SlicingProfileSelection) -> NativeProfileSelection {
    nativeProfiles(printer: profiles.printer, filament: profiles.filament, filaments: profiles.allFilaments, process: profiles.process)
}

func nativeProfiles(printer: ProfileId, filament: ProfileId, filaments: [ProfileId], process: ProfileId) -> NativeProfileSelection {
    var native = NativeProfileSelection()
    native.printer = printer.value
    native.filament = filament.value
    native.filaments = filaments.map(\.value)
    native.process = process.value
    return native
}

func nativeThumbnail(_ image: ThumbnailImage) -> NativeThumbnailImage {
    var native = NativeThumbnailImage()
    native.width = Int32(image.size.width)
    native.height = Int32(image.size.height)
    native.path = image.path.value
    return native
}

func nativeLayerGcode(_ gcode: LayerGcode) -> NativeLayerGcode {
    var native = NativeLayerGcode()
    native.printZ = gcode.printZ
    native.type = NativeLayerGcodeType(rawValue: Int64(gcode.type.ordinal)) ?? .custom
    native.extruder = Int32(gcode.extruder)
    native.color = gcode.color
    native.extra = gcode.extra
    return native
}

extension NativeLayerGcode {
    func toLayerGcode() -> LayerGcode {
        LayerGcode(
            printZ: printZ,
            type: LayerGcodeType.allCases[Int(type.rawValue)],
            extruder: Int(extruder),
            color: color,
            extra: extra
        )
    }
}

/// CalibrationParams.toNative() of the Kotlin class.
func nativeCalibration(_ params: CalibrationParams) -> NativeCalibrationParams {
    var native = NativeCalibrationParams()
    native.mode = NativeCalibrationMode(rawValue: Int64(params.mode.ordinal)) ?? .none
    native.extruderId = Int32(params.extruderId)
    native.start = params.start
    native.end = params.end
    native.step = params.step
    native.printNumbers = params.printNumbers
    native.freqStartX = params.freqStartX
    native.freqEndX = params.freqEndX
    native.freqStartY = params.freqStartY
    native.freqEndY = params.freqEndY
    native.testModel = Int32(params.testModel)
    native.shaperType = params.shaperType
    native.accelerations = params.accelerations
    native.speeds = params.speeds
    native.vfaLayerHeight = params.vfaLayerHeight
    native.nozzleBasedResize = params.nozzleBasedResize
    return native
}

func nativeNaming(_ naming: SliceOutputNaming) -> NativeOutputNaming {
    var native = NativeOutputNaming()
    native.filenameBase = naming.filenameBase
    native.plateName = naming.plateName
    native.modelName = naming.modelName
    return native
}

/// x, y and z of three values, as the facade gives a point.
func vector3(_ values: [Double]) -> Vector3 {
    Vector3(x: values[0], y: values[1], z: values[2])
}

/// Points of x and y pairs.
func points(_ values: [Double]) -> [Point2] {
    stride(from: 0, to: values.count - 1, by: 2).map { Point2(x: values[$0], y: values[$0 + 1]) }
}

/// A point the bridge takes, or none: Vector3?.toNative() of the Kotlin file.
func nativeVector(_ vector: Vector3?) -> [Double] {
    vector.map { [$0.x, $0.y, $0.z] } ?? []
}

/// Point2?.toNative() of the Kotlin file.
func nativePoint(_ point: Point2?) -> [Double] {
    point.map { [$0.x, $0.y] } ?? []
}

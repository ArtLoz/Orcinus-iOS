// Port of :core:model SlicingModels.kt of the Android version.

import Foundation

public struct EngineVersion: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct EngineStatus: Hashable, Sendable {
    public var version: EngineVersion
    public var ready: Bool
    /// Why the engine is not ready; null when [ready].
    public var message: String?

    public init(
        version: EngineVersion,
        ready: Bool,
        message: String? = nil
    ) {
        self.version = version
        self.ready = ready
        self.message = message
    }
}

public struct SliceJobId: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        precondition(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Slice job id must not be blank")
        self.value = value
    }
}

public struct ModelPath: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct ExternalDocumentReference: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        precondition(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "External document reference must not be blank")
        self.value = value
    }
}

public struct ImportedModelFile: Hashable, Sendable {
    public var path: ModelPath
    public var displayName: String

    public init(
        path: ModelPath,
        displayName: String
    ) {
        self.path = path
        self.displayName = displayName
    }
}

public enum ModelImportFailureCode: Hashable, Sendable, CaseIterable {
    case readFailed
    case emptyFile
    case fileTooLarge
}

public enum ModelImportOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var model: ImportedModelFile

        public init(model: ImportedModelFile) {
            self.model = model
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var code: ModelImportFailureCode
        public var message: String

        public init(
            code: ModelImportFailureCode,
            message: String
        ) {
            self.code = code
            self.message = message
        }
    }
}

public struct ModelDimensions: Hashable, Sendable {
    public var widthMillimeters: Double
    public var depthMillimeters: Double
    public var heightMillimeters: Double

    public init(
        widthMillimeters: Double,
        depthMillimeters: Double,
        heightMillimeters: Double
    ) {
        precondition(widthMillimeters >= 0.0)
        precondition(depthMillimeters >= 0.0)
        precondition(heightMillimeters >= 0.0)
        self.widthMillimeters = widthMillimeters
        self.depthMillimeters = depthMillimeters
        self.heightMillimeters = heightMillimeters
    }
}

/// Where an object stands relative to the printer's build volume, as OrcaSlicer judges it.
public enum BuildVolumeFit: Hashable, Sendable, CaseIterable {
    /// Inside the build volume: printable.
    case inside

    /// Across the plate boundary or above the build height: OrcaSlicer does not slice the plate.
    case partlyOutside

    /// Entirely off the plate: not printed.
    case outside
}

/// A model as OrcaSlicer loads and places it on the plate of the selected printer.
public struct ModelInspection: Hashable, Sendable {
    public var facetCount: Int64
    /// Size of the placed object's bounding box.
    public var dimensions: ModelDimensions
    /// Centre of that bounding box, which scaling keeps in place.
    public var boxCenter: Vector3
    /// The mesh in object coordinates.
    public var mesh: ScenePath
    /// Where the object stands on the plate: its instance transformation.
    public var placement: Transform3
    public var fit: BuildVolumeFit
    /// The smallest sphere around the placed object, which the rotation gizmo turns about.
    public var boundingSphere: BoundingSphere
    /// The instance rotation in degrees, as OrcaSlicer's rotation window shows it.
    public var rotationDegrees: Vector3
    /// Size of the bounding box without the instance scaling, which scale ratios refer to.
    public var unscaledDimensions: ModelDimensions
    /// ModelObject::get_object_stl_stats().open_edges: edges of its meshes that bound one triangle only.
    public var openEdges: Int64
    /// ... and its volume in cubic millimetres: the model parts' meshes scaled
    /// by the first copy, whatever copy this is, as Plater::show_object_info()
    /// shows it.
    public var volume: Double
    /// Size of its volumes in its own coordinates, without its scaling
    /// (Selection::get_full_unscaled_instance_local_bounding_box), which the
    /// scale ratios in "Object coordinates" refer to.
    public var localDimensions: ModelDimensions

    public init(
        facetCount: Int64,
        dimensions: ModelDimensions,
        boxCenter: Vector3,
        mesh: ScenePath,
        placement: Transform3,
        fit: BuildVolumeFit,
        boundingSphere: BoundingSphere,
        rotationDegrees: Vector3,
        unscaledDimensions: ModelDimensions,
        openEdges: Int64 = 0,
        volume: Double = 0.0,
        // Kotlin's default is unscaledDimensions, which a Swift default cannot name: nil stands for it.
        localDimensions: ModelDimensions? = nil
    ) {
        precondition(facetCount > 0, "A valid model must contain facets")
        self.facetCount = facetCount
        self.dimensions = dimensions
        self.boxCenter = boxCenter
        self.mesh = mesh
        self.placement = placement
        self.fit = fit
        self.boundingSphere = boundingSphere
        self.rotationDegrees = rotationDegrees
        self.unscaledDimensions = unscaledDimensions
        self.openEdges = openEdges
        self.volume = volume
        self.localDimensions = localDimensions ?? unscaledDimensions
    }
}

public enum ModelInspectionOutcome: Hashable, Sendable {
    /// The model as inspected or placed; for a placed copy, the other copies of
    /// its object that followed it ([synchronized], by their index among the
    /// object's copies; Selection::synchronize_unselected_instances()).
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var inspection: ModelInspection
        public var synchronized: LinkedHashMap<Int, ModelInspection>

        public init(
            inspection: ModelInspection,
            synchronized: LinkedHashMap<Int, ModelInspection> = [:]
        ) {
            self.inspection = inspection
            self.synchronized = synchronized
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum PlateInspectionOutcome: Hashable, Sendable {
    /// The copies of every object as placed, in the order the plate listed
    /// them, and the number of [plates] afterwards, when the engine reports it:
    /// arranging every plate adds plates for what the others do not hold.
    /// After arranging, [objectOrder] gives the plate's indexes in the order
    /// rebuild_plates_after_arrangement() sorts the objects in; empty when the
    /// order stays. [zeroSizeObjects] names the objects without area the
    /// arrangement left out (ArrangeJob::check_unprintable()).
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var inspections: [[ModelInspection]]
        public var plates: Int?
        public var objectOrder: [Int]
        public var zeroSizeObjects: [String]

        public init(
            inspections: [[ModelInspection]],
            plates: Int? = nil,
            objectOrder: [Int] = [],
            zeroSizeObjects: [String] = []
        ) {
            self.inspections = inspections
            self.plates = plates
            self.objectOrder = objectOrder
            self.zeroSizeObjects = zeroSizeObjects
        }
    }

    /// The job was cancelled; its finalize() places nothing.
    case cancelled

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum BuiltInModel: Hashable, Sendable, CaseIterable {
    case calibrationCube20Mm
}

public enum ModelSource: Hashable, Sendable {
    case localFile(LocalFile)
    public struct LocalFile: Hashable, Sendable {
        public var path: ModelPath

        public init(path: ModelPath) {
            self.path = path
        }
    }

    case builtIn(BuiltIn)
    public struct BuiltIn: Hashable, Sendable {
        public var model: BuiltInModel

        public init(model: BuiltInModel) {
            self.model = model
        }
    }
}

/// An object on the plate as the engine loads it.
/// Where one copy of an object stands (ModelInstance).
public struct PlacedInstance: Hashable, Sendable {
    /// The instance transformation, as inspection reported it.
    public var placement: Transform3
    /// ModelInstance::auto_drop: off keeps a copy above the plate where the user put it.
    public var autoDrop: Bool
    /// ModelInstance::printable: a copy that is not printable is not sliced.
    public var printable: Bool
    /// ModelInstance::m_assemble_transformation; null while the copy has no place in the assembly view.
    public var assemble: Transform3?
    /// ModelInstance::m_offset_to_assembly; null for none.
    public var offsetToAssembly: Vector3?

    public init(
        placement: Transform3,
        autoDrop: Bool = true,
        printable: Bool = true,
        assemble: Transform3? = nil,
        offsetToAssembly: Vector3? = nil
    ) {
        self.placement = placement
        self.autoDrop = autoDrop
        self.printable = printable
        self.assemble = assemble
        self.offsetToAssembly = offsetToAssembly
    }
}

public struct PlacedModel: Hashable, Sendable {
    public var model: ModelSource
    /// The mesh file inspection wrote for the object, which identifies it.
    public var mesh: ScenePath
    /// The copies of the object on the plate (ModelObject::instances).
    public var instances: [PlacedInstance]
    /// The settings of the object (ModelObject::config), which its copies share.
    public var settings: ModelSettings
    /// The parts added to the object (ModelObject::volumes).
    public var parts: [ObjectPart]
    /// The height ranges of the object (ModelObject::layer_config_ranges).
    public var layerRanges: [LayerRange]
    /// The facets of the object's own mesh painted with the filaments of the plate.
    public var painted: PaintedFacets
    /// Where the model's own mesh stands in the object; null centres it around the origin.
    public var frame: Transform3?
    /// The model's own mesh as a volume (its first ModelVolume): its settings and units.
    public var volume: ObjectVolume
    /// ModelObject::name; empty keeps the name the engine gives the model.
    public var name: String
    /// ModelObject::layer_height_profile; empty for none.
    public var layerHeightProfile: [Double]
    /// ModelObject::cut_id: the cut the object is a part of.
    public var cutId: CutId?
    /// ModelObject::brim_points; empty for none.
    public var brimPoints: [BrimPoint]
    /// ModelObject::origin_translation (PlateObject.originTranslation).
    public var originTranslation: Vector3

    public init(
        model: ModelSource,
        mesh: ScenePath,
        instances: [PlacedInstance],
        settings: ModelSettings = ModelSettings(),
        parts: [ObjectPart] = [],
        layerRanges: [LayerRange] = [],
        painted: PaintedFacets = PaintedFacets(),
        frame: Transform3? = nil,
        volume: ObjectVolume = ObjectVolume(),
        name: String = "",
        layerHeightProfile: [Double] = [],
        cutId: CutId? = nil,
        brimPoints: [BrimPoint] = [],
        originTranslation: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0)
    ) {
        self.model = model
        self.mesh = mesh
        self.instances = instances
        self.settings = settings
        self.parts = parts
        self.layerRanges = layerRanges
        self.painted = painted
        self.frame = frame
        self.volume = volume
        self.name = name
        self.layerHeightProfile = layerHeightProfile
        self.cutId = cutId
        self.brimPoints = brimPoints
        self.originTranslation = originTranslation
    }
}

/// An object of a model file, as Plater::priv::load_files() loaded it and
/// placed it on the plate: its own mesh (its first volume), with the
/// transformation it has in the object, its other volumes, and every copy.
public struct LoadedObject: Hashable, Sendable {
    /// ModelObject::name: the name the file gave it, or the file's name.
    public var name: String
    /// The mesh file of its own mesh in its own coordinates, which it is loaded from.
    public var source: ModelPath
    public var frame: Transform3
    public var parts: [ObjectPart]
    public var settings: ModelSettings
    /// The name and settings the file gave its own mesh.
    public var volume: ObjectVolume
    /// Every copy as it stands; the mesh is the object's own mesh for the 3D view.
    public var instances: [PlateInstance]
    /// The facets of its own mesh painted with the filaments of the plate.
    public var painted: PaintedFacets
    public var layerRanges: [LayerRange]
    /// ModelObject::cut_id
    public var cutId: CutId?
    /// The name of the file it came from (ModelObject::input_file) when the load read several files; empty otherwise.
    public var inputFile: String
    /// ModelObject::layer_height_profile; empty for none.
    public var layerHeightProfile: [Double]
    /// ModelObject::brim_points; empty for none.
    public var brimPoints: [BrimPoint]
    /// ModelObject::origin_translation (PlateObject.originTranslation).
    public var originTranslation: Vector3

    public init(
        name: String,
        source: ModelPath,
        frame: Transform3,
        parts: [ObjectPart],
        settings: ModelSettings,
        volume: ObjectVolume,
        instances: [PlateInstance],
        painted: PaintedFacets = PaintedFacets(),
        layerRanges: [LayerRange] = [],
        cutId: CutId? = nil,
        inputFile: String = "",
        layerHeightProfile: [Double] = [],
        brimPoints: [BrimPoint] = [],
        originTranslation: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0)
    ) {
        self.name = name
        self.source = source
        self.frame = frame
        self.parts = parts
        self.settings = settings
        self.volume = volume
        self.instances = instances
        self.painted = painted
        self.layerRanges = layerRanges
        self.cutId = cutId
        self.inputFile = inputFile
        self.layerHeightProfile = layerHeightProfile
        self.brimPoints = brimPoints
        self.originTranslation = originTranslation
    }
}

/// What moved a volume: GLCanvas3D::do_move(), do_rotate() or do_scale(), which drop the copies differently.
public enum VolumeManipulation: Hashable, Sendable, CaseIterable {
    case move
    case rotate
    case scale
}

/// GLGizmoMeshBoolean's operations (MeshBooleanOperation), in its order.
public enum MeshBooleanOperation: Hashable, Sendable, CaseIterable {
    /// "Union": the two volumes joined, the second gone.
    case union

    /// "Difference": the second volume taken from the first.
    case difference

    /// "Intersection": what the two volumes share.
    case intersection
}

/// The file formats "Export as one STL" and "Export as one DRC" write.
/// GLGizmoSimplify::Configuration: how far a mesh is decimated, down to
/// [wantedCount] triangles with [useCount], or as far as a collapsed edge
/// keeps within [maxError] (the detail level) without it. [decimateRatio] is
/// the percentage of triangles taken out, which the window shows; a negative
/// [wantedCount] takes that percentage of the volume's triangles away.
public struct SimplifyConfig: Hashable, Sendable {
    public var useCount: Bool
    public var decimateRatio: Float
    public var wantedCount: Int
    public var maxError: Float

    public init(
        useCount: Bool = false,
        decimateRatio: Float = 50,
        wantedCount: Int = -1,
        maxError: Float = 1
    ) {
        self.useCount = useCount
        self.decimateRatio = decimateRatio
        self.wantedCount = wantedCount
        self.maxError = maxError
    }

    /// Configuration::fix_count_by_ratio()
    public func withCountByRatio(triangleCount: Int64) -> SimplifyConfig {
        var config = self
        config.wantedCount = if decimateRatio <= 0 {
            Int(triangleCount)
        } else if decimateRatio >= 100 {
            0
        } else {
            Self.mathRound(Float(triangleCount) * (100 - decimateRatio) / 100)
        }
        return config
    }

    /// Java's Math.round(float), which withCountByRatio() calls: the closest Int,
    /// halves rounded up, 0 for NaN, and Kotlin's Int limits beyond them.
    private static func mathRound(_ value: Float) -> Int {
        let rounded = (Double(value) + 0.5).rounded(.down)
        if rounded.isNaN { return 0 }
        return Int(min(max(rounded, Double(Int32.min)), Double(Int32.max)))
    }
}

public enum SimplifyOutcome: Hashable, Sendable {
    /// The decimated mesh has [triangles] triangles, written for the 3D view; the volume has [original].
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var triangles: Int64
        public var original: Int64

        public init(
            triangles: Int64,
            original: Int64
        ) {
            self.triangles = triangles
            self.original = original
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum MeshFormat: Hashable, Sendable, CaseIterable {
    case stl
    case drc

    public var `extension`: String {
        switch self {
        case .stl: "stl"
        case .drc: "drc"
        }
    }
}

public enum MeshExportOutcome: Hashable, Sendable {
    /// Written; [warning] is OrcaSlicer's notification when the negative
    /// volumes could not be taken out, and [files] every file written when
    /// each copy or object went into a file of its own.
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var warning: String?
        public var files: [ExportedMesh]

        public init(
            warning: String? = nil,
            files: [ExportedMesh] = []
        ) {
            self.warning = warning
            self.files = files
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What "Save project" came to.
public enum ProjectSaveOutcome: Hashable, Sendable {
    case success

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum ModelLoadOutcome: Hashable, Sendable {
    /// The message boxes the load showed; they informed only.
    public var notices: [SettingsDialog] {
        switch self {
        case .success(let success): success.notices
        case .question(let question): question.notices
        case .stepMesh(let stepMesh): stepMesh.notices
        case .texture(let texture): texture.notices
        case .failure(let failure): failure.notices
        case .cancelled(let cancelled): cancelled.notices
        }
    }

    /// The objects that came of the load or the edit; none when an edit changed
    /// nothing. [appended] objects join the end of the plate's list, and an
    /// edited object leaves it (load_model_objects); otherwise the one edited
    /// object takes the place of the one it was.
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var objects: [LoadedObject]
        public var notices: [SettingsDialog]
        public var appended: Bool
        /// The volume of the edited object the object list selects afterwards (ModelObject::volumes).
        public var selectedVolume: Int?
        /// What a 3MF file opened as a project brought besides its objects; null for any other load.
        public var project: LoadedProject?
        /// The engine selected other presets: a project's, or more filaments for a 3MF file's objects.
        public var presetsChanged: Bool
        /// A calibration's load: what the plate's print is told, as the test set it; null for any other load.
        public var calibration: CalibrationParams?
        /// A calibration's load: the plates its objects stand on, which the PA
        /// pattern's handles may fill beyond the first; 0 for any other load.
        public var plateCount: Int
        /// load_files() of several files the user wants as separate objects
        /// that keep their places: they loaded as one object, which
        /// split_object() is to split into objects.
        public var splitToObjects: Bool
        /// Plater::priv::reload_from_disk(): the files or names of the volumes
        /// the file had nothing for (fail_list).
        public var failed: [String]
        /// A calibration's load: the codes the test puts on the current plate's
        /// layers (Model::plates_custom_gcodes), as the belt temperature provini
        /// do; none for any other load.
        public var layerGcodes: [LayerGcode]
        /// The texture displacement bake: the mixes its colours print in that
        /// the plate has no slot for yet (ensure_mixed_filament()), which join
        /// it, in order, after its last filament before the object takes the
        /// paint naming them.
        public var mixedFilaments: [MixedFilament]

        public init(
            objects: [LoadedObject],
            notices: [SettingsDialog],
            appended: Bool = false,
            selectedVolume: Int? = nil,
            project: LoadedProject? = nil,
            presetsChanged: Bool = false,
            calibration: CalibrationParams? = nil,
            plateCount: Int = 0,
            splitToObjects: Bool = false,
            failed: [String] = [],
            layerGcodes: [LayerGcode] = [],
            mixedFilaments: [MixedFilament] = []
        ) {
            self.objects = objects
            self.notices = notices
            self.appended = appended
            self.selectedVolume = selectedVolume
            self.project = project
            self.presetsChanged = presetsChanged
            self.calibration = calibration
            self.plateCount = plateCount
            self.splitToObjects = splitToObjects
            self.failed = failed
            self.layerGcodes = layerGcodes
            self.mixedFilaments = mixedFilaments
        }
    }

    /// The load asks [question] before it adds anything; it is requested again with the answer.
    case question(Question)
    public struct Question: Hashable, Sendable {
        public var question: SettingsDialog
        public var notices: [SettingsDialog]

        public init(
            question: SettingsDialog,
            notices: [SettingsDialog]
        ) {
            self.question = question
            self.notices = notices
        }
    }

    /// A STEP file waits for StepMeshDialog, which opens with [options]; the load
    /// is requested again with the user's choice.
    case stepMesh(StepMesh)
    public struct StepMesh: Hashable, Sendable {
        public var options: StepMeshOptions
        public var notices: [SettingsDialog]
        /// The STEP file, by its place among the files of the load.
        public var file: Int

        public init(
            options: StepMeshOptions,
            notices: [SettingsDialog],
            file: Int = 0
        ) {
            self.options = options
            self.notices = notices
            self.file = file
        }
    }

    /// A file with a texture or colours waits for TextureImportDialog, which
    /// opens on [question]; the load is requested again with the user's choice.
    case texture(Texture)
    public struct Texture: Hashable, Sendable {
        public var question: TextureImportQuestion
        public var notices: [SettingsDialog]
        /// The file, by its place among the files of the load.
        public var file: Int

        public init(
            question: TextureImportQuestion,
            notices: [SettingsDialog],
            file: Int = 0
        ) {
            self.question = question
            self.notices = notices
            self.file = file
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String
        public var notices: [SettingsDialog]

        public init(
            message: String,
            notices: [SettingsDialog] = []
        ) {
            self.message = message
            self.notices = notices
        }
    }

    /// load_files()'s is_user_cancel: the user cancelled the load in its
    /// progress dialog, which added nothing and tells of no error.
    case cancelled(Cancelled)
    public struct Cancelled: Hashable, Sendable {
        public var notices: [SettingsDialog]

        public init(notices: [SettingsDialog] = []) {
            self.notices = notices
        }
    }
}

/// StepMeshDialog's values: the deflections a STEP file is meshed with, and whether its compounds and compsolids split into objects.
public struct StepMeshOptions: Hashable, Sendable {
    public var linearDeflection: Double
    public var angleDeflection: Double
    public var splitCompound: Bool

    public init(linearDeflection: Double, angleDeflection: Double, splitCompound: Bool) {
        self.linearDeflection = linearDeflection
        self.angleDeflection = angleDeflection
        self.splitCompound = splitCompound
    }
}

/// StepMeshDialog's OK: its values, and "Don't show again".
public struct StepMeshChoice: Hashable, Sendable {
    public var options: StepMeshOptions
    public var dontShowAgain: Bool

    public init(options: StepMeshOptions, dontShowAgain: Bool = false) {
        self.options = options
        self.dontShowAgain = dontShowAgain
    }
}

/// StepMeshDialog open on the STEP file [source], with [options] to begin with.
public struct StepMeshQuestion: Hashable, Sendable {
    public var source: ModelPath
    public var options: StepMeshOptions

    public init(source: ModelPath, options: StepMeshOptions) {
        self.source = source
        self.options = options
    }
}

/// How a 3MF file loads (LoadType of the desktop app's Plater): its objects
/// alone ("Import geometry only"), or as a project with its settings and
/// presets ("Open as project"). Files of other types load their objects alone.
public enum ModelLoad: Hashable, Sendable, CaseIterable { case geometry, project }

/// A plate of a 3MF project (PartPlate, PlateData): its name, whether it is
/// locked, its own settings (PartPlate::config) with the project's values the
/// app keeps with each plate (its wipe tower's position and the flushing
/// volumes), the codes on its layers (Model::plates_custom_gcodes) and, to be
/// saved, its picture.
public struct ProjectPlate: Hashable, Sendable {
    public var name: String
    public var locked: Bool
    public var settings: ModelSettings
    public var layerGcodes: [LayerGcode]
    public var thumbnail: ThumbnailImage?
    /// export_3mf()'s other pictures of the plate, as large as [thumbnail]:
    /// without light, from the top, and its pick picture.
    public var noLightThumbnail: ThumbnailImage?
    public var topThumbnail: ThumbnailImage?
    public var pickThumbnail: ThumbnailImage?
    /// While the plate's slice result is valid: what it keeps of the slice, and its G-code.
    public var sliceInfo: ScenePath?
    public var gcode: OutputPath?

    public init(
        name: String = "",
        locked: Bool = false,
        settings: ModelSettings = ModelSettings(),
        layerGcodes: [LayerGcode] = [],
        thumbnail: ThumbnailImage? = nil,
        noLightThumbnail: ThumbnailImage? = nil,
        topThumbnail: ThumbnailImage? = nil,
        pickThumbnail: ThumbnailImage? = nil,
        sliceInfo: ScenePath? = nil,
        gcode: OutputPath? = nil
    ) {
        self.name = name
        self.locked = locked
        self.settings = settings
        self.layerGcodes = layerGcodes
        self.thumbnail = thumbnail
        self.noLightThumbnail = noLightThumbnail
        self.topThumbnail = topThumbnail
        self.pickThumbnail = pickThumbnail
        self.sliceInfo = sliceInfo
        self.gcode = gcode
    }
}

/// The plates whose G-code a project's 3MF file carries
/// (Plater::export_gcode_3mf()): none for "Save project", the current plate's
/// for "Export plate sliced file", every sliced plate's for "Export all plate
/// sliced file".
/// What a project's file holds besides the plates: the G-code of none, the current or every sliced plate; GENERIC is "Export Generic 3MF".
public enum SlicedPlates: Hashable, Sendable, CaseIterable {
    case none
    case current
    case all
    case generic

    /// Plater::send_gcode(): the current plate's G-code alone, for a printer that takes a .gcode.3mf.
    case upload

    /// ...and every sliced plate's, for "Print all" (send_gcode(PLATE_ALL_IDX)).
    case uploadAll
}

/// A mesh file the engine wrote, and the object it is named after (ModelObject::name).
public struct ExportedMesh: Hashable, Sendable {
    public var name: String
    public var path: ScenePath

    public init(name: String, path: ScenePath) {
        self.name = name
        self.path = path
    }
}

/// A copy the selection holds: the object by its index on the plate, and its copy, or -1 for every copy.
public struct SelectedCopy: Hashable, Sendable {
    public var objectIndex: Int
    public var instanceIndex: Int

    public init(objectIndex: Int, instanceIndex: Int) {
        self.objectIndex = objectIndex
        self.instanceIndex = instanceIndex
    }
}

/// A 3MF file opened as a project: its plates, at least one (PartPlateList::load_from_3mf_structure).
public struct LoadedProject: Hashable, Sendable {
    public var plates: [ProjectPlate]
    /// Where the engine kept what the project holds besides its objects: the
    /// designer, the model's information and its auxiliary files, which its
    /// next save writes again.
    public var info: ScenePath?

    public init(
        plates: [ProjectPlate] = [ProjectPlate()],
        info: ScenePath? = nil
    ) {
        self.plates = plates
        self.info = info
    }
}

public struct OutputPath: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct ProfileId: Hashable, Sendable {
    public var value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct SlicingProfileSelection: Hashable, Sendable {
    public var printer: ProfileId
    /// The first filament, which an object prints with unless it says otherwise.
    public var filament: ProfileId
    public var process: ProfileId
    /// PresetBundle::filament_presets: every filament of the plate, in the order
    /// the sidebar lists them. Empty means the one [filament] names.
    public var filaments: [ProfileId]

    public init(
        printer: ProfileId,
        filament: ProfileId,
        process: ProfileId,
        filaments: [ProfileId] = []
    ) {
        self.printer = printer
        self.filament = filament
        self.process = process
        self.filaments = filaments
    }

    /// The filaments of the plate, always at least one.
    public var allFilaments: [ProfileId] { filaments.isEmpty ? [filament] : filaments }
}

public struct SliceRequest: Hashable, Sendable {
    public var jobId: SliceJobId
    /// The objects on the plate; those entirely off it are not printed.
    public var objects: [PlacedModel]
    public var output: OutputPath
    /// Where the engine also writes the G-code's toolpaths for the preview; null writes none.
    public var toolpaths: ScenePath?
    /// Where the engine writes the wipe tower the slice builds, for the 3D view; null writes none.
    public var wipeTower: ScenePath?
    /// Where the engine writes what the plate keeps of the slice for its 3MF files; null writes none.
    public var sliceInfo: ScenePath?
    public var printerProfile: ProfileId
    public var filamentProfile: ProfileId
    /// Every filament of the plate; empty prints with [filamentProfile] alone.
    public var filamentProfiles: [ProfileId]
    public var processProfile: ProfileId
    /// The settings of the plate, which the print is sliced with.
    public var plateSettings: ModelSettings
    /// The pictures of the plate the G-code carries for the printer's screen; empty writes none.
    public var thumbnails: [ThumbnailImage]
    /// The codes the layer slider put on the layers (Model::plates_custom_gcodes).
    public var layerGcodes: [LayerGcode]
    /// The calibration the plate prints (Print::set_calib_params); null for none.
    public var calibration: CalibrationParams?
    /// Model::calib_pa_pattern: the PA pattern whose G-code the plate's handles
    /// print in place of the layer codes; null for none.
    public var paPattern: CalibrationParams?
    /// What the G-code's name is made of (SliceOutcome.Success.outputName).
    public var naming: SliceOutputNaming

    public init(
        jobId: SliceJobId,
        objects: [PlacedModel],
        output: OutputPath,
        toolpaths: ScenePath? = nil,
        wipeTower: ScenePath? = nil,
        sliceInfo: ScenePath? = nil,
        printerProfile: ProfileId,
        filamentProfile: ProfileId,
        filamentProfiles: [ProfileId] = [],
        processProfile: ProfileId,
        plateSettings: ModelSettings = ModelSettings(),
        thumbnails: [ThumbnailImage] = [],
        layerGcodes: [LayerGcode] = [],
        calibration: CalibrationParams? = nil,
        paPattern: CalibrationParams? = nil,
        naming: SliceOutputNaming = SliceOutputNaming()
    ) {
        self.jobId = jobId
        self.objects = objects
        self.output = output
        self.toolpaths = toolpaths
        self.wipeTower = wipeTower
        self.sliceInfo = sliceInfo
        self.printerProfile = printerProfile
        self.filamentProfile = filamentProfile
        self.filamentProfiles = filamentProfiles
        self.processProfile = processProfile
        self.plateSettings = plateSettings
        self.thumbnails = thumbnails
        self.layerGcodes = layerGcodes
        self.calibration = calibration
        self.paPattern = paPattern
        self.naming = naming
    }
}

/// What Print::output_filename() names the G-code after: the project's name once
/// the project has a file (Plater::priv::get_project_filename()), or else the
/// first printed object's name; the plate's name and the project's model name
/// (ModelInfo::model_name).
public struct SliceOutputNaming: Hashable, Sendable {
    public var filenameBase: String
    public var plateName: String
    public var modelName: String

    public init(
        filenameBase: String = "",
        plateName: String = "",
        modelName: String = ""
    ) {
        self.filenameBase = filenameBase
        self.plateName = plateName
        self.modelName = modelName
    }
}

/// CalibMode of calib.hpp: the calibration a plate prints, in its order.
public enum CalibrationMode: Hashable, Sendable, CaseIterable {
    case none
    case paLine
    case paPattern
    case paTower
    case autoPaLine
    case flowRate
    case tempTower
    case volSpeedTower
    case vfaTower
    case retractionTower
    case inputShapingFreq
    case inputShapingDamp
    case cornering
}

/// Calib_Params of calib.hpp: the calibration and its figures, which the
/// dialogs of the Calibration menu set and G-code generation reads from the
/// print of the plate.
public struct CalibrationParams: Hashable, Sendable {
    public var mode: CalibrationMode
    public var start: Double
    public var end: Double
    public var step: Double
    public var printNumbers: Bool
    public var freqStartX: Double
    public var freqEndX: Double
    public var freqStartY: Double
    public var freqEndY: Double
    public var testModel: Int
    public var shaperType: String
    public var accelerations: [Double]
    public var speeds: [Double]
    public var extruderId: Int
    /// The VFA tower's layer height, 0 for half the nozzle.
    public var vfaLayerHeight: Double
    /// Whether the temperature and VFA towers scale to the nozzle; otherwise the 0.4 mm reference model prints as it is.
    public var nozzleBasedResize: Bool

    public init(
        mode: CalibrationMode,
        start: Double = 0.0,
        end: Double = 0.0,
        step: Double = 0.0,
        printNumbers: Bool = false,
        freqStartX: Double = 0.0,
        freqEndX: Double = 0.0,
        freqStartY: Double = 0.0,
        freqEndY: Double = 0.0,
        testModel: Int = 0,
        shaperType: String = "",
        accelerations: [Double] = [],
        speeds: [Double] = [],
        extruderId: Int = 0,
        vfaLayerHeight: Double = 0.0,
        nozzleBasedResize: Bool = true
    ) {
        self.mode = mode
        self.start = start
        self.end = end
        self.step = step
        self.printNumbers = printNumbers
        self.freqStartX = freqStartX
        self.freqEndX = freqEndX
        self.freqStartY = freqStartY
        self.freqEndY = freqEndY
        self.testModel = testModel
        self.shaperType = shaperType
        self.accelerations = accelerations
        self.speeds = speeds
        self.extruderId = extruderId
        self.vfaLayerHeight = vfaLayerHeight
        self.nozzleBasedResize = nozzleBasedResize
    }
}

// Kotlin's Pair compares and hashes by value; a Swift tuple is not Hashable.
/// The start and end temperatures of a belt provini tower ([CalibrationPrinter.beltTempTowers]).
public struct BeltTempTower: Hashable, Sendable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }
}

/// What the dialogs of Input Shaping and Cornering read of the printer:
/// gcode_flavor as the configuration writes it, whether Marlin 2 runs with a
/// junction deviation (Plater::has_junction_deviation), and the input shapers
/// the firmware knows (get_shaper_type_values of calib_dlg.cpp).
public struct CalibrationPrinter: Hashable, Sendable {
    public var gcodeFlavor: String
    public var junctionDeviation: Bool
    public var shaperTypes: [String]
    /// is_belt_printer_selected() of calib_dlg.cpp: the PA dialog keeps to the
    /// PA Tower and the temperature dialog shows its "Test model" picker.
    public var beltPrinter: Bool
    /// belt_calib_rotation_params() of Plater.cpp: a belt printer that slices tilted, which calib_pa() keeps to the PA Tower.
    public var beltTilted: Bool
    /// The start and end temperatures of the belt provini towers there are (belt_temp_tower_asset()).
    public var beltTempTowers: [BeltTempTower]

    public init(
        gcodeFlavor: String,
        junctionDeviation: Bool,
        shaperTypes: [String],
        beltPrinter: Bool = false,
        beltTilted: Bool = false,
        beltTempTowers: [BeltTempTower] = []
    ) {
        self.gcodeFlavor = gcodeFlavor
        self.junctionDeviation = junctionDeviation
        self.shaperTypes = shaperTypes
        self.beltPrinter = beltPrinter
        self.beltTilted = beltTilted
        self.beltTempTowers = beltTempTowers
    }
}

/// GLGizmoCut3D::bounding_box(): the solid parts of the copy the cut gizmo is open on, in the world.
public enum CutObjectOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var min: Vector3
        public var max: Vector3

        public init(min: Vector3, max: Vector3) {
            self.min = min
            self.max = max
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What the cut gizmo shows of a plane.
public struct CutPlaneDescription: Hashable, Sendable {
    /// transformed_bounding_box(): the solid parts in the plane's frame, its
    /// centre at the origin, which "Build Volume" gives the size of.
    public var min: Vector3
    public var max: Vector3
    /// ObjectClipper::has_valid_contour(): the plane goes through the object.
    public var validContour: Bool
    /// The outline of the section, 0.4 mm wide, in world coordinates; null for none.
    public var contour: ScenePath?
    /// The section itself, which tells a touch on the plane inside it from one outside it; null for none.
    public var section: ScenePath?
    /// check_and_update_connectors_state(): the indexes of the connectors that
    /// cannot be cut with, how many lie out of the section and out of the
    /// object, and whether some overlap.
    public var invalidConnectors: [Int]
    public var outsideCutContour: Int
    public var outsideBoundingBox: Int
    public var overlap: Bool
    /// The shape of every connector at unit size (get_connector_mesh()), for the 3D view.
    public var connectorMeshes: [ScenePath]
    /// The dovetail cut: the plane with its grooves in the plane's frame, and has_valid_groove().
    public var groovePlane: ScenePath?
    public var validGroove: Bool
    /// The parts the dovetail cut makes, in world coordinates, shown in the object's place.
    public var previewParts: [CutPreviewPart]

    public init(
        min: Vector3,
        max: Vector3,
        validContour: Bool,
        contour: ScenePath?,
        section: ScenePath? = nil,
        invalidConnectors: [Int] = [],
        outsideCutContour: Int = 0,
        outsideBoundingBox: Int = 0,
        overlap: Bool = false,
        connectorMeshes: [ScenePath] = [],
        groovePlane: ScenePath? = nil,
        validGroove: Bool = true,
        previewParts: [CutPreviewPart] = []
    ) {
        self.min = min
        self.max = max
        self.validContour = validContour
        self.contour = contour
        self.section = section
        self.invalidConnectors = invalidConnectors
        self.outsideCutContour = outsideCutContour
        self.outsideBoundingBox = outsideBoundingBox
        self.overlap = overlap
        self.connectorMeshes = connectorMeshes
        self.groovePlane = groovePlane
        self.validGroove = validGroove
        self.previewParts = previewParts
    }
}

/// A part of the dovetail cut as the gizmo previews it (PartSelection::Part).
public struct CutPreviewPart: Hashable, Sendable {
    public var mesh: ScenePath
    public var upper: Bool
    public var modifier: Bool

    public init(mesh: ScenePath, upper: Bool, modifier: Bool) {
        self.mesh = mesh
        self.upper = upper
        self.modifier = modifier
    }
}

public enum CutPlaneOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var plane: CutPlaneDescription

        public init(plane: CutPlaneDescription) {
            self.plane = plane
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// The pieces of a right click of the cut gizmo, in world coordinates, [CutPreviewPart.upper] where they go.
public enum CutPartsOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var parts: [CutPreviewPart]

        public init(parts: [CutPreviewPart]) {
            self.parts = parts
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum CalibrationPrinterOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var printer: CalibrationPrinter

        public init(printer: CalibrationPrinter) {
            self.printer = printer
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What FlowRateCalibrationDialog asks Plater::calib_flowrate() for: the YOLO
/// tests when [linear] (pass 1 the recommended one, pass 2 the perfectionist
/// one), the coarse first or fine second pass otherwise, and the top surface
/// pattern, an InfillPattern of the configuration.
public struct FlowRateCalibration: Hashable, Sendable {
    public var linear: Bool
    public var pass: Int
    public var topSurfacePattern: String

    public init(
        linear: Bool,
        pass: Int,
        topSurfacePattern: String
    ) {
        self.linear = linear
        self.pass = pass
        self.topSurfacePattern = topSurfacePattern
    }
}

/// CustomGCode::Type: what a code on a layer does.
public enum LayerGcodeType: Hashable, Sendable, CaseIterable {
    case colorChange
    case pausePrint
    case toolChange
    case template
    case custom
}

/// CustomGCode::Item: a code the print runs where the layer at [printZ] starts,
/// as the preview's layer slider puts it there. [extruder] is the filament a
/// filament change switches to and [color] its colour; [extra] is the G-code of
/// a custom one.
public struct LayerGcode: Hashable, Sendable {
    public var printZ: Double
    public var type: LayerGcodeType
    public var extruder: Int
    public var color: String
    public var extra: String

    public init(
        printZ: Double,
        type: LayerGcodeType,
        extruder: Int = 1,
        color: String = "",
        extra: String = ""
    ) {
        self.printZ = printZ
        self.type = type
        self.extruder = extruder
        self.color = color
        self.extra = extra
    }
}

/// What the layer slider's menu offers for a sliced print (IMSlider::SetDrawMode,
/// SetModeAndOnlyExtruder): nothing but "Jump to Layer" for a print by object,
/// a filament change while the objects print with one filament and the print is
/// no spiral vase, and a template when the printer has one.
public struct LayerGcodeRules: Hashable, Sendable {
    public var sequential: Bool
    public var canChangeFilament: Bool
    public var hasTemplate: Bool
    /// The print is a spiral vase, a change of which clears the codes (IMSlider::SetTicksValues()).
    public var spiralVase: Bool
    /// The print_z of the last layer, past which the codes go (Preview::check_layers_slider_values()).
    public var topZ: Double

    public init(
        sequential: Bool = false,
        canChangeFilament: Bool = true,
        hasTemplate: Bool = false,
        spiralVase: Bool = false,
        topZ: Double = Double.greatestFiniteMagnitude
    ) {
        self.sequential = sequential
        self.canChangeFilament = canChangeFilament
        self.hasTemplate = hasTemplate
        self.spiralVase = spiralVase
        self.topZ = topZ
    }
}

/// The size of a G-code thumbnail in pixels, as the printer's "thumbnails" setting lists it.
public struct ThumbnailSize: Hashable, Sendable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

/// What a picture of a plate shows and how: ThumbnailsParams' printable_only
/// with the camera, picking and light GLCanvas3D::render_thumbnail() is asked
/// for. The G-code's thumbnails show the printable copies; a project's
/// pictures of a plate (Plater::export_3mf()) show every copy.
public enum PlatePicture: Hashable, Sendable, CaseIterable {
    /// The G-code's thumbnails: from the default isometric view, zoomed to the copies.
    case gcode

    /// A project's picture of a plate (plate_N.png), as the G-code's thumbnails are drawn.
    case plate

    /// plate_no_light_N.png: the same view without light, each volume's alpha telling its filament.
    case noLight

    /// top_N.png: the whole plate from the top (ViewAngleType::Top_Plate).
    case top

    /// pick_N.png: the whole plate from the top, every copy in the colour of its loaded_id.
    case pick

    public var printableOnly: Bool {
        switch self {
        case .gcode: true
        case .plate: false
        case .noLight: false
        case .top: false
        case .pick: false
        }
    }
}

/// A picture of the plate for the G-code, rendered as OrcaSlicer renders it
/// while it exports G-code (GLCanvas3D::render_thumbnail): RGBA pixels, the
/// bottom row first, as glReadPixels() reads them.
public struct ThumbnailImage: Hashable, Sendable {
    public var size: ThumbnailSize
    public var path: ScenePath

    public init(size: ThumbnailSize, path: ScenePath) {
        self.size = size
        self.path = path
    }
}

public enum ThumbnailSizesOutcome: Hashable, Sendable {
    /// The thumbnails of the printer's G-code, in order; none for a printer whose G-code holds none.
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var sizes: [ThumbnailSize]

        public init(sizes: [ThumbnailSize]) {
            self.sizes = sizes
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum SliceStage: Hashable, Sendable, CaseIterable {
    case preparing
    case loadingModel
    case applyingProfiles
    case slicing
    case generatingGcode
    case writingOutput
    case completed
}

public struct SliceProgress: Hashable, Sendable {
    public var jobId: SliceJobId
    public var fraction: Float
    public var stage: SliceStage
    public var detail: String?

    public init(
        jobId: SliceJobId,
        fraction: Float,
        stage: SliceStage,
        detail: String? = nil
    ) {
        precondition((0...1).contains(fraction), "Progress fraction must be between 0 and 1")
        self.jobId = jobId
        self.fraction = fraction
        self.stage = stage
        self.detail = detail
    }
}

public struct SliceStatistics: Hashable, Sendable {
    public var layerCount: Int
    public var estimatedPrintTimeSeconds: Int64
    public var filamentMillimeters: Double
    /// PrintStatistics::total_cost.
    public var cost: Double
    /// The filaments the plate prints with (PartPlate::get_extruders) and what the print used of each.
    public var filaments: [FilamentUsage]
    /// The print's time in the stealth mode (PrintEstimatedStatistics::modes); 0 for a printer without it.
    public var stealthPrintTimeSeconds: Int64

    public init(
        layerCount: Int,
        estimatedPrintTimeSeconds: Int64,
        filamentMillimeters: Double,
        cost: Double = 0.0,
        filaments: [FilamentUsage] = [],
        stealthPrintTimeSeconds: Int64 = 0
    ) {
        precondition(layerCount >= 0, "Layer count must not be negative")
        precondition(estimatedPrintTimeSeconds >= 0, "Print time must not be negative")
        precondition(filamentMillimeters >= 0.0, "Filament length must not be negative")
        self.layerCount = layerCount
        self.estimatedPrintTimeSeconds = estimatedPrintTimeSeconds
        self.filamentMillimeters = filamentMillimeters
        self.cost = cost
        self.filaments = filaments
        self.stealthPrintTimeSeconds = stealthPrintTimeSeconds
    }
}

/// A length of filament in metres and its weight in grams.
public struct FilamentAmount: Hashable, Sendable {
    public var meters: Double
    public var grams: Double

    public init(meters: Double, grams: Double) {
        self.meters = meters
        self.grams = grams
    }

    public static func + (lhs: FilamentAmount, rhs: FilamentAmount) -> FilamentAmount {
        FilamentAmount(meters: lhs.meters + rhs.meters, grams: lhs.grams + rhs.grams)
    }

    public static let none = FilamentAmount(meters: 0.0, grams: 0.0)
}

/// What a print used of one filament ([filament], from 1), as
/// GCodeViewer::render_all_plates_stats() turns the volumes per extruder into
/// filament: for the objects, their support, the flushing and the wipe tower.
public struct FilamentUsage: Hashable, Sendable {
    public var filament: Int
    public var model: FilamentAmount
    public var support: FilamentAmount
    public var flushed: FilamentAmount
    public var wipeTower: FilamentAmount

    public init(
        filament: Int,
        model: FilamentAmount = FilamentAmount.none,
        support: FilamentAmount = FilamentAmount.none,
        flushed: FilamentAmount = FilamentAmount.none,
        wipeTower: FilamentAmount = FilamentAmount.none
    ) {
        self.filament = filament
        self.model = model
        self.support = support
        self.flushed = flushed
        self.wipeTower = wipeTower
    }
}

/// The filament usages of flattened [amounts]: eight for each of [filaments], metres then grams of the model, support, flushing and wipe tower.
public func filamentUsagesOf(filaments: [Int], amounts: [Double]) -> [FilamentUsage] {
    filaments.enumerated().map { index, filament in
        func amount(_ part: Int) -> FilamentAmount {
            FilamentAmount(
                meters: amounts.indices.contains(index * 8 + part * 2) ? amounts[index * 8 + part * 2] : 0.0,
                grams: amounts.indices.contains(index * 8 + part * 2 + 1) ? amounts[index * 8 + part * 2 + 1] : 0.0
            )
        }
        return FilamentUsage(filament: filament, model: amount(0), support: amount(1), flushed: amount(2), wipeTower: amount(3))
    }
}

extension Array where Element == FilamentUsage {
    /// The flattened amounts [filamentUsagesOf] reads.
    public func amounts() -> [Double] {
        flatMap { usage in
            [usage.model, usage.support, usage.flushed, usage.wipeTower].flatMap { [$0.meters, $0.grams] }
        }
    }
}

public enum SliceFailureCode: Hashable, Sendable, CaseIterable {
    case invalidRequest
    case engineBusy
    case engineUnavailable
    case modelReadFailed
    case profileNotFound
    /// The print failed Orca's validation, for example an object outside the bed.
    case invalidPrint
    case outputWriteFailed
    case slicingFailed
    /// The engine process terminated during the job, for example a native crash.
    case engineCrashed

    /// Slic3r::SlicingError: the slice stopped at what it cannot print, which
    /// the notification center shows; every other failure is a critical error
    /// (SlicingProcessCompletedEvent::critical_error()).
    case slicingError
}

/// NotificationManager's SlicingWarning, SlicingSeriousWarning and SlicingError.
public enum SliceNoticeLevel: Hashable, Sendable, CaseIterable { case warning, seriousWarning, error }

/// A notification of a sliced plate, as Plater::priv::on_slicing_update() and
/// GLCanvas3D::_update_slice_error_status() push them: its [text], and the
/// object of the sliced plate ([objectIndex] among the objects it was sliced
/// from) and its copy that "Jump to" selects, -1 for none.
public struct SliceNotice: Hashable, Sendable {
    public var level: SliceNoticeLevel
    public var text: [OrcaText]
    public var objectIndex: Int
    public var instanceIndex: Int
    /// A warning of a step of the print, which warnings_dialog() lists once an export or an upload begins.
    public var stepWarning: Bool

    public init(
        level: SliceNoticeLevel,
        text: [OrcaText],
        objectIndex: Int = -1,
        instanceIndex: Int = -1,
        stepWarning: Bool = false
    ) {
        self.level = level
        self.text = text
        self.objectIndex = objectIndex
        self.instanceIndex = instanceIndex
        self.stepWarning = stepWarning
    }
}

public enum SliceOutcome: Hashable, Sendable {
    public var jobId: SliceJobId {
        switch self {
        case .success(let success): success.jobId
        case .failure(let failure): failure.jobId
        case .cancelled(let cancelled): cancelled.jobId
        }
    }

    case success(Success)
    public struct Success: Hashable, Sendable {
        public var jobId: SliceJobId
        public var gcodePath: OutputPath
        public var statistics: SliceStatistics
        /// The requested toolpaths file, or null when none was written.
        public var toolpaths: ScenePath?
        /// The requested wipe tower mesh, or null when the plate prints none.
        public var wipeTower: ScenePath?
        /// The requested slice info, or null when none was written.
        public var sliceInfo: ScenePath?
        public var layerGcodeRules: LayerGcodeRules
        /// The name Export G-code and Send offer the G-code under
        /// (Print::output_filename() of filename_format, folded to ASCII); empty,
        /// with [outputNameError], when the template could not be processed.
        public var outputName: String
        public var outputNameError: String
        /// The notifications of the sliced plate: its print's warnings, then its G-code's.
        public var notices: [SliceNotice]
        /// PartPlate::is_slice_result_ready_for_print(): the G-code may be printed, sent and exported.
        public var printReady: Bool
        /// The process names post-processing scripts, which the app cannot run.
        public var postProcessSkipped: Bool
        /// check_wipe_tower_outside_state(): the tower the slice built reaches beyond the plate.
        public var primeTowerOutside: Bool
        /// gcode_add_line_number: the exported G-code numbers its lines (BackgroundSlicingProcess::export_gcode()).
        public var addLineNumber: Bool
        /// Plater::_calib_pa_pattern_gen_gcode(): the plate's codes once the PA
        /// pattern's took them, which the plate keeps; null without a pattern.
        public var patternGcodes: [LayerGcode]?

        public init(
            jobId: SliceJobId,
            gcodePath: OutputPath,
            statistics: SliceStatistics,
            toolpaths: ScenePath? = nil,
            wipeTower: ScenePath? = nil,
            sliceInfo: ScenePath? = nil,
            layerGcodeRules: LayerGcodeRules = LayerGcodeRules(),
            outputName: String = "",
            outputNameError: String = "",
            notices: [SliceNotice] = [],
            printReady: Bool = true,
            postProcessSkipped: Bool = false,
            primeTowerOutside: Bool = false,
            addLineNumber: Bool = false,
            patternGcodes: [LayerGcode]? = nil
        ) {
            self.jobId = jobId
            self.gcodePath = gcodePath
            self.statistics = statistics
            self.toolpaths = toolpaths
            self.wipeTower = wipeTower
            self.sliceInfo = sliceInfo
            self.layerGcodeRules = layerGcodeRules
            self.outputName = outputName
            self.outputNameError = outputNameError
            self.notices = notices
            self.printReady = printReady
            self.postProcessSkipped = postProcessSkipped
            self.primeTowerOutside = primeTowerOutside
            self.addLineNumber = addLineNumber
            self.patternGcodes = patternGcodes
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var jobId: SliceJobId
        public var code: SliceFailureCode
        public var message: String
        public var recoverable: Bool
        /// The objects of the plate, by index among the sliced ones, a [SliceFailureCode.SLICING_ERROR] names.
        public var objectIndices: [Int]

        public init(
            jobId: SliceJobId,
            code: SliceFailureCode,
            message: String,
            recoverable: Bool,
            objectIndices: [Int] = []
        ) {
            self.jobId = jobId
            self.code = code
            self.message = message
            self.recoverable = recoverable
            self.objectIndices = objectIndices
        }
    }

    case cancelled(Cancelled)
    public struct Cancelled: Hashable, Sendable {
        public var jobId: SliceJobId

        public init(jobId: SliceJobId) {
            self.jobId = jobId
        }
    }
}

// Port of :core:model PlateModels.kt of the Android version.

import Foundation

/// One copy of an object on the plate (ModelInstance), as OrcaSlicer placed it.
/// While [placing], OrcaSlicer has yet to settle the placement: the size and fit
/// still describe the one it last confirmed. With [autoDrop] off
/// (ModelInstance::auto_drop), manipulations leave the copy where the user put
/// it, above the plate included; [printable] is the check box of the object list.
public struct PlateInstance: Hashable, Sendable {
    public var inspection: ModelInspection
    public var placing: Bool
    public var autoDrop: Bool
    public var printable: Bool
    /// ModelInstance::m_assemble_transformation: where the copy stands in the assembly view; null while it has no place there.
    public var assemble: Transform3?
    /// ModelInstance::m_offset_to_assembly, which the assembly view's explosion spreads the copy by; null for none.
    public var offsetToAssembly: Vector3?

    public init(
        inspection: ModelInspection,
        placing: Bool = false,
        autoDrop: Bool = true,
        printable: Bool = true,
        assemble: Transform3? = nil,
        offsetToAssembly: Vector3? = nil
    ) {
        self.inspection = inspection
        self.placing = placing
        self.autoDrop = autoDrop
        self.printable = printable
        self.assemble = assemble
        self.offsetToAssembly = offsetToAssembly
    }
}

/// ModelVolumeType of Model.hpp: what a part of an object is for.
public enum VolumeType: Hashable, Sendable, CaseIterable {
    /// MODEL_PART: printed with the object.
    case part

    /// NEGATIVE_VOLUME: taken out of the object.
    case negative

    /// PARAMETER_MODIFIER: the settings of the part apply inside it alone.
    case modifier

    case supportBlocker
    case supportEnforcer

    // Precise Seam modifiers (PreciseSeam.cpp), which decide where the seam goes
    // on the outer walls they intersect, in ModelVolumeType's order, which the
    // range checks below depend on: the strong ones first, then the weak ones.

    /// PRECISE_SEAM_CENTER: the seam at the midpoint, by arc length, of the outer wall inside the volume.
    case preciseSeamCenter

    /// PRECISE_SEAM_LEFT: the seam at the first point of the outer wall inside the volume.
    case preciseSeamLeft

    /// PRECISE_SEAM_RIGHT: the seam at the last point of the outer wall inside the volume.
    case preciseSeamRight

    /// PRECISE_SEAM_ENFORCED: the outer wall inside the volume is marked as enforced.
    case preciseSeamEnforced

    /// PRECISE_SEAM_BLOCKED: the outer wall inside the volume is marked as blocked.
    case preciseSeamBlocked

    /// PRECISE_SEAM_NEUTRAL: the outer wall inside the volume is reset to neutral.
    case preciseSeamNeutral
}

extension VolumeType {
    /// is_precise_seam() of Model.hpp: one of the Precise Seam modifiers.
    public var isPreciseSeam: Bool { (Self.preciseSeamCenter.ordinal...Self.preciseSeamNeutral.ordinal).contains(ordinal) }

    /// is_precise_seam_strong(): Center, Left or Right, which place the seam themselves.
    public var isPreciseSeamStrong: Bool { (Self.preciseSeamCenter.ordinal...Self.preciseSeamRight.ordinal).contains(ordinal) }

    /// The place ModelObject::sort_volumes(true) gives a volume of this type: a
    /// stable sort by type, except that the Precise Seam modifiers keep their own
    /// order within the strong group and within the weak one, the strong first.
    public var sortRank: Int {
        if isPreciseSeamStrong { return Self.preciseSeamCenter.ordinal }
        if isPreciseSeam { return Self.preciseSeamEnforced.ordinal }
        return ordinal
    }
}

/// precise_seam_group_changed() of GUI_ObjectList.cpp: a change of type that
/// crosses into or out of the Precise Seam modifiers, or between their strong
/// and weak groups, after which ObjectList::set_volume_type() moves the volume
/// to the end of the object's volumes so that the sort puts it at the end of
/// its new group.
public func preciseSeamGroupChanged(_ old: VolumeType, _ new: VolumeType) -> Bool {
    if old.isPreciseSeam != new.isPreciseSeam { return true }
    if !old.isPreciseSeam { return false }
    return old.isPreciseSeamStrong != new.isPreciseSeamStrong
}

/// A part of an object (ModelVolume): one of the shapes OrcaSlicer generates, or
/// a volume the model file brought, standing in the object's coordinates, with
/// the settings it overrides. Every copy of the object has it.
public struct ObjectPart: Hashable, Sendable {
    /// "Cube", "Cylinder", "Sphere", "Slab", "Cone", "Disc" or "Torus"; empty for a volume of the file.
    public var shape: String
    public var type: VolumeType
    /// The mesh file the 3D view draws it from.
    public var mesh: ScenePath
    /// Its transformation in the object's coordinates.
    public var placement: Transform3
    public var settings: ModelSettings
    /// The facets painted with the filaments of the plate (ModelVolume::mmu_segmentation_facets).
    public var painted: PaintedFacets
    /// The mesh a volume of the file is loaded from; null for a generated shape.
    public var source: ModelPath?
    /// ModelVolume::name the file gave it; empty for a generated shape.
    public var name: String
    /// ModelVolume::is_splittable(): its mesh has more than one shell.
    public var splittable: Bool
    /// ModelVolume::source: the units its mesh was converted from, which the object menu can restore.
    public var convertedFromInches: Bool
    public var convertedFromMeters: Bool
    /// ModelVolume::source.input_file: the file the volume was read from, whose
    /// name "Replace all with 3D files" looks for; empty for a generated shape.
    public var inputFile: String
    /// ModelVolume::cut_info: whether a cut made it a connector.
    public var cutInfo: CutInfo
    /// The text or the SVG the part was embossed from; null for a part of neither.
    public var emboss: EmbossData?
    /// ModelVolume::source: where the volume was in its file.
    public var origin: VolumeOrigin
    /// What the mesh's stats say of its errors, which the object list reports.
    public var meshErrors: MeshErrors
    /// The dimensions of the generated [shape] in primitive_size_fields() order
    /// (PrimitiveSizeDialog); empty for its default size.
    public var shapeSize: [Double]

    public init(
        shape: String,
        type: VolumeType,
        mesh: ScenePath,
        placement: Transform3,
        settings: ModelSettings = ModelSettings(),
        painted: PaintedFacets = PaintedFacets(),
        source: ModelPath? = nil,
        name: String = "",
        splittable: Bool = false,
        convertedFromInches: Bool = false,
        convertedFromMeters: Bool = false,
        inputFile: String = "",
        cutInfo: CutInfo = CutInfo(),
        emboss: EmbossData? = nil,
        origin: VolumeOrigin = VolumeOrigin(),
        meshErrors: MeshErrors = MeshErrors(),
        shapeSize: [Double] = []
    ) {
        self.shape = shape
        self.type = type
        self.mesh = mesh
        self.placement = placement
        self.settings = settings
        self.painted = painted
        self.source = source
        self.name = name
        self.splittable = splittable
        self.convertedFromInches = convertedFromInches
        self.convertedFromMeters = convertedFromMeters
        self.inputFile = inputFile
        self.cutInfo = cutInfo
        self.emboss = emboss
        self.origin = origin
        self.meshErrors = meshErrors
        self.shapeSize = shapeSize
    }
}

/// ModelVolume::source of a volume read from a file: the object and the volume
/// it was there, and where the centre of its mesh stood in the file
/// (mesh_offset), by which a volume loaded or replaced from a file keeps its
/// place (ObjectList::load_modifier(), Plater::priv::replace_volume_with_stl()).

/// TriangleMeshStats of a volume's mesh as the object list reports it
/// (ObjectList::get_mesh_errors_info()): its open edges, which leave it not
/// manifold, and what the repair of its file fixed as the mesh was read
/// (RepairedMeshErrors), which a project keeps (mesh_stat). The engine counts
/// the open edges; the repaired errors go back to it with the volume.
public struct MeshErrors: Hashable, Sendable {
    public var openEdges: Int64
    public var edgesFixed: Int
    public var degenerateFacets: Int
    public var facetsRemoved: Int
    public var facetsReversed: Int
    public var backwardsEdges: Int

    public init(
        openEdges: Int64 = 0,
        edgesFixed: Int = 0,
        degenerateFacets: Int = 0,
        facetsRemoved: Int = 0,
        facetsReversed: Int = 0,
        backwardsEdges: Int = 0
    ) {
        self.openEdges = openEdges
        self.edgesFixed = edgesFixed
        self.degenerateFacets = degenerateFacets
        self.facetsRemoved = facetsRemoved
        self.facetsReversed = facetsReversed
        self.backwardsEdges = backwardsEdges
    }

    /// ModelVolume::get_repaired_errors_count()
    public var repairedCount: Int { degenerateFacets + edgesFixed + facetsRemoved + facetsReversed + backwardsEdges }

    /// TriangleMeshStats::repaired()
    public var repaired: Bool {
        degenerateFacets > 0 || edgesFixed > 0 || facetsRemoved > 0 || facetsReversed > 0 || backwardsEdges > 0
    }

    /// TriangleMeshStats::manifold()
    public var manifold: Bool { openEdges == 0 }

    /// ModelObject::get_object_stl_stats(): the open edges and the repaired errors of the volumes together.
    public static func + (lhs: MeshErrors, rhs: MeshErrors) -> MeshErrors {
        MeshErrors(
            openEdges: lhs.openEdges + rhs.openEdges,
            edgesFixed: lhs.edgesFixed + rhs.edgesFixed,
            degenerateFacets: lhs.degenerateFacets + rhs.degenerateFacets,
            facetsRemoved: lhs.facetsRemoved + rhs.facetsRemoved,
            facetsReversed: lhs.facetsReversed + rhs.facetsReversed,
            backwardsEdges: lhs.backwardsEdges + rhs.backwardsEdges
        )
    }

    /// Flattened as the engine reads it (MeshErrors of orca_engine_adapter.hpp).
    public func values() -> [Int64] {
        [
            openEdges,
            Int64(edgesFixed),
            Int64(degenerateFacets),
            Int64(facetsRemoved),
            Int64(facetsReversed),
            Int64(backwardsEdges),
        ]
    }

    public static let size = 6

    public static func of(_ values: [Int64]?, _ at: Int = 0) -> MeshErrors {
        guard let values, values.count >= at + size else { return MeshErrors() }
        return MeshErrors(
            openEdges: values[at],
            edgesFixed: Int(values[at + 1]),
            degenerateFacets: Int(values[at + 2]),
            facetsRemoved: Int(values[at + 3]),
            facetsReversed: Int(values[at + 4]),
            backwardsEdges: Int(values[at + 5])
        )
    }
}

public struct VolumeOrigin: Hashable, Sendable {
    public var objectIndex: Int
    public var volumeIndex: Int
    public var meshOffset: Vector3

    public init(objectIndex: Int = -1, volumeIndex: Int = -1, meshOffset: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0)) {
        self.objectIndex = objectIndex
        self.volumeIndex = volumeIndex
        self.meshOffset = meshOffset
    }

    /// Flattened as the engine reads it (VolumeOrigin of orca_engine_adapter.hpp).
    public func values() -> [Double] { [Double(objectIndex), Double(volumeIndex), meshOffset.x, meshOffset.y, meshOffset.z] }

    public static let size = 5

    public static func of(_ values: [Double]?, _ at: Int = 0) -> VolumeOrigin {
        guard let values, values.count >= at + size else { return VolumeOrigin() }
        return VolumeOrigin(
            objectIndex: Int(values[at]),
            volumeIndex: Int(values[at + 1]),
            meshOffset: Vector3(x: values[at + 2], y: values[at + 3], z: values[at + 4])
        )
    }
}

/// ModelVolume::CutInfo: what a cut made of a volume — a connector of the
/// [connectorType] with its tolerances, or not — and which part it came from.
public struct CutInfo: Hashable, Sendable {
    public var fromUpper: Bool
    public var connector: Bool
    public var processed: Bool
    public var connectorType: CutConnectorType
    public var radiusTolerance: Double
    public var heightTolerance: Double

    public init(
        fromUpper: Bool = true,
        connector: Bool = false,
        processed: Bool = true,
        connectorType: CutConnectorType = .plug,
        radiusTolerance: Double = 0.0,
        heightTolerance: Double = 0.0
    ) {
        self.fromUpper = fromUpper
        self.connector = connector
        self.processed = processed
        self.connectorType = connectorType
        self.radiusTolerance = radiusTolerance
        self.heightTolerance = heightTolerance
    }

    /// Flattened as the engine reads it (VolumeCutInfo of orca_engine_adapter.hpp).
    public func values() -> [Double] {
        [
            fromUpper ? 1.0 : 0.0,
            connector ? 1.0 : 0.0,
            processed ? 1.0 : 0.0,
            Double(connectorType.ordinal),
            radiusTolerance,
            heightTolerance,
        ]
    }

    /// CutInfo::invalidate(): no longer a connector.
    public func invalidated() -> CutInfo {
        var copy = self
        copy.connector = false
        return copy
    }

    public static let size = 6

    /// The cut info of [values] from [at], as [values] flattens it.
    public static func of(_ values: [Double]?, _ at: Int = 0) -> CutInfo {
        guard let values, values.count >= at + size else { return CutInfo() }
        let connectorType = Int(values[at + 3])
        return CutInfo(
            fromUpper: values[at] != 0.0,
            connector: values[at + 1] != 0.0,
            processed: values[at + 2] != 0.0,
            connectorType: CutConnectorType.allCases.indices.contains(connectorType) ? CutConnectorType.allCases[connectorType] : .plug,
            radiusTolerance: values[at + 4],
            heightTolerance: values[at + 5]
        )
    }
}

/// CutObjectBase (ModelObject::cut_id): the cut an object is a part of. The
/// objects of one cut share [id]; [checkSum] and [connectorsCount] follow the
/// cuts made of them since.
public struct CutId: Hashable, Sendable {
    public var id: Int64
    public var checkSum: Int64
    public var connectorsCount: Int64

    public init(id: Int64, checkSum: Int64 = 1, connectorsCount: Int64 = 0) {
        self.id = id
        self.checkSum = checkSum
        self.connectorsCount = connectorsCount
    }

    /// CutObjectBase::has_same_id()
    public func hasSameId(_ other: CutId) -> Bool { id == other.id }

    /// CutObjectBase::is_equal()
    public func isEqual(_ other: CutId) -> Bool { self == other }

    /// Flattened as the engine reads it (ObjectCutId of orca_engine_adapter.hpp).
    public func values() -> [Int64] { [id, checkSum, connectorsCount] }

    public static let size = 3

    /// The cut id of [values] from [at]; null for none (an invalid id).
    public static func of(_ values: [Int64]?, _ at: Int = 0) -> CutId? {
        guard let values, values.count >= at + size, values[at] != 0 else { return nil }
        return CutId(id: values[at], checkSum: values[at + 1], connectorsCount: values[at + 2])
    }
}

/// An object's own mesh (its first ModelVolume), which OrcaSlicer's object list
/// shows as a part of its own once the object has others
/// (ObjectList::add_volumes_to_object_in_list).
public struct ObjectVolume: Hashable, Sendable {
    /// ModelVolume::name; empty for a volume named after its object.
    public var name: String
    /// ModelVolume::config: the settings its own row changes, such as its filament.
    public var settings: ModelSettings
    /// As ObjectPart.splittable, its units and its file.
    public var splittable: Bool
    public var convertedFromInches: Bool
    public var convertedFromMeters: Bool
    public var inputFile: String
    public var cutInfo: CutInfo
    /// The text or the SVG the object's own mesh was embossed from (an object made of a text).
    public var emboss: EmbossData?
    public var origin: VolumeOrigin
    public var meshErrors: MeshErrors

    public init(
        name: String = "",
        settings: ModelSettings = ModelSettings(),
        splittable: Bool = false,
        convertedFromInches: Bool = false,
        convertedFromMeters: Bool = false,
        inputFile: String = "",
        cutInfo: CutInfo = CutInfo(),
        emboss: EmbossData? = nil,
        origin: VolumeOrigin = VolumeOrigin(),
        meshErrors: MeshErrors = MeshErrors()
    ) {
        self.name = name
        self.settings = settings
        self.splittable = splittable
        self.convertedFromInches = convertedFromInches
        self.convertedFromMeters = convertedFromMeters
        self.inputFile = inputFile
        self.cutInfo = cutInfo
        self.emboss = emboss
        self.origin = origin
        self.meshErrors = meshErrors
    }
}

/// A height range of an object (one entry of ModelObject::layer_config_ranges):
/// the slab between two heights of the object, printed with a layer height of
/// its own, which is what a range is for.
public struct LayerRange: Hashable, Sendable {
    public var bottom: Double
    public var top: Double
    public var settings: ModelSettings

    public init(bottom: Double, top: Double, settings: ModelSettings = ModelSettings()) {
        self.bottom = bottom
        self.top = top
        self.settings = settings
    }
}

/// The triangles of an object painted in one state, as a mesh for the 3D view:
/// the filament of colour painting, or while another painting tool is open,
/// the state it paints ([PaintState]).
public struct PaintedMesh: Hashable, Sendable {
    public var state: Int
    public var mesh: ScenePath
    public var kind: PaintKind
    /// The volume the triangles lie on (ModelObject::volumes): 0, the object's
    /// own mesh, in the object's coordinates; a part in its own, which the 3D
    /// view places as it places the part.
    public var volume: Int
    /// The colour drawn, "#RRGGBB", when it is no filament's: the texture
    /// tool's preview of a mix the plate has no slot for yet; null for the
    /// state's own.
    public var color: String?

    public init(state: Int, mesh: ScenePath, kind: PaintKind = .color, volume: Int = 0, color: String? = nil) {
        self.state = state
        self.mesh = mesh
        self.kind = kind
        self.volume = volume
        self.color = color
    }
}

/// A model on the build plate, as OrcaSlicer loaded it, with the parts added to
/// it (ModelObject::volumes) and the copies of it that stand on the plate
/// (ModelObject::instances). Every copy prints with the object's settings and
/// its parts, as the desktop app's copies share the ModelObject.
public enum PlateObject: Hashable, Sendable {
    case importedModel(ImportedModel)
    case calibrationCube(CalibrationCube)

    /// At least one; OrcaSlicer removes an object that loses its last copy.
    public var instances: [PlateInstance] {
        switch self {
        case .importedModel(let model): model.instances
        case .calibrationCube(let cube): cube.instances
        }
    }

    /// The process settings the object overrides (ModelObject::config).
    public var settings: ModelSettings {
        switch self {
        case .importedModel(let model): model.settings
        case .calibrationCube(let cube): cube.settings
        }
    }

    /// The object's own mesh as a volume of it.
    public var volume: ObjectVolume {
        switch self {
        case .importedModel(let model): model.volume
        case .calibrationCube(let cube): cube.volume
        }
    }

    /// The parts added to the object, after its own geometry.
    public var parts: [ObjectPart] {
        switch self {
        case .importedModel(let model): model.parts
        case .calibrationCube(let cube): cube.parts
        }
    }

    /// The height ranges of the object, from the bed up (layer_config_ranges).
    public var layerRanges: [LayerRange] {
        switch self {
        case .importedModel(let model): model.layerRanges
        case .calibrationCube(let cube): cube.layerRanges
        }
    }

    /// ModelObject::layer_height_profile: the variable layer height, z and
    /// layer height pairs from the bed up; empty for none.
    public var layerHeightProfile: [Double] {
        switch self {
        case .importedModel(let model): model.layerHeightProfile
        case .calibrationCube(let cube): cube.layerHeightProfile
        }
    }

    /// ModelObject::brim_points: the brim ears GLGizmoBrimEars placed; empty for none.
    public var brimPoints: [BrimPoint] {
        switch self {
        case .importedModel(let model): model.brimPoints
        case .calibrationCube(let cube): cube.brimPoints
        }
    }

    /// The facets of the object's own mesh painted with the filaments of the plate.
    public var painted: PaintedFacets {
        switch self {
        case .importedModel(let model): model.painted
        case .calibrationCube(let cube): cube.painted
        }
    }

    /// The painted triangles as meshes, which the 3D view draws in the filament colours.
    public var paintedMeshes: [PaintedMesh] {
        switch self {
        case .importedModel(let model): model.paintedMeshes
        case .calibrationCube(let cube): cube.paintedMeshes
        }
    }

    /// ModelObject::cut_id: the cut the object is a part of; null for none.
    public var cutId: CutId? {
        switch self {
        case .importedModel(let model): model.cutId
        case .calibrationCube(let cube): cube.cutId
        }
    }

    /// ModelObject::origin_translation: how far the object was moved to be
    /// centred as it was loaded, which places a volume later loaded into it
    /// from a file of several objects and the STL it exports; a project does
    /// not keep it.
    public var originTranslation: Vector3 {
        switch self {
        case .importedModel(let model): model.originTranslation
        case .calibrationCube(let cube): cube.originTranslation
        }
    }

    /// An object of a model file: [file] names its own mesh (its first volume)
    /// and the object, and [frame] places that mesh in the object as the file
    /// loaded it; without one the mesh is centred around the origin.
    public struct ImportedModel: Hashable, Sendable {
        public var file: ImportedModelFile
        public var instances: [PlateInstance]
        public var settings: ModelSettings
        public var parts: [ObjectPart]
        public var layerRanges: [LayerRange]
        public var layerHeightProfile: [Double]
        public var brimPoints: [BrimPoint]
        public var painted: PaintedFacets
        public var paintedMeshes: [PaintedMesh]
        public var frame: Transform3?
        public var volume: ObjectVolume
        /// The name of the document it came from (ModelObject::input_file), which names the G-code.
        public var inputName: String
        public var cutId: CutId?
        public var originTranslation: Vector3

        // inputName nil stands for Kotlin's default, file.displayName, which a Swift default cannot refer to.
        public init(
            file: ImportedModelFile,
            instances: [PlateInstance],
            settings: ModelSettings = ModelSettings(),
            parts: [ObjectPart] = [],
            layerRanges: [LayerRange] = [],
            layerHeightProfile: [Double] = [],
            brimPoints: [BrimPoint] = [],
            painted: PaintedFacets = PaintedFacets(),
            paintedMeshes: [PaintedMesh] = [],
            frame: Transform3? = nil,
            volume: ObjectVolume = ObjectVolume(),
            inputName: String? = nil,
            cutId: CutId? = nil,
            originTranslation: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0)
        ) {
            self.file = file
            self.instances = instances
            self.settings = settings
            self.parts = parts
            self.layerRanges = layerRanges
            self.layerHeightProfile = layerHeightProfile
            self.brimPoints = brimPoints
            self.painted = painted
            self.paintedMeshes = paintedMeshes
            self.frame = frame
            self.volume = volume
            self.inputName = inputName ?? file.displayName
            self.cutId = cutId
            self.originTranslation = originTranslation
        }
    }

    /// The engine's built-in 20 mm calibration cube.
    public struct CalibrationCube: Hashable, Sendable {
        public var instances: [PlateInstance]
        public var settings: ModelSettings
        public var parts: [ObjectPart]
        public var layerRanges: [LayerRange]
        public var layerHeightProfile: [Double]
        public var brimPoints: [BrimPoint]
        public var painted: PaintedFacets
        public var paintedMeshes: [PaintedMesh]
        public var volume: ObjectVolume
        /// The name the user gave it; null for the app's own.
        public var name: String?
        public var cutId: CutId?
        public var originTranslation: Vector3

        public init(
            instances: [PlateInstance],
            settings: ModelSettings = ModelSettings(),
            parts: [ObjectPart] = [],
            layerRanges: [LayerRange] = [],
            layerHeightProfile: [Double] = [],
            brimPoints: [BrimPoint] = [],
            painted: PaintedFacets = PaintedFacets(),
            paintedMeshes: [PaintedMesh] = [],
            volume: ObjectVolume = ObjectVolume(),
            name: String? = nil,
            cutId: CutId? = nil,
            originTranslation: Vector3 = Vector3(x: 0.0, y: 0.0, z: 0.0)
        ) {
            self.instances = instances
            self.settings = settings
            self.parts = parts
            self.layerRanges = layerRanges
            self.layerHeightProfile = layerHeightProfile
            self.brimPoints = brimPoints
            self.painted = painted
            self.paintedMeshes = paintedMeshes
            self.volume = volume
            self.name = name
            self.cutId = cutId
            self.originTranslation = originTranslation
        }
    }
}

extension PlateObject {
    /// The object named [name] (ObjectList::rename_item).
    public func withName(_ name: String) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.file.displayName = name
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.name = name
            return .calibrationCube(cube)
        }
    }

    /// The object's volumes as the object list shows them (ModelObject::volumes):
    /// its own mesh at 0, then its parts, or none while the object is its own mesh
    /// alone, which the list shows no volume of.
    public func volumeAt(_ index: Int) -> ObjectPart? {
        if parts.isEmpty { return nil }
        if index == 0 {
            let frame: Transform3? = if case .importedModel(let model) = self { model.frame } else { nil }
            return ObjectPart(
                shape: "",
                type: .part,
                mesh: mesh,
                placement: frame ?? Transform3.identity,
                settings: volume.settings,
                painted: painted,
                name: volume.name,
                splittable: volume.splittable,
                convertedFromInches: volume.convertedFromInches,
                convertedFromMeters: volume.convertedFromMeters,
                inputFile: volume.inputFile,
                cutInfo: volume.cutInfo,
                emboss: volume.emboss,
                origin: volume.origin,
                meshErrors: volume.meshErrors
            )
        }
        return parts.indices.contains(index - 1) ? parts[index - 1] : nil
    }

    /// ModelObject::get_object_stl_stats() of the errors: those of all its volumes.
    public var meshErrors: MeshErrors { parts.reduce(volume.meshErrors) { errors, part in errors + part.meshErrors } }

    /// The mesh errors of the volume at [index] (ModelObject::volumes).
    public func volumeMeshErrors(_ index: Int) -> MeshErrors {
        if index == 0 { return volume.meshErrors }
        return parts.indices.contains(index - 1) ? parts[index - 1].meshErrors : MeshErrors()
    }

    /// ModelVolume::source.input_file of the volume at [index] (ModelObject::volumes); empty for none.
    public func volumeInputFile(_ index: Int) -> String {
        if index == 0 { return volume.inputFile }
        return parts.indices.contains(index - 1) ? parts[index - 1].inputFile : ""
    }

    /// reloadable_volumes(): the volumes (ModelObject::volumes) that came from a
    /// file with an extension, which "Reload from disk" reads again.
    public func reloadableVolumes() -> [Int] {
        (0...parts.count).filter { index in
            let file = volumeInputFile(index)
            let name = file.lastIndex(of: "/").map { String(file[file.index(after: $0)...]) } ?? file
            return name.lastIndex(of: ".").map { $0 > name.startIndex } ?? false
        }
    }

    /// ModelObject::is_cut(): the object is a part of a cut.
    public var isCut: Bool { cutId != nil }

    /// ModelObject::has_connectors(): a volume of the object is a connector of its cut.
    public var hasConnectors: Bool { volume.cutInfo.connector || parts.contains { $0.cutInfo.connector } }

    /// ModelObject::invalidate_cut(): the object is no longer a part of a cut, nor its volumes connectors.
    public func withoutCut() -> PlateObject {
        let parts = self.parts.map { part -> ObjectPart in
            var part = part
            part.cutInfo = part.cutInfo.invalidated()
            return part
        }
        var volume = self.volume
        volume.cutInfo = volume.cutInfo.invalidated()
        switch self {
        case .importedModel(var model):
            model.cutId = nil
            model.parts = parts
            model.volume = volume
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.cutId = nil
            cube.parts = parts
            cube.volume = volume
            return .calibrationCube(cube)
        }
    }

    /// The object as a part of the cut [cutId] (CutObjectBase::copy()).
    public func withCutId(_ cutId: CutId?) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.cutId = cutId
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.cutId = cutId
            return .calibrationCube(cube)
        }
    }

    /// The volume at [index] of [volumeAt] with the settings of [volume]; its own mesh keeps its geometry.
    public func withVolumeAt(_ index: Int, _ volume: ObjectPart) -> PlateObject {
        if index == 0 {
            var own = self.volume
            own.settings = volume.settings
            return withVolume(own)
        }
        return withPartAt(index - 1, volume)
    }

    /// The object's own mesh as a volume replaced.
    public func withVolume(_ volume: ObjectVolume) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.volume = volume
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.volume = volume
            return .calibrationCube(cube)
        }
    }

    /// The object with [part] added to it, as ObjectList::load_generic_subobject() adds one.
    public func withPart(_ part: ObjectPart) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.parts = model.parts + [part]
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.parts = cube.parts + [part]
            return .calibrationCube(cube)
        }
    }

    /// The parts of an object replaced, with everything else kept.
    public func withParts(_ parts: [ObjectPart]) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.parts = parts
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.parts = parts
            return .calibrationCube(cube)
        }
    }

    /// One part replaced, by its place in the object's list.
    public func withPartAt(_ index: Int, _ part: ObjectPart) -> PlateObject {
        withParts(parts.enumerated().map { at, existing in at == index ? part : existing })
    }

    /// The height ranges of an object replaced, kept in the order they print in.
    public func withLayerRanges(_ ranges: [LayerRange]) -> PlateObject {
        // ModelObject::layer_config_ranges, a map by (bottom, top).
        let sorted = ranges.stableSorted { ($0.bottom, $0.top) < ($1.bottom, $1.top) }
        switch self {
        case .importedModel(var model):
            model.layerRanges = sorted
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.layerRanges = sorted
            return .calibrationCube(cube)
        }
    }

    /// The variable layer height of the object replaced; empty for none.
    public func withLayerHeightProfile(_ profile: [Double]) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.layerHeightProfile = profile
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.layerHeightProfile = profile
            return .calibrationCube(cube)
        }
    }

    /// The brim ears of the object replaced (GLGizmoBrimEars::update_model_object()).
    public func withBrimPoints(_ points: [BrimPoint]) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.brimPoints = points
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.brimPoints = points
            return .calibrationCube(cube)
        }
    }
}

/// BrimPoint: a brim ear at [position] in the object's coordinates (on the
/// plate, under the object), [radius] (head_front_radius) wide.
public struct BrimPoint: Hashable, Sendable {
    public var position: Vector3
    public var radius: Double

    public init(position: Vector3, radius: Double) {
        self.position = position
        self.radius = radius
    }
}

// In Kotlin a member of BrimPoint's companion, called as with(BrimPoint) { points.values() }.
extension Array where Element == BrimPoint {
    /// The ears as the engine takes them: x, y, z and the radius of each.
    public func values() -> [Double] { flatMap { [$0.position.x, $0.position.y, $0.position.z, $0.radius] } }
}

extension BrimPoint {
    public static func of(_ values: [Double]) -> [BrimPoint] {
        (0..<(values.count / 4)).map { index in
            BrimPoint(position: Vector3(x: values[index * 4], y: values[index * 4 + 1], z: values[index * 4 + 2]), radius: values[index * 4 + 3])
        }
    }
}

extension PlateObject {
    /// GUI_ObjectList's variable height column: a profile of more than the two
    /// points of a plain one is a variable layer height.
    public var hasVariableLayerHeight: Bool { layerHeightProfile.count > 4 }

    /// One height range replaced, by its place in the object's list.
    public func withLayerRangeAt(_ index: Int, _ range: LayerRange) -> PlateObject {
        withLayerRanges(layerRanges.enumerated().map { at, existing in at == index ? range : existing })
    }

    /// The mesh file of the object's geometry, which its copies share and which names it.
    public var mesh: ScenePath { instances.first!.inspection.mesh }

    /// Whether any copy of the object is still being placed.
    public var placing: Bool { instances.contains { $0.placing } }

    /// The filament an object prints with: the desktop list shows filament 1 for an
    /// object that was never given one (ObjectDataViewModel::GetExtruderNumber).
    public var extruderNumber: Int { max(settings.extruderNumber, 1) }

    /// The colours an object is painted with, as the painting tool leaves them.
    public func withPainted(_ painted: PaintedFacets, _ meshes: [PaintedMesh]) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.painted = painted
            model.paintedMeshes = meshes
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.painted = painted
            cube.paintedMeshes = meshes
            return .calibrationCube(cube)
        }
    }

    /// An object's settings replaced, with its copies left where they stand.
    public func withSettings(_ settings: ModelSettings) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.settings = settings
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.settings = settings
            return .calibrationCube(cube)
        }
    }

    /// The copies of an object replaced, with its settings kept.
    public func withInstances(_ instances: [PlateInstance]) -> PlateObject {
        switch self {
        case .importedModel(var model):
            model.instances = instances
            return .importedModel(model)
        case .calibrationCube(var cube):
            cube.instances = instances
            return .calibrationCube(cube)
        }
    }

    /// One copy of the object replaced, by its place in the object's list.
    public func withInstance(_ index: Int, _ instance: PlateInstance) -> PlateObject {
        withInstances(instances.enumerated().map { at, copy in at == index ? instance : copy })
    }
}

/// A state of the plate the undo/redo stack returns to (UndoRedo::Snapshot): its
/// objects with their meshes, what was selected, and the plates with their own
/// settings, which hold where their wipe towers stand, and the current one
/// (PartPlateList as the stack keeps it: the codes on the layers are the
/// model's, which the stack leaves alone).
public struct PlateSnapshot: Hashable, Sendable {
    public var objects: [PlateObject]
    public var selectedInstances: LinkedHashSet<PlateInstanceId>
    public var selectedPart: ObjectPartId?
    public var selectedRange: LayerRangeId?
    /// Every plate with its name, lock and settings alone.
    public var plates: [PartPlate]
    public var currentPlate: Int
    /// UndoRedo::SnapshotData::VARIABLE_LAYER_EDITING_ACTIVE: the variable layer height was on.
    public var layerEditing: Bool
    /// The mesh boolean tool as it was open then (GLGizmosManager::save()); null while it was closed.
    public var meshBoolean: MeshBooleanPicks?
    /// PlateState.selectedPartGroup then.
    public var selectedPartGroup: Set<ObjectPartId>
    /// UndoRedo::SnapshotType::GizmoAction: a tool's action leads from this
    /// state to its neighbour on the stack (the move and rotate windows' values,
    /// the measuring tool, a painting session, a text's edit), the only kind the
    /// assembly view's Undo goes back over.
    public var gizmoAction: Bool

    public init(
        objects: [PlateObject],
        selectedInstances: LinkedHashSet<PlateInstanceId>,
        selectedPart: ObjectPartId?,
        selectedRange: LayerRangeId?,
        plates: [PartPlate],
        currentPlate: Int,
        layerEditing: Bool = false,
        meshBoolean: MeshBooleanPicks? = nil,
        selectedPartGroup: Set<ObjectPartId> = [],
        gizmoAction: Bool = false
    ) {
        self.objects = objects
        self.selectedInstances = selectedInstances
        self.selectedPart = selectedPart
        self.selectedRange = selectedRange
        self.plates = plates
        self.currentPlate = currentPlate
        self.layerEditing = layerEditing
        self.meshBoolean = meshBoolean
        self.selectedPartGroup = selectedPartGroup
        self.gizmoAction = gizmoAction
    }
}

/// GLGizmoMeshBoolean::on_save(): the copy it is open on, its operation,
/// whether a finger picks the tool, the source and the tool picked
/// (ModelObject::volumes), and "Delete input" of the difference and of the
/// intersection.
public struct MeshBooleanPicks: Hashable, Sendable {
    public var copy: PlateInstanceId
    public var operation: MeshBooleanOperation
    public var selectingTool: Bool
    public var source: Int?
    public var tool: Int?
    public var deleteDifference: Bool
    public var deleteIntersection: Bool

    public init(
        copy: PlateInstanceId,
        operation: MeshBooleanOperation,
        selectingTool: Bool,
        source: Int?,
        tool: Int?,
        deleteDifference: Bool,
        deleteIntersection: Bool
    ) {
        self.copy = copy
        self.operation = operation
        self.selectingTool = selectingTool
        self.source = source
        self.tool = tool
        self.deleteDifference = deleteDifference
        self.deleteIntersection = deleteIntersection
    }
}

/// Plater's UndoRedo::Stack: [undo] holds the states before the actions taken,
/// the latest last, and [redo] the states Undo left, the next one first.
public struct PlateHistory: Hashable, Sendable {
    public var undo: [PlateSnapshot]
    public var redo: [PlateSnapshot]
    /// The state before the tool that is open (UndoRedo::SnapshotType::EnteringGizmo),
    /// which joins [undo] when the tool leaves the plate changed.
    public var beforeTool: PlateSnapshot?
    /// Plater::priv::m_undo_redo_stack_main while a tool works on the gizmos'
    /// stack of its own (enter_gizmos_stack()): this history is that stack, and
    /// the main one waits here with the state the tool was entered from as its
    /// [beforeTool]; null while the main stack is the active one.
    public var main: PlateHistory? {
        get { mainBox?.history }
        set { mainBox = newValue.map(MainBox.history) }
    }

    // A struct cannot hold itself, even as an optional: the main stack is kept behind an indirect case.
    private var mainBox: MainBox?

    private indirect enum MainBox: Hashable, Sendable {
        case history(PlateHistory)

        var history: PlateHistory {
            switch self {
            case .history(let history): history
            }
        }
    }

    public init(
        undo: [PlateSnapshot] = [],
        redo: [PlateSnapshot] = [],
        beforeTool: PlateSnapshot? = nil,
        main: PlateHistory? = nil
    ) {
        self.undo = undo
        self.redo = redo
        self.beforeTool = beforeTool
        self.mainBox = main.map(MainBox.history)
    }
}

/// Selection::Clipboard: what Copy took, as objects of its own, whose meshes
/// outlive the objects they were copied from.
public enum PlateClipboard: Hashable, Sendable {
    case objects(Objects)
    case volumes(Volumes)

    /// Selection::Instance mode: objects with the copies taken, where they stood.
    public struct Objects: Hashable, Sendable {
        public var objects: [PlateObject]

        public init(objects: [PlateObject]) {
            self.objects = objects
        }
    }

    /// Selection::Volume mode: the [volumes] (ModelObject::volumes) of [source],
    /// a copy of the object they belong to with the copy they were taken over.
    public struct Volumes: Hashable, Sendable {
        public var source: PlateObject
        public var volumes: [Int]

        public init(source: PlateObject, volumes: [Int]) {
            self.source = source
            self.volumes = volumes
        }
    }
}

/// A copy of an object, as the object list and the selection name it.
public struct PlateInstanceId: Hashable, Sendable {
    public var mesh: ScenePath
    public var instance: Int

    public init(mesh: ScenePath, instance: Int = 0) {
        self.mesh = mesh
        self.instance = instance
    }
}

/// A volume of an object, as the object list names it (ObjectList's itVolume):
/// [index] is its place in ModelObject::volumes, 0 for the object's own mesh
/// and 1 for its first part (PlateObject.volumeAt).
public struct ObjectPartId: Hashable, Sendable {
    public var mesh: ScenePath
    public var index: Int

    public init(mesh: ScenePath, index: Int) {
        self.mesh = mesh
        self.index = index
    }
}

/// A height range of an object, as the object list names it (itLayer).
public struct LayerRangeId: Hashable, Sendable {
    public var mesh: ScenePath
    public var index: Int

    public init(mesh: ScenePath, index: Int) {
        self.mesh = mesh
        self.index = index
    }
}

/// ObjectLayers' EditorType: the field of the selected height range that has
/// the focus — its bottom, its top, or none of the two (etLayerHeight).
public enum LayerRangeEditor: Hashable, Sendable, CaseIterable { case minZ, maxZ, layerHeight }

/// ObjectList::Clipboard: whether Copy in the object list last took height
/// ranges ([holdsRanges]) rather than process settings, and the height ranges
/// it keeps (m_layer_config_ranges_cache), which copying single ranges adds
/// to. The settings it keeps are [SettingsClipboard].
public struct ListClipboard: Hashable, Sendable {
    public var holdsRanges: Bool
    public var ranges: [LayerRange]

    public init(holdsRanges: Bool, ranges: [LayerRange] = []) {
        self.holdsRanges = holdsRanges
        self.ranges = ranges
    }
}

/// An item of the object list with settings of its own (ObjectList::get_item_config).
public enum SettingsItem: Hashable, Sendable {
    case object(Object)
    case volume(Volume)
    case layer(Layer)

    public var mesh: ScenePath {
        switch self {
        case .object(let object): object.mesh
        case .volume(let volume): volume.mesh
        case .layer(let layer): layer.mesh
        }
    }

    public struct Object: Hashable, Sendable {
        public var mesh: ScenePath

        public init(mesh: ScenePath) {
            self.mesh = mesh
        }
    }

    public struct Volume: Hashable, Sendable {
        public var id: ObjectPartId

        public init(id: ObjectPartId) {
            self.id = id
        }

        public var mesh: ScenePath { id.mesh }
    }

    public struct Layer: Hashable, Sendable {
        public var id: LayerRangeId

        public init(id: LayerRangeId) {
            self.id = id
        }

        public var mesh: ScenePath { id.mesh }
    }
}

/// What "Copy Process Settings" took (ObjectList::Clipboard's config cache):
/// the settings of an item over those of its object. They paste only into an
/// item of the same kind (ObjectList::can_paste_settings_into_list).
public struct SettingsClipboard: Hashable, Sendable {
    public var kind: SettingsItemKind
    public var settings: ModelSettings

    public init(kind: SettingsItemKind, settings: ModelSettings) {
        self.kind = kind
        self.settings = settings
    }
}

/// The kind of item of the object list settings come from (ItemType: itObject, itVolume, itLayer).
public enum SettingsItemKind: Hashable, Sendable, CaseIterable { case object, volume, layer }

extension SettingsItem {
    public var kind: SettingsItemKind {
        switch self {
        case .object: .object
        case .volume: .volume
        case .layer: .layer
        }
    }
}

/// The switch over the settings (ParamsPanel::m_mode_region): the presets, or
/// the settings of the plate and of the object the plate has selected.
public enum SettingsScope: Hashable, Sendable, CaseIterable { case global, object }

public enum EngineAvailability: Hashable, Sendable, CaseIterable { case starting, ready, unavailable }

public struct EngineState: Hashable, Sendable {
    public var availability: EngineAvailability
    public var version: EngineVersion?

    public init(availability: EngineAvailability = .starting, version: EngineVersion? = nil) {
        self.availability = availability
        self.version = version
    }
}

/// MainFrame's SliceSelectType: the slice button slices the current plate, or all of them.
public enum SliceMode: Hashable, Sendable, CaseIterable {
    /// eSlicePlate, "Slice plate".
    case plate

    /// eSliceAll, "Slice all".
    case all
}

/// A slicing job in progress. [progress] is null until the engine reports.
public struct PlateSlicing: Hashable, Sendable {
    public var jobId: SliceJobId
    public var progress: SliceProgress?
    public var cancelling: Bool

    public init(jobId: SliceJobId, progress: SliceProgress? = nil, cancelling: Bool = false) {
        self.jobId = jobId
        self.progress = progress
        self.cancelling = cancelling
    }
}

public struct PlateSliceResult: Hashable, Sendable {
    public var jobId: SliceJobId
    /// The objects on the plate when it was sliced.
    public var objects: [PlateObject]
    public var gcode: OutputPath
    public var statistics: SliceStatistics
    /// The G-code's toolpaths for the preview, when the engine wrote them.
    public var toolpaths: ScenePath?
    /// The wipe tower as the slice built it, which the plate then shows.
    public var wipeTower: ScenePath?
    /// What the plate keeps of the slice for the 3MF files of the project and
    /// its sliced plates (the slice info of its print and G-code result).
    public var sliceInfo: ScenePath?
    /// The codes on the layers the plate was sliced with.
    public var layerGcodes: [LayerGcode]
    /// What the layer slider's menu offers for this print.
    public var layerGcodeRules: LayerGcodeRules
    /// SliceOutcome.Success.outputName and outputNameError.
    public var outputName: String
    public var outputNameError: String
    /// SliceOutcome.Success.notices, printReady and postProcessSkipped.
    public var notices: [SliceNotice]
    public var printReady: Bool
    public var postProcessSkipped: Bool
    public var primeTowerOutside: Bool
    /// SliceOutcome.Success.addLineNumber.
    public var addLineNumber: Bool
    /// The presets a G-code file the plate shows names (GcodeLoadOutcome.Success.settingsIds); null for a slice.
    public var settingsIds: GcodeSettingsIds?

    public init(
        jobId: SliceJobId,
        objects: [PlateObject],
        gcode: OutputPath,
        statistics: SliceStatistics,
        toolpaths: ScenePath? = nil,
        wipeTower: ScenePath? = nil,
        sliceInfo: ScenePath? = nil,
        layerGcodes: [LayerGcode] = [],
        layerGcodeRules: LayerGcodeRules = LayerGcodeRules(),
        outputName: String = "",
        outputNameError: String = "",
        notices: [SliceNotice] = [],
        printReady: Bool = true,
        postProcessSkipped: Bool = false,
        primeTowerOutside: Bool = false,
        addLineNumber: Bool = false,
        settingsIds: GcodeSettingsIds? = nil
    ) {
        self.jobId = jobId
        self.objects = objects
        self.gcode = gcode
        self.statistics = statistics
        self.toolpaths = toolpaths
        self.wipeTower = wipeTower
        self.sliceInfo = sliceInfo
        self.layerGcodes = layerGcodes
        self.layerGcodeRules = layerGcodeRules
        self.outputName = outputName
        self.outputNameError = outputNameError
        self.notices = notices
        self.printReady = printReady
        self.postProcessSkipped = postProcessSkipped
        self.primeTowerOutside = primeTowerOutside
        self.addLineNumber = addLineNumber
        self.settingsIds = settingsIds
    }
}

public enum PlateProblemKind: Hashable, Sendable, CaseIterable {
    case engineUnavailable
    case importFailed

    /// NotificationManager::push_slicing_error_notification(): the slice stopped
    /// at a Slic3r::SlicingError, whose text is the detail; "Jump to" selects
    /// the objects it names.
    case slicingError
    case engineCrashed
    case placementFailed
    case presetsFailed

    /// "Export as one STL/DRC" could not write the file.
    case exportFailed

    /// Plater::export_stl() wrote the positive volumes alone: its push_plater_error_notification().
    case exportWithoutNegativeVolumes

    /// GLGizmoMeshBoolean's push_plater_warning_notification(): the operation gave no mesh.
    case meshBooleanFailed

    /// The warnings of ArrangeJob and OrientJob on a locked plate (prepare_partplate()).
    case plateLockedArrange
    case plateLockedOrient

    /// ... and of every selected copy on a locked plate (prepare_all(), prepare_selection()).
    case selectionLockedArrange
    case selectionLockedOrient

    /// ArrangeJob::prepare_all() with no copy to arrange.
    case noArrangeableObjects
}

extension PlateProblemKind {
    /// The kinds OrcaSlicer shows as warnings (WarningNotificationLevel).
    public var warning: Bool {
        self == .plateLockedArrange || self == .plateLockedOrient ||
            self == .selectionLockedArrange || self == .selectionLockedOrient ||
            self == .noArrangeableObjects || self == .meshBooleanFailed
    }

    /// The kinds OrcaSlicer shows as errors (ErrorNotificationLevel), "Error:" above their text.
    public var error: Bool { self == .slicingError || self == .exportWithoutNegativeVolumes }

    /// NotificationManager::set_in_preview(): the plater warnings (MESH_BOOLEAN_FAILED)
    /// and the plates' information (BBLPlateInfo of arranging and orienting) hide
    /// while the preview shows; the other notifications stay.
    public var shownInPreview: Bool {
        self != .meshBooleanFailed && self != .plateLockedArrange &&
            self != .plateLockedOrient && self != .selectionLockedArrange &&
            self != .selectionLockedOrient && self != .noArrangeableObjects
    }
}

public struct PlateProblem: Hashable, Sendable {
    public var kind: PlateProblemKind
    /// Technical detail from the engine or the importer, when there is one.
    public var detail: String?
    /// The objects a [PlateProblemKind.SLICING_ERROR] names, which its "Jump to" selects.
    public var objects: [ScenePath]

    public init(kind: PlateProblemKind, detail: String? = nil, objects: [ScenePath] = []) {
        self.kind = kind
        self.detail = detail
        self.objects = objects
    }
}

/// A change of the plate that waits for the answer to [question], as the
/// desktop app waits for its message box. The change starts again as
/// [request] with [answers] and the new answer; the notices it [shown] already
/// are not shown twice.
public struct PendingPlateQuestion: Hashable, Sendable {
    public var request: PlateRequest
    public var question: SettingsDialog
    public var answers: LinkedHashMap<String, Bool>
    public var shown: [SettingsDialog]

    public init(request: PlateRequest, question: SettingsDialog, answers: LinkedHashMap<String, Bool>, shown: [SettingsDialog]) {
        self.request = request
        self.question = question
        self.answers = answers
        self.shown = shown
    }
}

/// What asked the question: the load of a model file, the object menu, or a suggestion after a load.
public enum PlateRequest: Hashable, Sendable {
    case `import`(Import)
    case edit(Edit)
    /// The handy model Orca String Hell loaded: OrcaSlicer suggests "One Wall
    /// Threshold" 0 for "Only one wall on top surfaces" to work best.
    case topSurfaceSuggestion
    case deleteCutObject(DeleteCutObject)
    case eraseCutObjects(EraseCutObjects)
    case invalidateCut(InvalidateCut)
    case deleteCutConnectors(DeleteCutConnectors)

    /// The load of [files], one of the loads of [batch].
    public struct Import: Hashable, Sendable {
        public var files: ImportFiles
        public var batch: ImportBatch

        public init(files: ImportFiles, batch: ImportBatch = ImportBatch()) {
            self.files = files
            self.batch = batch
        }
    }

    /// [edit] of the object with the [mesh] file, or of its volume at [volume]
    /// (ObjectPartId.index); [cut] is what ObjectEdit.CUT cuts with. With
    /// [others], the multi-selection menu's edit of the objects with [mesh]
    /// and those files, in the plate's order, as one change; with [volumes],
    /// its edit of those volumes of the object. [joined] edits within the step
    /// of Undo the action took already.
    public struct Edit: Hashable, Sendable {
        public var mesh: ScenePath
        public var edit: ObjectEdit
        public var volume: Int?
        public var cut: ObjectCut?
        public var others: [ScenePath]
        public var volumes: [Int]
        public var joined: Bool

        public init(
            mesh: ScenePath,
            edit: ObjectEdit,
            volume: Int? = nil,
            cut: ObjectCut? = nil,
            others: [ScenePath] = [],
            volumes: [Int] = [],
            joined: Bool = false
        ) {
            self.mesh = mesh
            self.edit = edit
            self.volume = volume
            self.cut = cut
            self.others = others
            self.volumes = volumes
            self.joined = joined
        }

        /// Every object the edit changes.
        public var meshes: [ScenePath] { [mesh] + others }
    }

    /// Deleting the object with the [mesh] file, a part of a cut (Plater::priv::delete_object_from_model()).

    /// The part of a cut with the [mesh] file is about to go, then the objects
    /// [after] it; [recorded] once the deletion took its step of Undo.
    public struct DeleteCutObject: Hashable, Sendable {
        public var mesh: ScenePath
        public var after: [ScenePath]
        public var recorded: Bool

        public init(mesh: ScenePath, after: [ScenePath] = [], recorded: Bool = false) {
            self.mesh = mesh
            self.after = after
            self.recorded = recorded
        }
    }

    /// Cut of the Edit menu erasing [copies], the last copies of parts of a cut among them.
    public struct EraseCutObjects: Hashable, Sendable {
        public var copies: LinkedHashSet<PlateInstanceId>

        public init(copies: LinkedHashSet<PlateInstanceId>) {
            self.copies = copies
        }
    }

    /// Deleting a volume of the object with the [mesh] file, a part of a cut (ObjectList::del_from_cut_object()).
    public struct InvalidateCut: Hashable, Sendable {
        public var mesh: ScenePath

        public init(mesh: ScenePath) {
            self.mesh = mesh
        }
    }

    /// Deleting the connectors of the object with the [mesh] file
    /// (del_from_cut_object() of a connector): Yes invalidates the cut info,
    /// No deletes every connector of the cut.
    public struct DeleteCutConnectors: Hashable, Sendable {
        public var mesh: ScenePath

        public init(mesh: ScenePath) {
            self.mesh = mesh
        }
    }
}

/// One Plater::priv::load_files() call: its [files] load together, as one
/// model whose objects join the plate at once. With [askMulti]
/// (Plater::add_file() of several model files, none a 3MF file) the user is
/// asked whether they make one object of several parts, and whether it drops
/// onto the plate.
public struct ImportFiles: Hashable, Sendable {
    public var files: [ModelPath]
    public var askMulti: Bool
    /// The documents of the files, which join the recent files once they load (add_file() with recent_models).
    public var recentModels: [ExternalDocumentReference]

    public init(files: [ModelPath], askMulti: Bool = false, recentModels: [ExternalDocumentReference] = []) {
        self.files = files
        self.askMulti = askMulti
        self.recentModels = recentModels
    }

    public init(file: ModelPath) {
        self.init(files: [file])
    }

    /// The file the load is known by: the first.
    public var first: ModelPath { files.first! }
}

/// Plater::load_files() with several files: the loads still to come after the
/// one loading, the copies loaded before it, which stay selected with the new
/// ones, whether the plate is arranged afterwards, and whether the String Hell
/// suggestion follows.
public struct ImportBatch: Hashable, Sendable {
    public var rest: [ImportFiles]
    public var loaded: LinkedHashSet<PlateInstanceId>
    public var arrange: Bool
    public var suggestTopSurface: Bool
    /// How a 3MF file of the batch loads, and whether the user chose it in ProjectDropDialog.
    public var load: ModelLoad
    public var chosen: Bool
    /// StepMeshDialog's answers for the STEP files the batch loads now, by their place among its files.
    public var stepMeshes: LinkedHashMap<Int, StepMeshOptions>
    /// TextureImportDialog's answers for the files with textures the batch loads now, by their place among its files.
    public var textures: LinkedHashMap<Int, TextureImportChoice>
    /// The document the user picked and the name it goes by: a project opened
    /// from it is saved into it again, and a plate without a name takes the
    /// name of the first model file it loads (Plater::add_file).
    public var document: ExternalDocumentReference?
    public var displayName: String?
    /// LoadStrategy::Restore: the file is the project's backup, which loads
    /// under the name of [document] and stays unsaved.
    public var restore: Bool
    /// Plater::add_file() of model files (SingleOther, MultipleOther): an
    /// untitled project takes the name of the first file. A 3MF file loaded as
    /// geometry and files handed over (load_files() of file names) name nothing.
    public var namesProject: Bool
    /// Plater::load_project() of a file the user opened: the project before
    /// let it go, and the file takes the plate's place as a project or, as
    /// determine_load_type() chose, as geometry only.
    public var loadProject: Bool

    public init(
        rest: [ImportFiles] = [],
        loaded: LinkedHashSet<PlateInstanceId> = [],
        arrange: Bool = false,
        suggestTopSurface: Bool = false,
        load: ModelLoad = .geometry,
        chosen: Bool = false,
        stepMeshes: LinkedHashMap<Int, StepMeshOptions> = [:],
        textures: LinkedHashMap<Int, TextureImportChoice> = [:],
        document: ExternalDocumentReference? = nil,
        displayName: String? = nil,
        restore: Bool = false,
        namesProject: Bool = false,
        loadProject: Bool = false
    ) {
        self.rest = rest
        self.loaded = loaded
        self.arrange = arrange
        self.suggestTopSurface = suggestTopSurface
        self.load = load
        self.chosen = chosen
        self.stepMeshes = stepMeshes
        self.textures = textures
        self.document = document
        self.displayName = displayName
        self.restore = restore
        self.namesProject = namesProject
        self.loadProject = loadProject
    }
}

/// The project the plate is (Plater's project name and project filename): the
/// name the desktop app shows in its title, none while it is "Untitled", and
/// the document it was opened from or last saved to, which "Save Project"
/// writes again.
public struct PlateProject: Hashable, Sendable {
    public var name: String?
    public var document: ExternalDocumentReference?
    /// What the plate held when the project was last opened, saved or started.
    public var baseline: ProjectContent
    /// The presets and filament colours selected then (ProjectDirtyStateManager's
    /// initial presets); null until the project was first opened, saved or started.
    public var presets: SlicingProfileSelection?
    public var filamentColors: [String]
    /// The project's plate type then (curr_bed_type of the project config).
    public var bedType: String
    /// What the project opened from a file holds besides its objects (LoadedProject.info), which Save writes again.
    public var info: ScenePath?
    /// put_other_changes(): since the project was opened, saved or started,
    /// presets were selected or edited, filaments, their colours, the
    /// flushing volumes or the plate type changed, or the project's information
    /// (a file added, a cover chosen), which a save clears (clear_other_changes()).
    public var otherChanges: Bool
    /// The same since the last backup of the project (m_other_changes_backup), which the backup clears.
    public var otherChangesBackup: Bool

    public init(
        name: String? = nil,
        document: ExternalDocumentReference? = nil,
        baseline: ProjectContent = ProjectContent(),
        presets: SlicingProfileSelection? = nil,
        filamentColors: [String] = [],
        bedType: String = "",
        info: ScenePath? = nil,
        otherChanges: Bool = false,
        otherChangesBackup: Bool = false
    ) {
        self.name = name
        self.document = document
        self.baseline = baseline
        self.presets = presets
        self.filamentColors = filamentColors
        self.bedType = bedType
        self.info = info
        self.otherChanges = otherChanges
        self.otherChangesBackup = otherChangesBackup
    }
}

/// What a project holds of the plate: the objects as the undo stack keeps them,
/// and the plates with their settings and the codes on their layers.
public struct ProjectContent: Hashable, Sendable {
    public var objects: [PlateObject]
    public var plates: [PartPlate]

    public init(objects: [PlateObject] = [], plates: [PartPlate] = [PartPlate()]) {
        self.objects = objects
        self.plates = plates
    }
}

/// A question of New Project or Open Project that waits for the user, in the
/// order the desktop app asks them: whether the project is saved first
/// (Plater::close_with_confirm), where to when it has no document yet, and
/// what happens to the unsaved changes of the presets (UnsavedChangesDialog).
public enum ProjectPrompt: Hashable, Sendable {
    /// "The current project has unsaved changes, save it before continue?"
    case saveChanges

    /// EVT_RESTORE_PROJECT: "Previously unsaved items have been detected. Do you want to restore them?"
    case restoreBackup

    /// Save Project asks for a document, as its file dialog does.
    case saveAs

    case presetChanges(PresetChanges)

    /// The presets with unsaved changes, under [caption] (UnsavedChangesDialog's
    /// title, "caption: unsaved changes"; OrcaSlicer 2.5 shows none of the
    /// header its callers pass). The changes can move to a new project
    /// ([transfer], ActionButtons::KEEP), be saved ([save]), discarded, or the
    /// project stays as it is. [remember] offers "Remember my choice."
    /// (REMEMBER_CHOISE).
    public struct PresetChanges: Hashable, Sendable {
        public var caption: OrcaText
        public var presets: [DirtyPreset]
        public var transfer: Bool
        public var save: Bool
        public var remember: Bool

        public init(
            caption: OrcaText,
            presets: [DirtyPreset],
            transfer: Bool,
            save: Bool,
            remember: Bool = true
        ) {
            self.caption = caption
            self.presets = presets
            self.transfer = transfer
            self.save = save
            self.remember = remember
        }
    }
}

/// A question of "Reload from disk" (Plater::priv::reload_from_disk()) that
/// waits for the user.
public enum ReloadPrompt: Hashable, Sendable {
    case pickFile(PickFile)
    case replace(Replace)

    /// "Please select a file": the app can no longer read the file [name], and the user picks one.
    public struct PickFile: Hashable, Sendable {
        public var name: String

        public init(name: String) {
            self.name = name
        }
    }

    /// "Do you want to replace it?": the file picked for [name] has another name.
    public struct Replace: Hashable, Sendable {
        public var name: String

        public init(name: String) {
            self.name = name
        }
    }
}

/// What the user answered to [ProjectPrompt.PresetChanges], with the changes
/// whose box was left unticked (m_option_checks) by the kind of their preset
/// and the ids of [PresetChange].
public enum PresetChangesAnswer: Hashable, Sendable {
    case transfer(Transfer)

    /// Transfer: the ticked changes stay with the presets that come next (get_selected_options(type)).
    public struct Transfer: Hashable, Sendable {
        public var unticked: LinkedHashMap<PresetKind, [String]>

        public init(unticked: LinkedHashMap<PresetKind, [String]> = [:]) {
            self.unticked = unticked
        }
    }

    case discard

    case save(Save)

    /// Save: the presets that cannot be overwritten under the names given, the
    /// others under their own; the unticked changes go back to the saved values
    /// first (get_unselected_options(type)).
    public struct Save: Hashable, Sendable {
        public var names: LinkedHashMap<PresetKind, PresetSave>
        public var unticked: LinkedHashMap<PresetKind, [String]>

        public init(names: LinkedHashMap<PresetKind, PresetSave>, unticked: LinkedHashMap<PresetKind, [String]> = [:]) {
            self.names = names
            self.unticked = unticked
        }
    }
}

/// MenuFactory::append_submenu_add_handy_model(): the models OrcaSlicer ships
/// under resources/handy_models, with the files each loads, whether the plate
/// is arranged after them, and whether OrcaSlicer suggests settings for it.
public enum HandyModel: Hashable, Sendable, CaseIterable {
    case orcaCube
    case orcaslicedCombo
    case orcaToleranceTest
    case benchy
    case caliCat
    case autodeskFdmTest
    case voronCube
    case stanfordBunny
    case orcaStringHell

    /// OrcaSlicer's menu text, which its catalogue translates.
    public var label: String {
        switch self {
        case .orcaCube: "Orca Cube"
        case .orcaslicedCombo: "OrcaSliced Combo"
        case .orcaToleranceTest: "Orca Tolerance Test"
        case .benchy: "3DBenchy"
        case .caliCat: "Cali Cat"
        case .autodeskFdmTest: "Autodesk FDM Test"
        case .voronCube: "Voron Cube"
        case .stanfordBunny: "Stanford Bunny"
        case .orcaStringHell: "Orca String Hell"
        }
    }

    public var files: [String] {
        switch self {
        case .orcaCube: ["OrcaCube_v2.drc", "OrcaPlug_v2.drc"]
        case .orcaslicedCombo: ["OrcaSliced.3mf", "OrcaCube_v2.drc", "OrcaPlug_v2.drc"]
        case .orcaToleranceTest: ["OrcaToleranceTest.drc"]
        case .benchy: ["3DBenchy.drc"]
        case .caliCat: ["calicat.drc"]
        case .autodeskFdmTest: ["ksr_fdmtest_v4.drc"]
        case .voronCube: ["Voron_Design_Cube_v7.drc"]
        case .stanfordBunny: ["Stanford_Bunny.drc"]
        case .orcaStringHell: ["Orca_stringhell.drc"]
        }
    }

    public var arrangeAfterImport: Bool {
        switch self {
        case .orcaCube, .orcaslicedCombo: true
        default: false
        }
    }

    public var suggestsTopSurface: Bool {
        switch self {
        case .orcaStringHell: true
        default: false
        }
    }
}

/// The object menu's commands that change the meshes of an object (ObjectEdit in orca_engine_adapter.hpp).
public enum ObjectEdit: Hashable, Sendable, CaseIterable {
    /// Plater::priv::split_object()
    case splitToObjects

    /// ObjectList::split()
    case splitToParts

    /// ObjectList::fix_through_cgal()
    case fix

    /// Plater::convert_unit()
    case convertFromInches
    case restoreToInches
    case convertFromMeters
    case restoreToMeters

    /// ObjectList::smooth_mesh(): "Subdivision mesh"
    case smoothMesh

    /// ObjectList::boolean(): "Mesh boolean"
    case meshBoolean

    /// GLGizmoCut3D::perform_cut() with a plane ([ObjectCut]).
    case cut

    /// ObjectList::del_subobject_from_object() of the volume: the object keeps
    /// its other volumes, the first of them in its place.
    case deleteVolume

    /// ObjectList::merge(true) ("Assemble"): the selected objects become the parts of one.
    case assemble

    /// Plater::priv::split_object(obj_idx, false) of load_files(): the files
    /// loaded without Auto-Drop as one object become objects that keep their
    /// heights and do not drop.
    case splitToObjectsKeepingZ
}

/// The cut gizmo's plane and "After cut" of its window (GLGizmoCut3D; ObjectCut
/// in orca_engine_adapter.hpp): [plane] stands in world coordinates, its centre
/// and rotation, and its normal is the rotated Z axis, with the upper part on
/// that side.
public struct ObjectCut: Hashable, Sendable {
    /// The copy the plane cuts.
    public var instance: Int
    public var plane: Transform3
    public var keepUpper: Bool
    public var keepLower: Bool
    /// "Cut to parts": both halves stay one object, as its parts.
    public var keepAsParts: Bool
    public var placeOnCutUpper: Bool
    public var placeOnCutLower: Bool
    public var flipUpper: Bool
    public var flipLower: Bool
    /// The connectors the cut makes (ModelObject::cut_connectors).
    public var connectors: [CutConnector]
    /// m_snap_space_proportion and m_snap_bulge_proportion of the snaps.
    public var snapSpace: Double
    public var snapBulge: Double
    /// The name the connectors' volumes take, "<name>-<n>" (_u8L("Connector")).
    public var connectorName: String
    /// CutMode::cutTongueAndGroove: the plane carries [groove]; [radius] is m_radius, which sizes it.
    public var dovetail: Bool
    public var groove: CutGroove
    public var radius: Double
    /// The pieces a right click turned over (perform_by_contour()); null cuts the halves as they fall.
    public var parts: CutPartSelection?

    public init(
        instance: Int,
        plane: Transform3,
        keepUpper: Bool = true,
        keepLower: Bool = true,
        keepAsParts: Bool = false,
        placeOnCutUpper: Bool = true,
        placeOnCutLower: Bool = false,
        flipUpper: Bool = false,
        flipLower: Bool = false,
        connectors: [CutConnector] = [],
        snapSpace: Double = 0.3,
        snapBulge: Double = 0.15,
        connectorName: String = "Connector",
        dovetail: Bool = false,
        groove: CutGroove = CutGroove(),
        radius: Double = 0.0,
        parts: CutPartSelection? = nil
    ) {
        self.instance = instance
        self.plane = plane
        self.keepUpper = keepUpper
        self.keepLower = keepLower
        self.keepAsParts = keepAsParts
        self.placeOnCutUpper = placeOnCutUpper
        self.placeOnCutLower = placeOnCutLower
        self.flipUpper = flipUpper
        self.flipLower = flipLower
        self.connectors = connectors
        self.snapSpace = snapSpace
        self.snapBulge = snapBulge
        self.connectorName = connectorName
        self.dovetail = dovetail
        self.groove = groove
        self.radius = radius
        self.parts = parts
    }
}

/// GLGizmoCut3D::PartSelection as the gizmo keeps it: the object split into its
/// pieces by [plane] (which the plane may have been flipped from since), and
/// whether each piece goes to the upper part.
public struct CutPartSelection: Hashable, Sendable {
    public var plane: Transform3
    public var selected: [Bool]

    public init(plane: Transform3, selected: [Bool]) {
        self.plane = plane
        self.selected = selected
    }
}

/// Cut::Groove of the dovetail cut, in millimetres and radians, with how many
/// grooves there are and the gap between them (m_groove_count, m_groove_gap).
public struct CutGroove: Hashable, Sendable {
    public var depth: Double
    public var width: Double
    public var flapsAngle: Double
    public var angle: Double
    public var depthTolerance: Double
    public var widthTolerance: Double
    public var count: Int
    public var gap: Double

    public init(
        depth: Double = 0.0,
        width: Double = 0.0,
        flapsAngle: Double = 0.0,
        angle: Double = 0.0,
        depthTolerance: Double = 0.1,
        widthTolerance: Double = 0.1,
        count: Int = 1,
        gap: Double = 10.0
    ) {
        self.depth = depth
        self.width = width
        self.flapsAngle = flapsAngle
        self.angle = angle
        self.depthTolerance = depthTolerance
        self.widthTolerance = widthTolerance
        self.count = count
        self.gap = gap
    }

    /// Cut::calculate_groove_width(): how wide a groove stands out on a plane sized by [radius] (m_radius).
    public func outerWidth(_ radius: Double) -> Double {
        let flapWidth = abs(flapsAngle) < 1e-9 ? depth : depth / sin(flapsAngle)
        let totalFlapWidth = 2.0 * flapWidth * cos(flapsAngle)
        let slotNeckHalfWidth = 0.5 * width
        let slotMouthHalfWidth = 0.5 * (width + totalFlapWidth)
        let planeHalfHeight = 0.5 * (1.5 * (1.5 * radius))
        let flapTaperOffset = planeHalfHeight * tan(angle)
        return 2.0 * max(slotMouthHalfWidth + flapTaperOffset, slotNeckHalfWidth + flapTaperOffset)
    }

    /// Flattened as the engine reads it (CutGroove of orca_engine_adapter.hpp).
    public func values() -> [Double] { [depth, width, flapsAngle, angle, depthTolerance, widthTolerance, Double(count), gap] }

    public static func of(_ values: [Double]) -> CutGroove {
        if values.count < 8 {
            CutGroove()
        } else {
            CutGroove(
                depth: values[0],
                width: values[1],
                flapsAngle: values[2],
                angle: values[3],
                depthTolerance: values[4],
                widthTolerance: values[5],
                count: Int(values[6]),
                gap: values[7]
            )
        }
    }
}

/// CutConnectorType of Model.hpp.
public enum CutConnectorType: Hashable, Sendable, CaseIterable { case plug, dowel, snap }

/// CutConnectorStyle of Model.hpp.
public enum CutConnectorStyle: Hashable, Sendable, CaseIterable { case prism, frustum }

/// CutConnectorShape of Model.hpp.
public enum CutConnectorShape: Hashable, Sendable, CaseIterable { case triangle, square, hexagon, circle }

/// A connector of the cut (CutConnector of Model.hpp) where the gizmo placed
/// it on the plane, in world coordinates; [zAngle] is its turn about the
/// plane's normal, in radians.
public struct CutConnector: Hashable, Sendable {
    public var position: Vector3
    public var radius: Double
    public var height: Double
    public var radiusTolerance: Double
    public var heightTolerance: Double
    public var zAngle: Double
    public var type: CutConnectorType
    public var style: CutConnectorStyle
    public var shape: CutConnectorShape

    public init(
        position: Vector3,
        radius: Double,
        height: Double,
        radiusTolerance: Double,
        heightTolerance: Double,
        zAngle: Double,
        type: CutConnectorType,
        style: CutConnectorStyle,
        shape: CutConnectorShape
    ) {
        self.position = position
        self.radius = radius
        self.height = height
        self.radiusTolerance = radiusTolerance
        self.heightTolerance = heightTolerance
        self.zAngle = zAngle
        self.type = type
        self.style = style
        self.shape = shape
    }
}

extension Array where Element == CutConnector {
    /// The connectors flattened as the engine reads them: eight values each (CutConnectorData).
    public func connectorValues() -> [Double] {
        flatMap { [$0.position.x, $0.position.y, $0.position.z, $0.radius, $0.height, $0.radiusTolerance, $0.heightTolerance, $0.zAngle] }
    }

    /// ... and their type, style and shape, three each.
    public func connectorKinds() -> [Int] { flatMap { [$0.type.ordinal, $0.style.ordinal, $0.shape.ordinal] } }
}

/// The connectors [connectorValues] and [connectorKinds] flattened.
public func cutConnectors(_ values: [Double], _ kinds: [Int]) -> [CutConnector] {
    (0..<min(values.count / 8, kinds.count / 3)).map { index in
        let value = index * 8
        let kind = index * 3
        return CutConnector(
            position: Vector3(x: values[value], y: values[value + 1], z: values[value + 2]),
            radius: values[value + 3],
            height: values[value + 4],
            radiusTolerance: values[value + 5],
            heightTolerance: values[value + 6],
            zAngle: values[value + 7],
            type: CutConnectorType.allCases[kinds[kind]],
            style: CutConnectorStyle.allCases[kinds[kind + 1]],
            shape: CutConnectorShape.allCases[kinds[kind + 2]]
        )
    }
}

/// What Plater::priv::load_files()'s ProgressDialog shows: how far the load got,
/// in percent, and the file it reads ("Loading file: %s").
public struct LoadProgress: Hashable, Sendable {
    public var percent: Int
    public var file: String

    public init(percent: Int, file: String) {
        self.percent = percent
        self.file = file
    }
}

/// Everything the app knows about the plate being prepared and sliced.
public struct PlateState: Hashable, Sendable {
    public var engine: EngineState
    /// The presets OrcaSlicer's sidebar offers and the selected ones; null until the engine reported them.
    @Boxed public var presets: Presets?
    /// A preset choice or the Setup Wizard's result is being applied.
    public var changingPresets: Bool
    /// OrcaSlicer's settings tabs for the selected presets, by the preset they edit.
    public var settingsTabs: LinkedHashMap<PresetKind, SettingsTabState>
    /// How many times PhysicalPrinterDialog saved the printer's host, which the
    /// Device tab loads its page again after (Sidebar::update_all_preset_comboboxes()).
    public var connectionSaves: Int
    /// The plate is the one the app drew last, not one this engine described.
    public var plateFromCache: Bool
    /// A preset choice that waits for what happens to the unsaved changes of the edited preset.
    @Boxed public var presetChange: PendingPresetChange?
    /// The plate of the selected printer; null until the engine described it.
    @Boxed public var plate: PlateDescription?
    public var importing: Bool
    /// The ProgressDialog of the load_files() that runs; null while none does or it asks something.
    public var loadProgress: LoadProgress?
    /// The object menu is changing the meshes of an object (ObjectEdit).
    public var editing: Bool
    /// A question OrcaSlicer asked while it changed the plate; the change goes on once it is answered.
    @Boxed public var plateQuestion: PendingPlateQuestion?
    /// ProjectDropDialog: the 3MF file the user picked for a plate that has
    /// objects, which waits to be opened as a project or for its geometry only.
    public var projectDrop: ModelPath?
    /// The document of that file, which a project opened from it is saved into.
    @Boxed public var projectDropBatch: ImportBatch
    /// EVT_OPEN_PLATESETTINGSDIALOG with "only_layer_sequence": "Customize" of
    /// a filament sequence in the plate's tab opens PlateSettingsDialog for the
    /// current plate with the sequences alone, until it closes.
    public var layerSequencePrompt: Bool
    /// GLGizmosManager::get_current_type() != Undefined: a tool of the 3D view is open.
    public var gizmoOpen: Bool
    /// The object list's "Cut connectors" item selected for the copy: the
    /// connectors of its object are the selection (Selection::Volume of them
    /// all), while the copy stays selected alone with no part.
    public var selectedConnectors: PlateInstanceId?
    /// NotificationManager's UpdatedItemsInfo of the last load: how many
    /// objects were loaded as parts of a cut object (0 hides it), and the loads
    /// that told of them, each of which shows it anew.
    public var cutPartsLoaded: Int
    public var cutPartsLoads: Int
    /// GLGizmoMeshBoolean's state while it is open (on_save()), which every
    /// snapshot taken meanwhile keeps; null while it is closed.
    public var meshBooleanTool: MeshBooleanPicks?
    /// Undo and Redo so far: each one opens again the tools its snapshot had
    /// open (GLGizmosManager::load()), the mesh boolean with its picks.
    public var gizmoRestores: Int
    /// StepMeshDialog, which a load or a replacement of a STEP file waits for.
    public var stepMesh: StepMeshQuestion?
    /// TextureImportDialog, which a load of a file with a texture or colours waits for.
    @Boxed public var textureImport: TextureImportDialogState?
    /// The folder an OBJ file's MTL files and textures are in, which a load waits for the user to grant.
    public var objFolder: ObjFolderQuestion?
    /// The project the plate is: its name and the document it is saved into.
    @Boxed public var project: PlateProject
    /// A question of New Project or Open Project that waits for the user.
    public var projectPrompt: ProjectPrompt?
    /// A question of "Reload from disk" that waits for the user.
    public var reloadPrompt: ReloadPrompt?
    /// Message boxes OrcaSlicer showed while it changed the plate, which the user dismisses in turn.
    public var plateNotices: [SettingsDialog]
    /// NotificationManager::push_exporting_finished_notification(): the name of
    /// the file the last export of G-code or of a sliced plate wrote, until the
    /// notification closes.
    public var exportFinished: String?
    /// GLGizmoSimplify::add_simplify_suggestion_notification(): the objects
    /// loads brought whose only volume has a million triangles or more, each
    /// advised to be simplified until its notification closes or the Simplify
    /// gizmo opens on it.
    public var simplifySuggestions: [ScenePath]
    /// PresetUpdater's waiting updates, with their notification
    /// (PresetUpdateAvailable) and dialog (MsgUpdateConfig); null for none.
    public var profileUpdates: ProfileUpdatesNotice?
    /// PresetUpdateFinished: the configuration packages a forced update
    /// installed, each until its notification closes.
    public var profileUpdatesInstalled: [ProfileUpdate]
    /// is_flush_config_modified(): the project's flushing volumes are not the
    /// ones OrcaSlicer would work out on its own, which the sidebar's flushing
    /// button marks (Sidebar::set_flushing_volume_warning()).
    public var flushVolumesModified: Bool
    /// The objects on the plate, in the order they were added, as OrcaSlicer's object list shows them.
    public var objects: [PlateObject]
    /// The copies the user picked (GLCanvas3D's Selection); empty when none is.
    public var selectedInstances: LinkedHashSet<PlateInstanceId>
    /// The part of an object the list has selected, whose own settings the tab
    /// then edits; null while the selection is the object itself.
    public var selectedPart: ObjectPartId?
    /// The volumes of the object of [selectedPart] the list holds selected
    /// with it (ObjectList's Ctrl-click on volume rows, Selection::MultipleVolume
    /// or MultipleModifier), [selectedPart] among them; they count only while
    /// [selectedPart] is one of them ([selectedParts]).
    public var selectedPartGroup: Set<ObjectPartId>
    /// The height range the list has selected, whose own settings the tab edits.
    public var selectedRange: LayerRangeId?
    /// The height ranges of the object of [selectedRange] the list holds
    /// selected with it (a Ctrl-click on range rows, smLayer), [selectedRange]
    /// among them; they count only while [selectedRange] is one of them
    /// ([selectedRanges]).
    public var selectedRangeGroup: Set<LayerRangeId>
    /// The plates of the project in their order (PartPlateList). The entry of
    /// the current one holds what it held when another was current: its
    /// settings, layer codes and G-code are the fields of the plate below, and
    /// partPlates() gives every plate as it is now.
    public var plates: [PartPlate]
    /// PartPlateList::m_current_plate: the plate the view works on, which is judged, arranged and sliced.
    public var currentPlate: Int
    /// The plate the engine was told of last; the plate is busy until the engine knows the current one.
    public var enginePlate: EnginePlate
    /// The settings of the current plate itself (PartPlate::config).
    public var plateSettings: ModelSettings
    /// The wipe tower of the plate; null until the engine described it, and not shown when the plate prints with one filament.
    public var wipeTower: WipeTower?
    /// The tower as the engine last described it, shown or not, for what the
    /// object menu's Flush Options go by: the filaments printed on the plate and
    /// the options of the process preset.
    public var flushing: WipeTower
    /// GLVolumeCollection::get_selection_support_normal_z(): the canvas's
    /// "Overhangs" tint the faces whose world normal points further down;
    /// null until the engine worked it out from the edited presets.
    public var overhangNormalZ: Float?
    /// GLCanvas3D::CenterOfMass::model_markers() of every object, by its mesh,
    /// in its own coordinates: what the canvas's center of mass markers weigh,
    /// worked out while "Center of mass" is on; empty otherwise.
    public var objectMasses: LinkedHashMap<ScenePath, ObjectMass>
    /// The plate applied to its print and validated after its last change
    /// (Plater::priv::update_background_process()); null while there is
    /// nothing to validate or the engine has not answered.
    @Boxed public var validation: PlateValidation?
    /// Plater::config_change_notification(): the settings changed with the
    /// plate printing by object, and the advice to arrange it shows until it
    /// is closed or the settings change to print by layer (BBLSeqPrintInfo).
    public var seqPrintInfo: Bool
    /// The arrange options (GLCanvas3D::ArrangeSettings), which every
    /// arrangement of the plate takes while the process prints by layer; and
    /// by object ([arrangeSettingsSeqPrint], m_arrange_settings_fff_seq_print).
    /// currentArrangeSettings is the one in use.
    public var arrangeSettings: ArrangeSettings
    public var arrangeSettingsSeqPrint: ArrangeSettings
    /// What Copy and Cut took (Selection::Clipboard); null while nothing was copied.
    @Boxed public var clipboard: PlateClipboard?
    /// The height ranges Copy took in the object list (ObjectList's clipboard); null while it holds none.
    public var listClipboard: ListClipboard?
    /// GLCanvas3D::m_sidebar_field of the selected height range: the field of
    /// it that has the focus, whose plane the 3D view draws solid.
    public var layerRangeEditor: LayerRangeEditor
    /// What "Copy Process Settings" took (ObjectList's clipboard); null while nothing was copied.
    public var settingsClipboard: SettingsClipboard?
    /// The volume the Simplify gizmo is open on (GLGizmoSimplify::m_volume); null while it is closed.
    public var simplifyTarget: ObjectPartId?
    /// The 3D view's variable layer height is on (GLCanvas3D::LayersEditing::m_enabled):
    /// the selected object's layer heights are edited on the bar.
    public var layerEditing: Bool
    /// What the object list asks of the canvas's text or SVG tool; null for nothing.
    public var embossRequest: EmbossRequest?
    /// The object list's paint column (ObjectList::list_manipulation()): the
    /// painting tool of that kind opens on the selected object, or closes
    /// while it is open; null for nothing.
    public var paintingRequest: PaintKind?
    /// How many times a row of the object list was activated
    /// (wxEVT_DATAVIEW_ITEM_ACTIVATED), each of which frames the selection in
    /// the 3D view (GLCanvas3D::zoom_to_selection()).
    public var zoomToSelection: Int
    /// How many times the menus' "Edit Process Settings" switched the settings
    /// to the objects' (ParamsPanel::switch_to_object(true)), each of which
    /// blinks the arrow at the switch.
    public var objectProcessHints: Int
    /// The codes the preview's layer slider put on the layers of the current plate (Model::plates_custom_gcodes), by height.
    public var layerGcodes: [LayerGcode]
    /// Model::calib_pa_pattern: the PA pattern the Calibration menu set up,
    /// whose G-code the slice of every plate generates for the handles on it
    /// (Plater::_calib_pa_pattern_gen_gcode); null without one. A new or
    /// opened project leaves it.
    @Boxed public var paPattern: CalibrationParams?
    /// IMSlider::SetTicksValues()'s last_spiral_vase_status: whether the last
    /// print the slider took was a spiral vase; a change clears its codes.
    public var sliderSpiralVase: Bool
    /// The states of the plate Undo and Redo return to (Plater's UndoRedo::Stack).
    @Boxed public var history: PlateHistory
    /// How many times Plater::priv::reset() started the project afresh (New
    /// Project, Open Project), which the canvases' own state follows, such as
    /// the assembly view's explosion ratio.
    public var projectResets: Int
    /// Which settings the app shows: the presets, or the ones of an object (ParamsPanel's Global and Objects).
    public var settingsScope: SettingsScope
    public var slicing: PlateSlicing?
    /// How many slices went through, which SlicingProgressNotification's
    /// completed state ("Slice ok.") follows.
    public var slicesCompleted: Int
    /// How many slices were cancelled, which its cancelled state ("Slicing Canceled") follows.
    public var slicesCancelled: Int
    /// What the slice button slices, as its drop-down chose (MainFrame::m_slice_select).
    public var sliceMode: SliceMode
    /// "Slice all" goes through the plates (Plater::priv::m_slice_all): it
    /// alone selects and slices them until it is done.
    public var slicingAll: Bool
    /// The preview's plate bar shows the statistics of all plates instead of
    /// the current plate (GLCanvas3D's all plates stats item is selected).
    public var allPlatesStats: Bool
    /// The G-code of the current plate.
    @Boxed public var result: PlateSliceResult?
    public var problem: PlateProblem?
    /// The preview-only mode of a G-code file or a .gcode.3mf the plate shows; null for a project of the user's.
    public var previewOnly: PreviewOnly?
    /// ArrangeJob, OrientJob or FillBedJob while it runs: what its progress
    /// notification shows (NotificationProgressIndicator); null while none runs.
    public var plateJob: PlateJobProgress?
    /// NotificationType::ArrangeOngoing, "Arranging...": the number of the job
    /// whose arrangement pushed it (ArrangeJob::prepare()), until the
    /// arrangement finishes (finalize()) or it is closed or its time is up;
    /// null while none shows.
    public var arrangeOngoing: Int64?
    /// ArrangeJob::check_unprintable()'s warnings (BBLPlateInfo): the objects
    /// without area the last arrangement left out, until each is closed or the
    /// next arrangement or orientation starts (bbl_close_plateinfo_notification()).
    public var zeroSizeObjects: [String]

    public init(
        engine: EngineState = EngineState(),
        presets: Presets? = nil,
        changingPresets: Bool = false,
        settingsTabs: LinkedHashMap<PresetKind, SettingsTabState> = LinkedHashMap(uniqueKeysWithValues: PresetKind.allCases.map { ($0, SettingsTabState(kind: $0)) }),
        connectionSaves: Int = 0,
        plateFromCache: Bool = false,
        presetChange: PendingPresetChange? = nil,
        plate: PlateDescription? = nil,
        importing: Bool = false,
        loadProgress: LoadProgress? = nil,
        editing: Bool = false,
        plateQuestion: PendingPlateQuestion? = nil,
        projectDrop: ModelPath? = nil,
        projectDropBatch: ImportBatch = ImportBatch(),
        layerSequencePrompt: Bool = false,
        gizmoOpen: Bool = false,
        selectedConnectors: PlateInstanceId? = nil,
        cutPartsLoaded: Int = 0,
        cutPartsLoads: Int = 0,
        meshBooleanTool: MeshBooleanPicks? = nil,
        gizmoRestores: Int = 0,
        stepMesh: StepMeshQuestion? = nil,
        textureImport: TextureImportDialogState? = nil,
        objFolder: ObjFolderQuestion? = nil,
        project: PlateProject = PlateProject(),
        projectPrompt: ProjectPrompt? = nil,
        reloadPrompt: ReloadPrompt? = nil,
        plateNotices: [SettingsDialog] = [],
        exportFinished: String? = nil,
        simplifySuggestions: [ScenePath] = [],
        profileUpdates: ProfileUpdatesNotice? = nil,
        profileUpdatesInstalled: [ProfileUpdate] = [],
        flushVolumesModified: Bool = false,
        objects: [PlateObject] = [],
        selectedInstances: LinkedHashSet<PlateInstanceId> = [],
        selectedPart: ObjectPartId? = nil,
        selectedPartGroup: Set<ObjectPartId> = [],
        selectedRange: LayerRangeId? = nil,
        selectedRangeGroup: Set<LayerRangeId> = [],
        plates: [PartPlate] = [PartPlate()],
        currentPlate: Int = 0,
        enginePlate: EnginePlate = EnginePlate(),
        plateSettings: ModelSettings = ModelSettings(),
        wipeTower: WipeTower? = nil,
        flushing: WipeTower = WipeTower(),
        overhangNormalZ: Float? = nil,
        objectMasses: LinkedHashMap<ScenePath, ObjectMass> = [:],
        validation: PlateValidation? = nil,
        seqPrintInfo: Bool = false,
        arrangeSettings: ArrangeSettings = ArrangeSettings(),
        arrangeSettingsSeqPrint: ArrangeSettings = ArrangeSettings(),
        clipboard: PlateClipboard? = nil,
        listClipboard: ListClipboard? = nil,
        layerRangeEditor: LayerRangeEditor = .layerHeight,
        settingsClipboard: SettingsClipboard? = nil,
        simplifyTarget: ObjectPartId? = nil,
        layerEditing: Bool = false,
        embossRequest: EmbossRequest? = nil,
        paintingRequest: PaintKind? = nil,
        zoomToSelection: Int = 0,
        objectProcessHints: Int = 0,
        layerGcodes: [LayerGcode] = [],
        paPattern: CalibrationParams? = nil,
        sliderSpiralVase: Bool = false,
        history: PlateHistory = PlateHistory(),
        projectResets: Int = 0,
        settingsScope: SettingsScope = .global,
        slicing: PlateSlicing? = nil,
        slicesCompleted: Int = 0,
        slicesCancelled: Int = 0,
        sliceMode: SliceMode = .plate,
        slicingAll: Bool = false,
        allPlatesStats: Bool = false,
        result: PlateSliceResult? = nil,
        problem: PlateProblem? = nil,
        previewOnly: PreviewOnly? = nil,
        plateJob: PlateJobProgress? = nil,
        arrangeOngoing: Int64? = nil,
        zeroSizeObjects: [String] = []
    ) {
        self.engine = engine
        self.presets = presets
        self.changingPresets = changingPresets
        self.settingsTabs = settingsTabs
        self.connectionSaves = connectionSaves
        self.plateFromCache = plateFromCache
        self.presetChange = presetChange
        self.plate = plate
        self.importing = importing
        self.loadProgress = loadProgress
        self.editing = editing
        self.plateQuestion = plateQuestion
        self.projectDrop = projectDrop
        self.projectDropBatch = projectDropBatch
        self.layerSequencePrompt = layerSequencePrompt
        self.gizmoOpen = gizmoOpen
        self.selectedConnectors = selectedConnectors
        self.cutPartsLoaded = cutPartsLoaded
        self.cutPartsLoads = cutPartsLoads
        self.meshBooleanTool = meshBooleanTool
        self.gizmoRestores = gizmoRestores
        self.stepMesh = stepMesh
        self.textureImport = textureImport
        self.objFolder = objFolder
        self.project = project
        self.projectPrompt = projectPrompt
        self.reloadPrompt = reloadPrompt
        self.plateNotices = plateNotices
        self.exportFinished = exportFinished
        self.simplifySuggestions = simplifySuggestions
        self.profileUpdates = profileUpdates
        self.profileUpdatesInstalled = profileUpdatesInstalled
        self.flushVolumesModified = flushVolumesModified
        self.objects = objects
        self.selectedInstances = selectedInstances
        self.selectedPart = selectedPart
        self.selectedPartGroup = selectedPartGroup
        self.selectedRange = selectedRange
        self.selectedRangeGroup = selectedRangeGroup
        self.plates = plates
        self.currentPlate = currentPlate
        self.enginePlate = enginePlate
        self.plateSettings = plateSettings
        self.wipeTower = wipeTower
        self.flushing = flushing
        self.overhangNormalZ = overhangNormalZ
        self.objectMasses = objectMasses
        self.validation = validation
        self.seqPrintInfo = seqPrintInfo
        self.arrangeSettings = arrangeSettings
        self.arrangeSettingsSeqPrint = arrangeSettingsSeqPrint
        self.clipboard = clipboard
        self.listClipboard = listClipboard
        self.layerRangeEditor = layerRangeEditor
        self.settingsClipboard = settingsClipboard
        self.simplifyTarget = simplifyTarget
        self.layerEditing = layerEditing
        self.embossRequest = embossRequest
        self.paintingRequest = paintingRequest
        self.zoomToSelection = zoomToSelection
        self.objectProcessHints = objectProcessHints
        self.layerGcodes = layerGcodes
        self.paPattern = paPattern
        self.sliderSpiralVase = sliderSpiralVase
        self.history = history
        self.projectResets = projectResets
        self.settingsScope = settingsScope
        self.slicing = slicing
        self.slicesCompleted = slicesCompleted
        self.slicesCancelled = slicesCancelled
        self.sliceMode = sliceMode
        self.slicingAll = slicingAll
        self.allPlatesStats = allPlatesStats
        self.result = result
        self.problem = problem
        self.previewOnly = previewOnly
        self.plateJob = plateJob
        self.arrangeOngoing = arrangeOngoing
        self.zeroSizeObjects = zeroSizeObjects
    }

    /// The objects the plate has selected a copy of, in its order.
    public func selectedObjects() -> [PlateObject] {
        let meshes = Set(selectedInstances.map { $0.mesh })
        return objects.filter { meshes.contains($0.mesh) }
    }

    /// The one copy the plate has selected; null when none or several are, as
    /// the manipulation tools work on a single copy.
    public var selectedInstance: PlateInstanceId? { selectedInstances.count == 1 ? selectedInstances.first : nil }

    /// The object of that copy; null when none or several are selected.
    public var selected: PlateObject? { selectedInstance.flatMap { id in objects.first(where: { $0.mesh == id.mesh }) } }

    /// The object the selected part belongs to, and the part itself.
    public var selectedPartOwner: PlateObject? { selectedPart.flatMap { id in objects.first(where: { $0.mesh == id.mesh }) } }

    public var selectedObjectPart: ObjectPart? { selectedPart.flatMap { id in selectedPartOwner?.volumeAt(id.index) } }

    /// The selected volumes of one object, by their place in it: those of
    /// [selectedPartGroup] while [selectedPart] is one of them, or
    /// [selectedPart] alone.
    public func selectedParts() -> [ObjectPartId] {
        guard let part = selectedPart else { return [] }
        if !selectedPartGroup.contains(part) { return [part] }
        guard let owner = selectedPartOwner else { return [part] }
        return selectedPartGroup.filter { $0.mesh == part.mesh && owner.volumeAt($0.index) != nil }.stableSorted(by: { $0.index })
    }

    /// Selection::is_multiple_volume() or is_multiple_modifier(): several volumes of one object are selected.
    public var selectsSeveralParts: Bool { selectedParts().count > 1 }

    /// The object the selected height range belongs to, and the range itself.
    public var selectedRangeOwner: PlateObject? { selectedRange.flatMap { id in objects.first(where: { $0.mesh == id.mesh }) } }

    public var selectedLayerRange: LayerRange? {
        selectedRange.flatMap { id -> LayerRange? in
            guard let ranges = selectedRangeOwner?.layerRanges else { return nil }
            return ranges.indices.contains(id.index) ? ranges[id.index] : nil
        }
    }

    /// The selected height ranges of one object, by their place in it: those of
    /// [selectedRangeGroup] while [selectedRange] is one of them, or
    /// [selectedRange] alone.
    public func selectedRanges() -> [LayerRangeId] {
        guard let range = selectedRange else { return [] }
        if !selectedRangeGroup.contains(range) { return [range] }
        guard let count = selectedRangeOwner?.layerRanges.count else { return [range] }
        return selectedRangeGroup.filter { $0.mesh == range.mesh && $0.index < count }.stableSorted(by: { $0.index })
    }

    /// The copy the tools work on; null when none or several are selected.
    public var selectedCopy: PlateInstance? {
        selectedInstance.flatMap { id -> PlateInstance? in
            guard let instances = selected?.instances else { return nil }
            return instances.indices.contains(id.instance) ? instances[id.instance] : nil
        }
    }

    /// The selected presets the plate is prepared and sliced with; null until a printer is set up.
    public var profiles: SlicingProfileSelection? {
        guard let presets, !presets.setupRequired else { return nil }
        return presets.selection
    }

    public var busy: Bool {
        importing || editing || slicing != nil || changingPresets || enginePlate != EnginePlate(index: currentPlate, count: plates.count)
    }

    /// Plater::can_undo() and can_redo(): a state to go to, no change of the
    /// plate running, and no tool open that keeps a state of its own.

    /// The "Cut connectors" item is the selection (selectedConnectors), which another selection ends.
    public var connectorsSelected: Bool {
        guard let selectedConnectors else { return false }
        return selectedPart == nil && selectedRange == nil && selectedInstances == [selectedConnectors]
    }

    public var canUndo: Bool { !history.undo.isEmpty && idle }
    public var canRedo: Bool { !history.redo.isEmpty && idle }

    private var idle: Bool { !busy && !objects.contains(where: { $0.placing }) && history.beforeTool == nil }

    /// GLCanvas3D::reload_scene() enables slicing when an object is inside the
    /// build volume and none lies across its boundary; objects entirely off the
    /// plate are not printed. Every placement must be settled, and "Slice all"
    /// slices the plates itself while it runs.
    public var canSlice: Bool { !slicingAll && plateSliceable }

    /// The current plate can be sliced ([canSlice]), whoever slices it.
    public var plateSliceable: Bool {
        engine.availability == .ready && profiles != nil && !busy &&
            // ModelInstance::is_printable(): inside the build volume and printed.
            copies().contains(where: { $0.inspection.fit == .inside && $0.printable }) &&
            !copies().contains(where: { $0.placing || $0.inspection.fit == .partlyOutside }) &&
            // PartPlate::can_slice(): not while the print's validation fails (m_apply_invalid).
            validation?.error == nil
    }

    /// MainFrame::get_enable_slice_status() of "Slice all": always, while
    /// nothing is being sliced and no G-code file is shown on its own.
    public var canSliceAll: Bool {
        engine.availability == .ready && profiles != nil && !busy && !slicingAll &&
            !objects.contains(where: { $0.placing }) && previewOnly == nil
    }

    /// MainFrame::get_enable_slice_status(): the slice button slices the plate
    /// when it can and its G-code no longer applies, or all plates.
    public var sliceEnabled: Bool {
        switch sliceMode {
        case .plate: canSlice && !gcodeApplies
        case .all: canSliceAll
        }
    }

    /// PartPlate::is_slice_result_valid(): the plate's G-code still is what it prints.
    ///
    /// iOS: a layer's command changed since makes it apply no longer, as Orca's does; Android asks
    /// for a result alone, and a new pause never gets into the G-code (docs/android-bugs.md, 13).
    public var gcodeApplies: Bool {
        guard let result else { return false }
        return result.layerGcodes == layerGcodes
    }

    /// Every copy on the plate, in the plate's order.
    public func copies() -> [PlateInstance] { objects.flatMap { $0.instances } }

    /// What the project holds of the plate now, settled as the undo stack keeps
    /// it. How a copy fits judges it against the current plate
    /// (update_print_volume_state), which selecting another plate changes and
    /// the project does not keep.
    public func projectContent() -> ProjectContent {
        ProjectContent(
            objects: objects.map { plateObject in
                plateObject.withInstances(
                    plateObject.instances.map { instance in
                        var settled = instance
                        settled.placing = false
                        settled.inspection.fit = .inside
                        return settled
                    }
                )
            },
            plates: partPlates().map { PartPlate(name: $0.name, locked: $0.locked, settings: $0.settings, layerGcodes: $0.layerGcodes) }
        )
    }

    /// Plater::up_to_date(): a plate without objects, or one that has not
    /// changed since the project was opened, saved or started, needs no save.
    public var projectUpToDate: Bool { objects.isEmpty || projectContent() == project.baseline && !project.otherChanges }

    /// ProjectDirtyStateManager::is_dirty(), the star of the desktop title: the
    /// plate changed; the project config did (the filament colours, the plate
    /// type); other presets are selected, which a project counts only once it
    /// has a file (update_from_presets()); or a preset changed since the
    /// project was saved or started (GUI_App::has_unsaved_preset_changes()).
    public var projectDirty: Bool {
        projectContent() != project.baseline ||
            (project.presets != nil && ((presets?.filamentColors ?? []) != project.filamentColors || (presets?.bedType ?? "") != project.bedType)) ||
            (project.presets != nil && project.document != nil && profiles != project.presets) ||
            settingsTabs.values.contains(where: { $0.settings?.savedDirty == true })
    }
}

extension PlateState {
    /// GLCanvas3D::get_arrange_settings(): the arrange options for the process preset's print sequence.
    public var currentArrangeSettings: ArrangeSettings { presets?.sequentialPrint == true ? arrangeSettingsSeqPrint : arrangeSettings }

    /// The plate with [settings] as the arrange options in use.
    public func withArrangeSettings(_ settings: ArrangeSettings) -> PlateState {
        var state = self
        if presets?.sequentialPrint == true { state.arrangeSettingsSeqPrint = settings } else { state.arrangeSettings = settings }
        return state
    }
}

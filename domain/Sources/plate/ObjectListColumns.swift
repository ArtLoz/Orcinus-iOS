// Port of :domain plate/ObjectListColumns.kt of the Android version.

import CoreModel
import Foundation
import StorageAPI
import Synchronization

/// ObjectList::update_info_items(): the columns of an object's row that tell of
/// its paint and of its sinking (colSupportPaint, colColorPaint, colSinking),
/// and the click on the sinking one (ObjectList::list_manipulation()).
public final class ObjectListColumnsUseCase: Sendable {
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let placePlateObject: PlacePlateObjectUseCase

    // The kinds every painting read so far holds, by the painting: the engine
    // writes a painting anew to a file of its own, so a file never changes.
    // Java's LinkedHashMap in access order, which forgets its eldest entry
    // beyond CACHED_PAINTINGS: a read moves the entry last.
    private let kinds = Mutex(LinkedHashMap<String, Set<PaintKind>>())

    public init(sceneFiles: SceneFiles, repository: PlateRepository, placePlateObject: PlacePlateObjectUseCase) {
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.placePlateObject = placePlateObject
    }

    /// The kinds of paint on the volumes of each object ([paintingsOf]), by its
    /// mesh: support painting is ModelVolume::supported_facets of any of them,
    /// colour painting mmu_segmentation_facets.
    public func paintedKinds(_ paintings: LinkedHashMap<ScenePath, [PaintedFacets]>) async -> LinkedHashMap<ScenePath, Set<PaintKind>> {
        paintings.mapValues { volumes in Set(volumes.filter { !$0.isEmpty }.flatMap { kindsOf($0) }) }
    }

    private func kindsOf(_ painting: PaintedFacets) -> Set<PaintKind> {
        let cached = kinds.withLock { kinds -> Set<PaintKind>? in
            guard let hit = kinds.removeValue(forKey: painting.value) else { return nil }
            kinds[painting.value] = hit
            return hit
        }
        if let cached { return cached }
        let read: Set<PaintKind>
        if let file = painting.file {
            guard let reader = sceneFiles.openPainting(path: file) else { return [] }
            defer { try? reader.close() }
            read = Domain.paintedKinds(reader)
        } else {
            read = Domain.paintedKinds(painting.value)
        }
        kinds.withLock { kinds in
            kinds.removeValue(forKey: painting.value)
            kinds[painting.value] = read
            if kinds.count > Self.cachedPaintings, let eldest = kinds.elements.first?.key { kinds.removeValue(forKey: eldest) }
        }
        return read
    }

    /// colSinking's click: "Shift objects to bed", ModelObject::ensure_on_bed()
    /// of the object, which the app does copy by copy; a copy that does not
    /// drop by itself stays where it is.
    public func shiftToBed(_ mesh: ScenePath) {
        var target: PlateObject?
        repository.update { state in
            target = state.busy ? nil : state.objects.withMesh(mesh)
            if target != nil { state = state.recorded() }
        }
        target?.instances.enumerated().forEach { index, copy in
            placePlateObject(PlateInstanceId(mesh: mesh, instance: index), copy.inspection.placement, .ensureOnBed, record: false)
        }
    }

    private static let cachedPaintings = 256
}

/// The paintings of every volume of each object (ModelObject::volumes), by its mesh.
public func paintingsOf(_ objects: [PlateObject]) -> LinkedHashMap<ScenePath, [PaintedFacets]> {
    LinkedHashMap(objects.map { plateObject in (plateObject.mesh, [plateObject.painted] + plateObject.parts.map(\.painted)) })
}

extension PlateObject {
    /// GLCanvas3D::is_object_sinking(): a copy of the object reaches below the bed,
    /// as GLVolume::is_sinking() and is_below_printbed() find a model part of it
    /// whose box starts below SINKING_Z_THRESHOLD.
    public var isSinking: Bool {
        instances.contains { copy in copy.inspection.boxCenter.z - copy.inspection.dimensions.heightMillimeters / 2 < -sinkingZThreshold }
    }
}

/// SINKING_Z_THRESHOLD of libslic3r, as a distance below the bed.
private let sinkingZThreshold = 0.001

/// The kinds of paint a volume's painting holds, read as split_painting() of
/// the engine's painting.cpp reads it: "<kind>=<facets>" of each kind it
/// holds, joined with ';', the facets in hexadecimal; a painting without a name
/// is colour, as the app kept paintings before it painted anything else. The
/// facets themselves are passed over, which a painting of megabytes takes a
/// read of.
// Java's Reader is the FileHandle SceneFiles.openPainting() gives, whose
// ASCII bytes are the painting's characters; a read that fails ends it.
func paintedKinds(_ painting: FileHandle) -> Set<PaintKind> {
    paintedKinds {
        guard let bytes = try? painting.read(upToCount: buffer), !bytes.isEmpty else { return nil }
        return bytes.map { UInt16($0) }
    }
}

/// paintedKinds() of a painting the plate holds itself, which Kotlin reads through a StringReader.
func paintedKinds(_ painting: String) -> Set<PaintKind> {
    var rest: [UInt16]? = Array(painting.utf16)
    return paintedKinds {
        defer { rest = nil }
        return rest.flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// The reading of both: `read` gives the characters that follow, nil at the end, as Reader.read() gives -1.
private func paintedKinds(reading read: () -> [UInt16]?) -> Set<PaintKind> {
    var found = Set<PaintKind>()
    var name = [UInt16]()
    // At the start and after each ';' the kind's name runs up to its '='.
    var naming = true
    var named = false
    var empty = true
    while true {
        guard let chars = read() else { break }
        for char in chars {
            empty = false
            if char == semicolon {
                naming = true
                name.removeAll(keepingCapacity: true)
            } else if naming && char == equals {
                named = true
                naming = false
                if let kind = paintKindNames[String(decoding: name, as: UTF16.self)] { found.insert(kind) }
            } else if naming && name.count <= longestName {
                name.append(char)
            }
        }
    }
    return !named && !empty ? [.color] : found
}

private let semicolon = UInt16(UInt8(ascii: ";"))
private let equals = UInt16(UInt8(ascii: "="))

/// KIND_NAMES of painting.cpp: the name each kind's facets go by.
private let paintKindNames: LinkedHashMap<String, PaintKind> = ([
    "supports": .supports,
    "seam": .seam,
    "color": .color,
    "fuzzy_skin": .fuzzySkin,
] as LinkedHashMap<String, PaintKind>).merging(LinkedHashMap((0..<8).map { slot in ("texture_\(slot)", PaintKind.textureDisplacement) }))

private let longestName = paintKindNames.keys.map(\.utf16.count).max()!

private let buffer = 64 * 1024

/// What the object list asks of the 3D view, which takes it there: a painting
/// tool opened or closed from the paint columns, and the selection framed
/// when a row is activated.
public final class CanvasRequestsUseCase: Sendable {
    private let repository: PlateRepository

    public init(repository: PlateRepository) {
        self.repository = repository
    }

    /// colSupportPaint's and colColorPaint's click: the row's object is
    /// selected, as the click selects the row, and the painting tool of [kind]
    /// opens on it, or closes while it is open (GLGizmosManager::open_gizmo()
    /// and reset_all_states()).
    public func paint(_ mesh: ScenePath, _ kind: PaintKind) {
        repository.update { state in
            if state.objects.withMesh(mesh) == nil { return }
            state.selectedInstances = [PlateInstanceId(mesh: mesh)]
            state.selectedPart = nil
            state.selectedPartGroup = []
            state.selectedRange = nil
            state.selectedConnectors = nil
            state.paintingRequest = kind
        }
    }

    /// The canvas took the painting request.
    public func paintingTaken() {
        repository.update { state in
            if state.paintingRequest == nil { return }
            state.paintingRequest = nil
        }
    }

    /// wxEVT_DATAVIEW_ITEM_ACTIVATED of an object's, a volume's or a copy's row: GLCanvas3D::zoom_to_selection().
    public func zoomToSelection() {
        repository.update { $0.zoomToSelection += 1 }
    }
}

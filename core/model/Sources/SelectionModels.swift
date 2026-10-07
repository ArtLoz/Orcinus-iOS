// Port of :core:model SelectionModels.kt of the Android version.

extension PlateState {
    /// The objects the selection holds, in the plate's order.
    public func selectedObjectMeshes() -> [ScenePath] {
        let meshes = Set(selectedInstances.map { $0.mesh })
        return objects.map { $0.mesh }.filter { meshes.contains($0) }
    }

    /// The copies the selection holds, object by object in the plate's order: the
    /// copies picked one by one, or every copy of an object picked whole
    /// (Selection::add_object()), which the selection holds as all its copies or as
    /// its first copy alone, the copy its row in the list stands for.
    public func selectedCopies() -> [PlateInstanceId] {
        selectedObjectMeshes().flatMap { mesh -> [PlateInstanceId] in
            let count = objects.first(where: { $0.mesh == mesh })?.instances.count ?? 0
            let picked = selectedInstances.filter { $0.mesh == mesh && $0.instance < count }.map { $0.instance }.sorted()
            return (selectsWhole(mesh) ? Array(0..<count) : picked).map { PlateInstanceId(mesh: mesh, instance: $0) }
        }
    }

    /// The object with the [mesh] file is picked whole: every copy of it, or its first copy alone.
    public func selectsWhole(_ mesh: ScenePath) -> Bool {
        guard let count = objects.first(where: { $0.mesh == mesh })?.instances.count else { return false }
        let picked = Set(selectedInstances.filter { $0.mesh == mesh && $0.instance < count }.map { $0.instance })
        return picked.count == count || picked == [0]
    }

    /// Selection::is_mixed() of several objects: some of them have only some of
    /// their copies picked, which the multi-selection menu moves and deletes copy by copy.
    public func selectsMixed() -> Bool {
        let meshes = selectedObjectMeshes()
        return meshes.count > 1 && meshes.contains { !selectsWhole($0) }
    }
}

/// The box around some copies (Selection::get_bounding_box()), in millimetres.
public struct SelectionBox: Hashable, Sendable {
    public var minX: Double
    public var maxX: Double
    public var minY: Double
    public var maxY: Double
    public var minZ: Double

    public init(minX: Double, maxX: Double, minY: Double, maxY: Double, minZ: Double) {
        self.minX = minX
        self.maxX = maxX
        self.minY = minY
        self.maxY = maxY
        self.minZ = minZ
    }

    public var centerX: Double { (minX + maxX) / 2 }
    public var centerY: Double { (minY + maxY) / 2 }

    /// The box around [copies]; null for none.
    public static func of(_ copies: [PlateInstance]) -> SelectionBox? {
        let boxes = copies.map { $0.inspection }
        if boxes.isEmpty { return nil }
        return SelectionBox(
            minX: boxes.map { $0.boxCenter.x - $0.dimensions.widthMillimeters / 2 }.min()!,
            maxX: boxes.map { $0.boxCenter.x + $0.dimensions.widthMillimeters / 2 }.max()!,
            minY: boxes.map { $0.boxCenter.y - $0.dimensions.depthMillimeters / 2 }.min()!,
            maxY: boxes.map { $0.boxCenter.y + $0.dimensions.depthMillimeters / 2 }.max()!,
            minZ: boxes.map { $0.boxCenter.z - $0.dimensions.heightMillimeters / 2 }.min()!
        )
    }
}

extension PlateState {
    /// The box around the selected copies (Selection::get_bounding_box()); null for an empty selection.
    public func selectionBox() -> SelectionBox? {
        SelectionBox.of(
            selectedCopies().compactMap { id -> PlateInstance? in
                guard let instances = objects.first(where: { $0.mesh == id.mesh })?.instances else { return nil }
                return instances.indices.contains(id.instance) ? instances[id.instance] : nil
            }
        )
    }

    /// PartPlate::get_center_origin() of the current plate; null before the plate is described.
    public func plateCenter() -> Point2? {
        guard let area = plate?.geometry.printableArea, !area.isEmpty else { return nil }
        let origin = plateOrigin
        return Point2(
            x: origin.x + (area.map { $0.x }.min()! + area.map { $0.x }.max()!) / 2,
            y: origin.y + (area.map { $0.y }.min()! + area.map { $0.y }.max()!) / 2
        )
    }
}

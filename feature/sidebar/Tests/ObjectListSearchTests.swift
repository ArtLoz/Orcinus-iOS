// Port of :feature:sidebar ObjectListSearchTest.kt of the Android version.

import CoreModel
@testable import FeatureSidebar
import Testing

@Suite struct ObjectListSearchTests {
    @Test func aRowIsNamedAfterTheRowsItHangsUnderAPlateByItsOwnName() {
        #expect(
            ObjectListSearch.names(Self.tree).map(\.name) == [
                "Plate 1",
                "Plate 1:Cube",
                "Plate 1:Cube:Cube",
                "Plate 1:Cube:Cylinder",
                "Plate 1:Cube:Layers",
                "Plate 1:Cube:Layers:Range 0.00-2.00 (mm)",
                "Plate 1:Cube:Instances",
                "Plate 1:Cube:Instances:Instance 1",
                "Plate 1:Cube:Instances:Instance 2",
                "Outside",
                "Outside:Cone",
            ]
        )
    }

    @Test func noTextFindsEveryRowUnmarked() {
        let names = ObjectListSearch.names(Self.tree)
        let found = ObjectListSearch.search(names, "")

        #expect(found.map(\.name) == names.map(\.name))
        #expect(found.map(\.row) == Array(names.indices))
        #expect(found.allSatisfy { $0.matches.isEmpty })
    }

    @Test func theTextIsFoundWhateverItsCaseEveryPlaceItStandsInMarked() throws {
        let found = ObjectListSearch.search(ObjectListSearch.names(Self.tree), "cUbE")

        #expect(found.map(\.row) == [1, 2, 3, 4, 5, 6, 7, 8])
        let part = try #require(found.first { $0.name == "Plate 1:Cube:Cube" })
        #expect(part.target == .part(ObjectListTarget.Part(id: ObjectPartId(mesh: Self.mesh, index: 0))))
        #expect(part.matches == [8...11, 13...16])
        #expect(try #require(found.first { $0.name == "Plate 1:Cube:Cylinder" }).matches == [8...11])
    }

    @Test func thePlacesTheTextStandsInFollowOneAnotherWithoutOverlapping() throws {
        let found = ObjectListSearch.search([ObjectListName(target: .outside, name: "aaa")], "aa")

        #expect(try #require(single(found)).matches == [0...1])
    }

    @Test func aRowTheTextIsNotInIsNotFound() {
        #expect(ObjectListSearch.search(ObjectListSearch.names(Self.tree), "sphere").isEmpty)
    }

    /// Kotlin's single(): the one element, nil for none or several.
    private func single<T>(_ list: [T]) -> T? {
        list.count == 1 ? list[0] : nil
    }

    private static let mesh = ScenePath("scene/cube.stl")

    private static let tree = [
        ObjectListNode(
            target: .plate(ObjectListTarget.Plate(index: 0)),
            name: "Plate 1",
            children: [
                ObjectListNode(
                    target: .object(ObjectListTarget.Object(copy: PlateInstanceId(mesh: mesh))),
                    name: "Cube",
                    children: [
                        ObjectListNode(target: .part(ObjectListTarget.Part(id: ObjectPartId(mesh: mesh, index: 0))), name: "Cube"),
                        ObjectListNode(target: .part(ObjectListTarget.Part(id: ObjectPartId(mesh: mesh, index: 1))), name: "Cylinder"),
                        ObjectListNode(
                            target: .layers(ObjectListTarget.Layers(mesh: mesh)),
                            name: "Layers",
                            children: [ObjectListNode(target: .range(ObjectListTarget.Range(id: LayerRangeId(mesh: mesh, index: 0))), name: "Range 0.00-2.00 (mm)")]
                        ),
                        ObjectListNode(
                            target: .instances(ObjectListTarget.Instances(mesh: mesh)),
                            name: "Instances",
                            children: [
                                ObjectListNode(target: .copy(ObjectListTarget.Copy(id: PlateInstanceId(mesh: mesh, instance: 0))), name: "Instance 1"),
                                ObjectListNode(target: .copy(ObjectListTarget.Copy(id: PlateInstanceId(mesh: mesh, instance: 1))), name: "Instance 2"),
                            ]
                        ),
                    ]
                ),
            ]
        ),
        ObjectListNode(
            target: .outside,
            name: "Outside",
            children: [ObjectListNode(target: .object(ObjectListTarget.Object(copy: PlateInstanceId(mesh: ScenePath("scene/cone.stl")))), name: "Cone")]
        ),
    ]
}

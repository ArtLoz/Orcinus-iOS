// Port of :domain plate/ObjectListTest.kt of the Android version.

import CoreConcurrency
import CoreModel
@testable import Domain
import Testing

@Suite struct ObjectListTests {
    @Test func aVolumePickedAmongObjectsIsRefusedAndTheObjectsStaySelected() throws {
        let repository = FakeRepository(PlateState(objects: [Self.cube, Self.other], selectedInstances: [PlateInstanceId(mesh: Self.cube.mesh)]))

        PickListItemUseCase(repository: repository).part(ObjectPartId(mesh: Self.cube.mesh, index: 1))

        let state = repository.state.value
        #expect(state.selectedInstances == [PlateInstanceId(mesh: Self.cube.mesh)])
        #expect(state.selectedPart == nil)
        let notice = try #require(single(state.plateNotices))
        #expect(notice.id == "selection_conflicts")
        #expect(notice.text.last?.msgid == "If the first selected item is an object, the second should also be an object.")
    }

    @Test func volumesOfOneObjectArePickedTogetherAndOneOfAnotherObjectIsRefused() throws {
        let repository = FakeRepository(PlateState(objects: [Self.cube, Self.other]))
        let pick = PickListItemUseCase(repository: repository)

        pick.part(ObjectPartId(mesh: Self.cube.mesh, index: 1))
        pick.part(ObjectPartId(mesh: Self.cube.mesh, index: 0))
        pick.part(ObjectPartId(mesh: Self.other.mesh, index: 1))

        let state = repository.state.value
        #expect(state.selectedParts() == [ObjectPartId(mesh: Self.cube.mesh, index: 0), ObjectPartId(mesh: Self.cube.mesh, index: 1)])
        let notice = try #require(single(state.plateNotices))
        #expect(notice.text.last?.msgid == "If the first selected item is a part, the second should be a part in the same object.")
    }

    @Test func anObjectPickedAmongVolumesLeavesThemAndACopyIsRefused() {
        let repository = FakeRepository(PlateState(objects: [Self.cube, Self.other]))
        let pick = PickListItemUseCase(repository: repository)
        pick.part(ObjectPartId(mesh: Self.cube.mesh, index: 1))

        pick.copy(PlateInstanceId(mesh: Self.other.mesh), copyRow: false)
        #expect(repository.state.value.selectedParts() == [ObjectPartId(mesh: Self.cube.mesh, index: 1)])
        #expect(repository.state.value.plateNotices.isEmpty)

        pick.copy(PlateInstanceId(mesh: Self.other.mesh), copyRow: true)
        #expect(repository.state.value.selectedParts() == [ObjectPartId(mesh: Self.cube.mesh, index: 1)])
        #expect(repository.state.value.plateNotices.count == 1)
    }

    @Test func copiesJoinTheSelectionAndLeaveIt() {
        let repository = FakeRepository(PlateState(objects: [Self.cube, Self.other]))
        let pick = PickListItemUseCase(repository: repository)

        pick.copy(PlateInstanceId(mesh: Self.cube.mesh), copyRow: false)
        pick.copy(PlateInstanceId(mesh: Self.other.mesh), copyRow: false)
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: Self.cube.mesh), PlateInstanceId(mesh: Self.other.mesh)])

        pick.copy(PlateInstanceId(mesh: Self.cube.mesh), copyRow: false)
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: Self.other.mesh)])
    }

    @Test func rangesOfOneObjectArePickedCopiedAndDeletedTogether() {
        let repository = FakeRepository(PlateState(objects: [Self.cube, Self.other]))
        let pick = PickListItemUseCase(repository: repository)

        pick.range(LayerRangeId(mesh: Self.cube.mesh, index: 0))
        pick.range(LayerRangeId(mesh: Self.cube.mesh, index: 2))
        pick.range(LayerRangeId(mesh: Self.other.mesh, index: 0))
        pick.part(ObjectPartId(mesh: Self.cube.mesh, index: 0))

        #expect(repository.state.value.selectedRanges() == [LayerRangeId(mesh: Self.cube.mesh, index: 0), LayerRangeId(mesh: Self.cube.mesh, index: 2)])
        #expect(repository.state.value.plateNotices.count == 2)

        CopyLayerRangesUseCase(repository: repository).selected()
        #expect(repository.state.value.listClipboard?.ranges == [Self.ranges[0], Self.ranges[2]])

        RemoveLayerRangeUseCase(repository: repository).selected()
        let state = repository.state.value
        #expect(state.objects.first?.layerRanges == [Self.ranges[1]])
        #expect(state.history.undo.count == 1)
        #expect(state.selectedRanges().isEmpty)
    }

    @Test func aRangePickedAloneAgainLeavesTheOnesPickedWithIt() {
        let repository = FakeRepository(PlateState(objects: [Self.cube]))
        let pick = PickListItemUseCase(repository: repository)
        pick.range(LayerRangeId(mesh: Self.cube.mesh, index: 0))
        pick.range(LayerRangeId(mesh: Self.cube.mesh, index: 1))

        SelectLayerRangeUseCase(repository: repository)(LayerRangeId(mesh: Self.cube.mesh, index: 1))

        #expect(repository.state.value.selectedRanges() == [LayerRangeId(mesh: Self.cube.mesh, index: 1)])
    }

    @Test func theLayersRowDeletesEveryRangeOfItsObjectAsOneStep() throws {
        let repository = FakeRepository(PlateState(objects: [Self.cube]))

        RemoveLayerRangeUseCase(repository: repository).all(Self.cube.mesh)

        let state = repository.state.value
        let cube = try #require(single(state.objects))
        #expect(cube.layerRanges.isEmpty)
        #expect(state.history.undo.count == 1)
    }

    @Test func aPaintingNamesTheKindsItHoldsAndOneWithoutNamesIsColour() {
        // Kotlin reads a StringReader; the port reads such a painting as a String.
        #expect(paintedKinds("supports=0a0b;color=00ff") == [.supports, .color])
        #expect(paintedKinds("seam=01;fuzzy_skin=02") == [.seam, .fuzzySkin])
        #expect(paintedKinds("0a0b0c") == [.color])
        #expect(paintedKinds("").isEmpty)
    }

    @Test func anObjectSinksWhileACopyReachesBelowTheBed() {
        #expect(!Self.cube.isSinking)
        var inspection = Self.inspection
        inspection.boxCenter = Vector3(x: 40.0, y: 0.0, z: 5.0)
        let sunk = Self.cube.withInstanceAt(1, inspection)
        #expect(sunk.isSinking)
    }

    @Test func editProcessSettingsSwitchesToTheObjectsBlinksTheArrowAndTellsOfItUntilTurnedOff() throws {
        let repository = FakeRepository(PlateState())

        SetSettingsScopeUseCase(repository: repository, objectProcessTipsOff: { false }).objectProcess()
        let state = repository.state.value
        #expect(state.settingsScope == .object)
        #expect(state.objectProcessHints == 1)
        let tip = try #require(single(state.plateNotices))
        #expect(tip.id == AppConfigKeys.doNotShowObjectProcessTips)

        SetSettingsScopeUseCase(repository: repository, objectProcessTipsOff: { true }).objectProcess()
        #expect(repository.state.value.objectProcessHints == 2)
        #expect(repository.state.value.plateNotices.count == 1)
    }

    @Test func thePlateMenusTextMakesAnObjectOfItsOwnWithNothingSelected() {
        let repository = FakeRepository(PlateState(objects: [Self.cube], selectedInstances: [PlateInstanceId(mesh: Self.cube.mesh)]))

        RequestEmbossUseCase(repository: repository).addObject(.text)

        let state = repository.state.value
        #expect(state.embossRequest == .add(EmbossRequest.Add(kind: .text, mesh: nil, type: .part)))
        #expect(state.selectedInstances.isEmpty)
    }

    @Test func aPaintColumnSelectsItsObjectAndAsksTheCanvasForTheTool() {
        let repository = FakeRepository(PlateState(objects: [Self.cube, Self.other], selectedInstances: [PlateInstanceId(mesh: Self.other.mesh)]))
        let requests = CanvasRequestsUseCase(repository: repository)

        requests.paint(Self.cube.mesh, .supports)
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: Self.cube.mesh)])
        #expect(repository.state.value.paintingRequest == .supports)

        requests.paintingTaken()
        #expect(repository.state.value.paintingRequest == nil)
    }

    private final class FakeRepository: PlateRepository, @unchecked Sendable {
        let state: StateFlow<PlateState>

        init(_ initial: PlateState) {
            state = StateFlow(initial)
        }

        func update(_ transform: (inout PlateState) -> Void) {
            state.update(transform)
        }
    }

    /// Kotlin's single(): the only element; nil, which `try #require` fails on, for none or several.
    private func single<Element>(_ elements: [Element]) -> Element? { elements.count == 1 ? elements[0] : nil }

    // The companion object.

    private static let identity = Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 })
    private static let inspection = ModelInspection(
        facetCount: 12,
        dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
        boxCenter: Vector3(x: 0.0, y: 0.0, z: 10.0),
        mesh: ScenePath("/scene/objects/cube.mesh"),
        placement: identity,
        fit: .inside,
        boundingSphere: BoundingSphere(center: Vector3(x: 0.0, y: 0.0, z: 10.0), radius: 17.32),
        rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
        unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
    )
    private static let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: identity)
    private static let ranges = [LayerRange(bottom: 0.0, top: 2.0), LayerRange(bottom: 2.0, top: 4.0), LayerRange(bottom: 4.0, top: 6.0)]
    private static let cube = PlateObject.calibrationCube(
        PlateObject.CalibrationCube(
            instances: [
                PlateInstance(inspection: inspection),
                PlateInstance(inspection: copy(inspection) { $0.boxCenter = Vector3(x: 40.0, y: 0.0, z: 10.0) }),
            ],
            parts: [part],
            layerRanges: ranges
        )
    )
    private static let other = PlateObject.calibrationCube(
        PlateObject.CalibrationCube(
            instances: [PlateInstance(inspection: copy(inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })],
            parts: [copy(part) { $0.mesh = ScenePath("/scene/objects/other-part.mesh") }],
            layerRanges: ranges
        )
    )

    /// Kotlin's `copy(…)`: the value with `change` made to it.
    private static func copy<Value>(_ value: Value, _ change: (inout Value) -> Void) -> Value {
        var copy = value
        change(&copy)
        return copy
    }
}

// The companion object's extension.
private extension PlateObject {
    func withInstanceAt(_ index: Int, _ inspection: ModelInspection) -> PlateObject {
        switch self {
        case .calibrationCube(var cube):
            cube.instances = cube.instances.enumerated().map { at, copy in
                var placed = copy
                if at == index { placed.inspection = inspection }
                return placed
            }
            return .calibrationCube(cube)
        case .importedModel(var model):
            model.instances = model.instances.enumerated().map { at, copy in
                var placed = copy
                if at == index { placed.inspection = inspection }
                return placed
            }
            return .importedModel(model)
        }
    }
}

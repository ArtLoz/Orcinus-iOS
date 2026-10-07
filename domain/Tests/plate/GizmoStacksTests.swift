// Port of :domain plate/GizmoStacksTest.kt of the Android version.

import CoreConcurrency
import CoreModel
@testable import Domain
import SlicingAPI
import Testing

/// The undo stacks of the tools: the brim ears tool's own stack
/// (enter_gizmos_stack()), the steps of the measuring and assembly tools made
/// one (reduce_noisy_snapshots()), and check_gizmos_closed_except().
@Suite struct GizmoStacksTests {
    @Test func theBrimEarsToolUndoesOnAStackOfItsOwnAndLeavesItsEarsAsOneStep() throws {
        let repository = FakeRepository(PlateState(objects: [Self.cube]).recorded())
        let mainUndo = repository.state.value.history.undo
        let tool = EditBrimEarsUseCase(editor: Self.noEditor, repository: repository)

        tool.enter()
        tool.commit(Self.cube.mesh, [Self.ear])
        tool.commit(Self.cube.mesh, [Self.ear, Self.otherEar])

        let inside = repository.state.value.history
        #expect(inside.undo.count == 2)
        // assertSame: the snapshots are values, so the main stack is the same one as an equal list.
        #expect(inside.main?.undo == mainUndo)
        let beforeTool = try #require(inside.main?.beforeTool)
        let entered = try #require(single(beforeTool.objects))
        #expect(entered.brimPoints == [])

        tool.leave()

        let left = repository.state.value
        #expect(left.history.main == nil)
        #expect(left.history.undo.count == mainUndo.count + 1)
        let step = try #require(left.history.undo.last)
        let stepped = try #require(single(step.objects))
        #expect(stepped.brimPoints == [])
        #expect(step.gizmoAction)
        let edited = try #require(single(left.objects))
        #expect(edited.brimPoints == [Self.ear, Self.otherEar])
    }

    @Test func aBrimEarsSessionThatLeavesTheEarsAsTheyWereAddsNoStep() {
        let repository = FakeRepository(PlateState(objects: [Self.cube]))
        let tool = EditBrimEarsUseCase(editor: Self.noEditor, repository: repository)

        tool.enter()
        tool.commit(Self.cube.mesh, [Self.ear])
        tool.commit(Self.cube.mesh, [])
        tool.leave()

        #expect(repository.state.value.history == PlateHistory())
    }

    @Test func theMeasuringToolsStepsInARowSinceItOpenedAreOneFromBeforeTheFirst() throws {
        let before = PlateState(objects: [Self.cube]).snapshot()
        let entered = copy(before) { $0.currentPlate = 0 }
        let first = copy(before) { $0.gizmoAction = true }
        let second = copy(before) {
            $0.gizmoAction = true
            $0.selectedInstances = [PlateInstanceId(mesh: Self.cube.mesh)]
        }
        let action = copy(before) { $0.selectedPart = ObjectPartId(mesh: Self.cube.mesh, index: 0) }
        let third = copy(before) {
            $0.gizmoAction = true
            $0.selectedPart = ObjectPartId(mesh: Self.cube.mesh, index: 0)
        }
        let history = PlateHistory(undo: [entered, first, second, action, third], redo: [before])

        let reduced = history.reducedNoisySnapshots(entered)

        try #require(reduced.undo == [entered, first, action, third])
        // assertSame: a snapshot is a value, the same one as an equal one.
        #expect(reduced.undo[1] == first)
        #expect(reduced.redo.isEmpty)
        // The stack undone past where the tool was entered keeps what it has.
        // Kotlin's entered here, before.copy(currentPlate = 0, gizmoAction = true),
        // is on no stack by identity (===) while equal to first; a snapshot is a
        // value in the port, found by equality, so the one on no stack stands on
        // another plate. assertSame: the history is a value, kept as an equal one.
        #expect(
            history.reducedNoisySnapshots(
                copy(before) {
                    $0.currentPlate = 1
                    $0.gizmoAction = true
                }
            ) == history
        )
        #expect(PlateHistory(undo: [first, second]).reducedNoisySnapshots(nil).undo == [first])
    }

    @Test func simplifyAndReplacingAVolumeWaitForTheToolsToCloseSimplifyOpeningAgainOnItsOwn() throws {
        let repository = FakeRepository(PlateState(gizmoOpen: true, objects: [Self.cube]))
        let simplify = OpenSimplifyUseCase(repository: repository)

        simplify.ofObject(PlateInstanceId(mesh: Self.cube.mesh), wholeObject: false)

        #expect(repository.state.value.simplifyTarget == nil)
        let notice = try #require(single(repository.state.value.plateNotices))
        #expect(notice.id == "gizmos_open")
        #expect(!repository.gizmosClosed())
        #expect(repository.state.value.plateNotices.last?.id == "close_gizmos")

        // The gizmo itself is the tool open: it closes and opens again on the selection.
        repository.update {
            $0.simplifyTarget = ObjectPartId(mesh: Self.cube.mesh, index: 0)
            $0.plateNotices = []
        }
        simplify.ofVolume(ObjectPartId(mesh: Self.cube.mesh, index: 0))

        #expect(repository.state.value.simplifyTarget == ObjectPartId(mesh: Self.cube.mesh, index: 0))
        #expect(repository.state.value.plateNotices.isEmpty)

        repository.update { $0.gizmoOpen = false }
        #expect(repository.gizmosClosed())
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

    /// The tool's engine, which the stacks do not call.
    private final class NoEditor: BrimEarsEditor, @unchecked Sendable {
        func beginBrimEars(plate: [PlacedModel], index: Int, instance: Int, profiles: SlicingProfileSelection) async -> BrimEarsOutcome {
            .failure(BrimEarsOutcome.Failure(message: "No engine"))
        }

        func hitBrimEars(origin: Vector3, direction: Vector3, clipping: ClippingPlane?) async -> BrimEarHit? { nil }

        func generateBrimEars(points: [BrimPoint], maxAngle: Double, detectionRadius: Double, headDiameter: Double) async -> [BrimPoint] { points }

        func checkBrimEars(points: [BrimPoint]) async -> [Int] { [] }

        func endBrimEars() async {}
    }

    /// Kotlin's single(): the only element; nil, which `try #require` fails on, for none or several.
    private func single<Element>(_ elements: [Element]) -> Element? { elements.count == 1 ? elements[0] : nil }

    /// Kotlin's `copy(…)`: the value with `change` made to it.
    private func copy<Value>(_ value: Value, _ change: (inout Value) -> Void) -> Value {
        var copy = value
        change(&copy)
        return copy
    }

    // The companion object.

    private static let inspection = ModelInspection(
        facetCount: 12,
        dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
        boxCenter: Vector3(x: 0.0, y: 0.0, z: 10.0),
        mesh: ScenePath("/scene/objects/cube.mesh"),
        placement: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }),
        fit: .inside,
        boundingSphere: BoundingSphere(center: Vector3(x: 0.0, y: 0.0, z: 10.0), radius: 17.32),
        rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
        unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
    )
    private static let cube = PlateObject.calibrationCube(PlateObject.CalibrationCube(instances: [PlateInstance(inspection: inspection)]))
    private static let ear = BrimPoint(position: Vector3(x: 10.0, y: 0.0, z: 0.0), radius: 4.0)
    private static let otherEar = BrimPoint(position: Vector3(x: -10.0, y: 0.0, z: 0.0), radius: 4.0)

    /// The tool's engine, which the stacks do not call.
    private static let noEditor = NoEditor()
}

// Port of :domain PlateUseCasesTest.kt of the Android version: its tests 62
// to 99, from "Assemble of the selected objects puts one object at the end of
// the plate…" to "the undo stack lets its oldest snapshots go…". Tests 100
// to 123 are in PlateUseCasesTests+Part2b.swift.

import CoreConcurrency
import CoreModel
@testable import Domain
import SlicingAPI
import StorageAPI
import Testing

extension PlateUseCasesTests {
    @Test func assembleOfTheSelectedObjectsPutsOneObjectAtTheEndOfThePlateInTheirPlaceAsOneStep() async throws {
        let other = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })])
        let third = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/third.mesh") })])
        let selected: LinkedHashSet<PlateInstanceId> = [PlateInstanceId(mesh: Self.cube.mesh, instance: 0), PlateInstanceId(mesh: third.mesh, instance: 0)]
        let repository = FakeRepository(copy(readyState(Self.cube, other, third)) { $0.selectedInstances = selected })
        let inspector = FakeInspector()
        inspector.editOutcome = { _ in .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [], appended: true)) }

        EditPlateObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope).selected(.assemble)

        let state = repository.state.value
        #expect(try single(inspector.edits) == FakeInspector.Edit(index: -1, edit: .assemble, volume: nil, answers: [:]))
        #expect(inspector.editedObjects == [0, 2])
        let assembly = try single(Self.loaded.instances).inspection.mesh
        #expect(state.objects.map(\.mesh) == [other.mesh, assembly])
        #expect(state.selectedInstances == [PlateInstanceId(mesh: assembly)])
        #expect(try single(state.history.undo).objects == [Self.cube, other, third])
    }

    @Test func theCutGizmoCutsTheObjectWithItsPlaneAndTheHalvesJoinTheEndOfThePlate() async throws {
        let upper = copy(Self.loaded) { loaded in
            loaded.instances = [PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/cut-0.mesh") })]
        }
        let lower = copy(Self.loaded) { loaded in
            loaded.instances = [PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/cut-1.mesh") })]
        }
        let other = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })])
        let repository = FakeRepository(readyState(Self.cube, other))
        let inspector = FakeInspector()
        inspector.editOutcome = { _ in .success(ModelLoadOutcome.Success(objects: [upper, lower], notices: [], appended: true)) }
        let cut = ObjectCut(instance: 0, plane: Transform3.identity, keepLower: false, placeOnCutUpper: false, flipUpper: true)

        EditPlateObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope).cut(Self.cube.mesh, cut)

        let state = repository.state.value
        #expect(try single(inspector.edits) == FakeInspector.Edit(index: 0, edit: .cut, volume: nil, answers: [:], cut: cut))
        #expect(try state.objects.map(\.mesh) == [other.mesh, single(upper.instances).inspection.mesh, single(lower.instances).inspection.mesh])
        // Plater::apply_cut_object_to_model() selects the new objects; "Cut by Plane" is one step of Undo.
        #expect(state.selectedInstances == LinkedHashSet(state.objects.dropFirst(1).map { PlateInstanceId(mesh: $0.mesh) }))
        #expect(try single(state.history.undo).objects == [Self.cube, other])
    }

    @Test func objectsAnEditLoadsAnewJoinTheEndOfThePlateAndTheEditedOneLeavesIt() async throws {
        let first = copy(Self.loaded) { loaded in
            loaded.instances = [PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/split-0.mesh") })]
        }
        let second = copy(Self.loaded) { loaded in
            loaded.instances = [PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/split-1.mesh") })]
        }
        let other = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })])
        let repository = FakeRepository(readyState(Self.cube, other))
        let inspector = FakeInspector()
        inspector.editOutcome = { answers in
            if answers.keys.contains("split_auto_drop") {
                .success(ModelLoadOutcome.Success(objects: [first, second], notices: [], appended: true))
            } else {
                .question(ModelLoadOutcome.Question(question: Self.copy(Self.question) { $0.id = "split_auto_drop" }, notices: []))
            }
        }

        do {
            let edit = EditPlateObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)
            edit(Self.cube.mesh, .splitToObjects)
            let asked = repository.state.value
            #expect(asked.busy)
            #expect(asked.plateQuestion?.request == .edit(PlateRequest.Edit(mesh: Self.cube.mesh, edit: .splitToObjects)))

            AnswerPlateQuestionUseCase(
                repository: repository,
                addModelToPlate: addModel(repository, .failure(ModelImportOutcome.Failure(code: .emptyFile, message: "")), inspector, FakeSceneFiles()),
                editPlateObject: edit,
                settingsTabs: settingsTabs(repository),
                deletePlateObject: DeletePlateObjectUseCase(repository: repository),
                copyToClipboard: CopyToClipboardUseCase(
                    inspector: inspector,
                    sceneFiles: FakeSceneFiles(),
                    repository: repository,
                    removeObjectPart: RemoveObjectPartUseCase(repository: repository),
                    editPlateObject: EditPlateObjectUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope),
                    applicationScope: scope
                ),
                invalidateCutInfo: InvalidateCutInfoUseCase(repository: repository),
                cutConnectors: CutConnectorsUseCase(repository: repository, invalidateCutInfo: InvalidateCutInfoUseCase(repository: repository))
            )(false)
        }

        let state = repository.state.value
        #expect(inspector.edits.last?.answers == ["split_auto_drop": false])
        #expect(!state.busy)
        #expect(state.plateQuestion == nil)
        #expect(try state.objects.map(\.mesh) == [other.mesh, single(first.instances).inspection.mesh, single(second.instances).inspection.mesh])
        #expect(state.selectedInstances.count == 2)
    }

    @Test func anEditThatChangesNothingLeavesThePlateAndSaysWhy() async {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        inspector.editOutcome = { _ in .success(ModelLoadOutcome.Success(objects: [], notices: [Self.notice])) }

        EditPlateObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(Self.cube.mesh, .splitToObjects)

        let state = repository.state.value
        #expect(!state.editing)
        #expect(state.objects == [Self.cube])
        #expect(state.plateNotices == [Self.notice])
    }

    @Test func aClonePastesNewObjectsAfterThePlatesSelectsTheLastPasteAndArrangesThePlate() async throws {
        let settings = ArrangeSettings(distance: 4.0)
        // Self.copy: the local copy below hides the suite's.
        let repository = FakeRepository(Self.copy(readyState(Self.cube)) { $0.arrangeSettings = settings })
        let inspector = FakeInspector()

        ClonePlateObjectsUseCase(
            inspector: inspector,
            sceneFiles: FakeSceneFiles(),
            repository: repository,
            placePlateObjects: placePlateObjects(inspector, repository),
            applicationScope: scope
        )([PlateInstanceId(mesh: Self.cube.mesh)], 2, true)

        let copy = try single(inspector.copies)
        #expect(copy.sources.map(\.mesh) == [Self.cube.mesh])
        #expect(copy.count == 2)
        #expect(copy.placement == .paste)
        let state = repository.state.value
        #expect(!state.busy)
        #expect(state.objects.map(\.mesh) == [Self.cube.mesh, ScenePath("/scene/objects/copy-0.mesh"), ScenePath("/scene/objects/copy-1.mesh")])
        #expect(state.selectedInstances == [PlateInstanceId(mesh: ScenePath("/scene/objects/copy-1.mesh"))])
        // The copies of the cube name their G-code as the cube does.
        #expect(try asImportedModel(state.objects.last).inputName == "calibration-cube-20mm")
        #expect(inspector.plateManipulation == .arrangePlate(PlateManipulation.ArrangePlate(settings: settings, plateSettings: Self.onePlate)))
    }

    @Test func aCloneOfOneCopyCopiesThatCopyAloneAndLeavesThePlateUnarrangedWhenAsked() async throws {
        let twoCopies = Self.cube.withInstances(
            [PlateInstance(inspection: Self.inspection), PlateInstance(inspection: copy(Self.inspection) { $0.placement = translated(40.0, 0.0, 0.0) })]
        )
        let repository = FakeRepository(readyState(twoCopies))
        let inspector = FakeInspector()

        ClonePlateObjectsUseCase(
            inspector: inspector,
            sceneFiles: FakeSceneFiles(),
            repository: repository,
            placePlateObjects: placePlateObjects(inspector, repository),
            applicationScope: scope
        )([PlateInstanceId(mesh: Self.cube.mesh, instance: 1)], 1, false)

        #expect(try single(single(inspector.copies).sources).instances.map(\.placement) == [translated(40.0, 0.0, 0.0)])
        #expect(inspector.plateManipulation == nil)
        #expect(repository.state.value.objects.count == 2)
    }

    @Test func settingEveryCopyAsAnObjectMakesAnObjectOfEachButTheFirstTheLastFirst() async throws {
        // Self.copy: the local copy below hides the suite's.
        let copies = (0..<3).map { index in PlateInstance(inspection: Self.copy(Self.inspection) { $0.placement = translated(40.0 * Double(index), 0.0, 0.0) }) }
        let repository = FakeRepository(readyState(Self.cube.withInstances(copies)))
        let inspector = FakeInspector()

        SeparatePlateInstancesUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(Self.cube.mesh, [0, 1, 2])

        let copy = try single(inspector.copies)
        #expect(copy.placement == .keep)
        #expect(copy.sources.map { $0.instances.map(\.placement) } == [[translated(80.0, 0.0, 0.0)], [translated(40.0, 0.0, 0.0)]])
        let state = repository.state.value
        #expect(try #require(state.objects.first).instances == [copies[0]])
        #expect(state.objects.count == 3)
        #expect(state.selectedInstances == [PlateInstanceId(mesh: Self.cube.mesh)])
    }

    @Test func settingACopyAsAnObjectTakesItOutOfItsObject() async throws {
        let copies = (0..<3).map { index in PlateInstance(inspection: copy(Self.inspection) { $0.placement = translated(40.0 * Double(index), 0.0, 0.0) }) }
        let repository = FakeRepository(readyState(Self.cube.withInstances(copies)))
        let inspector = FakeInspector()

        SeparatePlateInstancesUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(Self.cube.mesh, [1])

        #expect(try single(single(inspector.copies).sources).instances.map(\.placement) == [translated(40.0, 0.0, 0.0)])
        let state = repository.state.value
        #expect(try #require(state.objects.first).instances == [copies[0], copies[2]])
        #expect(state.objects.count == 2)
    }

    @Test func settingACopyAmongTheSelectedCopiesOfItsObjectAsAnObjectTakesThemTogether() async throws {
        let copies = (0..<3).map { index in PlateInstance(inspection: copy(Self.inspection) { $0.placement = translated(40.0 * Double(index), 0.0, 0.0) }) }
        let selected: LinkedHashSet<PlateInstanceId> = [PlateInstanceId(mesh: Self.cube.mesh, instance: 1), PlateInstanceId(mesh: Self.cube.mesh, instance: 2)]
        let repository = FakeRepository(copy(readyState(Self.cube.withInstances(copies))) { $0.selectedInstances = selected })
        let inspector = FakeInspector()
        let separate = SeparatePlateInstancesUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)

        separate.overCopy(PlateInstanceId(mesh: Self.cube.mesh, instance: 2))

        #expect(
            try single(inspector.copies).sources.map { $0.instances.map(\.placement) } == [[translated(40.0, 0.0, 0.0), translated(80.0, 0.0, 0.0)]]
        )
        #expect(try #require(repository.state.value.objects.first).instances == [copies[0]])
        #expect(repository.state.value.objects.count == 2)
    }

    @Test func settingACopyTheSelectionDoesNotHoldAsAnObjectTakesItAlone() async throws {
        let copies = (0..<3).map { index in PlateInstance(inspection: copy(Self.inspection) { $0.placement = translated(40.0 * Double(index), 0.0, 0.0) }) }
        let repository = FakeRepository(
            copy(readyState(Self.cube.withInstances(copies))) { $0.selectedInstances = [PlateInstanceId(mesh: Self.cube.mesh, instance: 0)] }
        )
        let inspector = FakeInspector()

        SeparatePlateInstancesUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)
            .overCopy(PlateInstanceId(mesh: Self.cube.mesh, instance: 1))

        #expect(try single(single(inspector.copies).sources).instances.map(\.placement) == [translated(40.0, 0.0, 0.0)])
    }

    @Test func anObjectOfOneCopyIsNotSetApart() async {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()

        SeparatePlateInstancesUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(Self.cube.mesh, [0])

        #expect(inspector.copies.isEmpty)
        #expect(repository.state.value.objects == [Self.cube])
    }

    @Test func fillingTheBedAddsTheCopiesTheJobPackedOntoThePlate() async throws {
        let settings = ArrangeSettings(distance: 2.0)
        let inspector = FakeInspector(
            placedObjects: { [self] plate in
                plate.map { placed in
                    (0..<4).map { index in
                        Self.copy(Self.inspection) {
                            $0.mesh = placed.mesh
                            $0.placement = translated(40.0 * Double(index), 0.0, 0.0)
                        }
                    }
                }
            }
        )
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.arrangeSettings = settings })

        FillBedWithInstancesUseCase(repository: repository, placePlateObjects: placePlateObjects(inspector, repository))(Self.cube.mesh, 0)

        #expect(
            inspector.plateManipulation
                == .fillBed(PlateManipulation.FillBed(mesh: Self.cube.mesh, instance: 0, settings: settings, plateSettings: Self.onePlate))
        )
        let instances = try single(repository.state.value.objects).instances
        #expect(instances.map(\.inspection.placement) == (0..<4).map { translated(40.0 * Double($0), 0.0, 0.0) })
        #expect(instances.allSatisfy { $0.printable && $0.autoDrop && !$0.placing })
    }

    @Test func aPartOfACutWarnsBeforeItGoesAndTheRestOfItsCutIsNoLongerCut() async throws {
        let cut = CutId(id: 7, checkSum: 2)
        let plug = ObjectPart(shape: "", type: .part, mesh: ScenePath("/scene/plug.mesh"), placement: Transform3.identity, cutInfo: CutInfo(connector: true))
        let upper = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/upper.mesh") })]).withCutId(cut)
        let lower = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/lower.mesh") })])
            .withCutId(cut)
            .withParts([plug])
        let repository = FakeRepository(readyState(upper, lower))
        let delete = DeletePlateObjectUseCase(repository: repository)

        delete(upper.mesh)

        #expect(repository.state.value.objects == [upper, lower])
        #expect(repository.state.value.plateQuestion?.request == .deleteCutObject(PlateRequest.DeleteCutObject(mesh: upper.mesh)))

        delete.answer(true)

        let left = try single(repository.state.value.objects)
        #expect(repository.state.value.plateQuestion == nil)
        #expect(left.cutId == nil)
        #expect(try !single(left.parts).cutInfo.connector)
    }

    @Test func deletingSeveralObjectsAsksOncePerCutLastFirstAsOneStepOfUndoAndCancelStopsThere() async {
        let cut = CutId(id: 7, checkSum: 2)
        let upper = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/upper.mesh") })]).withCutId(cut)
        let lower = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/lower.mesh") })]).withCutId(cut)
        let plain = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/plain.mesh") })])
        let repository = FakeRepository(readyState(upper, lower, plain))
        let delete = DeletePlateObjectUseCase(repository: repository)

        delete.all([upper.mesh, lower.mesh, plain.mesh])

        // The plain object went first; the lower part asks.
        #expect(repository.state.value.objects == [upper, lower])
        #expect(
            repository.state.value.plateQuestion?.request
                == .deleteCutObject(PlateRequest.DeleteCutObject(mesh: lower.mesh, after: [upper.mesh], recorded: true))
        )
        delete.answer(true)
        // Its Delete took the cut off the upper part, which went without asking.
        #expect(repository.state.value.objects.isEmpty)
        #expect(repository.state.value.plateQuestion == nil)
        #expect(repository.state.value.history.undo.count == 1)

        let cancelled = FakeRepository(readyState(upper, lower, plain))
        do {
            let deleting = DeletePlateObjectUseCase(repository: cancelled)
            deleting.all([upper.mesh, lower.mesh, plain.mesh])
            deleting.answer(false)
        }
        #expect(cancelled.state.value.objects == [upper, lower])
        #expect(cancelled.state.value.history.undo.count == 1)
    }

    @Test func theCutConnectorsItemSelectsThemGivesThemAFilamentAndItsDeletionAsksBeforeEveryConnectorOfTheCutGoes() async throws {
        let cut = CutId(id: 7, checkSum: 2)
        let plug = ObjectPart(shape: "", type: .part, mesh: ScenePath("/scene/plug.mesh"), placement: Transform3.identity, cutInfo: CutInfo(connector: true))
        let hole = ObjectPart(shape: "", type: .negative, mesh: ScenePath("/scene/hole.mesh"), placement: Transform3.identity, cutInfo: CutInfo(connector: true))
        // Self.copy: the local copy below hides the suite's.
        let upper = Self.cube.withInstances([PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/upper.mesh") })])
            .withCutId(cut)
            .withParts([plug])
        let lower = Self.cube.withInstances([PlateInstance(inspection: Self.copy(Self.inspection) { $0.mesh = ScenePath("/scene/lower.mesh") })])
            .withCutId(cut)
            .withParts([hole])
        let repository = FakeRepository(readyState(upper, lower))
        let connectors = CutConnectorsUseCase(repository: repository, invalidateCutInfo: InvalidateCutInfoUseCase(repository: repository))
        let copy = PlateInstanceId(mesh: upper.mesh)

        connectors.select(copy)
        #expect(repository.state.value.connectorsSelected)
        // Another pick ends it.
        SelectPlateObjectUseCase(repository: repository)(copy)
        #expect(!repository.state.value.connectorsSelected)

        SetExtruderUseCase(repository: repository).connectors(upper.mesh, 1)
        #expect(try single(#require(repository.state.value.objects.first).parts).settings.values["extruder"] == "1")

        connectors.delete(upper.mesh)
        let question = try #require(repository.state.value.plateQuestion)
        #expect(question.request == .deleteCutConnectors(PlateRequest.DeleteCutConnectors(mesh: upper.mesh)))
        #expect(question.question.no == OrcaText(msgid: "Delete all connectors"))
        #expect(question.question.cancel == OrcaText(msgid: "Cancel"))

        // "Delete all connectors": both halves lose theirs, and keep the cut.
        connectors.answer(false)
        let state = repository.state.value
        #expect(state.plateQuestion == nil)
        #expect(state.objects.map(\.parts) == [[], []])
        #expect(state.objects.map(\.cutId) == [cut, cut])
    }

    @Test func aLoadWhoseLastObjectIsAPartOfACutWithConnectorsTellsOfItAndTheNextLoadClosesIt() async throws {
        let plug = try copy(single(Self.loaded.parts)) { $0.cutInfo = CutInfo(connector: true) }
        let cutPart = copy(Self.loaded) {
            $0.cutId = CutId(id: 7, checkSum: 2)
            $0.parts = [plug]
        }
        let repository = FakeRepository(readyState())
        let inspector = FakeInspector()
        inspector.load = { _ in .success(ModelLoadOutcome.Success(objects: [cutPart], notices: [])) }
        let file = ImportedModelFile(path: ModelPath("/imports/cut.3mf"), displayName: "cut.3mf")
        let preferences = self.preferences((AppConfigKeys.projectLoadBehaviour, AppConfigKeys.loadGeometryOnly))

        addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles(), preferences)(Self.reference)
        #expect(repository.state.value.cutPartsLoaded == 1)
        #expect(repository.state.value.cutPartsLoads == 1)

        inspector.load = { _ in .success(ModelLoadOutcome.Success(objects: [Self.loaded], notices: [])) }
        addModel(repository, .success(ModelImportOutcome.Success(model: file)), inspector, FakeSceneFiles(), preferences)(Self.reference)
        #expect(repository.state.value.cutPartsLoaded == 0)
        #expect(repository.state.value.cutPartsLoads == 1)
    }

    @Test func whileTheScaleGizmoIsOpenAPartOfACutTakesEveryPartOfThatCut() async {
        let upper = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/upper.mesh") })])
            .withCutId(CutId(id: 9))
        let lower = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/lower.mesh") })])
            .withCutId(CutId(id: 9, checkSum: 2))
        let other = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/other.mesh") })])
        let selected: LinkedHashSet<PlateInstanceId> = [PlateInstanceId(mesh: other.mesh), PlateInstanceId(mesh: lower.mesh)]
        let repository = FakeRepository(copy(readyState(upper, lower, other)) { $0.selectedInstances = selected })
        let select = SelectPlateObjectUseCase(repository: repository)

        // ObjectList::fix_cut_selection(): the cut's parts in place of the rest.
        select.withCutParts()
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: upper.mesh), PlateInstanceId(mesh: lower.mesh)])

        // A selection without a part of a cut stays as it is.
        select(PlateInstanceId(mesh: other.mesh))
        select.withCutParts()
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: other.mesh)])
    }

    @Test func aSolidPartOfACutStaysUntilItsCutInfoIsInvalidated() async throws {
        let cut = CutId(id: 7)
        let part = ObjectPart(shape: "Cube", type: .part, mesh: ScenePath("/scene/part.mesh"), placement: Transform3.identity)
        let upper = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/upper.mesh") })])
            .withCutId(cut)
            .withParts([part])
        let lower = Self.cube.withInstances([PlateInstance(inspection: copy(Self.inspection) { $0.mesh = ScenePath("/scene/lower.mesh") })]).withCutId(cut)
        let repository = FakeRepository(readyState(upper, lower))

        RemoveObjectPartUseCase(repository: repository)(ObjectPartId(mesh: upper.mesh, index: 1))

        #expect(try #require(repository.state.value.objects.first).parts == [part])
        #expect(repository.state.value.plateQuestion?.request == .invalidateCut(PlateRequest.InvalidateCut(mesh: upper.mesh)))

        InvalidateCutInfoUseCase(repository: repository).answer(true)

        #expect(repository.state.value.objects.map(\.cutId) == [nil, nil])
        #expect(!repository.state.value.history.undo.isEmpty)
    }

    @Test func copiedObjectsWaitOnTheClipboardAndArePastedBesideThem() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        let files = FakeSceneFiles()
        let copy = CopyToClipboardUseCase(
            inspector: inspector,
            sceneFiles: files,
            repository: repository,
            removeObjectPart: RemoveObjectPartUseCase(repository: repository),
            editPlateObject: EditPlateObjectUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope),
            applicationScope: scope
        )

        copy.objects([PlateInstanceId(mesh: Self.cube.mesh)])

        #expect(try single(inspector.copies).placement == .keep)
        let clipboard = try asObjects(repository.state.value.clipboard)
        #expect(clipboard.objects.map(\.mesh) == [ScenePath("/scene/objects/copy-0.mesh")])
        // Copying leaves the plate and its G-code as they are.
        #expect(repository.state.value.objects == [Self.cube])

        PasteFromClipboardUseCase(inspector: inspector, sceneFiles: files, repository: repository, applicationScope: scope)()

        let paste = try #require(inspector.copies.last)
        #expect(paste.placement == .paste)
        #expect(paste.sources.map(\.mesh) == [ScenePath("/scene/objects/copy-0.mesh")])
        let state = repository.state.value
        #expect(state.objects.count == 2)
        #expect(try state.selectedInstances == [#require(state.objects.last)].allCopies())
        // Copying is no step of Undo; pasting is.
        #expect(state.history.undo.map(\.objects) == [[Self.cube]])
    }

    @Test func cutTakesTheCopiesOffThePlateOnceTheClipboardHoldsThem() async throws {
        // Self.copy: the local copy below hides the suite's.
        let twoCopies = Self.cube.withInstances(
            [PlateInstance(inspection: Self.inspection), PlateInstance(inspection: Self.copy(Self.inspection) { $0.placement = translated(40.0, 0.0, 0.0) })]
        )
        let repository = FakeRepository(readyState(twoCopies))
        let files = FakeSceneFiles()
        let copy = CopyToClipboardUseCase(
            inspector: FakeInspector(),
            sceneFiles: files,
            repository: repository,
            removeObjectPart: RemoveObjectPartUseCase(repository: repository),
            editPlateObject: EditPlateObjectUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope),
            applicationScope: scope
        )

        copy.objects([PlateInstanceId(mesh: Self.cube.mesh, instance: 1)], cut: true)

        #expect(try single(repository.state.value.objects).instances == [PlateInstance(inspection: Self.inspection)])

        copy.objects([PlateInstanceId(mesh: Self.cube.mesh, instance: 0)], cut: true)

        #expect(repository.state.value.objects.isEmpty)
        #expect(isObjects(repository.state.value.clipboard))
    }

    @Test func cutOfTheObjectsOwnMeshTakesItOutAsDeleteDoes() async throws {
        let withPart = Self.loaded.toPlateObject("model.stl")
        let repository = FakeRepository(readyState(withPart))
        let editor = FakeInspector()
        let copy = CopyToClipboardUseCase(
            inspector: FakeInspector(),
            sceneFiles: FakeSceneFiles(),
            repository: repository,
            removeObjectPart: RemoveObjectPartUseCase(repository: repository),
            editPlateObject: EditPlateObjectUseCase(inspector: editor, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope),
            applicationScope: scope
        )

        copy.volumes(PlateInstanceId(mesh: withPart.mesh), [0], cut: true)

        #expect(try asVolumes(repository.state.value.clipboard).volumes == [0])
        #expect(try single(editor.edits) == FakeInspector.Edit(index: 0, edit: .deleteVolume, volume: 0, answers: [:]))
    }

    @Test func copiedVolumesJoinTheObjectTheyArePastedIntoAndAreSelected() async throws {
        let withPart = Self.loaded.toPlateObject("model.stl")
        let repository = FakeRepository(readyState(withPart))
        let inspector = FakeInspector()
        let files = FakeSceneFiles()
        let copy = CopyToClipboardUseCase(
            inspector: inspector,
            sceneFiles: files,
            repository: repository,
            removeObjectPart: RemoveObjectPartUseCase(repository: repository),
            editPlateObject: EditPlateObjectUseCase(inspector: FakeInspector(), sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope),
            applicationScope: scope
        )
        let target = PlateInstanceId(mesh: withPart.mesh)

        copy.volumes(target, [1])
        let clipboard = try asVolumes(repository.state.value.clipboard)
        #expect(clipboard.volumes == [1])

        PasteFromClipboardUseCase(inspector: inspector, sceneFiles: files, repository: repository, applicationScope: scope)(target)

        let paste = try #require(inspector.pasted)
        #expect(paste.index == 0)
        #expect(paste.instance == 0)
        #expect(paste.volumes == [1])
        #expect(paste.sameInputFile)
        let state = repository.state.value
        #expect(try state.selectedPart == ObjectPartId(mesh: single(Self.loaded.instances).inspection.mesh, index: 1))
        #expect(!state.editing)
    }

    @Test func volumesAreNotPastedWithoutAnObjectToJoin() async {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.clipboard = .volumes(PlateClipboard.Volumes(source: Self.cube, volumes: [0])) })
        let inspector = FakeInspector()

        PasteFromClipboardUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)()

        #expect(inspector.pasted == nil)
        #expect(repository.state.value.objects == [Self.cube])
    }

    @Test func theCalibrationCubeWrittenAnewKeepsTheNameTheAppGivesIt() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()
        inspector.editOutcome = { _ in .success(ModelLoadOutcome.Success(objects: [Self.copy(Self.loaded) { $0.name = "calibration-cube-20mm" }], notices: [])) }

        EditPlateObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)(Self.cube.mesh, .fix)

        let fixed = try asImportedModel(single(repository.state.value.objects))
        // No name of its own: the app names it as the cube, and the engine keeps calling it its own way.
        #expect(fixed.file.displayName == "")
        #expect(fixed.inputName == "calibration-cube-20mm")
        #expect(PlateObject.importedModel(fixed).placed().name == "")
    }

    @Test func fixModelWaitsForTheToolsOfThe3DViewToCloseAndTheErrorsARepairFixedStayWithTheVolume() async throws {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.gizmoOpen = true })
        let inspector = FakeInspector()
        let repaired = MeshErrors(edgesFixed: 3, facetsReversed: 2)
        inspector.editOutcome = { _ in .success(ModelLoadOutcome.Success(objects: [Self.copy(Self.loaded) { $0.volume.meshErrors = repaired }], notices: [])) }
        let edit = EditPlateObjectUseCase(inspector: inspector, sceneFiles: FakeSceneFiles(), repository: repository, applicationScope: scope)

        edit(Self.cube.mesh, .fix)

        #expect(inspector.edits.isEmpty)
        #expect(try single(repository.state.value.plateNotices).id == "close_gizmos")

        repository.update { $0.gizmoOpen = false }
        edit(Self.cube.mesh, .fix)

        let fixed = try single(repository.state.value.objects)
        #expect(fixed.meshErrors.repairedCount == 5)
        // The engine is handed them back with the volume.
        #expect(fixed.placed().volume.meshErrors == repaired)
    }

    @Test func undoBringsADeletedObjectBackWithItsSelectionAndRedoTakesItAwayAgain() async {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let selected: LinkedHashSet<PlateInstanceId> = [PlateInstanceId(mesh: Self.cube.mesh)]
        let repository = FakeRepository(copy(readyState(Self.cube, other)) { $0.selectedInstances = selected })
        let inspector = FakeInspector()
        let history = UndoRedoPlateUseCase(
            repository: repository,
            placePlateObjects: placePlateObjects(inspector, repository),
            settingsTabs: settingsTabs(repository),
            applicationScope: scope
        )

        DeletePlateObjectUseCase(repository: repository)(Self.cube.mesh)
        #expect(repository.state.value.canUndo)
        #expect(!repository.state.value.canRedo)

        history.undo()

        var state = repository.state.value
        #expect(state.objects.map(\.mesh) == [Self.cube.mesh, other.mesh])
        #expect(state.selectedInstances == selected)
        #expect(!state.canUndo)
        #expect(state.canRedo)
        // Plater::priv::undo_redo_to() judges the copies against the build volume again.
        #expect(inspector.plateManipulation == .updatePrintVolume)

        history.redo()

        state = repository.state.value
        #expect(state.objects.map(\.mesh) == [other.mesh])
        #expect(state.canUndo)
        #expect(!state.canRedo)
    }

    @Test func aVariableLayerHeightEditIsOneStepOfUndoWhichBringsBackTheProfileAndTheBarAsTheyWere() async throws {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.selectedInstances = [PlateInstanceId(mesh: Self.cube.mesh)] })
        let history = UndoRedoPlateUseCase(
            repository: repository,
            placePlateObjects: placePlateObjects(FakeInspector(), repository),
            settingsTabs: settingsTabs(repository),
            applicationScope: scope
        )
        let layers = EditLayerHeightsUseCase(editor: Self.noLayerEditor, repository: repository)

        layers.enable(true)
        #expect(repository.state.value.layerEditing)
        let profile = [0.0, 0.2, 10.0, 0.1, 20.0, 0.2]
        layers.commit(Self.cube.mesh, profile)
        #expect(try single(repository.state.value.objects).layerHeightProfile == profile)
        #expect(try single(repository.state.value.objects).hasVariableLayerHeight)
        // The same profile again is no step of Undo.
        layers.commit(Self.cube.mesh, profile)
        #expect(repository.state.value.history.undo.count == 1)

        // Closing the bar is no step either; Undo goes back to before the edit, when the bar was on.
        layers.enable(false)
        history.undo()

        let state = repository.state.value
        #expect(try single(state.objects).layerHeightProfile == [])
        #expect(state.layerEditing)
    }

    @Test func theVariableLayerHeightOpensOnOneSelectedObjectStandingAboveTheBed() async {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let repository = FakeRepository(readyState(Self.cube, other))
        let layers = EditLayerHeightsUseCase(editor: Self.noLayerEditor, repository: repository)

        // Nothing selected.
        layers.enable(true)
        #expect(!repository.state.value.layerEditing)
        // Two objects selected.
        repository.update { $0.selectedInstances = [PlateInstanceId(mesh: Self.cube.mesh), PlateInstanceId(mesh: other.mesh)] }
        layers.enable(true)
        #expect(!repository.state.value.layerEditing)
        // ObjectList::enable_layers_editing(): the object's mark selects it and opens the bar.
        layers.enableFor(other.mesh)
        #expect(repository.state.value.selectedInstances == [PlateInstanceId(mesh: other.mesh)])
        #expect(repository.state.value.layerEditing)
        // An object sunk below the bed (max_z under SINKING_Z_THRESHOLD) has no layers to edit.
        let sunk = Self.cube.withInspection(copy(Self.inspection) { $0.boxCenter = Vector3(x: 0.0, y: 0.0, z: -11.0) })
        let sinking = FakeRepository(copy(readyState(sunk)) { $0.selectedInstances = [PlateInstanceId(mesh: sunk.mesh)] })
        EditLayerHeightsUseCase(editor: Self.noLayerEditor, repository: sinking).enable(true)
        #expect(!sinking.state.value.layerEditing)
    }

    @Test func aNewActionAfterUndoDropsWhatUndoLeft() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let history = UndoRedoPlateUseCase(
            repository: repository,
            placePlateObjects: placePlateObjects(FakeInspector(), repository),
            settingsTabs: settingsTabs(repository),
            applicationScope: scope
        )

        RenamePlateItemUseCase(repository: repository)(Self.cube.mesh, "first")
        history.undo()
        #expect(repository.state.value.canRedo)

        RenamePlateItemUseCase(repository: repository)(Self.cube.mesh, "second")

        let state = repository.state.value
        #expect(!state.canRedo)
        #expect(state.history.undo.count == 1)
        #expect(try asCalibrationCube(single(state.objects)).name == "second")
    }

    @Test func theAssemblyViewsUndoGoesBackOverAToolsActionAloneWhichRedoKeepsOne() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let history = UndoRedoPlateUseCase(
            repository: repository,
            placePlateObjects: placePlateObjects(FakeInspector(), repository),
            settingsTabs: settingsTabs(repository),
            applicationScope: scope
        )
        let place = PlaceInAssemblyUseCase(repository: repository)
        let id = PlateInstanceId(mesh: Self.cube.mesh)
        func shifted(_ x: Double) -> Transform3 {
            var columns = Transform3.identity.columns
            columns[12] = x
            return Transform3(columns: columns)
        }
        func assemble() throws -> Transform3? { try single(single(repository.state.value.objects).instances).assemble }

        // A gizmo's drag ("Tool-Move", an Action), then the move window's value ("Set Position", a GizmoAction).
        place(id, shifted(5.0), .move)
        place(id, shifted(10.0), .move, gizmoAction: true)

        history.undo(assemblyView: true)
        #expect(try assemble() == shifted(5.0))
        // Plater::priv::undo() stops at the Action.
        history.undo(assemblyView: true)
        #expect(try assemble() == shifted(5.0))
        #expect(repository.state.value.canUndo)

        history.redo()
        #expect(try assemble() == shifted(10.0))
        history.undo(assemblyView: true)
        #expect(try assemble() == shifted(5.0))
        // The 3D view undoes any action.
        history.undo()
        #expect(try assemble() == nil)
    }

    @Test func judgingTheFitForAnotherPrinterIsNoStepOfUndoArrangingIs() async {
        let repository = FakeRepository(readyState(Self.cube))
        let inspector = FakeInspector()

        placePlateObjects(inspector, repository)(.updatePrintVolume)
        #expect(repository.state.value.history.undo.isEmpty)

        placePlateObjects(inspector, repository)(.arrange(PlateManipulation.Arrange(settings: ArrangeSettings())))
        #expect(repository.state.value.history.undo.count == 1)
    }

    @Test func theMultiSelectionMenuCentresTheSelectedObjectsAsOneBoxAndSetsThemAllAtOnce() async {
        let moved = Transform3(columns: Self.inspection.placement.columns.enumerated().map { index, value in index == 12 ? 40.0 : value })
        let other = Self.cube.withInspection(
            copy(Self.inspection) {
                $0.mesh = ScenePath("/scene/objects/other.mesh")
                $0.boxCenter = Vector3(x: 40.0, y: 0.0, z: 10.0)
                $0.placement = moved
            }
        )
        let selected: LinkedHashSet<PlateInstanceId> = [PlateInstanceId(mesh: Self.cube.mesh, instance: 0), PlateInstanceId(mesh: other.mesh, instance: 0)]
        let repository = FakeRepository(
            copy(readyState(Self.cube, other)) {
                $0.plate = Self.plate
                $0.selectedInstances = selected
            }
        )
        let inspector = FakeInspector(placed: nil)
        let delete = DeletePlateObjectUseCase(repository: repository)
        let menu = SelectionMenuUseCase(
            repository: repository,
            placePlateObject: PlacePlateObjectUseCase(placeModel: PlaceModelUseCase(inspector: inspector), repository: repository, applicationScope: scope),
            deletePlateObject: delete,
            removePlateInstance: RemovePlateInstanceUseCase(repository: repository, deletePlateObject: delete)
        )

        // Selection::center(): the box spans -10..50 by -10..10, its centre (20, 0) goes over the plate's (175, 175).
        menu.center()
        #expect(inspector.placements.map { $0.columns[12] } == [155.0, 195.0])
        #expect(inspector.placements.map { $0.columns[13] } == [175.0, 175.0])
        #expect(repository.state.value.history.undo.count == 1)

        menu.setPrintable(false)
        #expect(repository.state.value.objects.allSatisfy { plateObject in !plateObject.instances.contains { $0.printable } })
        menu.delete()
        #expect(repository.state.value.objects.isEmpty)
        #expect(repository.state.value.history.undo.count == 3)
        // The placements never end, as Kotlin leaves their coroutines suspended.
        scope.cancelAll()
    }

    @Test func aMixedSelectionDeletesThePickedCopiesAndTheObjectsPickedWholeAsOneStepOfUndo() async throws {
        let twice = try Self.cube.withInstances([single(Self.cube.instances), single(Self.cube.instances)])
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let repository = FakeRepository(
            copy(readyState(twice, other)) {
                $0.plate = Self.plate
                $0.selectedInstances = [PlateInstanceId(mesh: Self.cube.mesh, instance: 1), PlateInstanceId(mesh: other.mesh, instance: 0)]
            }
        )
        let delete = DeletePlateObjectUseCase(repository: repository)
        let menu = SelectionMenuUseCase(
            repository: repository,
            placePlateObject: PlacePlateObjectUseCase(placeModel: PlaceModelUseCase(inspector: FakeInspector()), repository: repository, applicationScope: scope),
            deletePlateObject: delete,
            removePlateInstance: RemovePlateInstanceUseCase(repository: repository, deletePlateObject: delete)
        )
        #expect(repository.state.value.selectsMixed())

        menu.delete()

        let state = repository.state.value
        #expect(state.objects.map(\.mesh) == [Self.cube.mesh])
        #expect(try single(state.objects).instances.count == 1)
        #expect(state.history.undo.count == 1)
    }

    @Test func aScaledCopysPlaceInTheAssemblyViewTakesItsNewScaleAndKeepsItsOwnSpot() async throws {
        // A quarter turn about z, 30 mm along x, in the assembly view.
        let turned = Transform3(columns: [0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 30.0, 0.0, 0.0, 1.0])
        let assembled = try Self.cube.withInstance(0, copy(single(Self.cube.instances)) { $0.assemble = turned })
        let repository = FakeRepository(readyState(assembled))
        let doubled = Transform3(
            columns: Self.inspection.placement.columns.enumerated().map { index, value in index == 0 || index == 5 || index == 10 ? value * 2.0 : value }
        )

        placePlateObject(FakeInspector(), repository)(PlateInstanceId(mesh: Self.cube.mesh), doubled, .scale)

        let assemble = try #require(single(single(repository.state.value.objects).instances).assemble)
        let factor = assemble.scalingFactor()
        #expect(abs(factor.x - 2.0) <= 1e-9)
        #expect(abs(factor.z - 2.0) <= 1e-9)
        #expect(abs(assemble.translation.x - 30.0) <= 1e-9)
        // The turn stays: x goes to y.
        #expect(abs(assemble.columns[1] - 2.0) <= 1e-9)

        // A move leaves it as it was.
        placePlateObject(FakeInspector(), repository)(PlateInstanceId(mesh: Self.cube.mesh), moved(doubled, 10.0), .move)
        #expect(try single(single(repository.state.value.objects).instances).assemble == assemble)
    }

    @Test func addingACopyIsOneStepOfUndoThePlacingOfTheCopyIncluded() async throws {
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.plate = Self.plate })
        let inspector = FakeInspector()
        let place = PlacePlateObjectUseCase(placeModel: PlaceModelUseCase(inspector: inspector), repository: repository, applicationScope: scope)

        AddPlateInstanceUseCase(repository: repository, placePlateObject: place, selectPlateObject: SelectPlateObjectUseCase(repository: repository))(Self.cube.mesh)

        let state = repository.state.value
        #expect(try single(state.objects).instances.count == 2)
        #expect(state.history.undo.map(\.objects) == [[Self.cube]])
    }

    @Test func undoLeavesTheFlushingVolumesOfTheProjectAsTheyAre() async throws {
        let repository = FakeRepository(readyState(Self.cube))
        let history = UndoRedoPlateUseCase(
            repository: repository,
            placePlateObjects: placePlateObjects(FakeInspector(), repository),
            settingsTabs: settingsTabs(repository),
            applicationScope: scope
        )

        RenamePlateItemUseCase(repository: repository)(Self.cube.mesh, "renamed")
        SetFlushVolumesUseCase(repository: repository)([0.0, 100.0, 100.0, 0.0], [1.0])
        history.undo()

        let state = repository.state.value
        #expect(try asCalibrationCube(single(state.objects)).name == nil)
        #expect(state.plateSettings.values["flush_volumes_matrix"] == "0.00,100.00,100.00,0.00")
    }

    @Test func aMeshGoesOnceNeitherThePlateItsHistoryNorTheClipboardRefersToIt() async {
        let other = Self.cube.withInspection(copy(Self.inspection) { $0.mesh = ScenePath("/scene/objects/other.mesh") })
        let repository = FakeRepository(readyState(Self.cube, other))
        let files = FakeSceneFiles()
        let job = scope.launch { await ObjectMeshRetention(repository: repository, sceneFiles: files).run() }
        let history = UndoRedoPlateUseCase(
            repository: repository,
            placePlateObjects: placePlateObjects(FakeInspector(), repository),
            settingsTabs: settingsTabs(repository),
            applicationScope: scope
        )
        // The retention collects the plate's changes on another task, where
        // Kotlin's Unconfined collects each one within the change: before each
        // check it is given the time to delete what it would.
        func settled() async { await waitUntil(timeout: .milliseconds(100)) { !files.deleted.isEmpty } }

        DeletePlateObjectUseCase(repository: repository)(other.mesh)
        // Undo can still bring it back.
        await settled()
        #expect(files.deleted.isEmpty)

        history.undo()
        history.redo()
        await settled()
        #expect(files.deleted.isEmpty)

        // The history forgets the deleted object once a new action drops what follows the active state:
        // undo the deletion, then act otherwise.
        history.undo()
        RenamePlateItemUseCase(repository: repository)(Self.cube.mesh, "kept")
        await settled()
        #expect(files.deleted.isEmpty)
        repository.update { $0.history = PlateHistory() }
        DeletePlateObjectUseCase(repository: repository)(other.mesh)
        repository.update { $0.history = PlateHistory() }

        await waitUntil { !files.deleted.isEmpty }
        #expect(files.deleted == [other.mesh])
        job.cancel()
    }

    @Test func theUndoStackLetsItsOldestSnapshotsGoOnceItsMeshesOutgrowTheLimitButKeepsTheLastOne() async {
        let meshes = (0...3).map { ScenePath("/scene/objects/mesh-\($0).mesh") }
        let snapshots = meshes.map { mesh in readyState(Self.cube.withInspection(copy(Self.inspection) { $0.mesh = mesh })).snapshot() }
        let repository = FakeRepository(copy(readyState(Self.cube)) { $0.history = PlateHistory(undo: snapshots) })
        // Kotlin's `object : SceneFiles by FakeSceneFiles()`, whose snapshots' meshes hold 100 bytes each.
        final class SizedFiles: SceneFilesBy, @unchecked Sendable {
            private let meshes: [ScenePath]

            init(_ meshes: [ScenePath]) {
                self.meshes = meshes
                super.init(FakeSceneFiles())
            }

            override func sizeOf(path: ScenePath) -> Int64 { meshes.contains(path) ? 100 : 0 }
        }
        let files = SizedFiles(meshes)
        let job = scope.launch { await UndoStackMemoryLimit(repository: repository, sceneFiles: files, limitBytes: 250).run() }

        // 400 bytes held, 250 allowed: the two oldest go.
        // The limit takes the history on another task, where Kotlin's Unconfined takes it within launch().
        await waitUntil { repository.state.value.history.undo.count < snapshots.count }
        #expect(repository.state.value.history.undo == Array(snapshots.dropFirst(2)))

        // However large the last snapshot to undo is, it stays.
        repository.update { $0.history = PlateHistory(undo: Array(snapshots.prefix(1))) }
        // It is given the time to let it go, which it would do on another task.
        await waitUntil(timeout: .milliseconds(100)) { repository.state.value.history.undo.isEmpty }
        #expect(repository.state.value.history.undo == Array(snapshots.prefix(1)))
        job.cancel()

        #expect(UndoStackMemoryLimit.limitFor(12 << 30) == 1 << 30)
        #expect(UndoStackMemoryLimit.limitFor(4000 << 20) == 400 << 20)
    }
}

// Kotlin's casts of the tests above, which the support has no stand-in for.
private extension PlateUseCasesTests {
    /// `x as PlateObject.CalibrationCube`: the cube, or a failed test.
    func asCalibrationCube(_ plateObject: PlateObject?, sourceLocation: SourceLocation = #_sourceLocation) throws -> PlateObject.CalibrationCube {
        let cube: PlateObject.CalibrationCube? = if case .calibrationCube(let cube)? = plateObject { cube } else { nil }
        return try #require(cube, "Expected the calibration cube, got \(String(describing: plateObject))", sourceLocation: sourceLocation)
    }

    /// `x as PlateClipboard.Objects`: the copied objects, or a failed test.
    func asObjects(_ clipboard: PlateClipboard?, sourceLocation: SourceLocation = #_sourceLocation) throws -> PlateClipboard.Objects {
        let objects: PlateClipboard.Objects? = if case .objects(let objects)? = clipboard { objects } else { nil }
        return try #require(objects, "Expected copied objects, got \(String(describing: clipboard))", sourceLocation: sourceLocation)
    }

    /// `x is PlateClipboard.Objects`.
    func isObjects(_ clipboard: PlateClipboard?) -> Bool {
        if case .objects? = clipboard { true } else { false }
    }

    /// `x as PlateClipboard.Volumes`: the copied volumes, or a failed test.
    func asVolumes(_ clipboard: PlateClipboard?, sourceLocation: SourceLocation = #_sourceLocation) throws -> PlateClipboard.Volumes {
        let volumes: PlateClipboard.Volumes? = if case .volumes(let volumes)? = clipboard { volumes } else { nil }
        return try #require(volumes, "Expected copied volumes, got \(String(describing: clipboard))", sourceLocation: sourceLocation)
    }
}

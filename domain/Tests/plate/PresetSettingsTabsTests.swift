import CoreConcurrency
import CoreModel
import Domain
import SlicingAPI
import Testing

@Suite struct PresetSettingsTabsTests {
    // Immediate runs launched work at once, so each test reads the final state.
    private let scope = AppScope(immediate: true)

    /// The flushing volumes stay as they are.
    private let noFlushUpdates: FlushVolumesUpdater = { _, _ in }

    @Test func theTabAndTheEditedPresetAreDescribedForTheSelectedPresets() async throws {
        let repository = FakeRepository(Self.ready)
        let editor = FakeEditor()

        await PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        ).refresh()

        let tab = try repository.state.value.settingsTabs.getValue(.print)
        #expect(tab.tab == Self.tab)
        #expect(tab.settings == Self.standard)
        #expect(tab.page == Self.strength)
        #expect(!tab.changing)
        // The printer's tab too, whose values the 3D view reads.
        #expect(editor.requests.map(\.kind) == [.print, .printer])
        #expect(editor.requests.map(\.request) == [SettingsRequest.describe, SettingsRequest.describe])
    }

    @Test func aChangeOfTheValuesIsAChangeOfTheConfigATabOnlyDescribedIsNot() async {
        let repository = FakeRepository(Self.ready)
        let editor = FakeEditor { call in
            switch call.request {
            case .change: .success(PresetSettingsOutcome.Success(settings: Self.modified, notices: []))
            default: .success(PresetSettingsOutcome.Success(settings: Self.standard, notices: []))
            }
        }
        let changes = Box(0)
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope,
            onConfigChange: { changes.value += 1 }
        )
        await tabs.refresh()
        #expect(changes.value == 0)

        tabs.request(.print, .change(SettingsRequest.Change(id: "layer_height", text: "0")))
        #expect(changes.value == 1)
    }

    @Test func aChangeUpdatesTheFieldsKeepsItsNoticesDiscardsTheSlicedGCodeAndRelabelsTheProcessList() async throws {
        var initial = Self.ready
        initial.result = Self.result
        let repository = FakeRepository(initial)
        let notice = Self.dialog("too_small_layer_height", question: false)
        let presets = FakePresetManager()
        let editor = FakeEditor { call in
            switch call.request {
            case .change: .success(PresetSettingsOutcome.Success(settings: Self.modified, notices: [notice]))
            default: .success(PresetSettingsOutcome.Success(settings: Self.standard, notices: []))
            }
        }
        let tabs = PresetSettingsTabs(editor: editor, presetManager: presets, flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope)
        await tabs.refresh()
        presets.described = 0

        tabs.request(.print, .change(SettingsRequest.Change(id: "layer_height", text: "0")))

        let state = repository.state.value
        #expect(try state.settingsTabs.getValue(.print).settings == Self.modified)
        #expect(try state.settingsTabs.getValue(.print).notices == [notice])
        #expect(state.result == nil)
        #expect(presets.described == 1)
        #expect(try state.presets?.processes.single().label == "* process")

        tabs.dismissNotice(.print)

        #expect(try repository.state.value.settingsTabs.getValue(.print).notices.isEmpty)
    }

    @Test func theGCodeTheEditorWasClosedWithIsWrittenOnThePageTheTabShows() async throws {
        var initial = Self.ready
        initial.result = Self.result
        let repository = FakeRepository(initial)
        let editor = FakeEditor { call in
            switch call.request {
            case .editCustomGcode: .success(PresetSettingsOutcome.Success(settings: Self.modified, notices: []))
            default: .success(PresetSettingsOutcome.Success(settings: Self.standard, notices: []))
            }
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )
        await tabs.refresh()

        let edited = SettingsRequest.editCustomGcode(SettingsRequest.EditCustomGcode(key: "process_change_extrusion_role_gcode", gcode: "G4 P0\n"))
        tabs.request(.print, edited)

        let call = try #require(editor.requests.last)
        #expect(call.request == edited)
        #expect(call.page == Self.strength)
        #expect(try repository.state.value.settingsTabs.getValue(.print).settings == Self.modified)
        // Another value of the same preset slices differently.
        #expect(repository.state.value.result == nil)
    }

    @Test func theRammingDialogsParametersAreWrittenOnThePageTheFilamentTabShows() async throws {
        let repository = FakeRepository(Self.ready)
        let editor = FakeEditor()
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )
        await tabs.refresh()
        tabs.request(.filament, .selectPage(SettingsRequest.SelectPage(page: Self.speed)))

        let written = SettingsRequest.setRammingParameters(SettingsRequest.SetRammingParameters(parameters: "150 80 6.3871 6.77419| 0.05 6.6 0.45 6.8"))
        tabs.request(.filament, written)

        let call = try #require(editor.requests.last)
        #expect(call.kind == .filament)
        #expect(call.request == written)
    }

    @Test func aChangeOfTheLongRetractionsWorksTheFlushingVolumesOutAgain() async {
        let repository = FakeRepository(Self.ready)
        let updates = Box<[FlushUpdate]>([])
        let tabs = PresetSettingsTabs(
            editor: FakeEditor(), presetManager: FakePresetManager(), flushVolumes: { change, index in updates.value.append(FlushUpdate(change, index)) },
            repository: repository, applicationScope: scope
        )
        await tabs.refresh()

        tabs.request(.print, .change(SettingsRequest.Change(id: "layer_height", text: "0.1")))
        tabs.request(.printer, .change(SettingsRequest.Change(id: "long_retractions_when_cut#0", text: "1")))
        tabs.request(.filament, .change(SettingsRequest.Change(id: "filament_long_retractions_when_cut", text: "1")))

        #expect(updates.value == Array(repeating: FlushUpdate(.longRetractionChanged, -1), count: 2))
    }

    @Test func aPrinterSettingTheProcessTabDependsOnDescribesTheProcessTabAgain() async throws {
        let repository = FakeRepository(Self.ready)
        let editor = FakeEditor()
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )
        await tabs.refresh()
        editor.requests.removeAll()

        tabs.request(.printer, .change(SettingsRequest.Change(id: "single_extruder_multi_material", text: "1")))

        // Tab::on_value_change(): get_tab(TYPE_PRINT)->update().
        #expect(editor.requests.map(\.kind) == [.printer, .print])
        #expect(try #require(editor.requests.last).request == .describe)

        editor.requests.removeAll()
        tabs.request(.printer, .change(SettingsRequest.Change(id: "printable_height", text: "300")))

        #expect(editor.requests.map(\.kind) == [.printer])
    }

    @Test func theFilamentSlotsFollowTheExtruderCountOfThePrinter() async {
        let repository = FakeRepository(Self.ready)
        let applied = Box<[PresetsOutcome]>([])
        let shown = Box<[String?]>([])
        let editor = FakeEditor { call in
            var settings = Self.standard
            if case .change(let change) = call.request {
                settings.settings = [
                    SettingState(id: change.id, key: change.id, value: change.text, modified: true, system: false, enabled: true, visible: true)
                ]
            }
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope,
            platePresets: {
                { _, outcome in
                    applied.value.append(outcome)
                    shown.value.append(repository.state.value.settingsTabs[.printer]?.settings?.settings.first { $0.id == "extruders_count" }?.value)
                }
            }
        )
        await tabs.refresh()

        tabs.request(.printer, .change(SettingsRequest.Change(id: "printable_height", text: "300")))

        #expect(applied.value.isEmpty)

        // Tab::on_value_change(): set_num_filaments(), then
        // Sidebar::on_filament_count_change() rebuilds the filament combo boxes.
        tabs.request(.printer, .change(SettingsRequest.Change(id: "extruders_count", text: "2")))

        #expect(applied.value.count == 1)
        // iOS (Android bug 38): the plate has its filaments before the tab shows
        // the count, which the watchers of its values ask the engine about.
        #expect(shown.value == [nil])
        #expect(repository.state.value.settingsTabs[.printer]?.settings?.settings.map(\.value) == ["2"])
    }

    @Test func theBedIsBuiltAnewAfterAChangeOfItsShapeAndAfterAResetOfThePrinter() async {
        let repository = FakeRepository(Self.ready)
        let applied = Box<[PresetsOutcome]>([])
        let tabs = PresetSettingsTabs(
            editor: FakeEditor(), presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope,
            platePresets: { { _, outcome in applied.value.append(outcome) } }
        )
        await tabs.refresh()

        // Plater::on_config_change(): bed_shape_changed.
        tabs.request(.printer, .change(SettingsRequest.Change(id: "bed_exclude_area", text: "0x0,10x0,10x10")))
        #expect(applied.value.count == 1)

        // The saved preset may hold another bed.
        tabs.request(.printer, .reset(SettingsRequest.Reset(ids: [])))
        #expect(applied.value.count == 2)

        // A reset of the process leaves the bed.
        tabs.request(.print, .reset(SettingsRequest.Reset(ids: [])))
        #expect(applied.value.count == 2)
    }

    @Test func theTabsTheBedsPresetsDescribeAgainInsideARequestLeaveTheNextRequestFreeToRun() async throws {
        let repository = FakeRepository(Self.ready)
        var printer = Self.standard
        printer.kind = .printer
        printer.preset = "printer"
        printer.label = "printer"
        let volumes = SettingState(
            id: "bed_exclude_volumes", key: "bed_exclude_volumes", value: "", modified: false, system: true, enabled: true, visible: true
        )
        var changed = volumes
        changed.value = "0..40;10x0,90x0,90x80,10x80"
        changed.modified = true
        changed.system = false
        var edited = printer
        edited.label = "* printer"
        edited.dirty = true
        edited.settings = [changed]
        var saved = printer
        saved.settings = [volumes]
        let editor = FakeEditor { [edited, saved] call in
            if call.kind != .printer {
                var other = Self.standard
                other.kind = call.kind
                return .success(PresetSettingsOutcome.Success(settings: other, notices: []))
            }
            if case .change = call.request { return .success(PresetSettingsOutcome.Success(settings: edited, notices: [])) }
            return .success(PresetSettingsOutcome.Success(settings: saved, notices: []))
        }
        let box = Box<PresetSettingsTabs?>(nil)
        // PlatePresets.apply() ends by describing the open tabs again (refresh()).
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope,
            platePresets: { { _, _ in await box.value?.refresh() } }
        )
        box.value = tabs
        await tabs.refresh()
        let printerTab = { try repository.state.value.settingsTabs.getValue(.printer) }

        // A collision volume, which builds the bed anew.
        tabs.request(.printer, .change(SettingsRequest.Change(id: "bed_exclude_volumes", text: "0..40;10x0,90x0,90x80,10x80")))
        #expect(try #require(editor.requests.last).request == .describe)
        #expect(try !printerTab().changing)
        editor.requests.removeAll()

        // The field's undo button: the reset runs, and the tab shows the saved value.
        tabs.request(.printer, .reset(SettingsRequest.Reset(ids: ["bed_exclude_volumes"])))
        #expect(editor.requests.first?.request == .reset(SettingsRequest.Reset(ids: ["bed_exclude_volumes"])))
        #expect(try printerTab().settings?.settings == [volumes])
        #expect(try !printerTab().changing)

        // ... and the preset's, after the same change again.
        tabs.request(.printer, .change(SettingsRequest.Change(id: "bed_exclude_volumes", text: "0..40;10x0,90x0,90x80,10x80")))
        editor.requests.removeAll()
        tabs.request(.printer, .reset(SettingsRequest.Reset(ids: [])))
        #expect(editor.requests.first?.request == .reset(SettingsRequest.Reset(ids: [])))
        #expect(try printerTab().settings?.settings == [volumes])
        #expect(try #require(printerTab().settings).dirty == false)
    }

    @Test func requestsCarryThePageTheTabShowsAndThePageFollowsTheOneTheEngineToggled() async throws {
        let repository = FakeRepository(Self.ready)
        let editor = FakeEditor { call in
            var settings = Self.standard
            settings.activePage = call.page
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )
        await tabs.refresh()

        tabs.request(.print, .selectPage(SettingsRequest.SelectPage(page: Self.speed)))

        #expect(try repository.state.value.settingsTabs.getValue(.print).page == Self.speed)

        tabs.request(.print, .change(SettingsRequest.Change(id: "layer_height", text: "0.1")))

        #expect(try #require(editor.requests.last).page == Self.speed)
    }

    @Test func theSettingsOfAnObjectAreDescribedWithItsOverridesAndKeptWithTheObject() throws {
        var initial = Self.ready
        initial.objects = [.calibrationCube(Self.cube)]
        initial.selectedInstances = [PlateInstanceId(mesh: Self.cube.mesh)]
        initial.plateSettings = ModelSettings(["print_sequence": "by object"])
        let repository = FakeRepository(initial)
        let overridden = ModelSettings(["layer_height": "0.3"])
        let editor = FakeEditor { _ in
            var settings = Self.standard
            settings.kind = .object
            settings.modelSettings = [overridden]
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        tabs.request(.object, .change(SettingsRequest.Change(id: "layer_height", text: "0.3")))

        let call = try #require(editor.requests.last)
        #expect(call.kind == .object)
        // The request carries what the object and the plate override.
        #expect(call.model.settings == [ModelSettings(["layer_height": "0.28"])])
        #expect(call.model.plate == ModelSettings(["print_sequence": "by object"]))
        // What the engine answered stays with the object, for the next request and for slicing.
        #expect(try repository.state.value.objects.single().settings == overridden)
    }

    @Test func theSettingsOfSeveralSelectedObjectsAreDescribedAndKeptTogether() throws {
        var other = Self.cube
        var otherCopy = Self.cube.instances[0]
        otherCopy.inspection.mesh = ScenePath("/scene/objects/other.mesh")
        other.instances = [otherCopy]
        other.settings = ModelSettings(["layer_height": "0.24"])
        var initial = Self.ready
        initial.objects = [.calibrationCube(Self.cube), .calibrationCube(other)]
        initial.selectedInstances = [PlateInstanceId(mesh: Self.cube.mesh), PlateInstanceId(mesh: other.mesh)]
        let repository = FakeRepository(initial)
        let answered = [ModelSettings(["layer_height": "0.3"]), ModelSettings(["layer_height": "0.3"])]
        let editor = FakeEditor { _ in
            var settings = Self.standard
            settings.kind = .object
            settings.modelSettings = answered
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        tabs.request(.object, .change(SettingsRequest.Change(id: "layer_height", text: "0.3")))

        // The request carries what each of them overrides, in the plate's order.
        #expect(try #require(editor.requests.last).model.settings == [Self.cube.settings, other.settings])
        #expect(repository.state.value.objects.map(\.settings) == answered)
    }

    @Test func theSettingsOfAPartAreDescribedOnTheOnesOfItsObjectAndKeptWithThePart() throws {
        let part = ObjectPart(
            shape: "Cylinder",
            type: .modifier,
            mesh: ScenePath("/scene/objects/part.mesh"),
            placement: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }),
            settings: ModelSettings(["wall_loops": "7"])
        )
        var owner = Self.cube
        owner.parts = [part]
        var initial = Self.ready
        initial.objects = [.calibrationCube(owner)]
        initial.selectedInstances = [PlateInstanceId(mesh: owner.mesh)]
        initial.selectedPart = ObjectPartId(mesh: owner.mesh, index: 1)
        let repository = FakeRepository(initial)
        let answered = ModelSettings(["wall_loops": "9"])
        let editor = FakeEditor { _ in
            var settings = Self.standard
            settings.kind = .part
            settings.modelSettings = [answered]
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        tabs.request(.part, .change(SettingsRequest.Change(id: "wall_loops", text: "9")))

        let call = try #require(editor.requests.last)
        #expect(call.kind == .part)
        // TabPrintPart: the part's own overrides sit on the ones of its object.
        #expect(call.model.settings == [part.settings])
        #expect(call.model.parent == owner.settings)
        // The answer stays with the part, so slicing prints with it.
        #expect(try repository.state.value.objects.single().parts.single().settings == answered)
    }

    @Test func theSettingsOfAHeightRangeAreDescribedOnTheOnesOfItsObjectAndKeptWithTheRange() throws {
        let range = LayerRange(bottom: 0.0, top: 2.0)
        var owner = Self.cube
        owner.layerRanges = [range]
        owner.settings = ModelSettings(["layer_height": "0.28"])
        var initial = Self.ready
        initial.objects = [.calibrationCube(owner)]
        initial.selectedInstances = [PlateInstanceId(mesh: owner.mesh)]
        initial.selectedRange = LayerRangeId(mesh: owner.mesh, index: 0)
        let repository = FakeRepository(initial)
        // TabPrintLayer::notify_changed(): the range is given a layer height of its own.
        let answered = ModelSettings(["layer_height": "0.28"])
        let editor = FakeEditor { _ in
            var settings = Self.standard
            settings.kind = .layer
            settings.modelSettings = [answered]
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        tabs.request(.layer, .describe)

        let call = try #require(editor.requests.last)
        #expect(call.kind == .layer)
        #expect(call.model.settings == [range.settings])
        #expect(call.model.parent == owner.settings)
        #expect(try repository.state.value.objects.single().layerRanges.single().settings == answered)
    }

    @Test func theHeightRangesSelectedTogetherAreDescribedAndKeptTogether() throws {
        let ranges = [
            LayerRange(bottom: 0.0, top: 2.0), LayerRange(bottom: 2.0, top: 4.0, settings: ModelSettings(["wall_loops": "3"])),
            LayerRange(bottom: 4.0, top: 6.0),
        ]
        var owner = Self.cube
        owner.layerRanges = ranges
        var initial = Self.ready
        initial.objects = [.calibrationCube(owner)]
        initial.selectedInstances = [PlateInstanceId(mesh: owner.mesh)]
        initial.selectedRange = LayerRangeId(mesh: owner.mesh, index: 2)
        initial.selectedRangeGroup = [LayerRangeId(mesh: owner.mesh, index: 1), LayerRangeId(mesh: owner.mesh, index: 2)]
        let repository = FakeRepository(initial)
        // TabPrintLayer edits the model configs of every selected range.
        let answered = [ModelSettings(["wall_loops": "4"]), ModelSettings(["wall_loops": "4"])]
        let editor = FakeEditor { _ in
            var settings = Self.standard
            settings.kind = .layer
            settings.modelSettings = answered
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        tabs.request(.layer, .describe)

        #expect(try #require(editor.requests.last).model.settings == [ranges[1].settings, ranges[2].settings])
        #expect(try repository.state.value.objects.single().layerRanges.map(\.settings) == [ranges[0].settings] + answered)
    }

    @Test func aRequestOfTheParameterTableStaysOnItsRowsItemAQuestionItAsksIncludedWhateverIsSelected() {
        var other = Self.cube
        var otherCopy = Self.cube.instances[0]
        otherCopy.inspection.mesh = ScenePath("/scene/objects/other.mesh")
        other.instances = [otherCopy]
        other.settings = ModelSettings(["layer_height": "0.24"])
        var initial = Self.ready
        initial.objects = [.calibrationCube(Self.cube), .calibrationCube(other)]
        initial.selectedInstances = [PlateInstanceId(mesh: other.mesh)]
        let repository = FakeRepository(initial)
        let spiral = Self.dialog("spiral_mode", question: true)
        let answered = ModelSettings(["layer_height": "0.3"])
        let editor = FakeEditor { call in
            if call.answers["spiral_mode"] == nil {
                return .question(PresetSettingsOutcome.Question(question: spiral, loadsSelection: false))
            } else {
                var settings = Self.standard
                settings.kind = .object
                settings.modelSettings = [answered]
                return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
            }
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        tabs.request(.object(SettingsItem.Object(mesh: Self.cube.mesh)), .change(SettingsRequest.Change(id: "layer_height", text: "0.3")))
        tabs.answer(.object, yes: true)

        // Both runs carried the row's object, not the selected one, and the answer stays with it.
        #expect(editor.requests.map(\.model.settings) == Array(repeating: [Self.cube.settings], count: 2))
        #expect(repository.state.value.objects.map(\.settings) == [answered, other.settings])
    }

    @Test func theParameterTableWritesOnlyWhatDiffersFromWhatARowTakesAndRefusesADensityOver100Percent() {
        var initial = Self.ready
        initial.objects = [.calibrationCube(Self.cube)]
        initial.settingsTabs = Self.ready.settingsTabs.merging([.print: SettingsTabState(kind: .print, settings: Self.standard)])
        let repository = FakeRepository(initial)
        let editor = FakeEditor()
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )
        let table = ObjectTableUseCase(
            repository: repository,
            settingsTabs: tabs,
            selectPlateObject: SelectPlateObjectUseCase(repository: repository),
            selectObjectPart: SelectObjectPartUseCase(repository: repository),
            setPlateObjectPrintable: SetPlateObjectPrintableUseCase(repository: repository),
            renamePlateItem: RenamePlateItemUseCase(repository: repository)
        )
        let cube = SettingsItem.object(SettingsItem.Object(mesh: Self.cube.mesh))

        // The object overrides 0.28 over the process preset's 0.2.
        table.change(cube, .layerHeight, "0.28")
        table.change(cube, .fillDensity, "150")
        #expect(editor.requests.isEmpty)

        table.change(cube, .layerHeight, "0.20")
        table.change(cube, .layerHeight, "0.3")
        table.reset(cube, .layerHeight)

        #expect(
            editor.requests.map(\.request) == [
                .reset(SettingsRequest.Reset(ids: ["layer_height"])), .change(SettingsRequest.Change(id: "layer_height", text: "0.3")),
                .reset(SettingsRequest.Reset(ids: ["layer_height"])),
            ]
        )
        #expect(editor.requests.allSatisfy { $0.kind == .object })
    }

    @Test func anObjectsFilamentInTheParameterTableTakesBackTheSameFilamentItsVolumesHadOfTheirOwnAsOneStepOfUndo() throws {
        let part = ObjectPart(
            shape: "Cube", type: .part, mesh: ScenePath("/scene/objects/part.mesh"), placement: .identity, settings: ModelSettings(["extruder": "2"])
        )
        var modifier = part
        modifier.type = .modifier
        modifier.mesh = ScenePath("/scene/objects/modifier.mesh")
        modifier.settings = ModelSettings(["extruder": "3"])
        var negative = part
        negative.type = .negative
        negative.mesh = ScenePath("/scene/objects/negative.mesh")
        var owner = Self.cube
        owner.parts = [part, modifier, negative]
        var filaments = Self.profiles
        filaments.filaments = Array(repeating: ProfileId("filament"), count: 3)
        var presets = Self.presets
        presets.selection = filaments
        var initial = Self.ready
        initial.presets = presets
        initial.objects = [.calibrationCube(owner)]
        let repository = FakeRepository(initial)
        let table = ObjectTableUseCase(
            repository: repository,
            settingsTabs: PresetSettingsTabs(
                editor: FakeEditor(), presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
            ),
            selectPlateObject: SelectPlateObjectUseCase(repository: repository),
            selectObjectPart: SelectObjectPartUseCase(repository: repository),
            setPlateObjectPrintable: SetPlateObjectPrintableUseCase(repository: repository),
            renamePlateItem: RenamePlateItemUseCase(repository: repository)
        )

        table.setFilament(.object(SettingsItem.Object(mesh: owner.mesh)), 2)

        let changed = try repository.state.value.objects.single()
        #expect(changed.settings.values["extruder"] == "2")
        // update_volume_values_from_object() goes by the value, whatever the volume's type.
        #expect(changed.parts.map { $0.settings.values["extruder"] } == [nil, "3", nil])
        #expect(repository.state.value.history.undo.count == 1)

        // A negative volume takes no filament, and the plate has no fourth one.
        table.setFilament(.volume(SettingsItem.Volume(id: ObjectPartId(mesh: owner.mesh, index: 3))), 1)
        table.setFilament(.volume(SettingsItem.Volume(id: ObjectPartId(mesh: owner.mesh, index: 1))), 4)
        #expect(repository.state.value.history.undo.count == 1)
    }

    @Test func theSettingsOfThePlateAreKeptWithThePlateAndAnObjectNeedsOneSelected() throws {
        var initial = Self.ready
        initial.objects = [.calibrationCube(Self.cube)]
        let repository = FakeRepository(initial)
        let overridden = ModelSettings(["curr_bed_type": "Textured PEI Plate"])
        let editor = FakeEditor { _ in
            var settings = Self.standard
            settings.kind = .plate
            settings.modelSettings = [overridden]
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        // No object is selected, so only the plate's settings are edited.
        tabs.request(.object, .describe)

        #expect(editor.requests.isEmpty)

        tabs.request(.plate, .change(SettingsRequest.Change(id: "curr_bed_type", text: "Textured PEI Plate")))

        #expect(repository.state.value.plateSettings == overridden)
        // The settings of the objects are left as they are.
        #expect(try repository.state.value.objects.single().settings == Self.cube.settings)
    }

    @Test func customizeOfAFilamentSequenceInThePlatesTabOpensThePlateSettingsWithTheSequencesAlone() {
        var initial = Self.ready
        initial.objects = [.calibrationCube(Self.cube)]
        let repository = FakeRepository(initial)
        let customized = ModelSettings(["first_layer_print_sequence": "1"])
        let editor = FakeEditor { _ in
            var settings = Self.standard
            settings.kind = .plate
            settings.modelSettings = [customized]
            return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        tabs.request(.plate, .change(SettingsRequest.Change(id: "first_layer_sequence_choice", text: "Auto")))
        #expect(!repository.state.value.layerSequencePrompt)

        tabs.request(.plate, .change(SettingsRequest.Change(id: "first_layer_sequence_choice", text: "Customize")))
        #expect(repository.state.value.layerSequencePrompt)

        // The dialog's Cancel, like its OK, closes it.
        SetPlateSettingsUseCase(repository: repository).cancel()
        #expect(!repository.state.value.layerSequencePrompt)
    }

    @Test func aChangeOfTheModeInOneTabDescribesTheOtherOpenTabsAnew() {
        let repository = FakeRepository(Self.ready)
        let editor = FakeEditor()
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )
        tabs.request(.print, .describe)
        tabs.request(.filament, .describe)
        editor.requests.removeAll()

        tabs.request(.filament, .setMode(SettingsRequest.SetMode(mode: .simple)))

        #expect(editor.requests.map(\.kind) == [.filament, .print, .printer])
    }

    @Test func theProcessAndPrinterTabsAndTheTabsTheAppHasOpenedAreDescribedAgain() async {
        let repository = FakeRepository(Self.ready)
        let editor = FakeEditor()
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        await tabs.refresh()

        #expect(editor.requests.map(\.kind) == [.print, .printer])

        tabs.request(.filament, .describe)
        await tabs.refresh()

        #expect(editor.requests.map(\.kind) == [.print, .printer, .filament, .print, .printer, .filament])
    }

    @Test func aQuestionStopsTheChangeUntilItIsAnsweredAndTheChangeRunsAgainWithTheAnswersSoFar() async throws {
        let repository = FakeRepository(Self.ready)
        let spiral = Self.dialog("spiral_mode", question: true)
        let prime = Self.dialog("prime_tower", question: true)
        let editor = FakeEditor { call in
            if case .describe = call.request {
                .success(PresetSettingsOutcome.Success(settings: Self.standard, notices: []))
            } else if call.answers["spiral_mode"] == nil {
                .question(PresetSettingsOutcome.Question(question: spiral, loadsSelection: false))
            } else if call.answers["prime_tower"] == nil {
                .question(PresetSettingsOutcome.Question(question: prime, loadsSelection: false))
            } else {
                .success(PresetSettingsOutcome.Success(settings: Self.modified, notices: []))
            }
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )
        await tabs.refresh()

        tabs.request(.print, .change(SettingsRequest.Change(id: "spiral_mode", text: "1")))

        let tab = { try repository.state.value.settingsTabs.getValue(.print) }
        #expect(try tab().question?.dialog == spiral)
        #expect(try tab().settings == Self.standard)
        // Nothing else runs while the question waits.
        tabs.request(.print, .change(SettingsRequest.Change(id: "wall_loops", text: "3")))
        #expect(editor.requests.count == 3)

        tabs.answer(.print, yes: true)

        #expect(try tab().question?.dialog == prime)

        tabs.answer(.print, yes: false)

        #expect(try tab().question == nil)
        #expect(try tab().settings == Self.modified)
        #expect(try #require(editor.requests.last).request == .change(SettingsRequest.Change(id: "spiral_mode", text: "1")))
        #expect(try #require(editor.requests.last).answers == ["spiral_mode": true, "prime_tower": false])
    }

    @Test func aQuestionFromLoadingTheSelectionIsAnsweredByDescribingTheTabAgain() async throws {
        let repository = FakeRepository(Self.ready)
        let loaded = Self.dialog("fuzzy_skin_mode", question: true)
        let editor = FakeEditor { call in
            if case .delete = call.request {
                return .question(PresetSettingsOutcome.Question(question: loaded, loadsSelection: true))
            } else if call.answers["fuzzy_skin_mode"] == nil {
                return .success(PresetSettingsOutcome.Success(settings: Self.standard, notices: []))
            } else {
                var settings = Self.standard
                settings.preset = "parent"
                return .success(PresetSettingsOutcome.Success(settings: settings, notices: []))
            }
        }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )
        await tabs.refresh()

        tabs.request(.print, .delete)
        tabs.answer(.print, yes: true)

        #expect(try #require(editor.requests.last).request == .describe)
        #expect(try #require(editor.requests.last).answers == ["fuzzy_skin_mode": true])
        #expect(try repository.state.value.settingsTabs.getValue(.print).settings?.preset == "parent")
    }

    @Test func theCopyButtonsYesAndTheUnsavedChangesSaveReachTheEngineWithTheBoxesTheyHadTicked() async throws {
        let repository = FakeRepository(Self.ready)
        let editor = FakeEditor()
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        // Tab::sync_excluder() after Yes: the ticked copies, on the page the tab shows.
        let copies = [ExtruderCopy(key: "retraction_length", index: 2), ExtruderCopy(key: "max_layer_height", index: 1)]
        tabs.request(.printer, .syncExtruders(SettingsRequest.SyncExtruders(copies: copies)))
        #expect(try #require(editor.requests.last).request == .syncExtruders(SettingsRequest.SyncExtruders(copies: copies)))
        #expect(try #require(editor.requests.last).kind == .printer)

        // UnsavedChangesDialog's Save: the unticked change goes back before the save (get_unselected_options()).
        await tabs.save(.print, PresetSave(name: "mine"), ["initial_layer_print_height"])
        #expect(
            try #require(editor.requests.last).request ==
                .save(SettingsRequest.Save(save: PresetSave(name: "mine"), unticked: ["initial_layer_print_height"]))
        )
    }

    @Test func nothingIsRequestedWhileThePlateIsBusyAndAFailureIsReported() async throws {
        var initial = Self.ready
        initial.changingPresets = true
        let repository = FakeRepository(initial)
        let editor = FakeEditor { _ in .failure(PresetSettingsOutcome.Failure(message: "broken")) }
        let tabs = PresetSettingsTabs(
            editor: editor, presetManager: FakePresetManager(), flushVolumes: noFlushUpdates, repository: repository, applicationScope: scope
        )

        tabs.request(.print, .change(SettingsRequest.Change(id: "layer_height", text: "0.1")))

        #expect(editor.requests.isEmpty)

        await tabs.refresh()

        let tab = try repository.state.value.settingsTabs.getValue(.print)
        #expect(tab.problem == "broken")
        #expect(tab.settings == nil)
    }

    // The companion object.

    fileprivate static let strength = "Strength"
    fileprivate static let speed = "Speed"
    fileprivate static let profiles = SlicingProfileSelection(printer: ProfileId("printer"), filament: ProfileId("filament"), process: ProfileId("process"))
    fileprivate static let presets = Presets(
        selection: profiles,
        setupRequired: false,
        printers: [],
        filaments: [],
        processes: [PresetListItem(name: "process", label: "process", group: .system, subgroup: "", selected: true)],
        nozzleDiameters: ["0.4"],
        nozzleDiameter: "0.4"
    )
    fileprivate static let ready = PlateState(engine: EngineState(availability: .ready), presets: presets)
    fileprivate static let result = PlateSliceResult(
        jobId: SliceJobId("job"),
        objects: [],
        gcode: OutputPath("/gcode/cube.gcode"),
        statistics: SliceStatistics(layerCount: 100, estimatedPrintTimeSeconds: 731, filamentMillimeters: 1209.0)
    )
    fileprivate static let tab = SettingsTab(kind: .print, definitions: [:])
    fileprivate static let cube = PlateObject.CalibrationCube(
        instances: [
            PlateInstance(
                inspection: ModelInspection(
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
            ),
        ],
        settings: ModelSettings(["layer_height": "0.28"])
    )
    fileprivate static let pages = [
        SettingsPage(
            title: strength,
            label: [OrcaText(msgid: strength)],
            icon: "custom-gcode_strength",
            groups: [SettingsGroup(title: "Walls", icon: "param_wall", lines: [SettingsLine(options: [SettingsLineOption(id: "wall_loops", key: "wall_loops")])])]
        ),
        SettingsPage(title: speed, label: [OrcaText(msgid: speed)], icon: "custom-gcode_speed", groups: []),
    ]
    fileprivate static let standard = PresetSettings(
        kind: .print,
        preset: "process",
        label: "process",
        dirty: false,
        isDefault: false,
        isSystem: true,
        hasParent: true,
        canDelete: false,
        mode: .simple,
        pages: pages,
        activePage: strength,
        settings: [SettingState(id: "layer_height", key: "layer_height", value: "0.2", modified: false, system: true, enabled: true, visible: true)],
        saveName: "process",
        saveNameCopySuffix: true
    )
    fileprivate static let modified: PresetSettings = {
        var modified = standard
        modified.label = "* process"
        modified.dirty = true
        modified.settings = [SettingState(id: "layer_height", key: "layer_height", value: "0.08", modified: true, system: false, enabled: true, visible: true)]
        return modified
    }()

    fileprivate static func dialog(_ id: String, question: Bool) -> SettingsDialog {
        SettingsDialog(id: id, icon: .warning, title: [], text: [OrcaText(msgid: id)], question: question, yes: nil, no: nil)
    }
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

/// One request the tab made of the engine.
private struct EditorRequest: Equatable {
    let kind: PresetKind
    let page: String
    let request: SettingsRequest
    let answers: LinkedHashMap<String, Bool>
    /// The overrides of an object or of the plate the request carried.
    var model = ModelSettingsRequest()
}

private final class FakeEditor: PresetSettingsEditor, @unchecked Sendable {
    private let answer: (EditorRequest) -> PresetSettingsOutcome
    var requests: [EditorRequest] = []

    init(
        _ answer: @escaping (EditorRequest) -> PresetSettingsOutcome = { _ in
            .success(PresetSettingsOutcome.Success(settings: PresetSettingsTabsTests.standard, notices: []))
        }
    ) {
        self.answer = answer
    }

    private func run(
        _ kind: PresetKind,
        _ page: String,
        _ request: SettingsRequest,
        _ answers: LinkedHashMap<String, Bool>,
        _ model: ModelSettingsRequest = ModelSettingsRequest()
    ) -> PresetSettingsOutcome {
        let call = EditorRequest(kind: kind, page: page, request: request, answers: answers, model: model)
        requests.append(call)
        return answer(call)
    }

    func settingsTab(kind: PresetKind) async -> SettingsTabOutcome {
        var tab = PresetSettingsTabsTests.tab
        tab.kind = kind
        return .success(SettingsTabOutcome.Success(tab: tab))
    }

    func settings(kind: PresetKind, page: String, answers: LinkedHashMap<String, Bool>, model: ModelSettingsRequest) async -> PresetSettingsOutcome {
        run(kind, page, .describe, answers, model)
    }

    func changeSetting(
        kind: PresetKind,
        page: String,
        id: String,
        text: String,
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome { run(kind, page, .change(SettingsRequest.Change(id: id, text: text)), answers, model) }

    func resetSettings(
        kind: PresetKind,
        page: String,
        ids: [String],
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome { run(kind, page, .reset(SettingsRequest.Reset(ids: ids)), answers, model) }

    func pasteModelSettings(clipboard: ModelSettings, target: ModelSettings, parent: ModelSettings?) async -> ModelSettingsOutcome {
        .failure(ModelSettingsOutcome.Failure(message: "not used"))
    }

    func defaultLayerConfig(objectSettings: ModelSettings) async -> ModelSettingsOutcome { .failure(ModelSettingsOutcome.Failure(message: "not used")) }

    func setSettingOverride(kind: PresetKind, page: String, id: String, enabled: Bool, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
        run(kind, page, .setOverride(SettingsRequest.SetOverride(id: id, enabled: enabled)), answers)
    }

    func setCompatiblePresets(kind: PresetKind, page: String, key: String, presets: [String], answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
        run(kind, page, .setCompatible(SettingsRequest.SetCompatible(key: key, presets: presets)), answers)
    }

    func compatiblePresetChoices(kind: PresetKind, key: String) async -> PresetNamesOutcome { .failure(PresetNamesOutcome.Failure(message: "not used")) }

    func searchCatalog() async -> SearchCatalogOutcome { .failure(SearchCatalogOutcome.Failure(message: "no catalogue")) }

    func printerConnection() async -> PrinterConnectionOutcome { .failure(PrinterConnectionOutcome.Failure(message: "no printer")) }

    func savePrinterConnection(settings: ModelSettings, name: String) async -> PresetSettingsOutcome {
        .failure(PresetSettingsOutcome.Failure(message: "no printer"))
    }

    func importPresets(paths: [String], answers: LinkedHashMap<String, ConfigOverwriteAnswer>) async -> ConfigTransferOutcome {
        .failure(ConfigTransferOutcome.Failure(message: "no import"))
    }

    func configExportOptions(kind: ConfigExportKind) async -> ConfigExportOptionsOutcome { .failure(ConfigExportOptionsOutcome.Failure(message: "no export")) }

    func exportConfigs(kind: ConfigExportKind, names: [String], directory: String) async -> ConfigTransferOutcome {
        .failure(ConfigTransferOutcome.Failure(message: "no export"))
    }

    func presetBundles() async -> PresetBundlesOutcome { .failure(PresetBundlesOutcome.Failure(message: "no bundles")) }

    func deletePresetBundle(id: String) async -> PresetBundlesOutcome { .failure(PresetBundlesOutcome.Failure(message: "no bundles")) }

    func comparePresets(left: ComparedPresets, right: ComparedPresets, showAll: Bool) async -> PresetComparisonOutcome {
        .failure(PresetComparisonOutcome.Failure(message: "no comparison"))
    }

    func gcodePlaceholders(kind: PresetKind, key: String) async -> GcodePlaceholdersOutcome {
        .failure(GcodePlaceholdersOutcome.Failure(message: "no placeholders"))
    }

    func gcodePlaceholder(key: String, presets: Bool) async -> GcodePlaceholderInfo { GcodePlaceholderInfo(label: [], type: "", description: [], undefined: true) }

    func editCustomGcode(kind: PresetKind, page: String, key: String, value: String, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
        run(kind, page, .editCustomGcode(SettingsRequest.EditCustomGcode(key: key, gcode: value)), answers)
    }

    func setRammingParameters(kind: PresetKind, page: String, parameters: String, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
        run(kind, page, .setRammingParameters(SettingsRequest.SetRammingParameters(parameters: parameters)), answers)
    }

    func bedShape() async -> BedShapeOutcome { .failure(BedShapeOutcome.Failure(message: "no bed shape")) }

    func setBedShape(shape: BedShape, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
        .failure(PresetSettingsOutcome.Failure(message: "no bed shape"))
    }

    func setSettingsMode(kind: PresetKind, mode: SettingsMode, model: ModelSettingsRequest) async -> PresetSettingsOutcome {
        run(kind, "", .setMode(SettingsRequest.SetMode(mode: mode)), [:], model)
    }

    func setSettingsVariant(
        kind: PresetKind,
        page: String,
        variant: Int,
        answers: LinkedHashMap<String, Bool>,
        model: ModelSettingsRequest
    ) async -> PresetSettingsOutcome { run(kind, page, .setVariant(SettingsRequest.SetVariant(variant: variant)), answers, model) }

    func settingTooltip(kind: PresetKind, id: String) async -> [OrcaText] { [OrcaText(msgid: id)] }

    func checkPresetName(kind: PresetKind, name: String) async -> PresetNameOutcome { .failure(PresetNameOutcome.Failure(message: "not used")) }

    func savePreset(kind: PresetKind, name: String, detach: Bool, saveToProject: Bool, unticked: [String]) async -> PresetSettingsOutcome {
        run(kind, "", .save(SettingsRequest.Save(save: PresetSave(name: name, toProject: saveToProject, detach: detach), unticked: unticked)), [:])
    }

    func syncExtruders(kind: PresetKind, page: String, copies: [ExtruderCopy], answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome {
        run(kind, page, .syncExtruders(SettingsRequest.SyncExtruders(copies: copies)), answers)
    }

    func deletePreset(kind: PresetKind, answers: LinkedHashMap<String, Bool>) async -> PresetSettingsOutcome { run(kind, "", .delete, answers) }
}

private final class FakePresetManager: PresetManager, @unchecked Sendable {
    var described = 0

    func presets() async -> PresetsOutcome {
        described += 1
        var presets = PresetSettingsTabsTests.presets
        presets.processes = [PresetListItem(name: "process", label: "* process", group: .system, subgroup: "", selected: true)]
        return .success(PresetsOutcome.Success(presets: presets))
    }

    func selectPreset(choice: PresetChoice, answers: [PresetChangeAnswer]) async -> PresetsOutcome { .failure(PresetsOutcome.Failure(message: "not used")) }

    func transferPresetOptions(kind: PresetKind, from: String, to: String, options: [String]) async -> PresetsOutcome {
        .failure(PresetsOutcome.Failure(message: "not used"))
    }

    func createFilamentOptions(type: String, baseFilament: String) async -> CreateFilamentOptionsOutcome {
        .failure(CreateFilamentOptionsOutcome.Failure(message: "not used"))
    }

    func createFilament(request: CreateFilamentRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        .failure(PresetCreationOutcome.Failure(message: "not used"))
    }

    func customFilaments() async -> CustomFilamentsOutcome { .failure(CustomFilamentsOutcome.Failure(message: "not used")) }

    func filamentPresets(filamentId: String) async -> FilamentPresetsOutcome { .failure(FilamentPresetsOutcome.Failure(message: "not used")) }

    func deleteFilamentPreset(preset: String, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        .failure(PresetCreationOutcome.Failure(message: "not used"))
    }

    func createPrinterOptions(request: CreatePrinterRequest) async -> CreatePrinterOptionsOutcome {
        .failure(CreatePrinterOptionsOutcome.Failure(message: "not used"))
    }

    func checkPrinterPage(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        .failure(PresetCreationOutcome.Failure(message: "not used"))
    }

    func createPrinter(request: CreatePrinterRequest, answers: LinkedHashMap<String, Bool>) async -> PresetCreationOutcome {
        .failure(PresetCreationOutcome.Failure(message: "not used"))
    }

    func addFilament(color: String?, preset: String?) async -> PresetsOutcome { .failure(PresetsOutcome.Failure(message: "not used")) }

    func removeFilament(index: Int) async -> PresetsOutcome { .failure(PresetsOutcome.Failure(message: "not used")) }

    func selectFilament(index: Int, name: ProfileId, action: PresetChangeAction) async -> PresetsOutcome {
        .failure(PresetsOutcome.Failure(message: "not used"))
    }

    func setFilamentColor(index: Int, colors: [String], gradient: Bool) async -> PresetsOutcome { .failure(PresetsOutcome.Failure(message: "not used")) }

    func setupPrinters() async -> SetupPrintersOutcome { .failure(SetupPrintersOutcome.Failure(message: "not used")) }

    func setupFilaments(models: [String]) async -> SetupFilamentsOutcome { .failure(SetupFilamentsOutcome.Failure(message: "not used")) }

    func applySetup(models: [String], filaments: [String], keepChanges: Bool, unticked: LinkedHashMap<PresetKind, [String]>) async -> PresetsOutcome {
        .failure(PresetsOutcome.Failure(message: "not used"))
    }

    func applyDefaultSetup() async -> PresetsOutcome { .failure(PresetsOutcome.Failure(message: "not used")) }
}

/// A change of the flushing volumes the tab asked for: the Kotlin test's pair of the change and the filament.
private struct FlushUpdate: Equatable {
    let change: FlushVolumesChange
    let index: Int

    init(_ change: FlushVolumesChange, _ index: Int) {
        self.change = change
        self.index = index
    }
}

/// A local of the Kotlin test that its lambdas change.
private final class Box<Value>: @unchecked Sendable {
    var value: Value

    init(_ value: Value) {
        self.value = value
    }
}

private extension PlateObject.CalibrationCube {
    /// Kotlin's CalibrationCube is a PlateObject, whose mesh the tests read.
    var mesh: ScenePath { PlateObject.calibrationCube(self).mesh }
}

private extension LinkedHashMap where Key == PresetKind, Value == SettingsTabState {
    /// Kotlin's getValue(): the tab, or an error.
    func getValue(_ kind: PresetKind) throws -> SettingsTabState {
        try #require(self[kind])
    }
}

private extension Array {
    /// Kotlin's single(): the one element, or an error.
    func single() throws -> Element {
        try #require(count == 1 ? first : nil)
    }
}

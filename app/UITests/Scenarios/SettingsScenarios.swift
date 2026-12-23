import XCTest

/// The status table's rows of stage M4 that edit profiles and settings, as the
/// Android version checked them on a phone: the process tab in the sidebar,
/// the filament and printer tabs on their page, the settings of objects and of
/// the plate, the object list, search, comparison, and the import and export
/// of configurations. A setting is judged by what it does to the plate's
/// slice: the preview's layers and the G-code the slice wrote.
///
/// The printer is the Setup Wizard's Generic Klipper Printer (0.4 nozzle,
/// 250 × 250 mm, layer heights 0.08–0.32 mm) with Generic PLA and 0.20mm
/// Standard @MyKlipper. An iPad runs the scenarios in landscape, where the
/// sidebar docks and the dialogs stand in the middle of the window; a phone
/// runs them in portrait, with the sidebar as a drawer.
final class SettingsScenarios: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { SettingsScenarioDriver.orient() }
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    /// Row 44, the process settings in the sidebar: the mode switch, a changed
    /// value and its marks, OrcaSlicer's checks of the layer height, a
    /// tooltip, saving under a checked name and deleting.
    @MainActor
    func testProcessSettingsValues() throws {
        let driver = SettingsScenarioDriver(self)
        // What a run that stopped half way left.
        try? SettingsScenarioFiles.removeUserPreset("process", "Orcinus test")
        driver.launch()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.snapshot("44-01-expert")

        // A changed value: its label's colour (on the screenshot), its undo
        // button, the preset's "*" and the button that resets every change.
        driver.setValue("Layer height", "0.3")
        driver.waitFor(driver.button("Undo the change of “Layer height”"))
        driver.waitFor(driver.button(startingWith: "* 0.20mm Standard"))
        XCTAssertTrue(driver.button("Click to reset all settings to the last saved preset.").exists)
        driver.snapshot("44-02-modified")

        // Tab::on_value_change(): a layer height of 0 is set to the printer's
        // smallest, one above its largest asks, and stays when the question is
        // ignored (OrcaSlicer 2.4.2 set it to the largest then).
        driver.setValue("Layer height", "0")
        driver.answer(containing: "Layer height is too small", "OK")
        driver.expectValue(of: "Layer height", "0.08")
        driver.setValue("Layer height", "0.35")
        driver.answer(containing: "Adjust to the set range automatically?", "Ignore", snapshot: "44-03-question")
        driver.expectValue(of: "Layer height", "0.35")
        driver.setValue("Layer height", "0.36")
        driver.answer(containing: "Adjust to the set range automatically?", "Adjust")
        driver.expectValue(of: "Layer height", "0.32")
        driver.snapshot("44-04-adjusted")

        // A tap on the label shows its tooltip: the parameter's name and default.
        driver.tapLabel("Layer height")
        let tooltip = driver.text(containing: "parameter name: layer_height")
        driver.waitFor(tooltip)
        XCTAssertTrue(tooltip.label.contains("Default: 0.2mm"), tooltip.label)
        driver.snapshot("44-05-tooltip")
        driver.tap(driver.button("OK"))
        driver.waitUntil(tooltip, "exists == false", 10)

        // Save as: a name with characters Orca does not allow leaves OK off.
        driver.tapButton("Save current Process")
        driver.waitFor(driver.app.staticTexts["Save Process as"])
        driver.typeInField(below: driver.app.staticTexts["Save Process as"], "Orcinus:test")
        driver.waitFor(driver.text(containing: "Name is invalid"))
        XCTAssertFalse(driver.dialogButton("OK").isEnabled, "An invalid name cannot be saved")
        driver.snapshot("44-06-invalid-name")
        driver.typeInField(below: driver.app.staticTexts["Save Process as"], "Orcinus test")
        driver.waitUntil(driver.dialogButton("OK"), "isEnabled == true")
        driver.dialogButton("OK").tap()
        driver.waitFor(driver.button("Orcinus test"))
        driver.snapshot("44-07-saved")

        // Delete, with OrcaSlicer's question: the plate goes back to the system preset.
        driver.tapButton("Delete this preset")
        driver.answer(containing: "the selected preset?", "Yes", snapshot: "44-08-delete")
        driver.waitFor(driver.button("0.20mm Standard @MyKlipper"))
        XCTAssertEqual(driver.value(of: "Layer height"), "0.2")
    }

    /// Row 44, the rows that come and go with values: no infill hides its
    /// pattern, direction and anchors, Lightning shows its own rows, and an
    /// open combo box takes a value from its list.
    @MainActor
    func testProcessSettingsRows() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.openPage("Strength")
        driver.setValue("Sparse infill density", "0")
        driver.waitUntil(driver.button("Sparse infill pattern"), "exists == false")
        XCTAssertFalse(driver.button("Sparse infill anchor length").exists)
        driver.snapshot("44-09-no-infill")
        driver.tapButton("Undo the change of “Sparse infill density”")
        driver.waitFor(driver.button("Sparse infill pattern"))
        // Lightning shows its own rows.
        driver.choose("Sparse infill pattern", "Lightning")
        driver.waitFor(driver.button("Prune angle"))
        XCTAssertTrue(driver.button("Straightening angle").exists)
        XCTAssertTrue(driver.button("Lightning overhang angle").exists)
        // An open combo box: the value picked from its list.
        driver.chooseFromValues("Sparse infill anchor length", "0 (no open anchors)")
        driver.waitFor(driver.button("Undo the change of “Sparse infill anchor length”"))
        XCTAssertEqual(driver.value(of: "Sparse infill anchor length"), "0")
        driver.snapshot("44-10-lightning")
        driver.resetAllChanges()
    }

    /// Row 44, the settings in the slice: spiral vase mode asks to change what
    /// it needs and slices into 101 layers with its settings in the G-code, a
    /// reset in the preview takes the slice away, and a layer height of
    /// 0.3 mm slices into 67 layers.
    @MainActor
    func testProcessSettingsSlice() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.openPage("Others")
        driver.toggle("Spiral vase")
        driver.answer(containing: "Spiral mode only works when wall loops is 1", "Yes", snapshot: "44-11-vase-question")
        driver.waitFor(driver.button("Smooth Spiral"))
        driver.snapshot("44-12-vase")
        let started = Date()
        driver.slice()
        XCTAssertEqual(driver.layerCount(), 101)
        let vase = try SettingsScenarioFiles.gcode(since: started)
        for line in ["; spiral_mode = 1", "; wall_loops = 1", "; top_shell_layers = 0", "; sparse_infill_density = 0%"] {
            XCTAssertTrue(vase.contains("\n" + line + "\n"), "The G-code has \(line)")
        }
        XCTAssertEqual(vase.components(separatedBy: ";LAYER_CHANGE").count - 1, 101)
        driver.snapshot("44-13-vase-sliced")

        // A reset in the preview takes the slice away.
        driver.openSidebar()
        driver.resetAllChanges()
        driver.closeSidebar()
        driver.waitUntil(driver.app.descendants(matching: .any)["Layer slider"], "exists == false")
        driver.snapshot("44-14-reset-in-preview")

        // A layer height of 0.3 mm: 67 layers.
        driver.openSidebar()
        driver.openPage("Quality")
        driver.setValue("Layer height", "0.3")
        let thick = Date()
        driver.slice()
        XCTAssertEqual(driver.layerCount(), 67)
        let gcode = try SettingsScenarioFiles.gcode(since: thick)
        XCTAssertTrue(gcode.contains("\n; layer_height = 0.3\n"))
        XCTAssertEqual(gcode.components(separatedBy: ";LAYER_CHANGE").count - 1, 67)
        driver.snapshot("44-15-layer-height-sliced")
        driver.openSidebar()
        driver.resetAllChanges()
    }

    /// Row 45, the filament and printer tabs on their pages: the printer's
    /// pages (fewer in the simple mode) and its printable space, the
    /// filament's pages, an override switched on, the compatible printers'
    /// list, and OrcaSlicer's dialog of unsaved changes on a preset change:
    /// Save under a name it offers, Transfer to a filament of the same type
    /// (none to another type, as Tab::select_preset() decides), Discard, and
    /// the saved preset deleted.
    @MainActor
    func testFilamentAndPrinterSettings() throws {
        let driver = SettingsScenarioDriver(self)
        // What a run that stopped half way left.
        try? SettingsScenarioFiles.removeUserPreset("filament", "Generic PLA @System - Copy")
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")

        // The printer: TabPrinter's pages, and the printable space of the Klipper printer.
        driver.openPresetPage(0, "Machine")
        let printerPages = driver.pageTitles(besides: "Basic information")
        for page in ["Basic information", "Machine G-code", "Multimaterial", "Extruder", "Motion ability", "Notes"] {
            XCTAssertTrue(printerPages.contains(page), "The printer has the page \(page): \(printerPages)")
        }
        XCTAssertEqual(driver.value(of: "Printable height"), "250")
        XCTAssertTrue(driver.button("Set ...").exists, "The printable area is set in its dialog")
        driver.snapshot("45-01-printer-expert")
        driver.chooseMode("Simple")
        let simplePages = driver.pageTitles(besides: "Basic information")
        XCTAssertLessThan(simplePages.count, printerPages.count, "The simple mode shows fewer pages: \(simplePages)")
        driver.snapshot("45-02-printer-simple")
        driver.chooseMode("Expert")
        driver.closePage("Machine")

        // The filament: TabFilament's pages.
        driver.openPresetPage(1, "Filament")
        let filamentPages = driver.pageTitles(besides: "Filament")
        for page in ["Filament", "Cooling", "Setting Overrides", "Advanced", "Multimaterial", "Dependencies", "Notes"] {
            XCTAssertTrue(filamentPages.contains(page), "The filament has the page \(page): \(filamentPages)")
        }
        // An override shows the printer's value until its switch is on.
        driver.openPage("Setting Overrides")
        let length = driver.app.switches["Override “Length”"]
        driver.waitFor(length)
        XCTAssertEqual(driver.value(of: "Length"), "0.8")
        driver.tap(length)
        driver.waitFor(driver.button("Undo the change of “Length”"))
        driver.waitFor(driver.button("* Generic PLA @System"))
        XCTAssertTrue(driver.button("Click to reset all settings to the last saved preset.").exists)
        driver.snapshot("45-03-override")

        // The compatible printers: all, and a list of each with its check box.
        driver.openPage("Dependencies")
        driver.tap(driver.button("All"))
        let printers = driver.app.navigationBars["Compatible printers"]
        driver.waitFor(printers)
        XCTAssertTrue(driver.app.switches["All"].exists)
        XCTAssertTrue(driver.app.switches["MyKlipper 0.4 nozzle"].exists)
        driver.snapshot("45-04-compatible-printers")
        driver.tap(printers.buttons["Cancel"])

        // Another type of filament: Save, Discard and Cancel, no Transfer.
        let changes = driver.app.navigationBars["Transfer or discard changes"]
        driver.choosePreset("* Generic PLA @System", "Generic PLA-CF @System")
        driver.waitFor(changes)
        // 2.5.3 lists the changes under their page and group.
        driver.waitFor(driver.app.staticTexts["Setting Overrides"])
        XCTAssertTrue(driver.app.staticTexts["Retraction"].exists)
        XCTAssertTrue(driver.app.staticTexts["Length"].exists)
        XCTAssertTrue(driver.button("Save").exists)
        XCTAssertFalse(driver.button("Transfer").exists, "PLA-CF is another type of filament")
        driver.snapshot("45-05-unsaved-changes")
        driver.tap(driver.button("Save"))
        driver.waitFor(driver.app.staticTexts["Save Filament as"])
        XCTAssertEqual(driver.app.textFields.allElementsBoundByIndex.last?.value as? String, "Generic PLA @System - Copy")
        driver.snapshot("45-06-save-copy")
        driver.tap(driver.dialogButton("OK"))
        driver.waitFor(driver.button("Generic PLA-CF @System"))

        // The saved copy, changed, transfers its change to a filament of its type.
        driver.choosePreset("Generic PLA-CF @System", "Generic PLA @System - Copy")
        driver.waitFor(driver.button("Generic PLA @System - Copy"))
        driver.openPage("Setting Overrides")
        driver.tap(driver.app.switches["Override “Z-hop height”"])
        driver.waitFor(driver.button("* Generic PLA @System - Copy"))
        driver.choosePreset("* Generic PLA @System - Copy", "Generic PLA @System")
        driver.waitFor(changes)
        driver.waitFor(driver.button("Transfer"))
        driver.snapshot("45-07-transfer")
        driver.tap(driver.button("Transfer"))
        driver.waitFor(driver.button("* Generic PLA @System"))
        XCTAssertEqual(driver.app.switches["Override “Z-hop height”"].value as? String, "1", "The change went over")
        XCTAssertEqual(driver.app.switches["Override “Length”"].value as? String, "0", "Only the change went over")
        driver.snapshot("45-08-transferred")

        // Discard leaves the change behind.
        driver.choosePreset("* Generic PLA @System", "Generic PLA-CF @System")
        driver.waitFor(changes)
        driver.tap(changes.buttons["Discard"])
        driver.waitFor(driver.button("Generic PLA-CF @System"))

        // The saved preset goes with OrcaSlicer's question.
        driver.choosePreset("Generic PLA-CF @System", "Generic PLA @System - Copy")
        driver.tapButton("Delete this preset")
        driver.answer(containing: "the selected preset?", "Yes", snapshot: "45-09-delete")
        driver.waitFor(driver.button("Generic PLA @System"))
        XCTAssertFalse(driver.button("Generic PLA @System - Copy").exists)
        driver.closePage("Filament")
    }

    /// Row 47, the settings of an object and of the plate: the Objects side of
    /// the sidebar, the object's Frequent page with a changed value marked,
    /// the plate's own settings, and the object's layer height in the slice.
    @MainActor
    func testObjectAndPlateSettings() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.showObjects()
        driver.waitFor(driver.row("Plate 1"))
        driver.waitUntil(driver.row("Test cube 20 mm"), "isSelected == true", 10)
        // TabPrintModel: the Frequent page first, with the object's settings of the process.
        driver.waitUntil(driver.button("Frequent"), "isSelected == true", 10)
        for setting in ["Layer height", "Sparse infill density", "Wall loops", "Enable support"] {
            XCTAssertTrue(driver.label(setting).exists, "The Frequent page has \(setting)")
        }
        driver.toggle("Enable support")
        driver.waitFor(driver.button("Undo the change of “Enable support”"))
        driver.setValue("Layer height", "0.3")
        driver.waitFor(driver.button("Undo the change of “Layer height”"))
        driver.snapshot("47-01-object-settings")

        // TabPrintPlate: the plate's own page.
        driver.tapRow("Plate 1")
        driver.waitUntil(driver.row("Plate 1"), "isSelected == true", 10)
        driver.waitFor(driver.label("Bed type"))
        driver.snapshot("47-02-plate-settings")

        // The object's layer height slices the cube into 67 layers.
        let started = Date()
        driver.slice()
        XCTAssertEqual(driver.layerCount(), 67)
        let gcode = try SettingsScenarioFiles.gcode(since: started)
        XCTAssertEqual(gcode.components(separatedBy: ";LAYER_CHANGE").count - 1, 67)
        driver.snapshot("47-03-sliced")

        // reset_model_config(): the button beside the switch takes the object's settings away.
        driver.openSidebar()
        driver.tapRow("Test cube 20 mm")
        driver.tapButton("Click the icon to reset all settings of the object")
        driver.waitUntil(driver.button("Undo the change of “Layer height”"), "exists == false", 10)
        XCTAssertEqual(driver.value(of: "Layer height"), "0.2")
        driver.showObjects(false)
    }

    /// Row 48, the object list: the plate's row and its objects, the
    /// printable check box that leaves a copy out of the slice, the row of an
    /// object's own settings, and Delete from the row's menu.
    @MainActor
    func testObjectList() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.showObjects()
        driver.waitFor(driver.row("Test cube 20 mm", 1))
        XCTAssertTrue(driver.row("Plate 1").exists)
        XCTAssertTrue(driver.row("Outside").exists)

        // ModelInstance::printable: the second cube stays on the plate and out of the slice.
        let check = try XCTUnwrap(driver.printable("Test cube 20 mm", 1), "The second cube has its check box")
        XCTAssertEqual(check.value, "1")
        driver.tap(at: CGPoint(x: check.frame.midX, y: check.frame.midY))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(driver.printable("Test cube 20 mm", 1)?.value, "0")
        driver.closeSidebar()
        driver.snapshot("48-01-unprintable")
        let started = Date()
        driver.slice()
        XCTAssertEqual(driver.layerCount(), 100)
        let gcode = try SettingsScenarioFiles.gcode(since: started)
        XCTAssertEqual(gcode.components(separatedBy: "EXCLUDE_OBJECT_DEFINE").count - 1, 1, "One cube is printed")
        driver.snapshot("48-02-sliced")

        // An object's own settings: the lock on its row (ObjectDataViewModelNode::set_action_icon()),
        // and the Objects side of the switch in the colour of a modified value.
        driver.showTab("Prepare")
        driver.openSidebar()
        driver.tapRow("Test cube 20 mm", 0)
        driver.toggle("Enable support")
        driver.waitFor(driver.button("Undo the change of “Enable support”"))
        XCTAssertEqual(driver.lockCount(), 1, "The cube's row has the lock of its settings")
        driver.snapshot("48-03-object-settings-lock")

        // Delete from the row's menu, which opens over Prepare alone
        // (ObjectList::show_context_menu()): the selection goes to the plate, and its settings show.
        driver.pressRow("Test cube 20 mm", 1)
        driver.snapshot("48-04-menu")
        driver.pickMenuItem("Delete")
        driver.waitUntil(driver.row("Test cube 20 mm", 1), "exists == false", 10)
        driver.waitUntil(driver.row("Plate 1"), "isSelected == true", 10)
        driver.waitFor(driver.label("Bed type"))
        driver.snapshot("48-05-deleted")
        driver.showObjects(false)
    }

    /// Row 49, several objects selected: the list's button that picks several,
    /// a value written to all of them, and a value they disagree on shown empty.
    @MainActor
    func testMultipleSelection() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.showObjects()

        // The first cube alone gets a layer height of its own.
        driver.tapRow("Test cube 20 mm", 0)
        driver.setValue("Layer height", "0.3")
        driver.waitFor(driver.button("Undo the change of “Layer height”"))

        // Both picked: support goes to both of them.
        driver.tapButton("Select multiple objects")
        driver.tapRow("Test cube 20 mm", 1)
        driver.waitUntil(driver.row("Test cube 20 mm", 0), "isSelected == true", 10)
        driver.waitUntil(driver.row("Test cube 20 mm", 1), "isSelected == true", 10)
        driver.snapshot("49-01-both-selected")
        // TabPrintModel's m_null_keys: the layer heights differ and show no value; the rest is shared.
        XCTAssertEqual(driver.value(of: "Layer height") ?? "", "")
        XCTAssertEqual(driver.value(of: "Sparse infill density"), "15")
        XCTAssertEqual(driver.value(of: "Wall loops"), "3")
        driver.toggle("Enable support")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(driver.lockCount(), 2, "Both cubes have settings of their own")
        driver.snapshot("49-02-support-for-both")
        driver.tapButton("Select multiple objects")
    }

    /// Row 50, the instances of an object: the toolbar's Add instance, the
    /// list's rows of each instance with its check box, and both printed.
    @MainActor
    func testInstances() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        let single = Date()
        driver.slice()
        let one = SettingsScenarioFiles.filamentLength(try SettingsScenarioFiles.gcode(since: single))

        driver.showTab("Prepare")
        driver.tapToolbar("Add instance")
        driver.openSidebar()
        driver.showObjects()
        driver.waitFor(driver.row("Instance 2"))
        XCTAssertTrue(driver.row("Instance 1").exists)
        XCTAssertNotNil(driver.printable("Instance 1"))
        XCTAssertNotNil(driver.printable("Instance 2"))
        driver.snapshot("50-01-instances")
        let double = Date()
        driver.slice()
        let gcode = try SettingsScenarioFiles.gcode(since: double)
        XCTAssertEqual(gcode.components(separatedBy: "EXCLUDE_OBJECT_DEFINE").count - 1, 2, "Both instances are printed")
        let two = SettingsScenarioFiles.filamentLength(gcode)
        XCTAssertEqual(two / max(one, 1), 2, accuracy: 0.1, "Twice the filament: \(one) mm, then \(two) mm")
        driver.snapshot("50-02-sliced")
    }

    /// Row 51, the parts of an object: a negative part and a modifier from
    /// the object's menu with their shapes, the object's own mesh in a row of
    /// its own, the slice with the part, a part's settings, and its menu's Delete.
    @MainActor
    func testParts() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        let whole = Date()
        driver.slice()
        let cube = SettingsScenarioFiles.filamentLength(try SettingsScenarioFiles.gcode(since: whole))
        XCTAssertGreaterThan(cube, 0)

        driver.showTab("Prepare")
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.showObjects()
        driver.pressRow("Test cube 20 mm")
        driver.pickMenuItem("Add negative part")
        driver.tap(driver.button("Cube"))
        driver.app.acceptPrimitiveSize()
        // ObjectList::load_generic_subobject(): the part is named after its shape,
        // and Orca says where the modifier's settings are edited.
        driver.answerInfo("Switch to per-object setting mode to edit modifier settings.")
        let negative = driver.row("Generic-Cube")
        driver.waitFor(negative)
        // The object's own mesh has a row of its own once it has parts.
        XCTAssertTrue(driver.row("Test cube 20 mm", 1).exists)
        driver.closeSidebar()
        driver.snapshot("51-01-negative-part")

        // ObjectList::load_generic_subobject() pictures the new part on the right
        // side of the object, where it takes nothing out of it until it is moved:
        // the plate slices with it, into the whole cube.
        let cut = Date()
        driver.slice()
        XCTAssertEqual(driver.layerCount(), 100)
        let sliced = SettingsScenarioFiles.filamentLength(try SettingsScenarioFiles.gcode(since: cut))
        XCTAssertEqual(sliced, cube, accuracy: 1, "The part beside the cube takes nothing out of it")
        driver.snapshot("51-02-negative-sliced")
        driver.showTab("Prepare")

        // A modifier: its settings are the region's, with the object's values.
        driver.openSidebar()
        driver.pressRow("Test cube 20 mm")
        driver.pickMenuItem("Add modifier")
        driver.tap(driver.button("Cylinder"))
        driver.app.acceptPrimitiveSize()
        driver.answerInfo("Switch to per-object setting mode to edit modifier settings.")
        let modifier = driver.row("Generic-Cylinder")
        driver.waitFor(modifier)
        driver.tapRow("Generic-Cylinder")
        driver.waitUntil(driver.button("Frequent"), "isSelected == true", 10)
        XCTAssertTrue(driver.label("Sparse infill density").exists)
        XCTAssertTrue(driver.label("Wall loops").exists)
        XCTAssertFalse(driver.label("Layer height").exists, "A part has no layer height of its own")
        driver.setValue("Wall loops", "5")
        driver.waitFor(driver.button("Undo the change of “Wall loops”"))
        XCTAssertEqual(driver.lockCount(), 1, "The modifier has settings of its own")
        driver.snapshot("51-03-modifier-settings")
        driver.tapButton("Undo the change of “Wall loops”")
        driver.waitUntil(driver.button("Undo the change of “Wall loops”"), "exists == false", 10)
        XCTAssertEqual(driver.value(of: "Wall loops"), "3")
        XCTAssertEqual(driver.lockCount(), 0)

        // Delete from the part's menu.
        driver.pressRow("Generic-Cylinder")
        driver.pickMenuItem("Delete")
        driver.waitUntil(modifier, "exists == false", 10)
        driver.snapshot("51-04-modifier-deleted")
    }

    /// Row 52, height ranges: the object's Height range Modifier, a range's
    /// own layer height in the slice, Edit heights, Add range after and Delete.
    @MainActor
    func testHeightRanges() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.showObjects()
        driver.pressRow("Test cube 20 mm")
        driver.pickMenuItem("Height Range Modifier")
        let range = driver.row("Range 0.00-2.00 (mm)")
        driver.waitFor(range)
        XCTAssertTrue(driver.row("Layers").exists)
        driver.tapRow("Range 0.00-2.00 (mm)")
        driver.setValue("Layer height", "0.1")
        driver.waitFor(driver.button("Undo the change of “Layer height”"))
        driver.snapshot("52-01-range")
        driver.slice()
        XCTAssertEqual(driver.layerCount(), 109)
        driver.snapshot("52-02-sliced")

        // Edit heights: the sheet with the range's bottom and top.
        driver.showTab("Prepare")
        driver.openSidebar()
        driver.pressRow("Range 0.00-2.00 (mm)")
        driver.pickMenuItem("Edit heights")
        driver.waitFor(driver.button("Apply"))
        driver.typeInRow(driver.app.staticTexts["Top"], "5")
        driver.snapshot("52-03-edit-heights")
        driver.tap(driver.button("Apply"))
        driver.waitFor(driver.row("Range 0.00-5.00 (mm)"))
        // Add range after: the next 2 mm.
        driver.pressRow("Range 0.00-5.00 (mm)")
        driver.pickMenuItem("Add range after")
        driver.waitFor(driver.row("Range 5.00-7.00 (mm)"))
        driver.snapshot("52-04-range-after")
        driver.pressRow("Range 5.00-7.00 (mm)")
        driver.pickMenuItem("Delete")
        driver.waitUntil(driver.row("Range 5.00-7.00 (mm)"), "exists == false", 10)
        XCTAssertTrue(driver.row("Range 0.00-5.00 (mm)").exists)
    }

    /// Row 53, the bed shape: the printer's printable area set in BedShapeDialog,
    /// a rectangle of another size kept by the printer and drawn by the 3D view,
    /// a circle, and Reset all changes back to the printer's own.
    @MainActor
    func testBedShape() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.openPresetPage(0, "Machine")
        driver.tapButton("Set ...")
        let dialog = driver.app.navigationBars["Bed Shape"]
        driver.waitFor(dialog)
        driver.waitUntil(driver.button("Rectangular"), "isSelected == true", 10)
        XCTAssertEqual(driver.rowFields(driver.app.staticTexts["Size"]).map(\.value), ["250", "250"])
        XCTAssertEqual(driver.rowFields(driver.app.staticTexts["Origin"]).map(\.value), ["0", "0"])
        driver.snapshot("53-01-bed-shape")

        // A rectangle of 200 × 180 mm; the keyboard moves the sheet, so each field is found anew.
        for (index, value) in ["200", "180"].enumerated() {
            let field = driver.rowFields(driver.app.staticTexts["Size"])[index]
            driver.replaceText(at: field.frame, holding: field.value ?? "", with: value)
            Thread.sleep(forTimeInterval: 0.5)
        }
        driver.snapshot("53-02-rectangle")
        driver.tap(dialog.buttons["OK"])
        driver.waitUntil(dialog, "exists == false", 10)
        driver.tapButton("Set ...")
        driver.waitFor(dialog)
        XCTAssertEqual(driver.rowFields(driver.app.staticTexts["Size"]).map(\.value), ["200", "180"], "The printer keeps the size")
        driver.tap(dialog.buttons["Cancel"])
        driver.waitUntil(dialog, "exists == false", 10)
        driver.closePage("Machine")
        driver.snapshot("53-03-plate-200x180")

        // A circle of 200 mm.
        driver.openPresetPage(0, "Machine")
        driver.tapButton("Set ...")
        driver.waitFor(dialog)
        driver.tap(driver.button("Circular"))
        let diameter = driver.rowFields(driver.app.staticTexts["Diameter"])
        XCTAssertEqual(diameter.count, 1)
        if let field = diameter.first { driver.replaceText(at: field.frame, holding: field.value ?? "", with: "200") }
        driver.snapshot("53-04-circle")
        driver.tap(dialog.buttons["OK"])
        driver.waitUntil(dialog, "exists == false", 10)
        driver.closePage("Machine")
        driver.snapshot("53-05-round-plate")

        // Reset all changes: the printer's own rectangle.
        driver.openPresetPage(0, "Machine")
        driver.resetAllChanges()
        driver.tapButton("Set ...")
        driver.waitFor(dialog)
        driver.waitUntil(driver.button("Rectangular"), "isSelected == true", 10)
        XCTAssertEqual(driver.rowFields(driver.app.staticTexts["Size"]).map(\.value), ["250", "250"])
        driver.tap(dialog.buttons["Cancel"])
        driver.closePage("Machine")
        driver.snapshot("53-06-plate-reset")
    }

    /// Row 54, the search of the settings: each tab's search finds a query
    /// among its own settings (Plater::search(false, m_type)): the process's
    /// in the sidebar, the filament's and the printer's on their pages; a
    /// setting found opens on its page, which scrolls to it.
    @MainActor
    func testSettingsSearch() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        // The process's search, from the sidebar.
        let searchButton = driver.button("Search in preset")
        driver.reveal(searchButton)
        let before = driver.fieldFrames()
        driver.tap(searchButton)
        driver.typeQuery("gcode", besides: before)
        driver.waitFor(driver.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Process : '")).firstMatch)
        driver.snapshot("54-01-process-results")
        driver.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Process : '")).firstMatch.tap()
        // A setting found opens the process's page.
        driver.waitFor(driver.app.navigationBars["Process"])
        driver.snapshot("54-02-process-setting")
        driver.closePage("Process")

        // The filament's, on its page.
        driver.openPresetPage(1, "Filament")
        driver.search("gcode")
        driver.waitFor(driver.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Filament : '")).firstMatch)
        XCTAssertFalse(driver.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Machine : '")).firstMatch.exists, "The filament's own settings")
        driver.snapshot("54-03-filament-results")
        driver.dismissSearch()
        driver.closePage("Filament")

        // The printer's, on its page: the setting found shows.
        driver.openPresetPage(0, "Machine")
        driver.search("gcode")
        let printerOption = driver.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Use 3MF instead of G-code' AND label CONTAINS 'Machine : '")).firstMatch
        // A tablet's popover over its keyboard shows five of the results, the others as it scrolls.
        let results = driver.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Machine : '")).firstMatch
        driver.waitFor(results)
        let row = results.frame
        for _ in 0..<8 where !printerOption.exists || !printerOption.isHittable {
            driver.drag(from: CGPoint(x: row.midX, y: row.minY + 170), to: CGPoint(x: row.midX, y: row.minY + 20))
        }
        driver.waitFor(printerOption)
        driver.snapshot("54-04-printer-results")
        printerOption.tap()
        let found = driver.button("Use 3MF instead of G-code")
        driver.waitFor(found)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(driver.window.frame.contains(CGPoint(x: found.frame.midX, y: found.frame.midY)), "The page shows the setting")
        driver.snapshot("54-05-printer-setting")
        driver.closePage("Machine")
    }

    /// Row 55, the comparison of presets: two processes and the settings they
    /// differ in with both values, and the same preset on both sides.
    @MainActor
    func testComparePresets() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.tapButton("Compare presets")
        driver.waitFor(driver.app.staticTexts["Select presets to compare"])
        let standard = "0.20mm Standard @MyKlipper"
        let pair = driver.snapshots(.button).filter { $0.label == standard && $0.frame.minY > 0 }
            .sorted { $0.frame.minY > $1.frame.minY }
        // The process's row is the last: its two boxes side by side.
        guard let left = pair.first, let right = pair.dropFirst().first(where: { abs($0.frame.midY - left.frame.midY) < 4 }) else {
            XCTFail("The process's two boxes: \(pair.map(\.frame))")
            return
        }
        let rightBox = left.frame.minX > right.frame.minX ? left : right
        driver.tap(at: CGPoint(x: rightBox.frame.midX, y: rightBox.frame.midY))
        let optimal = driver.app.buttons.matching(NSPredicate(format: "label == '0.16mm Optimal @MyKlipper'")).firstMatch
        driver.waitFor(optimal)
        optimal.tap()
        // DiffPresetDialog's tree: the layer height with both values.
        let rightValue = driver.app.staticTexts["0.16"]
        driver.waitFor(rightValue, 30)
        XCTAssertTrue(driver.app.staticTexts["0.2"].exists, "The left value")
        driver.snapshot("55-01-differences")
        // The equal button picks the left preset on the right too.
        let equal = driver.snapshots(.button).filter { $0.label == "Select the same preset on the right" }.max { $0.frame.minY < $1.frame.minY }
        if let equal { driver.tap(at: CGPoint(x: equal.frame.midX, y: equal.frame.midY)) }
        driver.waitUntil(rightValue, "exists == false", 30)
        driver.snapshot("55-02-same")
        driver.tap(driver.button("Cancel"))
    }

    /// Row 56, the import and export of configurations: Import Configs opens
    /// the files to pick and gives the app back on Cancel; Export Preset Bundle
    /// lists the user presets of a kind and asks for the folder.
    @MainActor
    func testImportAndExportConfigs() throws {
        let driver = SettingsScenarioDriver(self)
        // What a run that stopped half way left.
        try? SettingsScenarioFiles.removeUserPreset("process", "Orcinus export")
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        // A user preset to export.
        driver.setValue("Layer height", "0.14")
        driver.tapButton("Save current Process")
        driver.typeInField(below: driver.app.staticTexts["Save Process as"], "Orcinus export")
        driver.tap(driver.dialogButton("OK"))
        driver.waitFor(driver.button("Orcinus export"))
        defer {
            try? SettingsScenarioFiles.removeUserPreset("process", "Orcinus export")
        }

        driver.tapButton("Import Configs")
        driver.closePicker("56-01-import-picker")

        // ExportConfigsDialog: the kind, then the printers whose user presets
        // of that kind go, each with their count.
        driver.openSidebar()
        driver.tapButton("Export Preset Bundle")
        driver.waitFor(driver.app.staticTexts["Please select a preset type you want to export"])
        driver.tap(driver.button("Process presets(.zip)"))
        let entry = driver.app.switches.matching(NSPredicate(format: "label BEGINSWITH 'MyKlipper 0.4 nozzle, '")).firstMatch
        driver.waitFor(entry)
        XCTAssertEqual(entry.label, "MyKlipper 0.4 nozzle, 1", "The printer's one user process")
        let ok = driver.button("OK")
        XCTAssertFalse(ok.isEnabled, "Nothing to export yet")
        driver.tap(entry)
        driver.waitUntil(ok, "isEnabled == true", 10)
        driver.snapshot("56-02-export-dialog")
        driver.tap(ok)
        driver.closePicker("56-03-export-picker")

        // The preset goes, with Orca's question.
        driver.openSidebar()
        driver.sidebarToTop()
        driver.tapButton("Delete this preset")
        driver.answer(containing: "the selected preset?", "Yes")
        driver.waitFor(driver.button("0.20mm Standard @MyKlipper"))
    }

    /// Row 91, Jump to a setting from the check of the plate: two cubes in spiral
    /// vase mode, OrcaSlicer's error with its link to spiral_mode, which opens
    /// the setting on its page.
    @MainActor
    func testJumpToSettingFromCheck() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.openPage("Others")
        driver.toggle("Spiral vase")
        driver.answer(containing: "Spiral mode only works when wall loops is 1", "Yes")
        driver.closeSidebar()
        let link = driver.app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Jump to' AND label CONTAINS '(spiral_mode)'")).firstMatch
        driver.waitFor(link, 30)
        XCTAssertTrue(driver.text(containing: "spiral vase mode").exists, "Print::validate()'s error")
        driver.snapshot("91-01-error")
        driver.tap(link)
        driver.waitFor(driver.app.navigationBars["Process"])
        let option = driver.button("Spiral vase")
        driver.waitFor(option)
        XCTAssertTrue(driver.window.frame.contains(CGPoint(x: option.frame.midX, y: option.frame.midY)), "The page shows spiral vase")
        driver.snapshot("91-02-jumped")
        driver.closePage("Process")
        driver.openSidebar()
        driver.resetAllChanges()
    }
}

/// What the scenarios of the settings and the Preferences do in the app: the
/// sidebar, the rows of a settings tab, the alerts, the slice.
@MainActor
struct SettingsScenarioDriver {
    let test: XCTestCase
    let app = XCUIApplication()

    init(_ test: XCTestCase) {
        self.test = test
    }

    /// A phone in portrait, an iPad in landscape.
    static func orient() {
        XCUIDevice.shared.orientation = UIDevice.current.userInterfaceIdiom == .pad ? .landscapeLeft : .portrait
    }

    var window: XCUIElement { app.windows.firstMatch }

    /// The sidebar stands docked beside the content.
    var docked: Bool { window.frame.width >= 840 }

    // MARK: - The app

    func launch(tab: String = "prepare", arguments: [String] = []) {
        app.launchArguments = ["-OrcinusTab", tab] + arguments
        app.launch()
        app.ready()
    }

    func snapshot(_ name: String) {
        // Sheets and the sidebar animate; the screenshot waits for them to settle.
        Thread.sleep(forTimeInterval: 0.6)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.drawnScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }

    func waitFor(_ element: XCUIElement, _ timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(element) did not show", file: file, line: line)
    }

    func waitUntil(_ element: XCUIElement, _ predicate: String, _ timeout: TimeInterval = 30, file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: element)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, "\(element): \(predicate)", file: file, line: line)
    }

    /// A touch at the middle of the element's frame. XCUITest finds the 3D
    /// view's own accessibility element over the canvas' buttons, and an
    /// element whose label changes with the tap is not found again after it.
    func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        tap(at: CGPoint(x: element.frame.midX, y: element.frame.midY))
    }

    /// A row of a sheet's list below the window's edge, brought up into it.
    func raise(_ row: XCUIElement) {
        let height = window.frame.height
        for _ in 0..<8 where row.frame.maxY > height - 40 {
            drag(from: CGPoint(x: row.frame.midX, y: height * 0.85), to: CGPoint(x: row.frame.midX, y: height * 0.6))
        }
    }

    func tap(at point: CGPoint) {
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
    }

    /// A drag that holds still at its end, so the list does not fling on.
    func drag(from: CGPoint, to: CGPoint, velocity: XCUIGestureVelocity = .default) {
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: from.x, dy: from.y))
            .press(
                forDuration: 0.05,
                thenDragTo: origin.withOffset(CGVector(dx: to.x, dy: to.y)),
                withVelocity: velocity,
                thenHoldForDuration: 0.3
            )
    }

    func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    func button(startingWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    func text(containing part: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// A button of a dialog's navigation bar, which a sheet of the window shows.
    func dialogButton(_ label: String) -> XCUIElement {
        app.navigationBars.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// A button of the sidebar or a page, brought into view first.
    func tapButton(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = button(label)
        reveal(element, file: file, line: line)
        tap(element)
    }

    /// The alert whose message has `part` shows; `button` answers it.
    func answer(containing part: String, _ button: String, snapshot name: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 15), "No alert with “\(part)”", file: file, line: line)
        let message = alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), "The alert does not say “\(part)”: \(alert.debugDescription)", file: file, line: line)
        if let name { snapshot(name) }
        alert.buttons[button].tap()
        waitUntil(message, "exists == false", 10, file: file, line: line)
    }

    /// An information dialog of OrcaSlicer (a sheet with OK) that says `text`, if it shows.
    func answerInfo(_ text: String) {
        let message = self.text(containing: text)
        if message.waitForExistence(timeout: 5) {
            tap(dialogButton("OK"))
            waitUntil(message, "exists == false", 10)
        }
    }

    // MARK: - The plate

    /// The 20 mm test cube from the toolbar, once the engine has described the plate.
    func addCube() {
        let cube = app.buttons["Add a 20 mm test cube"]
        XCTAssertTrue(cube.waitForExistence(timeout: 30))
        waitUntil(cube, "isEnabled == true", 60)
        tap(cube)
        let slice = app.buttons["Slice plate"]
        XCTAssertTrue(slice.waitForExistence(timeout: 10))
        waitUntil(slice, "isEnabled == true", 60)
    }

    /// A tab of the workspace.
    func showTab(_ title: String) {
        closeSidebar()
        let tab = app.buttons[title]
        if !tab.isSelected { tap(tab) }
        waitUntil(tab, "isSelected == true", 10)
    }

    /// Slices the plate with Prepare's Slice button, and waits for the preview
    /// to show its layers. Prepare's buttons stay in the tree under Preview,
    /// where the preview shows its own.
    func slice() {
        closeSidebar()
        if !app.buttons["Prepare"].isSelected {
            tap(app.buttons["Prepare"])
            waitUntil(app.buttons["Prepare"], "isSelected == true", 10)
        }
        let slice = app.buttons["Slice plate"].firstMatch
        waitUntil(slice, "isEnabled == true", 60)
        tap(slice)
        waitUntil(app.buttons["Preview"], "isSelected == true", 30)
        waitFor(app.descendants(matching: .any)["Layer slider"], 180)
    }

    /// The layers of the slice the preview shows: its slider's range "1–N".
    func layerCount() -> Int? {
        let slider = app.descendants(matching: .any)["Layer slider"]
        waitFor(slider)
        let value = (slider.value as? String) ?? ""
        return value.split(separator: "–").last.flatMap { Int($0) }
    }

    // MARK: - The sidebar

    func openSidebar() {
        let expand = app.buttons["Expand sidebar"]
        let collapse = app.buttons["Collapse sidebar"]
        // A page that just closed may still be going; a tap in its animation is lost.
        for _ in 0..<3 where expand.waitForExistence(timeout: 2) {
            tap(expand)
            if collapse.waitForExistence(timeout: 3) { break }
        }
        // A sidebar that stayed open may stand scrolled down past its printer.
        if !collapse.exists { waitFor(app.staticTexts["Printer"]) }
        // The drawer slides in.
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// A drawer closes with a tap beside it; a docked sidebar stays.
    func closeSidebar() {
        if docked || !app.staticTexts["Printer"].exists { return }
        tap(at: CGPoint(x: window.frame.width - 12, y: window.frame.height * 0.5))
        waitUntil(app.staticTexts["Printer"], "exists == false", 5)
    }

    /// Where the sidebar's list is dragged.
    private var listX: CGFloat { 100 }

    /// Flings the sidebar's list back to its top, where its printer stands:
    /// the list builds its rows as they come, so a row far above is not there to find.
    func sidebarToTop() {
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let height = window.frame.height
        let printer = app.staticTexts["Printer"]
        for _ in 0..<10 where !(printer.exists && printer.isHittable) {
            origin.withOffset(CGVector(dx: listX, dy: height * 0.3))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: listX, dy: height * 0.9)), withVelocity: .fast, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 0.8)
        }
        waitFor(printer)
    }

    /// Drags the list of the sidebar, or of the page, until the element is
    /// in view, above `limit` if given: up while it is below or not built
    /// yet, down while it is above. Where the list ends, in view is enough.
    func reveal(_ element: XCUIElement, above limit: CGFloat? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let height = window.frame.height
        // Clear of a page's bar and the tabs under it.
        let bar = app.navigationBars.firstMatch
        let barFrame = bar.exists ? bar.frame : .zero
        let page = barFrame.width >= window.frame.width - 1 && barFrame.minY < 65
        let top: CGFloat = page ? barFrame.maxY + 44 : 100
        let bottom = limit ?? height - 40
        var downwards = false
        var last: CGRect?
        var stillTexts: [CGRect]?
        for attempt in 0..<16 {
            var dy = height * 0.3
            if element.exists {
                let frame = element.frame
                if frame.minY >= top && frame.maxY <= bottom { return }
                // Where the list ends; at the foot of a tablet's centred sheet, the element may stand low.
                if frame == last && (frame.minY >= top && frame.maxY <= height - 40 || element.isHittable) { return }
                last = frame
                // Towards the middle of where it should stand.
                let shift = frame.midY - (top + bottom) / 2
                downwards = shift < 0
                dy = min(max(abs(shift), 40), height * 0.35)
            } else {
                // Not found going down the list, or the list did not move (a
                // docked sidebar left at its foot): back up it.
                let texts = snapshots(.staticText).map(\.frame)
                if attempt == 10 || (!downwards && texts == stillTexts) { downwards = true }
                stillTexts = texts
            }
            // On the element's own column: a tablet's page centres its list.
            let x = element.exists ? min(max(element.frame.minX + 10, 20), window.frame.width - 20) : listX
            let low = CGPoint(x: x, y: height * 0.8)
            let high = CGPoint(x: x, y: height * 0.8 - dy)
            drag(from: downwards ? high : low, to: downwards ? low : high)
            Thread.sleep(forTimeInterval: 0.4)
        }
        XCTFail("\(element) is not in view", file: file, line: line)
    }

    /// The process tab's mode switch, tapped round until it shows the mode.
    func chooseMode(_ mode: String) {
        let wanted = button("\(mode) settings")
        let modes = ["Simple settings", "Advanced settings", "Expert settings", "Developer settings"]
        for _ in 0..<4 where !wanted.exists {
            let current = app.buttons.matching(NSPredicate(format: "label IN %@", modes)).firstMatch
            tap(current)
            Thread.sleep(forTimeInterval: 1)
        }
        waitFor(wanted)
    }

    /// A page of the shown settings tab, its strip scrolled to it first.
    func openPage(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let page = app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        waitFor(page, file: file, line: line)
        // The pages stand in a strip under the preset, which scrolls sideways:
        // the smallest scroll view that holds the page.
        reveal(page, file: file, line: line)
        let strips = app.scrollViews.containing(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.map(\.frame)
        let strip = strips.min { $0.height < $1.height } ?? window.frame
        for _ in 0..<6 where page.frame.maxX > strip.maxX || page.frame.minX < strip.minX {
            let y = page.frame.midY
            let leftwards = page.frame.maxX > strip.maxX
            let right = CGPoint(x: strip.maxX - 30, y: y)
            let left = CGPoint(x: max(strip.minX + 30, strip.maxX - 230), y: y)
            drag(from: leftwards ? right : left, to: leftwards ? left : right)
            Thread.sleep(forTimeInterval: 0.3)
        }
        tap(page)
        waitUntil(page, "isSelected == true", 10, file: file, line: line)
    }

    /// The page of a preset kind, from the sidebar's edit button: 0 for the
    /// printer's, 1 for the first filament's. Its navigation bar says `title`.
    func openPresetPage(_ index: Int, _ title: String) {
        openSidebar()
        let edit = app.buttons.matching(NSPredicate(format: "label == 'Click to edit preset'")).element(boundBy: index)
        reveal(edit)
        tap(edit)
        // With several filaments, which an earlier scenario may leave, the button opens a menu.
        let item = app.collectionViews.buttons["Edit"].firstMatch
        if !app.navigationBars[title].waitForExistence(timeout: 3), item.exists { item.tap() }
        waitFor(app.navigationBars[title])
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// Back from a page to the workspace.
    func closePage(_ title: String) {
        let bar = app.navigationBars[title]
        tap(bar.buttons["Back"])
        waitUntil(bar, "exists == false", 10)
    }

    /// A preset of the combo box that shows `current`, from its list.
    func choosePreset(_ current: String, _ preset: String, file: StaticString = #filePath, line: UInt = #line) {
        let combo = button(current)
        reveal(combo, file: file, line: line)
        tap(combo)
        let comboFrame = combo.frame
        let item = app.buttons.matching(NSPredicate(format: "label == %@", preset)).allElementsBoundByIndex
            .first { $0.frame != comboFrame }
        guard let item else {
            XCTFail("The list has no “\(preset)”", file: file, line: line)
            return
        }
        // XCUITest's own tap scrolls the list to the preset.
        item.tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// The titles of the pages in the strip that has the page `known`.
    func pageTitles(besides known: String) -> [String] {
        let strips = app.scrollViews.containing(NSPredicate(format: "label == %@", known)).allElementsBoundByIndex
        guard let strip = strips.min(by: { $0.frame.height < $1.frame.height }) else { return [] }
        return strip.buttons.allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty }
    }

    /// Every change of the process preset undone, with the button by its name.
    func resetAllChanges() {
        let reset = button("Click to reset all settings to the last saved preset.")
        reveal(reset)
        tap(reset)
        waitUntil(reset, "exists == false", 15)
    }

    // MARK: - The object list

    /// The sidebar's switch between the presets' settings and the plate's and objects' ones.
    func showObjects(_ objects: Bool = true) {
        let side = button(objects ? "Objects" : "Global")
        reveal(side)
        tap(side)
        waitUntil(side, "isSelected == true", 10)
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// The name of a row of the list, the `index`th with that name.
    func row(_ name: String, _ index: Int = 0) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", name)).element(boundBy: index)
    }

    /// A tap on the row, which selects it.
    func tapRow(_ name: String, _ index: Int = 0, file: StaticString = #filePath, line: UInt = #line) {
        let element = row(name, index)
        reveal(element, file: file, line: line)
        tap(element)
        Thread.sleep(forTimeInterval: 1)
    }

    /// A long press on the row, which opens its menu.
    func pressRow(_ name: String, _ index: Int = 0, file: StaticString = #filePath, line: UInt = #line) {
        let element = row(name, index)
        reveal(element, above: window.frame.height * 0.6, file: file, line: line)
        let frame = element.frame
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).press(forDuration: 1.0)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "The row's menu did not open", file: file, line: line)
    }

    /// The locks of the rows whose items have settings of their own.
    func lockCount() -> Int {
        snapshots(.button).filter { $0.label == "Click the icon to reset all settings of the object" && $0.frame.minX > 200 }.count
    }

    /// The printable check box at the end of the row.
    func printable(_ name: String, _ index: Int = 0) -> RowControl? {
        let element = row(name, index)
        reveal(element)
        return control(of: element, .switch)
    }

    /// A button of the canvas' toolbar, its strip scrolled to it; a touch where
    /// it is, as the 3D view's accessibility element lies over the toolbar.
    func tapToolbar(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        closeSidebar()
        let element = button(label)
        waitFor(element, file: file, line: line)
        let strips = app.scrollViews.containing(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.map(\.frame)
        let strip = strips.min { $0.height < $1.height } ?? window.frame
        for _ in 0..<4 where element.frame.maxX > strip.maxX || element.frame.minX < strip.minX {
            // A slow drag that holds at its end moves the strip by as much as the finger.
            let shift = element.frame.midX - strip.midX
            let distance = min(abs(shift), strip.width - 40)
            let right = CGPoint(x: strip.maxX - 20, y: strip.midY)
            let left = CGPoint(x: strip.maxX - 20 - distance, y: strip.midY)
            drag(from: shift > 0 ? right : left, to: shift > 0 ? left : right, velocity: .slow)
            Thread.sleep(forTimeInterval: 0.6)
        }
        waitUntil(element, "isEnabled == true", 30, file: file, line: line)
        tap(element)
        Thread.sleep(forTimeInterval: 1.5)
    }

    // MARK: - The rows of a settings tab

    /// The label of a setting's row, a button that shows its tooltip: the
    /// leftmost of the buttons with that text, which a page's tab may share.
    func label(_ text: String) -> XCUIElement {
        button(text)
    }

    /// The elements of a type, as one snapshot of the tree has them: a query
    /// of each element's frame would take a second each in a long list.
    func snapshots(_ type: XCUIElement.ElementType) -> [XCUIElementSnapshot] {
        guard let root = try? app.snapshot() else { return [] }
        var found: [XCUIElementSnapshot] = []
        var stack: [XCUIElementSnapshot] = [root]
        while let node = stack.popLast() {
            if type == .any || node.elementType == type { found.append(node) }
            stack.append(contentsOf: node.children)
        }
        return found
    }

    /// The control of the row: the text field, switch or combo box right of
    /// its label, the nearest one. The tabs not shown keep their elements in
    /// the tree, under the one shown.
    func control(of label: XCUIElement, _ type: XCUIElement.ElementType) -> RowControl? {
        let row = label.frame
        return snapshots(type)
            .filter { abs($0.frame.midY - row.midY) < 22 && $0.frame.minX >= row.maxX - 4 && $0.frame.minX < row.maxX + 280 }
            .min { $0.frame.minX < $1.frame.minX }
            .map { RowControl(frame: $0.frame, value: $0.value as? String, label: $0.label) }
    }

    /// The row's field takes the text, ended with Return as the keyboard's Done ends it.
    func setValue(_ setting: String, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
        let label = label(setting)
        // Above where the keyboard comes, which would scroll the list under the typing.
        reveal(label, above: window.frame.height * 0.5, file: file, line: line)
        guard let field = control(of: label, .textField) else {
            XCTFail("“\(setting)” has no text field", file: file, line: line)
            return
        }
        replaceText(at: field.frame, holding: field.value ?? "", with: value + "\n")
        // The engine answers the change.
        Thread.sleep(forTimeInterval: 1)
    }

    /// The text of the row's field.
    func value(of setting: String, file: StaticString = #filePath, line: UInt = #line) -> String? {
        let label = label(setting)
        reveal(label, file: file, line: line)
        return control(of: label, .textField)?.value
    }

    /// The row's field shows `value`, once the engine has answered.
    func expectValue(of setting: String, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
        var shown = self.value(of: setting, file: file, line: line)
        for _ in 0..<20 where shown != value {
            Thread.sleep(forTimeInterval: 0.5)
            shown = self.value(of: setting, file: file, line: line)
        }
        XCTAssertEqual(shown, value, "“\(setting)”", file: file, line: line)
    }

    /// Taps the end of the field and types `text` in place of what it holds.
    func replaceText(of field: XCUIElement, with text: String) {
        replaceText(at: field.frame, holding: (field.value as? String) ?? "", with: text)
    }

    /// Taps the end of the field at `frame` and types `text` in place of `old`.
    func replaceText(at frame: CGRect, holding old: String, with text: String) {
        tap(at: CGPoint(x: frame.maxX - 3, y: frame.midY))
        let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        // A list that has not come to rest takes the first touch to stop.
        if !focused.waitForExistence(timeout: 3) { tap(at: CGPoint(x: frame.maxX - 3, y: frame.midY)) }
        XCTAssertTrue(focused.waitForExistence(timeout: 5), "The field has no keyboard focus")
        // The keyboard comes up first.
        Thread.sleep(forTimeInterval: 0.8)
        // A value the field shows cut ("0.20mm Standard @M...") is longer than it reads.
        let cut = old.hasSuffix("...") || old.hasSuffix("…")
        let deletes = cut ? max(old.count + 3, 80) : old.count + 3
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: deletes) + text)
    }

    /// Closes the system's file picker with its Cancel, once it has come up.
    func closePicker(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        // The picker of a folder tells its Cancel as an element of no kind, the picker of a file as a button.
        let cancel = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Cancel'")).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 15), "The file picker did not open", file: file, line: line)
        // The picker's view comes from another process and takes a moment to take taps.
        Thread.sleep(forTimeInterval: 2)
        snapshot(name)
        // On a phone the picker of a folder shows no Cancel at all in iOS 26: pulled down, it goes.
        let button = app.buttons["Cancel"].firstMatch
        for _ in 0..<3 where cancel.exists {
            if button.exists {
                if button.isHittable { button.tap() } else { tap(at: CGPoint(x: button.frame.midX, y: button.frame.midY)) }
            } else {
                let middle = window.frame.midX
                drag(from: CGPoint(x: middle, y: cancel.frame.midY), to: CGPoint(x: middle, y: window.frame.height - 30), velocity: .fast)
            }
            if cancel.waitForNonExistence(timeout: 5) { break }
        }
        XCTAssertFalse(cancel.exists, "The file picker stays", file: file, line: line)
        Thread.sleep(forTimeInterval: 1)
    }

    /// The text fields in the row of the text `label`, left to right.
    func rowFields(_ label: XCUIElement) -> [RowControl] {
        waitFor(label)
        let row = label.frame
        return snapshots(.textField)
            .filter { abs($0.frame.midY - row.midY) < 22 && $0.frame.minX >= row.maxX - 4 }
            .sorted { $0.frame.minX < $1.frame.minX }
            .map { RowControl(frame: $0.frame, value: $0.value as? String, label: $0.label) }
    }

    /// The search of a page's navigation bar, with `query` typed in its field.
    func search(_ query: String) {
        let bar = app.navigationBars.firstMatch
        let before = fieldFrames()
        tap(bar.buttons["Search settings"])
        typeQuery(query, besides: before)
    }

    /// The frames of the text fields there are.
    func fieldFrames() -> [CGRect] {
        snapshots(.textField).map(\.frame)
    }

    /// Closes the search's sheet, or its popover on a tablet.
    func dismissSearch() {
        if docked {
            // A tap beside the popover and above the keyboard, which the tap goes no further than.
            tap(at: CGPoint(x: window.frame.width * 0.2, y: window.frame.height * 0.3))
        } else {
            drag(from: CGPoint(x: window.frame.midX, y: window.frame.height * 0.37), to: CGPoint(x: window.frame.midX, y: window.frame.height * 0.97), velocity: .fast)
        }
        Thread.sleep(forTimeInterval: 1)
    }

    /// The query typed in the search that just opened.
    func typeQuery(_ query: String, besides before: [CGRect]) {
        Thread.sleep(forTimeInterval: 1.5)
        // The query's field: the wide, empty field the search brought.
        guard let field = snapshots(.textField)
            .filter({ $0.frame.width >= 250 && (($0.value as? String) ?? "").isEmpty && !before.contains($0.frame) })
            .max(by: { $0.frame.minY < $1.frame.minY })
        else {
            XCTFail("No field for the query")
            return
        }
        replaceText(at: field.frame, holding: "", with: query)
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// The text field under the text `label` of a dialog takes the text: the
    /// nearest one below it. The tree lists a sheet's fields among the others.
    func typeInField(below label: XCUIElement, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(label, file: file, line: line)
        let top = label.frame
        guard let field = snapshots(.textField)
            .filter({ $0.frame.minY >= top.maxY - 2 && $0.frame.minY < top.maxY + 60 && $0.frame.maxX > top.minX })
            .min(by: { $0.frame.minY < $1.frame.minY })
        else {
            XCTFail("No text field under “\(label.label)”", file: file, line: line)
            return
        }
        replaceText(at: field.frame, holding: (field.value as? String) ?? "", with: text)
    }

    /// The text field in the row of `label`, a text of a dialog, takes the text.
    func typeInRow(_ label: XCUIElement, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(label, file: file, line: line)
        guard let field = control(of: label, .textField) else {
            XCTFail("“\(label.label)” has no text field", file: file, line: line)
            return
        }
        replaceText(at: field.frame, holding: field.value ?? "", with: text)
    }

    func tapLabel(_ setting: String) {
        let label = label(setting)
        reveal(label)
        tap(label)
    }

    /// The row's switch, turned over.
    func toggle(_ setting: String, file: StaticString = #filePath, line: UInt = #line) {
        let label = label(setting)
        reveal(label, file: file, line: line)
        guard let control = control(of: label, .switch) else {
            XCTFail("“\(setting)” has no switch", file: file, line: line)
            return
        }
        tap(at: CGPoint(x: control.frame.midX, y: control.frame.midY))
    }

    /// Whether the row's switch is on.
    func isOn(_ setting: String) -> Bool {
        let label = label(setting)
        reveal(label)
        return control(of: label, .switch)?.value == "1"
    }

    /// A value of the row's combo box, from its menu.
    func choose(_ setting: String, _ choice: String, file: StaticString = #filePath, line: UInt = #line) {
        let label = label(setting)
        reveal(label, file: file, line: line)
        guard let combo = control(of: label, .button) else {
            XCTFail("“\(setting)” has no combo box", file: file, line: line)
            return
        }
        tap(at: CGPoint(x: combo.frame.midX, y: combo.frame.midY))
        pickMenuItem(choice, file: file, line: line)
    }

    /// A value from the list of an open combo box, which the arrow in its field opens.
    func chooseFromValues(_ setting: String, _ choice: String, file: StaticString = #filePath, line: UInt = #line) {
        let label = label(setting)
        reveal(label, file: file, line: line)
        let row = label.frame
        guard let values = snapshots(.button).first(where: { $0.label == "Values" && abs($0.frame.midY - row.midY) < 22 }) else {
            XCTFail("“\(setting)” has no list of values", file: file, line: line)
            return
        }
        tap(at: CGPoint(x: values.frame.midX, y: values.frame.midY))
        pickMenuItem(choice, file: file, line: line)
    }

    /// An item of the open menu. A long menu builds the items it shows: a
    /// swipe up its list (a slow drag over a menu would pick what it ends on)
    /// brings the next ones, and XCUITest's own tap scrolls to an item built
    /// but out of view.
    func pickMenuItem(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let item = app.collectionViews.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        let menu = app.collectionViews.firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "No menu is open", file: file, line: line)
        for _ in 0..<8 where !item.exists {
            menu.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(item.exists, "The menu has no “\(title)”", file: file, line: line)
        item.tap()
        Thread.sleep(forTimeInterval: 1)
    }
}

/// A row's control as a snapshot of the tree saw it.
struct RowControl {
    let frame: CGRect
    let value: String?
    let label: String
}

/// The app's files in the simulator, which the scenarios read: the G-code a
/// slice wrote and the OrcaSlicer.conf the engine keeps. A simulator's apps
/// have their data containers side by side on the Mac, where the test runner
/// reads the app's.
enum SettingsScenarioFiles {
    /// The data container of app.orcinus.shadow, by the metadata of each container.
    static func appContainer() throws -> URL {
        let applications = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        let manager = FileManager.default
        for container in try manager.contentsOfDirectory(at: applications, includingPropertiesForKeys: nil) {
            let metadata = container.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard let data = try? Data(contentsOf: metadata),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            else { continue }
            if plist["MCMMetadataIdentifier"] as? String == "app.orcinus.shadow" { return container }
        }
        throw NSError(domain: "SettingsScenarioFiles", code: 1, userInfo: [NSLocalizedDescriptionKey: "No container of app.orcinus.shadow under \(applications.path)"])
    }

    /// The G-code the last slice after `date` wrote (orca-app/gcode in Application Support).
    static func gcode(since date: Date) throws -> String {
        let folder = try appContainer().appendingPathComponent("Library/Application Support/orca-app/gcode")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
            .filter { $0.pathExtension == "gcode" }
        let dated = files.compactMap { url -> (URL, Date)? in
            guard let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return nil }
            return (url, modified)
        }
        guard let newest = dated.max(by: { $0.1 < $1.1 }), newest.1 >= date.addingTimeInterval(-1) else {
            throw NSError(domain: "SettingsScenarioFiles", code: 2, userInfo: [NSLocalizedDescriptionKey: "No G-code written since \(date)"])
        }
        return try String(contentsOf: newest.0, encoding: .utf8)
    }

    /// The length of filament the G-code uses (its "; filament used [mm]").
    static func filamentLength(_ gcode: String) -> Double {
        guard let line = gcode.split(separator: "\n").first(where: { $0.hasPrefix("; filament used [mm] = ") }) else { return 0 }
        return Double(line.dropFirst("; filament used [mm] = ".count).split(separator: ",").first ?? "") ?? 0
    }

    /// The "app" section of OrcaSlicer.conf: the values the Preferences write.
    static func appConfig() throws -> [String: Any] {
        let file = try appContainer().appendingPathComponent("Library/Application Support/orca/data/OrcaSlicer.conf")
        let data = try Data(contentsOf: file)
        // The file ends with a comment line of its checksum after the JSON.
        guard let text = String(data: data, encoding: .utf8), let end = text.range(of: "\n}", options: .backwards) else { return [:] }
        let json = try JSONSerialization.jsonObject(with: Data(text[..<end.upperBound].utf8)) as? [String: Any]
        return json?["app"] as? [String: Any] ?? [:]
    }
}

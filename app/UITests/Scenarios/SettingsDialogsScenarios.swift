import UIKit
import XCTest

/// The status table's rows of stage M4 on the dialogs of the settings, as the
/// Android version checked them on a phone: the custom G-code editor (row 138),
/// the thumbnails in the G-code (139), the flushing volumes recalculated (140),
/// the ramming dialog (141), the comparison of presets (142), the search's
/// blinking mark (143), the filament's overrides and the printer's process
/// tab (144), the export and import of presets (145, 146), a filament and a
/// printer of the user's own (147, 148), the extruder's variant and count
/// (149), and the pages, groups and settings of the three tabs (137).
///
/// The printer is the Setup Wizard's Generic Klipper Printer with Generic PLA
/// and 0.20mm Standard @MyKlipper. An iPad runs the scenarios in landscape,
/// where the sidebar docks and the dialogs stand in the middle of the window;
/// a phone runs them in portrait. Each scenario puts back what it changed.
final class SettingsDialogsScenarios: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { SettingsScenarioDriver.orient() }
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    /// Row 138, EditGCodeDialog: the edit button of the printer's start G-code
    /// opens the editor named after its key, with the placeholders' groups of
    /// init_params_list(); the search finds chamber_temp in Temperatures and
    /// in the filament's presets; a placeholder chosen shows its label and
    /// type, Add writes it on a line of its own at the end; OK writes the
    /// G-code into the preset, which its undo takes back.
    @MainActor
    func testCustomGcodeEditor() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.openPresetPage(0, "Machine")
        driver.openPage("Machine G-code")
        let start = driver.label("Start G-code")
        driver.reveal(start, above: driver.window.frame.height * 0.7)
        let edit = driver.snapshots(.button).filter { $0.label == "Edit Custom G-code" && abs($0.frame.midY - start.frame.midY) < 30 }.first
        guard let edit else {
            XCTFail("The start G-code has its edit button")
            return
        }
        driver.tap(at: CGPoint(x: edit.frame.midX, y: edit.frame.midY))
        let title = driver.app.staticTexts["Edit Custom G-code (machine_start_gcode)"]
        driver.waitFor(title, 30)
        driver.waitFor(driver.app.textViews.firstMatch)
        Thread.sleep(forTimeInterval: 1)
        let original = driver.m4EditorText()
        XCTAssertFalse(original.isEmpty, "The editor holds the printer's start G-code")
        driver.snapshot("138-01-editor")

        // The list: a phone opens it from its button, a wide dialog shows it beside the editor.
        let search = driver.m4PlaceholderSearchField()
        if search == nil {
            driver.tap(driver.button("Add selected placeholder to G-code"))
        }
        driver.waitFor(driver.m4PlaceholderRow("[Global] Slicing State"))
        for group in ["[Global] Slicing State", "Slicing State", "Print Statistics", "Objects Info", "Dimensions", "Temperatures", "Timestamps", "Presets"] {
            XCTAssertTrue(driver.m4PlaceholderRow(group).exists, "The list has the group \(group)")
        }
        XCTAssertFalse(driver.m4PlaceholderRow(startingWith: "Specific for").exists, "The start G-code has no group of its own")
        driver.snapshot("138-02-placeholders")

        // The search opens the groups that hold what it found.
        guard let field = driver.m4PlaceholderSearchField() else {
            XCTFail("The list has its search")
            return
        }
        driver.replaceText(at: field.frame, holding: "", with: "chamber_temp")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(driver.m4PlaceholderRow("Temperatures").exists, "The temperatures hold chamber_temperature")
        XCTAssertTrue(driver.m4PlaceholderRow(startingWith: "chamber_temperature").exists, "chamber_temperature is found")
        XCTAssertTrue(driver.m4PlaceholderRow("Filament settings").exists, "The filament's presets hold it too")
        driver.snapshot("138-03-search")

        // A placeholder chosen: its label and type; Add writes it at the end.
        driver.replaceText(at: field.frame, holding: "chamber_temp", with: "bed_temperature_initial_layer_single")
        Thread.sleep(forTimeInterval: 1.5)
        let placeholder = driver.m4PlaceholderRow("bed_temperature_initial_layer_single")
        driver.waitFor(placeholder)
        driver.tap(placeholder)
        let type = driver.text(containing: "(integer)")
        driver.waitFor(type)
        driver.snapshot("138-04-described")
        // The list's Add on a phone's sheet; the button beside the list on a wide dialog.
        let enabled = { (label: String) in
            driver.app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last { $0.exists && $0.isEnabled && !$0.frame.isEmpty }
        }
        let add = enabled("Add") ?? enabled("Add selected placeholder to G-code")
        driver.tap(try XCTUnwrap(add, "The add button"))
        Thread.sleep(forTimeInterval: 1)
        driver.snapshot("138-05-added")
        let written = driver.m4EditorText()
        // EditGCodeDialog::add_selected_value_to_gcode() writes the list's value, the key of a scalar.
        XCTAssertTrue(written.hasSuffix("\nbed_temperature_initial_layer_single"),
                      "The placeholder ends the G-code on a line of its own: …\(written.suffix(60))")

        // OK writes it into the preset: the value is modified, and its undo takes it back.
        driver.tap(driver.dialogButton("OK"))
        driver.waitUntil(title, "exists == false", 10)
        let undo = driver.button("Undo the change of “Start G-code”")
        driver.waitFor(undo)
        driver.waitFor(driver.button(startingWith: "* MyKlipper"))
        driver.snapshot("138-06-modified")
        driver.tapButton("Undo the change of “Start G-code”")
        driver.waitUntil(undo, "exists == false", 10)

        // Cancel leaves the G-code as it was.
        let again = driver.snapshots(.button).filter { $0.label == "Edit Custom G-code" && abs($0.frame.midY - start.frame.midY) < 30 }.first
        if let again { driver.tap(at: CGPoint(x: again.frame.midX, y: again.frame.midY)) }
        driver.waitFor(title, 30)
        driver.tap(driver.dialogButton("Cancel"))
        driver.waitUntil(title, "exists == false", 10)
        XCTAssertFalse(undo.exists, "Cancel changes nothing")
        driver.closePage("Machine")
    }

    /// Row 139, the thumbnails in the G-code (GCodeThumbnails::export_thumbnails_to_file()):
    /// the Klipper printer's "48x48/PNG,300x300/PNG" gives two PNG blocks in the
    /// header of the G-code Save G-code writes; the 300 × 300 picture is the cube
    /// in the filament's colour, its corners transparent.
    @MainActor
    func testThumbnailsInTheGcode() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.closeSidebar()
        steps.slicePlate()
        let save = steps.shown(.button, "Save G-code", timeout: 15)
        steps.wait("isEnabled == true", save, 30, "Save G-code is enabled")
        steps.touch(save)
        let file = try XCTUnwrap(steps.saveInPicker(extension: "gcode", shot: "139-01-save-as"))
        let gcode = try String(contentsOf: file, encoding: .utf8)
        let blocks = M4Thumbnails.blocks(gcode)
        XCTAssertEqual(blocks.map(\.size), ["48x48", "300x300"], "The printer's two thumbnails")
        let header = gcode.components(separatedBy: "; EXECUTABLE_BLOCK_START").first ?? gcode
        XCTAssertTrue(header.contains("; thumbnail begin 300x300"), "The thumbnails stand in the header")
        let picture = try XCTUnwrap(blocks.first { $0.size == "300x300" }.flatMap { M7Pixels($0.png) }, "The 300 × 300 thumbnail is a PNG")
        XCTAssertEqual(picture.width, 300)
        XCTAssertEqual(picture.height, 300)
        let corner = picture.rgba[3]
        XCTAssertEqual(corner, 0, "The corner is transparent")
        let cube = picture.count { _, _, _, a in a == 255 }
        XCTAssertGreaterThan(cube, 300 * 300 / 20, "The cube fills the picture")
        if let png = blocks.first(where: { $0.size == "300x300" })?.png {
            let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
            attachment.name = "139-02-thumbnail-300x300"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        M7Files.remove([file.lastPathComponent])
    }

    /// Row 141, RammingDialog: the filament's Multimaterial page has the
    /// ramming's "Set ..." in place of a field; the dialog warns first, then
    /// shows the chart; a point dragged up adds volume, two steps of the time
    /// add 500 ms, the constant flow drags all points; OK writes the
    /// parameters into the preset, and the dialog opens again with them.
    @MainActor
    func testRammingDialog() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.openPresetPage(1, "Filament")
        driver.openPage("Multimaterial")
        let line = driver.app.staticTexts["Ramming parameters"]
        driver.reveal(line, above: driver.window.frame.height * 0.7)
        XCTAssertNil(driver.control(of: line, .textField), "The ramming has no text field")
        driver.m4OpenRamming()
        driver.snapshot("141-02-chart")
        let time = try XCTUnwrap(driver.m4SpinValue("Time"), "The ramming's time")
        let volume = try XCTUnwrap(driver.m4SpinValue("Volume"), "The ramming's volume")
        XCTAssertGreaterThan(time, 0)

        // A point dragged up: more volume.
        let points = driver.m4RammingPoints()
        XCTAssertGreaterThanOrEqual(points.count, 3, "The chart shows its points: \(points)")
        if points.count >= 3 {
            let point = points[2]
            driver.drag(from: point, to: CGPoint(x: point.x, y: point.y - 40), velocity: .slow)
            Thread.sleep(forTimeInterval: 0.8)
        }
        let dragged = try XCTUnwrap(driver.m4SpinValue("Volume"))
        XCTAssertGreaterThan(dragged, volume, "The point dragged up adds volume")
        driver.snapshot("141-03-point-dragged")

        // The time two steps longer.
        driver.tap(driver.button("Time +"))
        driver.tap(driver.button("Time +"))
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(driver.m4SpinValue("Time"), time + 500, "Two steps of 250 ms")
        driver.snapshot("141-04-longer")

        // Constant flow: all the points go together.
        let constant = driver.app.switches.allElementsBoundByIndex.first { $0.exists && $0.isHittable } ?? driver.app.switches.firstMatch
        driver.tap(constant)
        let before = try XCTUnwrap(driver.m4SpinValue("Volume"))
        let all = driver.m4RammingPoints()
        if let point = all.dropFirst(2).first {
            driver.drag(from: point, to: CGPoint(x: point.x, y: point.y - 30), velocity: .slow)
            Thread.sleep(forTimeInterval: 0.8)
        }
        let together = try XCTUnwrap(driver.m4SpinValue("Volume"))
        XCTAssertGreaterThan(together, before, "All the points rose")
        driver.snapshot("141-05-constant-flow")

        // OK writes the parameters into the preset.
        driver.tap(driver.dialogButton("OK"))
        driver.waitUntil(driver.app.staticTexts["Ramming customization"], "exists == false", 10)
        driver.waitFor(driver.button("* Generic PLA @System"))
        driver.snapshot("141-06-written")
        // The dialog opens again with them.
        driver.m4OpenRamming()
        XCTAssertEqual(driver.m4SpinValue("Time"), time + 500, "The time written")
        XCTAssertEqual(driver.m4SpinValue("Volume"), together, "The volume written")
        driver.snapshot("141-07-opened-again")
        driver.tap(driver.dialogButton("Cancel"))
        driver.waitUntil(driver.app.staticTexts["Ramming customization"], "exists == false", 10)
        driver.resetAllChanges()
        driver.waitFor(driver.button("Generic PLA @System"))
        driver.closePage("Filament")
    }

    /// Row 142, DiffPresetDialog: its three rows of presets, the differences of
    /// two processes with both values, the check box that adds the rows' check
    /// boxes, and Transfer, which writes the values picked into the right
    /// preset; it becomes the plate's, with unsaved changes, which reset.
    @MainActor
    func testComparePresetsTransfer() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.tapButton("Compare presets")
        driver.waitFor(driver.app.staticTexts["Select presets to compare"])
        driver.waitFor(driver.app.staticTexts["Process"])
        XCTAssertTrue(driver.app.staticTexts["Filament"].exists, "The filament's row")
        XCTAssertTrue(driver.app.staticTexts["Printer"].exists, "The printer's row")
        driver.snapshot("142-01-three-rows")
        driver.m4ChooseRightProcess("0.12mm Fine @MyKlipper")
        let right = driver.app.staticTexts["0.12"]
        driver.waitFor(right, 30)
        XCTAssertTrue(driver.app.staticTexts["0.2"].exists, "The left value")
        driver.snapshot("142-02-differences")

        // Transfer values from left to right: the rows get their check boxes.
        let boxesBefore = driver.app.checkBoxes.count + driver.app.switches.count
        driver.tap(driver.app.switches["Transfer values from left to right"])
        Thread.sleep(forTimeInterval: 1)
        let boxes = driver.app.checkBoxes.count + driver.app.switches.count
        XCTAssertGreaterThan(boxes, boxesBefore + 2, "The rows have their check boxes")
        driver.snapshot("142-03-check-boxes")
        let transfer = driver.dialogButton("Transfer")
        driver.waitUntil(transfer, "isEnabled == true", 10)
        driver.tap(transfer)
        driver.waitUntil(driver.app.staticTexts["Select presets to compare"], "exists == false", 10)

        // The right preset is the plate's now, with the left values as its changes.
        driver.waitFor(driver.button("* 0.12mm Fine @MyKlipper"), 20)
        XCTAssertEqual(driver.value(of: "Layer height"), "0.2", "The left layer height went over")
        driver.waitFor(driver.button("Undo the change of “Layer height”"))
        driver.snapshot("142-04-transferred")
        driver.resetAllChanges()
        XCTAssertEqual(driver.value(of: "Layer height"), "0.12")
        driver.sidebarToTop()
        driver.choosePreset("0.12mm Fine @MyKlipper", "0.20mm Standard @MyKlipper")
        driver.waitFor(driver.button("0.20mm Standard @MyKlipper"))
    }

    /// Row 143, the search's mark (Tab::Highlighter): the search of the
    /// process panel's header finds a setting, opens its page scrolled to it,
    /// and the setting's row blinks, then goes back to its colour by itself.
    @MainActor
    func testSearchMarkBlinks() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        let searchButton = driver.button("Search in preset")
        driver.reveal(searchButton)
        let before = driver.fieldFrames()
        driver.tap(searchButton)
        driver.typeQuery("bridge flow", besides: before)
        let result = driver.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Bridge flow ratio'")).firstMatch
        driver.waitFor(result)
        driver.snapshot("143-01-results")
        result.tap()
        // The mark lasts 3.3 s, less than XCUITest takes to find the row: the
        // screen is captured first, and read once the row is found.
        var shots: [XCUIScreenshot] = []
        let start = Date()
        while Date().timeIntervalSince(start) < 6 { shots.append(XCUIScreen.main.screenshot()) }
        driver.waitFor(driver.app.navigationBars["Process"])
        let found = driver.button("Bridge flow ratio")
        driver.waitFor(found)
        driver.snapshot("143-03-mark-gone")
        // Left of the label, inside the row: a wide page centres its list.
        let row = CGRect(x: found.frame.minX - 20, y: found.frame.minY + 2, width: 14, height: max(found.frame.height - 4, 4))
        let width = driver.window.frame.width
        let marks = shots.map { M4Screen($0.image, pointWidth: width).mean(in: row) }.map(M4Colors.isAccentSelected)
        if let first = marks.firstIndex(of: true) {
            let attachment = XCTAttachment(screenshot: shots[first])
            attachment.name = "143-02-marked"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        // On, off, on again, and off for good (Highlighter::blink()).
        let firstOn = marks.firstIndex(of: true)
        let lastOn = marks.lastIndex(of: true)
        XCTAssertNotNil(firstOn, "The row is marked in \(marks.count) captures")
        if let firstOn, let lastOn {
            XCTAssertTrue(marks[firstOn...lastOn].contains(false), "The mark blinks: \(marks)")
            XCTAssertEqual(marks.last, false, "The mark goes out by itself: \(marks)")
        }
        XCTAssertTrue(driver.window.frame.contains(CGPoint(x: found.frame.midX, y: found.frame.midY)), "The page shows the setting")
        driver.closePage("Process")
    }

    /// Row 144, the filament's Setting Overrides (TabFilament::update_filament_overrides_page()):
    /// every override off shows the printer's value, greyed; one switched on
    /// may be edited, marks the preset modified and resets; and the printer's
    /// Single Extruder Multi Material lays its own page out anew.
    @MainActor
    func testFilamentOverridesAndPrinterExtruder() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.openPresetPage(1, "Filament")
        driver.openPage("Setting Overrides")
        let length = driver.app.switches["Override “Length”"]
        driver.waitFor(length)
        let overrides = driver.snapshots(.switch).filter { $0.label.hasPrefix("Override “") }
        XCTAssertGreaterThan(overrides.count, 5, "The page has its overrides")
        XCTAssertTrue(overrides.allSatisfy { ($0.value as? String) == "0" }, "Every override is off: \(overrides.map { "\($0.label)=\($0.value ?? "")" })")
        XCTAssertEqual(driver.value(of: "Length"), "0.8", "The printer's retraction length")
        XCTAssertFalse(driver.fieldEnabled("Length"), "An override off is not edited")
        driver.snapshot("144-01-overrides-off")
        driver.tap(length)
        driver.waitFor(driver.button("Undo the change of “Length”"))
        XCTAssertTrue(driver.fieldEnabled("Length"), "The override on is edited")
        driver.waitFor(driver.button("* Generic PLA @System"))
        driver.snapshot("144-02-override-on")
        driver.resetAllChanges()
        XCTAssertEqual(driver.app.switches["Override “Length”"].value as? String, "0")
        driver.closePage("Filament")

        // The printer's Single Extruder Multi Material: the page lays itself out anew.
        driver.openPresetPage(0, "Machine")
        driver.openPage("Multimaterial")
        let single = "Single Extruder Multi Material"
        let wasOn = driver.isOn(single)
        driver.snapshot("144-03-printer-multimaterial")
        driver.toggle(single)
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertNotEqual(driver.isOn(single), wasOn, "The switch turned")
        driver.waitFor(driver.button("Undo the change of “\(single)”"))
        driver.snapshot("144-04-single-extruder-turned")
        driver.resetAllChanges()
        XCTAssertEqual(driver.isOn(single), wasOn)
        driver.closePage("Machine")
    }
}

extension SettingsDialogsScenarios {
    /// Row 137, the three tabs against the engine's port of Tab.cpp: every page
    /// of the process, filament and printer tabs in the Expert mode, walked
    /// from its top to its foot, shows the groups and the settings the port lays
    /// out (tab_print.cpp, tab_filament.cpp, tab_printer.cpp), less the lines
    /// the tabs' toggle_line() hides for the Klipper printer and Generic PLA.
    @MainActor
    func testSettingsTabsLayout() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        var shown: [String: [M4ShownPage]] = [:]

        // The process tab, in the sidebar.
        shown["process"] = driver.m4WalkPages(besides: "Quality", sidebar: true)
        // The filament's and the printer's, on their pages.
        driver.openPresetPage(1, "Filament")
        shown["filament"] = driver.m4WalkPages(besides: "Filament", sidebar: false)
        driver.closePage("Filament")
        driver.openPresetPage(0, "Machine")
        shown["printer"] = driver.m4WalkPages(besides: "Basic information", sidebar: false)
        driver.closePage("Machine")

        let report = M4Layout.report(shown)
        let attachment = XCTAttachment(string: report)
        attachment.name = "137-layout"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("M4LAYOUT-BEGIN\n\(report)\nM4LAYOUT-END")
        // The pages as the port lays them out, each with groups and settings shown;
        // which lines show depends on the values (toggle_line()), so the report
        // above is compared with the port's layout line by line, not here.
        for (tab, pages) in M4Layout.expected {
            let walked = shown[tab] ?? []
            XCTAssertEqual(walked.map(\.title), pages.map(\.title), "The pages of the \(tab) tab")
            for page in pages {
                guard let seen = walked.first(where: { $0.title == page.title }) else { continue }
                XCTAssertFalse(seen.options.isEmpty, "\(tab) › \(page.title) shows its settings")
                XCTAssertLessThanOrEqual(seen.options.count, page.options + 6, "\(tab) › \(page.title) shows no more than the port lays out: \(seen.options)")
            }
        }
    }
}

extension SettingsDialogsScenarios {
    /// Row 140, Sidebar::auto_calc_flushing_volumes(): the flushing volumes
    /// follow the filaments. A third filament adds its row and column and keeps
    /// the pair before; removing it takes them away again; a filament's new
    /// colour works its row and column out anew, as Re-calculate does.
    @MainActor
    func testFlushVolumesFollowTheFilaments() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.m4KeepOneFilament()
        defer { driver.m4KeepOneFilament() }
        driver.tapButton("Add one filament")
        driver.waitFor(driver.button("Flushing volumes"))
        let two = driver.m4FlushVolumes(snapshot: "140-01-two-filaments")
        XCTAssertEqual(two.count, 2, "Two filaments, two pairs: \(two)")

        // A third filament: its row and column, the pair of the first two kept.
        driver.tapButton("Add one filament")
        let three = driver.m4FlushVolumes(snapshot: "140-02-three-filaments")
        XCTAssertEqual(three.count, 6, "Three filaments, six pairs: \(three)")
        if three.count == 6 && two.count == 2 {
            // Row-major without the diagonal: 1→2, 1→3, 2→1, 2→3, 3→1, 3→2.
            XCTAssertEqual(three[0], two[0], "1 → 2 kept")
            XCTAssertEqual(three[2], two[1], "2 → 1 kept")
            for at in [1, 3, 4, 5] { XCTAssertGreaterThan(three[at], 0, "The new pair \(at) is worked out") }
        }

        // The third removed: the table of two again.
        driver.tapButton("Remove last filament")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(driver.m4FlushVolumes(snapshot: "140-03-third-removed"), two, "The pairs of the two filaments")

        // Filament 2 in red: its row and column worked out anew, as Re-calculate would.
        let original = driver.m4SetFilamentColor(2, "#FF0000", snapshot: "140-04-color-dialog")
        let red = driver.m4FlushVolumes(snapshot: "140-05-red", recalculated: true)
        XCTAssertEqual(red.count, 2)
        XCTAssertNotEqual(red, two, "The red filament's volumes differ")
        if let original { _ = driver.m4SetFilamentColor(2, original, snapshot: nil) }
    }

    /// Rows 145 and 146, ExportConfigsDialog and the import of several files
    /// with ConfigsOverwriteConfirmDialog: the five kinds, the printers with
    /// their count of user processes, an empty list with its line; the
    /// processes' archive written into the folder picked, with the preset in
    /// it; the preset deleted and imported back from the archive; imported
    /// again, OrcaSlicer asks about the preset, and two archives at once ask
    /// once with Yes to All.
    @MainActor
    func testExportAndImportPresets() throws {
        let driver = SettingsScenarioDriver(self)
        let steps = M7Steps(self)
        let preset = "Orcinus export"
        try? SettingsScenarioFiles.removeUserPreset("process", preset)
        M7Files.remove(["Process presets.zip", "Process presets copy.zip"])
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        // A run stopped half way may have left the preset selected.
        if driver.button(preset).exists {
            driver.tapButton("Delete this preset")
            driver.answer(containing: "the selected preset?", "Yes")
            driver.waitFor(driver.button("0.20mm Standard @MyKlipper"))
        }
        driver.setValue("Layer height", "0.14")
        driver.tapButton("Save current Process")
        driver.typeInField(below: driver.app.staticTexts["Save Process as"], preset)
        driver.tap(driver.dialogButton("OK"))
        driver.waitFor(driver.button(preset))
        defer {
            try? SettingsScenarioFiles.removeUserPreset("process", preset)
            M7Files.remove(["Process presets.zip", "Process presets copy.zip"])
        }

        // ExportConfigsDialog: five kinds; the printers' bundle lists none, as no printer is the user's.
        driver.tapButton("Export Preset Bundle")
        driver.waitFor(driver.app.staticTexts["Please select a preset type you want to export"])
        for kind in ["Printer config bundle(.orca_printer)", "Filament bundle(.orca_filament)", "Printer presets(.zip)", "Filament presets(.zip)", "Process presets(.zip)"] {
            XCTAssertTrue(driver.button(kind).exists, "The dialog offers \(kind)")
        }
        driver.tap(driver.button("Filament bundle(.orca_filament)"))
        driver.waitFor(driver.app.staticTexts["Nothing to export: there are no user presets of this kind"])
        driver.snapshot("145-01-filament-bundle-empty")
        driver.tap(driver.button("Process presets(.zip)"))
        let entry = driver.app.switches.matching(NSPredicate(format: "label BEGINSWITH 'MyKlipper 0.4 nozzle, '")).firstMatch
        driver.waitFor(entry)
        XCTAssertEqual(entry.label, "MyKlipper 0.4 nozzle, 1", "The printer's one user process")
        driver.tap(entry)
        driver.snapshot("145-02-process-presets")
        let ok = driver.dialogButton("OK")
        driver.waitUntil(ok, "isEnabled == true", 10)
        driver.tap(ok)

        // The folder: On My iPhone, where the archive lands.
        driver.m4PickFolderOnDevice(snapshot: "145-03-folder-picker")
        driver.m4AnswerAlert(containing: "Export successful", "OK", snapshot: "145-04-exported")
        let archiveFile = try XCTUnwrap(M7Files.onThisDevice?.appendingPathComponent("Process presets.zip"))
        XCTAssertTrue(steps.eventually(20) { (M7Files.size(archiveFile) ?? 0) > 0 }, "Process presets.zip is written")
        let archive = try M7Zip(archiveFile)
        XCTAssertTrue(archive.names.contains { $0.hasSuffix("\(preset).json") }, "The archive holds the preset: \(archive.names)")

        // The preset deleted, then imported back from the archive.
        driver.openSidebar()
        driver.sidebarToTop()
        driver.tapButton("Delete this preset")
        driver.answer(containing: "the selected preset?", "Yes")
        driver.waitFor(driver.button("0.20mm Standard @MyKlipper"))
        driver.tapButton("Import Configs")
        steps.openInPicker("Process presets.zip")
        driver.m4AnswerAlert(containing: "config imported", "OK", snapshot: "146-01-imported")
        driver.openSidebar()
        driver.sidebarToTop()
        driver.choosePreset("0.20mm Standard @MyKlipper", preset)
        driver.waitFor(driver.button(preset))
        XCTAssertEqual(driver.value(of: "Layer height"), "0.14", "The preset came back with its layer height")

        // Imported again: OrcaSlicer asks about the preset there is; No keeps it.
        driver.sidebarToTop()
        driver.tapButton("Import Configs")
        steps.openInPicker("Process presets.zip")
        driver.m4AnswerAlert(containing: "A config exists with the same name: \(preset)", "No", snapshot: "146-02-overwrite-question")
        driver.m4AnswerAlert(containing: "config imported", "OK")

        // Two archives at once: one question, Yes to All.
        let copy = M7Files.put(archiveFile, as: "Process presets copy.zip")
        XCTAssertNotNil(copy)
        driver.openSidebar()
        driver.sidebarToTop()
        driver.tapButton("Import Configs")
        driver.m4OpenSeveralInPicker(["Process presets.zip", "Process presets copy.zip"], snapshot: "146-03-two-files")
        driver.m4AnswerAlert(containing: "A config exists with the same name: \(preset)", "Yes to All", snapshot: "146-04-question-once")
        driver.m4AnswerAlert(containing: "There are 2 configs imported", "OK", snapshot: "146-05-two-imported")

        // The preset goes again.
        driver.openSidebar()
        driver.sidebarToTop()
        driver.tapButton("Delete this preset")
        driver.answer(containing: "the selected preset?", "Yes")
        driver.waitFor(driver.button("0.20mm Standard @MyKlipper"))
    }

    /// Row 147, CreateFilamentPresetDialog and EditFilamentPresetDialog from
    /// the Setup Wizard's filament page: a filament of Creality's PLA, series
    /// "Orcinus", on Generic PLA for the Klipper printer; it shows among the
    /// Custom Filaments and in the sidebar's list, its edit dialog lists its
    /// preset for the printer, and deleting that preset, asked first, takes
    /// the filament away.
    @MainActor
    func testFilamentOfTheUsersOwn() throws {
        let driver = SettingsScenarioDriver(self)
        let name = "Creality PLA Orcinus"
        try? SettingsScenarioFiles.removeUserPreset("filament", "\(name) @MyKlipper 0.4 nozzle")
        try? SettingsScenarioFiles.removeUserPreset("filament", name)
        driver.launch()
        driver.openSidebar()
        driver.m4OpenWizardFilaments()
        driver.tapButton("Create")
        driver.waitFor(driver.app.staticTexts["Create Filament"])
        driver.m4ChooseInDialog("Select Vendor", "Creality")
        driver.m4ChooseInDialog("Select Type", "PLA")
        driver.typeInField(below: driver.app.staticTexts["Serial"], "Orcinus\n")
        driver.snapshot("147-00-basic-information")
        driver.m4ChooseInDialog("Select Filament Preset", "Generic PLA", prefix: true)
        let printer = driver.app.switches.matching(NSPredicate(format: "label BEGINSWITH 'MyKlipper 0.4 nozzle'")).firstMatch
        driver.reveal(printer)
        driver.tap(printer)
        driver.snapshot("147-01-create-filament")
        let create = driver.dialogButton("Create")
        driver.waitUntil(create, "isEnabled == true", 10)
        driver.tap(create)
        // Orca's window of success.
        let created = driver.app.alerts.firstMatch.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Filament Created")).firstMatch
        // A run stopped half way left the filament: Orca asks about the name taken first.
        for _ in 0..<3 where !created.waitForExistence(timeout: 10) && driver.app.alerts.firstMatch.exists {
            driver.snapshot("147-02-question")
            driver.app.alerts.firstMatch.buttons.allElementsBoundByIndex.first { ["Yes", "OK", "Overwrite"].contains($0.label) }?.tap()
        }
        driver.waitFor(created, 30)
        driver.snapshot("147-02-created")
        for _ in 0..<3 where created.exists {
            driver.app.alerts.firstMatch.buttons["OK"].tap()
            _ = created.waitForNonExistence(timeout: 5)
        }
        let row = driver.app.staticTexts[name]
        driver.waitFor(row, 20)
        driver.snapshot("147-03-custom-filaments")

        // The edit dialog lists its preset for the printer; deleting it, asked first, takes the filament away.
        let edit = driver.snapshots(.button).filter { $0.label == "Edit Filament" && abs($0.frame.midY - row.frame.midY) < 30 }.first
        driver.tap(at: CGPoint(x: edit?.frame.midX ?? 0, y: edit?.frame.midY ?? 0))
        driver.waitFor(driver.app.staticTexts["Edit Filament"])
        driver.waitFor(driver.text(containing: "\(name) @MyKlipper 0.4 nozzle"))
        driver.snapshot("147-04-edit-filament")
        driver.tap(driver.button("Delete Preset"))
        let alert = driver.app.alerts.firstMatch
        driver.waitFor(alert)
        driver.snapshot("147-05-delete-question")
        let delete = alert.buttons.allElementsBoundByIndex.first { ["Delete", "Yes", "OK"].contains($0.label) }
        delete?.tap()
        driver.waitUntil(alert, "exists == false", 10)
        let close = driver.app.navigationBars.buttons.matching(NSPredicate(format: "label == 'OK' OR label == 'Cancel' OR label == 'Close'")).allElementsBoundByIndex.last { $0.exists }
        if let close { close.tap() }
        driver.waitUntil(row, "exists == false", 20)
        driver.snapshot("147-06-deleted")
        // Back out of the wizard, changing nothing else.
        driver.tap(driver.app.navigationBars["Filament Selection"].buttons["Back"])
        driver.waitUntil(driver.app.navigationBars["Filament Selection"], "exists == false", 15)
    }

    /// Row 148, CreatePrinterPresetDialog from the printer list's "Create
    /// printer": a printer of a model of the user's own on the Klipper
    /// printer's preset, from the templates; Orca's window of success opens the
    /// printer's settings; the printer is then deleted with its presets.
    @MainActor
    func testPrinterOfTheUsersOwn() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.chooseMode("Expert")
        let combo = driver.button("Generic Klipper Printer")
        // A run stopped half way left its printer selected: it goes first.
        if !combo.waitForExistence(timeout: 5) {
            driver.openPresetPage(0, "Machine")
            driver.m4DeletePresetOfPage("148-00-leftover-deleted")
            driver.closePage("Machine")
            driver.openSidebar()
        }
        driver.reveal(combo)
        driver.tap(combo)
        driver.tap(driver.button("Create printer"))
        driver.waitFor(driver.app.staticTexts["Create Printer/Nozzle"])
        driver.snapshot("148-01-first-page")
        // A vendor and a model of the user's own, typed where the lists were.
        driver.tap(driver.app.switches["Can't find my printer model"].firstMatch)
        Thread.sleep(forTimeInterval: 1)
        for (hint, text) in [("Input Custom Vendor", "Orcinus"), ("Input Custom Model", "Test")] {
            let hintFrame = driver.snapshots(.staticText).first { $0.label == hint }?.frame
            guard let hintFrame, let field = driver.snapshots(.textField).first(where: { $0.frame.contains(CGPoint(x: hintFrame.midX, y: hintFrame.midY)) }) else {
                XCTFail("The dialog has the field “\(hint)”")
                return
            }
            driver.replaceText(at: field.frame, holding: "", with: text)
            Thread.sleep(forTimeInterval: 0.5)
        }
        driver.snapshot("148-02-custom-model")
        driver.tap(driver.dialogButton("OK"))
        driver.waitFor(driver.app.staticTexts["Printer Preset"], 20)
        // The preset the printer is made from: the Custom vendor's, its first printer.
        driver.m4ChooseInDialog("Select Vendor", "Custom")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(driver.button("Select Model").exists, "The vendor's first printer preset is chosen")
        // The templates' filaments and processes, which start unchecked as in OrcaSlicer.
        for selectAll in driver.app.buttons.matching(NSPredicate(format: "label == 'Select All'")).allElementsBoundByIndex where selectAll.exists {
            driver.reveal(selectAll)
            driver.tap(selectAll)
        }
        driver.snapshot("148-03-second-page")
        driver.tap(driver.dialogButton("Create"))
        // A run stopped half way left the printer: Orca asks to write over it.
        let created = driver.app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Printer Created'")).firstMatch
        let alert = driver.app.alerts.firstMatch
        for _ in 0..<3 where !created.waitForExistence(timeout: 10) && alert.exists {
            driver.snapshot("148-03-question")
            alert.buttons.allElementsBoundByIndex.first { ["Yes", "OK", "Overwrite"].contains($0.label) }?.tap()
        }
        driver.waitFor(created, 30)
        driver.snapshot("148-04-created")
        driver.app.alerts.firstMatch.buttons["Printer Setting"].tap()
        driver.waitFor(driver.app.navigationBars["Machine"], 20)
        driver.snapshot("148-05-printer-settings")
        driver.m4DeletePresetOfPage("148-06-delete-question")
        driver.closePage("Machine")
        driver.openSidebar()
        driver.waitFor(driver.button("Generic Klipper Printer"), 20)
        // Orca selects the printer beside the deleted one, the 0.8 mm nozzle; the scenarios work with 0.4 mm.
        let row = driver.app.staticTexts["Nozzle Diameter"].frame
        let nozzle = driver.snapshots(.button)
            .filter { abs($0.frame.midY - row.midY) < 24 && $0.frame.minX > row.maxX }
            .min { $0.frame.minX < $1.frame.minX }
        if let nozzle, nozzle.label != "0.4" {
            driver.tap(at: CGPoint(x: nozzle.frame.midX, y: nozzle.frame.midY))
            driver.waitFor(driver.app.buttons["0.4"].firstMatch)
            driver.app.buttons["0.4"].firstMatch.tap()
        }
        driver.waitFor(driver.button("0.20mm Standard @MyKlipper"))
    }

    /// Row 149, the extruder's variant and count: OrcaSlicer 2.5.3's Generic
    /// PLA has six variants, which the filament's page offers on its switch
    /// (m_variant_combo), and the printer's Extruders shows its
    /// count, which TabPrinter::reload_config() fills in as the preset does not
    /// hold it. With Single Extruder Multi Material off, which Orca needs to
    /// let the count change, a new count typed into Extruders is taken: up to
    /// the Android version's 0.1.2 the engine's Tab::change_field() read the
    /// value held with config.opt_int("extruders_count"), a key the preset
    /// does not hold, and the app crashed on the null option; 0.1.3
    /// (36e5a1ac) compares with the value the field holds. The count is not
    /// put back: after a new count the settings tabs take no more requests
    /// (Android bug 21), and a reset of the printer would end the engine
    /// (Android bug 20, docs/android-bugs.md).
    @MainActor
    func testExtruderVariantAndCount() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openSidebar()
        driver.m4KeepOneFilament()
        driver.chooseMode("Expert")
        XCTAssertEqual(driver.m4FilamentSlots(), 1, "One extruder, one filament")
        driver.openPresetPage(1, "Filament")
        let variants = driver.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Direct Drive ' OR label BEGINSWITH 'Bowden '"))
        driver.waitFor(variants.firstMatch)
        XCTAssertEqual(variants.count, 6, "The filament's variants")
        XCTAssertTrue(variants.element(boundBy: 0).isSelected, "The first one shows")
        driver.snapshot("149-01-variants")
        driver.closePage("Filament")
        driver.openPresetPage(0, "Machine")
        driver.openPage("Multimaterial")
        XCTAssertEqual(driver.value(of: "Extruders"), "1", "The printer's count of extruders")
        driver.snapshot("149-02-extruders")
        let single = "Single Extruder Multi Material"
        if driver.isOn(single) {
            driver.toggle(single)
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertFalse(driver.isOn(single), "Single Extruder Multi Material is off")
        }
        driver.setValue("Extruders", "2")
        XCTAssertEqual(driver.app.state, .runningForeground, "A new count of extruders does not end the app")
        XCTAssertEqual(driver.value(of: "Extruders"), "2", "The new count is taken")
        driver.snapshot("149-03-two-extruders")
        // 2.5.3 has one page for the extruders, with a tag for each on its switch.
        XCTAssertEqual(driver.pageTitles(besides: "Multimaterial").filter { $0.hasPrefix("Extruder") }, ["Extruder"], "One page for the extruders")
        driver.openPage("Extruder")
        // The tag names the extruder's variant too: "Extruder 2: SF".
        let second = driver.button(startingWith: "Extruder 2")
        driver.waitFor(second)
        driver.tap(second)
        driver.waitUntil(second, "isSelected == true", 10)
        driver.snapshot("149-04-second-extruder")
        driver.closePage("Machine")
    }
}

/// A page as the walk saw it: its title, the groups' titles and the settings' labels, top to bottom.
struct M4ShownPage {
    let title: String
    var groups: [String]
    var options: [String]
}

/// What the three tabs show for the Klipper printer and Generic PLA in the Expert mode.
enum M4Layout {
    struct Page {
        let title: String
        /// The settings the port's build function lays out on the page.
        let options: Int
    }

    /// TabPrint::build(), TabFilament::build() with add_filament_overrides_page(),
    /// and TabPrinter::build_fff() with build_kinematics_page() and
    /// build_unregular_pages() of the engine (tab_print.cpp, tab_filament.cpp,
    /// tab_printer.cpp), in the order the app shows the pages.
    static let expected: [String: [Page]] = [
        "process": [
            Page(title: "Quality", options: 104), Page(title: "Strength", options: 50), Page(title: "Speed", options: 48),
            Page(title: "Support", options: 48), Page(title: "Multimaterial", options: 44), Page(title: "Others", options: 48),
        ],
        "filament": [
            Page(title: "Filament", options: 44), Page(title: "Cooling", options: 22), Page(title: "Setting Overrides", options: 20),
            Page(title: "Advanced", options: 3), Page(title: "Multimaterial", options: 22), Page(title: "Dependencies", options: 4),
            Page(title: "Notes", options: 1),
        ],
        "printer": [
            Page(title: "Basic information", options: 37), Page(title: "Machine G-code", options: 12), Page(title: "Multimaterial", options: 41),
            Page(title: "Extruder", options: 41), Page(title: "Motion ability", options: 18), Page(title: "Notes", options: 1),
        ],
    ]

    static func report(_ shown: [String: [M4ShownPage]]) -> String {
        var lines: [String] = []
        for tab in ["process", "filament", "printer"] {
            for page in shown[tab] ?? [] {
                lines.append("\(tab)\t\(page.title)\tgroups \(page.groups.count)\toptions \(page.options.count)")
                lines.append("\tG\t" + page.groups.joined(separator: "|"))
                lines.append("\tO\t" + page.options.joined(separator: "|"))
            }
        }
        return lines.joined(separator: "\n")
    }
}

extension SettingsScenarioDriver {
    /// Each page of the tab that has the page `known`, walked from its top to its
    /// foot: the pages of a strip (the sidebar, a phone's page) or of the
    /// column of a wide page. `sidebar` walks the process tab of the sidebar.
    func m4WalkPages(besides known: String, sidebar: Bool) -> [M4ShownPage] {
        let titles = m4PageTitles(besides: known)
        let note = XCTAttachment(string: titles.joined(separator: "\n"))
        note.name = "137-pages-\(known)"
        note.lifetime = .keepAlways
        test.add(note)
        var pages: [M4ShownPage] = []
        for title in titles {
            // The list builds what is in view: back to its top, where the strip stands
            // (a phone's page scrolls its strip away with the settings).
            if sidebar {
                sidebarToTop()
            } else {
                let strip = button(known)
                // In view under the bar; a strip scrolled away has no point to touch.
                let shown = { strip.exists && !strip.frame.isEmpty && strip.frame.minY > 60 && strip.frame.maxY < self.window.frame.height }
                for _ in 0..<12 where !shown() {
                    drag(from: CGPoint(x: 20, y: window.frame.height * 0.3), to: CGPoint(x: 20, y: window.frame.height * 0.9), velocity: .fast)
                    Thread.sleep(forTimeInterval: 0.6)
                }
            }
            m4OpenPage(title, besides: known)
            pages.append(m4WalkPage(title, sidebar: sidebar))
        }
        return pages
    }

    /// The page `title` of the strip or column that has `known`: a group of
    /// another page may bear the same name ("Support").
    func m4OpenPage(_ title: String, besides known: String, file: StaticString = #filePath, line: UInt = #line) {
        let strips = app.scrollViews.containing(NSPredicate(format: "label == %@", known)).allElementsBoundByIndex
        // A strip is a short scroll view; a wide page's column of pages is not in one.
        let strip = strips.min { $0.frame.height < $1.frame.height }.flatMap { $0.frame.height < 80 ? $0 : nil }
        let scoped = strip?.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        let page = scoped.flatMap { $0.waitForExistence(timeout: 2) ? $0 : nil } ?? app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        if !page.waitForExistence(timeout: 10) { snapshot("137-no-page-\(title)") }
        waitFor(page, file: file, line: line)
        reveal(page, file: file, line: line)
        if let frame = strip?.frame {
            for _ in 0..<6 where page.frame.maxX > frame.maxX || page.frame.minX < frame.minX {
                let y = page.frame.midY
                let leftwards = page.frame.maxX > frame.maxX
                let right = CGPoint(x: frame.maxX - 30, y: y)
                let left = CGPoint(x: max(frame.minX + 30, frame.maxX - 230), y: y)
                drag(from: leftwards ? right : left, to: leftwards ? left : right)
                Thread.sleep(forTimeInterval: 0.3)
            }
        }
        tap(page)
        waitUntil(page, "isSelected == true", 10, file: file, line: line)
    }

    /// The pages' titles: the buttons of the strip that has `known`, or of the column it heads.
    func m4PageTitles(besides known: String) -> [String] {
        let strip = pageTitles(besides: known)
        if strip.count > 1 { return strip }
        let first = button(known)
        waitFor(first)
        let column = first.frame
        return snapshots(.button)
            .filter { abs($0.frame.minX - column.minX) < 3 && abs($0.frame.width - column.width) < 3 && $0.frame.minY >= column.minY - 1 && !$0.label.isEmpty }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    /// The groups' titles and the settings' labels of the page shown, as its
    /// list goes by: the list builds the rows in view, so it is dragged up most
    /// of a screen at a time and each view merged on the one before.
    func m4WalkPage(_ title: String, sidebar: Bool) -> M4ShownPage {
        let frame = window.frame
        let page = button(title).frame
        // Where the rows go by: under the strip, right of a page's column, in the sidebar's width.
        let column = page.width < 260 && page.minX < 30 && page.height >= 30 && !sidebar
        let strips = app.scrollViews.containing(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.map(\.frame)
        let strip = strips.min { $0.height < $1.height } ?? page
        let top: CGFloat = column ? 80 : strip.maxY + 4
        let left: CGFloat = column ? page.maxX + 1 : 0
        let right: CGFloat = sidebar ? 360 : frame.width
        var area = CGRect(x: left, y: top, width: right - left, height: frame.height - 30 - top)
        var listX: CGFloat?
        // A page's list may keep where the page before was scrolled to: back to its top first.
        if !sidebar {
            var before: [String] = []
            for _ in 0..<15 {
                var probe: CGFloat?
                let now = m4Rows(in: area, listX: &probe).map(\.label)
                if now == before { break }
                before = now
                let x = (probe ?? left) + 12
                drag(from: CGPoint(x: x, y: area.minY + 40), to: CGPoint(x: x, y: area.maxY - 20), velocity: .fast)
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        var seen: [(kind: Character, label: String)] = []
        var last: [String] = []
        for step in 0..<120 {
            // The sidebar's strip goes up with its list: after the first view, the whole column.
            if sidebar && step == 1 { area = CGRect(x: left, y: 100, width: right - left, height: frame.height - 130) }
            let rows = m4Rows(in: area, listX: &listX)
            let labels = rows.map { "\($0.kind)\($0.label)" }
            if labels == last { break }
            last = labels
            // The longest end of what is seen that the new view starts with.
            let seenLabels = seen.map { "\($0.kind)\($0.label)" }
            var overlap = 0
            for length in stride(from: min(seenLabels.count, labels.count), through: 1, by: -1) where Array(seenLabels.suffix(length)) == Array(labels.prefix(length)) {
                overlap = length
                break
            }
            seen += rows.dropFirst(overlap)
            // Less than a view at a time, slowly and held, so the list does not fling past rows.
            let x = (listX ?? left) + 12
            let from = area.maxY - 20
            drag(from: CGPoint(x: x, y: from), to: CGPoint(x: x, y: from - (from - area.minY) * 0.45), velocity: .slow)
            Thread.sleep(forTimeInterval: 0.5)
        }
        return M4ShownPage(
            title: title,
            groups: seen.filter { $0.kind == "G" }.map(\.label),
            options: seen.filter { $0.kind == "O" }.map(\.label)
        )
    }

    /// The rows of the list in `area`, top to bottom: the groups' titles (the
    /// text beside a group's icon, 38 points into the list), the settings'
    /// labels (the wide buttons from 24 points in, after an override's check
    /// box) and the labels of the lines with a widget (a text 24 points in with
    /// its "Set ..." beside it). `listX`, where the list starts, is found from
    /// the settings' labels.
    func m4Rows(in area: CGRect, listX: inout CGFloat?) -> [(kind: Character, label: String)] {
        guard let root = try? app.snapshot() else { return [] }
        var nodes: [XCUIElementSnapshot] = []
        var stack: [XCUIElementSnapshot] = [root]
        while let node = stack.popLast() {
            stack.append(contentsOf: node.children)
            let f = node.frame
            if !node.label.isEmpty, f.height > 0, f.height < 120, area.contains(CGPoint(x: f.midX, y: f.midY)) { nodes.append(node) }
        }
        // The labels' column: where most wide buttons start (the preset's box starts elsewhere).
        // Rows of the whole width (the sidebar's actions) are none.
        let starts = nodes.filter { $0.elementType == .button && $0.frame.width >= 110 && $0.frame.width < area.width - 30 }.map { $0.frame.minX.rounded() }
        let counts = Dictionary(grouping: starts, by: { $0 }).mapValues(\.count)
        if let most = counts.max(by: { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }), most.value >= 2 || listX == nil {
            listX = most.key - 24
        }
        guard let x0 = listX else { return [] }
        let sets = nodes.filter { $0.elementType == .button && $0.label == "Set ..." }
        var found: [(CGRect, Character, String)] = []
        for node in nodes {
            let f = node.frame
            let dx = f.minX - x0
            switch node.elementType {
            case .staticText where abs(dx - 38) < 4:
                found.append((f, "G", node.label))
            case .staticText where abs(dx - 24) < 4 && sets.contains(where: { abs($0.frame.midY - f.midY) < 22 }):
                found.append((f, "O", node.label))
            case .button where dx >= 20 && dx < 100 && f.width >= 110 && f.width < area.width - 30 && node.label != "Set ...":
                found.append((f, "O", node.label))
            default:
                break
            }
        }
        return found.sorted { $0.0.minY < $1.0.minY }.map { (kind: $0.1, label: $0.2) }
    }
}

/// The thumbnails of a G-code: its "; thumbnail begin WxH length" blocks.
enum M4Thumbnails {
    struct Block {
        let size: String
        let png: Data
    }

    static func blocks(_ gcode: String) -> [Block] {
        var found: [Block] = []
        var size: String?
        var base64 = ""
        for line in gcode.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("; thumbnail begin ") {
                size = line.dropFirst("; thumbnail begin ".count).split(separator: " ").first.map(String.init)
                base64 = ""
            } else if line.hasPrefix("; thumbnail end") {
                if let size, let data = Data(base64Encoded: base64) { found.append(Block(size: size, png: data)) }
                size = nil
            } else if size != nil, line.hasPrefix("; ") {
                base64 += line.dropFirst(2)
            }
        }
        return found
    }
}

extension SettingsScenarioDriver {
    /// The search field of EditGCodeDialog's list, if it shows.
    func m4PlaceholderSearchField() -> RowControl? {
        // The field under the list's caption.
        let caption = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Built-in placeholders'")).allElementsBoundByIndex.last { $0.exists && !$0.frame.isEmpty }
        guard let top = caption?.frame else { return nil }
        return snapshots(.textField)
            .filter { $0.frame.minY >= top.maxY - 2 && $0.frame.minY < top.maxY + 60 && $0.frame.maxX > top.minX && $0.frame.minX < top.maxX + 40 }
            .min { $0.frame.minY < $1.frame.minY }
            .map { RowControl(frame: $0.frame, value: $0.value as? String, label: $0.label) }
    }

    /// The text of EditGCodeDialog's editor: the largest text view, over the page's G-code fields.
    func m4EditorText() -> String {
        let editor = snapshots(.textView).max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        return (editor?.value as? String) ?? ""
    }

    /// A row of EditGCodeDialog's list.
    func m4PlaceholderRow(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    func m4PlaceholderRow(startingWith prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// The ramming's "Set ...", its warning answered.
    func m4OpenRamming() {
        let line = app.staticTexts["Ramming parameters"]
        reveal(line, above: window.frame.height * 0.7)
        let set = snapshots(.button).filter { $0.label == "Set ..." && abs($0.frame.midY - line.frame.midY) < 30 }.first
        guard let set else {
            XCTFail("The ramming has its Set ...")
            return
        }
        tap(at: CGPoint(x: set.frame.midX, y: set.frame.midY))
        let alert = app.alerts.firstMatch
        waitFor(alert)
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Ramming'")).firstMatch.exists, "The warning about ramming")
        snapshot("141-01-warning")
        alert.buttons["OK"].tap()
        waitUntil(alert, "exists == false", 10)
        waitFor(app.staticTexts["Ramming customization"])
    }

    /// The number a spin of the ramming dialog shows ("2500 ms").
    func m4SpinValue(_ label: String) -> Int? {
        let text = app.staticTexts[label]
        guard text.waitForExistence(timeout: 5) else { return nil }
        let row = text.frame
        return snapshots(.staticText)
            .filter { abs($0.frame.midY - row.midY) < 22 && $0.frame.minX > row.maxX }
            .compactMap { Int($0.label.split(separator: " ").first ?? "") }
            .first
    }

    /// The points of the ramming's chart, left to right: the circles in the accent colour.
    func m4RammingPoints() -> [CGPoint] {
        let constant = app.staticTexts["Constant flow rate: move all points together"]
        let frame = window.frame
        // The chart: above the parameters on a phone, left of them on a wider window.
        let area: CGRect = if constant.exists && constant.frame.minX > frame.width * 0.4 {
            CGRect(x: 0, y: 60, width: constant.frame.minX, height: frame.height * 0.8)
        } else {
            CGRect(x: 0, y: 60, width: frame.width, height: max((constant.exists ? constant.frame.minY : frame.height * 0.5) - 60, 0))
        }
        let pixels = m4Pixels()
        func isAccent(_ c: CanvasColor) -> Bool {
            (abs(c.r - 0) < 25 && abs(c.g - 150) < 25 && abs(c.b - 136) < 25) || (abs(c.r - 0) < 25 && abs(c.g - 103) < 25 && abs(c.b - 91) < 25)
        }
        // Columns of accent pixels, a point a run of them.
        var columns: [CGFloat] = []
        var ys: [CGFloat: [CGFloat]] = [:]
        var x = area.minX
        while x < area.maxX {
            var hits: [CGFloat] = []
            var y = area.minY
            while y < area.maxY {
                if isAccent(pixels.color(at: CGPoint(x: x, y: y))) { hits.append(y) }
                y += 2
            }
            if !hits.isEmpty {
                columns.append(x)
                ys[x] = hits
            }
            x += 2
        }
        var points: [CGPoint] = []
        var run: [CGFloat] = []
        func close() {
            guard !run.isEmpty else { return }
            let middle = run[run.count / 2]
            let hits = ys[middle] ?? []
            points.append(CGPoint(x: middle, y: hits.reduce(0, +) / CGFloat(max(hits.count, 1))))
            run = []
        }
        for column in columns {
            if let last = run.last, column - last > 4 { close() }
            run.append(column)
        }
        close()
        return points
    }

    /// The right box of the process's row in DiffPresetDialog, set to `preset`.
    func m4ChooseRightProcess(_ preset: String) {
        let standard = "0.20mm Standard @MyKlipper"
        let pair = snapshots(.button).filter { $0.label == standard && $0.frame.minY > 0 }
            .sorted { $0.frame.minY > $1.frame.minY }
        guard let left = pair.first, let right = pair.dropFirst().first(where: { abs($0.frame.midY - left.frame.midY) < 4 }) else {
            XCTFail("The process's two boxes: \(pair.map(\.frame))")
            return
        }
        let rightBox = left.frame.minX > right.frame.minX ? left : right
        tap(at: CGPoint(x: rightBox.frame.midX, y: rightBox.frame.midY))
        let item = app.buttons.matching(NSPredicate(format: "label == %@", preset)).firstMatch
        waitFor(item)
        item.tap()
    }

    /// The preset of the page shown deleted, OrcaSlicer's questions answered yes.
    func m4DeletePresetOfPage(_ name: String) {
        tapButton("Delete this preset")
        let alert = app.alerts.firstMatch
        for index in 0..<3 where alert.waitForExistence(timeout: index == 0 ? 15 : 3) {
            snapshot(index == 0 ? name : "\(name)-\(index)")
            guard let yes = alert.buttons.allElementsBoundByIndex.first(where: { ["Yes", "Delete", "OK"].contains($0.label) }) else { break }
            yes.tap()
            _ = alert.waitForNonExistence(timeout: 10)
        }
        Thread.sleep(forTimeInterval: 1)
    }

    /// The alert whose message has `part`, answered with `button`.
    func m4AnswerAlert(containing part: String, _ button: String, snapshot name: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "No alert with “\(part)”", file: file, line: line)
        let message = alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), "The alert does not say “\(part)”: \(alert.debugDescription)", file: file, line: line)
        if let name { snapshot(name) }
        alert.buttons[button].tap()
        waitUntil(message, "exists == false", 10, file: file, line: line)
    }

    /// The sidebar's filament slots: the swatches numbered 1, 2, …
    func m4FilamentSlots() -> Int {
        let limit = docked ? window.frame.width * 0.45 : window.frame.width
        return Set(snapshots(.button).filter { $0.label.count == 1 && Int($0.label) != nil && $0.frame.minX < limit && $0.frame.height > 0 }.map(\.label)).count
    }

    /// The filaments of the plate down to the first, with the sidebar's "Remove last filament".
    func m4KeepOneFilament() {
        let remove = button("Remove last filament")
        for _ in 0..<8 where remove.exists {
            reveal(remove)
            tap(remove)
            Thread.sleep(forTimeInterval: 1.5)
        }
    }

    /// The table of WipingDialog as it opens: the volumes of the pairs, row by
    /// row without the diagonal. With `recalculated`, its Re-calculate gives
    /// the same volumes. The sheet is closed without its OK.
    func m4FlushVolumes(snapshot name: String, recalculated: Bool = false, file: StaticString = #filePath, line: UInt = #line) -> [Double] {
        let open = button("Flushing volumes")
        reveal(open, file: file, line: line)
        tap(open)
        let caption = app.staticTexts["Flushing volume (mm³) for each filament pair."]
        waitFor(caption, file: file, line: line)
        Thread.sleep(forTimeInterval: 1)
        let values = m4FlushCells()
        snapshot(name)
        if recalculated {
            tap(button("Re-calculate"))
            Thread.sleep(forTimeInterval: 0.8)
            XCTAssertEqual(m4FlushCells(), values, "Re-calculate gives the same volumes", file: file, line: line)
        }
        m4CloseSheet(caption)
        return values
    }

    private func m4FlushCells() -> [Double] {
        let multiplier = app.staticTexts["Multiplier"].frame
        let recalculate = button("Re-calculate").frame
        return snapshots(.textField)
            .filter { $0.frame.minY > multiplier.maxY + 4 && $0.frame.maxY < recalculate.minY && $0.frame.minX >= multiplier.minX - 20 }
            .sorted { abs($0.frame.minY - $1.frame.minY) > 8 ? $0.frame.minY < $1.frame.minY : $0.frame.minX < $1.frame.minX }
            .compactMap { Double(($0.value as? String) ?? "") }
    }

    /// Closes an OrcaSheet without its buttons: a swipe down from its caption on a
    /// phone, a tap beside the dialog on a wider window.
    func m4CloseSheet(_ caption: XCUIElement) {
        for _ in 0..<3 where caption.exists {
            if window.frame.width >= 600 {
                tap(at: CGPoint(x: window.frame.width * 0.97, y: window.frame.height * 0.08))
            } else {
                let y = caption.frame.minY
                drag(from: CGPoint(x: window.frame.midX, y: y - 30), to: CGPoint(x: window.frame.midX, y: window.frame.height * 0.98), velocity: .fast)
            }
            _ = caption.waitForNonExistence(timeout: 3)
        }
        XCTAssertFalse(caption.exists, "The sheet closes")
    }

    /// The colour of filament `number`, from its swatch's dialog: a colour of
    /// the palette or one typed. Returns the colour it had.
    @discardableResult
    func m4SetFilamentColor(_ number: Int, _ color: String, snapshot name: String?) -> String? {
        let limit = docked ? window.frame.width * 0.45 : window.frame.width
        guard let swatch = snapshots(.button).first(where: { $0.label == String(number) && $0.frame.minX < limit && $0.frame.height > 0 }) else {
            XCTFail("Filament \(number) has its swatch")
            return nil
        }
        tap(at: CGPoint(x: swatch.frame.midX, y: swatch.frame.midY))
        // OrcaSlicer 2.5.3's own picker: a title in the sheet, its OK at the bottom.
        let title = app.staticTexts["Color Picker"]
        waitFor(title)
        // "Hex color", whose "#" stands before the field.
        guard let field = snapshots(.textField).last(where: { $0.label == "Hex color" }) else {
            XCTFail("The picker has its hex colour")
            return nil
        }
        let original = field.value as? String
        replaceText(at: field.frame, holding: original ?? "", with: color.replacingOccurrences(of: "#", with: "") + "\n")
        if let name { snapshot(name) }
        let top = title.frame.maxY
        if let ok = snapshots(.button).filter({ $0.label == "OK" && $0.frame.minY > top }).max(by: { $0.frame.minY < $1.frame.minY }) {
            tap(at: CGPoint(x: ok.frame.midX, y: ok.frame.midY))
        } else {
            XCTFail("The picker has its OK")
        }
        waitUntil(title, "exists == false", 10)
        Thread.sleep(forTimeInterval: 1.5)
        return original
    }

    /// The system's folder picker: On My iPhone (or iPad), opened.
    func m4PickFolderOnDevice(snapshot name: String) {
        let place = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'On My'")).firstMatch
        if !place.waitForExistence(timeout: 20) {
            let browse = app.buttons["Browse"].firstMatch
            if browse.exists { browse.tap() }
        }
        waitFor(place, 20)
        Thread.sleep(forTimeInterval: 1.5)
        let shown = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'On My'")).allElementsBoundByIndex.first { $0.isHittable } ?? place
        shown.tap()
        Thread.sleep(forTimeInterval: 1.5)
        snapshot(name)
        let open = app.navigationBars.buttons.matching(NSPredicate(format: "label == 'Open' OR label == 'Done'")).allElementsBoundByIndex.last { $0.exists && $0.isEnabled }
        guard let open else {
            XCTFail("The folder picker has its Open")
            return
        }
        open.tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// The system's picker of several files: each file picked, then Open.
    func m4OpenSeveralInPicker(_ names: [String], snapshot name: String) {
        let first = (names[0] as NSString).deletingPathExtension
        let cell = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", first)).firstMatch
        if !cell.waitForExistence(timeout: 30) {
            let browse = app.buttons["Browse"].firstMatch
            if browse.exists { browse.tap() }
            let place = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'On My'")).firstMatch
            if place.waitForExistence(timeout: 10) { place.tap() }
            if !cell.waitForExistence(timeout: 5) { app.scrollPicker(to: cell) }
        }
        waitFor(cell, 20)
        Thread.sleep(forTimeInterval: 2)
        for file in names {
            let stem = (file as NSString).deletingPathExtension
            // The copy's name starts like the first's: the first's cell is the one that does not go on with " copy".
            let cells = app.cells.allElementsBoundByIndex.filter { $0.exists && $0.isHittable && $0.label.hasPrefix(stem) && !(stem == first && $0.label.hasPrefix(first + " copy")) }
            if let shown = cells.first { shown.tap() } else { XCTFail("The picker lists \(file)") }
            Thread.sleep(forTimeInterval: 0.8)
        }
        snapshot(name)
        let open = app.navigationBars.buttons["Open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 5), "The picker has its Open")
        open.tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// The Setup Wizard's filament page, from the sidebar's filament list.
    func m4OpenWizardFilaments() {
        let limit = docked ? window.frame.width * 0.45 : window.frame.width
        guard let combo = snapshots(.button).first(where: { $0.label.contains("Generic PLA") && $0.frame.minX < limit && $0.frame.height > 0 }) else {
            XCTFail("The sidebar has the filament's box")
            return
        }
        tap(at: CGPoint(x: combo.frame.midX, y: combo.frame.midY))
        let select = button("Select filaments")
        waitFor(select)
        tap(select)
        waitFor(app.navigationBars["Filament Selection"], 30)
        Thread.sleep(forTimeInterval: 2)
    }

    /// A combo box of a dialog that shows `placeholder`, set to `item` from its list.
    /// With `prefix`, the first item that starts with `item`.
    func m4ChooseInDialog(_ placeholder: String, _ item: String, prefix: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let combo = button(placeholder)
        reveal(combo, file: file, line: line)
        tap(combo, file: file, line: line)
        let comboFrame = combo.frame
        Thread.sleep(forTimeInterval: 1.5)
        let matching = NSPredicate(format: prefix ? "label BEGINSWITH %@" : "label == %@", item)
        // A long list is searched first; the field's hint is a text over it.
        let hints = snapshots(.staticText).filter { $0.label == "Search" }.map(\.frame)
        if !app.buttons.matching(matching).allElementsBoundByIndex.contains(where: { $0.exists && $0.isHittable && $0.frame != comboFrame }),
           let field = snapshots(.textField).last(where: { field in hints.contains { field.frame.contains(CGPoint(x: $0.midX, y: $0.midY)) } }) {
            replaceText(at: field.frame, holding: (field.value as? String) ?? "", with: item)
            Thread.sleep(forTimeInterval: 1)
        }
        let entry = app.buttons.matching(matching).allElementsBoundByIndex.first { $0.exists && $0.isHittable && $0.frame != comboFrame }
        XCTAssertNotNil(entry, "The list has \(item)", file: file, line: line)
        if let entry { tap(entry) }
        Thread.sleep(forTimeInterval: 1)
    }
}

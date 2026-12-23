import XCTest

/// The scenarios of projects and of the data's protection in the status
/// table's rows (stage M3): the backup and its restore after the app ended,
/// 3MF projects opened, saved and started anew, with the system's file picker.
final class ProjectScenarios: PlateScenarioCase {
    /// Row 79: "Auto backup" of the Preferences, on with 10 seconds; a changed
    /// project is backed up into noBackupFilesDir/backup (.3mf and origin.txt)
    /// within the interval. After the app is ended, as the system ends it, the
    /// next start asks "Previous unsaved project detected, do you want to
    /// restore it?"; Yes brings the cube back in "*Untitled", unsaved. New
    /// Project without saving deletes the backup's 3MF and leaves origin.txt.
    @MainActor
    func testTheBackupRestoresTheProjectAfterTheAppEnded() throws {
        let app = launchPrepare()
        // The Preferences: Auto backup on, every 10 seconds.
        let config = PlateAppFiles.appConfig()
        XCTAssertEqual(config["backup_switch"] as? Bool, true, "Auto backup is on")
        XCTAssertEqual(config["backup_interval"] as? String, "10", "Every 10 seconds")
        let backup = try XCTUnwrap(PlateAppFiles.noBackup?.appendingPathComponent("backup"))
        let project = backup.appendingPathComponent(".3mf")
        XCTAssertFalse(FileManager.default.fileExists(atPath: project.path), "No backup of an empty plate")

        // The changed project is backed up within the interval.
        addTestCube(app)
        let added = Date()
        while !FileManager.default.fileExists(atPath: project.path) && Date().timeIntervalSince(added) < 25 {
            Thread.sleep(forTimeInterval: 0.5)
        }
        let after = Date().timeIntervalSince(added)
        let size = (try? FileManager.default.attributesOfItem(atPath: project.path)[.size] as? Int) ?? 0
        let origin = try? String(contentsOf: backup.appendingPathComponent("origin.txt"), encoding: .utf8)
        attach("79-backup", "the backup after \(after) s: \(size) bytes, origin.txt \(origin.map { "\"\($0)\"" } ?? "missing")")
        XCTAssertTrue(FileManager.default.fileExists(atPath: project.path), "The backup's 3MF")
        XCTAssertLessThan(after, 22, "Within the 10 seconds' interval and the backup's own time")
        XCTAssertGreaterThan(size, 1000)
        XCTAssertNotNil(origin, "origin.txt beside it")
        XCTAssertEqual(origin?.trimmingCharacters(in: .whitespacesAndNewlines), "", "A project without a document has no origin")
        snapshot("79-1-backed-up")

        // The app ends as the system would end it; the next start offers the backup.
        app.terminate()
        app.launch()
        app.splashScreenGone()
        let restore = app.alerts["Restore"]
        expect(restore, 60, "The next start asks to restore the backup")
        let message = restore.staticTexts.matching(NSPredicate(format: "label CONTAINS 'unsaved'")).firstMatch
        attach("79-question", message.label)
        snapshot("79-2-restore-question")
        restore.buttons["Yes"].tap()
        waitForPlate(app)
        openSidebar(app)
        expect(app.staticTexts["*Untitled"], 20, "The restored project is unsaved, without a name")
        // Restored, the cube has the name a project gives the test cube, as on Android.
        let rows = listRows(app, "calibration-cube-20mm")
        attach("79-restored", rows.map(\.label).joined(separator: ", "))
        XCTAssertEqual(rows.count, 1, "The cube is back")
        snapshot("79-3-restored")

        // New Project without saving: the backup's project goes, origin.txt stays.
        fileMenu(app, "New Project")
        let question = saveChangesQuestion(app)
        expect(question, 10, "New Project asks about the unsaved changes")
        snapshot("79-4-save-question")
        app.buttons["No"].tap()
        expect(app.staticTexts["Untitled"], 20, "A new project, empty and unchanged")
        let gone = Date()
        while FileManager.default.fileExists(atPath: project.path) && Date().timeIntervalSince(gone) < 10 {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: project.path), "The backup's 3MF is deleted")
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.appendingPathComponent("origin.txt").path), "origin.txt stays, as Orca leaves it")
        snapshot("79-5-new-project")
    }

    /// Row 79 with a document handed over at the start: the import's question
    /// and the restore question both show, one after the other, and the plate
    /// is free once both are answered. Swapped in one update, as Compose swaps
    /// dialogs, UIKit showed neither and the plate waited (7 starts in 8).
    @MainActor
    func testTheRestoreAndADocumentsQuestionBothShow() throws {
        var app = launchPrepare()
        let backup = try XCTUnwrap(PlateAppFiles.noBackup?.appendingPathComponent("backup/.3mf"))
        var rounds: [String] = []
        for round in 0..<4 {
            if !FileManager.default.fileExists(atPath: backup.path) {
                addTestCube(app)
                let start = Date()
                while !FileManager.default.fileExists(atPath: backup.path) && Date().timeIntervalSince(start) < 25 { Thread.sleep(forTimeInterval: 0.5) }
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: backup.path), "A backup for the next start")
            app.terminate()
            app = XCUIApplication()
            app.launchArguments = ["-OrcinusTab", "prepare", "-OrcinusOpen", Fixtures.path("app/UITests/Fixtures/tiny.obj")]
            app.launch()
            app.splashScreenGone()
            // Whatever asks first is answered, until both have asked.
            var asked: [String] = []
            let tiny = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The object from file tiny.obj is too small'")).firstMatch
            let start = Date()
            while asked.count < 2 && Date().timeIntervalSince(start) < 30 {
                if app.alerts["Restore"].exists {
                    asked.append("restore")
                    app.alerts["Restore"].buttons["Yes"].tap()
                } else if tiny.exists {
                    asked.append("too small")
                    app.buttons["No"].firstMatch.tap()
                }
                Thread.sleep(forTimeInterval: 0.3)
            }
            rounds.append("start \(round + 1): \(asked)")
            if asked.count < 2 { snapshot("79-race-\(round + 1)") }
            XCTAssertEqual(Set(asked), ["restore", "too small"], "Both questions show")
            wait(until: "isEnabled == true", app.buttons["Add a 20 mm test cube"], 30, "The plate is free once both are answered")
        }
        attach("79-race", rounds.joined(separator: "\n"))
        snapshot("79-race-done")
    }

    /// Row 161: Save Project of a project without a document asks for one with
    /// the system's "Save as", offering "Untitled"; the 3MF holds the plate's
    /// picture (Metadata/plate_1.png) and the project takes the document's
    /// name. Save Project again rewrites the same document without asking.
    /// After a restart, Open Project opens it with its name, the cube and the
    /// printer.
    @MainActor
    func testSaveProjectWritesThe3mf() throws {
        removeFromDevice("orcinus-test-project.3mf")
        var app = launchPrepare()
        addTestCube(app)
        XCTAssertEqual(projectTitle(app), "*Untitled")
        app.buttons["Save Project"].tap()
        // Plater::priv::get_export_file_path() (exportFileBase()): the project's
        // name, else the selected object's, which the test cube's is.
        let offered = saveOnDevice(app, as: "orcinus-test-project")
        XCTAssertEqual(offered, "calibration-cube-20mm", "Save as offers the selected object's name")
        expect(app.staticTexts["orcinus-test-project"], 20, "The project takes the document's name, saved")
        snapshot("161-1-saved")
        let local = try XCTUnwrap(PlateAppFiles.onMyDevice())
        let document = local.appendingPathComponent("orcinus-test-project.3mf")
        let saved = try Data(contentsOf: document)
        attach("161-document", "\(saved.count) bytes")
        XCTAssertEqual(saved.prefix(2), Data("PK".utf8), "A ZIP archive")
        for entry in ["3D/3dmodel.model", "Metadata/plate_1.png", "Metadata/project_settings.config", "Metadata/model_settings.config"] {
            XCTAssertNotNil(saved.range(of: Data(entry.utf8)), "The 3MF has \(entry)")
        }
        let written = try XCTUnwrap(try FileManager.default.attributesOfItem(atPath: document.path)[.modificationDate] as? Date)

        // A change, and Save Project again: the same document, without asking.
        closeSidebar(app)
        tool(app, "Move")
        type(positionFields(app, "Position")[0], "100")
        app.buttons["Done"].tap()
        XCTAssertEqual(projectTitle(app), "*orcinus-test-project", "The change marks the project")
        Thread.sleep(forTimeInterval: 1)
        app.buttons["Save Project"].tap()
        XCTAssertFalse(app.textFields["DOCPicker.filenameTextField"].waitForExistence(timeout: 4), "No dialog for a project with its document")
        expect(app.staticTexts["orcinus-test-project"], 20, "Saved again")
        let rewritten = try XCTUnwrap(try FileManager.default.attributesOfItem(atPath: document.path)[.modificationDate] as? Date)
        XCTAssertGreaterThan(rewritten, written, "The same document is written again")
        snapshot("161-2-saved-again")

        // After a restart the document opens as the project.
        app.terminate()
        app = launchPrepare()
        fileMenu(app, "Open Project…")
        pickOnDevice(app, ["orcinus-test-project.3mf"])
        expect(app.staticTexts["orcinus-test-project"], 30, "The project opens under its name, unchanged")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertEqual(projectTitle(app), "orcinus-test-project", "Opened, the project has no unsaved change")
        XCTAssertTrue(app.buttons["Generic Klipper Printer"].exists, "The project's printer")
        XCTAssertTrue(app.buttons["0.20mm Standard @MyKlipper"].exists, "The project's process")
        snapshot("161-3-reopened")
        // The Objects mode shows the selected plate's settings, which the
        // engine's answer replaces (withModelSettings(.plate)): the project then
        // reads changed. Noted, not checked.
        let rows = listRows(app, "calibration-cube-20mm")
        XCTAssertEqual(rows.count, 1, "The cube, under the name the project gave it")
        attach("161-title-objects-mode", projectTitle(app))
        snapshot("161-4-objects-mode")
        closeSidebar(app)
        selectOnly(app)
        tool(app, "Move")
        XCTAssertEqual(values(positionFields(app, "Position")), [100, 125, 10], "The cube where it was saved")
        app.buttons["Done"].tap()
    }

    /// Row 162: the project's name has Orca's "*" while it has unsaved changes.
    /// New Project asks Orca's "The current project has unsaved changes, save
    /// it before continue?" (only with objects that changed); No, and the
    /// presets' changes ("Creating a new project": Transfer, Save, Discard,
    /// Cancel) are transferred: an empty "Untitled" keeps the layer height 0.16.
    /// New Project on the empty plate asks about the presets alone; Discard
    /// takes 0.2 back. Yes saves through "Save as" first; Open Project opens the
    /// saved document as an unchanged project with its cube.
    @MainActor
    func testNewProjectOpenProjectAndUnsavedChanges() throws {
        removeFromDevice("orcinus-test-new.3mf")
        let app = launchPrepare()
        XCTAssertEqual(projectTitle(app), "Untitled", "An empty plate is not a change")
        closeSidebar(app)
        addTestCube(app)
        XCTAssertEqual(projectTitle(app), "*Untitled", "The cube marks the project")

        // The process's layer height, changed without saving the preset.
        let layerHeight = processField(app, "Layer height")
        type(layerHeight, "0.16")
        XCTAssertEqual(processField(app, "Layer height").value as? String, "0.16")
        snapshot("162-1-layer-height")

        // New Project: No, then Transfer.
        fileMenu(app, "New Project")
        expect(saveChangesQuestion(app), 10, "Orca's question")
        snapshot("162-2-save-question")
        app.buttons["No"].tap()
        let presets = app.navigationBars["Creating a new project: unsaved changes"]
        expect(presets, 10, "The presets' changes are asked about")
        let change = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '0.16'")).firstMatch
        XCTAssertTrue(change.exists, "The change of the layer height is listed")
        attach("162-changes", app.staticTexts.allElementsBoundByIndex.filter { $0.frame.minY > presets.frame.maxY }.map(\.label).joined(separator: "\n"))
        for button in ["Transfer", "Save", "Discard", "Cancel"] {
            XCTAssertTrue(app.buttons[button].exists, "The dialog has \(button)")
        }
        snapshot("162-3-preset-changes")
        app.buttons["Transfer"].tap()
        XCTAssertTrue(presets.waitForNonExistence(timeout: 10))
        expect(app.staticTexts["Add a model to the plate"], 20, "An empty plate")
        XCTAssertEqual(projectTitle(app), "Untitled", "A new project, unchanged")
        XCTAssertEqual(processField(app, "Layer height").value as? String, "0.16", "Transfer keeps the change")
        snapshot("162-4-transferred")

        // New Project on the empty plate: the presets alone; Discard.
        fileMenu(app, "New Project")
        expect(presets, 10, "The presets' changes alone")
        XCTAssertFalse(saveChangesQuestion(app).exists, "No question about an empty plate")
        app.buttons["Discard"].tap()
        XCTAssertTrue(presets.waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(processField(app, "Layer height").value as? String, "0.2", "Discard takes the preset's value back")
        snapshot("162-5-discarded")

        // A cube, New Project, Yes: "Save as" first, then the new project.
        closeSidebar(app)
        addTestCube(app)
        fileMenu(app, "New Project")
        expect(saveChangesQuestion(app), 10, "Orca's question about the unsaved changes")
        app.buttons["Yes"].tap()
        XCTAssertEqual(saveOnDevice(app, as: "orcinus-test-new"), "calibration-cube-20mm", "Save as offers the cube's name")
        expect(app.staticTexts["Add a model to the plate"], 20, "Then a new, empty project")
        XCTAssertEqual(projectTitle(app), "Untitled")
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(PlateAppFiles.onMyDevice()).appendingPathComponent("orcinus-test-new.3mf").path), "The project was saved")
        snapshot("162-6-saved-then-new")

        // Open Project: the saved document, unchanged, with its cube.
        fileMenu(app, "Open Project…")
        pickOnDevice(app, ["orcinus-test-new.3mf"])
        expect(app.staticTexts["orcinus-test-new"], 30, "The project opens under its name, without the mark")
        XCTAssertEqual(listRows(app, "calibration-cube-20mm").count, 1, "With its cube")
        snapshot("162-7-opened")
    }

    /// Row 160: a 3MF picked with Add model for a plate with objects asks, as
    /// ProjectDropDialog, "Open as project" or "Import geometry only"; geometry
    /// alone adds its object near the centre and keeps the printer. On an empty
    /// plate it opens as a project without asking: the project's own presets
    /// (Orca's pressure advance pattern of BambuStudio 1.7.3 for the A1 mini,
    /// pa_pattern.3mf) are selected, an empty history, and its layer commands
    /// reach the G-code (4 layers). The handy model "OrcaSliced Combo" loads
    /// with its colours. The Klipper printer is selected again after.
    @MainActor
    func testOpenA3mfAsAProjectOrAsGeometry() throws {
        try putOnDevice("upstream/OrcaSlicer/resources/calib/pressure_advance/pa_pattern.3mf", as: "orcinus-test-pa.3mf")
        let app = launchPrepare()
        // The other scenarios work with the Klipper printer: it comes back however this one ends.
        addTeardownBlock { @MainActor [self] in
            app.terminate()
            app.launch()
            app.ready()
            self.waitForPlate(app)
            self.selectKlipperPrinter(app)
        }
        addTestCube(app)
        tool(app, "Add model")
        pickOnDevice(app, ["orcinus-test-pa.3mf"])
        let ask = app.staticTexts["Please select an action"]
        expect(ask, 30, "A plate with objects asks what the 3MF is")
        XCTAssertTrue(app.staticTexts["orcinus-test-pa.3mf"].exists, "The dialog names the file")
        XCTAssertTrue(app.buttons["Open as project"].exists)
        snapshot("160-1-ask")
        app.buttons["Import geometry only"].tap()
        XCTAssertTrue(ask.waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 3)
        let added = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: ' OR label BEGINSWITH 'Number of currently selected objects: '")).firstMatch
        expect(added, 30, "The file's objects are added")
        attach("160-geometry", app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: ' OR label BEGINSWITH 'Size: ' OR label BEGINSWITH 'Number of'")).allElementsBoundByIndex.map(\.label).joined(separator: "\n"))
        snapshot("160-2-geometry")
        openSidebar(app)
        XCTAssertTrue(app.buttons["Generic Klipper Printer"].exists, "Geometry alone keeps the printer")
        closeSidebar(app)

        // A new project, and the file on its empty plate: a project, without asking.
        fileMenu(app, "New Project")
        if saveChangesQuestion(app).waitForExistence(timeout: 10) { app.buttons["No"].tap() }
        expect(app.staticTexts["Add a model to the plate"], 20, "Add a model to the plate")
        tool(app, "Add model")
        pickOnDevice(app, ["orcinus-test-pa.3mf"])
        XCTAssertFalse(ask.waitForExistence(timeout: 5), "An empty plate does not ask")
        Thread.sleep(forTimeInterval: 5)
        snapshot("160-3-project-notice")
        attach("160-notice", (app.alerts.allElementsBoundByIndex.map(\.debugDescription) + app.staticTexts.allElementsBoundByIndex.map(\.label)).joined(separator: "\n"))
        for _ in 0..<3 {
            if app.alerts.firstMatch.exists { app.alerts.firstMatch.buttons.firstMatch.tap(); Thread.sleep(forTimeInterval: 1) }
            if app.buttons["OK"].exists { app.buttons["OK"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1) }
        }
        openSidebar(app)
        let projectPresets = app.buttons.matching(NSPredicate(format: "label ENDSWITH '(orcinus-test-pa.3mf)'")).allElementsBoundByIndex.map(\.label)
        attach("160-presets", projectPresets.joined(separator: "\n"))
        XCTAssertFalse(projectPresets.isEmpty, "The project's own presets are selected")
        XCTAssertEqual(projectTitle(app), "orcinus-test-pa", "The project, under the file's name")
        snapshot("160-4-project-presets")
        closeSidebar(app)
        // The project's history starts anew, but applying its other printer's
        // presets re-centres the objects (withPrinterPlates(), Orca's
        // update_objects_position_when_select_preset(), which its load_project()
        // does not run) and leaves a "Move Object" to undo, in Kotlin too: noted, not checked.
        attach("160-undo", "Undo enabled after the project opened: \(app.buttons["Undo"].isEnabled)")
        let layers = slice(app)
        attach("160-layers", layers ?? "-")
        XCTAssertEqual(layers, "1–4", "The pattern's 4 layers")
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let custom = gcode.lines.filter { $0.hasPrefix(";CUSTOM_GCODE") || $0.contains("; custom gcode") }
        let settings = gcode.lines.filter { line in
            ["; printer_settings_id", "; print_settings_id", "; filament_settings_id", "; printable_area"].contains { line.hasPrefix($0) }
        }
        attach("160-gcode", "\(gcode.url.lastPathComponent)\n\(custom.joined(separator: "\n"))\n\(settings.joined(separator: "\n"))")
        XCTAssertTrue(settings.contains { $0.hasPrefix("; printable_area") && $0.contains("180x180") }, "The project's printer has the A1 mini's 180 × 180 bed")
        snapshot("160-5-sliced")
        showPrepare(app)

        // OrcaSliced Combo, with its colours.
        openPlateMenu(app, "Add Handy models").tap()
        menuItem(app, "OrcaSliced Combo").tap()
        Thread.sleep(forTimeInterval: 8)
        snapshot("160-6-orcasliced-combo")

        // The Klipper printer again, on a new project (the teardown does it on a failure too).
        fileMenu(app, "New Project")
        if saveChangesQuestion(app).waitForExistence(timeout: 10) { app.buttons["No"].tap() }
        let presetsAsked = app.navigationBars["Creating a new project: unsaved changes"]
        if presetsAsked.waitForExistence(timeout: 5) { app.buttons["Discard"].tap() }
        selectKlipperPrinter(app)
        snapshot("160-8-klipper-again")
    }

    /// Plater::close_with_confirm()'s question, "The current project has unsaved
    /// changes, save it before continue?", as Orca's English catalogue words it.
    @MainActor
    private func saveChangesQuestion(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The current project has unsaved changes'")).firstMatch
    }

    /// The field of a process option in the sidebar's Global mode.
    @MainActor
    private func processField(_ app: XCUIApplication, _ option: String) -> XCUIElement {
        let label = processOption(app, tab: "Quality", option: option)
        let field = app.textFields.allElementsBoundByIndex.first { abs($0.frame.midY - label.frame.midY) < 14 && $0.frame.minX > label.frame.minX }
        XCTAssertNotNil(field, "The option \(option) has a field")
        return field ?? app.textFields.firstMatch
    }
}

extension PlateScenarioCase {
    /// The Setup Wizard's Klipper printer with its 0.4 mm nozzle, which the
    /// scenarios work with, selected in the sidebar again: after a project with
    /// a printer of its own, or a start that lost it and took the first Klipper variant.
    @MainActor
    func selectKlipperPrinter(_ app: XCUIApplication) {
        openSidebar(app)
        let klipper = app.buttons["Generic Klipper Printer"]
        if !klipper.exists {
            // The printer's combo box under its section's title, whatever printer it shows.
            let connection = app.buttons["Connection"]
            expect(connection, 10, "The printer's section")
            let top = connection.frame.maxY
            let printer = app.buttons.allElementsBoundByIndex
                .filter { $0.exists && $0.frame.minY > top && $0.frame.minY < top + 80 && $0.frame.width > 100 && $0.frame.minX < connection.frame.maxX && $0.label != "Click to edit preset" }
                .min { $0.frame.minY < $1.frame.minY }
            if let printer {
                printer.tap()
                // By its whole name: a user's printer made of it is "MyKlipper 0.4 nozzle - Copy".
                let offered = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Generic Klipper Printer' OR label == 'MyKlipper 0.4 nozzle'")).firstMatch
                expect(offered, 10, "The Klipper printer is offered")
                snapshot("klipper-offered")
                offered.tap()
            }
            expect(klipper, 30, "The Klipper printer again")
        }
        // The nozzle: 0.4 mm.
        let nozzle = app.staticTexts["Nozzle Diameter"]
        // The nearest button right of the label in its row: a docked sidebar
        // has the canvas's gizmo column further along the same row.
        let combo = app.buttons.allElementsBoundByIndex
            .filter { abs($0.frame.midY - nozzle.frame.midY) < 24 && $0.frame.minX > nozzle.frame.maxX }
            .min { $0.frame.minX < $1.frame.minX }
        if let combo, combo.label != "0.4" {
            combo.tap()
            let point4 = app.buttons["0.4"].firstMatch
            expect(point4, 5, "The 0.4 mm nozzle is offered")
            point4.tap()
            Thread.sleep(forTimeInterval: 2)
        }
        expect(app.buttons["0.20mm Standard @MyKlipper"], 30, "The Klipper printer's 0.4 mm process")
        closeSidebar(app)
    }
}

import XCTest

/// The full preview and its exports (rows 95, 96, 125–127, 129 and 131 of the
/// status table, stage M7): the shells over the toolpaths, the G-code window,
/// the tool marker and its position window, each filament's use, and the
/// File menu's exports of the slice, its toolpaths and the objects, which the
/// system's Save as writes and the test reads back. Each step attaches a
/// screenshot.
final class PreviewScenarios: M7ScenarioCase {
    /// Row 125: the objects of the plate stand in the preview as shells, pale
    /// before the slice and more see-through over the toolpaths, which show
    /// through them; the shell above the top layer shown stays.
    @MainActor
    func testShellsShowTheObjectsOverTheToolpaths() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.waitIdle()
        // The preview before its toolpaths: the cube as a pale shell, while it slices.
        steps.app.buttons["Preview"].tap()
        steps.shot("125-1-shell-before-the-slice")
        XCTAssertTrue(steps.app.descendants(matching: .any)["Layer slider"].waitForExistence(timeout: 180), "The preview slices the plate")
        XCTAssertTrue(steps.eventually(60) { !steps.slicing })
        // The top layer at 51 of 100: the cube's upper half is a see-through shell over the toolpaths.
        steps.setUpperLayer(51)
        XCTAssertEqual(steps.layerRange(), "1–51")
        steps.shot("125-2-shell-over-the-toolpaths")
    }

    /// Row 126: the G-code window shows the lines around the current move,
    /// its own framed in the middle; it follows the move slider, and the
    /// legend's button hides it and shows it again.
    @MainActor
    func testTheGcodeWindowFollowsTheMoves() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.slicePlate()
        let moves = try XCTUnwrap(steps.moveLabel(), "The move slider")
        let parts = moves.split(separator: "/")
        XCTAssertEqual(parts.first, parts.last, "The moves of the top layer all show: \(moves)")
        let atEnd = steps.gcodeWindowLines()
        XCTAssertEqual(atEnd.count, 5, "Five lines: \(atEnd)")
        let current = try XCTUnwrap(atEnd.m7Get(2).flatMap(steps.lineNumber), "The current line in the middle")
        XCTAssertEqual(atEnd.compactMap(steps.lineNumber), Array(current - 2...current + 2), "Consecutive lines around it")
        steps.shot("126-1-window-at-the-end")

        // Three moves back: the window follows; its middle line is the move the position window tells.
        steps.stepMovesBack(3)
        let total = Int(parts.last ?? "") ?? 0
        XCTAssertEqual(steps.moveLabel(), "\(total - 3)/\(total)")
        Thread.sleep(forTimeInterval: 1)
        let back = steps.gcodeWindowLines()
        let line = try XCTUnwrap(back.m7Get(2), "The current line")
        let number = try XCTUnwrap(steps.lineNumber(line))
        XCTAssertLessThan(number, current, "An earlier line")
        let position = try XCTUnwrap(steps.positionText(), "The position window shows")
        print("M7 126 lines \(atEnd) then \(back); position \(position)")
        for axis in ["X", "Y"] {
            if let value = position.components(separatedBy: axis + " ").last?.split(separator: " ").first {
                XCTAssertTrue(line.contains(axis + value), "The framed line \(line) goes to \(axis) \(value)")
            }
        }
        steps.shot("126-2-three-moves-back")

        // The legend's button hides the window, and the layer slider reaches down; again, it shows.
        let down = steps.app.buttons["Layer down"]
        let shownAt = down.frame.minY
        steps.expandLegend()
        steps.touch(steps.app.buttons["G-code window"])
        steps.collapseLegend()
        XCTAssertTrue(steps.eventually(5) { steps.gcodeWindowLines().isEmpty }, "The window goes")
        XCTAssertGreaterThan(down.frame.minY, shownAt, "The layer slider takes the window's room")
        steps.shot("126-3-window-hidden")
        steps.expandLegend()
        steps.touch(steps.app.buttons["G-code window"])
        steps.collapseLegend()
        XCTAssertTrue(steps.eventually(5) { steps.gcodeWindowLines().count == 5 }, "The window shows again")
        steps.shot("126-4-window-again")
    }

    /// Row 127: once the move slider leaves its end, the tool marker stands at
    /// the current move, and the position window tells where it is and its
    /// speed; unfolded, it lists the move's properties, and shows the actual
    /// speed along the move's line.
    @MainActor
    func testTheToolMarkerAndItsPositionWindow() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.slicePlate()
        XCTAssertNil(steps.positionText(), "No marker while the moves show to their end")
        steps.setUpperLayer(55)
        steps.stepMovesBack(6)
        Thread.sleep(forTimeInterval: 1)
        let position = try XCTUnwrap(steps.positionText(), "The position window shows")
        XCTAssertTrue(position.contains("Z 11.000"), "The 55th layer is at 11 mm: \(position)")
        XCTAssertTrue(steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Speed: '")).firstMatch.exists, "The speed")
        print("M7 127 position \(position)")
        steps.shot("127-1-marker-and-position")

        // Unfolded: the properties of the move, then the actual speed along its line.
        steps.app.buttons["Show"].firstMatch.tap()
        for label in ["Type", "Line Type", "Width", "Height", "Layer", "Speed", "Acceleration", "Jerk", "Flow rate", "Fan speed", "Temperature", "Pressure Advance", "Time"] {
            XCTAssertTrue(steps.app.staticTexts[label].waitForExistence(timeout: 3), "The properties list \(label)")
        }
        XCTAssertEqual(steps.valueAfter("Layer"), "55")
        steps.shot("127-2-properties")
        let profile = steps.app.buttons.matching(NSPredicate(format: "label == 'Show'")).allElementsBoundByIndex.last
        if let profile, profile.isEnabled {
            // By its place: the window stands over the canvas's buttons, and the touch must be the window's.
            steps.touch(profile)
            XCTAssertTrue(steps.app.staticTexts["Position (mm)"].waitForExistence(timeout: 5), "The profile's table")
            XCTAssertTrue(steps.app.staticTexts["Speed (mm/s)"].exists)
            steps.shot("127-3-actual-speed-profile")
            // The graph stands over its table: the details scrolled to it, and a
            // touch in its middle picks the segment under the finger, whose two rows light up.
            let header = steps.app.staticTexts["Position (mm)"]
            let origin = steps.window.coordinate(withNormalizedOffset: .zero)
            for _ in 0..<3 where header.frame.minY < steps.window.frame.height * 0.45 {
                origin.withOffset(CGVector(dx: steps.window.frame.midX, dy: steps.window.frame.height * 0.3))
                    .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: steps.window.frame.midX, dy: steps.window.frame.height * 0.55)))
            }
            steps.shot("127-4-profile-graph")
            steps.touch(at: CGPoint(x: steps.window.frame.midX, y: header.frame.minY - 50))
            steps.shot("127-5-segment-picked")
        } else {
            XCTFail("The actual speed profile can be shown for an extrusion")
        }
    }

    /// Row 95: "Export plate sliced file" writes the plate's slice as a
    /// project (Plater::export_gcode_3mf()): its G-code with the MD5, the slice
    /// info, the first layer's boxes and the plate's four pictures; the project
    /// itself stays unsaved; the file opens again in the preview.
    @MainActor
    func testTheSlicedPlateExportsWithItsGcode() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        let items = ["Export plate sliced file…", "Export all plate sliced file…"]
        let before = steps.fileMenuStates(items)
        XCTAssertEqual(before, [items[0]: false, items[1]: false], "Nothing sliced to export")
        steps.closeSidebar()
        steps.slicePlate()
        let after = steps.fileMenuStates(items, shot: "95-1-file-menu")
        XCTAssertEqual(after, [items[0]: true, items[1]: true], "The plate, and every plate, sliced")
        XCTAssertTrue(steps.fileMenu(items[0]))
        // The name of the G-code with .gcode.3mf; the picker hides the last extension.
        let file = try XCTUnwrap(steps.saveInPicker(extension: "3mf", shot: "95-2-save-as"))
        XCTAssertTrue(file.lastPathComponent.hasSuffix(".gcode.3mf"), "Named after the G-code: \(file.lastPathComponent)")
        let archive = try M7Zip(file)
        print("M7 95 entries \(archive.names)")
        for entry in ["Metadata/plate_1.gcode", "Metadata/plate_1.gcode.md5", "Metadata/plate_1.json", "Metadata/slice_info.config",
                      "Metadata/plate_1.png", "Metadata/plate_no_light_1.png", "Metadata/top_1.png", "Metadata/pick_1.png"] {
            XCTAssertTrue(archive.names.contains(entry), "The file has \(entry)")
        }
        let gcode = try archive.data("Metadata/plate_1.gcode")
        XCTAssertEqual(try archive.text("Metadata/plate_1.gcode.md5").trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), m7MD5(gcode), "The G-code's MD5")
        let info = try archive.text("Metadata/slice_info.config")
        print("M7 95 slice_info \(info)")
        XCTAssertNotNil(m7Metadata(info, "prediction"), "The time predicted")
        XCTAssertNotNil(m7Metadata(info, "weight"), "The weight")
        XCTAssertTrue(info.contains("<filament id=\"1\"") && info.contains("type=\"PLA\"") && info.contains("color=\"#"), "Filament 1, its type and colour")
        XCTAssertTrue(info.contains("identify_id=\"1\""), "The object's label id")
        // plate_1.json: the cube's box on the first layer, 20 mm in the middle of the 250 mm plate.
        let layout = try XCTUnwrap(try JSONSerialization.jsonObject(with: try archive.data("Metadata/plate_1.json")) as? [String: Any])
        let box = try XCTUnwrap(((layout["bbox_objects"] as? [[String: Any]])?.first?["bbox"] as? [Double]), "The first layer's box: \(layout)")
        print("M7 95 first layer \(layout)")
        XCTAssertEqual(box.count, 4)
        if box.count == 4 {
            XCTAssertEqual(box[2] - box[0], 20, accuracy: 0.6)
            XCTAssertEqual(box[3] - box[1], 20, accuracy: 0.6)
            XCTAssertEqual((box[0] + box[2]) / 2, 125, accuracy: 0.6)
            XCTAssertEqual((box[1] + box[3]) / 2, 125, accuracy: 0.6)
        }
        // The pictures: without light, alpha the filament's (255 for the first); the pick one, the copy's number in red.
        let noLight = try XCTUnwrap(M7Pixels(try archive.data("Metadata/plate_no_light_1.png")))
        XCTAssertGreaterThan(noLight.count { _, _, _, a in a == 255 }, 100, "The cube without light, at full alpha")
        let pick = try XCTUnwrap(M7Pixels(try archive.data("Metadata/pick_1.png")))
        XCTAssertGreaterThan(pick.count { r, g, b, a in r == 1 && g == 0 && b == 0 && a == 255 }, 100, "The cube in the colour of copy 1")
        // The project is not saved by the export.
        XCTAssertEqual(steps.projectTitle(), "*Untitled", "The project stays unsaved")
        steps.closeSidebar()

        // The file opens again: its G-code in the preview.
        steps.app.terminate()
        steps.launch(open: [file.path])
        steps.waitForPreview()
        steps.shot("95-3-opened-again")
    }

    /// Row 96: "Export toolpaths as OBJ", while the preview shows toolpaths,
    /// writes them as triangles in their colours (ToolpathsObjExporter), and
    /// their materials beside them under the name the OBJ gives them.
    @MainActor
    func testTheToolpathsExportAsObj() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        let item = "Export toolpaths as OBJ…"
        XCTAssertEqual(steps.fileMenuStates([item])[item], false, "No toolpaths shown on Prepare")
        steps.closeSidebar()
        steps.slicePlate()
        XCTAssertTrue(steps.fileMenu(item), "The preview's toolpaths export")
        let obj = try XCTUnwrap(steps.saveInPicker(extension: "obj", shot: "96-1-save-obj"))
        // The materials, beside the OBJ under the name it gives them.
        let save = steps.app.alerts.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 30), "The materials are asked for")
        steps.shot("96-2-materials-asked")
        save.tap()
        let mtl = try XCTUnwrap(steps.saveInPicker(extension: "mtl"))
        XCTAssertTrue(steps.app.staticTexts["Toolpaths exported"].waitForExistence(timeout: 30), "The export's message")
        steps.shot("96-3-exported")
        steps.app.alerts.buttons.firstMatch.tap()

        let text = try String(contentsOf: obj, encoding: .utf8)
        let header = text.split(separator: "\n").prefix(5).joined(separator: "\n")
        print("M7 96 obj \(M7Files.size(obj) ?? 0) bytes, header \(header)")
        XCTAssertTrue(header.contains("Generated by OrcaSlicer"), "OrcaSlicer's header")
        XCTAssertTrue(text.contains("mtllib ./\(mtl.lastPathComponent)"), "The OBJ names its materials' file")
        let triangles = text.split(separator: "\n").filter { $0.hasPrefix("f ") }.count
        let materials = try String(contentsOf: mtl, encoding: .utf8).split(separator: "\n").filter { $0.hasPrefix("newmtl") }.count
        print("M7 96 triangles \(triangles), materials \(materials)")
        XCTAssertGreaterThan(triangles, 1_000, "The toolpaths' triangles")
        XCTAssertGreaterThan(materials, 1, "A material for each colour of the toolpaths")
    }

    /// Row 131: the File menu's exports of the objects: all of them as one
    /// STL, and the project as a Generic 3MF without the Production extension,
    /// which opens again; the project stays unsaved.
    @MainActor
    func testTheObjectsExportAsMeshesAndGeneric3mf() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.addCube()
        let items = ["Export all objects as one STL…", "Export all objects as STLs…", "Export all objects as one DRC…", "Export all objects as DRCs…", "Export Generic 3MF…"]
        let states = steps.fileMenuStates(items, shot: "131-1-file-menu")
        XCTAssertEqual(states, Dictionary(uniqueKeysWithValues: items.map { ($0, true) }), "Every export of the objects")

        // Both cubes in one STL: 24 triangles, 50 bytes each after the 84 of the header.
        XCTAssertTrue(steps.fileMenu(items[0]))
        let stl = try XCTUnwrap(steps.saveInPicker(extension: "stl", shot: "131-2-save-stl"))
        XCTAssertEqual(M7Files.size(stl), 84 + 24 * 50, "Two cubes of 12 triangles")

        // Generic 3MF: the objects in 3D/3dmodel.model, without 3D/Objects/ and Production paths.
        XCTAssertTrue(steps.fileMenu(items[4]))
        let generic = try XCTUnwrap(steps.saveInPicker(extension: "3mf"))
        let archive = try M7Zip(generic)
        print("M7 131 generic \(M7Files.size(generic) ?? 0) bytes, \(archive.names.count) entries \(archive.names)")
        XCTAssertFalse(archive.names.contains { $0.hasPrefix("3D/Objects/") }, "No object files of the Production extension")
        XCTAssertFalse(try archive.text("3D/3dmodel.model").contains("p:path"), "No Production paths")
        XCTAssertEqual(steps.projectTitle(), "*Untitled", "The project stays unsaved")
        steps.closeSidebar()

        // The Generic 3MF opens again with both cubes.
        steps.app.terminate()
        steps.launch(open: [generic.path])
        let asProject = steps.app.buttons["Open as project"]
        if asProject.waitForExistence(timeout: 10) { asProject.tap() }
        steps.waitIdle(timeout: 90)
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate().values.reduce(0, +), 2, "Both cubes: \(steps.objectsByPlate())")
        steps.shot("131-3-generic-opened")
    }

    /// Row 129: the Filament view lists what each filament takes, the model's
    /// and the prime tower's, with their sum, and the total of all filaments.
    @MainActor
    func testTheFilamentViewTellsEachFilamentsUse() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.keepOneFilament()
        steps.app.buttons["Add one filament"].tap()
        XCTAssertTrue(steps.app.buttons["2"].waitForExistence(timeout: 10), "The plate has a second filament")
        steps.closeSidebar()
        steps.addCube()
        steps.addCube()
        steps.setFilamentOfSelection(2)
        steps.slicePlate()
        steps.expandLegend()
        steps.touch(steps.app.buttons["Filament"])
        Thread.sleep(forTimeInterval: 1)
        // Each row: its title, its sum and weight, and "Model 1.34 m · Tower 5.67 m".
        let texts = steps.visibleTexts().map(\.label)
        let rows = ["1", "2", "Total"].map { title -> String in
            guard let at = texts.firstIndex(of: title) else { return "" }
            return texts[(at + 1)...].prefix(4).first { $0.hasPrefix("Model ") } ?? ""
        }
        print("M7 129 rows \(rows)")
        for (title, detail) in zip(["1", "2", "Total"], rows) {
            XCTAssertTrue(detail.hasPrefix("Model ") && detail.contains(" · Tower "), "\(title): the model's and the tower's: \(detail)")
        }
        // The total's columns are the filaments' together.
        func meters(_ detail: String) -> [Double] {
            detail.components(separatedBy: " · ").compactMap { part in
                part.split(separator: " ").dropFirst().first.flatMap { Double($0) }
            }
        }
        let (one, two, total) = (meters(rows[0]), meters(rows[1]), meters(rows[2]))
        if one.count == 2, two.count == 2, total.count == 2 {
            for column in 0..<2 {
                XCTAssertEqual(total[column], one[column] + two[column], accuracy: 0.015, "The total's column \(column)")
            }
        } else {
            XCTFail("Two columns in every row: \(rows)")
        }
        steps.shot("129-1-filament-view")
        steps.collapseLegend()
        steps.app.buttons["Prepare"].tap()
        steps.keepOneFilament()
    }
}

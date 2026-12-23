import UIKit
import XCTest

/// Printing with several filaments (rows 59–62, 112–116, 136 and 159 of the
/// status table, stage M6): the filament slots of the sidebar, the prime
/// tower, the flushing volumes, colour painting and its window, the tower's
/// stripes, arranging around it, the objects' order after arranging, the
/// objects in their filaments' colours, and the commands of the layer slider.
/// The scenarios work on the Creality K2 Plus, as Android's checks did, and
/// leave the Klipper printer of the other scenarios selected with one filament.
final class MulticolorScenarios: PlateScenarioCase {
    override func record(_ issue: XCTIssue) {
        var issue = issue
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "failure"
        attachment.lifetime = .keepAlways
        issue.add(attachment)
        super.record(issue)
    }

    /// The K2 Plus with `filaments` filaments on the Prepare page; the teardown
    /// brings the Klipper printer back with one filament, and the perspective camera.
    @MainActor
    private func prepare(filaments: Int) -> M7Steps {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        addTeardownBlock { @MainActor in
            let app = XCUIApplication()
            if app.state != .runningForeground {
                app.launchArguments = ["-OrcinusTab", "prepare"]
                app.launch()
                app.ready()
            }
            let after = M7Steps(self)
            after.mcDismissSheets()
            if !after.app.buttons["Prepare"].isSelected { after.app.buttons["Prepare"].tap() }
            after.mcPerspective()
            // A printer brings back the filaments it had (the app's printer
            // settings, as Orca keeps them): the Klipper printer first, then one filament.
            after.mcSelectPrinter(.klipper)
            after.keepOneFilament()
            after.closeSidebar()
        }
        steps.mcSelectPrinter(.k2Plus)
        steps.mcFilamentsThenCanvas(filaments)
        return steps
    }

    /// Row 59: the sidebar has a row per filament (its number, colour square and
    /// preset) with "+" and "−"; the object list's filament column shows with
    /// two filaments. The object takes filament 2, its height range 0–2 mm and
    /// a part filament 1: the slice changes to T1 at Z 2.2, the range printed
    /// with the first filament and the rest of the object with the second.
    @MainActor
    func testSeveralFilaments() throws {
        let steps = prepare(filaments: 1)
        let settings = SettingsScenarioDriver(self)
        steps.addCube()
        steps.showObjectList()
        XCTAssertNil(steps.filamentOfObjectRow(0), "No filament column with one filament")
        steps.shot("59-1-one-filament")

        steps.mcFilaments(2)
        XCTAssertTrue(steps.app.buttons["Remove last filament"].exists, "The filament section's − with two filaments")
        XCTAssertTrue(steps.app.buttons["Add one filament"].exists, "The filament section's +")
        XCTAssertTrue(steps.app.buttons["Flushing volumes"].exists, "The flushing volumes' button with two filaments")
        let color = steps.mcSlotColor(2)
        print("MC 59 slot 2 colour \(String(describing: color))")
        if let color {
            XCTAssertTrue(abs(color.red - 0xF4) < 14 && abs(color.green - 0xE2) < 14 && abs(color.blue - 0xC1) < 14, "The second filament is Orca's #F4E2C1: \(color)")
        }
        steps.shot("59-2-two-filaments")
        steps.showObjectList()
        XCTAssertEqual(steps.filamentOfObjectRow(0), "1", "The filament column shows the object's filament")
        steps.mcSetFilament(row: "Test cube 20 mm", 2)
        XCTAssertEqual(steps.filamentOfObjectRow(0), "2", "The object takes filament 2")
        steps.shot("59-3-object-filament-2")

        // The height range 0–2 mm, with filament 1.
        settings.pressRow("Test cube 20 mm")
        settings.pickMenuItem("Height Range Modifier")
        settings.waitFor(settings.row("Range 0.00-2.00 (mm)"))
        steps.mcSetFilament(row: "Range 0.00-2.00 (mm)", 1, fromColumn: true)
        // A part, with filament 1.
        settings.pressRow("Test cube 20 mm")
        settings.pickMenuItem("Add part")
        settings.tap(settings.button("Cylinder"))
        settings.app.acceptPrimitiveSize()
        settings.answerInfo("Switch to per-object setting mode")
        settings.waitFor(settings.row("Generic-Cylinder"))
        steps.mcSetFilament(row: "Generic-Cylinder", 1)
        steps.shot("59-4-range-and-part")
        let rows = steps.mcRowFilaments()
        print("MC 59 rows \(rows)")
        XCTAssertTrue(rows.contains("Range 0.00-2.00 (mm): 1"), "The range prints with filament 1: \(rows)")
        XCTAssertTrue(rows.contains("Generic-Cylinder: 1"), "The part prints with filament 1: \(rows)")

        steps.closeSidebar()
        steps.slicePlate(timeout: 300)
        let layers = steps.layerRange()
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let changes = mcToolChanges(gcode)
        print("MC 59 layers \(layers ?? "-"), tool changes \(changes.prefix(6))")
        XCTAssertEqual(changes.first { $0.tool == 1 }?.z ?? 0, 2.2, accuracy: 0.001, "T1 first at Z 2.2: \(changes.prefix(4))")
        steps.shot("59-5-sliced")
    }

    /// Rows 60, 114 and 136's tower: two cubes, the second on filament 2,
    /// bring the prime tower, in stripes of the two filaments' colours before
    /// the slice; the slice prints it where Prepare shows it, which then
    /// shows the tower the slice built. A finger drags the tower elsewhere, and
    /// the slice prints it there. With one filament it goes.
    @MainActor
    func testThePrimeTower() throws {
        let steps = prepare(filaments: 2)
        let app = steps.app
        steps.addCube()
        steps.addCube()
        steps.setFilamentOfSelection(2)
        arrangeAll(steps)
        steps.shot("60-1-tower-default-view")
        steps.mcTopOrthographic()
        let map = try bedMap(steps)
        steps.shot("60-2-top-view")

        // The slice prints the tower where Prepare shows it.
        steps.slicePlate(timeout: 300)
        let first = try XCTUnwrap(PlateGcode.latest())
        let place = [mcConfig(first, "wipe_tower_x"), mcConfig(first, "wipe_tower_y")]
        let printed = mcFeatureBounds(first, "Prime tower")
        print("MC 60 wipe_tower_x/y \(place), printed \(printed), tool changes \(mcToolChanges(first).count)")
        XCTAssertFalse(printed.isNull, "The slice prints a prime tower")
        steps.shot("60-3-sliced")
        app.buttons["Prepare"].tap()
        steps.waitIdle()
        Thread.sleep(forTimeInterval: 1.5)
        // 136: the tower the slice built stands where the box stood.
        let tower = map(CGPoint(x: printed.midX, y: printed.midY))
        let built = McPixels.capture(app).count(McPixels.coloured, in: CGRect(x: tower.x - 6, y: tower.y - 6, width: 12, height: 12))
        print("MC 136 built tower at \(tower): \(built) coloured points")
        XCTAssertGreaterThan(built, 40, "Prepare shows the built tower where the slice printed it")
        steps.shot("136-1-built-tower")

        // A finger drags the tower to the front left. 114: the slice is let go,
        // and the tower is a box again, in stripes of each filament's colour.
        let target = CGPoint(x: 70, y: 80)
        let there = map(target)
        drag(app, from: tower, by: CGVector(dx: there.x - tower.x, dy: there.y - tower.y))
        Thread.sleep(forTimeInterval: 2)
        steps.shot("60-4-dragged")
        // The first cube selected lets the tower go: a selected volume is drawn
        // brightened, which takes the cream stripe to white. (A touch on the
        // empty bed leaves the tower selected.)
        try selectCube(steps, filament: 1)
        Thread.sleep(forTimeInterval: 1)
        let box = McPixels.capture(app)
        // The finger held the tower where the slice printed its middle, which the
        // box (Orca's estimate of the tower) need not share: the box is looked
        // for 22 mm round the place, clear of the cubes in the middle of the bed.
        let half = 22 * map.scale
        let area = CGRect(x: there.x - half, y: there.y - half, width: half * 2, height: half * 2)
        let stripes = (teal: box.count(McPixels.tealShade, in: area), cream: box.count(McPixels.creamShade, in: area))
        print("MC 114 stripes in \(area): \(stripes)")
        XCTAssertGreaterThan(stripes.teal, 20, "A stripe of filament 1")
        XCTAssertGreaterThan(stripes.cream, 20, "A stripe of filament 2")
        steps.slicePlate(timeout: 300)
        let second = try XCTUnwrap(PlateGcode.latest())
        let moved = mcFeatureBounds(second, "Prime tower")
        let movedPlace = [mcConfig(second, "wipe_tower_x"), mcConfig(second, "wipe_tower_y")]
        print("MC 60 dragged to \(target): wipe_tower_x/y \(movedPlace), printed \(moved)")
        XCTAssertEqual(moved.midX, target.x, accuracy: 4, "The tower prints where the finger left it")
        XCTAssertEqual(moved.midY, target.y, accuracy: 4, "The tower prints where the finger left it")
        steps.shot("60-5-sliced-there")
        app.buttons["Prepare"].tap()
        steps.waitIdle()

        // With one filament, no tower.
        steps.openSidebar()
        steps.scrollSidebarToTop()
        app.buttons["Remove last filament"].tap()
        Thread.sleep(forTimeInterval: 2)
        steps.closeSidebar()
        steps.waitIdle()
        let after = McPixels.capture(app).count(McPixels.coloured, in: CGRect(x: map(target).x - 6, y: map(target).y - 6, width: 12, height: 12))
        print("MC 114 one filament: \(after) coloured points where the tower stood")
        XCTAssertLessThan(after, 10, "One filament: the tower goes")
        steps.shot("114-2-one-filament")
    }

    /// The selected cube brought close by the canvas's zoom button: where it
    /// is drawn, in filament 1's colour, before a tool's window opens over the canvas.
    @MainActor
    private func zoomOnCube(_ steps: M7Steps) throws -> PlateScreen.Found {
        steps.closeSidebar()
        let zoom = steps.app.buttons["Fit camera to scene or selected object."].firstMatch
        XCTAssertTrue(zoom.waitForExistence(timeout: 10), "The canvas's zoom button")
        steps.touch(zoom)
        Thread.sleep(forTimeInterval: 2)
        let cube = try XCTUnwrap(McPixels.capture(steps.app).patches(McPixels.tealTop).first, "The cube's top is drawn in filament 1's colour")
        print("MC cube's top zoomed: \(cube)")
        return cube
    }

    /// Where the bed's millimetres fall on the screen, seen from the top with
    /// the orthogonal camera: the cube in filament 1's colour is moved to two
    /// places with the Move tool's window, seen there, and put back.
    @MainActor
    private func bedMap(_ steps: M7Steps) throws -> McBedMap {
        let app = steps.app
        try selectCube(steps, filament: 1)
        tool(app, "Move")
        let original = values(positionFields(app, "Position"))
        app.buttons["Done"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        // The teal patches with the cube at each place, the Move tool closed
        // (its grabbers cover the cube's top); the cube's is the patch that
        // moved, as the prime tower's stripe of filament 1 stays where it is.
        var shown: [[PlateScreen.Found]] = []
        let places = [CGPoint(x: 100, y: 100), CGPoint(x: 250, y: 250)]
        for place in places {
            moveSelection(steps, to: place)
            // Any teal: the selected cube is drawn lighter, and seen from the top lighter still.
            shown.append(McPixels.capture(app).patches({ McPixels.tealShade($0) }, minimum: 100))
        }
        func moved(_ patches: [PlateScreen.Found], from others: [PlateScreen.Found]) -> PlateScreen.Found? {
            patches.first { patch in !others.contains { hypot($0.center.x - patch.center.x, $0.center.y - patch.center.y) < 4 } }
        }
        let first = try XCTUnwrap(moved(shown[0], from: shown[1]), "The cube is drawn at \(places[0]): \(shown)")
        let second = try XCTUnwrap(moved(shown[1], from: shown[0]), "The cube is drawn at \(places[1]): \(shown)")
        let seen = [first.center, second.center]
        moveSelection(steps, to: CGPoint(x: original.m7Get(0) ?? 175, y: original.m7Get(1) ?? 175))
        let map = McBedMap(screen: (seen[0], seen[1]), bed: (places[0], places[1]))
        print("MC bed map: \(places) on the screen at \(seen); \(map.scale) points a millimetre; the cube back at \(original)")
        return map
    }

    /// "Arrange all objects" with its options' Arrange, the tool brought into
    /// the phone's toolbar row first (M7Steps.arrangeAll() touches it where it is).
    @MainActor
    private func arrangeAll(_ steps: M7Steps) {
        let app = steps.app
        steps.waitIdle()
        tool(app, "Arrange all objects")
        let arrange = app.buttons.matching(NSPredicate(format: "label == 'Arrange'")).firstMatch
        XCTAssertTrue(arrange.waitForExistence(timeout: 5), "The arrange options show their Arrange")
        arrange.tap()
        Thread.sleep(forTimeInterval: 1)
        steps.waitIdle()
        // The options stay open after Arrange: the tool closes them.
        if arrange.exists { tool(app, "Arrange all objects") }
        XCTAssertTrue(steps.eventually(5) { !arrange.exists }, "The arrange options close")
    }

    /// The colour painting tool of the canvas's toolbar. A tablet's tool column
    /// gives its element the whole canvas's frame (the other tools have their
    /// own): the touch goes where it stands, between the fuzzy skin's tool and the text's.
    @MainActor
    private func colourPaintingTool(_ steps: M7Steps) {
        let app = steps.app
        let button = app.buttons["Color Painting"].firstMatch
        expect(button, 10, "The toolbar has Color Painting")
        if button.frame.width > 120 {
            let fuzzy = app.buttons["Paint-on fuzzy skin"].firstMatch.frame
            let text = app.buttons["Embossed text"].firstMatch.frame
            print("MC Color Painting's element spans \(button.frame); the tool is touched between \(fuzzy) and \(text)")
            steps.touch(at: CGPoint(x: fuzzy.midX, y: (fuzzy.midY + text.midY) / 2))
        } else {
            tool(app, "Color Painting")
        }
    }

    /// The test cube that prints with `filament` selected by its row of the object list.
    @MainActor
    private func selectCube(_ steps: M7Steps, filament: Int) throws {
        steps.showObjectList()
        let rows = steps.mcRowFilaments()
        let at = try XCTUnwrap(rows.firstIndex(of: "Test cube 20 mm: \(filament)"), "The cube of filament \(filament) in the list: \(rows)")
        // Its place among the rows of that name.
        let index = rows[..<at].filter { $0.hasPrefix("Test cube 20 mm: ") }.count
        SettingsScenarioDriver(self).tapRow("Test cube 20 mm", index)
        steps.closeSidebar()
        expect(steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: '")).firstMatch, 10, "The cube is selected")
    }

    /// The selected object moved to `place` with the Move tool's window, which is closed again.
    @MainActor
    private func moveSelection(_ steps: M7Steps, to place: CGPoint) {
        let app = steps.app
        tool(app, "Move")
        type(positionFields(app, "Position")[0], formatPlace(place.x))
        type(positionFields(app, "Position")[1], formatPlace(place.y))
        let position = values(positionFields(app, "Position"))
        XCTAssertEqual(position.m7Get(0) ?? 0, place.x, accuracy: 0.01, "The object moves to \(place)")
        XCTAssertEqual(position.m7Get(1) ?? 0, place.y, accuracy: 0.01, "The object moves to \(place)")
        app.buttons["Done"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func formatPlace(_ value: CGFloat) -> String {
        String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), Double(value))
    }

    /// Row 61: the flushing volumes' sheet shows the profile's volumes and
    /// multiplier; Re-calculate works them out from the filaments' colours,
    /// unlike each way; OK, and the G-code's header has the saved volumes times
    /// the multiplier.
    @MainActor
    func testTheFlushingVolumes() throws {
        let steps = prepare(filaments: 2)
        steps.addCube()
        steps.addCube()
        steps.setFilamentOfSelection(2)
        steps.openSidebar()
        steps.scrollSidebarToTop()
        let button = steps.app.buttons["Flushing volumes"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "The filament section's flushing volumes button")
        button.tap()
        XCTAssertTrue(steps.app.staticTexts["Flushing volume (mm³) for each filament pair."].waitForExistence(timeout: 15), "The flushing volumes' sheet")
        var fields = steps.mcSheetFields()
        let shown = fields.map { $0.value as? String ?? "" }
        print("MC 61 sheet \(shown)")
        XCTAssertEqual(fields.count, 3, "The multiplier and a volume each way")
        steps.shot("61-1-profile-volumes")
        steps.app.buttons["Re-calculate"].tap()
        Thread.sleep(forTimeInterval: 1)
        fields = steps.mcSheetFields()
        let worked = fields.map { $0.value as? String ?? "" }
        print("MC 61 recalculated \(worked)")
        XCTAssertNotEqual(worked.m7Get(1), worked.m7Get(2), "The colours ask for unlike volumes each way")
        steps.shot("61-2-recalculated")
        let multiplier = Double(worked.m7Get(0)?.replacingOccurrences(of: ",", with: ".") ?? "") ?? 1
        let volumes = [worked.m7Get(1), worked.m7Get(2)].compactMap { $0.flatMap { Double($0) } }
        steps.app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last?.tap()
        Thread.sleep(forTimeInterval: 1.5)
        steps.closeSidebar()
        steps.slicePlate(timeout: 300)
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let header = mcConfig(gcode, "flush_volumes_matrix") ?? ""
        print("MC 61 header flush_volumes_matrix = \(header), multiplier \(multiplier), volumes \(volumes)")
        let matrix = header.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        XCTAssertEqual(matrix.count, 4, "A 2 × 2 matrix: \(header)")
        if matrix.count == 4, volumes.count == 2 {
            XCTAssertEqual(matrix[1], (volumes[0] * multiplier).rounded(), accuracy: 1, "1 → 2 times the multiplier")
            XCTAssertEqual(matrix[2], (volumes[1] * multiplier).rounded(), accuracy: 1, "2 → 1 times the multiplier")
        }
        steps.shot("61-3-sliced")
    }

    /// Row 62: the colour painting tool, with the cube selected and two
    /// filaments: a stroke of filament 2 over the top face leaves its colour
    /// there, and the slice prints it with filament 2.
    @MainActor
    func testColourPainting() throws {
        let steps = prepare(filaments: 2)
        steps.addCube()
        let cube = try zoomOnCube(steps)
        colourPaintingTool(steps)
        XCTAssertTrue(steps.app.staticTexts["Tool type"].waitForExistence(timeout: 10), "The painting window opens")
        steps.shot("62-1-window")
        steps.mcSwatch(2).map(steps.touch)
        // The window folds into its title, so the finger reaches the cube under it.
        steps.mcFoldPanel(true)
        // The canvas's white buttons over the cube count as paint's colour too: the stroke adds to them.
        let unpainted = McPixels.capture(steps.app).count(McPixels.paint, in: cube.bounds)
        steps.mcStroke(across: cube.bounds, at: 0.5)
        Thread.sleep(forTimeInterval: 2)
        let after = McPixels.capture(steps.app)
        let painted = after.count(McPixels.paint, in: cube.bounds) - unpainted
        print("MC 62 cube's top \(cube), painted points after the stroke \(painted)")
        XCTAssertGreaterThan(painted, 500, "The stroke leaves filament 2's colour on the cube")
        steps.shot("62-2-painted")
        steps.app.buttons["Done"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        steps.slicePlate(timeout: 300)
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let changes = mcToolChanges(gcode)
        print("MC 62 tool changes \(changes.count), used \(mcConfig(gcode, "filament used [g]") ?? "-")")
        XCTAssertTrue(changes.contains { $0.tool == 1 }, "The painted face prints with filament 2")
        steps.shot("62-3-sliced")
    }

    /// Row 112: the colour painting window as Orca's: the filaments and Erase,
    /// the tools from Circle (Kotlin's PaintingMode; Android's row, older, says
    /// Sphere), each with its own options (brush size, Vertical
    /// and Horizontal, which exclude each other, the fill's edge detection and
    /// angle, the height range's height, the gap area and Perform), Section
    /// view and Erase all; closed on Gap Fill, it opens again on Circle.
    @MainActor
    func testTheColourPaintingWindow() throws {
        let steps = prepare(filaments: 2)
        steps.addCube()
        colourPaintingTool(steps)
        let app = steps.app
        XCTAssertTrue(app.staticTexts["Tool type"].waitForExistence(timeout: 10), "The painting window opens")
        for text in ["Filaments", "Remap filaments", "Tool type", "Brush size", "Vertical", "Horizontal"] {
            XCTAssertTrue(steps.mcAny(text).exists, "The window has \(text)")
        }
        for button in ["1", "2", "Erase", "Circle", "Sphere", "Triangle", "Height Range", "Fill", "Gap Fill", "Erase all", "Done"] {
            XCTAssertTrue(app.buttons[button].exists, "The window has \(button)")
        }
        XCTAssertEqual(steps.mcChosenTool(), "Circle", "The window starts with Circle, as every painting tool (m_current_tool)")
        steps.shot("112-1-window")

        // Vertical and Horizontal exclude each other.
        steps.touch(steps.mcAny("Vertical"))
        XCTAssertTrue(steps.eventually(3) { steps.mcChecked("Vertical") == true }, "Vertical is checked")
        steps.touch(steps.mcAny("Horizontal"))
        XCTAssertTrue(steps.eventually(3) { steps.mcChecked("Horizontal") == true && steps.mcChecked("Vertical") == false }, "Horizontal unchecks Vertical")
        steps.shot("112-2-horizontal")
        steps.touch(steps.mcAny("Horizontal"))
        XCTAssertTrue(steps.eventually(3) { steps.mcChecked("Horizontal") == false }, "Horizontal unchecked again")

        // Triangle: no brush size, Vertical and Horizontal still.
        steps.touch(app.buttons["Triangle"])
        XCTAssertTrue(steps.eventually(3) { !steps.mcAny("Brush size").exists }, "Triangle has no brush size")
        XCTAssertTrue(steps.mcAny("Vertical").exists, "Triangle keeps Vertical")
        XCTAssertEqual(steps.mcChosenTool(), "Triangle")
        // Fill: edge detection on, with the smart fill angle; off, without.
        steps.touch(app.buttons["Fill"])
        XCTAssertTrue(steps.mcAny("Edge detection").waitForExistence(timeout: 3), "Fill has Edge detection")
        XCTAssertEqual(steps.mcChecked("Edge detection"), true, "Edge detection starts on")
        XCTAssertTrue(steps.mcAny("Smart fill angle").exists, "The smart fill angle with edge detection")
        XCTAssertFalse(steps.mcAny("Vertical").exists, "Fill has no Vertical")
        steps.shot("112-3-fill")
        steps.touch(steps.mcAny("Edge detection"))
        XCTAssertTrue(steps.eventually(3) { !steps.mcAny("Smart fill angle").exists }, "No angle without edge detection")
        steps.shot("112-4-fill-without-edges")
        steps.touch(steps.mcAny("Edge detection"))
        // Height Range: its height, 0.20 mm.
        steps.touch(app.buttons["Height Range"])
        XCTAssertTrue(steps.mcAny("Height range").waitForExistence(timeout: 3), "The height range's height")
        // In the device's decimal separator, as Kotlin's localizedFixed() writes it.
        XCTAssertTrue(steps.mcAny("0.20 mm").exists || steps.mcAny("0,20 mm").exists, "0.2 mm at first")
        steps.shot("112-5-height-range")
        // Gap Fill: the gap area and Perform.
        steps.touch(app.buttons["Gap Fill"])
        XCTAssertTrue(steps.mcAny("Gap area").waitForExistence(timeout: 3), "The gap area")
        // Orca's "Perform", which its English catalogue words "Apply".
        XCTAssertTrue(app.buttons["Apply"].exists || app.buttons["Perform"].exists, "Perform")
        steps.shot("112-6-gap-fill")

        // Closed on Gap Fill, the window opens again on Circle.
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(steps.eventually(5) { !app.staticTexts["Tool type"].exists }, "Done closes the window")
        colourPaintingTool(steps)
        XCTAssertTrue(app.staticTexts["Tool type"].waitForExistence(timeout: 10))
        XCTAssertEqual(steps.mcChosenTool(), "Circle", "Gap Fill gives way to Circle")
        steps.shot("112-7-circle-again")
        app.buttons["Done"].firstMatch.tap()
    }

    /// Row 113: "Remap filaments" of the colour painting window, folded until
    /// opened: a swatch per filament the object uses; filament 2 remapped to
    /// 1 shows the mark, Remap applies it, and the paint becomes filament 1.
    @MainActor
    func testRemapFilaments() throws {
        let steps = prepare(filaments: 2)
        let app = steps.app
        steps.addCube()
        let cube = try zoomOnCube(steps)
        colourPaintingTool(steps)
        XCTAssertTrue(app.staticTexts["Tool type"].waitForExistence(timeout: 10), "The painting window opens")
        steps.mcSwatch(2).map(steps.touch)
        steps.mcFoldPanel(true)
        // The canvas's white buttons over the cube count as paint's colour too: the stroke adds to them.
        let unpainted = McPixels.capture(app).count(McPixels.paint, in: cube.bounds)
        steps.mcStroke(across: cube.bounds, at: 0.5)
        Thread.sleep(forTimeInterval: 2)
        let painted = McPixels.capture(app).count(McPixels.paint, in: cube.bounds) - unpainted
        print("MC 113 painted points \(painted)")
        XCTAssertGreaterThan(painted, 500, "Filament 2 painted")
        steps.mcFoldPanel(false)

        let remapRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remap filaments'")).firstMatch
        XCTAssertFalse(app.buttons["Remap"].exists, "Folded at first")
        steps.touch(remapRow)
        XCTAssertTrue(app.buttons["Remap"].waitForExistence(timeout: 3), "Unfolded: Remap")
        XCTAssertFalse(app.buttons["Remap"].isEnabled, "Remap waits for a change")
        XCTAssertFalse(app.buttons["Reset"].exists, "No Reset without a change")
        let used = steps.mcRemapSwatches()
        print("MC 113 used filaments \(used.map(\.label))")
        XCTAssertEqual(used.map(\.label), ["1", "2"], "The filaments the object uses")
        steps.shot("113-1-remap-open")
        if let second = used.m7Get(1) {
            steps.touch(second)
            XCTAssertTrue(app.staticTexts["To:"].waitForExistence(timeout: 5), "The swatch opens To:")
            steps.shot("113-2-to")
            let targets = app.buttons.matching(NSPredicate(format: "label == '1'")).allElementsBoundByIndex.filter { $0.exists && $0.frame.minY > (app.staticTexts["To:"].frame.minY) }
            XCTAssertNotNil(targets.first, "To: lists filament 1")
            targets.first?.tap()
        }
        XCTAssertTrue(steps.eventually(3) { app.buttons["Remap"].isEnabled }, "Remap with a change")
        XCTAssertTrue(app.buttons["Reset"].exists, "Reset with a change")
        steps.shot("113-3-mapped")
        steps.touch(app.buttons["Remap"])
        Thread.sleep(forTimeInterval: 2)
        print("MC 113 used after \(steps.mcRemapSwatches().map(\.label))")
        steps.shot("113-4-remapped")
        steps.mcFoldPanel(true)
        let left = McPixels.capture(app).count(McPixels.paint, in: cube.bounds) - unpainted
        print("MC 113 paint's colour left after the remap \(left)")
        XCTAssertLessThan(left, 100, "The paint became filament 1")
        steps.shot("113-5-paint-filament-1")
        app.buttons["Done"].firstMatch.tap()
    }

    /// Rows 115 and 116: two cubes of filament 1, the second grown to 60 mm
    /// (and named "Big cube" to tell it), and a cube of filament 2, which
    /// brings the prime tower; the tower is dragged among them. Arrange keeps
    /// every object clear of it, and lists the objects in the order it laid
    /// them: Orca's arrange sorts by bed temperature, then by filament, then
    /// by area, so the big cube comes first, then the small one of filament 1,
    /// then the one of filament 2.
    @MainActor
    func testArrangeAroundTheTowerAndTheObjectsOrder() throws {
        let steps = prepare(filaments: 2)
        let app = steps.app
        let settings = SettingsScenarioDriver(self)
        steps.addCube()
        steps.addCube()
        tool(app, "Scale")
        type(positionFields(app, "Scale")[0], "300")
        XCTAssertEqual(values(positionFields(app, "Size")), [60, 60, 60], "The second cube grows to 60 mm")
        app.buttons["Done"].firstMatch.tap()
        steps.showObjectList()
        settings.pressRow("Test cube 20 mm", 1)
        settings.pickMenuItem("Rename")
        steps.typeIntoSheet("Big cube", title: nil)
        steps.closeSidebar()
        // The cube tool brought back into the phone's toolbar row, which the Scale tool scrolled.
        addTestCube(app)
        steps.setFilamentOfSelection(2)
        steps.showObjectList()
        let before = steps.mcRowFilaments()
        print("MC 116 rows before \(before)")
        XCTAssertEqual(before, ["Test cube 20 mm: 1", "Big cube: 1", "Test cube 20 mm: 2"], "The cubes in the order they were added")
        steps.closeSidebar()
        steps.mcTopOrthographic()
        let map = try bedMap(steps)

        // The tower, where the slice prints it, dragged among the cubes.
        steps.slicePlate(timeout: 300)
        let first = try XCTUnwrap(PlateGcode.latest())
        let printed = mcFeatureBounds(first, "Prime tower")
        XCTAssertFalse(printed.isNull, "The slice prints a prime tower")
        let objects = Array(mcObjectBounds(first).values)
        app.buttons["Prepare"].tap()
        steps.waitIdle()
        let middle = objects.isEmpty ? CGPoint(x: 175, y: 175) : CGPoint(x: objects.map(\.midX).reduce(0, +) / CGFloat(objects.count), y: objects.map(\.midY).reduce(0, +) / CGFloat(objects.count))
        let tower = map(CGPoint(x: printed.midX, y: printed.midY))
        drag(app, from: tower, by: CGVector(dx: map(middle).x - tower.x, dy: map(middle).y - tower.y))
        Thread.sleep(forTimeInterval: 2)
        steps.shot("115-1-tower-among-the-cubes")

        arrangeAll(steps)
        Thread.sleep(forTimeInterval: 1)
        steps.shot("115-2-arranged")
        steps.showObjectList()
        let after = steps.mcRowFilaments()
        print("MC 116 rows after \(after)")
        XCTAssertEqual(after, ["Big cube: 1", "Test cube 20 mm: 1", "Test cube 20 mm: 2"], "The objects in the order Arrange laid them")
        steps.shot("116-1-order")
        steps.closeSidebar()
        steps.slicePlate(timeout: 300)
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let laid = mcObjectBounds(gcode)
        let towerAfter = mcFeatureBounds(gcode, "Prime tower")
        print("MC 115 tower dragged to \(middle), printed \(towerAfter); objects \(laid)")
        XCTAssertEqual(towerAfter.midX, middle.x, accuracy: 4, "The tower stays where it was dragged")
        XCTAssertEqual(towerAfter.midY, middle.y, accuracy: 4, "The tower stays where it was dragged")
        XCTAssertEqual(laid.count, 3, "The three cubes print")
        for (object, bounds) in laid {
            XCTAssertFalse(bounds.intersects(towerAfter), "\(object) keeps clear of the tower: \(bounds) and \(towerAfter)")
        }
        steps.shot("115-3-sliced")
    }

    /// Row 136: on Prepare each cube is drawn in its filament's colour; the
    /// preview of a print with two filaments opens on the Filament view.
    @MainActor
    func testTheObjectsInTheirFilamentsColours() throws {
        let steps = prepare(filaments: 2)
        steps.addCube()
        steps.addCube()
        steps.setFilamentOfSelection(2)
        arrangeAll(steps)
        let screen = McPixels.capture(steps.app)
        let teal = screen.patches(McPixels.teal).first
        let cream = screen.patches(McPixels.cream).first
        print("MC 136 teal \(String(describing: teal)), cream \(String(describing: cream))")
        XCTAssertNotNil(teal, "The first cube in filament 1's colour")
        XCTAssertNotNil(cream, "The second cube in filament 2's colour")
        steps.shot("136-1-colours")
        steps.slicePlate(timeout: 300)
        steps.expandLegend()
        let filament = steps.app.buttons["Filament"].firstMatch
        XCTAssertTrue(filament.waitForExistence(timeout: 5), "The legend's views")
        XCTAssertTrue(filament.isSelected, "The preview opens on the Filament view")
        steps.shot("136-2-filament-view")
        steps.collapseLegend()
    }

    /// Row 159: the layer slider's commands: Jump to Layer, a pause with its
    /// mark and label, deleted again; custom G-code, which the slice writes
    /// once right after its layer's height; a filament change, which the
    /// slice makes with T1 and the prime tower. The G-code is exported with
    /// the system's Save as, and read.
    @MainActor
    func testTheLayerCommands() throws {
        let steps = prepare(filaments: 2)
        let app = steps.app
        steps.addCube()
        steps.slicePlate(timeout: 300)
        let firstTime = steps.printTime()

        // Jump to Layer 10.
        steps.mcLayerMenu()
        steps.shot("159-1-menu")
        steps.mcItem("Jump to").tap()
        steps.mcJumpTo(10)
        XCTAssertEqual(steps.layerRange()?.split(separator: "–").last, "10", "The handle on layer 10")
        let handle = steps.mcHandleLabel()
        print("MC 159 handle \(handle ?? "-")")
        XCTAssertTrue(handle?.hasPrefix("10 · 2.00 mm") == true, "The handle reads 10 · 2.00 mm: \(handle ?? "-")")

        // A pause: its label, the note and Slice; its menu has Delete alone.
        steps.mcLayerMenu()
        steps.mcItem("Add Pause").tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(steps.mcHandleLabel()?.hasSuffix("· Pause") == true, "The label says Pause: \(steps.mcHandleLabel() ?? "-")")
        let outdated = app.staticTexts["The layer commands changed. Slice the plate again to put them into the G-code."]
        XCTAssertTrue(outdated.waitForExistence(timeout: 5), "The note asks for a new slice")
        steps.shot("159-2-pause")
        steps.mcLayerMenu()
        XCTAssertTrue(steps.mcItem("Delete Pause").exists, "The paused layer's menu deletes it")
        XCTAssertFalse(steps.mcItem("Add Pause").exists, "One command a layer")
        steps.shot("159-3-pause-menu")
        steps.mcItem("Delete Pause").tap()
        XCTAssertTrue(steps.eventually(5) { !outdated.exists }, "Back to the sliced commands, the note goes")

        // Custom G-code on layer 10.
        steps.mcLayerMenu()
        steps.mcItem("Add Custom G-code").tap()
        XCTAssertTrue(app.staticTexts["Enter Custom G-code used on current layer:"].waitForExistence(timeout: 5), "The custom G-code dialog")
        let editor = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.allElementsBoundByIndex.last!
        editor.tap()
        editor.typeText("M117 ORCINUS LAYER")
        steps.shot("159-4-custom")
        // The dialog's OK in the row of its title (a tablet keeps other OKs in the tree).
        let prompt = app.staticTexts["Enter Custom G-code used on current layer:"]
        let title = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Custom G-code'")).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.maxY <= prompt.frame.minY }
            .max { $0.frame.minY < $1.frame.minY }
        let row = title?.frame ?? CGRect(x: 0, y: prompt.frame.minY - 50, width: steps.window.frame.width, height: 40)
        app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex
            .first { $0.exists && abs($0.frame.midY - row.midY) < 30 && $0.frame.minX > row.minX }
            .map(steps.touch)
        XCTAssertTrue(steps.eventually(5) { !prompt.exists }, "The dialog closes")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(steps.mcHandleLabel()?.hasSuffix("· Custom") == true, "The label says Custom: \(steps.mcHandleLabel() ?? "-")")

        // A layer with a command offers no jump: its menu changes or deletes the command.
        steps.mcLayerMenu()
        XCTAssertFalse(steps.mcItem("Jump to").exists, "The custom G-code's layer offers no jump")
        XCTAssertTrue(steps.mcItem("Edit Custom G-code").exists && steps.mcItem("Delete Custom G-code").exists, "Edit and Delete the custom G-code")
        steps.shot("159-5-custom-menu")
        steps.dismissMenu()
        XCTAssertTrue(steps.eventually(5) { !steps.mcItem("Edit Custom G-code").exists }, "The layer's menu closes")

        // A filament change on layer 50, the handle dragged there from layer 10.
        steps.mcUpperLayer(from: 10, to: 50, of: 100)
        steps.mcLayerMenu()
        let change = steps.mcItem("Change Filament")
        XCTAssertTrue(change.exists || app.staticTexts["Change Filament"].exists, "Two filaments offer a filament change")
        steps.mcItem("Filament 2", containing: true).tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(steps.mcHandleLabel()?.hasSuffix("· Color") == true, "The label says Color: \(steps.mcHandleLabel() ?? "-")")
        steps.shot("159-6-filament-change")

        // Slice from the preview, where the note shows the slice button under it
        // in place of Save G-code; and the G-code through Save as.
        steps.expandLegend()
        XCTAssertTrue(outdated.waitForExistence(timeout: 5), "The note asks for a new slice")
        let note = outdated.frame
        let slice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Slice'")).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY >= note.maxY - 2 && $0.frame.minY < note.maxY + 80 }
            .min { $0.frame.minY < $1.frame.minY }
        XCTAssertNotNil(slice, "The preview's slice button under the note")
        XCTAssertFalse(app.buttons["Save G-code"].exists && app.buttons["Save G-code"].isHittable, "No Save G-code until it is sliced again")
        steps.shot("159-7-slice-button")
        // Android bug 13, fixed on iOS: the button slices the changed commands.
        XCTAssertTrue(slice?.isEnabled == true, "The preview's slice button under the note works")
        slice.map(steps.touch)
        // The slice of the small cube may end before its notification is seen.
        XCTAssertTrue(steps.eventually(300) { !steps.slicing && !outdated.exists }, "The new G-code has the commands")
        Thread.sleep(forTimeInterval: 2)
        let secondTime = steps.printTime()
        print("MC 159 print time \(firstTime ?? 0) s → \(secondTime ?? 0) s")
        steps.shot("159-8-sliced")
        let window = steps.gcodeWindowLines()
        XCTAssertEqual(window.count, 5, "The G-code window's lines: \(window)")
        XCTAssertTrue(steps.fileMenu("Export G-code…"), "Export G-code is enabled")
        let file = try XCTUnwrap(steps.saveInPicker(extension: "gcode", shot: "159-9-save-as"))
        let gcode = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
        let custom = gcode.indices.filter { gcode[$0].hasPrefix("M117 ORCINUS LAYER") }
        print("MC 159 custom at \(custom.map { "\($0): \(gcode[max($0 - 2, 0)...$0].joined(separator: " | "))" })")
        XCTAssertEqual(custom.count, 1, "The custom G-code once")
        // The window reads the new file, not where the lines of the one before it ended.
        for line in window {
            let parts = line.split(separator: " ", maxSplits: 1)
            guard let number = parts.first.flatMap({ Int($0) }), parts.count == 2, gcode.indices.contains(number - 1) else { continue }
            // A long line is cut, with three dots after it.
            let shown = parts[1].hasSuffix("...") ? String(parts[1].dropLast(3)) : String(parts[1])
            XCTAssertTrue(gcode[number - 1].hasPrefix(shown), "Line \(number) of the G-code window: \(shown), in the file \(gcode[number - 1])")
        }
        if let at = custom.first {
            let before = gcode[..<at].last { $0.hasPrefix(";Z:") || $0.hasPrefix("; Z_HEIGHT") }
            XCTAssertEqual(before.map(String.init), ";Z:2", "Right after its layer's height")
        }
        let parsed = PlateGcode(url: file, lines: gcode)
        let changes = mcToolChanges(parsed)
        print("MC 159 tool changes \(changes.prefix(4))")
        XCTAssertEqual(changes.first { $0.tool == 1 }?.z ?? 0, 10, accuracy: 0.001, "T1 on layer 50, at Z 10")
        XCTAssertFalse(mcFeatureBounds(parsed, "Prime tower").isNull, "The filament change brings the prime tower")
    }
}

// MARK: - The printers and filaments

/// The printers the scenarios of stage M6 print on.
enum McPrinter {
    /// The Creality K2 Plus with its 0.4 mm nozzle, which Android's checks used.
    case k2Plus
    /// The Setup Wizard's Klipper printer, which the other scenarios work with.
    case klipper
    /// A printer of two carriages on one gantry, with the IDEX/IQEX modes of Orca 2.5.3.
    case idex
    /// Orca 2.5.3's belt printer.
    case belt
    /// A Bambu Lab printer of two extruders, whose nozzles have cards in the sidebar.
    case h2d

    /// How the sidebar's printer list and its combo name it, at the start.
    var preset: String {
        switch self {
        case .k2Plus: "Creality K2 Plus"
        case .klipper: "Generic Klipper Printer"
        case .idex: "Xplorer IDEX"
        case .belt: "Generic Belt Printer"
        case .h2d: "Bambu Lab H2D"
        }
    }

    /// The Setup Wizard's card of the printer's model (without its vendor), which its search finds.
    var card: String {
        switch self {
        case .k2Plus: "K2 Plus"
        case .klipper: "Generic Klipper Printer"
        case .idex: "Xplorer IDEX"
        case .belt: "Belt"
        case .h2d: "H2D"
        }
    }
}

extension XCTestCase {
    /// The app on the Prepare page with `printer`; the teardown brings the Klipper printer back.
    @MainActor
    @discardableResult
    func launch(on printer: McPrinter) -> M7Steps {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        addTeardownBlock { @MainActor in
            let after = M7Steps(self)
            if after.app.state != .runningForeground { after.launch() }
            after.mcDismissSheets()
            if !after.app.buttons["Prepare"].isSelected { after.app.buttons["Prepare"].tap() }
            after.mcSelectPrinter(.klipper)
            after.closeSidebar()
        }
        steps.mcSelectPrinter(printer)
        return steps
    }
}

extension M7Steps {
    /// The sidebar's printer combo, whatever printer it shows: the wide button
    /// in the row under the printer section's title.
    func mcPrinterCombo() -> XCUIElement? {
        openSidebar()
        scrollSidebarToTop()
        let connection = app.buttons["Connection"]
        guard connection.waitForExistence(timeout: 5) else { return nil }
        let top = connection.frame.maxY
        let sidebarEnd = app.buttons["File"].frame.maxX
        return app.buttons.allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY > top && $0.frame.minY < top + 80 && $0.frame.width > 100 && $0.frame.minX < sidebarEnd && $0.label != "Click to edit preset" }
            .min { $0.frame.minY < $1.frame.minY }
    }

    /// Whether the sidebar's printer combo shows `printer`.
    func mcShowsPrinter(_ printer: McPrinter) -> Bool {
        mcPrinterCombo()?.label.hasPrefix(printer.preset) == true
    }

    /// `printer` selected in the sidebar: installed first with the Setup
    /// Wizard's printer page where the printer list does not offer it.
    func mcSelectPrinter(_ printer: McPrinter) {
        if mcShowsPrinter(printer) {
            closeSidebar()
            return
        }
        if !mcChoosePrinter(printer) {
            let select = app.buttons["Select printers"]
            XCTAssertTrue(select.waitForExistence(timeout: 5), "The printer list offers Select printers")
            select.tap()
            mcInstallPrinter(printer)
            if !mcShowsPrinter(printer) {
                XCTAssertTrue(mcChoosePrinter(printer), "The printer list offers \(printer.preset) once installed")
            }
        }
        mcAnswerPresetQuestions()
        XCTAssertTrue(eventually(30) { mcShowsPrinter(printer) }, "\(printer.preset) is selected: \(mcPrinterCombo()?.label ?? "-")")
        shot("printer-\(printer.card)")
        closeSidebar()
        waitIdle(timeout: 90)
    }

    /// The printer list opened from the combo, and `printer` chosen in it;
    /// false, the list still open, where it does not offer it.
    func mcChoosePrinter(_ printer: McPrinter) -> Bool {
        guard let combo = mcPrinterCombo() else {
            XCTFail("The sidebar shows its printer")
            return false
        }
        let comboFrame = combo.frame
        combo.tap()
        XCTAssertTrue(app.buttons["Select printers"].waitForExistence(timeout: 10), "The printer list opens")
        Thread.sleep(forTimeInterval: 1)
        shot("printer-list")
        let offered = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", printer.preset)).allElementsBoundByIndex
            .last { $0.exists && $0.frame != comboFrame && $0.isHittable }
        offered?.tap()
        return offered != nil
    }

    /// The Setup Wizard's printer page, opened from the printer list: `printer`
    /// found with its search and checked, and the page's Confirm.
    func mcInstallPrinter(_ printer: McPrinter) {
        let search = app.textFields["Search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 30), "The printer page has its search")
        search.tap()
        search.typeText(printer.card)
        Thread.sleep(forTimeInterval: 1.5)
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", printer.card)).allElementsBoundByIndex
            .first { $0.exists && $0.isHittable && $0.elementType != .textField }
        XCTAssertNotNil(card, "The printer page shows \(printer.card)")
        card?.tap()
        Thread.sleep(forTimeInterval: 1)
        shot("wizard-checked")
        let confirm = app.buttons["Confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "The printer page has Confirm")
        confirm.tap()
        XCTAssertTrue(app.buttons["Home"].waitForExistence(timeout: 90), "The wizard closes on the workspace")
        Thread.sleep(forTimeInterval: 2)
    }

    /// The questions a change of printer may ask: the presets' unsaved changes are discarded.
    func mcAnswerPresetQuestions() {
        for _ in 0..<3 {
            let discard = app.buttons["Discard"]
            let dontSave = app.buttons["Don't save"]
            if discard.waitForExistence(timeout: 3) {
                discard.tap()
            } else if dontSave.exists {
                dontSave.tap()
            } else {
                return
            }
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// The plate's filaments brought to `count`: the slots after the first
    /// deleted, then filaments added with the sidebar's "+".
    ///
    /// Orca gives each filament added the next colour of its palette, from
    /// #00C1AE on in each run of the app (Plater::get_next_color_for_filament()),
    /// so the first one added is a teal much like the first filament's. The
    /// second filament is added once more where it is, to take the palette's
    /// cream #F4E2C1, as the second filament of Android's checks did.
    func mcFilaments(_ count: Int) {
        keepOneFilament()
        for number in 2...max(count, 2) where number <= count {
            app.buttons["Add one filament"].tap()
            XCTAssertTrue(eventually(10) { mcSlot(number) != nil }, "The plate has filament \(number)")
            Thread.sleep(forTimeInterval: 1)
            if number == 2, let color = mcSlotColor(2), !McPixels.cream(McPixels.hsv(color)) {
                print("MC filament 2 came in \(color): added again for the palette's cream")
                app.buttons["Remove last filament"].tap()
                XCTAssertTrue(eventually(10) { mcSlot(2) == nil }, "Filament 2 goes")
                app.buttons["Add one filament"].tap()
                XCTAssertTrue(eventually(10) { mcSlot(2) != nil }, "The plate has filament 2 again")
                Thread.sleep(forTimeInterval: 1)
            }
        }
        Thread.sleep(forTimeInterval: 1)
    }

    /// The sidebar closed after the plate's filaments are brought to `count`: M7Steps'
    /// addCube() wants the canvas's tools, which a drawer over the canvas hides.
    func mcFilamentsThenCanvas(_ count: Int) {
        mcFilaments(count)
        closeSidebar()
    }

    /// The colour square of the sidebar's filament slot `number`.
    func mcSlot(_ number: Int) -> XCUIElement? {
        let slots = app.buttons.matching(NSPredicate(format: "label == %@", String(number))).allElementsBoundByIndex
        return slots.first { $0.exists && $0.frame.minX < 60 && $0.frame.width < 40 }
    }

    /// The colour of the sidebar's filament slot `number`, read beside its digit.
    func mcSlotColor(_ number: Int) -> (red: Int, green: Int, blue: Int)? {
        guard let slot = mcSlot(number) else { return nil }
        let frame = slot.frame
        return McPixels.capture(app).color(at: CGPoint(x: frame.minX + 3, y: frame.minY + 3))
    }

    /// The object list's row `row` given `filament`. Its filament column opens
    /// the list of the plate's filaments with their colours (iOS's menu, whose
    /// items XCUITest does not find). An object's or a part's row then takes the
    /// filament with "Change Filament" of its own menu; a height range's menu has
    /// none (as Orca's), and its column's list is touched where it draws the
    /// filament's colour.
    func mcSetFilament(row: String, _ filament: Int, fromColumn: Bool = false) {
        let sidebarEnd = app.buttons["File"].frame.maxX
        guard let element = app.buttons.matching(NSPredicate(format: "label == %@", row)).allElementsBoundByIndex.first(where: { $0.exists && $0.frame.minX < sidebarEnd }) else {
            XCTFail("The object list has \(row)")
            return
        }
        let rowFrame = element.frame
        let column = app.buttons.matching(NSPredicate(format: "label MATCHES '^[0-9]+$' OR label == '—'")).allElementsBoundByIndex
            .first { $0.exists && $0.frame.minX > rowFrame.maxX - 4 && $0.frame.maxX <= sidebarEnd && abs($0.frame.midY - rowFrame.midY) < 16 }
        XCTAssertNotNil(column, "\(row) has a filament column")
        guard let column else { return }
        let columnFrame = column.frame
        // The sidebar's filament slots, whose squares have the filaments' colours too.
        let slots = (1...4).compactMap { mcSlot($0)?.frame }
        touch(column)
        Thread.sleep(forTimeInterval: 1.5)
        shot("filament-column-\(row)")
        if !fromColumn {
            dismissMenu()
            mcRowMenuFilament(row: row, filament)
            return
        }
        // The list's square of the filament: a patch of its colour near the column, not the column's nor a slot's.
        let near = CGRect(x: 0, y: columnFrame.minY - 260, width: sidebarEnd, height: 520)
        let screen = McPixels.capture(app)
        let found = filament == 1 ? screen.patches({ McPixels.teal($0) }, in: near, minimum: 80) : screen.patches({ McPixels.cream($0) }, in: near, minimum: 80)
        let squares = found
            .filter { square in !square.bounds.intersects(columnFrame.insetBy(dx: -2, dy: -2)) && !slots.contains { $0.insetBy(dx: -2, dy: -2).intersects(square.bounds) } }
        print("MC the filament column's list of \(row): squares of filament \(filament) at \(squares.map(\.bounds))")
        guard let square = squares.min(by: { abs($0.center.y - columnFrame.midY) < abs($1.center.y - columnFrame.midY) }) else {
            XCTFail("The filament column's list of \(row) shows filament \(filament)")
            dismissMenu()
            return
        }
        touch(at: CGPoint(x: square.center.x + 40, y: square.center.y))
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// The object list's row `row` given `filament` with "Change Filament" of
    /// its menu: the submenu lists the plate's filaments in order, after
    /// "Default" where the row may follow its object.
    func mcRowMenuFilament(row: String, _ filament: Int) {
        let sidebarEnd = app.buttons["File"].frame.maxX
        guard let element = app.buttons.matching(NSPredicate(format: "label == %@", row)).allElementsBoundByIndex.first(where: { $0.exists && $0.frame.minX < sidebarEnd }) else {
            XCTFail("The object list has \(row)")
            return
        }
        let frame = element.frame
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.minX + 40, dy: frame.midY)).press(forDuration: 1.2)
        let menu = app.collectionViews.firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "The menu of \(row) opens")
        let change = app.collectionViews.buttons.matching(NSPredicate(format: "label == 'Change Filament'")).firstMatch
        for _ in 0..<8 where !change.exists {
            menu.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(change.exists, "The menu of \(row) has Change Filament")
        let before = Set(app.collectionViews.buttons.allElementsBoundByIndex.map(\.label))
        change.tap()
        Thread.sleep(forTimeInterval: 1)
        let items = app.collectionViews.buttons.allElementsBoundByIndex
            .filter { $0.exists && !before.contains($0.label) && $0.label.lowercased() != "default" }
            .sorted { $0.frame.minY < $1.frame.minY }
        print("MC Change Filament of \(row) offers \(items.map(\.label))")
        shot("change-filament-\(row)")
        guard let item = items.m7Get(filament - 1) else {
            XCTFail("Change Filament offers filament \(filament): \(items.map(\.label))")
            dismissMenu()
            return
        }
        item.tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// The object list's rows with the filament their column shows, top to bottom.
    func mcRowFilaments() -> [String] {
        let sidebarEnd = app.buttons["File"].frame.maxX
        let digits = #"^([0-9]+|—)$"#
        let shown = app.shownElements([.button, .staticText]).filter { $0.frame.minX < sidebarEnd && $0.frame.width > 0 }
        let numbers = shown.filter { $0.type == .button && $0.label.range(of: digits, options: .regularExpression) != nil && $0.frame.minX > 120 }
        let names = shown
            .filter { !$0.label.isEmpty && $0.label.range(of: digits, options: .regularExpression) == nil }
        // Each filament column, with the widest name before it in its row.
        return numbers.sorted { $0.frame.minY < $1.frame.minY }.compactMap { number in
            names.filter { abs($0.frame.midY - number.frame.midY) < 16 && $0.frame.maxX <= number.frame.minX + 4 && $0.frame.width > 40 }
                .max { $0.frame.width < $1.frame.width }
                .map { "\($0.label): \(number.label)" }
        }
    }

    /// The names of the objects of the object list, top to bottom.
    func mcObjectNames() -> [String] {
        objectListRows().filter { $0.range(of: #"^Plate \d+"#, options: .regularExpression) == nil && $0 != "Outside" }
    }

    // MARK: The canvas

    /// The 3D view's View menu, open; its button on the Prepare page.
    func mcOpenViewMenu() {
        closeSidebar()
        let buttons = app.buttons.matching(identifier: "View")
        let button = app.buttons["Preview"].isSelected && buttons.count > 1 ? buttons.element(boundBy: buttons.count - 1) : buttons.firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "The View menu's button")
        touch(button)
        if !app.buttons["Default View"].waitForExistence(timeout: 4) { touch(button) }
        XCTAssertTrue(app.buttons["Default View"].waitForExistence(timeout: 5), "The View menu opens")
    }

    /// The View menu taps `items` in turn; a camera view closes it.
    func mcView(_ items: [String]) {
        mcOpenViewMenu()
        for item in items {
            if app.buttons["Default View"].exists {
                app.buttons[item].firstMatch.tap()
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        // A camera view closes the menu as it animates away: only a menu that stays is closed here,
        // or the sheet's grabber goes between finding it and dragging it.
        if !app.buttons["Default View"].waitForNonExistence(timeout: 1.5) { mcCloseViewMenu() }
        Thread.sleep(forTimeInterval: 1.5)
    }

    func mcCloseViewMenu() {
        let grabber = app.buttons["Sheet Grabber"]
        for _ in 0..<3 where app.buttons["Default View"].exists {
            if grabber.exists {
                grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99)))
            } else {
                window.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.92)).tap()
            }
            _ = app.buttons["Default View"].waitForNonExistence(timeout: 3)
        }
    }

    /// The plate seen from the top with the orthogonal camera: the bed's
    /// millimetres fall on the screen at one scale.
    func mcTopOrthographic() {
        mcView(["Use Orthogonal View", "Top"])
    }

    /// The perspective camera from the default view, as the other scenarios start from.
    func mcPerspective() {
        // The objects' labels off too, as the other scenarios have the View menu (CanvasScenarios' resetViewMenu()).
        mcOpenViewMenu()
        let labels = app.switches.matching(NSPredicate(format: "label == 'Labels' OR label BEGINSWITH 'Labels, '")).firstMatch
        if labels.exists && labels.value as? String == "1" { labels.tap() }
        app.buttons["Use Perspective View"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.5)
        if app.buttons["Default View"].exists { app.buttons["Default View"].firstMatch.tap() }
        if app.buttons["Default View"].exists { mcCloseViewMenu() }
        Thread.sleep(forTimeInterval: 1)
    }

    /// A stroke of the finger across `area` at a fraction of its height from its top.
    func mcStroke(across area: CGRect, at fraction: CGFloat) {
        let y = area.minY + area.height * fraction
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: area.minX + area.width * 0.3, dy: y))
            .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: area.minX + area.width * 0.7, dy: y)), withVelocity: 120, thenHoldForDuration: 0.3)
    }

    /// The element of any type whose label starts with `text`, the one shown in the window.
    func mcAny(_ text: String) -> XCUIElement {
        // The label itself, or a button's that reads more after it ("Remap filaments, ▾"); not
        // the window's "Vertical scroll bar, 1 page", which a prefix would find for "Vertical".
        let query = app.descendants(matching: .any).matching(NSPredicate(format: "(label == %@ OR label BEGINSWITH %@) AND NOT (label CONTAINS 'scroll bar')", text, text + ", "))
        // The open tool's window, under its "Tool type", where there is one.
        let toolType = app.staticTexts["Tool type"]
        let top = toolType.exists ? toolType.frame.minY - 120 : 0
        let bounds = window.frame
        return query.allElementsBoundByIndex.first { $0.exists && $0.frame.minY >= top && bounds.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) } ?? query.firstMatch
    }

    /// Whether the painting window's check box `text` is checked: a switch's
    /// value, or the box at the row's start filled in the accent colour.
    func mcChecked(_ text: String) -> Bool? {
        let toggle = app.switches.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        if toggle.exists { return toggle.value as? String == "1" }
        let element = mcAny(text)
        guard element.exists else { return nil }
        let frame = element.frame
        // The box stands at the start of the row, which the toggle's text
        // takes whole; before a text as narrow as its words.
        let box = frame.width > 120
            ? CGRect(x: frame.minX, y: frame.midY - 10, width: 60, height: 20)
            : CGRect(x: frame.minX - 40, y: frame.midY - 10, width: 40, height: 20)
        return McPixels.capture(app).count(McPixels.accent, in: box) > 20
    }

    /// The painting window folded into its title row, or unfolded again.
    func mcFoldPanel(_ fold: Bool) {
        let button = app.buttons[fold ? "Collapse the panel" : "Expand the panel"].firstMatch
        if button.exists {
            touch(button)
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// The painting window's swatch of `filament`: the button of its number in the window.
    func mcSwatch(_ filament: Int) -> XCUIElement? {
        let title = app.staticTexts["Filaments"]
        return app.buttons.matching(NSPredicate(format: "label == %@", String(filament))).allElementsBoundByIndex
            .first { $0.exists && $0.frame.minY > title.frame.maxY && $0.frame.minY < title.frame.maxY + 60 }
    }

    /// The swatches of "Remap filaments", unfolded: the row under its title.
    func mcRemapSwatches() -> [XCUIElement] {
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remap filaments'")).firstMatch
        let remap = app.buttons["Remap"]
        return app.buttons.matching(NSPredicate(format: "label MATCHES '^[0-9]+$'")).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY > title.frame.maxY - 2 && $0.frame.maxY < remap.frame.minY + 2 }
            .sorted { $0.frame.minX < $1.frame.minX }
    }

    /// The painting tool chosen: the tool button filled in the accent colour.
    func mcChosenTool() -> String? {
        let screen = McPixels.capture(app)
        return ["Circle", "Sphere", "Triangle", "Height Range", "Fill", "Gap Fill"].first { label in
            let button = app.buttons[label].firstMatch
            guard button.exists else { return false }
            let frame = button.frame
            let color = screen.color(at: CGPoint(x: frame.minX + 4, y: frame.midY))
            return McPixels.accent(McPixels.hsv(color))
        }
    }

    /// Sheets and menus left open by a failure, closed.
    func mcDismissSheets() {
        for label in ["Done", "Cancel"] where app.buttons[label].exists && app.buttons[label].isHittable {
            app.buttons[label].firstMatch.tap()
            Thread.sleep(forTimeInterval: 1)
        }
    }

    // MARK: The layer slider

    /// The layer slider's "+": the menu of the layer its last moved handle is on.
    func mcLayerMenu() {
        let plus = app.buttons["Layer commands"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "The layer slider has its commands' button")
        touch(plus)
        // The sheet of a layer with a command offers what changes or deletes it alone.
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Jump to' OR label BEGINSWITH 'Delete ' OR label BEGINSWITH 'Edit Custom'")).firstMatch
        // A preview that has just loaded may let the first touch go.
        if !item.waitForExistence(timeout: 5) { touch(plus) }
        XCTAssertTrue(item.waitForExistence(timeout: 5), "The layer's menu opens")
    }

    /// "Jump to Layer"'s dialog given `layer`, taken with the OK of its bar.
    func mcJumpTo(_ layer: Int) {
        let field = app.textFields.allElementsBoundByIndex.last { $0.exists && $0.frame.minY > 0 }
        XCTAssertNotNil(field, "The dialog has its field")
        guard let field else { return }
        let frame = field.frame
        touch(at: CGPoint(x: frame.maxX - 3, y: frame.midY))
        Thread.sleep(forTimeInterval: 1)
        let old = field.value as? String ?? ""
        let placeholder = field.placeholderValue ?? ""
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old == placeholder ? 0 : old.count + 2) + String(layer))
        eventually(3) { field.value as? String == String(layer) }
        // The dialog's own OK, in the row of its title (a tablet keeps other OKs in the tree).
        let prompt = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Please enter the layer number'")).firstMatch
        let title = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Jump to layer'")).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.maxY <= prompt.frame.minY }
            .max { $0.frame.minY < $1.frame.minY }
        let row = title?.frame ?? CGRect(x: 0, y: prompt.frame.minY - 50, width: window.frame.width, height: 40)
        let ok = app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex
            .first { $0.exists && abs($0.frame.midY - row.midY) < 30 && $0.frame.minX > row.minX }
        XCTAssertNotNil(ok, "The dialog's OK beside its title \(row)")
        ok.map(touch)
        // iPadOS 26 shows the number pad in a popover, which takes the first touch outside it to close.
        if !eventually(3, { !prompt.exists }) { ok.map(touch) }
        XCTAssertTrue(eventually(5) { !prompt.exists }, "The dialog closes")
        Thread.sleep(forTimeInterval: 1)
    }

    /// The layer slider's upper handle, on layer `from` of `count`, dragged to
    /// `to` and stepped onto it with "Layer up" and "Layer down".
    func mcUpperLayer(from: Int, to layer: Int, of count: Int) {
        let slider = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Layer slider'")).firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "The layer slider")
        func upper() -> Int? { layerRange()?.split(separator: "–").last.flatMap { Int($0) } }
        let frame = slider.frame
        let y = { (at: Int) in frame.maxY - CGFloat(at - 1) / CGFloat(count - 1) * frame.height }
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: frame.midX, dy: y(from)))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: frame.midX, dy: y(layer))))
        Thread.sleep(forTimeInterval: 0.5)
        for _ in 0..<count {
            guard let shown = upper(), shown != layer else { break }
            app.buttons[shown > layer ? "Layer down" : "Layer up"].tap()
        }
        XCTAssertEqual(upper(), layer, "The top layer shown")
        Thread.sleep(forTimeInterval: 1)
    }

    /// An item of the layer's menu: a button whose label starts with `text`
    /// (an item reads its hint after its text), or has it anywhere.
    func mcItem(_ text: String, containing: Bool = false) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: containing ? "label CONTAINS %@" : "label BEGINSWITH %@", text)).firstMatch
    }

    /// The label of the layer slider's upper handle, "10 · 2.00 mm · 1m2s · Pause".
    func mcHandleLabel() -> String? {
        let height = window.frame.height
        return app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]+ · [0-9.]+ mm.*'")).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY >= 0 && $0.frame.maxY <= height }
            .min { $0.frame.minY < $1.frame.minY }?
            .label
    }

    // MARK: Sheets

    /// The text fields of the flushing volumes' sheet, between its explanation
    /// and its buttons, top to bottom and left to right.
    func mcSheetFields() -> [XCUIElement] {
        let top = app.staticTexts["Flushing volume (mm³) for each filament pair."].frame.maxY
        let bottom = app.buttons["Re-calculate"].frame.minY
        let left = app.staticTexts["Flushing volume (mm³) for each filament pair."].frame.minX - 20
        return app.textFields.allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY > top && $0.frame.maxY < bottom && $0.frame.minX > left }
            .sorted { abs($0.frame.minY - $1.frame.minY) > 8 ? $0.frame.minY < $1.frame.minY : $0.frame.minX < $1.frame.minX }
    }
}

// MARK: - The G-code

/// The tool changes of the G-code ("T1" alone on its line), with the height of the layer each is on.
func mcToolChanges(_ gcode: PlateGcode) -> [(tool: Int, z: Double)] {
    var z = 0.0
    var changes: [(tool: Int, z: Double)] = []
    for line in gcode.lines {
        if line.hasPrefix(";Z:") {
            z = Double(line.dropFirst(3)) ?? z
        } else if line.hasPrefix("T"), let tool = Int(line.dropFirst().split(separator: " ").first ?? "") {
            changes.append((tool, z))
        }
    }
    return changes
}

/// A value of the configuration block at the G-code's end ("; key = value").
func mcConfig(_ gcode: PlateGcode, _ key: String) -> String? {
    let prefix = "; \(key) = "
    return gcode.lines.last { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
}

/// The bounds of the extruding moves of a feature (";TYPE:Prime tower"), in millimetres.
func mcFeatureBounds(_ gcode: PlateGcode, _ feature: String) -> CGRect {
    var type = ""
    var x = 0.0, y = 0.0, e = 0.0
    var relative = false
    var bounds = CGRect.null
    for line in gcode.lines {
        if line.hasPrefix(";TYPE:") {
            type = String(line.dropFirst(6))
            continue
        }
        if line.hasPrefix("M83") { relative = true }
        if line.hasPrefix("M82") { relative = false }
        guard line.hasPrefix("G1 ") || line.hasPrefix("G0 ") || line.hasPrefix("G2 ") || line.hasPrefix("G3 ") else { continue }
        var newX = x, newY = y, extruding = false
        for word in line.split(separator: ";").first?.split(separator: " ") ?? [] {
            guard let letter = word.first, let value = Double(word.dropFirst()) else { continue }
            switch letter {
            case "X": newX = value
            case "Y": newY = value
            case "E":
                extruding = relative ? value > 0 : value > e
                if !relative { e = value }
            default: break
            }
        }
        if extruding && type == feature && (newX != x || newY != y) {
            bounds = bounds.union(CGRect(x: min(x, newX), y: min(y, newY), width: abs(newX - x), height: abs(newY - y)))
        }
        x = newX
        y = newY
    }
    return bounds
}

/// The bounds of each object's extruding moves, by Orca's label ("; printing object Test cube 20 mm id:0 copy 0"), in millimetres.
func mcObjectBounds(_ gcode: PlateGcode) -> [String: CGRect] {
    var object: String?
    var x = 0.0, y = 0.0, e = 0.0
    var relative = false
    var bounds: [String: CGRect] = [:]
    for line in gcode.lines {
        if line.hasPrefix("; printing object ") {
            object = line.components(separatedBy: " id:").last.map { "id:" + $0 }
            continue
        }
        // Klipper's exclude_object, where gcode_label_objects is off (the K2 Plus's).
        if line.hasPrefix("EXCLUDE_OBJECT_START NAME=") {
            object = String(line.dropFirst("EXCLUDE_OBJECT_START NAME=".count))
            continue
        }
        if line.hasPrefix("; stop printing object") || line.hasPrefix("EXCLUDE_OBJECT_END") {
            object = nil
            continue
        }
        if line.hasPrefix("M83") { relative = true }
        if line.hasPrefix("M82") { relative = false }
        guard line.hasPrefix("G1 ") || line.hasPrefix("G2 ") || line.hasPrefix("G3 ") else { continue }
        var newX = x, newY = y, extruding = false
        for word in line.split(separator: ";").first?.split(separator: " ") ?? [] {
            guard let letter = word.first, let value = Double(word.dropFirst()) else { continue }
            switch letter {
            case "X": newX = value
            case "Y": newY = value
            case "E":
                extruding = relative ? value > 0 : value > e
                if !relative { e = value }
            default: break
            }
        }
        if extruding, let object, newX != x || newY != y {
            bounds[object] = (bounds[object] ?? .null).union(CGRect(x: min(x, newX), y: min(y, newY), width: abs(newX - x), height: abs(newY - y)))
        }
        x = newX
        y = newY
    }
    return bounds
}

// MARK: - The screen's colours

/// The bed's millimetres on the screen of the top view with the orthogonal
/// camera: one scale, X to the right and Y up, from two points known both ways.
struct McBedMap {
    let origin: CGPoint
    let bedOrigin: CGPoint
    /// Points a millimetre.
    let scale: CGFloat

    init(screen: (CGPoint, CGPoint), bed: (CGPoint, CGPoint)) {
        origin = screen.0
        bedOrigin = bed.0
        let shown = hypot(screen.1.x - screen.0.x, screen.1.y - screen.0.y)
        let apart = hypot(bed.1.x - bed.0.x, bed.1.y - bed.0.y)
        scale = apart > 0 ? shown / apart : 0
    }

    /// The point of the screen over the bed's point, in millimetres.
    func callAsFunction(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + (point.x - bedOrigin.x) * scale, y: origin.y - (point.y - bedOrigin.y) * scale)
    }
}

/// A screenshot of the window, read by window points: the filaments' colours on the canvas.
struct McPixels {
    typealias HSV = (hue: Double, saturation: Double, value: Double)

    private let pixels: [UInt8]
    private let width: Int
    private let height: Int
    private let scale: CGFloat
    let window: CGRect
    /// The 3D view, where the patches are looked for.
    let canvas: CGRect

    @MainActor
    static func capture(_ app: XCUIApplication) -> McPixels {
        let window = app.windows.firstMatch.frame
        let view = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH '3D view of the'")).allElementsBoundByIndex.last { $0.exists && !$0.frame.isEmpty }
        return McPixels(XCUIScreen.main.drawnScreenshot().image, window: window, canvas: view?.frame ?? window)
    }

    init(_ image: UIImage, window: CGRect, canvas: CGRect) {
        self.canvas = canvas
        // A landscape screenshot keeps the portrait pixels: drawn upright first.
        let upright: UIImage
        if image.imageOrientation == .up {
            upright = image
        } else {
            let format = UIGraphicsImageRendererFormat()
            format.scale = image.scale
            upright = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }
        }
        let cgImage = upright.cgImage!
        width = cgImage.width
        height = cgImage.height
        scale = CGFloat(width) / window.width
        self.window = window
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        pixels = bytes
    }

    /// The colour of a point, 0–255.
    func color(at point: CGPoint) -> (red: Int, green: Int, blue: Int) {
        let x = min(max(Int(point.x * scale), 0), width - 1), y = min(max(Int(point.y * scale), 0), height - 1)
        let offset = (y * width + x) * 4
        return (Int(pixels[offset]), Int(pixels[offset + 1]), Int(pixels[offset + 2]))
    }

    static func hsv(_ color: (red: Int, green: Int, blue: Int)) -> HSV {
        let red = Double(color.red) / 255, green = Double(color.green) / 255, blue = Double(color.blue) / 255
        let maximum = max(red, green, blue), minimum = min(red, green, blue)
        let delta = maximum - minimum
        var hue = 0.0
        if delta > 0 {
            if maximum == red {
                hue = 60 * ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
            } else if maximum == green {
                hue = 60 * ((blue - red) / delta + 2)
            } else {
                hue = 60 * ((red - green) / delta + 4)
            }
        }
        if hue < 0 { hue += 360 }
        return (hue, maximum == 0 ? 0 : delta / maximum, maximum)
    }

    /// An object in the first filament's teal, #26A69A, shaded, and lighter
    /// while selected (saturation 0.45 to 0.8); not the prime tower's
    /// see-through stripe of it (0.38), nor the app's own accent #009688 (the
    /// Slice button, the bed's logo), which is fully saturated.
    static func teal(_ c: HSV) -> Bool { c.hue > 160 && c.hue < 190 && c.saturation > 0.42 && c.saturation < 0.93 && c.value > 0.25 }
    /// The teal of an object's top, the face the light falls on.
    static func tealTop(_ c: HSV) -> Bool { teal(c) && c.value > 0.55 }
    /// Paint on a selected object: Orca brightens a selected volume's colour
    /// (GLVolume::brighten_color()), which takes the cream to white, drawn grey.
    static func paint(_ c: HSV) -> Bool { cream(c) || (c.saturation < 0.08 && c.value > 0.75) }
    /// A tool button filled in the accent colour.
    static func accent(_ c: HSV) -> Bool { c.hue > 160 && c.hue < 190 && c.saturation > 0.6 && c.value > 0.4 }
    /// Orca's second colour, the cream #F4E2C1, shaded.
    static func cream(_ c: HSV) -> Bool { c.hue > 25 && c.hue < 55 && c.saturation > 0.12 && c.saturation < 0.4 && c.value > 0.4 }
    /// Filament 1's teal see-through over the dark bed, as the tower's box draws it.
    static func tealShade(_ c: HSV) -> Bool { c.hue > 155 && c.hue < 195 && c.saturation > 0.2 && c.value > 0.2 }
    /// Filament 2's cream see-through over the dark bed.
    static func creamShade(_ c: HSV) -> Bool { c.hue > 18 && c.hue < 62 && c.saturation > 0.07 && c.saturation < 0.5 && c.value > 0.3 }
    /// Anything coloured, not the bed's greys.
    static func coloured(_ c: HSV) -> Bool { c.saturation > 0.12 && c.value > 0.2 }

    /// How many points of `area` match.
    func count(_ matches: (HSV) -> Bool, in area: CGRect) -> Int {
        let area = area.intersection(window)
        var count = 0
        for y in stride(from: area.minY, to: area.maxY, by: 1) {
            for x in stride(from: area.minX, to: area.maxX, by: 1) where matches(Self.hsv(color(at: CGPoint(x: x + 0.5, y: y + 0.5)))) {
                count += 1
            }
        }
        return count
    }

    /// The patches of matching points in `area` (the canvas when nil), the largest first, each at least `minimum` points.
    func patches(_ matches: (HSV) -> Bool, in area: CGRect? = nil, minimum: Int = 30) -> [PlateScreen.Found] {
        let area = (area ?? canvas).intersection(window)
        let columns = Int(area.width), rows = Int(area.height)
        guard columns > 0, rows > 0 else { return [] }
        var marked = [Bool](repeating: false, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                marked[row * columns + column] = matches(Self.hsv(color(at: CGPoint(x: area.minX + CGFloat(column) + 0.5, y: area.minY + CGFloat(row) + 0.5))))
            }
        }
        var seen = [Bool](repeating: false, count: columns * rows)
        var found: [PlateScreen.Found] = []
        for start in marked.indices where marked[start] && !seen[start] {
            var stack = [start]
            seen[start] = true
            var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min, sumX = 0, sumY = 0, count = 0
            while let index = stack.popLast() {
                let column = index % columns, row = index / columns
                minX = min(minX, column); maxX = max(maxX, column); minY = min(minY, row); maxY = max(maxY, row)
                sumX += column; sumY += row; count += 1
                for dy in -1...1 {
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let c = column + dx, r = row + dy
                        guard c >= 0, c < columns, r >= 0, r < rows else { continue }
                        let next = r * columns + c
                        if marked[next] && !seen[next] {
                            seen[next] = true
                            stack.append(next)
                        }
                    }
                }
            }
            if count < minimum { continue }
            found.append(
                PlateScreen.Found(
                    bounds: CGRect(x: area.minX + CGFloat(minX), y: area.minY + CGFloat(minY), width: CGFloat(maxX - minX + 1), height: CGFloat(maxY - minY + 1)),
                    center: CGPoint(x: area.minX + CGFloat(sumX) / CGFloat(count) + 0.5, y: area.minY + CGFloat(sumY) / CGFloat(count) + 0.5),
                    count: count
                )
            )
        }
        return found.sorted { $0.count > $1.count }
    }
}

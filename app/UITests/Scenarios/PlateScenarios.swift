import UIKit
import XCTest

/// The scenarios of the plate in the status table's rows (stage M2): the
/// objects on the 3D view and their tools, the import of models, the slice's
/// G-code. The Klipper printer of the Setup Wizard has a 250 × 250 mm bed,
/// where the Android version's checks used the Creality K2 Plus's 350 mm one:
/// the positions here are the same places on the smaller bed.
final class PlateScenarios: PlateScenarioCase {
    /// Row 36: a touch on the cube selects it (lighter, with the corners of its
    /// box), a drag takes it across the bed under the finger, and a touch on
    /// empty space deselects it. The moved cube is sliced where it stands; over
    /// the bed's edge it is not sliced and Orca's message shows. The view still
    /// turns with a finger on empty space and comes back with a double tap.
    @MainActor
    func testATouchSelectsTheObjectAndADragMovesIt() throws {
        let app = launchPrepare()
        let start = PlateScreen.capture(app)
        let bed = try XCTUnwrap(start.find(.bed), "The bed is drawn")
        XCTAssertGreaterThan(bed.bounds.width, start.canvas.width * 0.5, "The bed spans the view: \(bed)")
        addTestCube(app)
        var screen = PlateScreen.capture(app)
        let cube = try XCTUnwrap(screen.find(.object), "The cube is drawn")
        let selected = screen.brightness(of: .object, in: cube.bounds)
        snapshot("36-1-added-selected")

        // A touch on empty space deselects the cube: darker, and no object's information.
        canvasPoint(app, emptyBedPoint(bed, away: cube.bounds)).tap()
        wait(until: "exists == false", app.staticTexts["Size: 20 x 20 x 20 mm"], 10, "A touch on empty space deselects")
        Thread.sleep(forTimeInterval: 1)
        screen = PlateScreen.capture(app)
        let deselected = screen.brightness(of: .object, in: cube.bounds.insetBy(dx: -4, dy: -4))
        XCTAssertGreaterThan(selected, deselected + 0.05, "A selected object is drawn lighter")
        XCTAssertGreaterThan(start.count(.white, in: cube.bounds.insetBy(dx: -6, dy: -6)) + 20, screen.count(.white, in: cube.bounds.insetBy(dx: -6, dy: -6)))
        snapshot("36-2-deselected")

        // A touch on the cube selects it again.
        canvasPoint(app, cube.center).tap()
        XCTAssertTrue(app.staticTexts["Size: 20 x 20 x 20 mm"].waitForExistence(timeout: 10), "A touch on the cube selects it")
        Thread.sleep(forTimeInterval: 1)
        screen = PlateScreen.capture(app)
        XCTAssertGreaterThan(screen.count(.white, in: cube.bounds.insetBy(dx: -6, dy: -6)), 10, "The corners of the selected object's box")
        snapshot("36-3-selected-again")

        // A drag takes the cube to the right and to the front, under the finger.
        let offset = CGVector(dx: bed.bounds.width * 0.2, dy: bed.bounds.height * 0.2)
        drag(app, from: cube.center, by: offset)
        Thread.sleep(forTimeInterval: 1.5)
        screen = PlateScreen.capture(app)
        let moved = try XCTUnwrap(screen.find(.object), "The moved cube is drawn")
        XCTAssertEqual(moved.center.x, cube.center.x + offset.dx, accuracy: 12, "The cube follows the finger")
        XCTAssertEqual(moved.center.y, cube.center.y + offset.dy, accuracy: 12, "The cube follows the finger")
        snapshot("36-4-dragged")
        tool(app, "Move")
        let position = values(positionFields(app, "Position"))
        attach("36-position", "\(position)")
        XCTAssertGreaterThan(position[0], 140, "The cube moved to the right")
        XCTAssertLessThan(position[1], 110, "The cube moved to the front")
        XCTAssertEqual(position[2], 10, accuracy: 0.01, "The cube stands on the bed")
        app.buttons["Done"].tap()

        // The moved cube is sliced where it stands.
        XCTAssertEqual(slice(app), "1–100", "The cube is sliced in 100 layers")
        snapshot("36-5-sliced")
        let gcode = try XCTUnwrap(PlateGcode.latest(), "The slice wrote its G-code")
        let printed = gcode.extrusionBounds(fromLayer: 2)
        attach("36-gcode", "\(gcode.url.lastPathComponent): \(printed)")
        XCTAssertEqual(printed.midX, position[0], accuracy: 1, "The G-code prints the cube where it was moved")
        XCTAssertEqual(printed.midY, position[1], accuracy: 1, "The G-code prints the cube where it was moved")

        // Over the bed's edge the cube is not sliced: Orca's message, and Slice plate disabled.
        showPrepare(app)
        tool(app, "Move")
        type(positionFields(app, "Position")[0], "245")
        let outside = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'laid over the boundary of plate'")).firstMatch
        XCTAssertTrue(outside.waitForExistence(timeout: 10), "Orca's message of an object over the bed's edge")
        wait(until: "isEnabled == false", app.buttons["Slice plate"], 10, "An object over the edge is not sliced")
        app.buttons["Done"].tap()
        snapshot("36-6-over-the-edge")

        // After the move a finger on empty space still turns the view, and a double tap brings it back.
        canvasPoint(app, emptyBedPoint(bed, away: cube.bounds)).tap()
        wait(until: "exists == false", app.staticTexts["Size: 20 x 20 x 20 mm"], 10)
        let turnFrom = emptyBedPoint(bed, away: cube.bounds)
        drag(app, from: turnFrom, by: CGVector(dx: bed.bounds.width * 0.3, dy: 0))
        Thread.sleep(forTimeInterval: 1)
        let turned = try XCTUnwrap(PlateScreen.capture(app).find(.bed))
        snapshot("36-7-turned")
        XCTAssertGreaterThan(abs(turned.bounds.height - bed.bounds.height) + abs(turned.bounds.width - bed.bounds.width), 20, "A drag on empty space turns the view")
        canvasPoint(app, CGPoint(x: bed.bounds.midX, y: bed.bounds.maxY + 25)).doubleTap()
        Thread.sleep(forTimeInterval: 1.5)
        let back = try XCTUnwrap(PlateScreen.capture(app).find(.bed))
        snapshot("36-8-double-tap")
        XCTAssertEqual(back.bounds.width, bed.bounds.width, accuracy: 6, "A double tap returns to the plate's view")
        XCTAssertEqual(back.bounds.height, bed.bounds.height, accuracy: 6, "A double tap returns to the plate's view")
    }

    /// Row 37: the canvas's toolbar in Orca's order (add, the cube, a separator,
    /// Move), the active gizmo's icon selected; the X arrow takes the cube
    /// along X alone under a diagonal finger, the Z arrow lifts it and the cube
    /// drops back on the bed once let go; the Position window's X over the edge
    /// gives Orca's warning and disables Slice plate, an X on the bed and Done
    /// close the gizmo and the cube is sliced there.
    @MainActor
    func testTheMoveGizmoAndItsWindow() throws {
        let app = launchPrepare()
        // The toolbar: Add model, the cube, a separator, then the gizmos from Move on.
        let names = ["Add model", "Add a 20 mm test cube", "Add plate", "Auto orient all/selected objects", "Arrange all objects", "Move", "Rotate", "Scale", "Lay on face"]
        let xs = names.map { app.buttons[$0].frame.minX }
        XCTAssertEqual(xs, xs.sorted(), "The toolbar's tools in Orca's order: \(zip(names, xs).map { "\($0) \($1)" })")
        XCTAssertGreaterThan(app.buttons["Move"].frame.minX - app.buttons["Variable layer height"].frame.maxX, 4, "A separator before the gizmos")
        addTestCube(app)
        tool(app, "Move")
        XCTAssertTrue(app.buttons["Move"].isSelected, "The active gizmo's icon is selected")
        Thread.sleep(forTimeInterval: 1)
        var screen = PlateScreen.capture(app)
        snapshot("37-1-move-gizmo")
        let x = try XCTUnwrap(screen.find(.x), "The X arrow is drawn")

        // A diagonal drag of the X arrow moves the cube along X alone.
        drag(app, from: x.center, by: CGVector(dx: 60, dy: 45))
        Thread.sleep(forTimeInterval: 1)
        var position = values(positionFields(app, "Position"))
        attach("37-x-drag", "\(position)")
        XCTAssertGreaterThan(position[0], 135, "The X arrow moves the cube along X")
        XCTAssertEqual(position[1], 125, accuracy: 0.01, "The X arrow does not move the cube along Y")
        XCTAssertEqual(position[2], 10, accuracy: 0.01)
        snapshot("37-2-x-dragged")

        // The Z arrow lifts the cube, which drops back on the bed once let go.
        screen = PlateScreen.capture(app)
        let z = try XCTUnwrap(screen.find(.z), "The Z arrow is drawn")
        drag(app, from: z.center, by: CGVector(dx: 0, dy: -50))
        Thread.sleep(forTimeInterval: 1.5)
        position = values(positionFields(app, "Position"))
        attach("37-z-drag", "\(position)")
        XCTAssertEqual(position[2], 10, accuracy: 0.01, "The cube drops back on the bed")
        snapshot("37-3-z-dropped")

        // The window's X over the edge: Orca's warning, and no slice.
        let fields = positionFields(app, "Position")
        type(fields[0], "245")
        let outside = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'laid over the boundary of plate'")).firstMatch
        XCTAssertTrue(outside.waitForExistence(timeout: 10), "Orca's message of an object over the bed's edge")
        wait(until: "isEnabled == false", app.buttons["Slice plate"], 10, "An object over the edge is not sliced")
        snapshot("37-4-over-the-edge")

        // An X on the bed and Done: the gizmo closes, and the cube is sliced there.
        type(positionFields(app, "Position")[0], "100")
        XCTAssertEqual(values(positionFields(app, "Position")), [100, 125, 10])
        app.buttons["Done"].tap()
        wait(until: "exists == false", app.staticTexts["Position"], 5, "Done closes the gizmo")
        XCTAssertFalse(app.buttons["Move"].isSelected)
        wait(until: "isEnabled == true", app.buttons["Slice plate"], 10)
        XCTAssertEqual(slice(app), "1–100")
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let printed = gcode.extrusionBounds(fromLayer: 2)
        attach("37-gcode", "\(printed)")
        XCTAssertEqual(printed.midX, 100, accuracy: 0.5, "The G-code's cube stands at X 100")
        XCTAssertEqual(printed.midY, 125, accuracy: 0.5)
        snapshot("37-5-sliced")
    }

    /// Row 38: Orca's whole toolbar for a single-filament FFF printer in its
    /// order, after the sidebar's button, scrolling on a phone, the tools the
    /// selection cannot use disabled. The Z ring's grabber turns the cube; the
    /// rotation window adds 30° about X (20 × 27.32 × 27.32 mm) and has both
    /// resets; the scale window's 150 % keeps the proportions (30 mm) and
    /// resets; Lay on face lays a tilted cube on the face touched; auto-orient
    /// lays a tilted cube on a face. A cube turned 45° about Z is sliced at the
    /// bed's centre with its diagonal across; a cube on its edge has an empty
    /// first layer, which Orca says.
    @MainActor
    func testRotateScaleLayOnFaceAndAutoOrient() throws {
        let app = launchPrepare()
        addTestCube(app)
        // The toolbar, after the sidebar's button.
        let main = ["Select several", "Add model", "Add a 20 mm test cube", "Add plate", "Auto orient all/selected objects", "Arrange all objects", "Add instance",
                    "Remove instance", "Split to objects", "Split to parts", "Variable layer height"]
        let gizmos = ["Move", "Rotate", "Scale", "Lay on face"] + (app.buttons["Cut"].exists ? ["Cut"] : []) +
            ["Mesh boolean", "Support Painting", "Seam painting", "Paint-on fuzzy skin", "Embossed text", "Measure", "Assemble", "Brim Ears"]
        XCTAssertEqual(inToolbarOrder(app, main + ["Assembly View"]), main + ["Assembly View"], "The main toolbar in Orca's order")
        XCTAssertEqual(inToolbarOrder(app, gizmos), gizmos, "The gizmos in Orca's order")
        XCTAssertGreaterThan(app.buttons["Select several"].frame.minX, app.buttons["Expand sidebar"].frame.maxX, "The toolbar starts after the sidebar's button")
        for disabled in ["Remove instance", "Split to objects", "Split to parts", "Mesh boolean", "Assemble", "Assembly View"] {
            XCTAssertFalse(app.buttons[disabled].isEnabled, "\(disabled) cannot be used on a single cube")
        }
        let row = app.scrollViews.containing(.button, identifier: "Add model").firstMatch
        if app.windows.firstMatch.frame.width < 600 {
            XCTAssertGreaterThan(app.buttons["Assembly View"].frame.maxX, row.frame.maxX, "A phone's toolbar scrolls")
        }
        snapshot("38-1-toolbar")

        // The Z ring's grabber turns the cube about Z.
        tool(app, "Rotate")
        Thread.sleep(forTimeInterval: 1)
        let screen = PlateScreen.capture(app)
        snapshot("38-2-rotate-gizmo")
        let grabber = try XCTUnwrap(screen.find(.z), "The Z ring's grabber is drawn")
        drag(app, from: grabber.center, by: CGVector(dx: 0, dy: 30))
        Thread.sleep(forTimeInterval: 1.5)
        // The window shows the turn as Orca's extract_euler_angles() does: Eigen's
        // eulerAngles(2, 1, 0) keeps the angle about Z in [0, 180], so a turn the
        // other way reads 180, 180 and 180° less.
        let turned = values(positionFields(app, "Rotate (absolute)"))
        let turnedSize = objectSize(app)
        attach("38-ring", "rotation \(turned), size \(turnedSize)")
        XCTAssertNotEqual(turned[2], 0, "The Z ring turned the cube")
        XCTAssertGreaterThan(turnedSize[0], 20.5, "The turned cube is wider")
        XCTAssertEqual(turnedSize[0], turnedSize[1], accuracy: 0.02, "A turn about Z alone")
        XCTAssertEqual(turnedSize[2], 20, accuracy: 0.01, "A turn about Z alone")
        XCTAssertTrue(app.buttons["Reset current rotation to real zeros."].exists, "The reset to no rotation")
        snapshot("38-3-ring-turned")
        app.buttons["Reset current rotation to real zeros."].tap()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(objectSize(app), [20, 20, 20], "No rotation again")

        // The window adds 30° about X.
        type(positionFields(app, "Rotate (relative)")[0], "30")
        XCTAssertEqual(values(positionFields(app, "Rotate (absolute)")), [30, 0, 0], "The rotation shows the 30° added")
        XCTAssertEqual(values(positionFields(app, "Rotate (relative)")), [0, 0, 0], "The relative rotation shows zero again")
        let tilted = objectSize(app)
        XCTAssertEqual(tilted[0], 20, accuracy: 0.01)
        XCTAssertEqual(tilted[1], 27.32, accuracy: 0.01)
        XCTAssertEqual(tilted[2], 27.32, accuracy: 0.01)
        XCTAssertTrue(app.buttons["Reset current rotation to the value when open the rotation tool."].exists, "The reset to the rotation the tool opened with")
        XCTAssertTrue(app.buttons["Reset current rotation to real zeros."].exists, "The reset to no rotation")
        snapshot("38-4-rotated-30")
        app.buttons["Reset current rotation to real zeros."].tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Done"].tap()

        // The scale window's 150 % with the proportions kept.
        tool(app, "Scale")
        XCTAssertFalse(app.buttons["Reset scale"].exists, "Nothing to reset at 100 %")
        type(positionFields(app, "Scale")[0], "150")
        XCTAssertEqual(values(positionFields(app, "Scale")), [150, 150, 150], "The proportions are kept")
        XCTAssertEqual(values(positionFields(app, "Size")), [30, 30, 30])
        XCTAssertEqual(objectSize(app), [30, 30, 30])
        XCTAssertTrue(app.buttons["Reset scale"].exists, "The scale's reset")
        snapshot("38-5-scaled")
        app.buttons["Reset scale"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(objectSize(app), [20, 20, 20], "The reset scale")
        app.buttons["Done"].tap()

        // Lay on face: a tilted cube lies on the face touched.
        tilt(app, 30)
        tool(app, "Lay on face")
        Thread.sleep(forTimeInterval: 1.5)
        snapshot("38-6-faces")
        let faces = try XCTUnwrap(PlateScreen.capture(app).find(.object), "The tilted cube is drawn")
        canvasPoint(app, faces.center).tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(objectSize(app), [20, 20, 20], "The cube lies flat on the face touched")
        snapshot("38-7-laid-on-face")
        tool(app, "Lay on face")

        // Auto-orient lays a tilted cube on a face.
        tilt(app, 30)
        tool(app, "Auto orient all/selected objects")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertEqual(objectSize(app), [20, 20, 20], "Auto-orient lays the cube on a face")
        snapshot("38-8-auto-oriented")

        // A cube turned 45° about Z is sliced at the bed's centre, its diagonal across.
        tool(app, "Rotate")
        type(positionFields(app, "Rotate (relative)")[2], "45")
        app.buttons["Done"].tap()
        XCTAssertEqual(slice(app), "1–100")
        let printed = try XCTUnwrap(PlateGcode.latest()).extrusionBounds(fromLayer: 2)
        attach("38-gcode-45", "\(printed)")
        XCTAssertEqual(printed.midX, 125, accuracy: 0.5)
        XCTAssertEqual(printed.midY, 125, accuracy: 0.5)
        XCTAssertEqual(printed.width, 27.7, accuracy: 0.5, "The diagonal of the outer wall")
        snapshot("38-9-sliced-45")

        // A cube on its edge. The Klipper printer's process (Arachne walls) still
        // prints the 0.2 mm strip of its first layer, where Android's K2 Plus
        // found nothing to print there; on a corner the first layer is empty
        // with any process, and Orca says so.
        showPrepare(app)
        tool(app, "Rotate")
        app.buttons["Reset current rotation to real zeros."].tap()
        Thread.sleep(forTimeInterval: 1.5)
        type(positionFields(app, "Rotate (relative)")[0], "45")
        app.buttons["Done"].tap()
        XCTAssertEqual(slice(app), "1–141", "The cube on its edge, 28.28 mm tall")
        let warning = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'It seems object'")).firstMatch
        attach("38-edge", warning.exists ? warning.label : "no warning")
        snapshot("38-10-on-edge")
        showPrepare(app)
        tool(app, "Rotate")
        type(positionFields(app, "Rotate (relative)")[1], "35.26")
        app.buttons["Done"].tap()
        let button = app.buttons["Slice plate"]
        wait(until: "isEnabled == true", button, 30)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let empty = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'empty first layer'")).firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 120), "Orca's message of the empty first layer")
        attach("38-corner", empty.label)
        snapshot("38-11-on-corner")
    }

    /// Row 39: the Arrange window as Orca's (spacing, rotation, several
    /// materials, alignment to Y, Arrange and Reset) puts a cube off the
    /// centre back in the centre. A long press on the cube opens its menu with
    /// Auto Drop checked; with it off a cube lifted to Z 40 stays up after the
    /// engine's answer, turned on again it drops to Z 10, and on, a cube lifted
    /// to 40 drops to 10.
    @MainActor
    func testArrangeAndAutoDrop() throws {
        let app = launchPrepare()
        addTestCube(app)
        tool(app, "Move")
        type(positionFields(app, "Position")[1], "182.81")
        XCTAssertEqual(values(positionFields(app, "Position")), [125, 182.81, 10])
        app.buttons["Done"].tap()

        // Orca's window of the arrangement.
        tool(app, "Arrange all objects")
        for text in ["Spacing", "0 means auto spacing.", "Auto rotate for arrangement", "Allow multiple materials on same plate", "Align to Y axis"] {
            XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5), "The Arrange window has \(text)")
        }
        XCTAssertTrue(app.buttons["Reset"].exists)
        snapshot("39-1-arrange-window")
        app.buttons["Arrange"].tap()
        Thread.sleep(forTimeInterval: 3)
        snapshot("39-2-arranged")
        if app.staticTexts["Spacing"].exists { tool(app, "Arrange all objects") }
        selectOnly(app)
        tool(app, "Move")
        XCTAssertEqual(values(positionFields(app, "Position")), [125, 125, 10], "Arrange puts the cube in the bed's centre")
        app.buttons["Done"].tap()

        // The cube's menu: Auto Drop, checked.
        let autoDrop = openObjectMenu(app, "Auto Drop")
        snapshot("39-3-menu")
        attach("39-auto-drop", autoDrop.debugDescription)
        XCTAssertTrue(autoDrop.isSelected || (autoDrop.value as? String) == "1", "Auto Drop is checked")
        autoDrop.tap()
        Thread.sleep(forTimeInterval: 1)

        // Off: a cube lifted to 40 stays up after the engine's answer.
        selectOnly(app)
        tool(app, "Move")
        type(positionFields(app, "Position")[2], "40")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(values(positionFields(app, "Position"))[2], 40, "Without Auto Drop the cube stays up")
        snapshot("39-4-lifted")
        app.buttons["Done"].tap()

        // On again: the cube drops to the bed.
        let again = openObjectMenu(app, "Auto Drop")
        XCTAssertFalse(again.isSelected || (again.value as? String) == "1", "Auto Drop is unchecked")
        again.tap()
        Thread.sleep(forTimeInterval: 2)
        selectOnly(app)
        tool(app, "Move")
        XCTAssertEqual(values(positionFields(app, "Position"))[2], 10, "Auto Drop drops the cube on the bed")

        // On: a cube lifted to 40 drops to 10.
        type(positionFields(app, "Position")[2], "40")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(values(positionFields(app, "Position"))[2], 10, "With Auto Drop the lifted cube drops")
        snapshot("39-5-dropped")
        app.buttons["Done"].tap()
    }

    /// Row 42: the plate is a list of objects. Three cubes: the first in the
    /// centre, the next ones beside it in the nearest empty cells, each added
    /// one selected with its name. The three slice together; a long press
    /// offers Delete and Auto Drop, and a deleted cube leaves the plate;
    /// Arrange sets two cubes apart around the centre, and the selected one
    /// auto-orients without an error.
    @MainActor
    func testSeveralObjectsOnThePlate() throws {
        let app = launchPrepare()
        var positions: [[Double]] = []
        for index in 0..<3 {
            tool(app, "Add a 20 mm test cube")
            XCTAssertTrue(app.staticTexts["Object name: Test cube 20 mm"].waitForExistence(timeout: 30), "The added cube is selected, with its name")
            Thread.sleep(forTimeInterval: 1)
            snapshot("42-\(index + 1)-cube-\(index + 1)")
            tool(app, "Move")
            positions.append(values(positionFields(app, "Position")))
            app.buttons["Done"].tap()
        }
        attach("42-positions", "\(positions)")
        XCTAssertEqual(positions[0], [125, 125, 10], "The first cube in the centre")
        for (first, second) in [(0, 1), (0, 2), (1, 2)] {
            let distance = hypot(positions[first][0] - positions[second][0], positions[first][1] - positions[second][1])
            XCTAssertGreaterThanOrEqual(distance, 20, "The cubes do not overlap")
        }
        for index in [1, 2] {
            XCTAssertLessThan(hypot(positions[index][0] - 125, positions[index][1] - 125), 50, "The next cubes stand beside the first")
            XCTAssertEqual(positions[index][2], 10)
        }
        XCTAssertEqual(objectRows(app, "Test cube 20 mm"), 3, "Three objects in the object list")
        XCTAssertEqual(selectAll(app), 3, "Three objects on the plate")

        // The three slice together.
        XCTAssertEqual(slice(app), "1–100")
        let printed = try XCTUnwrap(PlateGcode.latest()).extrusionBounds(fromLayer: 2)
        attach("42-gcode", "\(printed)")
        let xs = positions.map { $0[0] }, ys = positions.map { $0[1] }
        XCTAssertEqual(printed.minX, xs.min()! - 9.8, accuracy: 0.5, "The G-code prints every cube")
        XCTAssertEqual(printed.maxX, xs.max()! + 9.8, accuracy: 0.5)
        XCTAssertEqual(printed.minY, ys.min()! - 9.8, accuracy: 0.5)
        XCTAssertEqual(printed.maxY, ys.max()! + 9.8, accuracy: 0.5)
        snapshot("42-4-sliced")
        showPrepare(app)

        // A long press on one cube: Delete and Auto Drop; the deleted cube leaves the plate.
        // A touch on empty space keeps the selection Select All made (the
        // controller's select(null) sees no single selection to clear, in Kotlin
        // too): the object list's row selects one cube alone, and a long press
        // on a cube opens the menu of that one.
        selectRow(app, "Test cube 20 mm", 2)
        openObjectMenu(app, "Auto Drop")
        snapshot("42-5-menu")
        menuItem(app, "Delete").tap()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(objectRows(app, "Test cube 20 mm"), 2, "The deleted cube left the plate")
        snapshot("42-6-deleted")

        // Arrange sets the two apart around the centre.
        tool(app, "Arrange all objects")
        app.buttons["Arrange"].tap()
        Thread.sleep(forTimeInterval: 3)
        if app.staticTexts["Spacing"].exists { tool(app, "Arrange all objects") }
        snapshot("42-7-arranged")
        var arranged: [[Double]] = []
        let cubes = PlateScreen.capture(app).all(.object, minimum: 100)
        XCTAssertEqual(cubes.count, 2, "Two cubes drawn: \(cubes)")
        for cube in cubes {
            canvasPoint(app, cube.center).tap()
            XCTAssertTrue(app.staticTexts["Object name: Test cube 20 mm"].waitForExistence(timeout: 10))
            tool(app, "Move")
            arranged.append(values(positionFields(app, "Position")))
            app.buttons["Done"].tap()
        }
        attach("42-arranged", "\(arranged)")
        XCTAssertEqual((arranged[0][0] + arranged[1][0]) / 2, 125, accuracy: 1, "Around the centre")
        XCTAssertEqual((arranged[0][1] + arranged[1][1]) / 2, 125, accuracy: 1, "Around the centre")
        XCTAssertGreaterThanOrEqual(hypot(arranged[0][0] - arranged[1][0], arranged[0][1] - arranged[1][1]), 20)

        // The selected cube auto-orients without an error.
        tool(app, "Auto orient all/selected objects")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(app.staticTexts["Error:"].exists, "No error")
        XCTAssertEqual(objectSize(app), [20, 20, 20])
        snapshot("42-8-oriented")
    }

    /// Row 46, its part of stage M2: the engine starts with the process, and the
    /// 3D view draws the bed of the last run (PlateCache) while the engine loads
    /// the profiles; the engine's plate replaces it and the tools are enabled.
    /// The times from the launch to the bed and to the tools are attached
    /// (-OrcinusTrace logs the plate's readiness with the engine's own times).
    @MainActor
    func testTheStartShowsTheCachedPlateUntilTheEngineIsReady() throws {
        // A set-up app, whose last run left the plate's cache.
        let app = launchPrepare()
        app.terminate()

        app.launchArguments = ["-OrcinusTab", "prepare", "-OrcinusTrace"]
        let started = Date()
        app.launch()
        let launched = Date().timeIntervalSince(started)
        let cube = app.buttons["Add a 20 mm test cube"]
        var bedShown: TimeInterval?
        var toolsReady: TimeInterval?
        var toolsAtBed: Bool?
        while Date().timeIntervalSince(started) < 90 && (bedShown == nil || toolsReady == nil) {
            if bedShown == nil, let bed = PlateScreen.capture(app).find(.bed), bed.bounds.width > app.windows.firstMatch.frame.width * 0.4 {
                bedShown = Date().timeIntervalSince(started)
                toolsAtBed = cube.exists && cube.isEnabled
                snapshot("46-1-bed")
            }
            if toolsReady == nil, cube.exists, cube.isEnabled {
                toolsReady = Date().timeIntervalSince(started)
            }
        }
        attach("46-start", "launch() returned after \(launched) s, bed drawn after \(bedShown ?? -1) s, tools enabled after \(toolsReady ?? -1) s, tools enabled as the bed showed: \(toolsAtBed ?? false)")
        XCTAssertNotNil(bedShown, "The bed is drawn")
        XCTAssertNotNil(toolsReady, "The plate's tools are enabled")
        XCTAssertLessThan(toolsReady ?? .infinity, 30, "The plate is ready within 30 s")
        app.declineRestore()
        snapshot("46-2-ready")
    }

    /// Row 58: Save G-code beside the slice's legend opens the system's "Save as"
    /// with the name the slicer gave the file; closed without saving, it
    /// leaves the app as it was; Save copies the G-code into the document
    /// chosen, and Orca's "Exported successfully" names it. (Android could
    /// not drive the system's dialog; here the file is read where it went.)
    @MainActor
    func testSaveGcodeCopiesTheSliceIntoTheChosenDocument() throws {
        let app = launchPrepare()
        let local = try XCTUnwrap(PlateAppFiles.onMyDevice(), "The Files app's local storage")
        for old in (try? FileManager.default.contentsOfDirectory(atPath: local.path)) ?? [] where old.hasPrefix("calibration-cube-20mm") {
            try? FileManager.default.removeItem(at: local.appendingPathComponent(old))
        }
        addTestCube(app)
        XCTAssertEqual(slice(app), "1–100")
        let gcode = try XCTUnwrap(PlateGcode.latest())

        // The system's "Save as", offering the slicer's name; swiped away, nothing is written.
        let save = app.buttons["Save G-code"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let name = app.textFields["DOCPicker.filenameTextField"]
        XCTAssertTrue(name.waitForExistence(timeout: 15), "The system's Save as opens")
        let offered = name.value as? String ?? ""
        attach("58-offered", offered)
        XCTAssertTrue(offered.hasPrefix("calibration-cube-20mm_0.2mm_PLA_Generic Klipper Printer_"), "The slicer's name for the file: \(offered)")
        snapshot("58-1-save-as")
        let window = app.windows.firstMatch.frame
        canvasPoint(app, CGPoint(x: window.midX, y: window.minY + 110))
            .press(forDuration: 0.05, thenDragTo: canvasPoint(app, CGPoint(x: window.midX, y: window.maxY - 40)), withVelocity: 1500, thenHoldForDuration: 0)
        XCTAssertTrue(name.waitForNonExistence(timeout: 10), "The dialog closes without saving")
        XCTAssertTrue(app.buttons["Preview"].isSelected, "Back on the preview")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Exported successfully'")).firstMatch.exists)
        snapshot("58-2-closed")

        // Save: the G-code in the chosen document, and Orca's notification.
        save.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        app.buttons["Save"].tap()
        let exported = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Exported successfully'")).firstMatch
        XCTAssertTrue(exported.waitForExistence(timeout: 20), "Orca's notification of the export")
        attach("58-exported", exported.label)
        snapshot("58-3-saved")
        let saved = try XCTUnwrap(
            ((try? FileManager.default.contentsOfDirectory(atPath: local.path)) ?? []).first { $0.hasPrefix(offered) && $0.hasSuffix(".gcode") },
            "The document is in On My iPhone"
        )
        XCTAssertTrue(app.staticTexts[saved].exists, "The notification names the file")
        let written = try Data(contentsOf: local.appendingPathComponent(saved))
        XCTAssertEqual(written, try Data(contentsOf: gcode.url), "The document holds the slice's G-code")
        try? FileManager.default.removeItem(at: local.appendingPathComponent(saved))
    }

    /// Row 94: Share beside Save G-code hands the slice's G-code, under the name
    /// the slicer gave it, to the system's share sheet; the File menu's Share
    /// project hands the project as "Untitled.3mf", and the project keeps its
    /// name and its unsaved mark.
    @MainActor
    func testShareTheGcodeAndTheProject() throws {
        let app = launchPrepare()
        addTestCube(app)
        XCTAssertEqual(slice(app), "1–100")
        app.buttons["Share"].tap()
        let caption = app.otherElements["LP.CaptionBar.TopCaption"]
        XCTAssertTrue(caption.waitForExistence(timeout: 15), "The share sheet opens")
        attach("94-gcode", "\(caption.label), \(app.otherElements["LP.CaptionBar.BottomCaption"].label)")
        XCTAssertTrue(caption.label.hasPrefix("calibration-cube-20mm_0.2mm_PLA_Generic Klipper Printer_"), "The slicer's name: \(caption.label)")
        snapshot("94-1-share-gcode")
        let shared = PlateAppFiles.container()?.appendingPathComponent("Library/Caches/orca-app/shared")
        let gcodeCopy = ((try? FileManager.default.subpathsOfDirectory(atPath: shared?.path ?? "")) ?? []).filter { $0.hasSuffix(".gcode") }
        attach("94-cache", "\(gcodeCopy)")
        XCTAssertEqual(gcodeCopy.count, 1, "The copy shared, in the app's cache")
        dismissShareSheet(app)

        // The File menu's Share project.
        showPrepare(app)
        openSidebar(app)
        XCTAssertTrue(app.staticTexts["*Untitled"].exists, "The project is unsaved")
        app.buttons["File"].tap()
        app.buttons["Share project"].tap()
        XCTAssertTrue(caption.waitForExistence(timeout: 20), "The share sheet opens")
        attach("94-project", "\(caption.label), \(app.otherElements["LP.CaptionBar.BottomCaption"].label)")
        XCTAssertEqual(caption.label, "Untitled", "The project under its name")
        snapshot("94-2-share-project")
        let projectCopy = ((try? FileManager.default.subpathsOfDirectory(atPath: shared?.path ?? "")) ?? []).filter { $0.hasSuffix(".3mf") }
        attach("94-cache-project", "\(projectCopy)")
        XCTAssertEqual(projectCopy.map { ($0 as NSString).lastPathComponent }, ["Untitled.3mf"], "The project's copy, alone in the cache")
        dismissShareSheet(app)
        openSidebar(app)
        XCTAssertTrue(app.staticTexts["*Untitled"].waitForExistence(timeout: 5), "Sharing leaves the project unsaved, under its name")
        snapshot("94-3-still-unsaved")
    }

    /// Row 74: a STEP file opens Orca's import window first while "Show options
    /// when importing STEP file" is on: the hint and its Wiki link, the linear
    /// (0.003) and angular (0.50) deflections with their sliders and fields,
    /// splitting compounds, the triangles counted (24 for the two boxes) and
    /// "Don't show again". Cancel loads nothing; a value out of range says so
    /// and takes the last one back; OK with Split writes Orca's keys and loads
    /// the two boxes as one object of two parts; "Don't show again" turns the
    /// window off, and the Preferences' option turns it on.
    @MainActor
    func testTheStepImportWindow() throws {
        let step = Fixtures.path("app/UITests/Fixtures/two-boxes.step")
        var app = launchPrepare(["-OrcinusOpen", step])
        let title = app.navigationBars["Step file import parameters"]
        XCTAssertTrue(title.waitForExistence(timeout: 30), "The STEP file opens the import window first")
        for text in ["Smaller linear and angular deflections result in higher-quality transformations but increase the processing time.",
                     "Linear Deflection", "Angle Deflection", "Split compound and compsolid into multiple objects", "Don't show again"] {
            XCTAssertTrue(app.staticTexts[text].exists, "The window has \(text)")
        }
        XCTAssertTrue(app.buttons["Wiki Guide"].exists || app.staticTexts["Wiki Guide"].exists, "The hint's link")
        XCTAssertEqual(app.sliders.count, 2, "A slider per deflection")
        let fields = app.textFields.allElementsBoundByIndex.filter { $0.frame.minY > title.frame.maxY }
        XCTAssertEqual(fields.map { $0.value as? String ?? "" }, ["0.003", "0.50"], "The deflections of the Preferences")
        let count = app.staticTexts["Number of triangular facets: 24"]
        XCTAssertTrue(count.waitForExistence(timeout: 30), "The engine counts the triangles")
        snapshot("74-1-window")

        // A value out of range: Orca's warning, and the last value back.
        type(fields[0], "0.5")
        let warning = app.alerts.staticTexts["Please input a valid value (0.001 < linear deflection < 0.1)"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5), "Orca's warning of the range")
        snapshot("74-2-out-of-range")
        app.alerts.buttons["OK"].tap()
        XCTAssertEqual(fields[0].value as? String, "0.003", "The last value back")

        // Cancel loads nothing.
        title.buttons["Cancel"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(app.staticTexts["Add a model to the plate"].exists, "Cancel loads nothing")
        snapshot("74-3-cancelled")

        // Split and OK: Orca's keys, and the boxes as one object of two parts.
        app.terminate()
        app = launchPrepare(["-OrcinusOpen", step])
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        XCTAssertTrue(count.waitForExistence(timeout: 30))
        app.staticTexts["Split compound and compsolid into multiple objects"].tap()
        title.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts["Size: 40 x 20 x 25 mm"].waitForExistence(timeout: 60), "One object of both boxes")
        XCTAssertTrue(app.staticTexts["Triangles: 24"].exists)
        let config = PlateAppFiles.appConfig()
        attach("74-config", "linear_defletion \(config["linear_defletion"] ?? "-"), angle_defletion \(config["angle_defletion"] ?? "-"), is_split_compound \(config["is_split_compound"] ?? "-")")
        XCTAssertEqual(config["linear_defletion"] as? String, "0.003", "OK writes the linear deflection as Orca, %.3f")
        XCTAssertEqual(config["angle_defletion"] as? String, "0.50", "OK writes the angle deflection as Orca, %.2f")
        XCTAssertEqual(config["is_split_compound"] as? Bool, true, "OK writes the split")
        let parts = listRows(app, "two-boxes.step")
        attach("74-rows", parts.map { "\($0.label) \($0.frame)" }.joined(separator: "\n"))
        XCTAssertEqual(parts.count, 1, "One object")
        snapshot("74-4-loaded")
        closeSidebar(app)

        // Split off again, and Don't show again: the next STEP file loads at once.
        app.terminate()
        app = launchPrepare(["-OrcinusOpen", step])
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        XCTAssertTrue(count.waitForExistence(timeout: 30))
        app.staticTexts["Split compound and compsolid into multiple objects"].tap()
        app.staticTexts["Don't show again"].tap()
        title.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts["Size: 40 x 20 x 25 mm"].waitForExistence(timeout: 60))
        XCTAssertEqual(PlateAppFiles.appConfig()["enable_step_mesh_setting"] as? Bool, false, "Don't show again turns the window off")
        XCTAssertEqual(PlateAppFiles.appConfig()["is_split_compound"] as? Bool, false)
        app.terminate()
        app = launchPrepare(["-OrcinusOpen", step])
        XCTAssertTrue(app.staticTexts["Size: 40 x 20 x 25 mm"].waitForExistence(timeout: 60), "Without the window the file loads at once")
        XCTAssertFalse(title.exists)
        snapshot("74-5-no-window")

        // The Preferences' option turns the window on again.
        openSidebar(app)
        let preferences = app.buttons["Preferences"]
        let window = app.windows.firstMatch
        for _ in 0..<15 where !preferences.isHittable {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)))
        }
        preferences.tap()
        let option = app.switches["Show options when importing STEP file"]
        for _ in 0..<15 where !(option.exists && option.isHittable) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        }
        XCTAssertTrue(option.exists, "The option is in the Preferences")
        XCTAssertEqual(option.value as? String, "0", "Off")
        option.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(PlateAppFiles.appConfig()["enable_step_mesh_setting"] as? Bool, true, "On again")
        snapshot("74-6-preferences")
    }

    /// Row 89: libslic3r's own messages come in the language of the app, as
    /// GUI_App's translate callback gives Orca's: in Russian, the slice of a
    /// cube on its corner fails with GCode.cpp's L("One object has an empty
    /// first layer…") from Orca's Russian catalogue.
    @MainActor
    func testTheEngineSpeaksTheLanguageOfTheApp() throws {
        // A set-up app with an empty plate, which leaves no backup to ask about.
        launchPrepare().terminate()
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()
        waitForPlate(app, cube: "Добавить тестовый куб 20 мм")
        tool(app, "Добавить тестовый куб 20 мм")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Тестовый куб 20 мм'")).firstMatch.waitForExistence(timeout: 30), "The cube, named in Russian")
        Thread.sleep(forTimeInterval: 1)
        snapshot("89-1-cube")
        tool(app, "Вращение")
        let fields = positionFields(app, "Прибавить угол")
        type(fields[0], "45")
        type(positionFields(app, "Прибавить угол")[1], "35.26")
        app.buttons["Готово"].tap()
        let slice = app.buttons["Нарезать"]
        wait(until: "isEnabled == true", slice, 30)
        slice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Одна модель имеет пустой начальный слой и не может быть напечатана'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 120), "The engine's message in Russian")
        attach("89-message", message.label)
        snapshot("89-2-message")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'empty first layer'")).firstMatch.exists, "Not in English")
    }

    // MARK: - The plate's own helpers

    /// The tools of `names` as the toolbar shows them: along its row, or down
    /// the column of a tablet's gizmos.
    @MainActor
    private func inToolbarOrder(_ app: XCUIApplication, _ names: [String]) -> [String] {
        let frames = names.map { app.buttons[$0].frame }
        let column = Set(frames.map { Int($0.minX) }).count == 1
        return zip(names, frames).sorted { column ? $0.1.minY < $1.1.minY : $0.1.minX < $1.1.minX }.map(\.0)
    }

    /// A rotation of `degrees` about X added in the rotation window, which closes after.
    @MainActor
    private func tilt(_ app: XCUIApplication, _ degrees: Int) {
        tool(app, "Rotate")
        type(positionFields(app, "Rotate (relative)")[0], "\(degrees)")
        app.buttons["Done"].tap()
        Thread.sleep(forTimeInterval: 1)
    }
}

/// What the scenarios of the plate and of projects share: the app on the
/// Prepare tab with the plate ready, the canvas's points and colours, the
/// gizmo windows' fields, the slice and its G-code, and the app's own files.
class PlateScenarioCase: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    /// The app on the Prepare tab once the engine has described the plate and its tools are enabled.
    @MainActor
    func launchPrepare(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"] + arguments
        app.launch()
        app.ready()
        waitForPlate(app)
        return app
    }

    /// The tools are enabled once the engine has described the plate; `cube` is
    /// the test cube's button in the app's language.
    @MainActor
    func waitForPlate(_ app: XCUIApplication, _ timeout: TimeInterval = 90, cube label: String = "Add a 20 mm test cube") {
        let cube = app.buttons[label]
        XCTAssertTrue(cube.waitForExistence(timeout: 30), "The Prepare tab shows its toolbar")
        wait(until: "isEnabled == true", cube, timeout)
        // The 3D view draws the plate's first frames.
        Thread.sleep(forTimeInterval: 1)
    }

    /// The toolbar's 20 mm test cube, which the plate selects as it adds it.
    @MainActor
    func addTestCube(_ app: XCUIApplication) {
        tool(app, "Add a 20 mm test cube")
        XCTAssertTrue(app.staticTexts["Size: 20 x 20 x 20 mm"].waitForExistence(timeout: 30), "The cube is added and selected")
        // The 3D view draws the selection a frame later.
        Thread.sleep(forTimeInterval: 1)
    }

    /// A button of the canvas's toolbar, scrolled to where the phone's row has
    /// it. A touch where the button is: XCUITest finds the 3D view's own
    /// accessibility element over the toolbar.
    @MainActor
    func tool(_ app: XCUIApplication, _ name: String) {
        let button = app.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "The toolbar has \(name)")
        // The phone's row, which scrolls; a tablet's gizmos stand in a column of their own.
        let row = app.scrollViews.containing(.button, identifier: name).firstMatch
        if row.exists {
            for _ in 0..<8 where !row.frame.insetBy(dx: 8, dy: 0).contains(CGPoint(x: button.frame.midX, y: button.frame.midY)) {
                let left = button.frame.midX < row.frame.midX
                let from = row.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.25 : 0.75, dy: 0.5))
                let to = row.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.75 : 0.25, dy: 0.5))
                from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
                // The row decelerates; the button's frame is read once it stands.
                Thread.sleep(forTimeInterval: 0.6)
            }
            XCTAssertTrue(row.frame.insetBy(dx: 8, dy: 0).contains(CGPoint(x: button.frame.midX, y: button.frame.midY)), "\(name) is in view")
        }
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// A point of the window, in points from its top left corner.
    @MainActor
    func canvasPoint(_ app: XCUIApplication, _ point: CGPoint) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y))
    }

    /// A finger put down at `point` and moved by `offset` at once, before it can be a long press.
    @MainActor
    func drag(_ app: XCUIApplication, from point: CGPoint, by offset: CGVector) {
        canvasPoint(app, point).press(
            forDuration: 0.05,
            thenDragTo: canvasPoint(app, CGPoint(x: point.x + offset.dx, y: point.y + offset.dy)),
            withVelocity: 300,
            thenHoldForDuration: 0.3
        )
    }

    /// A point of the bed far from `object`: a fifth into the bed from the side away from it.
    func emptyBedPoint(_ bed: PlateScreen.Found, away object: CGRect) -> CGPoint {
        let left = object.midX > bed.bounds.midX
        return CGPoint(x: left ? bed.bounds.minX + bed.bounds.width * 0.2 : bed.bounds.maxX - bed.bounds.width * 0.2, y: bed.bounds.midY)
    }

    /// The selected object's size, as its information shows it ("Size: 20 x 20 x 20 mm").
    @MainActor
    func objectSize(_ app: XCUIApplication) -> [Double] {
        let size = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Size: '")).firstMatch
        XCTAssertTrue(size.waitForExistence(timeout: 10), "The selected object's information")
        let words = size.label.dropFirst("Size: ".count).split(separator: " ")
        return words.compactMap { Double($0) }
    }

    /// A long press on the object drawn at `point` (the largest one drawn when nil), whose menu has `item`.
    @MainActor
    @discardableResult
    func openObjectMenu(_ app: XCUIApplication, _ item: String, at point: CGPoint? = nil) -> XCUIElement {
        let object = point ?? PlateScreen.capture(app).find(.object)?.center
        XCTAssertNotNil(object, "An object is drawn")
        canvasPoint(app, object ?? .zero).press(forDuration: 1)
        return menuItem(app, item)
    }

    /// An item of the open menu, scrolled to: UIKit makes the cells of a long menu as they show.
    @MainActor
    func menuItem(_ app: XCUIApplication, _ item: String) -> XCUIElement {
        let menu = app.collectionViews.firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "A menu opens")
        let button = menu.buttons[item]
        for _ in 0..<8 where !(button.exists && button.isHittable) {
            menu.swipeUp(velocity: .slow)
        }
        for _ in 0..<8 where !(button.exists && button.isHittable) {
            menu.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(button.exists && button.isHittable, "The menu has \(item)")
        return button
    }

    /// A touch on the bed away from the objects, which deselects them.
    @MainActor
    func deselect(_ app: XCUIApplication) {
        let screen = PlateScreen.capture(app)
        let objects = screen.all(.object, minimum: 30).reduce(CGRect.null) { $0.union($1.bounds) }
        guard let bed = screen.find(.bed) else { return XCTFail("The bed is drawn") }
        let point = emptyBedPoint(bed, away: objects.isNull ? .zero : objects)
        canvasPoint(app, point).tap()
        let selection = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: ' OR label BEGINSWITH 'Number of currently selected objects: '")).firstMatch
        if !selection.waitForNonExistence(timeout: 10) {
            snapshot("deselect-failed")
            attach("deselect-failed", "tap \(point), bed \(bed), objects \(objects)")
            XCTFail("A touch on empty space deselects")
        }
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// The plate's menu, which a long press on the bed away from the objects opens, with `item`.
    @MainActor
    @discardableResult
    func openPlateMenu(_ app: XCUIApplication, _ item: String) -> XCUIElement {
        let screen = PlateScreen.capture(app)
        let objects = screen.all(.object, minimum: 30).reduce(CGRect.null) { $0.union($1.bounds) }
        let bed = screen.find(.bed)
        XCTAssertNotNil(bed, "The bed is drawn")
        let point = bed.map { emptyBedPoint($0, away: objects.isNull ? .zero : objects) } ?? .zero
        canvasPoint(app, point).press(forDuration: 1)
        return menuItem(app, item)
    }

    /// Select All of the plate's menu: the number of objects the selection's information counts.
    @MainActor
    func selectAll(_ app: XCUIApplication) -> Int {
        openPlateMenu(app, "Select All").tap()
        let count = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Number of currently selected objects: '")).firstMatch
        let single = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: '")).firstMatch
        _ = count.waitForExistence(timeout: 5)
        if count.exists { return Int(count.label.split(separator: " ").last ?? "") ?? -1 }
        return single.exists ? 1 : 0
    }

    /// The sidebar, shown: the docked one, or the drawer of a narrow window.
    @MainActor
    func openSidebar(_ app: XCUIApplication) {
        let expand = app.buttons["Expand sidebar"]
        if expand.exists {
            expand.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.staticTexts["Printer"].waitForExistence(timeout: 10), "The sidebar shows")
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// The drawer closed; a docked sidebar stays.
    @MainActor
    func closeSidebar(_ app: XCUIApplication) {
        if app.windows.firstMatch.frame.width < 840, app.buttons["Collapse sidebar"].exists {
            app.buttons["Collapse sidebar"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    /// The rows of the sidebar's object list named `name`, in the Objects mode; the sidebar stays open.
    @MainActor
    func listRows(_ app: XCUIApplication, _ name: String) -> [XCUIElement] {
        openSidebar(app)
        let objects = app.buttons["Objects"]
        XCTAssertTrue(objects.waitForExistence(timeout: 5), "The sidebar's Objects mode")
        let window = app.windows.firstMatch
        for _ in 0..<10 where !objects.isHittable {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4)))
        }
        if !objects.isSelected { objects.tap() }
        Thread.sleep(forTimeInterval: 0.5)
        // The list's title, under the mode switch's "Objects".
        let top = app.staticTexts.matching(identifier: "Objects").allElementsBoundByIndex.map(\.frame.maxY).max() ?? 0
        return app.buttons.matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex
            .filter { $0.frame.minY > top }
            .sorted { $0.frame.minY < $1.frame.minY }
    }

    /// How many rows of the object list are named `name`.
    @MainActor
    func objectRows(_ app: XCUIApplication, _ name: String) -> Int {
        let count = listRows(app, name).count
        closeSidebar(app)
        return count
    }

    /// The object list's row `index` of those named `name`, touched: its object alone is selected.
    @MainActor
    func selectRow(_ app: XCUIApplication, _ name: String, _ index: Int) {
        let rows = listRows(app, name)
        XCTAssertGreaterThan(rows.count, index, "The object list has the row")
        rows[index].tap()
        Thread.sleep(forTimeInterval: 0.5)
        closeSidebar(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: '")).firstMatch.waitForExistence(timeout: 10), "The row selects its object alone")
    }

    /// The system's share sheet, closed by a touch outside it.
    @MainActor
    func dismissShareSheet(_ app: XCUIApplication) {
        let region = app.otherElements["PopoverDismissRegion"]
        if region.exists {
            region.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        } else {
            app.otherElements["LP.CaptionBar.TopCaption"].swipeDown()
        }
        XCTAssertTrue(app.otherElements["LP.CaptionBar.TopCaption"].waitForNonExistence(timeout: 10), "The share sheet closes")
    }

    /// The one object drawn, selected by a touch.
    @MainActor
    func selectOnly(_ app: XCUIApplication) {
        let object = PlateScreen.capture(app).find(.object)
        XCTAssertNotNil(object, "An object is drawn")
        canvasPoint(app, object?.center ?? .zero).tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: '")).firstMatch.waitForExistence(timeout: 10), "The object is selected")
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// The three fields of a gizmo window's row, by the caption before them, from X to Z.
    @MainActor
    func positionFields(_ app: XCUIApplication, _ caption: String) -> [XCUIElement] {
        let label = app.staticTexts[caption]
        XCTAssertTrue(label.waitForExistence(timeout: 10), "The gizmo's window has \(caption)")
        let row = label.frame.midY
        let fields = app.textFields.allElementsBoundByIndex
            .filter { abs($0.frame.midY - row) < 14 && $0.frame.minX > label.frame.minX }
            .sorted { $0.frame.minX < $1.frame.minX }
        XCTAssertEqual(fields.count, 3, "The row \(caption) has a field per axis")
        return fields
    }

    func values(_ fields: [XCUIElement]) -> [Double] {
        fields.map { Double(($0.value as? String ?? "").replacingOccurrences(of: ",", with: ".")) ?? .nan }
    }

    /// What `text` makes of a field: its text replaced, and the keyboard's Done.
    @MainActor
    func type(_ field: XCUIElement, _ text: String) {
        field.tap()
        let old = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2))
        field.typeText(text + "\n")
        // The engine places the object and the window shows where it stands.
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// Slice plate, and the preview it opens: the layer slider's value once the slice is shown.
    @MainActor
    func slice(_ app: XCUIApplication, timeout: TimeInterval = 180) -> String? {
        let button = app.buttons["Slice plate"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        wait(until: "isEnabled == true", button, 60)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        wait(until: "isSelected == true", app.buttons["Preview"], 30, "The slice shows the preview")
        let slider = app.descendants(matching: .any)["Layer slider"]
        XCTAssertTrue(slider.waitForExistence(timeout: timeout), "The plate is sliced")
        // The toolpaths' load and the legend.
        Thread.sleep(forTimeInterval: 2)
        return slider.value as? String
    }

    /// The Prepare tab.
    @MainActor
    func showPrepare(_ app: XCUIApplication) {
        app.buttons["Prepare"].tap()
        wait(until: "isSelected == true", app.buttons["Prepare"], 10)
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    func wait(until predicate: String, _ element: XCUIElement, _ timeout: TimeInterval, _ message: String = "") {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, message.isEmpty ? "\(element) \(predicate)" : message)
    }

    @MainActor
    func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func attach(_ name: String, _ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// The colours of a screenshot of the app's window, which tell where the 3D
/// view draws the bed, the objects and the gizmos' grabbers.
struct PlateScreen {
    /// What a pixel shows, by its colour.
    enum Hue: CustomStringConvertible {
        /// A filament's colour: the objects of the Klipper printer's PLA, #009688 shaded.
        case object
        /// The bed's dark grey and its grid's lighter lines.
        case bed
        /// The corners of a selected object's box, and other white lines.
        case white
        /// The gizmos' axes, ColorRGBA::X(), Y() and Z(): red, green and blue.
        case x, y, z

        var description: String {
            switch self {
            case .object: "object"
            case .bed: "bed"
            case .white: "white"
            case .x: "x"
            case .y: "y"
            case .z: "z"
            }
        }

        func matches(_ hue: Double, _ saturation: Double, _ value: Double) -> Bool {
            switch self {
            // The shaded faces of the PLA's #009688, selected or not; the logo
            // on the bed, the Slice button and the tab bar are the colour itself.
            case .object: hue > 160 && hue < 190 && saturation > 0.3 && saturation < 0.85 && value > 0.2
            case .bed: saturation < 0.12 && value > 0.2 && value < 0.62
            case .white: saturation < 0.05 && value > 0.97
            case .x: (hue > 335 || hue < 10) && saturation > 0.55 && value > 0.45
            case .y: hue > 80 && hue < 110 && saturation > 0.55 && value > 0.35
            case .z: hue > 200 && hue < 220 && saturation > 0.55 && value > 0.45
            }
        }
    }

    /// The pixels found: their bounds and centre in points, and how many points.
    struct Found: CustomStringConvertible {
        var bounds: CGRect
        var center: CGPoint
        var count: Int

        var description: String { "bounds \(bounds), center \(center), count \(count)" }
    }

    private let pixels: [UInt8]
    private let width: Int
    private let height: Int
    /// Pixels per point.
    private let scale: CGFloat
    /// Where the 3D view lies, in points: the window under the tab bar.
    let canvas: CGRect

    @MainActor
    static func capture(_ app: XCUIApplication) -> PlateScreen {
        let image = XCUIScreen.main.screenshot().image
        let canvasElement = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH '3D view of the plate'")).firstMatch
        return PlateScreen(image, window: app.windows.firstMatch.frame, canvas: canvasElement.exists ? canvasElement.frame : app.windows.firstMatch.frame)
    }

    init(_ image: UIImage, window: CGRect, canvas: CGRect) {
        let cgImage = image.cgImage!
        width = cgImage.width
        height = cgImage.height
        scale = CGFloat(width) / window.width
        self.canvas = canvas
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        pixels = bytes
    }

    /// The largest patch of `hue` in `area` (points; the canvas when nil),
    /// point by point: scattered pixels of the colour, such as the edges of
    /// the logo's letters, do not count.
    func find(_ hue: Hue, in area: CGRect? = nil) -> Found? {
        all(hue, in: area).first
    }

    /// The patches of `hue` in `area`, the largest first; patches of fewer than `minimum` points are left out.
    func all(_ hue: Hue, in area: CGRect? = nil, minimum: Int = 12) -> [Found] {
        let (marked, area, columns, rows) = mark(hue, area)
        guard columns > 0, rows > 0 else { return [] }
        // The patches, each point joined to its neighbours, diagonal ones too.
        var seen = [Bool](repeating: false, count: columns * rows)
        var patches: [Found] = []
        for start in marked.indices where marked[start] && !seen[start] {
            var stack = [start]
            seen[start] = true
            var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
            var sumX = 0, sumY = 0, count = 0
            while let index = stack.popLast() {
                let column = index % columns, row = index / columns
                minX = min(minX, column)
                maxX = max(maxX, column)
                minY = min(minY, row)
                maxY = max(maxY, row)
                sumX += column
                sumY += row
                count += 1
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
            patches.append(
                Found(
                    bounds: CGRect(x: area.minX + CGFloat(minX), y: area.minY + CGFloat(minY), width: CGFloat(maxX - minX + 1), height: CGFloat(maxY - minY + 1)),
                    center: CGPoint(x: area.minX + CGFloat(sumX) / CGFloat(count) + 0.5, y: area.minY + CGFloat(sumY) / CGFloat(count) + 0.5),
                    count: count
                )
            )
        }
        return patches.sorted { $0.count > $1.count }
    }

    /// How many points of `area` show `hue`.
    func count(_ hue: Hue, in area: CGRect) -> Int {
        mark(hue, area).marked.filter { $0 }.count
    }

    /// The mean value (HSV's V, 0–1) of the points of `area` that show `hue`; 0 for none.
    func brightness(of hue: Hue, in area: CGRect) -> Double {
        let area = area.intersection(bounds)
        var sum = 0.0, count = 0
        for y in Int(area.minY)..<Int(area.maxY) {
            for x in Int(area.minX)..<Int(area.maxX) {
                let (h, s, v) = hsv(at: CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5))
                if hue.matches(h, s, v) {
                    sum += v
                    count += 1
                }
            }
        }
        return count == 0 ? 0 : sum / Double(count)
    }

    /// The colour of a point, 0–255.
    func color(at point: CGPoint) -> (red: Int, green: Int, blue: Int) {
        let offset = (Int(point.y * scale) * width + Int(point.x * scale)) * 4
        return (Int(pixels[offset]), Int(pixels[offset + 1]), Int(pixels[offset + 2]))
    }

    /// The window, in points.
    private var bounds: CGRect { CGRect(x: 0, y: 0, width: CGFloat(width) / scale, height: CGFloat(height) / scale) }

    /// Each point of `area` that shows `hue`, row by row.
    private func mark(_ hue: Hue, _ area: CGRect?) -> (marked: [Bool], area: CGRect, columns: Int, rows: Int) {
        let area = (area ?? canvas).intersection(bounds)
        let columns = max(0, Int(area.width)), rows = max(0, Int(area.height))
        var marked = [Bool](repeating: false, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let (h, s, v) = hsv(at: CGPoint(x: area.minX + CGFloat(column) + 0.5, y: area.minY + CGFloat(row) + 0.5))
                marked[row * columns + column] = hue.matches(h, s, v)
            }
        }
        return (marked, area, columns, rows)
    }

    private func hsv(at point: CGPoint) -> (Double, Double, Double) {
        let x = min(width - 1, Int(point.x * scale)), y = min(height - 1, Int(point.y * scale))
        let offset = (y * width + x) * 4
        let red = Double(pixels[offset]) / 255, green = Double(pixels[offset + 1]) / 255, blue = Double(pixels[offset + 2]) / 255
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
}

/// A G-code file the app sliced, read where the app keeps it.
struct PlateGcode {
    let url: URL
    let lines: [Substring]

    /// The newest G-code of the app's files/gcode.
    static func latest() -> PlateGcode? {
        guard let directory = PlateAppFiles.files?.appendingPathComponent("gcode"),
              let names = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return nil }
        let newest = names.filter { $0.pathExtension == "gcode" }.max { first, second in
            let a = (try? first.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? second.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a < b
        }
        guard let newest, let text = try? String(contentsOf: newest, encoding: .utf8) else { return nil }
        return PlateGcode(url: newest, lines: text.split(separator: "\n"))
    }

    /// How many layers Orca's ";LAYER_CHANGE" comments count.
    var layers: Int { lines.filter { $0.hasPrefix(";LAYER_CHANGE") }.count }

    /// The bounds of the extruding moves from the layer `first` on (1 is the first layer), in millimetres.
    func extrusionBounds(fromLayer first: Int) -> CGRect {
        var layer = 0
        var x = 0.0, y = 0.0
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        var relativeE = false
        var e = 0.0
        for line in lines {
            if line.hasPrefix(";LAYER_CHANGE") { layer += 1 }
            if line.hasPrefix("M83") { relativeE = true }
            if line.hasPrefix("M82") { relativeE = false }
            guard line.hasPrefix("G1 ") || line.hasPrefix("G0 ") || line.hasPrefix("G2 ") || line.hasPrefix("G3 ") else { continue }
            var newX = x, newY = y, extruding = false
            for word in line.split(separator: ";").first?.split(separator: " ") ?? [] {
                guard let letter = word.first, let value = Double(word.dropFirst()) else { continue }
                switch letter {
                case "X": newX = value
                case "Y": newY = value
                case "E":
                    extruding = relativeE ? value > 0 : value > e
                    if !relativeE { e = value }
                default: break
                }
            }
            if extruding && layer >= first && (newX != x || newY != y) {
                minX = min(minX, x, newX)
                maxX = max(maxX, x, newX)
                minY = min(minY, y, newY)
                maxY = max(maxY, y, newY)
            }
            x = newX
            y = newY
        }
        return minX.isFinite ? CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY) : .null
    }
}

/// The app's own files, which the simulator keeps on the Mac beside the test
/// runner's container: the G-code it sliced, the backup of the project.
enum PlateAppFiles {
    /// The app's data container, found by the bundle identifier its metadata names.
    static func container() -> URL? {
        let runner = URL(fileURLWithPath: NSHomeDirectory())
        return containers(in: runner.deletingLastPathComponent(), "app.orcinus.shadow").first
    }

    /// The simulator's "On My iPhone" (or iPad) of the Files app, the local storage's File Provider Storage.
    static func onMyDevice() -> URL? {
        // …/data/Containers/Data/Application/<runner> → …/data/Containers/Shared/AppGroup
        let groups = URL(fileURLWithPath: NSHomeDirectory())
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Shared/AppGroup")
        return containers(in: groups, "group.com.apple.FileProvider.LocalStorage").first?.appendingPathComponent("File Provider Storage")
    }

    /// The containers in `directory` whose metadata names `identifier`, the newest first.
    private static func containers(in directory: URL, _ identifier: String) -> [URL] {
        let manager = FileManager.default
        guard let containers = try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return [] }
        return containers.filter { container in
            let metadata = container.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard let data = try? Data(contentsOf: metadata),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            else { return false }
            return plist["MCMMetadataIdentifier"] as? String == identifier
        }
        .sorted { first, second in
            let a = (try? first.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? second.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
    }

    /// The engine's app configuration (OrcaSlicer.conf), its "app" section.
    static func appConfig() -> [String: Any] {
        guard let url = container()?.appendingPathComponent("Library/Application Support/orca/data/OrcaSlicer.conf"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return json["app"] as? [String: Any] ?? json
    }

    /// Application Support/orca-app-nobackup of the app: the scene, the backup.
    static var noBackup: URL? {
        container()?.appendingPathComponent("Library/Application Support/orca-app-nobackup")
    }

    /// Application Support/orca-app of the app: imports, G-code.
    static var files: URL? {
        container()?.appendingPathComponent("Library/Application Support/orca-app")
    }
}

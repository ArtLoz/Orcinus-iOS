import UIKit
import XCTest

/// The painting tools of the Prepare page (status table rows 177–180, 110 and
/// 111, stage M5): supports painted on and blocked (GLGizmoFdmSupports) with
/// the overhang highlight and the gap fill, the seam (GLGizmoSeam), fuzzy
/// skin (GLGizmoFuzzySkin), their section view, and painting over every part
/// of an object. The finger paints on the GL canvas with coordinate drags;
/// what was painted shows in the slice's G-code and on the screenshots.
final class PaintScenarios: ToolScenarioCase {
    /// Row 177. Support Painting on a T whose slab overhangs, its supports
    /// switched on: blocked with the fill on the slab's underside, the slice
    /// has fewer supports; Undo takes the stroke back; enforced, the supports
    /// are back; Erase all clears the paint. The tool's paint shows in Orca's
    /// green and red, the plate is hidden while it is open, and the paint
    /// stays after Done.
    @MainActor
    func testSupportPaintingBlocksAndEnforcesSupports() throws {
        openTShape()
        enableSupportsOfTheObject()
        let plain = try XCTUnwrap(slicePlate(), "The T is sliced")
        let supports = plain.moves(of: "Support")
        attachText("177-plain", plain.features.description)
        XCTAssertGreaterThan(supports, 0, "The slab's underside has supports")

        // The T from below, the tool's window folded: the fill blocks the whole underside.
        tapCanvasButton("Fit camera to scene or selected object.")
        selectView("Bottom")
        tapToolbarButton("Support Painting")
        XCTAssertTrue(app.staticTexts["Support Painting"].waitForExistence(timeout: 10), "The window opens")
        for label in ["Enforce supports", "Block supports", "Erase", "Circle", "Sphere", "Fill", "Gap Fill"] {
            XCTAssertTrue(app.buttons[label].exists, "The window offers \(label)")
        }
        XCTAssertFalse(app.buttons["Erase all"].isEnabled, "Erase all waits for paint")
        snapshot("177-1-window")
        // The highlight starts at the object's support threshold angle (get_selection_support_threshold_angle()),
        // whose red tint is put off, so that the paint shows in its own colours.
        slideToStart(try XCTUnwrap(slider("Highlight overhangs")))
        settle(1)
        choose("Block supports")
        choose("Fill")
        try XCTUnwrap(slider("Smart fill angle"), "The fill's angle").adjust(toNormalizedSliderPosition: 1)
        foldToolWindow()
        let slab = try XCTUnwrap(objectBounds(), "The T is drawn")
        // A corner of the slab's underside, away from the column in the middle.
        let corner = CGPoint(x: slab.minX + slab.width * 0.12, y: slab.minY + slab.height * 0.12)
        windowPoint(corner).press(forDuration: 0.6)
        settle(2)
        snapshot("177-2-fill")
        let filled = share(in: slab, of: isBlockerRed)
        attachText("177-fill", "Blocked by the fill: \(filled) of the underside")
        XCTAssertGreaterThan(filled, 0.3, "The fill blocks the underside, in Orca's blocker red")
        // Undo takes the fill back, in the tool's own history.
        tapCanvasButton("Undo")
        settle(2)
        snapshot("177-3-undone")
        XCTAssertLessThan(share(in: slab, of: isBlockerRed), filled / 3, "Undo takes the fill back")
        // The circle's strokes block the underside instead.
        expandToolWindow()
        choose("Circle")
        try XCTUnwrap(slider("Brush size")).adjust(toNormalizedSliderPosition: 1)
        foldToolWindow()
        for fraction in [0.08, 0.3, 0.5, 0.7, 0.92] {
            drag(from: CGPoint(x: slab.minX + slab.width * 0.03, y: slab.minY + slab.height * fraction),
                 to: CGPoint(x: slab.maxX - slab.width * 0.03, y: slab.minY + slab.height * fraction))
        }
        settle(2)
        snapshot("177-4-blocked")
        XCTAssertGreaterThan(share(in: slab, of: isBlockerRed), 0.2, "The strokes are painted in Orca's blocker red")
        expandToolWindow()
        XCTAssertTrue(app.buttons["Erase all"].isEnabled, "Erase all is enabled once something is painted")
        tapButton("Done")
        settle(2)
        let blocked = try XCTUnwrap(slicePlate())
        attachText("177-blocked", blocked.features.description)
        XCTAssertLessThan(blocked.moves(of: "Support"), supports, "Blocked supports: fewer of them")

        // Open again: the paint is there (the highlight, back at the threshold angle, put off again).
        tapToolbarButton("Support Painting")
        XCTAssertTrue(app.staticTexts["Support Painting"].waitForExistence(timeout: 10))
        slideToStart(try XCTUnwrap(slider("Highlight overhangs")))
        foldToolWindow()
        settle(2)
        XCTAssertGreaterThan(share(in: slab, of: isBlockerRed), 0.2, "The paint stays after Done")

        // Enforced with the circle: a stroke across the underside, painted green.
        expandToolWindow()
        choose("Enforce supports")
        choose("Circle")
        if let brush = slider("Brush size") { brush.adjust(toNormalizedSliderPosition: 1) }
        foldToolWindow()
        drag(from: CGPoint(x: slab.minX + slab.width * 0.1, y: slab.minY + slab.height * 0.1),
             to: CGPoint(x: slab.maxX - slab.width * 0.1, y: slab.minY + slab.height * 0.1))
        settle(2)
        snapshot("177-4-enforced")
        XCTAssertGreaterThan(share(in: slab, of: isEnforcerGreen), 0.03, "The stroke is painted in Orca's enforcer green")

        // Erase all, with Undo in the tool's own history.
        expandToolWindow()
        tapButton("Erase all")
        settle(2)
        foldToolWindow()
        XCTAssertLessThan(share(in: slab, of: isEnforcerGreen), 0.005, "Erase all clears the paint")
        tapCanvasButton("Undo")
        settle(2)
        XCTAssertGreaterThan(share(in: slab, of: isEnforcerGreen), 0.03, "Undo gives the paint back")
        snapshot("177-5-erase-all-undone")
        expandToolWindow()
        tapButton("Done")
        settle(2)
        let enforced = try XCTUnwrap(slicePlate())
        attachText("177-enforced", enforced.features.description)
        XCTAssertGreaterThan(enforced.moves(of: "Support"), 0, "The slice has supports")
    }

    /// Row 178. The overhang highlight tints the slab's underside red and the
    /// column's foot on the plate light blue; painting on highlighted overhangs
    /// only blocks the underside; the gap fill tool's Perform merges what is
    /// smaller than its area; the slice has fewer supports. The highlight goes
    /// back to 0 as the tool closes.
    @MainActor
    func testSupportPaintingOnOverhangsAndGapFill() throws {
        openTShape()
        enableSupportsOfTheObject()
        let plain = try XCTUnwrap(slicePlate(), "The T is sliced")
        let supports = plain.moves(of: "Support")
        XCTAssertGreaterThan(supports, 0, "The slab's underside has supports")
        tapCanvasButton("Fit camera to scene or selected object.")
        selectView("Bottom")
        tapToolbarButton("Support Painting")
        XCTAssertTrue(app.staticTexts["Support Painting"].waitForExistence(timeout: 10), "The window opens")
        // The highlight opens at the object's support threshold angle (30° of the process), as Orca's.
        let opening = try XCTUnwrap(slider("Highlight overhangs"), "The overhang highlight").normalizedSliderPosition
        attachText("178-opening-highlight", "\(opening * 90)")
        XCTAssertEqual(opening * 90, 30, accuracy: 1, "The highlight opens at the support threshold angle")
        slideToStart(try XCTUnwrap(slider("Highlight overhangs")))
        settle(1)
        foldToolWindow()
        let slab = try XCTUnwrap(objectBounds(), "The T is drawn")
        let grey = share(in: slab, of: isBlockerRed)
        snapshot("178-1-neutral")
        XCTAssertLessThan(grey, 0.05, "At 0° nothing is tinted")
        expandToolWindow()
        try XCTUnwrap(slider("Highlight overhangs"), "The overhang highlight").adjust(toNormalizedSliderPosition: 55.0 / 90.0)
        settle(2)
        foldToolWindow()
        snapshot("178-2-highlight-55")
        XCTAssertGreaterThan(share(in: slab, of: isBlockerRed), grey + 0.2, "The underside is tinted red")
        let middle = CGRect(x: slab.midX - slab.width * 0.1, y: slab.midY - slab.height * 0.1, width: slab.width * 0.2, height: slab.height * 0.2)
        XCTAssertGreaterThan(share(in: middle, of: isLightBlue), 0.3, "The column's foot on the plate is light blue")

        // Blocked on highlighted overhangs only: a stroke across the middle leaves the foot unpainted.
        expandToolWindow()
        choose("Block supports")
        choose("Circle")
        try XCTUnwrap(slider("Brush size")).adjust(toNormalizedSliderPosition: 1)
        touch(app.switches.matching(NSPredicate(format: "label CONTAINS 'On highlighted overhangs only'")).firstMatch)
        foldToolWindow()
        for fraction in [0.25, 0.5, 0.75] {
            drag(from: CGPoint(x: slab.minX + slab.width * 0.05, y: slab.minY + slab.height * fraction),
                 to: CGPoint(x: slab.maxX - slab.width * 0.05, y: slab.minY + slab.height * fraction))
        }
        settle(2)
        snapshot("178-3-blocked-overhangs-only")
        XCTAssertGreaterThan(share(in: middle, of: isLightBlue), 0.3, "The foot on the plate is not painted")

        // The gap fill: its preview while the tool is chosen, and Perform.
        expandToolWindow()
        choose("Gap Fill")
        let area = try XCTUnwrap(slider("Gap area"), "The gap fill's area")
        area.adjust(toNormalizedSliderPosition: 1)
        settle(2)
        snapshot("178-4-gap-fill")
        tapButton("Apply")
        settle(2)
        snapshot("178-5-gap-filled")
        tapButton("Done")
        settle(2)
        let blocked = try XCTUnwrap(slicePlate())
        attachText("178-slices", "\(plain.features) → \(blocked.features)")
        XCTAssertLessThan(blocked.moves(of: "Support"), supports, "Blocked overhangs: fewer supports")

        // Open again: the highlight starts again at the support threshold angle.
        tapToolbarButton("Support Painting")
        XCTAssertTrue(app.staticTexts["Support Painting"].waitForExistence(timeout: 10))
        expandToolWindow()
        let highlight = try XCTUnwrap(slider("Highlight overhangs"))
        XCTAssertEqual(highlight.normalizedSliderPosition * 90, 30, accuracy: 1, "The highlight starts at the threshold again")
        tapButton("Done")
    }

    /// Row 179. Seam painting: "Vertical" keeps a diagonal stroke on the
    /// column where it met the front face, a straight green line; the outer
    /// walls of most layers start on it.
    @MainActor
    func testSeamPaintingWithAVerticalLine() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        tapToolbarButton("Seam painting")
        XCTAssertTrue(app.staticTexts["Seam painting"].waitForExistence(timeout: 10), "The window opens")
        for label in ["Enforce seam", "Block seam", "Erase", "Circle", "Sphere"] {
            XCTAssertTrue(app.buttons[label].exists, "The window offers \(label)")
        }
        snapshot("179-1-window")
        choose("Enforce seam")
        try XCTUnwrap(slider("Brush size")).adjust(toNormalizedSliderPosition: 0.25)
        touch(app.switches.matching(NSPredicate(format: "label CONTAINS 'Vertical'")).firstMatch)
        foldToolWindow()
        // The info notification closed, so the whole cube is in sight.
        closeInfoNotification()
        let cube = try XCTUnwrap(objectBounds(), "The cube is drawn")
        // From the top face just over the front edge, across the front face to its lower right:
        // the stroke keeps the column where it met the model.
        let start = CGPoint(x: cube.minX + cube.width * 0.3, y: cube.minY + cube.height * 0.4)
        let end = CGPoint(x: cube.minX + cube.width * 0.7, y: cube.maxY - cube.height * 0.02)
        drag(from: start, to: end)
        settle(2)
        snapshot("179-2-vertical-stroke")
        let line = try XCTUnwrap(pixels().bounds(in: cube, where: isEnforcerGreen), "The stroke is painted green")
        XCTAssertLessThan(line.width, cube.width * 0.2, "Vertical keeps the stroke in its column: \(line) in \(cube)")
        XCTAssertGreaterThan(line.height, cube.height * 0.2, "The stroke runs down the face")
        expandToolWindow()
        tapButton("Done")
        settle(2)

        let gcode = try XCTUnwrap(slicePlate())
        let starts = gcode.outerWallStarts()
        let front = starts.filter { abs($0.y - 115) < 0.6 }
        let xs = front.map(\.x).sorted()
        let median = xs.isEmpty ? .nan : xs[xs.count / 2]
        let onLine = front.filter { abs($0.x - median) < 1.5 }
        attachText("179-starts", "\(starts.count) layers, \(onLine.count) start on the line at x \(median): \(starts.prefix(30))")
        XCTAssertGreaterThan(Double(onLine.count), Double(starts.count) * 0.8, "Most layers' outer walls start on the painted line")
        XCTAssertGreaterThan(median, 116, "The line is away from the front face's corner")
        XCTAssertLessThan(median, 134, "The line is away from the front face's corner")
    }

    /// Row 180. Paint-on fuzzy skin: Orca's warning while fuzzy skin is
    /// disabled for the object, and its link that enables painted fuzzy skin
    /// for it; the Triangle tool paints one triangle of the front face; the
    /// slice's outer walls get many more moves.
    @MainActor
    func testFuzzySkinPaintingWithTheTriangleTool() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        let plain = try XCTUnwrap(slicePlate())
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        tapToolbarButton("Paint-on fuzzy skin")
        XCTAssertTrue(app.staticTexts["Paint-on fuzzy skin"].waitForExistence(timeout: 10), "The window opens")
        for label in ["Add fuzzy skin", "Remove fuzzy skin", "Circle", "Sphere", "Triangle", "Fill"] {
            XCTAssertTrue(app.buttons[label].exists, "The window offers \(label)")
        }
        let warning = app.staticTexts["Warning: Fuzzy skin is disabled, painted fuzzy skin will not take effect!"]
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "Orca's warning while fuzzy skin is disabled")
        snapshot("180-1-warning")
        let link = app.buttons["Enable painted fuzzy skin for this object"].firstMatch
        XCTAssertTrue(link.exists, "The warning's link")
        touch(link)
        XCTAssertTrue(warning.waitForNonExistence(timeout: 10), "The link enables painted fuzzy skin for the object")
        choose("Triangle")
        XCTAssertNil(slider("Brush size"), "The triangle tool has no brush size")
        snapshot("180-2-triangle")
        foldToolWindow()
        let cube = try XCTUnwrap(objectBounds(), "The cube is drawn")
        windowPoint(CGPoint(x: cube.minX + cube.width * 0.7, y: cube.maxY - cube.height * 0.12)).tap()
        settle(2)
        snapshot("180-3-one-triangle")
        let front = CGRect(x: cube.minX, y: cube.minY + cube.height * 0.45, width: cube.width, height: cube.height * 0.55)
        let painted = share(in: front, of: isEnforcerGreen)
        XCTAssertGreaterThan(painted, 0.15, "A triangle of the front face is painted green")
        XCTAssertLessThan(painted, 0.75, "One triangle, not the whole face")
        expandToolWindow()
        tapButton("Done")
        settle(2)

        // The object's own settings show in the list ("Others").
        openObjectList()
        settle()
        snapshot("180-4-object-settings")
        closeSidebar()
        let fuzzy = try XCTUnwrap(slicePlate())
        let before = plain.outerWallMoves(), after = fuzzy.outerWallMoves()
        attachText("180-moves", "outer wall moves \(before) → \(after)")
        XCTAssertGreaterThan(after, before + 100, "The painted triangle's walls are fuzzy: many more moves")
    }

    /// Row 110. The canvas section view under the painting tools (Orca 2.5.3 took
    /// the slider out of their windows): the canvas button opens its panel; past 0
    /// the plane, which faces the camera, clips the half nearer it; "Reset" of the
    /// panel makes the model whole; and it stays as it was from tool to tool.
    @MainActor
    func testSectionViewOfThePaintingTools() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        tapToolbarButton("Support Painting")
        XCTAssertTrue(app.staticTexts["Support Painting"].waitForExistence(timeout: 10))
        XCTAssertNil(slider("Section view"), "The tool's window has no section view of its own")
        foldToolWindow()
        let cube = try XCTUnwrap(objectBounds(), "The cube is drawn")
        let whole = pixels()
        tapCanvasButton("Section view")
        XCTAssertTrue(app.staticTexts["Section view"].waitForExistence(timeout: 5), "The panel opens")
        XCTAssertFalse(app.buttons["Reset"].firstMatch.isEnabled, "No reset while the section is at 0")
        app.sliders["Section view"].firstMatch.adjust(toNormalizedSliderPosition: 0.54)
        settle(2)
        XCTAssertTrue(app.buttons["Reset"].firstMatch.isEnabled, "The section can be reset")
        tapCanvasButton("Section view")
        XCTAssertTrue(app.staticTexts["Section view"].waitForNonExistence(timeout: 5), "The panel closes")
        snapshot("110-1-section")
        XCTAssertGreaterThan(pixels().differing(from: whole, in: cube), 0.1, "The plane clips the cube")
        expandToolWindow()
        tapButton("Done")
        for tool in ["Seam painting", "Paint-on fuzzy skin"] {
            tapToolbarButton(tool)
            XCTAssertTrue(app.staticTexts[tool].waitForExistence(timeout: 10))
            foldToolWindow()
            settle(2)
            snapshot("110-section-\(tool)")
            XCTAssertGreaterThan(pixels().differing(from: whole, in: cube), 0.1, "\(tool) keeps the section")
            expandToolWindow()
            tapButton("Done")
        }
        tapCanvasButton("Section view")
        XCTAssertTrue(app.buttons["Reset"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Reset"].firstMatch.tap()
        settle(2)
        XCTAssertFalse(app.buttons["Reset"].firstMatch.isEnabled, "The section is back at 0")
        tapCanvasButton("Section view")
        tapToolbarButton("Support Painting")
        XCTAssertTrue(app.staticTexts["Support Painting"].waitForExistence(timeout: 10))
        foldToolWindow()
        settle(2)
        snapshot("110-2-whole")
        XCTAssertLessThan(pixels().differing(from: whole, in: cube), 0.02, "At 0 the cube is whole")
        expandToolWindow()
        tapButton("Done")
    }

    /// Row 111. A painting tool paints every model part of the object: one
    /// stroke over the cube and its cylinder part paints both, Erase all
    /// clears both, and the paint stays on both after Done.
    @MainActor
    func testPaintingOverEveryPartOfTheObject() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        openObjectList()
        addPart(to: "Test cube 20 mm", "Add part", "Cylinder")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForExistence(timeout: 15), "The part is listed")
        tapListRow("Test cube 20 mm")
        closeSidebar()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        tapToolbarButton("Support Painting")
        XCTAssertTrue(app.staticTexts["Support Painting"].waitForExistence(timeout: 10))
        choose("Enforce supports")
        try XCTUnwrap(slider("Brush size")).adjust(toNormalizedSliderPosition: 0.4)
        foldToolWindow()
        let object = try XCTUnwrap(objectBounds(), "The cube and its part are drawn")
        snapshot("111-1-before")
        let left = CGRect(x: object.minX, y: object.minY, width: object.width / 2, height: object.height)
        let right = CGRect(x: object.midX, y: object.minY, width: object.width / 2, height: object.height)
        drag(from: CGPoint(x: object.minX + object.width * 0.05, y: object.midY), to: CGPoint(x: object.maxX - object.width * 0.05, y: object.midY))
        settle(2)
        snapshot("111-2-one-stroke")
        XCTAssertGreaterThan(share(in: left, of: isEnforcerGreen), 0.01, "The stroke paints the left volume")
        XCTAssertGreaterThan(share(in: right, of: isEnforcerGreen), 0.01, "The stroke paints the right volume")
        expandToolWindow()
        tapButton("Done")
        settle(2)
        tapToolbarButton("Support Painting")
        XCTAssertTrue(app.staticTexts["Support Painting"].waitForExistence(timeout: 10))
        foldToolWindow()
        settle(2)
        XCTAssertGreaterThan(share(in: left, of: isEnforcerGreen), 0.01, "The paint stays on the left volume")
        XCTAssertGreaterThan(share(in: right, of: isEnforcerGreen), 0.01, "The paint stays on the right volume")
        snapshot("111-3-reopened")
        expandToolWindow()
        tapButton("Erase all")
        settle(2)
        foldToolWindow()
        XCTAssertLessThan(share(in: object, of: isEnforcerGreen), 0.003, "Erase all clears both volumes")
        snapshot("111-4-erased")
        expandToolWindow()
        tapButton("Done")
    }

    // MARK: Helpers

    /// The T on the plate, selected, and the objects' labels put away again:
    /// openFixture() shows them, and the View menu keeps them for the next
    /// launch, whose scenarios measure objects without a label over them (row
    /// 36's touch reads the cube's shade). The painting tools hide them anyway.
    @MainActor
    func openTShape() {
        openFixture("t-shape.obj")
        setViewSwitches(["Labels": false])
    }

    /// The selected object's own "Enable support", on its Frequent page of the sidebar's Objects side.
    @MainActor
    func enableSupportsOfTheObject() {
        let driver = SettingsScenarioDriver(self)
        driver.openSidebar()
        driver.showObjects()
        driver.waitFor(driver.label("Enable support"))
        driver.toggle("Enable support")
        driver.waitFor(driver.button("Undo the change of “Enable support”"))
        snapshot("supports-enabled")
        driver.showObjects(false)
        driver.closeSidebar()
        settle()
    }

    /// The info notification's Close, which leaves the bottom of the 3D view in sight.
    @MainActor
    func closeInfoNotification() {
        let notice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: ' OR label BEGINSWITH 'Part name: '")).firstMatch
        guard notice.exists else { return }
        let close = app.buttons.matching(identifier: "Close").allElementsBoundByIndex
            .first { abs($0.frame.minY - notice.frame.minY) < 40 && $0.frame.minX > notice.frame.minX }
        close.map { touch($0) }
        _ = notice.waitForNonExistence(timeout: 5)
        settle(1)
    }

    /// The window rectangle of the object, by its colours, in the 3D view's area.
    @MainActor
    func objectBounds() -> CGRect? {
        let screen = pixels()
        let area = canvasArea()
        // Anything but the canvas's plain background (the painting tools hide the plate), beside
        // the navigator's column of buttons at the right.
        let background = screen.color(at: CGPoint(x: area.minX + 6, y: area.midY))
        let zoom = app.buttons["Fit camera to scene or selected object."].firstMatch.frame
        // Under the folded window and its shadow, which on a phone reach below the area's top
        // (12 points under the fold button): the window's white counted as the object, whose
        // rectangle then began at the window, and touches meant for the object missed it.
        let fold = app.buttons["Expand the panel"].firstMatch
        let top = fold.exists ? max(area.minY, fold.frame.maxY + 24) : area.minY
        let beside = CGRect(x: area.minX, y: top, width: max(zoom.minX - 8 - area.minX, 0), height: max(zoom.maxY + 8 - top, 0))
        let below = CGRect(x: area.minX, y: max(zoom.maxY + 8, top), width: area.width, height: area.maxY - max(zoom.maxY + 8, top))
        let found = [beside, below].filter { $0.width > 0 && $0.height > 0 }
            .compactMap { screen.bounds(in: $0) { $0.distance(to: background) > 10 } }
        return found.reduce(nil) { union, rect in union.map { $0.union(rect) } ?? rect }
    }

    /// The part of the pixels in `rect` that pass `test`.
    @MainActor
    func share(in rect: CGRect, of test: (CanvasColor) -> Bool) -> Double {
        pixels().share(in: rect, where: test)
    }

    /// A finger dragged from one window point to another, slowly, as a painting stroke.
    @MainActor
    func drag(from start: CGPoint, to end: CGPoint) {
        windowPoint(start).press(forDuration: 0.3, thenDragTo: windowPoint(end), withVelocity: .slow, thenHoldForDuration: 0.3)
    }
}

/// GLGizmoPainterBase's blockers_color, (1, 0.44, 0.44), shaded.
func isBlockerRed(_ color: CanvasColor) -> Bool {
    color.r > color.g + 50 && color.r > color.b + 50 && abs(color.g - color.b) < 30
}

/// GLGizmoPainterBase's enforcers_color, (0.47, 0.82, 0.42), shaded.
func isEnforcerGreen(_ color: CanvasColor) -> Bool {
    color.g > color.r + 40 && color.g > color.b + 40
}

/// gouraud's slope colour of the faces on the plate, LightBlue (0.73, 1, 1), shaded.
func isLightBlue(_ color: CanvasColor) -> Bool {
    color.g > color.r + 25 && color.b > color.r + 25 && abs(color.g - color.b) < 20
}

extension PlateGcode {
    /// Where the first outer wall of each layer starts: the position before its first extruding move.
    func outerWallStarts() -> [CGPoint] {
        var starts: [CGPoint] = []
        var x = 0.0, y = 0.0
        var waiting = false
        var layerHasStart = false
        for line in lines {
            if line.hasPrefix(";LAYER_CHANGE") { layerHasStart = false }
            if line.hasPrefix(";TYPE:") { waiting = line == ";TYPE:Outer wall" && !layerHasStart }
            guard line.hasPrefix("G1 ") || line.hasPrefix("G0 ") || line.hasPrefix("G2 ") || line.hasPrefix("G3 ") else { continue }
            var newX = x, newY = y, extruding = false
            for word in line.split(separator: ";").first?.split(separator: " ") ?? [] {
                guard let letter = word.first, let value = Double(word.dropFirst()) else { continue }
                switch letter {
                case "X": newX = value
                case "Y": newY = value
                case "E": extruding = value > 0
                default: break
                }
            }
            if waiting && extruding && (newX != x || newY != y) {
                starts.append(CGPoint(x: x, y: y))
                waiting = false
                layerHasStart = true
            }
            x = newX
            y = newY
        }
        return starts
    }

    /// The moves of the sections of `feature` (";TYPE:" lines name them), which grow with its area.
    func moves(of feature: String) -> Int {
        var count = 0
        var inside = false
        for line in lines {
            if line.hasPrefix(";TYPE:") { inside = line == ";TYPE:\(feature)" }
            if inside && (line.hasPrefix("G1 ") || line.hasPrefix("G2 ") || line.hasPrefix("G3 ")) { count += 1 }
        }
        return count
    }

    /// The moves of the outer walls.
    func outerWallMoves() -> Int {
        var count = 0
        var inWall = false
        for line in lines {
            if line.hasPrefix(";TYPE:") { inWall = line == ";TYPE:Outer wall" }
            if inWall && (line.hasPrefix("G1 ") || line.hasPrefix("G2 ") || line.hasPrefix("G3 ")) { count += 1 }
        }
        return count
    }


    /// The ";TYPE:" lines of the G-code, by feature.
    var features: [String: Int] {
        var counts: [String: Int] = [:]
        for line in lines where line.hasPrefix(";TYPE:") { counts[String(line.dropFirst(6)), default: 0] += 1 }
        return counts
    }

    /// How many ";TYPE:" lines name `feature`.
    func count(of feature: String) -> Int {
        lines.filter { $0 == ";TYPE:\(feature)" }.count
    }
}

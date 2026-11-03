import UIKit
import XCTest

/// The cut tool of the Prepare page (GLGizmoCut3D, status table rows 181–185,
/// stage M5): the planar cut and its plane, the connectors, the dovetail, the
/// parts picked with a held finger and the cut line, and the cut's information
/// the objects keep. The plane and the connectors are touched on the GL canvas
/// with coordinate taps and drags; the cut shows in the object list and the
/// objects' sizes.
final class CutScenarios: ToolScenarioCase {
    /// Row 181. The planar cut: Orca's window (Build Volume, Cut position, the
    /// parts' Keep, Place on cut and Flip), the plane's sphere moves it, Undo
    /// inside the tool moves it back, a plane over the cube warns and cannot
    /// cut, Z 5 cuts the cube into objects of 5 and 15 mm, Undo gives the cube
    /// back, and "Cut to parts" keeps one object with two parts.
    @MainActor
    func testPlanarCut() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        openCut()
        XCTAssertTrue(app.staticTexts["20,00 x 20,00 x 20,00 mm"].exists || app.staticTexts["20.00 x 20.00 x 20.00 mm"].exists,
                      "The build volume of the cube")
        XCTAssertEqual(cutZ(), 10, accuracy: 0.01, "The plane starts in the middle")
        for label in ["Upper part", "Lower part", "Cut to parts", "Draw cut line", "Add connectors", "Perform cut"] {
            XCTAssertTrue(app.descendants(matching: .any)[label].firstMatch.exists, "The window has \(label)")
        }
        snapshot("181-1-window")

        // The plane's sphere drags the plane along its normal; Undo in the tool moves it back.
        foldToolWindow()
        let screen = PlateScreen.capture(app)
        snapshot("181-2-plane")
        if let sphere = yellowGrabber(screen) {
            drag(from: sphere, by: CGVector(dx: 0, dy: -40))
            settle(2)
            snapshot("181-3-plane-moved")
            expandToolWindow()
            let moved = cutZ()
            XCTAssertGreaterThan(moved, 10.5, "The sphere moves the plane up")
            tapCanvasButton("Undo")
            settle(2)
            XCTAssertEqual(cutZ(), 10, accuracy: 0.01, "Undo in the tool puts the plane back")
        } else {
            XCTFail("The plane's sphere is drawn in yellow")
            expandToolWindow()
        }

        // Over the cube: Orca's warning, and no cut.
        setCutZ(20.3)
        XCTAssertTrue(app.staticTexts["Warning: Cut plane is placed out of object"].waitForExistence(timeout: 10), "Orca's warning")
        snapshot("181-4-out-of-object")

        // Z 5: objects of 5 and 15 mm.
        setCutZ(5)
        wait(until: "isEnabled == true", app.buttons["Perform cut"], 10, "The cut can be made")
        tapButton("Perform cut")
        XCTAssertTrue(app.staticTexts["Cut"].waitForNonExistence(timeout: 30), "The tool closes with the cut")
        settle(3)
        snapshot("181-5-cut")
        let sizes = objectSizes()
        attachText("181-sizes", "\(sizes)")
        XCTAssertEqual(sizes.count, 2, "Two objects")
        XCTAssertEqual(Set(sizes.map { $0.last ?? 0 }), [5, 15], "Of 5 and 15 mm")

        // Undo: the cube.
        tapCanvasButton("Undo")
        settle(3)
        XCTAssertEqual(objectSizes(), [[20, 20, 20]], "Undo gives the cube back")

        // Cut to parts: one object of two parts.
        openObjectList()
        tapListRow("Test cube 20 mm")
        closeSidebar()
        openCut()
        touch(app.descendants(matching: .any)["Cut to parts"].firstMatch)
        settle()
        wait(until: "isEnabled == true", app.buttons["Perform cut"], 10)
        tapButton("Perform cut")
        XCTAssertTrue(app.staticTexts["Cut"].waitForNonExistence(timeout: 30), "The tool closes with the cut")
        settle(3)
        openObjectList()
        let rows = objectListRows()
        attachText("181-parts", "\(rows)")
        snapshot("181-6-cut-to-parts")
        closeSidebar()
        XCTAssertEqual(objectSizes().count, 1, "One object: \(rows)")
        XCTAssertGreaterThanOrEqual(rows.count, 3, "The object and its two parts: \(rows)")
    }

    /// Rows 182 and 185. Connectors: "Add connectors" opens Orca's window; a
    /// touch on the section places a plug, another, with Dowel chosen, a dowel;
    /// they stay after Confirm and a new opening; the cut makes the two halves
    /// and the dowel's object. The halves keep the cut's information: the list
    /// shows their "Cut connectors" and not the connectors; "Invalidate cut
    /// info" drops it from both, Undo gives it back; deleting a half asks
    /// Orca's question.
    @MainActor
    func testConnectorsAndTheCutsInformation() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        selectView("Top")
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        let cube = try XCTUnwrap(PlateScreen.capture(app).find(.object, in: canvasArea()), "The cube is drawn").bounds
        openCut()
        tapButton("Add connectors")
        XCTAssertTrue(app.staticTexts["Connectors"].firstMatch.waitForExistence(timeout: 10), "The connectors' window opens")
        for label in ["Plug", "Dowel", "Snap", "Select all connectors", "Remove connector", "Confirm connectors"] {
            XCTAssertTrue(app.buttons[label].firstMatch.exists, "The window has \(label)")
        }
        snapshot("182-1-connectors-window")
        foldToolWindow()
        windowPoint(CGPoint(x: cube.midX - cube.width * 0.22, y: cube.midY)).tap()
        settle(2)
        // A touch beside the section takes the selection off; Dowel for the next connector.
        windowPoint(CGPoint(x: cube.maxX + 40, y: cube.maxY + 40)).tap()
        settle(1)
        expandToolWindow()
        choose("Dowel")
        foldToolWindow()
        windowPoint(CGPoint(x: cube.midX + cube.width * 0.22, y: cube.midY)).tap()
        settle(2)
        snapshot("182-2-plug-and-dowel")
        expandToolWindow()
        XCTAssertTrue(app.buttons["Select all connectors"].isEnabled, "Two connectors stand on the section")
        tapButton("Confirm connectors")
        XCTAssertTrue(app.buttons["Edit connectors"].firstMatch.waitForExistence(timeout: 10), "The cut's window offers to edit them")
        snapshot("182-3-cut-window")
        // Closed and opened again: the connectors stay.
        tapButton("Cancel")
        XCTAssertTrue(app.staticTexts["Cut position"].waitForNonExistence(timeout: 10), "The tool closes")
        openCut()
        XCTAssertTrue(app.buttons["Edit connectors"].firstMatch.waitForExistence(timeout: 10), "The connectors stay on the object")
        wait(until: "isEnabled == true", app.buttons["Perform cut"], 10)
        tapButton("Perform cut")
        XCTAssertTrue(app.staticTexts["Cut position"].waitForNonExistence(timeout: 30), "The tool closes with the cut")
        settle(3)
        snapshot("182-4-cut")
        openObjectList()
        let rows = objectListRows()
        attachText("182-rows", "\(rows)")
        snapshot("185-1-list")
        XCTAssertEqual(rows.filter { $0 == "Cut connectors" }.count, 2, "Both halves have their cut connectors: \(rows)")
        XCTAssertTrue(rows.contains { $0.contains("Dowel") }, "The dowel is an object of its own: \(rows)")
        XCTAssertFalse(rows.contains { $0.hasPrefix("Connector") }, "The connectors are not listed: \(rows)")

        // Invalidate cut info of one half: both lose it; Undo gives it back.
        let half = try XCTUnwrap(rows.first { $0 != "Cut connectors" && !$0.contains("Dowel") })
        // The row alone selected: the menu of that object, not of the halves the cut selected.
        tapListRow(half)
        settle(1)
        openListMenu(half)
        chooseMenuItem("Invalidate cut info")
        settle(2)
        let invalidated = objectListRows()
        attachText("185-invalidated", "\(invalidated)")
        snapshot("185-2-invalidated")
        XCTAssertFalse(invalidated.contains("Cut connectors"), "Neither half has its cut connectors: \(invalidated)")
        XCTAssertTrue(invalidated.contains { $0.hasPrefix("Connector") }, "The connector is a part of the half: \(invalidated)")
        closeSidebar()
        tapCanvasButton("Undo")
        settle(2)
        openObjectList()
        XCTAssertEqual(objectListRows().filter { $0 == "Cut connectors" }.count, 2, "Undo gives the information back")

        // Delete a half: Orca's question.
        // The row alone selected: the menu of that object, not of the halves the cut selected.
        tapListRow(half)
        settle(1)
        openListMenu(half)
        chooseMenuItem("Delete")
        let question = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'cut'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Deleting a part of a cut asks")
        snapshot("185-3-delete-question")
        attachText("185-question", question.label)
        let delete = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).allElementsBoundByIndex.last
        delete.map { touch($0) }
        settle(2)
        let after = objectListRows()
        attachText("185-after-delete", "\(after)")
        snapshot("185-4-deleted")
        XCTAssertFalse(after.contains("Cut connectors"), "The other half lost the information: \(after)")
        closeSidebar()
    }

    /// Row 183. The dovetail: "Dovetail" in the Mode combo box shows the groove's
    /// sliders; a groove too wide for the cube is invalid and cannot cut; a
    /// smaller one cuts the cube into two objects, neither 10 mm tall (the
    /// tongue stands in the groove).
    @MainActor
    func testDovetailCut() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        openCut()
        chooseCoordinates("Planar", "Dovetail")
        XCTAssertTrue(app.staticTexts["Groove: "].firstMatch.waitForExistence(timeout: 10), "The groove's inputs show")
        settle(3)
        snapshot("183-1-dovetail")
        attachTree("183-dovetail")
        // A small groove: its depth and width sliders at a third.
        try XCTUnwrap(slider("Depth"), "The groove's depth").adjust(toNormalizedSliderPosition: 0.3)
        settle(2)
        try XCTUnwrap(slider("Width"), "The groove's width").adjust(toNormalizedSliderPosition: 0.3)
        settle(3)
        foldToolWindow()
        snapshot("183-2-small-groove")
        expandToolWindow()
        XCTAssertFalse(app.staticTexts["Warning: Cut plane with groove is invalid"].exists, "The small groove is valid")
        wait(until: "isEnabled == true", app.buttons["Perform cut"], 20, "The dovetail can cut")
        tapButton("Perform cut")
        XCTAssertTrue(app.staticTexts["Cut position"].waitForNonExistence(timeout: 30), "The tool closes with the cut")
        settle(3)
        snapshot("183-3-cut")
        let sizes = objectSizes()
        attachText("183-sizes", "\(sizes)")
        XCTAssertEqual(sizes.count, 2, "Two objects")
        XCTAssertFalse(sizes.contains { abs(($0.last ?? 0) - 10) < 0.01 }, "Neither half is 10 mm: the tongue stands in the groove")
    }

    /// Row 184. The parts picked with a held finger: two cubes of 10 mm in one
    /// mesh, the plane at half their height; a finger held on the right cube's
    /// top moves its upper piece to the lower part; the cut gives the left
    /// cube's top (10 × 10 × 5) and the rest (30 × 10 × 10). "Draw cut line":
    /// a line between the cubes makes the plane vertical there.
    @MainActor
    func testCutPartsAndCutLine() throws {
        openFixture("two-cubes.obj")
        selectView("Front")
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        let cubes = try XCTUnwrap(PlateScreen.capture(app).find(.object, in: canvasArea()), "The cubes are drawn").bounds
        openCut()
        setCutZ(5)
        foldToolWindow()
        // The right cube's upper half, seen from the front.
        windowPoint(CGPoint(x: cubes.maxX - cubes.width / 6, y: cubes.minY + cubes.height * 0.25)).press(forDuration: 1.2)
        settle(3)
        snapshot("184-1-piece-moved")
        expandToolWindow()
        XCTAssertFalse(app.descendants(matching: .any)["Cut to parts"].firstMatch.isEnabled, "Cut to parts is off while pieces are picked")
        wait(until: "isEnabled == true", app.buttons["Perform cut"], 10)
        tapButton("Perform cut")
        XCTAssertTrue(app.staticTexts["Cut position"].waitForNonExistence(timeout: 30), "The tool closes with the cut")
        settle(3)
        let sizes = objectSizes()
        attachText("184-sizes", "\(sizes)")
        snapshot("184-2-cut-by-parts")
        XCTAssertEqual(Set(sizes), [[10, 10, 5], [30, 10, 10]], "The left cube's top, and the rest")
        tapCanvasButton("Undo")
        settle(3)

        // Draw cut line: a vertical line between the cubes.
        openObjectList()
        tapListRow("two-cubes.obj")
        closeSidebar()
        settle(2)
        // The gap between the two cubes as they are drawn now, from the front, in the filament's teal.
        let shells = PlateScreen.capture(app).all(.object, in: canvasArea(), minimum: 40).prefix(2).map(\.bounds).sorted { $0.minX < $1.minX }
        let gap = shells.count == 2 ? (shells[0].maxX + shells[1].minX) / 2 : cubes.midX
        attachText("184-gap", "\(shells) → \(gap)")
        openCut()
        tapButton("Draw cut line")
        foldToolWindow()
        windowPoint(CGPoint(x: gap, y: cubes.minY - 30)).press(forDuration: 0.3, thenDragTo: windowPoint(CGPoint(x: gap, y: cubes.maxY + 30)), withVelocity: .slow, thenHoldForDuration: 0.3)
        settle(3)
        snapshot("184-3-cut-line")
        expandToolWindow()
        wait(until: "isEnabled == true", app.buttons["Perform cut"], 10)
        tapButton("Perform cut")
        XCTAssertTrue(app.staticTexts["Cut position"].waitForNonExistence(timeout: 30), "The tool closes with the cut")
        settle(3)
        let byLine = objectSizes()
        attachText("184-line-sizes", "\(byLine)")
        snapshot("184-4-cut-by-line")
        XCTAssertEqual(byLine.count, 2, "Two objects")
        XCTAssertTrue(byLine.allSatisfy { ($0.first ?? 0) < 20 }, "The vertical plane between the cubes parts them: \(byLine)")
    }

    // MARK: Helpers

    /// OrcaSlicer offers no Cut in the Simple mode (GLGizmoCut3D's
    /// on_is_activable()), which a fresh install starts in: the scenarios passed
    /// on simulators the settings scenarios had left in the Expert mode. The
    /// process tab's switch goes to the Advanced mode when the tool is missing.
    @MainActor
    func leaveSimpleMode() {
        guard !app.buttons["Cut"].waitForExistence(timeout: 3) else { return }
        let driver = SettingsScenarioDriver(self)
        driver.openSidebar()
        driver.chooseMode("Advanced")
        driver.closeSidebar()
        settle()
    }

    /// The cut tool opened on the selected copy, its window shown.
    @MainActor
    func openCut() {
        leaveSimpleMode()
        tapToolbarButton("Cut")
        XCTAssertTrue(app.staticTexts["Cut"].waitForExistence(timeout: 10), "The Cut window opens")
        XCTAssertTrue(app.staticTexts["Cut position"].waitForExistence(timeout: 10), "The window describes the plane")
        settle()
    }

    /// The field of "Cut position".
    @MainActor
    func cutZField() -> XCUIElement? {
        let caption = app.staticTexts["Cut position"].firstMatch
        guard caption.waitForExistence(timeout: 5) else { return nil }
        let row = caption.frame
        return app.textFields.allElementsBoundByIndex.first { $0.frame.minY <= row.midY && $0.frame.maxY >= row.midY }
    }

    /// The plane's Z as the window shows it.
    @MainActor
    func cutZ() -> Double {
        Double(((cutZField()?.value as? String) ?? "").replacingOccurrences(of: ",", with: ".")) ?? .nan
    }

    @MainActor
    func setCutZ(_ z: Double) {
        guard let field = cutZField() else { return XCTFail("The window has no Cut position") }
        typeReplacing(field, String(format: "%.2f\n", z))
        settle(2)
    }

    /// The middle of the plane's sphere (the yellow grabber) in the 3D view.
    @MainActor
    func yellowGrabber(_ screen: PlateScreen) -> CGPoint? {
        let pixels = self.pixels()
        let area = canvasArea()
        guard let found = pixels.bounds(in: area, where: { $0.r > 180 && $0.g > 150 && $0.b < 90 }) else { return nil }
        return CGPoint(x: found.midX, y: found.midY)
    }

    /// The sizes of the objects on the plate, each selected in turn from the object list.
    @MainActor
    func objectSizes() -> [[Double]] {
        openObjectList()
        let rows = objectListRows()
        var sizes: [[Double]] = []
        var seen: [String: Int] = [:]
        for name in rows {
            let index = seen[name, default: 0]
            seen[name] = index + 1
            tapListRow(name, index: index)
            settle(1)
            let lines = infoLines()
            if lines.first?.hasPrefix("Object name: ") == true {
                sizes.append(sizeLine().map { ($0 * 100).rounded() / 100 })
            }
        }
        closeSidebar()
        return sizes
    }
}

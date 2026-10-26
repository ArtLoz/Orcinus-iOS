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
        for _ in 0..<3 { steps.app.buttons["Previous move"].tap() }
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
        for _ in 0..<6 { steps.app.buttons["Previous move"].tap() }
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
            profile.tap()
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

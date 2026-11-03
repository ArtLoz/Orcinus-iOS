import UIKit
import XCTest

/// The tools of the Prepare page (status table rows 97–109, stage M5): the
/// variable layer height, text and SVG, measuring, brim ears, assembling,
/// a part loaded from a file and reloaded from disk, the mesh booleans, and
/// the Move, Rotate and Scale windows of a copy and of a part. On a tablet
/// standing up the tools stand in the column down the left edge and their
/// windows beside it. Each step attaches a screenshot.
final class ToolScenarios: ToolScenarioCase {
    /// Row 97. The variable layer height (GLCanvas3D::LayersEditing): the
    /// toolbar's button opens the window and the bar of the selected cube; a
    /// finger held on the middle of the bar adds detail there (more layers in
    /// the slice) and Reset becomes enabled; Adaptive and Smooth change the
    /// profile, Undo takes Smooth back, the object list's mark opens the tool,
    /// and Reset gives the plain 100 layers again. While the tool is open a
    /// touch on empty space keeps the selection and a held finger opens no
    /// menu. The bar is drawn again after the Setup Wizard covered the page.
    @MainActor
    func testVariableLayerHeight() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        let plain = sliceLayerCount()
        XCTAssertEqual(plain, 100, "The cube of 20 mm in layers of 0.2 mm")
        let withoutBar = pixels()

        // The window, in Orca's words, and the bar once the window is folded.
        tapToolbarButton("Variable layer height")
        XCTAssertTrue(app.staticTexts["Variable layer height"].waitForExistence(timeout: 10), "The window opens")
        XCTAssertTrue(app.staticTexts["Loading..."].waitForNonExistence(timeout: 30), "The engine describes the cube")
        for label in ["Add detail", "Remove detail", "Reset to base", "Smoothing", "Adaptive", "Smooth"] {
            XCTAssertTrue(app.buttons[label].exists, "The window offers \(label)")
        }
        XCTAssertFalse(app.buttons["Reset"].isEnabled, "Reset waits for a profile of the cube's own")
        snapshot("97-1-window")
        foldToolWindow()
        let bar = try XCTUnwrap(layerBar(comparedWith: withoutBar), "The bar stands at the right")
        snapshot("97-2-bar")

        // While the tool is open, a touch on empty space keeps the cube selected, and a finger held there opens no menu.
        emptySpot().tap()
        settle(1)
        XCTAssertGreaterThan(objectNameNotices(), 0, "The cube stays selected")
        emptySpot().press(forDuration: 1.2)
        XCTAssertFalse(app.collectionViews.firstMatch.waitForExistence(timeout: 2), "No menu while the tool is open")

        // A finger held on the middle of the bar: thinner layers there.
        windowPoint(CGPoint(x: bar.midX, y: bar.midY)).press(forDuration: 3)
        settle(2)
        tapCanvasButton("Fit camera to scene or selected object.")
        settle(2)
        snapshot("97-3-detail-added")
        expandToolWindow()
        wait(until: "isEnabled == true", app.buttons["Reset"], 20, "Reset is enabled once the profile is the cube's own")
        foldToolWindow()
        let detailed = sliceLayerCount()
        XCTAssertGreaterThan(detailed ?? 0, 100, "Added detail slices into more layers")

        // Adaptive: thicker layers on the cube's flat sides.
        expandToolWindow()
        tapButton("Adaptive")
        settle(3)
        foldToolWindow()
        snapshot("97-4-adaptive")
        let adaptive = sliceLayerCount()
        XCTAssertLessThan(adaptive ?? 100, 100, "Adaptive slices the cube into fewer layers")

        // Smooth, and Undo, which gives Adaptive's profile back.
        expandToolWindow()
        tapButton("Smooth")
        settle(3)
        foldToolWindow()
        snapshot("97-5-smooth")
        tapCanvasButton("Undo")
        settle(3)
        snapshot("97-6-undo")
        XCTAssertEqual(sliceLayerCount(), adaptive, "Undo gives Adaptive's profile back")

        // The object list marks the cube, and its mark opens the tool.
        expandToolWindow()
        tapButton("Done")
        XCTAssertTrue(app.staticTexts["Variable layer height"].waitForNonExistence(timeout: 5), "Done closes the window")
        openObjectList()
        let mark = sidebarButton("Variable layer height")
        XCTAssertNotNil(mark, "The cube's row has the mark of its profile")
        snapshot("97-7-list-mark")
        mark.map { touch($0) }
        closeSidebar()
        XCTAssertTrue(app.staticTexts["Variable layer height"].waitForExistence(timeout: 10), "The mark opens the tool")

        // Reset: the plain profile, 100 layers.
        tapButton("Reset")
        wait(until: "isEnabled == false", app.buttons["Reset"], 20, "Reset leaves the plain profile")
        XCTAssertEqual(sliceLayerCount(), 100, "The plain profile slices into 100 layers")

        // The Setup Wizard covers the page and closes: the bar is drawn again.
        foldToolWindow()
        tapCanvasButton("Fit camera to scene or selected object.")
        XCTAssertNotNil(layerBar(comparedWith: withoutBar), "The bar is drawn")
        let before = pixels()
        openAndCloseSetupWizard()
        // The page comes back with the window unfolded, as Compose's remembered folds go with the
        // page that left the composition.
        foldToolWindow()
        settle(2)
        snapshot("97-8-after-the-wizard")
        let after = try XCTUnwrap(layerBar(comparedWith: withoutBar), "The bar is drawn after the wizard closed")
        // The layers' colours fill the bar again, not the canvas's background with the profile alone:
        // its shade is the one it had (the stripes may stand a pixel apart).
        let shadeBefore = before.mean(in: after).brightness, shadeAfter = pixels().mean(in: after).brightness
        attachText("97-bar-shade", "\(shadeBefore) → \(shadeAfter)")
        XCTAssertEqual(shadeAfter, shadeBefore, accuracy: 15, "The bar is drawn as before the wizard")
    }

    /// Row 106. The Move window's "World coordinates" / "Object coordinates"
    /// (do_render_move_window()): a copy turned a quarter about Z, moved 10 mm
    /// along its own X in object coordinates ("Translate(Relative)", fields at
    /// 0), moves along world Y; world coordinates show the position again, and
    /// a copy newly selected starts in world coordinates.
    @MainActor
    func testMoveWindowWorldAndObjectCoordinates() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        // A quarter turn about Z.
        tapToolbarButton("Rotate")
        let relative = app.staticTexts["Rotate (relative)"].firstMatch
        XCTAssertTrue(relative.waitForExistence(timeout: 5), "The Rotate window opens")
        typeReplacing(positionFields(relative)[2], "90\n")
        settle()
        tapButton("Done")
        _ = relative.waitForNonExistence(timeout: 5)

        tapToolbarButton("Move")
        let caption = app.staticTexts["Position"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The Move window shows the position")
        XCTAssertTrue(app.buttons["World coordinates"].firstMatch.exists, "A copy starts in world coordinates")
        let start = fieldValues(caption)
        snapshot("106-1-world")

        chooseCoordinates("World coordinates", "Object coordinates")
        let translate = app.staticTexts["Translate(Relative)"].firstMatch
        XCTAssertTrue(translate.waitForExistence(timeout: 5), "Object coordinates translate by what is typed")
        XCTAssertEqual(fieldValues(translate), [0, 0, 0], "The fields start at 0")
        settle()
        snapshot("106-2-object-coordinates")
        typeReplacing(positionFields(translate)[0], "10\n")
        settle(2)
        snapshot("106-3-moved-along-its-x")
        XCTAssertEqual(fieldValues(translate), [0, 0, 0], "The fields stay at 0")

        chooseCoordinates("Object coordinates", "World coordinates")
        XCTAssertTrue(caption.waitForExistence(timeout: 5))
        let moved = fieldValues(caption)
        attachText("106-positions", "\(start) → \(moved)")
        XCTAssertEqual(moved[0], start[0], accuracy: 0.02, "The turned copy does not move along world X")
        XCTAssertEqual(abs(moved[1] - start[1]), 10, accuracy: 0.02, "It moves 10 mm along world Y, its own X")
        XCTAssertEqual(moved[2], start[2], accuracy: 0.02)

        // Another copy selected starts in world coordinates (change_cs_by_selection()).
        chooseCoordinates("World coordinates", "Object coordinates")
        XCTAssertTrue(translate.waitForExistence(timeout: 5))
        tapButton("Done")
        tapToolbarButton("Add instance")
        settle(2)
        tapToolbarButton("Move")
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The new copy shows its position")
        XCTAssertTrue(app.buttons["World coordinates"].firstMatch.exists, "The new copy starts in world coordinates")
        snapshot("106-4-new-copy-world")
        tapButton("Done")
    }

    /// Row 107. A part chosen in the object list (Selection::Volume): the Move
    /// window starts in object coordinates with the part's offset, a typed X
    /// moves the part alone, the X arrow drags it alone, and it stays selected.
    @MainActor
    func testMoveAPartAlone() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        selectCylinderPart()

        tapToolbarButton("Move")
        let caption = app.staticTexts["Position"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The Move window shows the part's position")
        XCTAssertTrue(app.buttons["Object coordinates"].firstMatch.exists, "A part starts in object coordinates")
        let start = fieldValues(caption)
        snapshot("107-1-part-move")
        typeReplacing(positionFields(caption)[0], String(format: "%.2f\n", start[0] + 15))
        settle(2)
        XCTAssertEqual(fieldValues(caption)[0], start[0] + 15, accuracy: 0.02, "The part's offset in the object")
        XCTAssertTrue(app.staticTexts["Part name: Generic-Cylinder"].exists, "The part stays selected")
        snapshot("107-2-part-moved")

        // The X arrow drags the part alone.
        let screen = PlateScreen.capture(app)
        let x = try XCTUnwrap(screen.find(.x, in: canvasArea()), "The X arrow is drawn")
        drag(from: x.center, by: CGVector(dx: 50, dy: 0))
        settle(2)
        let dragged = fieldValues(caption)
        attachText("107-positions", "\(start) → \(dragged)")
        XCTAssertGreaterThan(dragged[0], start[0] + 15.5, "The X arrow moves the part along X")
        XCTAssertEqual(dragged[1], start[1], accuracy: 0.02)
        XCTAssertTrue(app.staticTexts["Part name: Generic-Cylinder"].exists, "The part stays selected")
        snapshot("107-3-part-dragged")

        // World coordinates: where the part is on the plate.
        chooseCoordinates("Object coordinates", "World coordinates")
        XCTAssertTrue(caption.waitForExistence(timeout: 5))
        snapshot("107-4-part-world")
        tapButton("Done")
        openObjectList()
        tapListRow("Test cube 20 mm")
        closeSidebar()
        waitFor(10, "The cube is selected") { self.infoLines().first == "Object name: Test cube 20 mm" }
        XCTAssertNotEqual(sizeLine(), [20, 20, 20], "The object grows with its part moved out: \(infoLines())")
    }

    /// Row 108. A part's Rotate window: Rotate (relative) X 90° lays the
    /// cylinder on its side, about its own centre, the cube standing; the
    /// absolute rotation shows 90, and the reset to zero stands it up again.
    @MainActor
    func testRotateAPartAlone() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        selectCylinderPart()
        let size = partSize()
        tapToolbarButton("Rotate")
        let relative = app.staticTexts["Rotate (relative)"].firstMatch
        XCTAssertTrue(relative.waitForExistence(timeout: 5), "The Rotate window opens on the part")
        snapshot("108-1-part-rotate")
        typeReplacing(positionFields(relative)[0], "90\n")
        settle(3)
        let absolute = app.staticTexts["Rotate (absolute)"].firstMatch
        XCTAssertEqual(fieldValues(absolute)[0], 90, accuracy: 0.05, "The part's own rotation")
        snapshot("108-2-part-rotated")
        let turned = partSize()
        attachText("108-sizes", "\(size) → \(turned)")
        XCTAssertEqual(turned[1], size[2], accuracy: 0.05, "Lying on its side, the cylinder's height runs along Y")
        XCTAssertEqual(turned[2], size[1], accuracy: 0.05)
        XCTAssertTrue(app.staticTexts["Part name: Generic-Cylinder"].exists, "The part stays selected")
        // Seen from the front, the cylinder lying along Y is a circle (by eye on the screenshot).
        tapButton("Done")
        selectView("Front")
        snapshot("108-3-front-view")
        selectView("Default View")
        tapToolbarButton("Rotate")
        XCTAssertTrue(relative.waitForExistence(timeout: 5))
        let zero = app.buttons["Reset current rotation to real zeros."].firstMatch
        XCTAssertTrue(zero.waitForExistence(timeout: 5), "The reset to zero shows")
        touch(zero)
        settle(3)
        XCTAssertEqual(fieldValues(absolute), [0, 0, 0], "The reset to zero")
        XCTAssertEqual(partSize(), size, "The cylinder stands again")
        snapshot("108-4-part-reset")
        tapButton("Done")
    }

    /// Row 109. A part's Scale window: "Part coordinates" by default with the
    /// world and object ones, 50 % halves the cylinder along every axis about
    /// its own origin, Reset gives 100 % back.
    @MainActor
    func testScaleAPartAlone() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        selectCylinderPart()
        let size = partSize()
        tapToolbarButton("Scale")
        let ratio = app.staticTexts["Scale"].firstMatch
        XCTAssertTrue(ratio.waitForExistence(timeout: 5), "The Scale window opens on the part")
        XCTAssertTrue(app.buttons["Part coordinates"].firstMatch.exists, "A part scales in its own coordinates at first")
        let combo = app.buttons["Part coordinates"].firstMatch.frame
        tapButton("Part coordinates")
        for option in ["World coordinates", "Object coordinates"] {
            XCTAssertTrue(app.buttons[option].firstMatch.waitForExistence(timeout: 5), "The window offers \(option)")
        }
        snapshot("109-1-coordinates")
        // The menu's own item, not the combo box under it.
        app.buttons.matching(identifier: "Part coordinates").allElementsBoundByIndex.first { $0.frame != combo }.map { touch($0) }
        settle()
        typeReplacing(positionFields(ratio)[0], "50\n")
        settle(3)
        snapshot("109-2-half")
        let half = partSize()
        attachText("109-sizes", "\(size) → \(half)")
        for axis in 0..<3 { XCTAssertEqual(half[axis], size[axis] / 2, accuracy: 0.05, "Half the size along every axis") }
        XCTAssertEqual(fieldValues(ratio), [50, 50, 50], "The part's own scale")
        // World coordinates show 100 % (the scale is relative there).
        chooseCoordinates("Part coordinates", "World coordinates")
        settle()
        XCTAssertEqual(fieldValues(ratio), [100, 100, 100], "World coordinates show 100 %")
        chooseCoordinates("World coordinates", "Part coordinates")
        let reset = app.buttons["Reset scale"].firstMatch
        XCTAssertTrue(reset.waitForExistence(timeout: 5), "Reset shows while the part is scaled")
        touch(reset)
        settle(3)
        XCTAssertEqual(partSize(), size, "Reset gives the size back")
        snapshot("109-3-reset")
        tapButton("Done")
    }

    /// Row 98. Embossed text on the selected cube: the toolbar's button puts a
    /// text part on the cube and opens Orca's window (the text, Style, Font with
    /// italic and bold, Height, Depth, Advanced, the operation, Reset, Done);
    /// the font list shows what the system has; a new text changes the part's
    /// mesh. An SVG part from "Add part" → "SVG" opens the SVG window.
    @MainActor
    func testEmbossedTextAndSvg() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapToolbarButton("Embossed text")
        let title = app.staticTexts["Emboss"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 90), "The text window opens")
        settle(3)
        snapshot("98-1-text-window")
        for label in ["Style", "Font", "Height", "Depth", "Advanced", "Operation", "Join", "Cut"] {
            XCTAssertTrue(app.staticTexts[label].firstMatch.exists, "The window has \(label)")
        }
        // Modifier only outside the Simple mode (draw_model_type()), which a fresh install starts
        // in; the scenarios of the settings leave the Expert mode behind.
        attachText("98-modifier", "Modifier offered: \(app.staticTexts["Modifier"].firstMatch.exists)")
        XCTAssertEqual(infoLines().first, "Part name: Embossed text", "The text is a part of the cube")
        // What the system's fonts give the text without Roboto, Noto Serif and Droid Sans Mono:
        // the style "First font" of the first family the font files name.
        let style = buttonInRow(of: "Style")?.label ?? "none"
        let firstFont = buttonInRow(of: "Font")?.label ?? "none"
        attachText("98-first-font", "Style \(style), font \(firstFont), part \(infoLines())")

        // The font list: every family the system's font files give, each in its font; Helvetica picked.
        buttonInRow(of: "Font").map { touch($0) }
        // The filter's field, under its hint "Search".
        let hint = app.staticTexts["Search"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 60), "The font list opens with its filter")
        let hintCentre = CGPoint(x: hint.frame.midX, y: hint.frame.midY)
        let search = app.textFields.allElementsBoundByIndex.first { $0.frame.contains(hintCentre) } ?? app.textFields.firstMatch
        settle(2)
        snapshot("98-2-fonts")
        let families = app.buttons.allElementsBoundByIndex.map(\.label).filter { $0.hasSuffix(", Embossed text") }
        attachText("98-families-first", families.joined(separator: "\n"))
        touch(search)
        search.typeText("Helvetica")
        let helvetica = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Helvetica,'")).firstMatch
        XCTAssertTrue(helvetica.waitForExistence(timeout: 10), "The filter finds Helvetica")
        snapshot("98-3-filtered")
        touch(helvetica)
        XCTAssertTrue(app.staticTexts["Font"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Helvetica,'")).firstMatch.waitForNonExistence(timeout: 10), "The list closes on the font")
        waitFor(60, "Helvetica gives the text its letters: \(infoLines())") { (self.number(in: self.infoLines().last) ) > 12 }
        let embossed = number(in: infoLines().last)
        XCTAssertEqual(buttonInRow(of: "Font")?.label, "Helvetica", "The font is Helvetica")
        settle(2)
        snapshot("98-4-helvetica")

        // Another text: the part's mesh is made again; bold gives it the bold face.
        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        XCTAssertTrue(field.exists, "The text's field")
        // Keys typed at once, then a key at a time, as a finger types: each one embosses the text
        // anew, and the box keeps the keyboard's focus and every key. (On iOS the window went for a
        // frame as the text was embossed anew, and the box lost the focus and keys with it.) The
        // field is touched at its end, and again whenever it lost the focus; the times are counted.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        settle(0.6)
        app.typeText(" typed fast")
        waitFor(30, "The keys typed at once: \(field.value ?? "")") { (field.value as? String) == "Embossed text typed fast" }
        var refocused = 0
        for key in Array(repeating: XCUIKeyboardKey.delete.rawValue, count: 28) + ["O", "r", "c", "a"] {
            if (field.value(forKey: "hasKeyboardFocus") as? Bool) != true {
                field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
                refocused += 1
                settle(0.6)
            }
            app.typeText(key)
            settle(0.4)
        }
        attachText("98-focus-lost", "The text box lost the focus \(refocused) times in 32 keys")
        XCTAssertEqual(refocused, 0, "The text box keeps the keyboard's focus")
        XCTAssertEqual(field.value as? String, "Orca", "The text typed")
        waitFor(60, "The new text is embossed") { let count = self.number(in: self.infoLines().last); return count > 12 && count != embossed }
        settle(2)
        let orca = number(in: infoLines().last)
        let regular = sizeLine()
        snapshot("98-5-new-text")
        tapButton("Set bold")
        XCTAssertTrue(app.buttons["Unset bold"].firstMatch.waitForExistence(timeout: 10), "The style is bold")
        // Found on iOS: the box shows the bold face, the part keeps the regular one's mesh. The shared
        // C++ (emboss.cpp's font_file()) keeps one cache of glyph shapes per font file, made with the
        // boldness, skew and face of the style that read them first; Helvetica's bold face is in the
        // same file, and a boldness is too. Left to the Android version (see the report).
        XCTExpectFailure("Bold leaves the part's mesh as it was") {
            waitFor(30, "Bold embosses the text again: \(regular) → \(infoLines())") { self.sizeLine() != regular && !self.sizeLine().isEmpty }
        }
        snapshot("98-6-bold")
        attachText("98-triangles", "Embossed text \(embossed), Orca \(orca), bold \(infoLines())")
        tapButton("Done")
        XCTAssertTrue(title.waitForNonExistence(timeout: 10), "Done closes the window")
        settle(2)
        openObjectList()
        let rows = objectListRows()
        attachText("98-rows", "\(rows)")
        snapshot("98-7-text-part-listed")
        XCTAssertTrue(rows.contains("Orca"), "The text part is listed by its text: \(rows)")

        // An SVG part from the object list's Add part.
        M7Files.put(URL(fileURLWithPath: Fixtures.path("app/UITests/Fixtures/square.svg")), as: "orcinus-square.svg")
        tapListRow("Test cube 20 mm")
        openListMenu("Test cube 20 mm")
        chooseMenuItem("Add part")
        chooseSheetRow("SVG")
        openInPicker("orcinus-square.svg")
        let svg = app.staticTexts["SVG"].firstMatch
        XCTAssertTrue(svg.waitForExistence(timeout: 60), "The SVG window opens")
        if app.buttons["Objects"].exists { closeSidebar() }
        settle(3)
        snapshot("98-8-svg-window")
        attachTree("98-svg-window")
        XCTAssertTrue(svg.exists, "The SVG window stays open")
        for label in ["Depth", "Size", "Mirror"] {
            XCTAssertTrue(app.staticTexts[label].firstMatch.exists, "The SVG window has \(label)")
        }
        attachText("98-svg-part", "\(infoLines())")
        tapButton("Done")
        settle()
    }

    /// Row 99. Measure on the cube: its top and front faces are "Plane" and
    /// "Plane" at 90°; "Restart selection" clears them; a point picked on the
    /// front face measures its distance to the top, whose "Edit to scale"
    /// scales the cube by the typed distance.
    @MainActor
    func testMeasureFacesAndEditToScale() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        // The cube's lit top face and its darker front face, by their shades of the filament's teal.
        let screen = pixels()
        let area = canvasArea()
        let topFace = try XCTUnwrap(screen.bounds(in: area) { $0.g > $0.r + 40 && $0.brightness > 120 }, "The top face is drawn")
        let frontFace = try XCTUnwrap(screen.bounds(in: area) { $0.g > $0.r + 25 && $0.brightness < 110 && $0.brightness > 40 }, "The front face is drawn")
        attachText("99-faces", "top \(topFace), front \(frontFace)")
        let top = CGPoint(x: topFace.midX, y: topFace.midY)
        let front = CGPoint(x: frontFace.midX, y: frontFace.midY)
        tapToolbarButton("Measure")
        XCTAssertTrue(app.staticTexts["Measure"].firstMatch.waitForExistence(timeout: 10), "The Measure window opens")
        XCTAssertEqual(app.staticTexts.matching(identifier: "None").count, 2, "Nothing is picked yet")
        snapshot("99-1-window")
        foldToolWindow()
        windowPoint(top).tap()
        settle(1.5)
        windowPoint(front).tap()
        settle(2)
        snapshot("99-2-two-planes")
        expandToolWindow()
        XCTAssertEqual(app.staticTexts.matching(identifier: "Plane").count, 2, "Both faces are planes")
        XCTAssertTrue(app.staticTexts["90.000°"].firstMatch.exists, "The faces meet at 90°")
        XCTAssertTrue(app.buttons["Copy to clipboard"].firstMatch.exists, "The angle can be copied")
        snapshot("99-3-angle")
        tapButton("Restart selection")
        settle()
        XCTAssertEqual(app.staticTexts.matching(identifier: "None").count, 2, "Restart selection clears both")

        // The top face and a point of the front face: their distance, and Edit to scale.
        foldToolWindow()
        windowPoint(top).tap()
        settle(1.5)
        expandToolWindow()
        touch(app.switches.matching(NSPredicate(format: "label CONTAINS 'Select point'")).firstMatch)
        foldToolWindow()
        windowPoint(CGPoint(x: frontFace.midX, y: frontFace.minY + frontFace.height * 0.8)).tap()
        settle(2)
        snapshot("99-4-point-to-plane")
        let edit = app.buttons["Edit to scale"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "The distance's label offers Edit to scale")
        // The label's distance, "11.569 mm".
        let label = app.staticTexts.allElementsBoundByIndex.first { abs($0.frame.midY - edit.frame.midY) < 6 && $0.frame.maxX <= edit.frame.minX + 2 }
        let distance = number(in: label?.label)
        attachText("99-distance", "\(label?.label ?? "none")")
        XCTAssertGreaterThan(distance, 1, "The point's distance to the top")
        touch(edit)
        let scale = app.buttons["Scale all"].firstMatch
        XCTAssertTrue(scale.waitForExistence(timeout: 5), "Edit to scale asks for the distance")
        // The dialog's field, which holds the distance.
        let field = app.textFields.allElementsBoundByIndex.first { abs(number(in: ($0.value as? String)?.replacingOccurrences(of: ",", with: ".")) - distance) < 0.01 }
        XCTAssertNotNil(field, "The dialog's field")
        if let field { typeReplacing(field, String(format: "%.3f", distance * 2)) }
        snapshot("99-5-edit-to-scale")
        // Enter is "Scale all", as the button is.
        field?.typeText("\n")
        settle(3)
        if scale.exists { touch(scale) }
        settle(3)
        snapshot("99-6-scaled")
        expandToolWindow()
        tapButton("Done")
        _ = app.staticTexts["Measure"].firstMatch.waitForNonExistence(timeout: 5)
        // Twice the distance the label reads to three decimals, as the dialog's field takes it.
        waitFor(10, "The cube is scaled twice: \(infoLines())") { self.sizeLine().count == 3 && self.sizeLine().allSatisfy { abs($0 - 40) < 0.01 } }
    }

    /// Row 100. Brim Ears: Orca's window with the warning that the object's
    /// brim is not painted and its link; Auto-generate puts ears at the cube's
    /// corners, which the slice prints as a brim; All removes them, and the
    /// slice has no brim.
    @MainActor
    func testBrimEarsAutoGenerateAndRemove() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        selectView("Top")
        tapToolbarButton("Brim Ears")
        XCTAssertTrue(app.staticTexts["Brim Ears"].firstMatch.waitForExistence(timeout: 10), "The Brim Ears window opens")
        for label in ["Head diameter", "Max angle", "Detection radius", "Section view"] {
            XCTAssertTrue(app.staticTexts[label].firstMatch.exists, "The window has \(label)")
        }
        let warning = app.staticTexts["Warning: The brim type is not set to \"painted\", the brim ears will not take effect!"]
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "Orca's warning of a brim not painted")
        snapshot("100-1-window")
        tapButton("Set the brim type of this object to \"painted\"")
        XCTAssertTrue(warning.waitForNonExistence(timeout: 10), "The link paints the object's brim")
        XCTAssertFalse(app.buttons["All"].isEnabled, "No ears to remove yet")
        tapButton("Auto-generate")
        wait(until: "isEnabled == true", app.buttons["All"], 20, "Auto-generate puts ears")
        foldToolWindow()
        settle(2)
        snapshot("100-2-ears")
        expandToolWindow()
        tapButton("Done")
        settle()
        let eared = try XCTUnwrap(slicePlate())
        attachText("100-eared", eared.features.description)
        XCTAssertGreaterThan(eared.count(of: "Brim"), 0, "The ears print as a brim")

        tapToolbarButton("Brim Ears")
        XCTAssertTrue(app.staticTexts["Brim Ears"].firstMatch.waitForExistence(timeout: 10))
        wait(until: "isEnabled == true", app.buttons["All"], 10, "The ears are kept")
        tapButton("All")
        wait(until: "isEnabled == false", app.buttons["All"], 10, "All removes the ears")
        snapshot("100-3-removed")
        tapButton("Done")
        settle()
        let plain = try XCTUnwrap(slicePlate())
        XCTAssertEqual(plain.count(of: "Brim"), 0, "No ears, no brim")
    }

    /// Row 103. "Load..." of Add part and Add modifier: the file picked joins
    /// the cube as a part named after it, with its size and volume, one Undo
    /// step, selected; a modifier from a file is listed as one.
    @MainActor
    func testLoadAPartFromAFile() throws {
        M7Files.put(URL(fileURLWithPath: Fixtures.path("app/UITests/Fixtures/block-2x20x10.obj")), as: "orcinus-block.obj")
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        openObjectList()
        openListMenu("Test cube 20 mm")
        chooseMenuItem("Add part")
        snapshot("103-1-add-part-sheet")
        chooseSheetRow("Load...")
        openInPicker("orcinus-block.obj")
        XCTAssertTrue(listRow("orcinus-block.obj").waitForExistence(timeout: 30), "The part is listed under the cube")
        waitFor(10, "The new part is selected") { self.infoLines().first == "Part name: orcinus-block.obj" }
        attachText("103-part", "\(infoLines())")
        XCTAssertEqual(sizeLine(), [2, 20, 10], "The part's size")
        XCTAssertTrue(infoLines().contains("Volume: 400 mm³"), "The part's volume")
        snapshot("103-2-part-loaded")
        closeSidebar()
        tapCanvasButton("Undo")
        settle(2)
        openObjectList()
        XCTAssertFalse(listRow("orcinus-block.obj").exists, "One Undo takes the part away")

        openListMenu("Test cube 20 mm")
        chooseMenuItem("Add modifier")
        chooseSheetRow("Load...")
        let note = app.staticTexts["Switch to per-object setting mode to edit modifier settings."].firstMatch
        openInPicker("orcinus-block.obj")
        if note.waitForExistence(timeout: 4) { tapButton("OK") }
        XCTAssertTrue(listRow("orcinus-block.obj").waitForExistence(timeout: 30), "The modifier is listed under the cube")
        settle(2)
        snapshot("103-3-modifier-loaded")
        attachText("103-rows", "\(objectListRows())")
        closeSidebar()
    }

    /// Row 104. "Reload from disk" of the object's menu reads the file the
    /// model came from again: the file changed in On My iPhone, the object
    /// takes the new mesh; "Reload All" of the empty space's menu reads it
    /// once more.
    @MainActor
    func testReloadFromDisk() throws {
        let cube = try Data(contentsOf: URL(fileURLWithPath: Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj")))
        let block = try Data(contentsOf: URL(fileURLWithPath: Fixtures.path("app/UITests/Fixtures/block-2x20x10.obj")))
        M7Files.remove(["orcinus-reload.obj"])
        let file = try XCTUnwrap(M7Files.put(cube, as: "orcinus-reload.obj"), "The model is On My iPhone")
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        tapToolbarButton("Add model")
        openInPicker("orcinus-reload.obj")
        XCTAssertTrue(canvasLabel("orcinus-reload.obj").waitForExistence(timeout: 30), "The model is on the plate")
        waitFor(10, "The model is selected") { self.infoLines().first == "Object name: orcinus-reload.obj" }
        XCTAssertEqual(sizeLine(), [20, 20, 20])
        snapshot("104-1-loaded")

        // The file changes on the disk.
        try block.write(to: file)
        openCanvasMenu("orcinus-reload.obj")
        chooseMenuItem("Reload from disk")
        settle(3)
        snapshot("104-2-reloaded")
        let ask = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Please select the file'")).firstMatch
        if ask.exists {
            attachText("104-asked", ask.label)
            XCTFail("The app asks for the file it can read")
            return
        }
        waitFor(20, "The object takes the new mesh: \(infoLines())") { self.sizeLine() == [2, 20, 10] }

        // Reload All of the empty space's menu.
        try cube.write(to: file)
        emptySpot().tap()
        // The plate's menu: a finger held on the bed beside the model (PartPlate's menu).
        let bed = try XCTUnwrap(PlateScreen.capture(app).find(.bed, in: canvasArea()), "The bed is drawn").bounds
        windowPoint(CGPoint(x: bed.minX + bed.width * 0.15, y: bed.maxY - bed.height * 0.2)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "A finger held on the bed opens the plate's menu")
        snapshot("104-3-plate-menu")
        chooseMenuItem("Reload All")
        settle(3)
        openObjectList()
        tapListRow("orcinus-reload.obj")
        closeSidebar()
        waitFor(20, "Reload All reads the file again: \(infoLines())") { self.sizeLine() == [20, 20, 20] }
        snapshot("104-3-reload-all")
    }

    /// Row 101. The assembly view of a loaded model with a part: "Assembly
    /// View" shows it without the bed, with Return, the explosion ratio that
    /// spreads the part and grows the assembly's box, the section view and the
    /// assembly's information; Return gives the 3D view back. The Assemble
    /// tool with two cubes selected: two faces picked, "Center coincidence"
    /// moves the second cube onto the first.
    @MainActor
    func testAssemblyViewAndTheAssembleTool() throws {
        openFixture("orcinus-test-base.obj")
        openObjectList()
        addPart(to: "orcinus-test-base.obj", "Add part", "Cylinder")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForExistence(timeout: 15), "The part is listed")
        tapListRow("orcinus-test-base.obj")
        closeSidebar()
        XCTAssertTrue(app.buttons["Assembly View"].firstMatch.isEnabled, "A loaded model has its place in the assembly view")
        tapToolbarButton("Assembly View")
        if !app.staticTexts["Explosion Ratio"].firstMatch.waitForExistence(timeout: 10) {
            snapshot("101-assembly-view-missed")
            attachTree("101-assembly-view-missed")
            tapToolbarButton("Assembly View")
        }
        XCTAssertTrue(app.staticTexts["Return"].firstMatch.waitForExistence(timeout: 10) || app.buttons["Return"].firstMatch.exists, "The assembly view opens")
        XCTAssertTrue(app.staticTexts["Explosion Ratio"].firstMatch.waitForExistence(timeout: 5), "The explosion ratio")
        XCTAssertTrue(app.staticTexts["Section View"].firstMatch.exists, "The section view")
        settle(2)
        snapshot("101-1-assembly-view")
        // A touch on the model selects it: the assembly's information shows.
        if let model = PlateScreen.capture(app).find(.object, in: canvasArea()) {
            windowPoint(model.center).tap()
        }
        XCTAssertTrue(app.staticTexts["Assembly Info"].firstMatch.waitForExistence(timeout: 10), "The selection's assembly information")
        let info = assemblyInfo()
        try XCTUnwrap(slider("Explosion Ratio"), "The explosion slider").adjust(toNormalizedSliderPosition: 1)
        settle(3)
        snapshot("101-2-exploded")
        let exploded = assemblyInfo()
        // The information tells the exploded size, as the selection's yellow box grows; selected
        // again, the selection tells the same.
        if let model = PlateScreen.capture(app).find(.object, in: canvasArea()) {
            windowPoint(model.center).tap()
            settle(2)
        }
        let reselected = assemblyInfo()
        attachText("101-info", "before \(info), exploded \(exploded), selected again \(reselected)")
        print("Assembly Info before \(info), exploded \(exploded), selected again \(reselected)")
        XCTAssertFalse(exploded.isEmpty, "The exploded selection's information")
        XCTAssertNotEqual(exploded.last, info.last, "Assembly Info tells the exploded size")
        XCTAssertEqual(exploded, reselected, "Selected again, the selection tells the exploded size too")
        if let section = app.sliders.allElementsBoundByIndex.first(where: { $0.frame.midY < (slider("Explosion Ratio")?.frame.minY ?? 0) }) {
            section.adjust(toNormalizedSliderPosition: 0.5)
            settle(2)
            snapshot("101-3-section")
        }
        let back = app.buttons["Return"].firstMatch.exists ? app.buttons["Return"].firstMatch : app.staticTexts["Return"].firstMatch
        touch(back)
        XCTAssertTrue(app.staticTexts["Explosion Ratio"].firstMatch.waitForNonExistence(timeout: 10), "Return gives the 3D view back")
        snapshot("101-4-returned")

        // The Assemble tool: two cubes, both selected.
        tapCanvasButton("Undo")
        settle(2)
        addTestCube()
        arrangePlate()
        selectAll()
        // From the top the cubes stand apart, their top faces in sight.
        selectView("Top")
        settle(2)
        let cubes = PlateScreen.capture(app).all(.object, in: canvasArea(), minimum: 40).prefix(2).map(\.bounds).sorted { $0.minX < $1.minX }
        XCTAssertEqual(cubes.count, 2, "Two cubes are drawn")
        tapToolbarButton("Assemble")
        XCTAssertTrue(app.staticTexts["Assemble"].firstMatch.waitForExistence(timeout: 10), "The Assemble window opens")
        snapshot("101-5-assemble-window")
        attachTree("101-assemble-window")
        guard cubes.count == 2 else { return }
        foldToolWindow()
        for cube in cubes {
            windowPoint(CGPoint(x: cube.midX, y: cube.midY)).tap()
            settle(2)
        }
        snapshot("101-6-two-faces")
        expandToolWindow()
        let centres = app.buttons["Center coincidence"].firstMatch
        XCTAssertTrue(centres.waitForExistence(timeout: 5), "Two faces offer Center coincidence")
        touch(centres)
        settle(3)
        foldToolWindow()
        snapshot("101-7-centres")
        expandToolWindow()
        tapButton("Done")
        settle(2)
        let after = PlateScreen.capture(app).all(.object, in: canvasArea(), minimum: 40).map(\.bounds)
        attachText("101-after", "\(cubes) → \(after)")
        // The second cube stands where the first is: Orca's warning that they are too close.
        let collision = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'collisions may be caused'")).firstMatch
        XCTAssertTrue(collision.waitForExistence(timeout: 10), "The second cube stands on the first")
    }

    /// Row 105. Mesh boolean of the cube and its cylinder part: the window
    /// (Union, Difference, Intersection, Part 1 and Part 2 with Select), the
    /// volumes picked with a touch, Union makes one mesh "… - union", the tool
    /// closes and is no more enabled for the object of one volume.
    @MainActor
    func testMeshBooleanUnion() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        let cubeAlone = try XCTUnwrap(PlateScreen.capture(app).find(.object, in: canvasArea()), "The cube is drawn").bounds
        openObjectList()
        addPart(to: "Test cube 20 mm", "Add part", "Cylinder")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForExistence(timeout: 15), "The part is listed")
        tapListRow("Test cube 20 mm")
        closeSidebar()
        settle()
        snapshot("105-1-cube-and-cylinder")
        let both = try XCTUnwrap(PlateScreen.capture(app).find(.object, in: canvasArea()), "The object is drawn").bounds
        attachText("105-bounds", "cube \(cubeAlone), with the part \(both)")
        // The cylinder stands where the object's box grew past the cube's.
        let cylinder = both.maxX > cubeAlone.maxX + 4
            ? CGPoint(x: (cubeAlone.maxX + both.maxX) / 2, y: both.midY)
            : CGPoint(x: (both.minX + cubeAlone.minX) / 2, y: both.midY)
        let cube = CGPoint(x: cubeAlone.midX, y: cubeAlone.midY)

        tapToolbarButton("Mesh boolean")
        XCTAssertTrue(app.staticTexts["Mesh Boolean"].firstMatch.waitForExistence(timeout: 10), "The window opens")
        for label in ["Part 1", "Part 2"] { XCTAssertTrue(app.staticTexts[label].exists, "The window has \(label)") }
        snapshot("105-2-window")
        foldToolWindow()
        windowPoint(cube).tap()
        settle(1.5)
        windowPoint(cylinder).tap()
        settle(1.5)
        expandToolWindow()
        snapshot("105-3-picked")
        XCTAssertEqual(app.buttons.matching(identifier: "1 selected").count, 2, "Both volumes are picked")
        let union = app.buttons.matching(identifier: "Union").allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }
        XCTAssertEqual(union?.isEnabled, true, "Union can be made")
        union.map { touch($0) }
        XCTAssertTrue(app.staticTexts["Mesh Boolean"].firstMatch.waitForNonExistence(timeout: 30), "The tool closes")
        settle(2)
        snapshot("105-4-union")
        openObjectList()
        let rows = objectListRows()
        attachText("105-rows", "\(rows)")
        XCTAssertFalse(rows.contains("Generic-Cylinder"), "The cylinder joined the cube: \(rows)")
        tapListRow("Test cube 20 mm")
        closeSidebar()
        settle()
        XCTAssertFalse(app.buttons["Mesh boolean"].firstMatch.isEnabled, "One volume: no more boolean")
    }
}

// MARK: Helpers of the tool scenarios

/// What the scenarios of the Prepare page's tools share.
class ToolScenarioCase: CanvasMenuScenarioCase {
    override func record(_ issue: XCTIssue) {
        var issue = issue
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "failure"
        attachment.lifetime = .keepAlways
        issue.add(attachment)
        super.record(issue)
    }

    /// Attaches the accessibility tree of the app as it is now.
    @MainActor
    func attachTree(_ name: String) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Attaches a text.
    @MainActor
    func attachText(_ name: String, _ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Folds the tool's window into its title row, which leaves the model in sight.
    @MainActor
    func foldToolWindow() {
        let fold = app.buttons["Collapse the panel"].firstMatch
        if fold.waitForExistence(timeout: 3) { touch(fold) }
        _ = app.buttons["Expand the panel"].firstMatch.waitForExistence(timeout: 3)
        settle(1)
    }

    /// Unfolds the tool's window.
    @MainActor
    func expandToolWindow() {
        let expand = app.buttons["Expand the panel"].firstMatch
        if expand.waitForExistence(timeout: 3) { touch(expand) }
        _ = app.buttons["Collapse the panel"].firstMatch.waitForExistence(timeout: 3)
        settle(0.5)
    }

    /// The slider in the row of a window's label.
    @MainActor
    func slider(_ label: String) -> XCUIElement? {
        let text = app.staticTexts[label].firstMatch
        guard text.waitForExistence(timeout: 5) else { return nil }
        let row = text.frame
        return app.sliders.allElementsBoundByIndex.first { $0.frame.minY <= row.midY && $0.frame.maxY >= row.midY }
    }

    /// The first button right of a window's label, in its row (a combo box).
    @MainActor
    func buttonInRow(of label: String) -> XCUIElement? {
        let text = app.staticTexts[label].firstMatch
        guard text.waitForExistence(timeout: 5) else { return nil }
        let row = text.frame
        return app.buttons.allElementsBoundByIndex
            .filter { $0.frame.minY <= row.midY && $0.frame.maxY >= row.midY && $0.frame.minX > row.maxX }
            .min { $0.frame.minX < $1.frame.minX }
    }

    /// A button of the sidebar (which stands at the left), not of the canvas.
    @MainActor
    func sidebarButton(_ label: String) -> XCUIElement? {
        let width = app.windows.firstMatch.frame.width
        let limit = width >= 840 ? 360 : min(width * 0.9, 400)
        return app.buttons.matching(identifier: label).allElementsBoundByIndex.first { $0.frame.maxX <= limit && $0.isHittable }
    }

    /// Slices the plate from Prepare, reads the layers of the slice the preview shows, and goes back to Prepare.
    @MainActor
    func sliceLayerCount() -> Int? {
        slicePlate()?.layers
    }

    /// Slices the plate from Prepare, waits for the G-code and the preview's layers, goes back to
    /// Prepare, and gives the G-code.
    @MainActor
    func slicePlate() -> PlateGcode? {
        let started = Date()
        let slice = app.buttons["Slice plate"].firstMatch
        XCTAssertTrue(slice.waitForExistence(timeout: 10), "Slice plate shows")
        wait(until: "isEnabled == true", slice, 60)
        slice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        wait(until: "isSelected == true", app.buttons["Preview"], 30, "The slice shows the preview")
        // The slice's G-code, newer than the touch.
        waitFor(300, "The plate is sliced") {
            guard let gcode = PlateGcode.latest(),
                  let date = try? gcode.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return false }
            return date > started
        }
        let slider = app.descendants(matching: .any)["Layer slider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 60), "The preview shows the toolpaths")
        settle(2)
        let gcode = PlateGcode.latest()
        let shown = (slider.value as? String)?.split(separator: "–").last.flatMap { Int($0) }
        XCTAssertEqual(shown, gcode?.layers, "The preview shows the G-code's layers")
        tapButton("Prepare")
        wait(until: "isSelected == true", app.buttons["Prepare"], 10)
        settle()
        return gcode
    }

    /// The variable layer height bar: the longest run of points down the bar's column (70 points
    /// wide at the right, 12 from the edge) that differ from `reference`, a screenshot without it.
    @MainActor
    func layerBar(comparedWith reference: CanvasPixels) -> CGRect? {
        let now = pixels()
        let frame = app.windows.firstMatch.frame
        let x = frame.width - 12 - 35
        var best: (start: CGFloat, end: CGFloat)?
        var start: CGFloat?
        var y: CGFloat = 0
        while y <= frame.height {
            let point = CGPoint(x: x, y: y)
            let differs = now.color(at: point).distance(to: reference.color(at: point)) > 12
            if differs, start == nil { start = y }
            if !differs || y + 2 > frame.height, let begun = start {
                if y - begun > (best.map { $0.end - $0.start } ?? 0) { best = (begun, y) }
                start = nil
            }
            y += 2
        }
        guard let best, best.end - best.start > 60 else { return nil }
        return CGRect(x: frame.width - 12 - 70, y: best.start, width: 70, height: best.end - best.start)
    }

    /// The numbers of the fields in the row of a window's caption, from the left.
    @MainActor
    func fieldValues(_ caption: XCUIElement) -> [Double] {
        positionFields(caption).map { Double((($0.value as? String) ?? "").replacingOccurrences(of: ",", with: ".")) ?? .nan }
    }

    /// The coordinates of the Move or Scale window: its combo box showing `current`, then `option`.
    @MainActor
    func chooseCoordinates(_ current: String, _ option: String) {
        let combo = app.buttons[current].firstMatch
        XCTAssertTrue(combo.waitForExistence(timeout: 5), "The window shows \(current)")
        let frame = combo.frame
        touch(combo)
        // The menu's item, which may stand over the combo box: not the combo box itself.
        let items = app.buttons.matching(identifier: option)
        waitFor(5, "The combo box offers \(option)") { items.allElementsBoundByIndex.contains { $0.frame != frame } }
        items.allElementsBoundByIndex.last { $0.frame != frame }.map { touch($0) }
        settle()
    }

    /// A touch in the middle of an element: the 3D view's accessibility element, which covers the
    /// windows over it, makes XCUITest call their buttons not hittable.
    @MainActor
    func touch(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is shown")
        reveal(element)
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// A tool's window taller than its room scrolls (ScrollingColumn): the window is dragged
    /// until `element` stands in the part of it in sight.
    ///
    /// Only an element of the column itself: the window's title row (its fold button, Done)
    /// stands over the column, outside it, and a drag from the column's top would start on the
    /// window's first button, which a column too short to scroll takes as a touch (on a phone,
    /// "Enforce supports" of the support painting).
    @MainActor
    func reveal(_ element: XCUIElement) {
        for _ in 0..<6 {
            let frame = element.frame
            let type = element.elementType
            // The scroll view of the window holding the element's column, whose frame is what is in sight.
            let column = app.scrollViews.allElementsBoundByIndex.first { view in
                let shown = view.frame
                let outside = frame.maxY > shown.maxY + 1 || frame.minY < shown.minY - 1
                return shown.height > 80 && shown.minX <= frame.midX && shown.maxX >= frame.midX && outside &&
                    frame.midY > shown.minY - 600 && frame.midY < shown.maxY + 900 &&
                    view.descendants(matching: type).allElementsBoundByIndex.contains { $0.frame == frame }
            }
            guard let column else { return }
            let shown = column.frame
            let up = frame.maxY > shown.maxY
            let distance = min(up ? frame.maxY - shown.maxY + 40 : shown.minY - frame.minY + 40, shown.height - 48)
            let from = CGPoint(x: shown.minX + 16, y: up ? shown.maxY - 24 : shown.minY + 24)
            let to = CGPoint(x: shown.minX + 16, y: up ? from.y - distance : from.y + distance)
            windowPoint(from).press(forDuration: 0.05, thenDragTo: windowPoint(to), withVelocity: .slow, thenHoldForDuration: 0.3)
            settle(0.5)
        }
    }

    /// Types `text` into a field in place of what it holds: the field touched by its middle (the
    /// 3D view's element makes the windows' fields not hittable), the keys typed into the focus.
    @MainActor
    func typeReplacing(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 5), "\(field) is shown")
        // At the end of its text, which the deletes take back.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        settle(0.6)
        let current = (field.value as? String) ?? ""
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 4) + text)
    }

    /// A choice of a tool's window (PaintingChoices): its button touched until it is filled with
    /// the accent's teal, as the chosen one is (the buttons carry no selected trait).
    @MainActor
    func choose(_ label: String) {
        let button = app.buttons[label].firstMatch
        for _ in 0..<3 {
            touch(button)
            settle(0.8)
            let frame = button.frame
            let colour = pixels().color(at: CGPoint(x: frame.midX, y: frame.midY + min(10, frame.height * 0.3)))
            if colour.g > colour.r + 40 { return }
        }
        XCTFail("\(label) is not chosen")
    }

    /// A slider's thumb dragged past its start, so it stands at the very least of its range
    /// (adjust(toNormalizedSliderPosition: 0) can stop short of it).
    @MainActor
    func slideToStart(_ slider: XCUIElement) {
        let position = max(min(slider.normalizedSliderPosition, 1), 0)
        slider.coordinate(withNormalizedOffset: CGVector(dx: position, dy: 0.5))
            .press(forDuration: 0.2, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: -0.5, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.2)
        settle(1)
    }

    /// A touch on the button labelled `label`.
    @MainActor
    func tapButton(_ label: String) {
        touch(app.buttons[label].firstMatch)
    }

    /// A cylinder added to the selected test cube as a part, chosen alone in the object list.
    @MainActor
    func selectCylinderPart() {
        openObjectList()
        addPart(to: "Test cube 20 mm", "Add part", "Cylinder")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForExistence(timeout: 15), "The part is listed")
        tapListRow("Generic-Cylinder")
        closeSidebar()
        waitFor(10, "The part is selected alone") { self.infoLines().first == "Part name: Generic-Cylinder" }
        settle()
    }

    /// The assembly view's "Assembly Info": the texts after "Volume:" and "Size:".
    @MainActor
    func assemblyInfo() -> [String] {
        let texts = app.staticTexts.allElementsBoundByIndex
        return ["Volume:", "Size:"].compactMap { caption in
            guard let label = texts.first(where: { $0.label == caption }) else { return nil }
            let row = label.frame
            return texts.first { $0.frame.minX > row.maxX && abs($0.frame.midY - row.midY) < 4 }?.label
        }
    }

    /// The selection's size from the info notification's "Size: X x Y x Z mm".
    @MainActor
    func sizeLine() -> [Double] {
        guard let line = infoLines().first(where: { $0.hasPrefix("Size: ") }) else { return [] }
        return line.dropFirst(6).replacingOccurrences(of: " mm", with: "").components(separatedBy: " x ")
            .map { Double($0.replacingOccurrences(of: ",", with: ".")) ?? .nan }
    }

    /// The selected part's size, rounded to hundredths.
    @MainActor
    func partSize() -> [Double] {
        settle(1)
        return sizeLine().map { ($0 * 100).rounded() / 100 }
    }

    /// The 3D view's area under the toolbar and the open window, over the controls at the bottom.
    @MainActor
    func canvasArea() -> CGRect {
        let frame = app.windows.firstMatch.frame
        var bottom = frame.height * 0.88
        // Over Undo and the notifications at the bottom.
        let undo = app.buttons["Undo"].firstMatch
        if undo.exists { bottom = min(bottom, undo.frame.minY - 8) }
        let notice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: ' OR label BEGINSWITH 'Part name: '")).firstMatch
        if notice.exists { bottom = min(bottom, notice.frame.minY - 24) }
        // Under a folded tool window's title row.
        var top = frame.height * 0.2
        let fold = app.buttons["Expand the panel"].firstMatch
        // A wide window's column of tools down the left edge, and the tool's window beside it, at the top.
        var left: CGFloat = 0
        let move = app.buttons["Move"].firstMatch
        if wide, move.exists, move.frame.minX < 100, move.frame.minY > 100 {
            left = move.frame.maxX + 8
            if fold.exists { top = max(top, fold.frame.maxY + 12) }
        } else if fold.exists {
            top = max(top, fold.frame.maxY + 12)
        }
        return CGRect(x: left, y: top, width: frame.width - left, height: max(bottom - top, 40))
    }

    /// A finger put down at a window point and dragged by `offset`, held at its end.
    @MainActor
    func drag(from point: CGPoint, by offset: CGVector) {
        windowPoint(point).press(
            forDuration: 0.3,
            thenDragTo: windowPoint(CGPoint(x: point.x + offset.dx, y: point.y + offset.dy)),
            withVelocity: .slow,
            thenHoldForDuration: 0.3
        )
    }

    /// The sidebar's "Setup Wizard" (Help's ShowUserGuide()), and the wizard's back button, which closes it.
    @MainActor
    func openAndCloseSetupWizard() {
        let expand = app.buttons["Expand sidebar"].firstMatch
        if expand.exists { expand.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        let wizard = app.buttons["Setup Wizard"].firstMatch
        XCTAssertTrue(wizard.waitForExistence(timeout: 10), "The sidebar offers the Setup Wizard")
        for _ in 0..<20 where !wizard.isHittable {
            windowPoint(0.2, 0.8).press(forDuration: 0.05, thenDragTo: windowPoint(0.2, 0.3), withVelocity: .fast, thenHoldForDuration: 0.1)
        }
        wizard.tap()
        XCTAssertTrue(app.navigationBars["Printer Selection"].waitForExistence(timeout: 30), "The Setup Wizard opens")
        settle(2)
        snapshot("wizard")
        app.navigationBars.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Printer Selection"].waitForNonExistence(timeout: 15), "The wizard closes")
        closeSidebar()
        settle()
    }
}

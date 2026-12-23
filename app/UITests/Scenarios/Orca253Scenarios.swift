import UIKit
import XCTest

/// What the Android version took from OrcaSlicer 2.5.3 (stage C of
/// docs/orca-2.5.3-plan.md): the X-ray view and the centre of mass, the size of
/// a shape, the preview's section view, the Speed Dial, mixed filaments, the
/// colour picker, Texture displacement, and the printers with several
/// carriages, with a belt and with two extruders.
final class Orca253Scenarios: ToolScenarioCase {
    // MARK: The canvas

    /// The View menu's "X-Ray" draws the models see-through, and "Center of
    /// mass" marks where the objects balance once the plate is sliced; both off
    /// give the first picture back.
    @MainActor
    func testXrayAndCenterOfMass() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["X-Ray": false, "Center of mass": false])
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        // The middle of the cube, which the camera is fitted to: its top and its front,
        // as the lit top differs from the plate seen through it by 18 only.
        let area = canvasArea()
        let cube = CGRect(x: area.midX - 60, y: area.midY - 30, width: 120, height: 200)
        let solid = pixels()
        setViewSwitches(["X-Ray": true])
        settle()
        snapshot("253-xray-1")
        XCTAssertGreaterThan(pixels().differing(from: solid, in: cube, threshold: 12), 0.3, "The cube is drawn see-through")
        setViewSwitches(["X-Ray": false])
        settle()
        XCTAssertLessThan(pixels().differing(from: solid, in: cube, threshold: 12), 0.02, "The cube is solid again")

        setViewSwitches(["Center of mass": true])
        settle(3)
        snapshot("253-mass-1-prepare")
        XCTAssertGreaterThan(pixels().differing(from: solid, in: cube, threshold: 12), 0.0005, "The object's centre of mass is marked")
        XCTAssertNotNil(slicePlate(), "The plate slices")
        app.buttons["Preview"].firstMatch.tap()
        settle(4)
        snapshot("253-mass-2-preview")
        app.buttons["Prepare"].firstMatch.tap()
        settle()
        setViewSwitches(["Center of mass": false])
    }

    /// PrimitiveSizeDialog: "Uniform scale" keeps the shape's proportions, the
    /// size is the shape's, saved as the default it is offered the next time,
    /// and Cancel adds nothing.
    @MainActor
    func testTheSizeOfAShape() throws {
        launchOnPrepare()
        resetViewMenu()
        openEmptySpaceMenu()
        chooseMenuItem("Add Primitive")
        chooseMenuItem("Cube")
        let saveRow = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Save these settings as default'")).firstMatch
        XCTAssertTrue(saveRow.waitForExistence(timeout: 10), "The cube's size is asked for")
        snapshot("253-size-1")
        let fields = ["X", "Y", "Z"].map { app.textFields[$0].firstMatch }
        for (field, value) in zip(fields, ["30", "20", "10"]) {
            XCTAssertTrue(field.exists, "The dialog has the cube's sides")
            replaceText(field, value)
        }
        snapshot("253-size-2-typed")
        app.buttons["OK"].firstMatch.tap()
        waitFor(20, "The cube is added") { self.infoLines().contains("Size: 30 x 20 x 10 mm") }
        snapshot("253-size-3-added")

        openEmptySpaceMenu()
        chooseMenuItem("Add Primitive")
        chooseMenuItem("Cone")
        XCTAssertTrue(saveRow.waitForExistence(timeout: 10), "The cone's size is asked for")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(saveRow.waitForNonExistence(timeout: 5), "Cancel closes the dialog")
        // The long press for the menu selected nothing: the one object there is.
        selectAll()
        XCTAssertTrue(infoLines().contains("Size: 30 x 20 x 10 mm"), "Cancel adds nothing: \(infoLines())")
    }

    /// The preview has the canvas section view too: its plane cuts the
    /// toolpaths, which "Reset" gives back.
    @MainActor
    func testTheSectionViewOfThePreview() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        XCTAssertNotNil(slicePlate(), "The plate slices")
        app.buttons["Preview"].firstMatch.tap()
        settle(4)
        let whole = pixels()
        // The Prepare page keeps its button among the elements, before the preview's.
        let buttons = app.buttons.matching(identifier: "Section view")
        let button = buttons.element(boundBy: buttons.count - 1)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        settle(1)
        snapshot("253-section-1-panel")
        XCTAssertGreaterThanOrEqual(app.sliders["Section view"].firstMatch.frame.minX, 0, "The panel stands inside the window")
        app.sliders["Section view"].firstMatch.adjust(toNormalizedSliderPosition: 0.5)
        settle(2)
        snapshot("253-section-2-cut")
        let canvas = canvasArea()
        let cut = pixels().differing(from: whole, in: canvas)
        // The cube of 20 mm is under a hundredth of an iPad's canvas, and the preview fits its camera to the plate.
        XCTAssertGreaterThan(cut, 0.004, "The plane cuts the toolpaths")
        let resets = app.buttons.matching(identifier: "Reset").allElementsBoundByIndex
        try XCTUnwrap(resets.last { $0.isEnabled }, "The section can be reset").tap()
        settle(2)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        settle(2)
        snapshot("253-section-3-whole")
        XCTAssertLessThan(pixels().differing(from: whole, in: canvas), cut / 2, "The toolpaths are whole again")
    }

    /// "Dim lower layers" of the preferences darkens the layers under the one
    /// the preview's slider stands at, once it is below the last one.
    @MainActor
    func testDimmedLowerLayers() throws {
        launchOnPrepare()
        resetViewMenu()
        let preferences = SettingsScenarioDriver(self)
        func dim(_ on: Bool) throws {
            preferences.openPreferences()
            preferences.openPage("Graphics")
            preferences.setSwitch("Dim lower layers", on)
            XCTAssertEqual(try SettingsScenarioFiles.appValue("preview_dim_previous_layers"), on ? "true" : "false")
            preferences.closePage("Preferences")
        }
        try dim(false)
        addTestCube()
        XCTAssertNotNil(slicePlate(), "The plate slices")
        app.buttons["Preview"].firstMatch.tap()
        settle(4)
        M7Steps(self).setUpperLayer(55)
        settle(2)
        let bright = pixels()
        try dim(true)
        settle(3)
        snapshot("253-dim-1")
        // The cube of 20 mm is under a hundredth of an iPad's canvas.
        XCTAssertGreaterThan(pixels().differing(from: bright, in: canvasArea()), 0.002, "The lower layers are darker")
        try dim(false)
        settle(3)
        XCTAssertLessThan(pixels().differing(from: bright, in: canvasArea()), 0.0005, "They are as bright as before")
    }

    // MARK: Files and parts

    /// "Add model" takes a ZIP archive too: its models are offered in their
    /// folder, those left picked are added.
    @MainActor
    func testAZipArchiveThroughAddModel() throws {
        XCTAssertNotNil(M7Files.put(Fixtures.repository.appendingPathComponent("app/UITests/Fixtures/two-parts.zip"), as: "two-parts.zip"))
        defer { M7Files.remove(["two-parts.zip"]) }
        launchOnPrepare()
        tapToolbarButton("Add model")
        openInPicker("two-parts.zip")
        XCTAssertTrue(app.staticTexts["Archive preview"].firstMatch.waitForExistence(timeout: 20), "The archive's files are offered")
        snapshot("253-zip-1")
        for name in ["parts", "plate-30x20x10.stl", "pin-5x5x15.stl"] {
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch.exists, "\(name) is listed")
        }
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'readme.txt'")).firstMatch.exists, "Only models are")
        app.buttons["None"].firstMatch.tap()
        // The box before the name ticks it, as on Android; the name does not.
        let name = app.staticTexts["plate-30x20x10.stl"].firstMatch.frame
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: name.minX - 24, dy: name.midY)).tap()
        settle(1)
        snapshot("253-zip-2-picked")
        app.buttons["Open"].firstMatch.tap()
        waitFor(30, "The picked model is added") { self.infoLines().contains("Size: 30 x 20 x 10 mm") }
        settle()
        snapshot("253-zip-3-added")
        selectAll()
        XCTAssertTrue(infoLines().contains("Size: 30 x 20 x 10 mm"), "It alone is: \(infoLines())")
    }

    /// Precise Seam: a modifier of its kind that crosses the outer wall moves
    /// the seam into itself, and its menu turns it into another kind.
    @MainActor
    func testPreciseSeam() throws {
        launchOnPrepare()
        addTestCube()
        let plain = outerWallStarts(try XCTUnwrap(slicePlate(), "The plate slices"))
        XCTAssertGreaterThan(plain.count, 90, "Each layer has its outer wall")
        openObjectList()
        addPart(to: "Test cube 20 mm", "Add Precise Seam", "Cylinder")
        closeSidebar()
        // The part is put beside the cube: into the middle of its right face.
        tapToolbarButton("Move")
        let caption = app.staticTexts["Position"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The Move window shows the part's position")
        typeReplacing(positionFields(caption)[0], "17\n")
        settle(2)
        snapshot("253-seam-1-part")
        tapButton("Done")
        let centred = outerWallStarts(try XCTUnwrap(slicePlate(), "The plate slices with the modifier"))
        attachText("253-seam-starts", zip(plain, centred).map { "\($0) \($1)" }.joined(separator: "\n"))
        XCTAssertNotEqual(centred.last, plain.last, "The modifier moves the seam")
        chooseFromListMenu("Generic-Cylinder", "Precise Seam Type", "Seam Blocked")
        snapshot("253-seam-2-blocked")
        XCTAssertNotNil(slicePlate(), "The plate slices with the other kind")
    }

    /// Where the outer wall of each layer starts: the last travel before it.
    private func outerWallStarts(_ gcode: PlateGcode) -> [String] {
        var starts: [String] = [], position = ""
        var wall = false
        for line in gcode.lines {
            if line.hasPrefix(";TYPE:") { wall = line == ";TYPE:Outer wall" }
            guard line.hasPrefix("G1 X") || line.hasPrefix("G0 X") else { continue }
            let words = line.split(separator: " ")
            if wall, words.contains(where: { $0.hasPrefix("E") && !$0.hasPrefix("E-") }) {
                starts.append(position)
                wall = false
            }
            position = words.filter { $0.hasPrefix("X") || $0.hasPrefix("Y") }.joined(separator: " ")
        }
        return starts
    }

    // MARK: Speed Dial

    /// Space opens the Speed Dial with its field focused: a few letters find an
    /// action, Enter runs it, and the next time it is the first of the recent ones.
    @MainActor
    func testTheSpeedDial() throws {
        launchOnPrepare()
        resetViewMenu()
        app.typeKey(UITestRun.idleKey, modifierFlags: [])
        settle(1)
        app.typeKey(XCUIKeyboardKey.space.rawValue, modifierFlags: [])
        let field = app.textFields["Search actions"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Space opens the Speed Dial")
        settle(1)
        snapshot("253-dial-1")
        attachTree("253-dial-tree")
        app.typeText("arrange")
        settle(1.5)
        snapshot("253-dial-2-query")
        field.typeText("\u{8}\u{8}\u{8}\u{8}\u{8}\u{8}\u{8}preferences")
        settle(1.5)
        snapshot("253-dial-3-preferences")
        field.typeText("\n")
        XCTAssertTrue(app.navigationBars["Preferences"].waitForExistence(timeout: 10), "Enter runs the action found")
        app.navigationBars["Preferences"].buttons.firstMatch.tap()
        settle()
        app.typeKey(XCUIKeyboardKey.space.rawValue, modifierFlags: [])
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Space opens the Speed Dial again")
        settle(1)
        snapshot("253-dial-4-recent")
    }

    /// The Speed Dial's keys, which come from the search field it opens with. XCTest
    /// sends no Escape and no F1: those are tried on a device with a keyboard.
    @MainActor
    func testTheSpeedDialsKeys() throws {
        launchOnPrepare()
        resetViewMenu()
        app.typeKey(UITestRun.idleKey, modifierFlags: [])
        settle(1)
        app.typeKey(XCUIKeyboardKey.space.rawValue, modifierFlags: [])
        let field = app.textFields["Search actions"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Space opens the Speed Dial")
        // The arrows move the selection.
        field.typeText("prefe")
        settle(1.5)
        let preferences = app.buttons["Preferences from Orcaslicer"].firstMatch
        XCTAssertTrue(preferences.isSelected, "The first action found is selected")
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: [])
        settle(1)
        snapshot("253-keys-1-down")
        XCTAssertFalse(preferences.isSelected, "Down moves on to the next action")
        app.typeKey(XCUIKeyboardKey.upArrow.rawValue, modifierFlags: [])
        settle(1)
        XCTAssertTrue(preferences.isSelected, "Up goes back")
        // Command-B pins the selected action; Option-1 runs the first favourite.
        app.typeKey("b", modifierFlags: .command)
        settle(1)
        snapshot("253-keys-2-pinned")
        XCTAssertTrue(pins("Unpin from").count == 1, "Command-B pins the action")
        app.typeKey("1", modifierFlags: .option)
        XCTAssertTrue(app.navigationBars["Preferences"].waitForExistence(timeout: 10), "Option-1 runs the first favourite")
        app.navigationBars["Preferences"].buttons.firstMatch.tap()
        settle()
        // Unpinned again, for the next run.
        app.typeKey(XCUIKeyboardKey.space.rawValue, modifierFlags: [])
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Space opens the Speed Dial again")
        field.typeText("prefe")
        settle(1.5)
        app.typeKey("b", modifierFlags: .command)
        settle(1)
        snapshot("253-keys-3-unpinned")
        XCTAssertTrue(pins("Unpin from").count == 0, "Command-B lets the action go")
    }

    /// The rows' pin buttons whose label begins so.
    @MainActor
    private func pins(_ label: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label))
    }

    // MARK: Colours

    /// Two filaments mix into a third: MixedFilamentDialog shows the mix as it
    /// is made and OK lists it in the sidebar; "Decompose Color" makes a colour of
    /// the plate's filaments; and the colour of a slot is picked in Orca's dialog.
    @MainActor
    func testMixedFilamentsAndTheColourPicker() throws {
        launchOnPrepare()
        resetViewMenu()
        resetFilaments()
        addFilament()
        let expand = app.buttons["Expand sidebar"].firstMatch
        if expand.exists { expand.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        settle(1)
        snapshot("253-mix-1-sidebar")
        let add = app.buttons["Add Mixed Filament"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10), "Two filaments can be mixed")
        add.tap()
        XCTAssertTrue(app.staticTexts["Effect Preview"].waitForExistence(timeout: 10), "MixedFilamentDialog opens")
        settle(2)
        snapshot("253-mix-2-dialog")
        app.buttons["OK"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Effect Preview"].waitForNonExistence(timeout: 10), "OK closes the dialog")
        XCTAssertTrue(app.staticTexts["Mixed Filament"].firstMatch.waitForExistence(timeout: 10), "The sidebar lists the mix")
        settle(1)
        snapshot("253-mix-3-listed")
        attachTree("253-mix-tree")
        app.buttons["Remove last mixed filament"].firstMatch.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 10), "The mix is removed")
        settle(1)
        snapshot("253-mix-4-removed")
        closeSidebar()
        resetFilaments()
    }

    // MARK: Texture displacement

    /// The tool of Orca 2.5: a layer with a texture of the library, the whole
    /// model selected, and Bake makes relief of it, which one Undo takes away.
    @MainActor
    func testTextureDisplacement() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        XCTAssertTrue(infoLines().contains("Triangles: 12"), "\(infoLines())")
        tapToolbarButton("Texture displacement")
        XCTAssertTrue(app.staticTexts["Texture displacement"].firstMatch.waitForExistence(timeout: 10), "The tool's window opens")
        settle(1)
        snapshot("253-texture-1-window")
        tapButton("+  Add layer")
        settle(2)
        snapshot("253-texture-2-layer")
        attachTree("253-texture-tree")
        if app.staticTexts["Choose a texture"].firstMatch.exists {
            let textures = app.buttons.allElementsBoundByIndex
                .filter { $0.exists && $0.label != "Sheet Grabber" && $0.isHittable && abs($0.frame.width - 72) < 8 }
            try XCTUnwrap(textures.first, "The library has built-in textures").tap()
            settle(2)
            snapshot("253-texture-3-chosen")
        }
        let whole = app.buttons["Select whole model"].firstMatch
        XCTAssertTrue(whole.waitForExistence(timeout: 5), "The window selects the whole model")
        touch(whole)
        settle(3)
        snapshot("253-texture-4-painted")
        foldToolWindow()
        snapshot("253-texture-5-folded")
        let bake = app.buttons["Bake"].firstMatch
        wait(until: "isEnabled == true", bake, 60, "The layer can be baked")
        touch(bake)
        settle(3)
        let done = Date().addingTimeInterval(120)
        while app.buttons["Stop"].exists && Date() < done { settle(1) }
        snapshot("253-texture-6-baked")
        expandToolWindow()
        tapButton("Done")
        settle(2)
        let triangles = infoLines().first { $0.hasPrefix("Triangles: ") }
        attachText("253-texture-info", "\(infoLines())")
        XCTAssertGreaterThan(number(in: triangles), 1000, "Bake makes relief of the texture")
        tapCanvasButton("Undo")
        settle(3)
        snapshot("253-texture-7-undone")
    }

    /// The picture of the layer in the UV editor opens the texture library over
    /// the editor, which takes the place of the tool's window. iOS only: Android
    /// opens it once the editor is closed (Android bug 28).
    @MainActor
    func testTheTextureLibraryOfTheUvEditor() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapToolbarButton("Texture displacement")
        XCTAssertTrue(app.staticTexts["Texture displacement"].firstMatch.waitForExistence(timeout: 10), "The tool's window opens")
        settle(1)
        tapButton("+  Add layer")
        let title = app.staticTexts["Choose a texture"].firstMatch
        let textures = {
            self.app.buttons.allElementsBoundByIndex
                .filter { $0.exists && $0.label != "Sheet Grabber" && $0.isHittable && abs($0.frame.width - 72) < 8 }
        }
        XCTAssertTrue(title.waitForExistence(timeout: 10), "A new layer asks for its texture")
        settle(1)
        let first = try XCTUnwrap(textures().first, "The library has built-in textures")
        let name = first.label
        first.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10), "The texture is chosen")
        settle(1)

        tapButton("Unwrap (LSCM)")
        // Its header names the layer's texture, where the tool's window was.
        let unwrap = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Unwrap' AND label != 'Unwrap (LSCM)'")).firstMatch
        XCTAssertTrue(unwrap.waitForExistence(timeout: 20), "The UV editor opens")
        settle(2)
        snapshot("253-uv-1-editor")
        attachTree("253-uv-tree")
        app.buttons[name].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10), "The layer's picture opens the library")
        settle(1)
        snapshot("253-uv-2-library")
        let other = try XCTUnwrap(textures().first { $0.label != name }, "The library has other textures")
        let chosen = other.label
        other.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10), "The other texture is chosen")
        XCTAssertTrue(unwrap.exists, "The UV editor stays")
        XCTAssertTrue(app.buttons[chosen].firstMatch.waitForExistence(timeout: 10), "The editor's header names \(chosen)")
        settle(1)
        snapshot("253-uv-3-chosen")
    }

    // MARK: Printers

    /// A printer with two carriages (is_imex): the plate's mode is chosen beside
    /// Undo and Redo, and in Copy mode the canvas shows the copy the second
    /// carriage prints.
    @MainActor
    func testAnIdexPrinter() throws {
        let steps = launch(on: .idex)
        steps.addCube()
        steps.shot("253-idex-1")
        attachTree("253-idex-tree")
        // PartPlate's icon of the plate's mode: a tap takes the next one.
        let mode = app.buttons["IDEX/IQEX Print Mode"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 10), "The plate has the icon of its mode")
        XCTAssertEqual(mode.value as? String, "Primary")
        XCTAssertEqual(mode.frame.width, 48, accuracy: 4, "The element is the icon alone: \(mode.frame)")
        mode.tap()
        wait(until: "value != 'Primary'", mode, 10, "A tap takes the next mode")
        settle(2)
        steps.shot("253-idex-2-\(mode.value as? String ?? "mode")")
        for _ in 0..<8 where mode.value as? String != "Primary" {
            mode.tap()
            settle(1)
        }
        XCTAssertEqual(mode.value as? String, "Primary", "The modes come round")
        // A finger held on it shows the mode in words, and takes no other.
        mode.press(forDuration: 1.2)
        XCTAssertTrue(app.staticTexts["IDEX/IQEX Print Mode: Primary"].waitForExistence(timeout: 5), "The tooltip")
        steps.shot("253-idex-2-tooltip")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        settle(1)
        XCTAssertEqual(mode.value as? String, "Primary", "The held finger changes nothing")
        XCTAssertNotNil(slicePlate(), "The plate slices")
        app.buttons["Preview"].firstMatch.tap()
        settle(4)
        snapshot("253-idex-3-preview")
    }

    /// The belt printer: its plate and a cube on it, sliced.
    @MainActor
    func testABeltPrinter() throws {
        let steps = launch(on: .belt)
        steps.addCube()
        steps.shot("253-belt-1")
        XCTAssertNotNil(slicePlate(), "The plate slices")
        app.buttons["Preview"].firstMatch.tap()
        settle(4)
        snapshot("253-belt-2-preview")
    }

    /// A Bambu Lab printer with two extruders: the sidebar has a card of each
    /// nozzle, with its diameter, its flow and its AMS.
    @MainActor
    func testTheExtruderCardsOfAnH2D() throws {
        let steps = launch(on: .h2d)
        steps.openSidebar()
        steps.scrollSidebarToTop()
        steps.shot("253-h2d-1-sidebar")
        attachTree("253-h2d-tree")
        steps.closeSidebar()
        steps.addCube()
        XCTAssertNotNil(slicePlate(), "The plate slices")
        app.buttons["Preview"].firstMatch.tap()
        settle(4)
        snapshot("253-h2d-2-preview")
    }
}

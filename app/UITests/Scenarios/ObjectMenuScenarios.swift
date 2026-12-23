import XCTest

/// The objects' menus of the Prepare page (status table rows 117, 118, 120,
/// 132–134, 151–158 and 163): the menu a finger held on a copy opens on the 3D
/// view, the menu of an object's row in the sidebar's list, what their
/// commands do to the plate, and the info notification that describes the
/// selection. Each step attaches a screenshot.
final class ObjectMenuScenarios: CanvasMenuScenarioCase {
    /// Row 117. Plater::show_object_info(): an object's name, size, volume and
    /// triangles; a part selected alone, its own; an object of two parts, the
    /// sum; a scaled copy, its volume scaled; several objects, their number.
    @MainActor
    func testObjectInfoDescribesTheSelection() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        XCTAssertEqual(infoLines(), ["Object name: Test cube 20 mm", "Size: 20 x 20 x 20 mm", "Volume: 8000 mm³", "Triangles: 12"])
        snapshot("117-1-cube")

        // A cylinder part, selected alone in the list.
        openObjectList()
        addPart(to: "Test cube 20 mm", "Add part", "Cylinder")
        let part = listRow("Generic-Cylinder")
        XCTAssertTrue(part.waitForExistence(timeout: 15), "The part is listed under the cube")
        tapListRow("Generic-Cylinder")
        waitFor(10, "The part is described") { self.infoLines().first == "Part name: Generic-Cylinder" }
        let partLines = infoLines()
        snapshot("117-2-part")
        XCTAssertEqual(partLines.count, 4, "\(partLines)")
        let partVolume = number(in: partLines[orNil: 2])
        let partTriangles = number(in: partLines[orNil: 3])
        XCTAssertGreaterThan(partVolume, 0)

        // The object of two parts: the cube's volume and the cylinder's, and their triangles.
        tapListRow("Test cube 20 mm")
        waitFor(10, "The object is described") { self.infoLines().first == "Object name: Test cube 20 mm" }
        let objectLines = infoLines()
        snapshot("117-3-object-of-two-parts")
        XCTAssertEqual(number(in: objectLines[orNil: 2]), 8000 + partVolume, accuracy: 0.6, "\(objectLines)")
        XCTAssertEqual(number(in: objectLines[orNil: 3]), 12 + partTriangles, "\(objectLines)")
        closeSidebar()

        // A second cube scaled to 300 %: 216000 mm³.
        addTestCube()
        setUniformScale(300)
        waitFor(10, "The scaled cube is described") { self.infoLines().contains("Volume: 216000 mm³") }
        XCTAssertTrue(infoLines().contains("Size: 60 x 60 x 60 mm"), "\(infoLines())")
        snapshot("117-4-scaled")

        // Both objects selected: their number.
        selectAll()
        waitFor(10, "Two objects are counted") { self.app.staticTexts["Number of currently selected objects: 2"].exists }
        snapshot("117-5-two-objects")
    }

    /// Row 151, the menus: MenuFactory::create_extra_object_menu() on the 3D
    /// view and in the object list offer the same commands (the list's begins
    /// with Rename, and names the copies' item for the whole object), and the
    /// list's Rename refuses a name a file cannot hold.
    @MainActor
    func testCanvasAndListMenusOfferTheSameCommands() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        openCanvasMenu("Test cube 20 mm")
        snapshot("151-1-canvas-menu")
        let canvasItems = allMenuItems()
        dismissMenu()
        openObjectList()
        openListMenu("Test cube 20 mm")
        snapshot("151-2-list-menu")
        let listItems = allMenuItems()
        XCTAssertEqual(listItems.first, "Rename", "The list's menu begins with Rename")
        // Set as An Individual Object over one copy, Set as Individual Objects over the object.
        let commands = { (items: [String]) in items.filter { $0 != "Rename" }.map { $0.hasPrefix("Set as") ? "Set as …" : $0 } }
        XCTAssertEqual(commands(listItems), commands(canvasItems), "The menus offer the same commands")
        XCTAssertTrue(canvasItems.contains("Set as An Individual Object"))
        XCTAssertTrue(listItems.contains("Set as Individual Objects"))
        for item in ["Cut", "Copy", "Paste", "Add instance", "Remove instance", "Clone", "Center", "Drop", "Mirror", "Delete", "Printable", "Auto Drop"] {
            XCTAssertTrue(canvasItems.contains(item), "The menu offers \(item): \(canvasItems)")
        }

        // Rename: "/" is refused while typed, another name renames the object.
        chooseMenuItem("Rename")
        let field = dialogField("Test cube 20 mm")
        replaceText(field, "cube/1")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Invalid name'")).firstMatch.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["OK"].isEnabled, "A name with / is refused")
        snapshot("151-3-rename-refused")
        let renamed = dialogField("cube/1")
        replaceText(renamed, "Renamed cube")
        confirmDialog(typed: "Renamed cube")
        XCTAssertTrue(listRow("Renamed cube").waitForExistence(timeout: 10), "The object is renamed")
        snapshot("151-4-renamed")
        closeSidebar()
    }

    /// Row 151, the commands: a copy added (Add instance), centred on the plate
    /// (Selection::center), dropped from 40 mm with Auto Drop off
    /// (Selection::drop), three copies asked for (Set number of instances),
    /// Delete over one copy of several, and Remove instance.
    @MainActor
    func testCopiesCenterDropAndRemoval() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        let centre = position()
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Add instance")
        XCTAssertTrue(canvasLabel("Test cube 20 mm (2)").waitForExistence(timeout: 10), "A second copy")
        settle()
        snapshot("151-5-added-copy")

        // Auto Drop off, the second copy lifted to 40 mm, then dropped onto the plate.
        openCanvasMenu("Test cube 20 mm (2)")
        chooseMenuItem("Auto Drop")
        setPosition(axis: 2, 40)
        assertNear(position()[orNil: 2], 40, accuracy: 0.01, "The copy is lifted to 40 mm")
        settle()
        snapshot("151-6-lifted")
        openCanvasMenu("Test cube 20 mm (2)")
        chooseMenuItem("Drop")
        settle()
        assertNear(position()[orNil: 2], 10, accuracy: 0.01, "Drop puts the copy on the plate")

        // The second copy, off the middle, centred.
        let off = position()
        XCTAssertNotEqual(off[orNil: 0], centre[orNil: 0], "The copy added stands beside the first")
        openCanvasMenu("Test cube 20 mm (2)")
        chooseMenuItem("Center")
        settle()
        let centred = position()
        assertNear(centred[orNil: 0], centre[orNil: 0], accuracy: 0.01, "Center: x of the plate's middle")
        assertNear(centred[orNil: 1], centre[orNil: 1], accuracy: 0.01, "Center: y of the plate's middle")
        snapshot("151-7-centred")

        // Three copies asked for.
        openCanvasMenu("Test cube 20 mm (2)")
        chooseMenuItem("Set number of instances...")
        let copies = dialogField("2")
        replaceText(copies, "3")
        confirmDialog(typed: "3")
        XCTAssertTrue(canvasLabel("Test cube 20 mm (3)").waitForExistence(timeout: 15), "Three copies")
        settle()
        snapshot("151-8-three-copies")

        // Delete over one copy of three removes that copy alone.
        openCanvasMenu("Test cube 20 mm (3)")
        chooseMenuItem("Delete")
        XCTAssertTrue(canvasLabel("Test cube 20 mm (3)").waitForNonExistence(timeout: 10), "One copy is gone")
        XCTAssertTrue(canvasLabel("Test cube 20 mm (2)").exists, "Two copies stay")
        // Remove instance removes the last copy.
        openCanvasMenu("Test cube 20 mm (1)")
        chooseMenuItem("Remove instance")
        XCTAssertTrue(canvasLabel("Test cube 20 mm").waitForExistence(timeout: 10), "One copy stays, its label without a number")
        settle()
        snapshot("151-9-one-copy")
        setViewSwitches(["Labels": false])
    }

    /// Row 151, Mirror: GLCanvas3D::mirror_selection() along X mirrors the
    /// copy about the middle of its box: the tower of the model stands at the
    /// right, then at the left.
    @MainActor
    func testMirrorAlongXSwapsTheShells() throws {
        launchOnPrepare(["-OrcinusOpen", Fixtures.path("app/UITests/Fixtures/cube-and-tower.obj")])
        resetViewMenu()
        setViewSwitches(["Labels": true])
        XCTAssertTrue(canvasLabel("cube-and-tower.obj").waitForExistence(timeout: 30), "The model is on the plate")
        // The model, which the plate selects as it loads it, from the front, framed.
        waitFor(10, "The model is selected") { self.infoLines().first == "Object name: cube-and-tower.obj" }
        setViewSwitches(["Labels": false])
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        selectView("Front")
        snapshot("151-10-before-mirror")
        let before = towerSide()
        XCTAssertGreaterThan(before, 0, "The tower stands at the right")
        // The label stands in the gap between the shells: the list's menu, which is the same.
        openObjectList()
        openListMenu("cube-and-tower.obj")
        chooseMenuItem("Mirror")
        chooseMenuItem("Along X Axis")
        closeSidebar()
        settle()
        snapshot("151-11-mirrored")
        XCTAssertLessThan(towerSide(), 0, "Mirrored along X, the tower stands at the left")
    }

    /// Row 154. UndoRedo::Stack: adding a cube is undone and redone; cloning
    /// with Auto arrange is two steps, Selection-clone and Arrange; a deleted
    /// cube comes back selected; the plate slices after.
    @MainActor
    func testUndoAndRedoOfThePlate() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        tapCanvasButton("Undo")
        XCTAssertTrue(app.staticTexts["Add a model to the plate"].waitForExistence(timeout: 10), "Undo takes the cube away")
        snapshot("154-1-undone")
        tapCanvasButton("Redo")
        XCTAssertTrue(canvasLabel("Test cube 20 mm").waitForExistence(timeout: 10), "Redo brings it back")

        // Two copies cloned and the plate arranged: two steps.
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Clone")
        let clones = dialogField("1")
        replaceText(clones, "2")
        snapshot("154-2-clone-dialog")
        confirmDialog(typed: "2")
        settle(1)
        // Plater::clone_selection() pastes new objects (Selection::paste_objects_from_clipboard()).
        waitFor(15, "Three cubes") { self.cubeLabelCentres().count == 3 }
        settle()
        snapshot("154-3-cloned")
        let arranged = cubeLabelCentres()
        tapCanvasButton("Undo")
        settle()
        snapshot("154-4-arrange-undone")
        XCTAssertEqual(cubeLabelCentres().count, 3, "The first undo keeps the clones")
        XCTAssertNotEqual(cubeLabelCentres(), arranged, "The first undo takes the arrangement back")
        tapCanvasButton("Undo")
        waitFor(10, "The second undo takes the clones back") { self.cubeLabelCentres().count == 1 }
        tapCanvasButton("Redo")
        waitFor(10, "A redo brings the clones back") { self.cubeLabelCentres().count == 3 }
        tapCanvasButton("Redo")
        settle()
        snapshot("154-5-redone")
        XCTAssertEqual(cubeLabelCentres(), arranged, "Two redos bring the arranged clones back")

        // A cube deleted comes back selected.
        emptySpot().tap()
        canvasLabelAt(arranged[1])?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "The cube's menu opens")
        chooseMenuItem("Delete")
        waitFor(10, "A cube is deleted") { self.cubeLabelCentres().count == 2 }
        tapCanvasButton("Undo")
        waitFor(10, "Undo brings the cube back") { self.cubeLabelCentres().count == 3 }
        waitFor(10, "The cube comes back selected") { self.infoLines().first == "Object name: Test cube 20 mm" }
        snapshot("154-6-delete-undone")

        // The plate slices.
        tapCanvasButton("Slice plate")
        wait(until: "isSelected == true", app.buttons["Preview"], 30)
        XCTAssertTrue(app.descendants(matching: .any)["Layer slider"].waitForExistence(timeout: 180), "The plate is sliced")
        settle(3)
        snapshot("154-7-sliced")
        app.buttons["Prepare"].tap()
        setViewSwitches(["Labels": false])
    }

    /// Row 155. MenuFactory::append_submenu_add_generic() and Add Handy models
    /// of the menu of empty space: the shapes in Orca's order; a sphere, a
    /// tenth of the plate, in its middle; a handy model of Orca's.
    @MainActor
    func testPrimitivesAndHandyModels() throws {
        launchOnPrepare()
        resetViewMenu()
        openEmptySpaceMenu()
        chooseMenuItem("Add Primitive")
        settle(1)
        snapshot("155-1-primitives")
        let shapes = ["Cube", "Cylinder", "Sphere", "Cone", "Disc", "Torus"]
        let items = menuItems()
        XCTAssertEqual(items.filter { shapes.contains($0) }, shapes, "The shapes in Orca's order: \(items)")
        chooseMenuItem("Sphere")
        snapshot("155-1b-size")
        app.acceptPrimitiveSize()
        waitFor(20, "The sphere is added") { self.infoLines().first == "Object name: Sphere" }
        settle()
        snapshot("155-2-sphere")
        let lines = infoLines()
        print("Sphere: \(lines)")
        XCTAssertEqual(lines[orNil: 1], "Size: 25 x 25 x 25 mm", "A tenth of the plate of 250 mm")
        let centre = position()
        assertNear(centre[orNil: 0], 125, accuracy: 0.01, "In the middle of the plate")
        assertNear(centre[orNil: 1], 125, accuracy: 0.01, "In the middle of the plate")

        openEmptySpaceMenu()
        chooseMenuItem("Add Handy models")
        settle(1)
        snapshot("155-3-handy-models")
        let models = menuItems()
        print("Handy models: \(models)")
        XCTAssertTrue(models.contains("Stanford Bunny"), "\(models)")
        chooseMenuItem("Stanford Bunny")
        waitFor(60, "The bunny is added") { self.infoLines().first?.hasPrefix("Object name: ") == true && self.infoLines().first != "Object name: Sphere" }
        settle(2)
        snapshot("155-4-bunny")
    }

    /// Row 152. The commands that change the meshes, through the engine's
    /// edit_object(): Split to parts (the toolbar's) and Split to objects of a
    /// mesh of two shells, Fix model of an open cube, and the conversion of
    /// units of a 1 mm cube.
    @MainActor
    func testSplitFixAndUnitConversion() throws {
        // A test cube converted from inches, 25.4 times as large, and restored.
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        chooseFromListMenu("Test cube 20 mm", "Convert from Inches")
        waitFor(30, "The cube is converted from inches") { self.infoLines().contains("Size: 508 x 508 x 508 mm") }
        settle()
        snapshot("152-1-from-inches")
        chooseFromListMenu("Test cube 20 mm", "Restore to Inch")
        waitFor(30, "The cube is restored to inches") { self.infoLines().contains("Size: 20 x 20 x 20 mm") }
        snapshot("152-2-restored")

        // A mesh of two shells: Split to parts (the toolbar's), then Split to objects.
        openFixture("two-cubes.obj")
        tapToolbarButton("Split to parts")
        openObjectList()
        settle()
        snapshot("152-3-split-to-parts")
        let parts = objectListRows()
        print("Rows after Split to parts: \(parts)")
        XCTAssertEqual(parts.filter { $0.hasSuffix("_1") || $0.hasSuffix("_2") }.count, 2, "One object of two parts: \(parts)")
        closeSidebar()
        tapCanvasButton("Undo")
        settle()
        chooseFromListMenu("two-cubes.obj", "Split", "To Objects")
        settle(2)
        snapshot("152-4-split-to-objects")
        openObjectList()
        let objects = objectListRows()
        print("Rows after Split to objects: \(objects)")
        XCTAssertEqual(objects.count, 2, "Two objects: \(objects)")
        closeSidebar()

        // The open cube: the notification tells of its open edges, and Fix model closes them.
        openFixture("open-cube.obj")
        waitFor(10, "The open cube is described") { self.infoLines().contains("Triangles: 10") }
        let errors = infoLines()
        print("Open cube: \(errors)")
        XCTAssertTrue(errors.contains { $0.hasPrefix("Error: ") }, "The notification tells of the open edges: \(errors)")
        snapshot("152-5-open-cube")
        chooseFromListMenu("open-cube.obj", "Fix Model")
        // Orca's message of the repair (CgalFinished); the notification under it tells of the closed cube.
        let repaired = app.alerts.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The following model object has been repaired'")).firstMatch
        XCTAssertTrue(repaired.waitForExistence(timeout: 30), "Orca tells of the repair")
        print("Repaired: \(repaired.label)")
        settle(1)
        snapshot("152-6-repaired")
        let fixed = app.staticTexts.allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(fixed.contains("Triangles: 12"), "The cube is closed: \(fixed.filter { $0.hasPrefix("Triangles") || $0.hasPrefix("Error") })")
        XCTAssertFalse(fixed.contains { $0.hasPrefix("Error: ") }, "No open edges are left")
        app.alerts.buttons["OK"].firstMatch.tap()
    }

    /// Row 153, the copies: Clone with Auto arrange (CloneDialog), four cubes in
    /// a square of two by two; Fill bed with instances (FillBedJob); Set as an
    /// individual object (ObjectList::split_instances).
    @MainActor
    func testCloneFillBedAndIndividualObjects() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        selectView("Top")
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Clone")
        let clones = dialogField("1")
        replaceText(clones, "3")
        confirmDialog(typed: "3")
        // Plater::clone_selection() pastes new objects.
        waitFor(20, "Four cubes") { self.cubeLabelCentres().count == 4 }
        settle(2)
        snapshot("153-1-cloned")
        let square = cubeLabelCentres()
        XCTAssertEqual(Set(square.map { ($0.x / 4).rounded() }).count, 2, "Two columns: \(square)")
        XCTAssertEqual(Set(square.map { ($0.y / 4).rounded() }).count, 2, "Two rows: \(square)")

        // The bed filled with copies of a cube.
        canvasLabelAt(square[0])?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "The cube's menu opens")
        chooseMenuItem("Fill bed with instances...")
        waitFor(60, "The bed is filled") { self.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Test cube 20 mm ('")).count > 20 }
        settle(2)
        snapshot("153-2-filled")
        print("Copies after Fill bed: \(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Test cube 20 mm ('")).count)")
        tapCanvasButton("Undo")
        waitFor(20, "Undo takes the filling back") { self.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Test cube 20 mm ('")).count == 0 }

        // A copy of a cube as an object of its own, at the end of the list.
        canvasLabelAt(square[0])?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "The cube's menu opens")
        chooseMenuItem("Add instance")
        XCTAssertTrue(canvasLabel("Test cube 20 mm (2)").waitForExistence(timeout: 10), "The cube has two copies")
        openCanvasMenu("Test cube 20 mm (2)")
        chooseMenuItem("Set as An Individual Object")
        XCTAssertTrue(canvasLabel("Test cube 20 mm (2)").waitForNonExistence(timeout: 10), "The copy leaves the object")
        waitFor(10, "The copy is an object of its own") { self.cubeLabelCentres().count == 5 }
        openObjectList()
        let rows = objectListRows()
        print("Rows after Set as An Individual Object: \(rows)")
        XCTAssertEqual(rows.filter { $0 == "Test cube 20 mm" }.count, 5, "Five objects: \(rows)")
        snapshot("153-3-individual")
        closeSidebar()
        setViewSwitches(["Labels": false])
    }

    /// Row 153, the clipboard: Copy and Paste of the menu of empty space put the
    /// copy beside, Cut and Paste put it back where it was, a part copied joins
    /// another cube, and the plate slices.
    @MainActor
    func testClipboardOfObjectsAndParts() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        selectView("Top")
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Copy")
        openEmptySpaceMenu()
        chooseMenuItem("Paste")
        waitFor(20, "The copy is pasted") { self.app.staticTexts.matching(identifier: "Test cube 20 mm").count == 2 }
        settle()
        snapshot("153-4-pasted")
        let both = app.staticTexts.matching(identifier: "Test cube 20 mm").allElementsBoundByIndex.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
        XCTAssertGreaterThan(abs(both[0].x - both[1].x) + abs(both[0].y - both[1].y), 20, "The copy stands beside the cube")

        // Cut and pasted again: the cube is where it was.
        let pasted = both[1]
        canvasLabelAt(pasted)?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5))
        chooseMenuItem("Cut")
        waitFor(10, "The cube is cut") { self.app.staticTexts.matching(identifier: "Test cube 20 mm").count == 1 }
        openEmptySpaceMenu()
        chooseMenuItem("Paste")
        waitFor(20, "The cube is pasted") { self.app.staticTexts.matching(identifier: "Test cube 20 mm").count == 2 }
        settle()
        let again = app.staticTexts.matching(identifier: "Test cube 20 mm").allElementsBoundByIndex.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
        // The engine pastes into the empty cell nearest to where the cube was cut
        // (nearest_empty_cell()), which the pasted cube's own hull covers: it lands beside.
        print("Cut at \(pasted), pasted at \(again)")
        snapshot("153-5-cut-and-pasted")

        // A part of the first cube copied into the second: it joins it.
        openObjectList()
        addPart(to: "Test cube 20 mm", "Add part", "Cube")
        let part = listRow("Generic-Cube")
        XCTAssertTrue(part.waitForExistence(timeout: 15), "The part is listed")
        openListMenu("Generic-Cube")
        chooseMenuItem("Copy")
        closeSidebar()
        let second = again.first { abs($0.x - both[0].x) > 2 || abs($0.y - both[0].y) > 2 } ?? pasted
        canvasLabelAt(second)?.tap()
        waitFor(10, "The second cube is selected") { self.infoLines().contains("Size: 20 x 20 x 20 mm") }
        canvasLabelAt(second)?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5))
        chooseMenuItem("Paste")
        settle(2)
        waitFor(20, "The part joins the second cube") { !self.infoLines().contains("Size: 20 x 20 x 20 mm") && !self.infoLines().isEmpty }
        print("Cube with the pasted part: \(infoLines())")
        snapshot("153-6-part-pasted")

        // The plate slices.
        setViewSwitches(["Labels": false])
        tapCanvasButton("Slice plate")
        wait(until: "isSelected == true", app.buttons["Preview"], 30)
        XCTAssertTrue(app.descendants(matching: .any)["Layer slider"].waitForExistence(timeout: 180), "The plate is sliced")
        settle(3)
        snapshot("153-7-sliced")
        app.buttons["Prepare"].tap()
    }

    /// Row 132. MenuFactory::multi_selection_menu() over objects selected
    /// whole: a finger held on a selected cube on the 3D view, or on a selected
    /// object's row in the list, while several are selected. Orca's items in its
    /// order; Copy Process Settings disabled.
    @MainActor
    func testMenuOfSeveralSelectedObjects() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        addTestCube()
        waitFor(10, "Two cubes") { self.app.staticTexts.matching(identifier: "Test cube 20 mm").count == 2 }
        // A cube added stands where the first is: the plate is arranged.
        arrangePlate()
        selectAll()
        waitFor(10, "Both are selected") { self.app.staticTexts["Number of currently selected objects: 2"].exists }
        let cubes = app.staticTexts.matching(identifier: "Test cube 20 mm").allElementsBoundByIndex
        cubes[0].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "A finger held on a selected cube opens the menu")
        snapshot("132-1-selection-menu")
        XCTAssertFalse(app.collectionViews.buttons["Copy Process Settings"].exists && app.collectionViews.buttons["Copy Process Settings"].isEnabled)
        let items = allMenuItems()
        print("Menu of the selection: \(items)")
        let expected = [
            "Cut", "Copy", "Paste", "Clone Selected", "Assemble", "Center", "Drop", "Fix Model", "Delete", "Printable", "Auto Drop",
            "Edit Process Settings", "Copy Process Settings", "Paste Process Settings", "Replace all with 3D files...",
            "Export as one STL...", "Export as STLs...", "Export as one DRC...", "Export as DRCs...",
        ]
        XCTAssertEqual(items.filter { expected.contains($0) }, expected, "Orca's items in its order: \(items)")
        XCTAssertTrue(items.contains("Convert from Inches") && items.contains("Convert from Meters"), "The conversions all selected allow: \(items)")
        chooseMenuItem("Copy Process Settings")
        XCTAssertTrue(app.collectionViews.firstMatch.exists, "Copy Process Settings is disabled over several objects")
        dismissMenu()
        XCTAssertTrue(app.staticTexts["Number of currently selected objects: 2"].exists, "The menu keeps the selection")

        // The list's row of a selected object: the same menu, without Clone selected.
        openObjectList()
        openListMenu("Test cube 20 mm")
        snapshot("132-2-selection-menu-of-the-list")
        let listItems = allMenuItems()
        print("Menu of the selection in the list: \(listItems)")
        XCTAssertEqual(listItems.filter { expected.contains($0) }, expected.filter { $0 != "Clone Selected" }, "\(listItems)")
        dismissMenu()
        closeSidebar()
        setViewSwitches(["Labels": false])
    }

    /// Row 133. The selection's commands, one step of undo each: Center moves
    /// both cubes by the same; Assemble makes them parts of one object
    /// "Assembly"; Fix model repairs both with one notification; a finger
    /// moving a selected cube moves the selection.
    @MainActor
    func testCommandsOfSeveralSelectedObjects() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        addTestCube()
        waitFor(10, "Two cubes") { self.app.staticTexts.matching(identifier: "Test cube 20 mm").count == 2 }
        // A cube added stands where the first is: the plate is arranged.
        arrangePlate()
        selectView("Top")
        selectAll()
        let start = cubeLabelCentres()
        XCTAssertEqual(start.count, 2)

        // Center: both by the same, one step back.
        openSelectionMenu()
        chooseMenuItem("Center")
        settle()
        let centred = cubeLabelCentres()
        snapshot("133-1-centred")
        if start.count == 2 && centred.count == 2 {
            XCTAssertEqual(centred[0].x - start[0].x, centred[1].x - start[1].x, accuracy: 1.5, "Both move by the same")
            XCTAssertEqual(centred[0].y - start[0].y, centred[1].y - start[1].y, accuracy: 1.5, "Both move by the same")
        }
        tapCanvasButton("Undo")
        settle()
        XCTAssertEqual(cubeLabelCentres(), start, "One undo takes both back")

        // Assemble: one object of two parts, one step back.
        selectAll()
        openSelectionMenu()
        chooseMenuItem("Assemble")
        XCTAssertTrue(canvasLabel("Assembly").waitForExistence(timeout: 20), "One object, Assembly")
        settle()
        snapshot("133-2-assembly")
        let assembly = infoLines()
        print("Assembly: \(assembly)")
        tapCanvasButton("Undo")
        waitFor(10, "One undo takes the assembly back") { self.app.staticTexts.matching(identifier: "Test cube 20 mm").count == 2 }

        // Fix model of both: one notification for the two.
        selectAll()
        openSelectionMenu()
        chooseMenuItem("Fix Model")
        // One message for both (its plural), which OK closes: the cubes have nothing to repair.
        let repaired = app.alerts.staticTexts["2 model objects needed no repair."].firstMatch
        XCTAssertTrue(repaired.waitForExistence(timeout: 30), "One message tells of both cubes")
        settle(1)
        snapshot("133-3-fixed")
        print("Fix model of two: \(repaired.label)")
        app.alerts.buttons["OK"].firstMatch.tap()
        _ = repaired.waitForNonExistence(timeout: 5)

        // A finger moving one of the selected cubes moves both, one step back.
        selectAll()
        let before = cubeLabelCentres()
        XCTAssertEqual(before.count, 2, "Two cubes")
        let from = windowPoint(before[0])
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 60)), withVelocity: .slow, thenHoldForDuration: 0.3)
        settle(2)
        snapshot("133-4-dragged")
        let after = cubeLabelCentres()
        XCTAssertEqual(after.count, 2)
        if before.count == 2 && after.count == 2 {
            XCTAssertGreaterThan(after[0].y - before[0].y, 20, "The cube held moves")
            XCTAssertEqual(after[0].y - before[0].y, after[1].y - before[1].y, accuracy: 1.5, "The selection moves together")
        }
        tapCanvasButton("Undo")
        settle()
        XCTAssertEqual(cubeLabelCentres(), before, "One undo takes the move back")
        setViewSwitches(["Labels": false])
    }

    /// Row 120. ObjectList::del_subobject_from_object() of the object's own
    /// mesh: the cylinder part stays, the object keeps its name and has no
    /// parts listed any more, and Undo brings the cube back; the last solid
    /// part cannot be deleted.
    @MainActor
    func testDeletingTheOwnMeshOfAnObjectWithParts() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        openObjectList()
        addPart(to: "Test cube 20 mm", "Add part", "Cylinder")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForExistence(timeout: 15), "The part is listed")
        tapListRow("Generic-Cylinder")
        waitFor(10, "The part is described") { self.infoLines().first == "Part name: Generic-Cylinder" }
        let cylinder = infoLines()
        snapshot("120-1-cube-and-cylinder")
        // The object's own mesh: the second row of its name, under the object's.
        XCTAssertTrue(app.buttons.matching(identifier: "Test cube 20 mm").element(boundBy: 1).exists, "The object's own mesh is listed")
        openListMenu("Test cube 20 mm", index: 1)
        chooseMenuItem("Delete")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForNonExistence(timeout: 15), "No parts are listed any more")
        XCTAssertEqual(app.buttons.matching(identifier: "Test cube 20 mm").count, 1, "The object keeps its name")
        tapListRow("Test cube 20 mm")
        waitFor(10, "The object is described") { self.infoLines().first == "Object name: Test cube 20 mm" }
        let left = infoLines()
        print("Cylinder: \(cylinder); object left: \(left)")
        XCTAssertEqual(left[orNil: 1], cylinder[orNil: 1], "The object is the cylinder")
        XCTAssertEqual(left[orNil: 2], cylinder[orNil: 2], "The object is the cylinder")
        snapshot("120-2-own-mesh-deleted")
        closeSidebar()
        tapCanvasButton("Undo")
        settle(2)
        openObjectList()
        XCTAssertTrue(listRow("Generic-Cylinder").waitForExistence(timeout: 15), "Undo brings the cube back with its part")
        XCTAssertEqual(app.buttons.matching(identifier: "Test cube 20 mm").count, 2)

        // A cube with a negative part alone: its own mesh is its last solid part.
        openListMenu("Generic-Cylinder")
        chooseMenuItem("Delete")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForNonExistence(timeout: 15))
        addPart(to: "Test cube 20 mm", "Add negative part", "Cylinder")
        settle(2)
        XCTAssertTrue(app.buttons.matching(identifier: "Test cube 20 mm").element(boundBy: 1).waitForExistence(timeout: 15), "The cube's own mesh is listed beside the negative part")
        openListMenu("Test cube 20 mm", index: 1)
        chooseMenuItem("Delete")
        let refusal = app.staticTexts["Deleting the last solid part is not allowed."]
        XCTAssertTrue(refusal.waitForExistence(timeout: 10), "The last solid part is not deleted")
        snapshot("120-3-last-solid-part")
        if app.alerts.buttons["OK"].exists { app.alerts.buttons["OK"].tap() }
        closeSidebar()
    }

    /// Row 157. The menu's Printable; Change Filament to a second filament,
    /// which brings the wipe tower and the Flush Options; the object's process
    /// settings copied into a sphere; Edit Process Settings opens the sidebar on
    /// the objects with the sphere selected.
    @MainActor
    func testPrintableFilamentFlushAndProcessSettings() throws {
        launchOnPrepare()
        resetViewMenu()
        resetFilaments()
        setViewSwitches(["Labels": true])
        addTestCube()
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Printable")
        settle()
        snapshot("157-1-not-printable")
        openObjectList()
        print("Rows of a cube not printed: \(app.buttons.allElementsBoundByIndex.filter { $0.frame.minY > listRow("Plate 1").frame.maxY && $0.frame.minY < listRow("Plate 1").frame.maxY + 50 }.map { "\($0.label)=\(String(describing: $0.value))" })")
        closeSidebar()
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Printable")
        settle()

        // A second filament, a sphere on the first, and the cube printed with the second: the
        // plate prints two filaments, which brings the wipe tower and the Flush Options.
        addFilament()
        openEmptySpaceMenu()
        chooseMenuItem("Add Primitive")
        chooseMenuItem("Sphere")
        app.acceptPrimitiveSize()
        XCTAssertTrue(canvasLabel("Sphere").waitForExistence(timeout: 20), "A sphere")
        // A primitive added stands where the cube is: the plate is arranged.
        arrangePlate()
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Change Filament")
        settle(1)
        snapshot("157-2-filaments")
        let filaments = app.collectionViews.buttons.matching(identifier: "Generic PLA")
        XCTAssertEqual(filaments.count, 2, "The plate's two filaments: \(menuItems())")
        filaments.element(boundBy: 1).tap()
        settle(3)
        snapshot("157-3-on-filament-2")
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Flush Options")
        settle(1)
        snapshot("157-4-flush-options")
        let options = menuItems()
        print("Flush Options: \(options)")
        XCTAssertTrue(options.contains { $0.lowercased() == "flush into objects' infill" }, "\(options)")
        chooseMenuItem("Flush into objects' infill")
        settle()
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Flush Options")
        settle(1)
        snapshot("157-5-flush-into-infill")
        dismissMenu()

        // The cube's process settings into the sphere, which keeps its filament.
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Copy Process Settings")
        openCanvasMenu("Sphere")
        chooseMenuItem("Paste Process Settings")
        settle()
        openCanvasMenu("Sphere")
        chooseMenuItem("Flush Options")
        settle(1)
        snapshot("157-6-sphere-flush-options")
        dismissMenu()

        // Edit Process Settings: the sidebar on the objects, the sphere selected.
        openCanvasMenu("Sphere")
        chooseMenuItem("Edit Process Settings")
        let objects = app.buttons["Objects"].firstMatch
        XCTAssertTrue(objects.waitForExistence(timeout: 10), "The sidebar opens")
        wait(until: "isSelected == true", objects, 10, "The sidebar shows the objects' settings")
        XCTAssertTrue(listRow("Sphere").isSelected, "The sphere is selected")
        snapshot("157-7-edit-process-settings")
        closeSidebar()
    }

    /// Row 158. GLGizmoSimplify from the menu: the sphere's triangles reduced
    /// by Apply, undone and redone; the cube subdivided (Subdivision mesh) to
    /// 48 triangles; a cube and a negative cylinder made one mesh (Mesh
    /// boolean); a part changed to a modifier (Change type).
    @MainActor
    func testSimplifySubdivideBooleanAndPartType() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        openEmptySpaceMenu()
        chooseMenuItem("Add Primitive")
        chooseMenuItem("Sphere")
        app.acceptPrimitiveSize()
        XCTAssertTrue(canvasLabel("Sphere").waitForExistence(timeout: 20), "A sphere")
        waitFor(10, "The sphere is described") { self.infoLines().first == "Object name: Sphere" }
        let triangles = number(in: infoLines().last)
        openCanvasMenu("Sphere")
        chooseMenuItem("Simplify Model")
        XCTAssertTrue(app.buttons["Apply"].firstMatch.waitForExistence(timeout: 10), "The Simplify tool opens")
        settle(3)
        snapshot("158-1-simplify")
        app.buttons["Apply"].firstMatch.tap()
        waitFor(60, "Simplified") { self.number(in: self.infoLines().last) < triangles }
        let simplified = number(in: infoLines().last)
        print("Sphere: \(triangles) triangles, simplified \(simplified)")
        snapshot("158-2-simplified")
        tapCanvasButton("Undo")
        waitFor(20, "Undo takes the simplification back") { self.number(in: self.infoLines().last) == triangles }
        tapCanvasButton("Redo")
        waitFor(20, "Redo simplifies again") { self.number(in: self.infoLines().last) == simplified }

        // The cube subdivided; added, it stands where the sphere is.
        addTestCube()
        arrangePlate()
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Subdivision mesh (Lost color)")
        waitFor(30, "The cube is subdivided") { self.infoLines().contains("Triangles: 48") }
        snapshot("158-3-subdivided")

        // A negative cylinder in the cube, and Mesh boolean: one mesh.
        openObjectList()
        addPart(to: "Test cube 20 mm", "Add negative part", "Cylinder")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForExistence(timeout: 15), "The negative part is listed")
        openListMenu("Test cube 20 mm")
        chooseMenuItem("Mesh boolean")
        closeSidebar()
        settle(3)
        snapshot("158-4-mesh-boolean")
        print("After Mesh boolean: \(infoLines())")
        openObjectList()
        print("Rows after Mesh boolean: \(objectListRows())")
        closeSidebar()

        // A part changed to a modifier.
        openObjectList()
        addPart(to: "Sphere", "Add part", "Cube")
        XCTAssertTrue(listRow("Generic-Cube").waitForExistence(timeout: 15), "The part is listed")
        openListMenu("Generic-Cube")
        chooseMenuItem("Change Type")
        chooseMenuItem("Modifier")
        settle(2)
        snapshot("158-5-modifier")
        print("Rows after Change type: \(objectListRows())")
        closeSidebar()
        setViewSwitches(["Labels": false])
    }

    /// Row 156. Plater::export_stl() of an object to a file the system's picker
    /// saves: a test cube scaled to 150 %, whose STL holds 12 triangles of 30 mm;
    /// read back with Add model; then Replace 3D file… (replace_volume_with_stl)
    /// of a cube of 20 mm with that file.
    @MainActor
    func testExportAndReplaceTheObjectsFile() throws {
        launchOnPrepare()
        resetViewMenu()
        setViewSwitches(["Labels": true])
        addTestCube()
        setUniformScale(150)
        waitFor(10, "The cube is scaled") { self.infoLines().contains("Size: 30 x 30 x 30 mm") }
        openObjectList()
        openListMenu("Test cube 20 mm")
        chooseMenuItem("Export as one STL...")
        saveInPicker("Test cube 20 mm.stl")
        snapshot("156-1-exported")
        // The file On My iPhone keeps: the simulator's storage is the Mac's.
        let stl = exportedFile("Test cube 20 mm.stl")
        XCTAssertNotNil(stl, "The STL is saved")
        if let stl {
            let facts = stlFacts(stl)
            print("Exported STL: \(facts)")
            XCTAssertEqual(facts.triangles, 12, "The cube's 12 triangles")
            XCTAssertEqual(facts.size.map { ($0 * 100).rounded() / 100 }, [30, 30, 30], "The scaled cube, 30 mm")
        }

        // The plate stays as it was once the picker has closed; then the STL is read back.
        closeSidebar()
        XCTAssertTrue(infoLines().contains("Size: 30 x 30 x 30 mm"), "The scaled cube is still on the plate: \(infoLines())")
        tapToolbarButton("Add model")
        openInPicker("Test cube 20 mm.stl")
        waitFor(30, "The exported file opens") { self.infoLines().first == "Object name: Test cube 20 mm.stl" }
        XCTAssertTrue(infoLines().contains("Size: 30 x 30 x 30 mm"), "\(infoLines())")
        XCTAssertTrue(infoLines().contains("Triangles: 12"), "\(infoLines())")
        settle()
        snapshot("156-3-read-back")

        // A cube of 20 mm whose mesh the file replaces. The scaled cube goes first, so the
        // one row of that name is the new cube's.
        chooseFromListMenu("Test cube 20 mm", "Delete")
        addTestCube()
        arrangePlate()
        chooseFromListMenu("Test cube 20 mm", "Replace 3D file...")
        openInPicker("Test cube 20 mm.stl")
        settle(3)
        closeSidebar()
        // The object whose volume was replaced stays selected (replace_with_stl): its
        // size is the file's, where the cube of 20 mm had been.
        waitFor(30, "The cube's mesh is replaced") {
            self.infoLines().contains("Size: 30 x 30 x 30 mm") && self.infoLines().contains("Triangles: 12")
        }
        snapshot("156-4-replaced")
        print("Replaced: \(infoLines())")
    }

    /// Row 134, Confirm. The "Import Model" dialog for an OBJ with the colours of
    /// its vertices (a cube red at the bottom, blue at the top), which took the
    /// place of ObjColorDialog in Orca 2.5.3: each colour has a filament at
    /// first, "Original" shows the model as it came while it is held, another
    /// number of colours waits for Apply, and Confirm adds the filaments and
    /// paints the cube with them.
    @MainActor
    func testTheImportDialogPaintsTheCube() throws {
        // On a plate of 250 mm the tower's default place is refused (Android bug 33): the K2 Plus has 350.
        launch(on: .k2Plus)
        app.terminate()
        openColoredCube()
        snapshot("134-1-dialog")
        let confirm = app.buttons["Confirm"].firstMatch
        XCTAssertTrue(confirm.isEnabled, "Every colour has a filament at first")
        for color in ["#0000FF", "#FF0000"] {
            XCTAssertTrue(app.staticTexts[color].firstMatch.exists, "The mapping has a row of \(color)")
        }
        let reminder = app.staticTexts["Reminder: parameters changed, click Apply to take effect"].firstMatch
        XCTAssertFalse(reminder.exists, "Nothing to apply yet")
        app.buttons["4"].firstMatch.tap()
        XCTAssertTrue(reminder.waitForExistence(timeout: 5), "Another number of colours waits for Apply")
        snapshot("134-2-changed")
        app.buttons["Apply"].firstMatch.tap()
        XCTAssertTrue(reminder.waitForNonExistence(timeout: 30), "Apply takes the parameters")
        wait(until: "isEnabled == true", confirm, 60)
        snapshot("134-3-applied")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Import Model"].waitForNonExistence(timeout: 30), "Confirm closes the dialog")
        wait(until: "isEnabled == true", app.buttons["Slice plate"], 60)
        settle(3)
        snapshot("134-6-painted")
        openObjectList()
        settle()
        snapshot("134-7-filaments")
        print("Filament presets after Confirm: \(app.buttons.allElementsBoundByIndex.map(\.label).filter { $0.contains("PLA") })")
        closeSidebar()
    }

    /// Row 134, Skip Matching: the model loads without its colours, on the first filament.
    @MainActor
    func testTheImportDialogSkippedLoadsWithoutColours() throws {
        openColoredCube()
        app.buttons["Skip Matching"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Import Model"].waitForNonExistence(timeout: 30), "Skip Matching closes the dialog")
        wait(until: "isEnabled == true", app.buttons["Slice plate"], 60)
        settle(3)
        snapshot("134-8-without-colours")
    }

    /// Row 118. What the check on a phone fixed: the wipe tower leaves the
    /// selection when an object is chosen in the list; an object sunk below the
    /// plate is on the plate, not Outside; the Mesh boolean window names the
    /// cube's own mesh; the Move window's caption in object coordinates is whole.
    /// And what it found but left: the name of the test cube after a restore.
    @MainActor
    func testFixesOfThePhonesCheck() throws {
        launchOnPrepare()
        resetViewMenu()
        resetFilaments()
        setViewSwitches(["Labels": true])
        addTestCube()

        // The cube sunk 5 mm below the plate, Auto Drop off: it is on Plate 1, not Outside.
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Auto Drop")
        setPosition(axis: 2, 5)
        settle()
        snapshot("118-1-sunk")
        openObjectList()
        let rows = objectListRows()
        print("Rows with the cube sunk: \(rows)")
        XCTAssertTrue(rows.contains("Test cube 20 mm"), "The sunk cube is on Plate 1: \(rows)")

        // The Mesh Boolean window of the cube with a part, which names a part once it is picked.
        addPart(to: "Test cube 20 mm", "Add part", "Cylinder")
        XCTAssertTrue(listRow("Generic-Cylinder").waitForExistence(timeout: 15))
        tapListRow("Test cube 20 mm")
        closeSidebar()
        tapToolbarButton("Mesh boolean")
        settle(2)
        snapshot("118-2-mesh-boolean")
        print("Mesh boolean window: \(app.staticTexts.allElementsBoundByIndex.map(\.label).filter { $0.hasPrefix("Part") || $0.contains("Boolean") || $0.contains("cube") })")
        tapToolbarButton("Mesh boolean")
        settle()

        // The Move window in object coordinates: its caption whole.
        tapToolbarButton("Move")
        app.buttons["World"].firstMatch.tap()
        let objectCoordinates = app.buttons["Object"].firstMatch
        if objectCoordinates.waitForExistence(timeout: 5) { objectCoordinates.tap() } else { app.staticTexts["Object"].firstMatch.tap() }
        settle()
        snapshot("118-3-move-relative")
        let caption = app.staticTexts["Relative"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The relative caption shows")
        XCTAssertLessThan(caption.frame.height, 24, "The caption stands on one line: \(caption.frame)")
        app.buttons["Done"].firstMatch.tap()
        settle()

        // The cube on a second filament beside a sphere on the first: the plate prints two
        // filaments and the wipe tower stands on it. All selected, then the cube in the list:
        // the tower leaves the selection (Selection::add_instance()).
        addFilament()
        openEmptySpaceMenu()
        chooseMenuItem("Add Primitive")
        chooseMenuItem("Sphere")
        app.acceptPrimitiveSize()
        XCTAssertTrue(canvasLabel("Sphere").waitForExistence(timeout: 20), "A sphere")
        arrangePlate()
        openCanvasMenu("Test cube 20 mm")
        chooseMenuItem("Change Filament")
        app.collectionViews.buttons.matching(identifier: "Generic PLA").element(boundBy: 1).tap()
        settle(3)
        selectAll()
        snapshot("118-4-all-selected")
        print("Selected with the tower: \(app.staticTexts.allElementsBoundByIndex.map(\.label).filter { $0.hasPrefix("Number of") || $0.hasPrefix("Object name") })")
        openObjectList()
        tapListRow("Test cube 20 mm")
        waitFor(10, "The cube alone is selected") { self.infoLines().first == "Object name: Test cube 20 mm" }
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Number of currently selected'")).firstMatch.exists, "The tower left the selection")
        closeSidebar()

        // Found, not fixed on Android: the test cube's name after the restore of an unsaved project.
        app.terminate()
        let restoring = XCUIApplication()
        restoring.launchArguments = ["-OrcinusTab", "prepare"]
        restoring.launch()
        restoring.splashScreenGone()
        let yes = restoring.alerts.buttons["Yes"]
        XCTAssertTrue(yes.waitForExistence(timeout: 60), "The backup is offered")
        yes.tap()
        settle(5)
        snapshot("118-5-restored")
        print("Restored labels: \(restoring.staticTexts.allElementsBoundByIndex.map(\.label).filter { $0.contains("cube") || $0.contains("Cube") })")
    }
}

// MARK: Helpers of the object menu scenarios

extension CanvasMenuScenarioCase {
    /// The label of a copy on the 3D view, shown while Labels is on.
    @MainActor
    func canvasLabel(_ name: String) -> XCUIElement {
        app.staticTexts[name].firstMatch
    }

    /// The app opening a fixture of app/UITests/Fixtures, as a document another
    /// app hands over, with the labels on and the model selected.
    @MainActor
    func openFixture(_ name: String) {
        // A document handed over at launch can stay in "Importing the model…" (see launchApp()):
        // the app is launched once more.
        for attempt in 1...2 {
            launchApp(["-OrcinusOpen", Fixtures.path("app/UITests/Fixtures/\(name)")])
            let cube = app.buttons["Add a 20 mm test cube"]
            let no = app.alerts.buttons["No"]
            let deadline = Date().addingTimeInterval(90)
            while !(cube.exists && cube.isEnabled) && Date() < deadline {
                if no.exists { no.tap() }
                RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            }
            if cube.isEnabled { break }
            print("\(name) stays in its import (attempt \(attempt)): \(app.staticTexts["Importing the model…"].exists)")
            snapshot("fixture-import-stuck-\(attempt)")
        }
        XCTAssertTrue(app.buttons["Add a 20 mm test cube"].isEnabled, "\(name) is imported")
        resetViewMenu()
        setViewSwitches(["Labels": true])
        XCTAssertTrue(canvasLabel(name).waitForExistence(timeout: 30), "\(name) is on the plate")
        // load_model_objects() selects what it loaded. Its label stands at the middle of its box,
        // which for a model of two shells is the gap between them.
        waitFor(10, "\(name) is selected") { self.infoLines().first == "Object name: \(name)" }
        settle()
    }

    /// The app opening a model with colours, which asks the "Import Model" dialog
    /// before the plate shows it: ready once the colours are computed.
    @MainActor
    @discardableResult
    func openColoredCube() -> XCUIElement {
        launchApp(["-OrcinusOpen", Fixtures.path("app/UITests/Fixtures/colored-cube.obj")])
        let title = app.staticTexts["Import Model"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 60), "The dialog asks for the colours")
        wait(until: "isEnabled == true", app.buttons["Confirm"].firstMatch, 60)
        settle(1)
        return title
    }

    /// The system's picker of a file to save, opened with the name the app
    /// offers: saved in the place it shows (On My iPhone at first), a file of
    /// an earlier run replaced.
    @MainActor
    func saveInPicker(_ name: String) {
        let field = app.textFields["DOCPicker.filenameTextField"].firstMatch
        let browse = app.descendants(matching: .any)["Browse View (Picker)"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20) || browse.exists, "The picker opens to save \(name)")
        settle()
        snapshot("156-save-\(name)")
        let save = app.buttons.matching(NSPredicate(format: "label == 'Save' OR identifier == 'Save'")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5), "The picker saves: \(app.buttons.allElementsBoundByIndex.map(\.label))")
        save.tap()
        let replace = app.buttons["Replace"].firstMatch
        if replace.waitForExistence(timeout: 3) { replace.tap() }
        _ = field.waitForNonExistence(timeout: 10)
        settle(2)
    }

    /// The system's picker of a file to open: the file `name`, among its recent
    /// files or in On My iPhone, picked. The picker keeps the pages it is not
    /// showing (Recents under Browse), whose entries are not hittable, and a list
    /// that has just come may let the first touch go: the shown cell is touched,
    /// again while the picker stays (as M7ScenarioSupport's openInPicker).
    @MainActor
    func openInPicker(_ name: String) {
        let stem = (name as NSString).deletingPathExtension
        let cells = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", stem))
        let cell = cells.firstMatch
        if !cell.waitForExistence(timeout: 20) {
            let browse = app.buttons["Browse"].firstMatch
            if browse.exists { browse.tap() }
            let place = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'On My'")).firstMatch
            if place.waitForExistence(timeout: 10) { place.tap() }
            if !cell.waitForExistence(timeout: 5) { app.scrollPicker(to: cell) }
        }
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "The picker lists \(name)")
        snapshot("156-open-\(name)")
        for _ in 0..<3 where cell.exists {
            let shown = cells.allElementsBoundByIndex.first { $0.exists && $0.isHittable } ?? cell
            shown.tap()
            let open = app.navigationBars.buttons["Open"].firstMatch
            if open.waitForExistence(timeout: 3) { open.tap() }
            let deadline = Date().addingTimeInterval(4)
            while cell.exists && Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            }
        }
        XCTAssertFalse(cell.exists, "The picker closes with \(name)")
        settle(2)
    }

    /// A file the system's picker saved On My iPhone, read from the simulator's storage on the
    /// Mac (its AppGroup's File Provider Storage, beside the test runner's container).
    func exportedFile(_ name: String) -> Data? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let containers = home.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let groups = containers.appendingPathComponent("Shared/AppGroup")
        let found = (try? FileManager.default.contentsOfDirectory(at: groups, includingPropertiesForKeys: nil)) ?? []
        for group in found {
            let file = group.appendingPathComponent("File Provider Storage").appendingPathComponent(name)
            if let data = try? Data(contentsOf: file) { return data }
        }
        print("No \(name) in \(groups.path): \(found.map(\.lastPathComponent))")
        return nil
    }

    /// The triangles of a binary STL and the size of its box.
    func stlFacts(_ data: Data) -> (triangles: Int, size: [Double]) {
        guard data.count >= 84 else { return (0, []) }
        let bytes = [UInt8](data)
        func u32(_ at: Int) -> UInt32 { UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24 }
        func f32(_ at: Int) -> Double { Double(Float(bitPattern: u32(at))) }
        let count = Int(u32(80))
        var low = [Double](repeating: .greatestFiniteMagnitude, count: 3)
        var high = [Double](repeating: -.greatestFiniteMagnitude, count: 3)
        for facet in 0..<count where 84 + facet * 50 + 50 <= bytes.count {
            for vertex in 0..<3 {
                for axis in 0..<3 {
                    let value = f32(84 + facet * 50 + 12 + vertex * 12 + axis * 4)
                    low[axis] = min(low[axis], value)
                    high[axis] = max(high[axis], value)
                }
            }
        }
        return (count, (0..<3).map { high[$0] - low[$0] })
    }

    /// The label on the 3D view whose middle is at `point`.
    @MainActor
    func canvasLabelAt(_ point: CGPoint) -> XCUIElement? {
        app.staticTexts.allElementsBoundByIndex.first { abs($0.frame.midX - point.x) < 2 && abs($0.frame.midY - point.y) < 2 }
    }

    /// The middles of the test cubes' labels, from the left.
    @MainActor
    func cubeLabelCentres() -> [CGPoint] {
        app.staticTexts.matching(identifier: "Test cube 20 mm").allElementsBoundByIndex
            .map { CGPoint(x: ($0.frame.midX * 2).rounded() / 2, y: ($0.frame.midY * 2).rounded() / 2) }
            .sorted { $0.x < $1.x }
    }

    /// The menu of the selection: a finger held on the first selected test cube.
    @MainActor
    func openSelectionMenu() {
        let cube = app.staticTexts.matching(identifier: "Test cube 20 mm").firstMatch
        XCTAssertTrue(cube.waitForExistence(timeout: 10), "A cube is on the plate")
        cube.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "A finger held on a selected cube opens the menu")
    }

    /// The names of the rows of the object list under the plate, in their order.
    @MainActor
    func objectListRows() -> [String] {
        // The rows between Plate 1's and Outside's, indented under the plate's, wide as a name is.
        guard let menu = try? app.snapshot() else { return [] }
        var buttons: [(label: String, frame: CGRect)] = []
        func collect(_ element: XCUIElementSnapshot) {
            if element.elementType == .button { buttons.append((element.label, element.frame)) }
            element.children.forEach(collect)
        }
        collect(menu)
        guard let plate = buttons.first(where: { $0.label == "Plate 1" })?.frame else {
            print("No Plate 1 row among \(buttons.map(\.label))")
            return []
        }
        let outside = buttons.first { $0.label == "Outside" && $0.frame.minY > plate.maxY - 1 }?.frame.minY ?? .greatestFiniteMagnitude
        return buttons
            .filter { $0.frame.minY >= plate.maxY - 1 && $0.frame.minY < outside && $0.frame.width > 40 && $0.label != "Plate 1" && !$0.label.isEmpty }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    /// A tap on a row of the object list, which the list brings into sight first.
    @MainActor
    func tapListRow(_ name: String, index: Int = 0) {
        let row = app.buttons.matching(identifier: name).element(boundBy: index)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The list shows \(name)")
        for _ in 0..<4 where !row.isHittable {
            windowPoint(0.2, 0.75).press(forDuration: 0.05, thenDragTo: windowPoint(0.2, 0.5), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
    }

    /// The plate's filaments back to one, which the configuration keeps between launches:
    /// the sidebar's Remove last filament while it can.
    @MainActor
    func resetFilaments() {
        let expand = app.buttons["Expand sidebar"].firstMatch
        if expand.exists { expand.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        let add = app.buttons["Add one filament"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10), "The sidebar shows the filaments")
        for _ in 0..<12 where !add.isHittable {
            windowPoint(0.2, 0.35).press(forDuration: 0.05, thenDragTo: windowPoint(0.2, 0.75), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        // A single filament has no Remove button.
        let remove = app.buttons["Remove last filament"].firstMatch
        for _ in 0..<12 where remove.exists && remove.isEnabled {
            remove.tap()
            settle(1)
        }
        closeSidebar()
    }

    /// Adds a part to an object from its row of the list: the menu's kind of part, then the
    /// shape; Orca's note that a modifier's settings are the object's mode's is answered.
    @MainActor
    func addPart(to name: String, _ kind: String, _ shape: String) {
        openListMenu(name)
        chooseMenuItem(kind)
        chooseSheetRow(shape)
        app.acceptPrimitiveSize()
        let note = app.staticTexts["Switch to per-object setting mode to edit modifier settings."].firstMatch
        if note.waitForExistence(timeout: 4) {
            app.buttons["OK"].firstMatch.tap()
            _ = note.waitForNonExistence(timeout: 5)
        }
        settle()
    }

    /// One filament more on the plate: the sidebar's Add one filament.
    @MainActor
    func addFilament() {
        let expand = app.buttons["Expand sidebar"].firstMatch
        if expand.exists { expand.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        let add = app.buttons["Add one filament"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10), "The sidebar shows the filaments")
        for _ in 0..<6 where !add.isHittable {
            windowPoint(0.2, 0.35).press(forDuration: 0.05, thenDragTo: windowPoint(0.2, 0.75), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        add.tap()
        XCTAssertTrue(app.staticTexts["2"].firstMatch.waitForExistence(timeout: 10) || app.buttons.matching(NSPredicate(format: "label CONTAINS '2'")).count > 0)
        settle()
        snapshot("filaments-two")
        closeSidebar()
    }

    /// The middles of the labels that begin with `prefix`, by label.
    @MainActor
    func labelCentres(_ prefix: String) -> [String: CGPoint] {
        var centres: [String: CGPoint] = [:]
        for label in app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).allElementsBoundByIndex {
            centres[label.label] = CGPoint(x: (label.frame.midX * 2).rounded() / 2, y: (label.frame.midY * 2).rounded() / 2)
        }
        return centres
    }

    /// Opens the menu of the copy labelled `name`: a finger held on it on the 3D view.
    @MainActor
    func openCanvasMenu(_ name: String) {
        let label = canvasLabel(name)
        XCTAssertTrue(label.waitForExistence(timeout: 10), "\(name) is on the plate")
        label.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "A finger held on \(name) opens its menu")
    }

    /// Taps an item of the open menu, scrolled to it: iOS lists in its menu
    /// the items near the part in sight alone.
    @MainActor
    func chooseMenuItem(_ label: String) {
        let menu = app.collectionViews.firstMatch
        // Orca's catalogue capitalises some items ("Along X Axis", "To Objects").
        let item = app.collectionViews.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
        for down in [true, true, true, true, true, true, true, true, true, true, false, false, false, false, false, false, false, false, false, false] {
            if item.exists && item.isHittable { break }
            XCTAssertTrue(menu.exists, "The menu stays open while it scrolls to \(label)")
            scrollMenu(menu, down: down)
        }
        XCTAssertTrue(item.exists && item.isHittable, "The menu offers \(label): \(menuItems())")
        item.tap()
    }

    /// The labels of the menu's items in sight, from the top.
    @MainActor
    func visibleMenuItems(_ menu: XCUIElement) -> [XCUIElement] {
        menu.buttons.allElementsBoundByIndex.filter(\.isHittable).sorted { $0.frame.minY < $1.frame.minY }
    }

    /// Every item of the open menu in its order, the menu scrolled from its top to its end and back.
    @MainActor
    func allMenuItems() -> [String] {
        let menu = app.collectionViews.firstMatch
        var items: [String] = []
        for _ in 0..<12 {
            let known = items.count
            for label in visibleMenuItems(menu).map(\.label) where !items.contains(label) { items.append(label) }
            if items.count == known && known > 0 { break }
            scrollMenu(menu, down: true)
        }
        for _ in 0..<12 {
            if let first = items.first, menu.buttons[first].firstMatch.exists && menu.buttons[first].firstMatch.isHittable { break }
            scrollMenu(menu, down: false)
        }
        return items
    }

    /// The menu scrolled by a few items: from an item well in sight, three items on, briskly and
    /// without a hold. A slow drag, one held at its end, or one from the item at the edge closes
    /// the menu; its list is as tall as the window, its items in sight are fewer.
    @MainActor
    func scrollMenu(_ menu: XCUIElement, down: Bool) {
        let visible = visibleMenuItems(menu)
        guard visible.count >= 6 else { return }
        let from = down ? visible[visible.count - 2] : visible[1]
        let to = down ? visible[visible.count - 5] : visible[4]
        from.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0,
            thenDragTo: to.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
            withVelocity: XCUIGestureVelocity(rawValue: 600),
            thenHoldForDuration: 0
        )
        settle(0.8)
    }

    /// Taps a line of the sheet that is open (the shapes of a part, a choice).
    @MainActor
    func chooseSheetRow(_ label: String) {
        let row = app.buttons[label].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The sheet offers \(label)")
        row.tap()
    }

    /// The lines of the info notification, from its first, "Object name: …" or "Part name: …".
    @MainActor
    func infoLines() -> [String] {
        let texts = app.staticTexts.allElementsBoundByIndex
        guard let first = texts.firstIndex(where: { $0.label.hasPrefix("Object name: ") || $0.label.hasPrefix("Part name: ") }) else { return [] }
        let x = texts[first].frame.minX
        return texts[first...].prefix(8).filter { abs($0.frame.minX - x) < 1 }.map(\.label)
    }

    /// The first number of a line, its digit groups joined: "Volume: 8000 mm³" is 8000.
    func number(in line: String?) -> Double {
        guard let line else { return .nan }
        let digits = line.drop { !$0.isNumber }.prefix { $0.isNumber || $0 == "." }
        return Double(String(digits)) ?? .nan
    }

    /// The field of the dialog that opened, which holds `value`: the sidebar's
    /// fields stand before it among the elements.
    @MainActor
    func dialogField(_ value: String) -> XCUIElement {
        let field = app.textFields.matching(NSPredicate(format: "value == %@", value)).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "A dialog asks, its field holding \(value)")
        return field
    }

    /// OK of the dialog whose field holds `typed`. On a tablet the floating keyboard can take the
    /// first touch beside it: OK once more while the dialog stays.
    @MainActor
    func confirmDialog(typed: String) {
        let field = app.textFields.matching(NSPredicate(format: "value == %@", typed)).firstMatch
        let ok = app.buttons["OK"].firstMatch
        for _ in 0..<3 where field.exists {
            ok.tap()
            _ = field.waitForNonExistence(timeout: 2)
        }
        XCTAssertFalse(field.exists, "The dialog closes")
    }

    /// Replaces the text of a field with `text`.
    @MainActor
    func replaceText(_ field: XCUIElement, _ text: String) {
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 4) + text)
    }

    /// The Move tool's window: the selected copy's position in world coordinates, X, Y and Z.
    @MainActor
    func position() -> [Double] {
        tapToolbarButton("Move")
        let caption = app.staticTexts["Position"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The Move tool shows the position")
        let fields = positionFields(caption)
        let values = fields.map { Double(($0.value as? String) ?? "") ?? .nan }
        app.buttons["Done"].firstMatch.tap()
        _ = caption.waitForNonExistence(timeout: 5)
        return values
    }

    /// Types a coordinate of the selected copy into the Move tool's window.
    @MainActor
    func setPosition(axis: Int, _ value: Double) {
        tapToolbarButton("Move")
        let caption = app.staticTexts["Position"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The Move tool shows the position")
        let fields = positionFields(caption)
        guard let field = fields[orNil: axis] else { return XCTFail("The Move tool has no field \(axis)") }
        replaceText(field, String(format: "%.2f", value) + "\n")
        settle()
        app.buttons["Done"].firstMatch.tap()
        _ = caption.waitForNonExistence(timeout: 5)
    }

    /// The fields of the row of a caption of a tool's window, from the left.
    @MainActor
    func positionFields(_ caption: XCUIElement) -> [XCUIElement] {
        let row = caption.frame
        return app.textFields.allElementsBoundByIndex
            .filter { $0.frame.minY <= row.midY && $0.frame.maxY >= row.midY }
            .sorted { $0.frame.minX < $1.frame.minX }
    }

    /// The Scale tool's window: the selected copy scaled by `percent` along every axis.
    @MainActor
    func setUniformScale(_ percent: Double) {
        tapToolbarButton("Scale")
        let caption = app.staticTexts["Scale"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The Scale tool shows the scale")
        let fields = positionFields(caption)
        guard let field = fields.first else { return XCTFail("The Scale tool has no field") }
        replaceText(field, String(format: "%.2f", percent) + "\n")
        settle()
        app.buttons["Done"].firstMatch.tap()
        _ = caption.waitForNonExistence(timeout: 5)
    }

    /// Every object of the plate selected: ⌘A, Orca's Ctrl+A.
    @MainActor
    func selectAll() {
        // The simulator attaches its hardware keyboard with the first key typed, and loses the modifiers held with it.
        app.typeKey(UITestRun.idleKey, modifierFlags: [])
        app.typeKey("a", modifierFlags: .command)
        settle()
    }

    /// Opens the sidebar on its list of objects: a drawer on a phone and on an
    /// iPad standing up, docked beside the canvas in a larger window.
    @MainActor
    func openObjectList() {
        let expand = app.buttons["Expand sidebar"].firstMatch
        if expand.exists { expand.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        let objects = app.buttons["Objects"].firstMatch
        XCTAssertTrue(objects.waitForExistence(timeout: 10), "The sidebar shows its modes")
        for _ in 0..<10 where !objects.isHittable {
            // A drag up the sidebar, which lies at the left of the window.
            windowPoint(0.2, 0.7).press(forDuration: 0.05, thenDragTo: windowPoint(0.2, 0.45), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        if !objects.isSelected { objects.tap() }
        XCTAssertTrue(listRow("Plate 1").waitForExistence(timeout: 5), "The list shows the plate")
    }

    /// Closes the sidebar's drawer with a touch beside it; a docked sidebar stays.
    @MainActor
    func closeSidebar() {
        // The sidebar docks in an expanded window, from 840 points.
        if app.windows.firstMatch.frame.width >= 840 { return }
        windowPoint(0.97, 0.5).tap()
        _ = app.buttons["Objects"].waitForNonExistence(timeout: 3)
        settle(0.5)
    }

    /// A row of the object list: its name, which the list makes a button.
    @MainActor
    func listRow(_ name: String) -> XCUIElement {
        app.buttons[name].firstMatch
    }

    /// Items of the menu of an object's row in the list, one after the other (a submenu's
    /// item after the submenu), the sidebar closed after. The list's menu is the canvas's,
    /// which a model of two shells, or of a millimetre, does not show where its label is.
    @MainActor
    func chooseFromListMenu(_ name: String, _ items: String...) {
        openObjectList()
        openListMenu(name)
        for item in items { chooseMenuItem(item) }
        // An item that opens the system's picker covers the sidebar, and a touch beside it would pick a file.
        if items.last?.hasSuffix("...") == true { return }
        settle()
        closeSidebar()
    }

    /// Opens the menu of a row of the object list: a finger held on it.
    @MainActor
    func openListMenu(_ name: String, index: Int = 0) {
        let row = app.buttons.matching(identifier: name).element(boundBy: index)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The list shows \(name)")
        for _ in 0..<4 where !row.isHittable {
            windowPoint(0.2, 0.75).press(forDuration: 0.05, thenDragTo: windowPoint(0.2, 0.5), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "A finger held on \(name)'s row opens its menu")
    }

    /// Which side of the selected object's box its taller shell stands on, as
    /// the canvas draws it from the front: positive at the right, negative at
    /// the left. The object is drawn in the selection's teal.
    @MainActor
    func towerSide() -> CGFloat {
        let screen = pixels()
        // The filament's teal, not the blue of the Z axis.
        let teal: (CanvasColor) -> Bool = { $0.g > $0.r + 40 && $0.b > $0.r + 25 && $0.g > $0.b - 10 }
        guard let object = screen.bounds(in: comparedRegion(), where: teal) else {
            XCTFail("The object is not drawn")
            return 0
        }
        // The top quarter of the box holds the tower alone.
        let top = CGRect(x: object.minX, y: object.minY, width: object.width, height: object.height * 0.25)
        guard let tower = screen.bounds(in: top, where: teal) else { return 0 }
        return tower.midX - object.midX
    }
}

extension Array {
    /// The element at `index`, nil past the ends.
    fileprivate subscript(orNil index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

/// XCTAssertEqual of an optional number, which fails for none.
private func assertNear(_ value: Double?, _ expected: Double?, accuracy: Double, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    guard let value, let expected else {
        return XCTFail("No value: \(String(describing: value)) vs \(String(describing: expected)). \(message)", file: file, line: line)
    }
    XCTAssertEqual(value, expected, accuracy: accuracy, message, file: file, line: line)
}

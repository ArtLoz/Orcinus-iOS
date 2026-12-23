import UIKit
import XCTest

/// Several plates (rows 164–170 of the status table, stage M7): the plates'
/// strip on the canvas, their menus and settings, the object list by plates,
/// arranging on every plate, the plates in a 3MF, slicing them all and their
/// statistics. Each step attaches a screenshot.
final class PlatesScenarios: M7ScenarioCase {
    /// Row 164: a second plate beside the first, numbered on the strip; a new
    /// object lands on the current plate, which slices with its own origin; a
    /// plate is picked on the strip and in 3D, and removed, its object left
    /// outside the plates, which Undo brings back.
    @MainActor
    func testPlatesAreAddedPickedAndRemoved() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        XCTAssertTrue(steps.stripPlates().isEmpty, "One plate has no strip")

        // "Add plate": the view shows both plates, the new one current.
        steps.addPlate()
        XCTAssertEqual(steps.stripPlates().map(\.label), ["01", "02"])
        XCTAssertTrue(steps.stripPlate(2).isSelected, "The new plate is the current one")
        steps.shot("164-1-two-plates")

        // A new object goes onto the current plate.
        steps.addCube()
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 1, "Plate 2": 1, "Outside": 0], "The second cube stands on the second plate")
        steps.shot("164-2-object-list")
        steps.closeSidebar()

        // The second plate slices on its own, with its own origin.
        steps.slicePlate()
        XCTAssertTrue(steps.shown(.button, "02").isSelected, "The preview shows the second plate")
        XCTAssertTrue(steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '100 · 20.00 mm'")).firstMatch.exists, "The cube has 100 layers")
        steps.shot("164-3-second-plate-sliced")
        // Each plate slices into a G-code of its own (get_export_gcode_filename's "_plate_N").
        let sliced = try XCTUnwrap(M7Files.appGcode, "The app has its G-code folder")
        XCTAssertTrue(FileManager.default.fileExists(atPath: sliced.appendingPathComponent("calibration-cube-20mm_plate_2.gcode").path), "The second plate's G-code")
        steps.touch(steps.shown(.button, "Save G-code"))
        let gcode = try XCTUnwrap(steps.saveInPicker(extension: "gcode", shot: "164-4-save-gcode"), "Save G-code writes the plate's G-code")
        let extent = try XCTUnwrap(extrusionExtent(try String(contentsOf: gcode, encoding: .utf8)))
        // The cube stands in the middle of its 250 mm plate: the G-code counts from the plate's origin, not the first plate's.
        XCTAssertTrue(extent.minX > 100 && extent.maxX < 150 && extent.minY > 100 && extent.maxY < 150, "The extrusions stand within the plate: \(extent)")
        print("M7 164 extrusion extent \(extent)")

        // Picking the first plate in the preview turns the view to it; it is
        // not sliced, so the preview slices it (PartPlateList::select_plate(need_slice)).
        steps.touch(steps.stripPlate(1))
        steps.waitForSliceStartedByItself()
        XCTAssertTrue(steps.stripPlate(1).isSelected, "The preview shows the first plate")
        XCTAssertTrue(FileManager.default.fileExists(atPath: sliced.appendingPathComponent("calibration-cube-20mm_plate_1.gcode").path), "The first plate's G-code beside the second's")
        steps.shot("164-5-first-plate")
        // The second plate's slice is still there: it shows at once.
        steps.touch(steps.stripPlate(2))
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(2).isSelected && steps.app.descendants(matching: .any)["Layer slider"].exists }, "The second plate keeps its slice")
        XCTAssertFalse(steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Slicing'")).firstMatch.exists, "No slice runs again")
        steps.shot("164-6-second-plate-again")

        // On Prepare, a plate with its slice ready is picked without the preview opening.
        steps.app.buttons["Prepare"].tap()
        steps.touch(steps.stripPlate(1))
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(1).isSelected })
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(steps.app.buttons["Prepare"].isSelected, "Picking a sliced plate stays on Prepare")

        // A touch on the second plate in 3D makes it the current one: its right, clear of its cube.
        let plate2 = try XCTUnwrap(platePoint(steps, plate: 2))
        steps.touch(at: plate2)
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(2).isSelected }, "A touch on the plate picks it")
        steps.shot("164-7-plate-picked-in-3d")

        // Removing the second plate leaves its cube beside the first one, and no strip.
        steps.plateMenu(2, "Remove current plate (if not last one)")
        XCTAssertTrue(steps.eventually(10) { steps.stripPlates().isEmpty }, "One plate left: the strip goes")
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 1, "Outside": 1], "The removed plate's cube stands outside the plates")
        steps.shot("164-8-plate-removed")
        steps.closeSidebar()

        // Undo brings the plate back with its cube.
        steps.touchTool("Undo")
        XCTAssertTrue(steps.eventually(10) { steps.stripPlates().count == 2 }, "Undo brings the plate back")
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 1, "Plate 2": 1, "Outside": 0])
        steps.shot("164-9-undone")
    }

    /// Row 165: the plate's menu on the strip, Orca's icons with their tooltips;
    /// arranging every plate leaves a locked one alone and takes away the plates
    /// left empty, which Undo gives back; a plate is renamed, moved to the
    /// front, arranged and oriented on its own.
    @MainActor
    func testPlateActionsAndArrangingOnEveryPlate() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.addPlate()
        steps.addCube()
        steps.addCube()
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 1, "Plate 2": 2, "Outside": 0])
        steps.closeSidebar()
        // Each plate's name, "Untitled" while it has none, over its back left corner.
        steps.shot("165-1-plates-named")

        // The first plate's menu: everything but moving it to the front.
        let first = steps.plateMenuItems(1, shot: "165-2-plate-menu")
        XCTAssertEqual(first["Move plate to the front"], false, "The first plate cannot move to the front")
        for item in steps.plateMenuLabels where item != "Move plate to the front" {
            XCTAssertEqual(first[item], true, "\(item) is offered")
        }
        XCTAssertEqual(first["Lock current plate"], true)

        // A locked plate keeps its objects through "Arrange all objects".
        steps.plateMenu(1, "Lock current plate")
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(1).value as? String == "Plate locked" }, "The strip shows the lock")
        steps.arrangeAll()
        steps.waitIdle()
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 1, "Plate 2": 2, "Outside": 0], "The locked plate keeps its cube; the second plate's are arranged on it")
        steps.shot("165-3-arranged-with-a-locked-plate")
        steps.closeSidebar()

        // Unlocked, the three cubes fit the first plate, and the second plate, empty, goes.
        let locked = steps.plateMenuItems(1)
        XCTAssertNotNil(locked["Unlock current plate"], "A locked plate's menu unlocks it")
        steps.plateMenu(1, "Unlock current plate")
        XCTAssertTrue(steps.eventually(5) { (steps.stripPlate(1).value as? String ?? "") == "" }, "The lock goes")
        steps.arrangeAll()
        XCTAssertTrue(steps.eventually(15) { steps.stripPlates().isEmpty }, "The plate left empty is removed")
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 3, "Outside": 0], "Every cube on the first plate")
        steps.shot("165-4-arranged-on-one-plate")
        steps.closeSidebar()

        // Undo gives the two plates back.
        steps.touchTool("Undo")
        XCTAssertTrue(steps.eventually(10) { steps.stripPlates().count == 2 }, "Undo brings the second plate back")
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 1, "Plate 2": 2, "Outside": 0])
        steps.closeSidebar()

        // PlateNameEditDialog: the name shows over the plate and in the object list.
        steps.plateMenu(2, "Edit current plate name")
        steps.typeIntoSheet("Brackets", title: "Edit Plate Name")
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 1, "Plate 2 (Brackets)": 2, "Outside": 0])
        steps.closeSidebar()
        steps.shot("165-5-plate-renamed")

        // The named plate moves to the front with its cubes, and becomes the current one.
        steps.plateMenu(2, "Move plate to the front")
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(1).isSelected }, "The plate moved to the front is current")
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1 (Brackets)": 2, "Plate 2": 1, "Outside": 0])
        steps.shot("165-6-moved-to-the-front")
        steps.closeSidebar()

        // The second plate's own arranging keeps its cube on it; orienting it goes without an error.
        steps.plateMenu(2, "Arrange objects on current plate")
        Thread.sleep(forTimeInterval: 3)
        steps.plateMenu(2, "Auto orient objects on current plate")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(steps.app.staticTexts["Error:"].exists, "Orienting the plate shows no error")
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1 (Brackets)": 2, "Plate 2": 1, "Outside": 0], "Each plate keeps its objects")
        steps.shot("165-7-plate-arranged-and-oriented")
    }

    /// Row 167 in a tablet's landscape window, whose sidebar stands docked beside the canvas.
    @MainActor
    func testTheObjectListInADockedSidebar() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "A tablet's landscape window docks the sidebar")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        try testTheObjectListByPlatesAndTheirMenu(docked: true)
    }

    /// Row 167: the object list has a row for every plate, its objects under it,
    /// and "Outside"; a plate's row picks the plate, and its menu acts on it.
    @MainActor
    func testTheObjectListByPlatesAndTheirMenu() throws {
        try testTheObjectListByPlatesAndTheirMenu(docked: false)
    }

    @MainActor
    private func testTheObjectListByPlatesAndTheirMenu(docked: Bool) throws {
        let steps = M7Steps(self)
        steps.launch()
        if docked {
            XCTAssertTrue(steps.eventually(10) { steps.docked }, "The window is wide enough to dock the sidebar")
            XCTAssertTrue(steps.app.buttons["Collapse sidebar"].waitForExistence(timeout: 10), "The sidebar stands docked")
        }
        steps.waitForTools()
        steps.addCube()
        steps.addPlate()
        steps.addCube()
        steps.showObjectList()
        XCTAssertEqual(steps.objectListRows(), ["Plate 1", "Test cube 20 mm", "Plate 2", "Test cube 20 mm", "Outside"])
        steps.shot("167-1-object-list")

        // A plate's row makes the plate current and takes the selection away.
        steps.waitIdle()
        steps.objectListRow("Plate 1").tap()
        XCTAssertTrue(steps.eventually(5) { steps.objectListRow("Plate 1").isSelected }, "Plate 1 is current")
        XCTAssertEqual(selectedCubes(steps), 0, "No object stays selected")

        // "Select All" of the second plate's menu selects its objects alone.
        steps.objectListMenu("Plate 2", "Select All")
        XCTAssertTrue(steps.eventually(5) { selectedCubes(steps) == 1 }, "One cube selected")
        let cubes = steps.app.buttons.matching(NSPredicate(format: "label == 'Test cube 20 mm'")).allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        XCTAssertEqual(cubes.map(\.isSelected), [false, true], "The second plate's cube is the one selected")
        steps.shot("167-2-plate-selected")

        // "Edit Plate Name" names the row.
        steps.objectListMenu("Plate 2", "Edit Plate Name")
        steps.typeIntoSheet("Brackets", title: nil)
        XCTAssertTrue(steps.objectListRow("Plate 2 (Brackets)").waitForExistence(timeout: 5), "The row has the plate's name")

        // A locked plate's menu unlocks it; it arranges and rotates nothing.
        steps.objectListMenu("Plate 2 (Brackets)", "Lock")
        let menu = steps.objectListMenuItems("Plate 2 (Brackets)", shot: "167-3-locked-plate-menu")
        XCTAssertNotNil(menu["Unlock"], "The menu offers Unlock")
        XCTAssertEqual(menu["Arrange"], false, "A locked plate does not arrange")
        XCTAssertEqual(menu["Auto Rotate"], false, "A locked plate does not rotate")
        steps.objectListMenu("Plate 2 (Brackets)", "Unlock")

        // "Delete All" takes the second plate's objects away, the first plate's stay.
        steps.objectListMenu("Plate 2 (Brackets)", "Delete All")
        XCTAssertTrue(steps.eventually(5) { steps.objectsByPlate() == ["Plate 1": 1, "Plate 2 (Brackets)": 0, "Outside": 0] }, "The second plate is empty: \(steps.objectsByPlate())")

        // "Add Primitive" puts the cube on the plate of the menu.
        steps.objectListMenu("Plate 2 (Brackets)", "Add Primitive", then: "Cube")
        steps.app.acceptPrimitiveSize()
        XCTAssertTrue(steps.eventually(10) { steps.objectsByPlate() == ["Plate 1": 1, "Plate 2 (Brackets)": 1, "Outside": 0] }, "The cube stands on the second plate: \(steps.objectsByPlate())")
        steps.shot("167-4-primitive-added")

        // "Delete Plate" leaves its cube outside the plates.
        steps.objectListMenu("Plate 2 (Brackets)", "Delete Plate")
        XCTAssertTrue(steps.eventually(10) { steps.objectsByPlate() == ["Plate 1": 1, "Outside": 1] }, "The cube is outside: \(steps.objectsByPlate())")
        steps.shot("167-5-plate-deleted")
    }

    /// Row 169: the Slice button's arrow chooses between slicing the plate and
    /// slicing all of them; "Slice all" slices every plate with objects in turn,
    /// leaves the last plate current and shows the preview once done; a plate
    /// whose slice still applies shows it at once, and one that changed slices
    /// again when it is picked in the preview.
    @MainActor
    func testSlicingEveryPlate() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.addPlate()
        steps.addCube()
        steps.addPlate()
        steps.waitIdle()

        // The third plate is empty: "Slice plate" is off, its arrow is not.
        let slice = steps.prepareSliceButton()
        XCTAssertFalse(slice.isEnabled, "An empty plate does not slice")
        let arrow = steps.shown(.button, "Slice all, Slice plate", where: { $0.midY > steps.window.frame.height / 2 || $0.midY < 130 })
        XCTAssertTrue(arrow.isEnabled, "The arrow chooses what the button slices")
        steps.touch(arrow)
        let all = steps.app.buttons.matching(NSPredicate(format: "label == 'Slice all'")).allElementsBoundByIndex.last
        XCTAssertNotNil(all, "The menu offers Slice all")
        XCTAssertTrue(steps.app.buttons.matching(NSPredicate(format: "label == 'Slice plate' AND selected == true")).count > 0, "Slice plate is the one chosen")
        steps.shot("169-1-slice-menu")
        all?.tap()
        Thread.sleep(forTimeInterval: 1)
        let sliceAll = steps.prepareSliceButton("Slice all")
        XCTAssertTrue(sliceAll.exists && sliceAll.isEnabled, "The button now slices all, and can")
        if !steps.compact {
            // A wide window's tab bar has the same button, with the same choice.
            let tabBar = steps.shown(.button, "Slice all", where: { $0.midY < 130 })
            XCTAssertTrue(tabBar.exists, "The tab bar's Slice button slices all too")
        }
        steps.shot("169-2-slice-all-chosen")

        // Slice all: the preview opens once every plate is sliced, on the
        // statistics of all plates, which "Slice all" picks (row 170).
        steps.touch(sliceAll)
        XCTAssertTrue(steps.eventually(300) { steps.previewShown && !steps.slicing && steps.statisticsShown }, "Every plate is sliced, and the preview shows their statistics")
        XCTAssertFalse(steps.stripPlates().contains { $0.isSelected }, "No plate is picked while the statistics show")
        steps.shot("169-3-all-sliced")
        steps.app.buttons["Prepare"].tap()
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(3).isSelected }, "The last plate is the current one")
        steps.app.buttons["Preview"].tap()

        // The plates sliced show their toolpaths at once, without a slice again.
        for number in [1, 2] {
            steps.touch(steps.stripPlate(number))
            XCTAssertTrue(steps.eventually(10) { steps.stripPlate(number).isSelected && steps.app.descendants(matching: .any)["Layer slider"].exists }, "Plate \(number)'s slice shows")
            XCTAssertFalse(steps.slicing, "Plate \(number) is not sliced again")
            XCTAssertTrue(steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '100 · 20.00 mm'")).firstMatch.exists, "Plate \(number) has its 100 layers")
            steps.shot("169-4-plate-\(number)")
        }

        // A cube more on the second plate: picked in the preview, the plate slices again by itself.
        steps.app.buttons["Prepare"].tap()
        steps.touch(steps.stripPlate(2))
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(2).isSelected })
        steps.addCube()
        steps.touch(steps.stripPlate(1))
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(1).isSelected })
        steps.waitIdle()
        steps.app.buttons["Preview"].tap()
        XCTAssertTrue(steps.eventually(10) { steps.app.descendants(matching: .any)["Layer slider"].exists }, "The first plate keeps its slice")
        steps.touch(steps.stripPlate(2))
        steps.waitForSliceStartedByItself()
        XCTAssertTrue(steps.stripPlate(2).isSelected)
        steps.shot("169-5-second-plate-sliced-again")
    }

    /// Row 170: the preview's item for all plates slices them all, and then
    /// shows, instead of a plate, what each filament of every plate takes, the
    /// total time and cost; picking a plate shows the plate again, and the item
    /// shows the statistics once more without a slice.
    @MainActor
    func testTheStatisticsOfEveryPlate() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        // A second filament, which the second plate's cube takes; the test
        // gives it back at its end, as the filaments outlive the launch.
        steps.keepOneFilament()
        steps.app.buttons["Add one filament"].tap()
        XCTAssertTrue(steps.app.buttons["2"].waitForExistence(timeout: 10), "The plate has a second filament")
        steps.closeSidebar()
        steps.addCube()
        steps.addPlate()
        steps.addCube()
        steps.setFilamentOfSelection(2)
        steps.showObjectList()
        XCTAssertEqual(steps.filamentOfObjectRow(0), "1", "The first plate's cube takes filament 1")
        XCTAssertEqual(steps.filamentOfObjectRow(1), "2", "The second plate's cube takes filament 2")
        steps.shot("170-1-two-filaments")
        steps.closeSidebar()
        steps.waitIdle()

        // The item stands before the plates: how many of the two are sliced
        // (the preview slices the current plate as it opens).
        steps.app.buttons["Preview"].tap()
        let item = steps.app.buttons.matching(NSPredicate(format: "label MATCHES 'Slice all, [01] / 2'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 60), "The all plates item reads Slice all, n / 2")
        XCTAssertTrue(steps.eventually(120) { !steps.slicing }, "The current plate's slice ends")
        steps.shot("170-2-item")
        steps.touch(item)
        XCTAssertTrue(steps.eventually(300) { !steps.slicing && steps.statisticsShown }, "Both plates sliced, the statistics show")
        let total = try XCTUnwrap(steps.durationAfter("Total time:"), "The total time")
        print("M7 170 total cost \(steps.valueAfter("Total cost:") ?? "none")")
        XCTAssertNotNil(steps.valueAfter("Total cost:"), "The total cost")
        XCTAssertTrue(steps.app.staticTexts["1"].exists && steps.app.staticTexts["2"].exists, "A row for each filament")
        steps.shot("170-3-statistics")

        // Each plate's time; the total is their sum, to a second for each plate's rounding.
        var times: [Int] = []
        for number in [1, 2] {
            steps.touch(steps.stripPlate(number))
            XCTAssertTrue(steps.eventually(10) { steps.stripPlate(number).isSelected && steps.app.descendants(matching: .any)["Layer slider"].exists })
            XCTAssertFalse(steps.statisticsShown, "A plate picked shows the plate")
            times.append(try XCTUnwrap(steps.printTime(), "Plate \(number)'s print time"))
        }
        print("M7 170 plates \(times) total \(total)")
        XCTAssertLessThanOrEqual(abs(times.reduce(0, +) - total), times.count, "The total time is the plates' times together")

        // The item again: the statistics, without slicing.
        let again = steps.shown(.button, "All Plates, Stats", timeout: 10, where: { $0.midY < steps.window.frame.height / 2 })
        steps.touch(again)
        XCTAssertTrue(steps.eventually(10) { steps.statisticsShown }, "The statistics show again")
        XCTAssertFalse(steps.slicing, "Without a slice")
        steps.shot("170-4-statistics-again")

        steps.keepOneFilament()
    }


    /// Row 166: the plate's settings sheet: the bed type is the printer's
    /// (off for one not of Bambu Lab), the print sequence, spiral vase mode,
    /// which asks to change the settings it needs, and the order of the
    /// filaments on the first layer and on ranges of the other layers; they
    /// stay with the plate and go into its G-code.
    @MainActor
    func testThePlatesOwnSettings() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        // Two filaments, whose order the plate sets; the test gives the second back at its end.
        steps.keepOneFilament()
        steps.app.buttons["Add one filament"].tap()
        XCTAssertTrue(steps.app.buttons["2"].waitForExistence(timeout: 10), "The plate has a second filament")
        steps.closeSidebar()
        steps.addCube()
        steps.addPlate()
        steps.addCube()

        steps.plateMenu(2, "Customize current plate")
        XCTAssertTrue(steps.app.staticTexts["Plate Settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(steps.app.buttons["Same as Global Plate Type"].isEnabled, "The bed type is not the plate's for a printer of another maker")
        steps.choosePlateSetting("Same as Global Print Sequence", "By Object")
        steps.choosePlateSetting("Same as Global", "Enable")
        steps.choosePlateSetting("Auto", "Customize", below: "First layer filament sequence")
        // The first layer's order: 1 dragged behind 2.
        let first = steps.filamentOrder(below: "First layer filament sequence")
        XCTAssertEqual(first.map(\.label), ["1", "2"])
        if first.count == 2 {
            first[0].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.2, thenDragTo: first[1].coordinate(withNormalizedOffset: CGVector(dx: 1.6, dy: 0.5)))
        }
        XCTAssertTrue(steps.eventually(5) { steps.filamentOrder(below: "First layer filament sequence").map(\.label) == ["2", "1"] }, "The drag puts 2 first")
        // The other layers: from layer 2 to the end, and a range of no layer yet.
        steps.choosePlateSetting("Auto", "Customize", below: "Other layer filament sequence")
        steps.app.buttons.matching(NSPredicate(format: "label == 'Add'")).allElementsBoundByIndex.last?.tap()
        steps.shot("166-1-settings")
        // OK with a range without a layer: OrcaSlicer's message.
        steps.app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last?.tap()
        let message = steps.app.staticTexts["Please input layer value (>= 2)."]
        XCTAssertTrue(message.waitForExistence(timeout: 5), "A range without its layer is refused")
        steps.shot("166-2-layer-missing")
        steps.app.alerts.buttons["OK"].firstMatch.tap()
        // The second range from layer 20.
        let layers = steps.app.textFields.allElementsBoundByIndex.filter { $0.exists && $0.frame.minY > 0 }.sorted { $0.frame.minY < $1.frame.minY }
        let second = try XCTUnwrap(layers.last, "The second range's layer field")
        second.tap()
        second.typeText("20")
        // The field takes the value as the title is touched. iPadOS 26 shows the number pad
        // in a popover, which takes the first touch outside it to close.
        let title = steps.app.staticTexts["Plate Settings"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        title.tap()
        if steps.app.windows.firstMatch.frame.width >= 700 {
            Thread.sleep(forTimeInterval: 0.8)
            title.tap()
        }
        // OK: spiral mode asks to change the settings it needs; Yes changes them.
        steps.app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last?.tap()
        let yes = steps.app.alerts.buttons["Yes"]
        XCTAssertTrue(yes.waitForExistence(timeout: 5), "Spiral mode asks to change the settings it needs")
        steps.shot("166-3-spiral-question")
        yes.tap()
        XCTAssertTrue(steps.eventually(5) { !steps.app.staticTexts["Plate Settings"].exists }, "The settings close")

        // The plate keeps them: its menu marks its settings, which open as they were left.
        _ = steps.plateMenuItems(2, shot: "166-4-plate-menu")
        steps.plateMenu(2, "Customize current plate")
        XCTAssertTrue(steps.app.buttons["By Object"].waitForExistence(timeout: 5), "By object")
        XCTAssertTrue(steps.app.buttons["Enable"].exists, "Spiral vase on")
        XCTAssertEqual(steps.filamentOrder(below: "First layer filament sequence").map(\.label), ["2", "1"], "The first layer's order")
        steps.shot("166-5-settings-kept")
        steps.app.buttons.matching(NSPredicate(format: "label == 'Cancel'")).allElementsBoundByIndex.last?.tap()
        XCTAssertTrue(steps.eventually(5) { !steps.app.staticTexts["Plate Settings"].exists })

        // The plate's G-code holds the orders.
        steps.slicePlate()
        steps.shot("166-6-sliced")
        steps.touch(steps.shown(.button, "Save G-code"))
        let gcode = try String(contentsOf: try XCTUnwrap(steps.saveInPicker(extension: "gcode")), encoding: .utf8)
        func setting(_ key: String) -> String? {
            gcode.split(separator: "\n").first { $0.hasPrefix("; \(key) = ") }.map { String($0.dropFirst(key.count + 5)) }
        }
        print("M7 166 \(setting("first_layer_print_sequence") ?? "-") | \(setting("other_layers_print_sequence") ?? "-") | \(setting("other_layers_print_sequence_nums") ?? "-") | \(setting("print_sequence") ?? "-") | \(setting("spiral_mode") ?? "-")")
        XCTAssertEqual(setting("first_layer_print_sequence"), "2,1")
        XCTAssertEqual(setting("other_layers_print_sequence"), "2,2147483646,1,2,20,2147483646,1,2")
        XCTAssertEqual(setting("other_layers_print_sequence_nums"), "2")

        steps.app.buttons["Prepare"].tap()
        steps.keepOneFilament()
    }

    /// Row 168: a project's plates go into its 3MF, each with its name, lock,
    /// settings, picture and the objects on it, and come back with them when
    /// the project opens; renamed and saved as another file, the project takes
    /// that file's name, its changes saved.
    @MainActor
    func testPlatesGoIntoTheProjectAndComeBack() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.addPlate()
        steps.addCube()
        // The second plate: named, locked, printed object by object.
        steps.plateMenu(2, "Edit current plate name")
        steps.typeIntoSheet("Brackets", title: "Edit Plate Name")
        steps.plateMenu(2, "Customize current plate")
        steps.choosePlateSetting("Same as Global Print Sequence", "By Object")
        steps.confirmPlateSettings()
        steps.plateMenu(2, "Lock current plate")
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(2).value as? String == "Plate locked" })
        steps.shot("168-1-plates-set-up")

        // Save Project as.
        XCTAssertTrue(steps.fileMenu("Save Project as"), "The project can be saved")
        let first = try XCTUnwrap(steps.saveInPicker(extension: "3mf", shot: "168-2-save-as"))
        let saved = try M7Zip(first)
        let plates = try plateSettings(saved)
        XCTAssertEqual(plates.count, 2, "Both plates are in the project")
        XCTAssertEqual(plates.first?["plater_name"] ?? "", "", "The first plate has no name")
        XCTAssertEqual(plates.last?["plater_name"], "Brackets")
        XCTAssertEqual(plates.first?["locked"], "false")
        XCTAssertEqual(plates.last?["locked"], "true")
        XCTAssertEqual(plates.last?["print_sequence"], "by object")
        XCTAssertEqual(plates.map { $0["instances"] }, ["1", "1"], "A cube on each plate")
        XCTAssertTrue(saved.names.contains("Metadata/plate_1.png") && saved.names.contains("Metadata/plate_2.png"), "Each plate's picture")
        print("M7 168 entries \(saved.names)")

        // The project opens with its plates.
        steps.app.terminate()
        steps.launch(open: [first.path])
        let asProject = steps.app.buttons["Open as project"]
        if asProject.waitForExistence(timeout: 10) { asProject.tap() }
        steps.waitIdle(timeout: 90)
        XCTAssertTrue(steps.eventually(30) { steps.stripPlates().count == 2 }, "Both plates come back")
        XCTAssertEqual(steps.stripPlate(2).value as? String, "Plate locked", "The second plate is locked")
        steps.showObjectList()
        XCTAssertEqual(steps.objectsByPlate(), ["Plate 1": 1, "Plate 2 (Brackets)": 1, "Outside": 0])
        steps.shot("168-3-reopened")
        steps.closeSidebar()
        let menu = steps.plateMenuItems(2, shot: "168-4-locked-plate-menu")
        XCTAssertNotNil(menu["Unlock current plate"], "The plate's menu unlocks it")
        steps.plateMenu(2, "Customize current plate")
        XCTAssertTrue(steps.app.buttons["By Object"].waitForExistence(timeout: 5), "The plate prints object by object")
        XCTAssertEqual(steps.app.textFields.allElementsBoundByIndex.last?.value as? String, "Brackets", "The plate's name")
        steps.shot("168-5-plate-settings")
        steps.app.buttons.matching(NSPredicate(format: "label == 'Cancel'")).allElementsBoundByIndex.last?.tap()
        XCTAssertTrue(steps.eventually(5) { !steps.app.staticTexts["Plate Settings"].exists }, "The plate's settings close")

        // The first plate named, the project saved as another file: its name, without the star.
        steps.plateMenu(1, "Edit current plate name")
        steps.typeIntoSheet("Base", title: "Edit Plate Name")
        XCTAssertTrue(steps.fileMenu("Save Project as"))
        let field = steps.app.descendants(matching: .any).matching(identifier: "DOCPicker.filenameTextField").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 60))
        // The name typed anew, from the end of the one offered.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (field.value as? String ?? "").count + 4) + "base-and-brackets")
        let second = try XCTUnwrap(steps.saveInPicker("base-and-brackets.3mf"))
        let names = try plateSettings(try M7Zip(second)).map { $0["plater_name"] ?? "" }
        XCTAssertEqual(names, ["Base", "Brackets"])
        XCTAssertEqual(steps.projectTitle(), "base-and-brackets", "The project takes the file's name, its changes saved")
        steps.shot("168-6-saved-as")
    }

    /// The plates of a project's Metadata/model_settings.config: each plate's
    /// metadata by key, and how many copies stand on it ("instances").
    private func plateSettings(_ project: M7Zip) throws -> [[String: String]] {
        let config = try project.text("Metadata/model_settings.config")
        return config.components(separatedBy: "<plate>").dropFirst().map { block in
            let plate = block.components(separatedBy: "</plate>").first ?? ""
            var values: [String: String] = [:]
            let pattern = #"<metadata key="([^"]*)" value="([^"]*)"/>"#
            let regex = try? NSRegularExpression(pattern: pattern)
            let text = plate.components(separatedBy: "<model_instance>").first ?? plate
            for match in regex?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? [] {
                if let key = Range(match.range(at: 1), in: text), let value = Range(match.range(at: 2), in: text) {
                    values[String(text[key])] = String(text[value])
                }
            }
            values["instances"] = String(plate.components(separatedBy: "<model_instance>").count - 1)
            return values
        }
    }

    /// The cubes the object list shows selected.
    @MainActor
    private func selectedCubes(_ steps: M7Steps) -> Int {
        steps.app.buttons.matching(NSPredicate(format: "label == 'Test cube 20 mm' AND selected == true")).count
    }


    /// Where the second plate's right part is on screen, in the 3D view as
    /// "Add plate" leaves it, showing both plates side by side: the second plate
    /// fills the right half of the canvas, its cube in its middle.
    @MainActor
    private func platePoint(_ steps: M7Steps, plate: Int) -> CGPoint? {
        let window = steps.window.frame
        return CGPoint(x: window.width * 0.86, y: window.height * 0.6)
    }
}

/// The extent of the extrusions of a G-code: where the moves that extrude go.
private func extrusionExtent(_ gcode: String) -> (minX: Double, maxX: Double, minY: Double, maxY: Double)? {
    var x = 0.0, y = 0.0
    var extent: (minX: Double, maxX: Double, minY: Double, maxY: Double)?
    for line in gcode.split(separator: "\n") {
        guard line.hasPrefix("G1 ") || line.hasPrefix("G0 ") else { continue }
        var nextX = x, nextY = y
        var extrudes = false
        for word in line.split(separator: ";").first?.split(separator: " ") ?? [] {
            guard let axis = word.first, let value = Double(word.dropFirst()) else { continue }
            switch axis {
            case "X": nextX = value
            case "Y": nextY = value
            case "E": extrudes = value > 0
            default: break
            }
        }
        if extrudes && (nextX != x || nextY != y) {
            for (px, py) in [(x, y), (nextX, nextY)] {
                extent = extent.map { (min($0.minX, px), max($0.maxX, px), min($0.minY, py), max($0.maxY, py)) } ?? (px, px, py, py)
            }
        }
        x = nextX
        y = nextY
    }
    return extent
}

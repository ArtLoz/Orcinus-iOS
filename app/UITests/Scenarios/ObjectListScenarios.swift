import UIKit
import XCTest

/// The status table's rows of stage M4 on the object list and the plate, as
/// the Android version checked them on a phone: the planes of a height range
/// on the 3D view and the ranges copied and pasted (row 119), a setting the
/// selected objects disagree on (row 121), rows dragged onto others (row 122),
/// and the warnings of a locked plate (row 123).
///
/// The printer is the Setup Wizard's Generic Klipper Printer. An iPad runs the
/// scenarios in landscape, where the sidebar docks beside the canvas; a phone
/// runs them in portrait, with the sidebar as a drawer.
final class ObjectListScenarios: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { SettingsScenarioDriver.orient() }
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    /// Row 119, height ranges on the 3D view (Selection::render_sidebar_layers_hints())
    /// and through the list's clipboard (copy_layers_to_clipboard(),
    /// paste_layers_into_list()): the range selected draws its two planes, see-through
    /// grey; the field "from" of Edit heights with the focus makes its plane solid
    /// green; Copy of the range and Paste on another cube give that cube the range,
    /// which Undo takes back; Copy of the "Layers" row takes all of them.
    @MainActor
    func testHeightRangePlanesAndClipboard() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.showObjects()
        driver.m4PressRow("Test cube 20 mm", 0)
        driver.m4PickMenuItem("Height Range Modifier", snapshot: "119-00-object-menu")
        let range = driver.row("Range 0.00-2.00 (mm)")
        driver.waitFor(range)

        // The object alone selected, then its range: the planes are what changes on the canvas.
        driver.tapRow("Test cube 20 mm", 0)
        driver.closeSidebar()
        let canvas = driver.m4CanvasRegion()
        let objectOnly = driver.m4Pixels()
        driver.snapshot("119-01-object-selected")
        driver.openSidebar()
        driver.tapRow("Range 0.00-2.00 (mm)")
        driver.waitUntil(range, "isSelected == true", 10)
        driver.closeSidebar()
        let planes = driver.m4Pixels()
        driver.snapshot("119-02-range-planes")
        let changed = planes.differing(from: objectOnly, in: canvas, threshold: 12)
        XCTAssertGreaterThan(changed, 0.002, "The range's planes show around the cube: \(changed)")
        XCTAssertLessThan(planes.share(in: canvas, where: M4Colors.isSolidPlane), 0.0005, "No plane is solid while no field has the focus")

        // Edit heights, the field "from" focused: the bottom plane turns solid green.
        driver.openSidebar()
        driver.m4PressRow("Range 0.00-2.00 (mm)")
        driver.m4PickMenuItem("Edit heights")
        driver.waitFor(driver.button("Apply"))
        let bottom = driver.app.staticTexts["Bottom"]
        driver.waitFor(bottom)
        // The sheet's own field, right of the sidebar's that stand under it.
        guard let field = driver.rowFields(bottom).last(where: { $0.value == "0.00" }) else {
            XCTFail("Edit heights has no field “from”")
            return
        }
        driver.tap(at: CGPoint(x: field.frame.midX, y: field.frame.midY))
        driver.waitFor(driver.app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch)
        Thread.sleep(forTimeInterval: 1.5)
        driver.snapshot("119-03-from-focused")
        // The keyboard and the sheet cover the cube: the sheet goes without Apply,
        // and the field it leaves keeps its plane solid (LayerRangeEditor's focus).
        driver.m4DismissRangeSheet()
        driver.closeSidebar()
        let focused = driver.m4Pixels()
        driver.snapshot("119-04-from-plane-green")
        let green = focused.share(in: canvas, where: M4Colors.isSolidPlane)
        XCTAssertGreaterThan(green, 0.0005, "The plane of the field “from” is solid green: \(green)")

        // Copy of the range, Paste on the other cube: it gets the "Layers" row and the range.
        driver.openSidebar()
        driver.m4PressRow("Range 0.00-2.00 (mm)")
        driver.m4PickMenuItem("Copy")
        driver.m4PressRow("Test cube 20 mm", 1)
        driver.m4PickMenuItem("Paste")
        driver.waitUntil(driver.row("Layers", 1), "exists == true", 10)
        XCTAssertTrue(driver.row("Range 0.00-2.00 (mm)", 1).exists, "The other cube has the range")
        driver.snapshot("119-04-pasted")

        // Undo takes the pasted range away, in one step.
        driver.closeSidebar()
        driver.m4TapCanvasTool("Undo")
        driver.openSidebar()
        driver.waitUntil(driver.row("Layers", 1), "exists == false", 10)
        XCTAssertTrue(driver.row("Range 0.00-2.00 (mm)").exists, "The first cube keeps its range")
        driver.snapshot("119-05-undone")

        // Copy of the "Layers" row: all the object's ranges, which Paste gives the other cube.
        driver.m4PressRow("Layers")
        driver.m4PickMenuItem("Copy")
        driver.m4PressRow("Test cube 20 mm", 1)
        driver.m4PickMenuItem("Paste")
        driver.waitUntil(driver.row("Layers", 1), "exists == true", 10)
        XCTAssertTrue(driver.row("Range 0.00-2.00 (mm)", 1).exists, "The other cube has the range")
        driver.snapshot("119-06-layers-pasted")
        driver.showObjects(false)
    }

    /// Row 121, a setting the selected objects disagree on (TabPrintModel's
    /// m_null_keys): with support on one cube of two, both selected show the
    /// switch half way (CheckBox::SetHalfChecked()); a tap gives both support.
    @MainActor
    func testMixedValueOfSelectedObjects() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.showObjects()

        // The first cube alone gets support.
        driver.tapRow("Test cube 20 mm", 0)
        driver.toggle("Enable support")
        driver.waitFor(driver.button("Undo the change of “Enable support”"))
        XCTAssertEqual(driver.lockCount(), 1)

        // Both selected: the switch stands half way.
        driver.tapButton("Select multiple objects")
        driver.tapRow("Test cube 20 mm", 1)
        driver.waitUntil(driver.row("Test cube 20 mm", 0), "isSelected == true", 10)
        driver.waitUntil(driver.row("Test cube 20 mm", 1), "isSelected == true", 10)
        let label = driver.label("Enable support")
        driver.reveal(label)
        let mixed = driver.control(of: label, .switch)
        driver.snapshot("121-01-half-checked")
        XCTAssertNotNil(mixed, "Enable support has its switch")
        XCTAssertFalse(["0", "1"].contains(mixed?.value ?? "0"), "The switch is neither on nor off: \(mixed?.value ?? "nil")")

        // A tap turns support on for both.
        driver.toggle("Enable support")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(driver.control(of: driver.label("Enable support"), .switch)?.value, "1", "The switch is on")
        XCTAssertEqual(driver.lockCount(), 2, "Both cubes have support of their own")
        driver.snapshot("121-02-support-for-both")
        driver.tapButton("Select multiple objects")

        // The second cube alone has support on.
        driver.tapRow("Test cube 20 mm", 1)
        XCTAssertTrue(driver.isOn("Enable support"), "The second cube has support")
        driver.showObjects(false)
    }

    /// Row 122, rows dragged in the object list (ObjectList::OnBeginDrag(),
    /// can_drop(), OnDrop()): a torus added to the test cube, the row of the
    /// cube's own mesh dragged onto the torus's goes after it, both keep their
    /// names, and the part's information names the cube; an object dropped onto
    /// another takes its place.
    @MainActor
    func testDragRows() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch(arguments: ["-OrcinusOpen", Fixtures.path("upstream/OrcaSlicer/tests/data/pyramid.obj")])
        driver.addCube()
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.showObjects()
        driver.waitFor(driver.row("pyramid.obj"))

        // An object dropped onto another of its plate takes its place.
        let objects = driver.m4Order(["pyramid.obj", "Test cube 20 mm"])
        XCTAssertEqual(objects, ["pyramid.obj", "Test cube 20 mm"], "The objects in the order they came")
        driver.m4DragRow(driver.row("Test cube 20 mm"), onto: driver.row("pyramid.obj"), snapshot: "122-01-object-held")
        driver.waitUntil(driver.row("Test cube 20 mm"), "isSelected == true", 10)
        XCTAssertEqual(driver.m4Order(["pyramid.obj", "Test cube 20 mm"]), ["Test cube 20 mm", "pyramid.obj"], "The cube took the pyramid's place")
        driver.snapshot("122-02-object-moved")

        // A torus added to the cube: its own mesh gets a row of its own, first.
        driver.m4PressRow("Test cube 20 mm")
        driver.m4PickMenuItem("Add part", snapshot: "122-02b-object-menu")
        driver.tap(driver.button("Torus"))
        driver.app.acceptPrimitiveSize()
        driver.answerInfo("Switch to per-object setting mode to edit modifier settings.")
        let torus = driver.row("Generic-Torus")
        driver.waitFor(torus)
        let parts = ["Test cube 20 mm", "Generic-Torus"]
        let before = driver.m4Order(parts)
        XCTAssertEqual(before, ["Test cube 20 mm", "Test cube 20 mm", "Generic-Torus"], "The object, its own mesh, then the torus")
        driver.snapshot("122-03-torus")

        // The cube's own mesh dragged onto the torus goes after it, and keeps its name.
        driver.m4DragRow(driver.row("Test cube 20 mm", 1), onto: torus, snapshot: "122-04-part-held")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(driver.m4Order(parts), ["Test cube 20 mm", "Generic-Torus", "Test cube 20 mm"], "The own mesh after the torus")
        driver.snapshot("122-05-part-moved")
        driver.closeSidebar()
        // The moved row is selected; the part's information names it after the object.
        let info = driver.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Part name: '")).firstMatch
        driver.waitFor(info)
        XCTAssertEqual(info.label.trimmingCharacters(in: .whitespacesAndNewlines), "Part name: Test cube 20 mm")
        driver.snapshot("122-06-part-info")
        driver.openSidebar()
        driver.showObjects(false)
    }

    /// Row 123, a locked plate (PartPlate::render_icons(), prepare_partplate(),
    /// ArrangeJob::prepare_all()): the plate's arrange and orient stay enabled
    /// and warn with OrcaSlicer's messages; arranging everything, with every
    /// object on the locked plate, warns too.
    @MainActor
    func testLockedPlateWarnings() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.addPlate()
        steps.plateMenu(1, "Lock current plate")
        XCTAssertTrue(steps.eventually(5) { steps.stripPlate(1).value as? String == "Plate locked" }, "The strip shows the lock")
        defer {
            steps.plateMenu(1, "Unlock current plate")
        }

        // The locked plate's menu: arrange and orient enabled.
        let items = steps.plateMenuItems(1, shot: "123-01-locked-plate-menu")
        XCTAssertEqual(items["Auto orient objects on current plate"], true, "Orient stays enabled")
        XCTAssertEqual(items["Arrange objects on current plate"], true, "Arrange stays enabled")

        // Orient: OrcaSlicer's warning on the plate.
        steps.plateMenu(1, "Auto orient objects on current plate")
        m4ExpectWarning(steps, "This plate is locked.\nCannot auto-orient on this plate.", "123-02-orient-warning")
        // Arrange: the same for arranging.
        steps.plateMenu(1, "Arrange objects on current plate")
        m4ExpectWarning(steps, "This plate is locked.\nCannot auto-arrange on this plate.", "123-03-arrange-warning")
        // Arrange all objects: every copy is on the locked plate.
        steps.touchTool("Arrange all objects")
        let arrange = steps.app.buttons.matching(NSPredicate(format: "label == 'Arrange'")).firstMatch
        XCTAssertTrue(arrange.waitForExistence(timeout: 5), "The arrange options show their Arrange")
        arrange.tap()
        m4ExpectWarning(steps, "All the selected objects are on a locked plate.\nCannot auto-arrange these objects.", "123-04-arrange-all-warning")
        if arrange.exists { steps.touchTool("Arrange all objects") }
    }

    /// The warning notification says `text`; its Close closes it.
    @MainActor
    private func m4ExpectWarning(_ steps: M7Steps, _ text: String, _ shot: String, file: StaticString = #filePath, line: UInt = #line) {
        let first = text.components(separatedBy: "\n").last ?? text
        let message = steps.app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", first)).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10), "The warning “\(text)” shows", file: file, line: line)
        steps.shot(shot)
        let close = steps.app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.last { $0.exists && !$0.frame.isEmpty }
        XCTAssertNotNil(close, "The notification has its Close", file: file, line: line)
        if let close { steps.touch(close) }
        XCTAssertTrue(steps.eventually(5) { !message.exists }, "Close closes the warning", file: file, line: line)
    }
}

/// A screenshot's pixels by window point, drawn upright: a landscape screen's
/// screenshot keeps the portrait pixels and says how they turn.
struct M4Screen {
    let width: Int
    let height: Int
    /// Pixels per point.
    let scale: CGFloat
    private let bytes: [UInt8]

    init(_ image: UIImage, pointWidth: CGFloat) {
        let upright: UIImage
        if image.imageOrientation == .up {
            upright = image
        } else {
            let format = UIGraphicsImageRendererFormat()
            format.scale = image.scale
            upright = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }
        }
        let cgImage = upright.cgImage!
        let w = cgImage.width
        let h = cgImage.height
        width = w
        height = h
        scale = CGFloat(w) / pointWidth
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        bytes = pixels
    }

    func pixel(_ x: Int, _ y: Int) -> CanvasColor {
        let cx = min(max(x, 0), width - 1)
        let cy = min(max(y, 0), height - 1)
        let offset = (cy * width + cx) * 4
        return CanvasColor(r: Double(bytes[offset]), g: Double(bytes[offset + 1]), b: Double(bytes[offset + 2]))
    }

    /// The mean colour of a square of 5 × 5 points around a window point.
    func color(at point: CGPoint) -> CanvasColor {
        mean(in: CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5))
    }

    /// The mean colour of a rectangle in window points.
    func mean(in rect: CGRect) -> CanvasColor {
        var sum = CanvasColor(r: 0, g: 0, b: 0)
        var count = 0.0
        forEachPixel(in: rect, step: 1) { color in
            sum = CanvasColor(r: sum.r + color.r, g: sum.g + color.g, b: sum.b + color.b)
            count += 1
        }
        return count == 0 ? sum : CanvasColor(r: sum.r / count, g: sum.g / count, b: sum.b / count)
    }

    /// The part of the pixels in `rect` whose colour differs from `other`'s by more than `threshold` in a component.
    func differing(from other: M4Screen, in rect: CGRect, threshold: Double) -> Double {
        var differing = 0.0
        var count = 0.0
        let x0 = Int(rect.minX * scale), x1 = Int(rect.maxX * scale)
        let y0 = Int(rect.minY * scale), y1 = Int(rect.maxY * scale)
        for y in stride(from: y0, to: y1, by: 2) {
            for x in stride(from: x0, to: x1, by: 2) {
                if pixel(x, y).distance(to: other.pixel(x, y)) > threshold { differing += 1 }
                count += 1
            }
        }
        return count == 0 ? 0 : differing / count
    }

    /// The pixels of `rect` that satisfy `test`, as a part of all.
    func share(in rect: CGRect, where test: (CanvasColor) -> Bool) -> Double {
        var matching = 0.0
        var count = 0.0
        forEachPixel(in: rect, step: 2) { color in
            if test(color) { matching += 1 }
            count += 1
        }
        return count == 0 ? 0 : matching / count
    }

    private func forEachPixel(in rect: CGRect, step: Int, _ body: (CanvasColor) -> Void) {
        let x0 = Int(rect.minX * scale), x1 = Int(rect.maxX * scale)
        let y0 = Int(rect.minY * scale), y1 = Int(rect.maxY * scale)
        for y in stride(from: y0, to: y1, by: step) {
            for x in stride(from: x0, to: x1, by: step) { body(pixel(x, y)) }
        }
    }
}

/// The colours the scenarios look for on the canvas.
enum M4Colors {
    /// SOLID_PLANE_COLOR of Selection.cpp: (0, 174, 66).
    static func isSolidPlane(_ color: CanvasColor) -> Bool {
        abs(color.r - 0) < 30 && abs(color.g - 174) < 30 && abs(color.b - 66) < 30
    }

    /// The theme's accentSelected, which marks a row: #BFE1DE, #223C3C in the dark theme.
    static func isAccentSelected(_ color: CanvasColor) -> Bool {
        color.distance(to: CanvasColor(r: 191, g: 225, b: 222)) < 10 || color.distance(to: CanvasColor(r: 34, g: 60, b: 60)) < 10
    }
}

extension SettingsScenarioDriver {
    /// The screen's pixels, by window point.
    func m4Pixels() -> M4Screen {
        M4Screen(XCUIScreen.main.drawnScreenshot().image, pointWidth: window.frame.width)
    }

    /// The canvas the checks compare: right of a docked sidebar, between the
    /// toolbar and the controls at the bottom.
    func m4CanvasRegion() -> CGRect {
        let frame = window.frame
        let left = docked ? frame.width * 0.4 : frame.width * 0.04
        return CGRect(x: left, y: frame.height * 0.2, width: frame.width * 0.96 - left, height: frame.height * 0.55)
    }

    /// A tool of the canvas, touched where it is: the 3D view's element covers it.
    func m4TapCanvasTool(_ label: String) {
        let bounds = window.frame
        let tool = app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
            .last { $0.exists && !$0.frame.isEmpty && bounds.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
        guard let tool else {
            XCTFail("The canvas has no tool “\(label)”")
            return
        }
        waitUntil(tool, "isEnabled == true", 30)
        tap(at: CGPoint(x: tool.frame.midX, y: tool.frame.midY))
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// Closes the range's sheet without applying: a swipe down a phone's sheet,
    /// a tap beside a tablet's dialog.
    func m4DismissRangeSheet() {
        let apply = button("Apply")
        let title = app.staticTexts["Edit heights"]
        for _ in 0..<3 where apply.exists {
            if docked {
                tap(at: CGPoint(x: window.frame.width * 0.95, y: window.frame.height * 0.08))
            } else {
                // Down from the sheet's top, keyboard and all.
                let top = title.exists ? title.frame.minY - 12 : apply.frame.minY - 120
                drag(from: CGPoint(x: window.frame.midX, y: top), to: CGPoint(x: window.frame.midX, y: window.frame.height * 0.98), velocity: .fast)
            }
            _ = apply.waitForNonExistence(timeout: 3)
        }
        XCTAssertFalse(apply.exists, "The sheet of the range closes")
    }

    /// A long press on the row, which opens its menu. In the iOS 26.1 simulator
    /// a menu sometimes raises the software keyboard with no field focused,
    /// which covers the menu's lower items: the menu is then closed with a
    /// touch at the right edge and opened again.
    func m4PressRow(_ name: String, _ index: Int = 0, file: StaticString = #filePath, line: UInt = #line) {
        // A tablet's menu opens beside the row, clear of a keyboard.
        if window.frame.width >= 600 {
            pressRow(name, index, file: file, line: line)
            return
        }
        for attempt in 0..<3 {
            pressRow(name, index, file: file, line: line)
            Thread.sleep(forTimeInterval: 1)
            if !app.keyboards.firstMatch.exists || attempt == 2 { return }
            tap(at: CGPoint(x: window.frame.width - 4, y: window.frame.height * 0.3))
            _ = app.collectionViews.firstMatch.waitForNonExistence(timeout: 5)
            _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// An item of the open menu. A long menu builds the items it shows: a
    /// quick flick up its list brings the next ones (a slow drag over a menu
    /// picks the item it ends on), and XCUITest's own tap scrolls to an item
    /// built but out of view.
    func m4PickMenuItem(_ title: String, snapshot name: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let menu = app.collectionViews.firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "No menu is open", file: file, line: line)
        if let name { snapshot(name) }
        // A tablet's menu, or a phone's with no keyboard over it: the driver's own
        // pick. iOS 27 takes the quick flick below for a pick at the row it ends on.
        if window.frame.width >= 600 || !app.keyboards.firstMatch.exists {
            pickMenuItem(title, file: file, line: line)
            return
        }
        let item = app.collectionViews.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        for _ in 0..<8 where !item.exists {
            // A flick over the part of the menu in view: the keyboard may cover the rest.
            let keyboard = app.keyboards.firstMatch
            let frame = menu.frame
            let bottom = min(frame.maxY, keyboard.exists ? keyboard.frame.minY : window.frame.height) - 30
            let top = max(frame.minY, 0) + 30
            let origin = window.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: frame.midX, dy: bottom))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: frame.midX, dy: top)), withVelocity: .fast, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(item.exists, "The menu has no “\(title)”", file: file, line: line)
        item.tap()
        Thread.sleep(forTimeInterval: 1)
    }

    /// The rows of the list with these names, top to bottom.
    func m4Order(_ names: [String]) -> [String] {
        let bounds = window.frame
        return snapshots(.button)
            .filter { names.contains($0.label) && !$0.frame.isEmpty && bounds.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) && $0.frame.minX < bounds.width * 0.6 }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    /// A long press on `row` that then moves onto `target` and lets go there:
    /// the list lifts the row (OnBeginDrag()) and drops it (OnDrop()).
    func m4DragRow(_ row: XCUIElement, onto target: XCUIElement, snapshot name: String) {
        reveal(row, above: window.frame.height * 0.7)
        waitFor(target)
        let from = row.frame
        let to = target.frame
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: from.midX, dy: from.midY))
            .press(
                forDuration: 1.2,
                thenDragTo: origin.withOffset(CGVector(dx: to.midX, dy: to.midY)),
                withVelocity: .slow,
                thenHoldForDuration: 0.6
            )
        Thread.sleep(forTimeInterval: 1)
        snapshot(name)
    }
}

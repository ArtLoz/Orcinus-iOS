import Compression
import CryptoKit
import UIKit
import XCTest

/// A scenario of stage M7: it stops at its first failure, and the failure
/// attaches what the screen showed.
class M7ScenarioCase: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func record(_ issue: XCTIssue) {
        var issue = issue
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "failure"
        attachment.lifetime = .keepAlways
        issue.add(attachment)
        super.record(issue)
    }
}

/// The steps the scenarios of the full preview, the plates and the Home and
/// Project tabs (stage M7) take: the app they drive and the test they attach
/// their screenshots to.
@MainActor
final class M7Steps {
    let app = XCUIApplication()
    private unowned let test: XCTestCase

    init(_ test: XCTestCase) {
        self.test = test
    }

    /// Launches the app on `tab`, with `files` handed over as another app's
    /// documents, and readies it (UITestSupport's ready()).
    func launch(tab: String = "prepare", open files: [String] = []) {
        app.launchArguments = ["-OrcinusTab", tab] + (files.isEmpty ? [] : ["-OrcinusOpen"] + files)
        app.launch()
        app.ready()
    }

    var window: XCUIElement { app.windows.firstMatch }

    /// A phone in portrait: the sidebar is a drawer over the whole window.
    var compact: Bool { window.frame.width < 600 }

    /// The sidebar stands docked beside the canvas, from 840 points.
    var docked: Bool { window.frame.width >= 840 }

    /// A screenshot of the step, once the sheets and menus have settled.
    func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.drawnScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }

    /// Waits until `element` matches `predicate`, failing the test after `timeout`.
    func wait(_ predicate: String, _ element: XCUIElement, _ timeout: TimeInterval = 30, _ message: @autoclosure () -> String = "") {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        let text = message()
        XCTAssertEqual(result, .completed, text.isEmpty ? "\(element.description) never matched \(predicate)" : text)
    }

    /// Waits until `condition` holds, polling; false after `timeout`.
    @discardableResult
    func eventually(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return condition()
    }

    /// A touch in the middle of `element`: XCUITest finds the 3D view's own
    /// accessibility element over the canvas's tools, and calls them not hittable.
    /// The point is the window's, from the element's frame: a coordinate of the
    /// element itself has XCUITest scroll it "to visible" first, which fails
    /// for an element it takes for covered.
    func touch(_ element: XCUIElement) {
        let frame = element.frame
        touch(at: CGPoint(x: frame.midX, y: frame.midY))
    }

    /// A touch at a point of the window, in points.
    func touch(at point: CGPoint) {
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
    }

    /// The element of that type and label on the page shown. The tabs behind it
    /// keep their pages, whose elements XCUITest lists too, and calls the
    /// canvas's tools not hittable, as the 3D view's element covers them: the
    /// page's own element is told by `place`, where it stands in the window.
    func shown(
        _ type: XCUIElement.ElementType,
        _ label: String,
        timeout: TimeInterval = 10,
        where place: @escaping (CGRect) -> Bool = { _ in true }
    ) -> XCUIElement {
        let query = app.descendants(matching: type).matching(NSPredicate(format: "label == %@", label))
        let bounds = window.frame
        var found: XCUIElement?
        eventually(timeout) {
            found = query.allElementsBoundByIndex.last { element in
                element.exists && !element.frame.isEmpty && bounds.contains(CGPoint(x: element.frame.midX, y: element.frame.midY)) && place(element.frame)
            }
            return found != nil
        }
        return found ?? query.firstMatch
    }

    /// The Preview tab shows, rather than Prepare.
    var previewShown: Bool { app.buttons["Preview"].isSelected }

    /// Where the plates' strip of the page shown stands: the preview's plate bar
    /// at the top of its canvas, Prepare's under the thumb at the bottom.
    private func onStrip(_ frame: CGRect) -> Bool {
        previewShown ? frame.midY < window.frame.height / 2 : frame.midY > window.frame.height / 2
    }

    /// The buttons of the plates' strip of the page shown, "01", "02"…, in their order.
    func stripPlates() -> [XCUIElement] {
        let bounds = window.frame
        return app.buttons.matching(NSPredicate(format: "label MATCHES '[0-9][0-9]'")).allElementsBoundByIndex
            .filter { $0.exists && !$0.frame.isEmpty && bounds.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) && onStrip($0.frame) }
            .sorted { $0.frame.minX < $1.frame.minX }
    }

    /// The plate of the strip with that number, "01" for the first.
    func stripPlate(_ number: Int) -> XCUIElement {
        shown(.button, String(format: "%02d", number), where: onStrip)
    }

    // MARK: Prepare

    /// The tools are enabled once the engine has described the plate.
    func waitForTools() {
        let cube = app.buttons["Add a 20 mm test cube"]
        XCTAssertTrue(cube.waitForExistence(timeout: 30), "The Prepare page shows its tools")
        wait("isEnabled == true", cube, 90, "The engine describes the plate")
    }

    /// The plate can be edited again: nothing imports, slices or changes it, and
    /// the engine is on its current plate (PrepareUiState.canEditPlate, which
    /// enables the canvas's tools, the plates' strip and the object list's rows).
    func waitIdle(timeout: TimeInterval = 60) {
        let cube = app.buttons["Add a 20 mm test cube"]
        // A drawer over the canvas takes the canvas's tools out of the tree, and
        // the object list's rows do not tell: the drawer closes for the wait,
        // and the object list shows again.
        let drawer = !cube.exists && app.buttons["File"].exists
        if drawer { closeSidebar() }
        wait("isEnabled == true", cube, timeout, "The plate settles")
        if drawer { showObjectList() }
    }

    /// Touches a tool of the canvas once it is enabled.
    func touchTool(_ label: String) {
        let tool = app.buttons[label]
        wait("isEnabled == true", tool, 60, "\(label) is enabled")
        touch(tool)
    }

    /// "Arrange all objects": the tool opens the arrange options, whose Arrange
    /// arranges every plate (ArrangeJob::prepare_all()); the options are closed again.
    func arrangeAll() {
        touchTool("Arrange all objects")
        let arrange = app.buttons.matching(NSPredicate(format: "label == 'Arrange'")).firstMatch
        XCTAssertTrue(arrange.waitForExistence(timeout: 5), "The arrange options show their Arrange")
        arrange.tap()
        Thread.sleep(forTimeInterval: 1)
        waitIdle()
        // The options stay open after Arrange: the tool closes them.
        if arrange.exists { touchTool("Arrange all objects") }
        XCTAssertTrue(eventually(5) { !arrange.exists }, "The arrange options close")
    }

    /// The 20 mm test cube onto the current plate, where it becomes the object selected.
    func addCube() {
        waitIdle()
        let added = app.staticTexts["Object name: Test cube 20 mm"]
        touch(app.buttons["Add a 20 mm test cube"])
        // A tab just shown may let the first touch go while it fades in: a second
        // one then. (A tablet keeps the notification of a cube added before.)
        if !added.waitForExistence(timeout: 8) {
            touch(app.buttons["Add a 20 mm test cube"])
        }
        XCTAssertTrue(added.waitForExistence(timeout: 8), "The cube is added and selected")
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// "Add plate" of the canvas's toolbar: the new plate becomes the current one.
    func addPlate() {
        let plates = max(stripPlates().count, 1)
        touchTool("Add plate")
        XCTAssertTrue(eventually(10) { stripPlates().count == plates + 1 }, "A plate is added to the strip")
        Thread.sleep(forTimeInterval: 1)
    }

    /// Holds a strip's plate and touches `item` of its menu.
    func plateMenu(_ number: Int, _ item: String) {
        waitIdle()
        let plate = stripPlate(number)
        plate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        let entry = app.buttons[item]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "The menu of plate \(number) has \(item)")
        entry.tap()
    }

    /// The menu of a strip's plate, open, with its items' enabled states; the menu is closed again.
    func plateMenuItems(_ number: Int, shot name: String? = nil) -> [String: Bool] {
        waitIdle()
        stripPlate(number).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        let first = app.buttons["Remove current plate (if not last one)"]
        XCTAssertTrue(first.waitForExistence(timeout: 5), "The menu of plate \(number) opens")
        if let name { shot(name) }
        var items: [String: Bool] = [:]
        for label in plateMenuLabels {
            let item = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
            if item.exists { items[label] = item.isEnabled }
        }
        for label in ["Lock current plate", "Unlock current plate"] {
            let item = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
            if item.exists { items[label] = item.isEnabled }
        }
        dismissMenu()
        return items
    }

    /// A touch beside an open menu closes it: at the window's right edge, clear
    /// of the menus, which open at the left, of the tab bar and of a keyboard.
    func dismissMenu() {
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.4)).tap()
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// The items of PlateMenuItems, without the lock, which changes its label.
    let plateMenuLabels = [
        "Remove current plate (if not last one)",
        "Auto orient objects on current plate",
        "Arrange objects on current plate",
        "Customize current plate",
        "Move plate to the front",
        "Edit current plate name",
    ]

    // MARK: Sidebar

    /// The sidebar, opened where it is not docked open.
    func openSidebar() {
        let expand = shown(.button, "Expand sidebar", timeout: 2)
        if expand.exists && expand.isHittable { touch(expand) }
        XCTAssertTrue(app.buttons["File"].waitForExistence(timeout: 10), "The sidebar shows the project's File menu")
    }

    /// The sidebar over the canvas closed with a touch on its scrim; a docked one stays.
    func closeSidebar() {
        guard !docked, app.buttons["File"].exists else { return }
        // The drawer and the tablet's panel are at most 360 points wide, at the left.
        for _ in 0..<3 where app.buttons["File"].exists {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.6)).tap()
            eventually(3) { !app.buttons["File"].exists }
        }
        XCTAssertFalse(app.buttons["File"].exists, "The sidebar over the canvas closes")
    }

    /// The File menu of the sidebar's project title, opened.
    func openFileMenu() {
        openSidebar()
        scrollSidebarToTop()
        app.buttons["File"].tap()
        XCTAssertTrue(app.buttons["New Project"].waitForExistence(timeout: 5), "The File menu opens")
    }

    /// An item of the File menu; false when it is disabled, and the menu closed.
    @discardableResult
    func fileMenu(_ item: String) -> Bool {
        openFileMenu()
        let entry = app.buttons[item]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "The File menu has \(item)")
        if !entry.isEnabled {
            dismissMenu()
            return false
        }
        entry.tap()
        return true
    }

    /// Whether the File menu's items are enabled, the menu closed again.
    func fileMenuStates(_ items: [String], shot name: String? = nil) -> [String: Bool] {
        openFileMenu()
        if let name { shot(name) }
        var states: [String: Bool] = [:]
        for item in items {
            let entry = app.buttons[item]
            if entry.exists { states[item] = entry.isEnabled }
        }
        dismissMenu()
        return states
    }

    /// The project's name in the sidebar's title, with the star of unsaved changes.
    func projectTitle() -> String? {
        openSidebar()
        scrollSidebarToTop()
        // The title follows the project's icon (OrcaSidebarTitle); the tab bar
        // under a phone's drawer has texts at its height too.
        let icon = app.images["orca/open_project"]
        guard icon.exists else { return nil }
        let mark = icon.frame
        return app.staticTexts.allElementsBoundByIndex
            .first { $0.frame.minX >= mark.maxX && $0.frame.minX < mark.maxX + 24 && abs($0.frame.midY - mark.midY) < 10 && $0.frame.height < 30 && !$0.label.isEmpty }?
            .label
    }

    /// The sidebar's list scrolled back to its top, where the project's title is.
    func scrollSidebarToTop() {
        let file = app.buttons["File"]
        for _ in 0..<12 where !(file.exists && file.isHittable) {
            dragSidebar(from: 0.3, to: 0.9)
        }
    }

    /// A drag along the sidebar's left edge, between heights of the window
    /// (0 its top, 1 its bottom): clear of the sidebar's fields, which a press
    /// would focus.
    func dragSidebar(from start: CGFloat, to end: CGFloat) {
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let height = window.frame.height
        origin.withOffset(CGVector(dx: 6, dy: height * start))
            .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 6, dy: height * end)))
    }

    /// The sidebar's Objects mode: the object list, grouped by plates.
    func showObjectList() {
        openSidebar()
        let objects = app.buttons["Objects"]
        XCTAssertTrue(objects.waitForExistence(timeout: 10))
        for _ in 0..<10 where !objects.isHittable {
            dragSidebar(from: 0.7, to: 0.4)
        }
        if !objects.isSelected { objects.tap() }
        Thread.sleep(forTimeInterval: 0.8)
        // The list stands under the switch: a drag brings its rows up from the window's edge.
        let switchTop = objects.frame.minY
        if switchTop > window.frame.height * 0.3 {
            dragSidebar(from: 0.8, to: 0.8 - (switchTop / window.frame.height - 0.25))
            Thread.sleep(forTimeInterval: 0.8)
        }
    }

    /// The rows of the object list as they read top to bottom: the plates, "Outside", and the objects under them.
    func objectListRows() -> [String] {
        // The sidebar ends where its File button does.
        let sidebarEnd = app.buttons["File"].frame.maxX
        let rows = app.buttons.matching(NSPredicate(format: "label MATCHES '^Plate [0-9]+( \\\\(.*\\\\))?$' OR label == 'Outside' OR label BEGINSWITH 'Test cube' OR label BEGINSWITH 'Cube' OR label BEGINSWITH 'calibration'"))
            .allElementsBoundByIndex
            .filter { $0.exists && $0.frame.width > 0 && $0.frame.minX < sidebarEnd }
        return rows.sorted { $0.frame.minY < $1.frame.minY }.map(\.label)
    }

    /// A row of the object list by its name.
    func objectListRow(_ name: String) -> XCUIElement {
        let sidebarEnd = app.buttons["File"].frame.maxX
        return app.buttons.matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex
            .first { $0.exists && $0.frame.minX < sidebarEnd } ?? app.buttons[name]
    }

    /// The objects the object list has under each plate and under "Outside", by the row's name.
    func objectsByPlate() -> [String: Int] {
        var groups: [String: Int] = [:]
        var current: String?
        for row in objectListRows() {
            if row.range(of: #"^Plate \d+"#, options: .regularExpression) != nil || row == "Outside" {
                current = row
                groups[row] = groups[row] ?? 0
            } else if let current {
                groups[current, default: 0] += 1
            }
        }
        return groups
    }

    /// Holds the object list's row and touches `item` of its menu, and `then` of the submenu `item` opens.
    func objectListMenu(_ row: String, _ item: String, then subitem: String? = nil) {
        waitIdle()
        objectListRow(row).press(forDuration: 1.2)
        let entry = app.buttons.matching(NSPredicate(format: "label == %@", item)).allElementsBoundByIndex.last ?? app.buttons[item]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "The menu of \(row) has \(item)")
        entry.tap()
        if let subitem {
            let next = app.buttons.matching(NSPredicate(format: "label == %@", subitem)).allElementsBoundByIndex.last ?? app.buttons[subitem]
            XCTAssertTrue(next.waitForExistence(timeout: 5), "\(item) offers \(subitem)")
            next.tap()
        }
        Thread.sleep(forTimeInterval: 1)
    }

    /// The items of the object list row's menu, with whether each is enabled; the menu is closed again.
    func objectListMenuItems(_ row: String, shot name: String? = nil) -> [String: Bool] {
        waitIdle()
        objectListRow(row).press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Select All Plates"].waitForExistence(timeout: 5), "The plate's menu opens")
        if let name { shot(name) }
        var items: [String: Bool] = [:]
        for label in ["Select All", "Select All Plates", "Delete All", "Arrange", "Reload All", "Auto Rotate", "Delete Plate", "Lock", "Unlock", "Edit Plate Name"] {
            let item = app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last
            if let item, item.exists { items[label] = item.isEnabled }
        }
        dismissMenu()
        return items
    }

    /// Types `text` into the field of the sheet that shows (a name's dialog), in place of what it held, and takes it with OK.
    func typeIntoSheet(_ text: String, title: String?) {
        if let title {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5) || app.navigationBars[title].exists, "\(title) opens")
        }
        Thread.sleep(forTimeInterval: 1)
        let field = app.textFields.allElementsBoundByIndex.last { $0.exists && $0.frame.minY > 0 }
        guard let field else {
            XCTFail("The sheet has a field")
            return
        }
        field.tap()
        // Keys typed while a tablet's keyboard comes up may go: the field is typed again then.
        for _ in 0..<3 where field.value as? String != text {
            let old = field.value as? String ?? ""
            let placeholder = field.placeholderValue ?? ""
            if !old.isEmpty && old != placeholder {
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
            }
            field.typeText(text)
            eventually(2) { field.value as? String == text }
        }
        XCTAssertEqual(field.value as? String, text, "The field holds what was typed")
        let ok = app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last
        XCTAssertNotNil(ok, "The sheet has OK")
        ok?.tap()
        Thread.sleep(forTimeInterval: 1)
    }

    /// A choice of the plate's settings sheet: the field showing `current` (the
    /// first under the title `below`, where several show it) opens its options, of which `option` is taken.
    func choosePlateSetting(_ current: String, _ option: String, below title: String? = nil) {
        XCTAssertTrue(app.staticTexts["Plate Settings"].waitForExistence(timeout: 5) || app.navigationBars["Plate Settings"].exists, "The plate's settings open")
        let fields = app.buttons.matching(NSPredicate(format: "label == %@", current)).allElementsBoundByIndex
        let field: XCUIElement?
        if let title, let heading = app.staticTexts.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.last {
            field = fields.filter { $0.frame.minY >= heading.frame.maxY - 1 }.min { $0.frame.minY < $1.frame.minY }
        } else {
            field = fields.last
        }
        XCTAssertNotNil(field, "The plate's settings show \(current)")
        // The menu's item, not a field of the sheet that shows the same choice:
        // the fields stand where the one touched does, at the sheet's left. (An
        // element bound by index is found again when read: its frame is read first.)
        let fieldX = field?.frame.minX ?? 0
        let fieldWidth = field?.frame.width ?? 0
        field?.tap()
        var choice: XCUIElement?
        eventually(5) {
            choice = app.buttons.matching(NSPredicate(format: "label == %@", option)).allElementsBoundByIndex
                .last { $0.exists && !(abs($0.frame.minX - fieldX) < 2 && abs($0.frame.width - fieldWidth) < 2) }
            return choice != nil
        }
        let found = app.buttons.matching(NSPredicate(format: "label == %@", option)).allElementsBoundByIndex.map(\.frame)
        XCTAssertNotNil(choice, "\(option) is offered: \(found)")
        choice?.tap()
        XCTAssertTrue(eventually(5) { app.buttons.matching(NSPredicate(format: "label == %@", option)).count > 0 }, "\(option) is chosen")
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// The squares of a filament order of the plate's settings (DragCanvas) under
    /// the title `below`, left to right: the first row of numbers under it.
    func filamentOrder(below title: String) -> [XCUIElement] {
        guard let heading = app.staticTexts.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.last else { return [] }
        let squares = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]$'")).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY > heading.frame.maxY && !$0.frame.isEmpty }
        guard let row = squares.map(\.frame.midY).min() else { return [] }
        return squares.filter { abs($0.frame.midY - row) < 4 }.sorted { $0.frame.minX < $1.frame.minX }
    }

    /// The plate's settings taken with their OK.
    func confirmPlateSettings() {
        let ok = app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last
        XCTAssertNotNil(ok, "The plate's settings have OK")
        ok?.tap()
        XCTAssertTrue(eventually(5) { !app.staticTexts["Plate Settings"].exists }, "The plate's settings close")
    }

    /// The selected object given `filament` with the keyboard's digit (OrcaSlicer's
    /// "1-9: set filament for object/part"), on the Prepare canvas. The
    /// simulator attaches its hardware keyboard with the first key typed, and
    /// loses the modifiers held with that one: a space comes first.
    func setFilamentOfSelection(_ filament: Int) {
        closeSidebar()
        if !app.buttons["Prepare"].isSelected { app.buttons["Prepare"].tap() }
        waitIdle()
        app.typeKey(UITestRun.idleKey, modifierFlags: [])
        app.typeKey(String(filament), modifierFlags: [])
        Thread.sleep(forTimeInterval: 1)
        waitIdle()
    }

    /// The filament the object list's row at `index` (from the top) shows in its filament column.
    func filamentOfObjectRow(_ index: Int) -> String? {
        let sidebarEnd = app.buttons["File"].frame.maxX
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Test cube' OR label == 'Cube'")).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minX < sidebarEnd }
            .sorted { $0.frame.minY < $1.frame.minY }
        guard let row = rows.m7Get(index) else { return nil }
        return app.buttons.matching(NSPredicate(format: "label MATCHES '^[0-9]+$'")).allElementsBoundByIndex
            .first { $0.frame.minX > row.frame.maxX && $0.frame.maxX <= sidebarEnd && abs($0.frame.midY - row.frame.midY) < 16 }?
            .label
    }

    /// The plate's filaments brought back to one: every slot after the first
    /// deleted with the "Delete" of its edit button's menu. The filaments are
    /// the app's presets, which outlive a launch.
    func keepOneFilament() {
        openSidebar()
        scrollSidebarToTop()
        for _ in 0..<6 {
            let slots = app.buttons.matching(NSPredicate(format: "label MATCHES '^[0-9]$'")).allElementsBoundByIndex
                .filter { $0.exists && $0.frame.minX < 60 && $0.frame.width < 30 }
                .sorted { $0.frame.minY < $1.frame.minY }
            guard slots.count > 1, let last = slots.last else { return }
            let edit = app.buttons.matching(NSPredicate(format: "label == 'Click to edit preset'")).allElementsBoundByIndex
                .first { abs($0.frame.midY - last.frame.midY) < 20 }
            guard let edit else {
                XCTFail("Filament \(last.label) has its edit button")
                return
            }
            edit.tap()
            let delete = app.buttons["Delete"]
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "The filament's menu has Delete")
            delete.tap()
            Thread.sleep(forTimeInterval: 1.5)
        }
    }

    /// The text that follows the one labelled `label` in the page, as a value follows its label.
    func valueAfter(_ label: String) -> String? {
        let texts = visibleTexts()
        guard let index = texts.firstIndex(where: { $0.label == label }), index + 1 < texts.count else { return nil }
        return texts[index + 1].label
    }

    /// The texts that show in the window, in their order, those cut by its
    /// edge too: a sheet's below the edge are left out.
    func visibleTexts() -> [XCUIElement] {
        let height = window.frame.height
        return app.staticTexts.allElementsBoundByIndex.filter { $0.exists && $0.frame.maxY > 0 && $0.frame.minY < height }
    }

    /// The duration that follows `label` ("Total time:"), in seconds.
    func durationAfter(_ label: String) -> Int? {
        valueAfter(label).flatMap(m7Seconds)
    }

    /// The print time of the plate the preview shows: the summary's figure over "Print time".
    func printTime() -> Int? {
        let texts = visibleTexts()
        if let index = texts.firstIndex(where: { $0.label == "Print time" }), index > 0 {
            return m7Seconds(texts[index - 1].label)
        }
        // A wide canvas's legend panel: its summary button reads "9m51s, Print time, …".
        let parts = legendSummary()?.label.components(separatedBy: ", ") ?? []
        guard let index = parts.firstIndex(of: "Print time"), index > 0 else { return nil }
        return m7Seconds(parts[index - 1])
    }

    // MARK: Slicing

    /// Where Prepare's Slice button stands: at the bottom of its canvas, or in
    /// the tab bar of a wide window.
    private func onPrepareSlice(_ frame: CGRect) -> Bool {
        frame.midY > window.frame.height / 2 || frame.midY < 130
    }

    /// Prepare's Slice button, "Slice plate" or "Slice all" as its menu chose.
    func prepareSliceButton(_ label: String = "Slice plate") -> XCUIElement {
        if !app.buttons["Prepare"].isSelected { app.buttons["Prepare"].tap() }
        return shown(.button, label, where: onPrepareSlice)
    }

    /// Slices the current plate from Prepare and waits for the preview of its toolpaths.
    func slicePlate(timeout: TimeInterval = 180) {
        let slice = prepareSliceButton()
        wait("isEnabled == true", slice, 60, "The plate can be sliced")
        touch(slice)
        waitForPreview(timeout: timeout)
    }

    /// The Preview tab with the toolpaths of a slice.
    func waitForPreview(timeout: TimeInterval = 180) {
        wait("isSelected == true", app.buttons["Preview"], timeout, "The slice shows its preview")
        XCTAssertTrue(app.descendants(matching: .any)["Layer slider"].waitForExistence(timeout: timeout), "The preview shows the toolpaths")
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// Whether the preview shows the statistics of all plates (GCodeViewer::render_all_plates_stats()).
    /// Its "Total cost:", which the legend of a plate does not have (it writes "Cost:").
    var statisticsShown: Bool {
        let height = window.frame.height
        return app.staticTexts.matching(NSPredicate(format: "label == 'Total cost:'")).allElementsBoundByIndex
            .contains { $0.exists && $0.frame.minY >= 0 && $0.frame.maxY <= height }
    }

    /// Whether the slicing notification shows ("Slicing: 42%").
    var slicing: Bool {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Slicing:'")).firstMatch.exists
    }

    /// A slice that starts by itself, as picking an unsliced plate in the
    /// preview starts one: its notification shows, then goes with the toolpaths.
    func waitForSliceStartedByItself(timeout: TimeInterval = 180) {
        // A cube may be sliced before the notification is looked for: its toolpaths then show already.
        let seen = eventually(15) { slicing }
        XCTAssertTrue(seen || app.descendants(matching: .any)["Layer slider"].exists, "The plate starts slicing by itself")
        XCTAssertTrue(eventually(timeout) { !slicing && app.descendants(matching: .any)["Layer slider"].exists }, "The slice ends with its toolpaths")
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// The slice mode chosen with the arrow of the Slice button: "Slice plate" or "Slice all".
    func chooseSliceMode(_ mode: String) {
        if !app.buttons["Prepare"].isSelected { app.buttons["Prepare"].tap() }
        let arrow = shown(.button, "Slice all, Slice plate", where: onPrepareSlice)
        touch(arrow)
        let item = app.buttons.matching(NSPredicate(format: "label == %@", mode)).allElementsBoundByIndex.last
        XCTAssertNotNil(item, "The Slice button's menu offers \(mode)")
        item?.tap()
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// The value of the move slider, "145/145".
    func moveLabel() -> String? {
        let slider = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Moves of the layer'")).firstMatch
        return slider.exists ? slider.value as? String : nil
    }

    /// The move slider `count` moves back with "Previous move", one at a time,
    /// each waited for: a touch while the preview still loads may go.
    func stepMovesBack(_ count: Int) {
        func position() -> Int? { moveLabel()?.split(separator: "/").first.flatMap { Int($0) } }
        guard let start = position() else {
            XCTFail("The move slider shows")
            return
        }
        for step in 1...count {
            for _ in 0..<3 where (position() ?? 0) > start - step {
                app.buttons["Previous move"].tap()
                eventually(2) { position() == start - step }
            }
        }
        XCTAssertEqual(position(), start - count, "\(count) moves back")
    }

    /// The lines of the G-code window, top to bottom, as "<number> <text>".
    func gcodeWindowLines() -> [String] {
        let height = window.frame.height
        return app.staticTexts.matching(NSPredicate(format: "label MATCHES '^ *[0-9]+ [A-Z;].*'")).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY >= 0 && $0.frame.maxY <= height }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    /// The number a line of the G-code window starts with.
    func lineNumber(_ line: String) -> Int? {
        Int(line.trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "")
    }

    /// The layer slider's range, "1–100".
    func layerRange() -> String? {
        let slider = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Layer slider'")).firstMatch
        return slider.exists ? slider.value as? String : nil
    }

    /// The top layer shown: the upper handle dragged near `layer`, then stepped
    /// onto it with "Layer down" and "Layer up".
    func setUpperLayer(_ layer: Int) {
        let slider = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Layer slider'")).firstMatch
        func upper() -> Int? { layerRange()?.split(separator: "–").last.flatMap { Int($0) } }
        // A busy simulator tells the slider's value late: the value that stays.
        func settled() -> Int? {
            var last = upper()
            for _ in 0..<10 {
                Thread.sleep(forTimeInterval: 0.6)
                let now = upper()
                if now == last { break }
                last = now
            }
            return last
        }
        guard slider.exists, let top = upper(), top > 1 else {
            XCTFail("The layer slider shows a range")
            return
        }
        let frame = slider.frame
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let y = { (at: Int) in frame.maxY - CGFloat(at - 1) / CGFloat(top - 1) * frame.height }
        origin.withOffset(CGVector(dx: frame.midX, dy: min(y(top) + 4, frame.maxY)))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: frame.midX, dy: y(layer))))
        for _ in 0..<top {
            guard let shown = settled(), shown != layer else { break }
            app.buttons[shown > layer ? "Layer down" : "Layer up"].tap()
        }
        XCTAssertEqual(upper(), layer, "The top layer shown")
        Thread.sleep(forTimeInterval: 1)
    }

    /// The position window's first line, "X 117.266  Y 116.111  Z 20.000", while the marker shows.
    func positionText() -> String? {
        let text = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^X [-0-9.]+ +Y [-0-9.]+ +Z [-0-9.]+$'")).firstMatch
        return text.exists ? text.label : nil
    }

    /// The preview's legend: a phone's sheet pulled up from under the canvas; a wide canvas has it beside.
    func expandLegend() {
        if legendBeside {
            // A wide canvas's panel beside it, which its summary unfolds.
            if !app.buttons["G-code window"].exists, let summary = legendSummary() { touch(summary) }
            XCTAssertTrue(app.buttons["G-code window"].waitForExistence(timeout: 5), "The legend unfolds")
            return
        }
        let save = shown(.button, "Save G-code", timeout: 5)
        guard save.exists, save.frame.maxY > window.frame.height * 0.6 else { return }
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: window.frame.midX, dy: save.frame.maxY + 14))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: window.frame.midX, dy: window.frame.height * 0.15)))
        Thread.sleep(forTimeInterval: 1)
    }

    /// The legend's sheet let down again under the canvas.
    func collapseLegend() {
        if legendBeside {
            if app.buttons["G-code window"].exists, let summary = legendSummary() { touch(summary) }
            Thread.sleep(forTimeInterval: 1)
            return
        }
        let save = shown(.button, "Save G-code", timeout: 5)
        guard save.exists, save.frame.maxY < window.frame.height * 0.6 else { return }
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: window.frame.midX, dy: save.frame.maxY + 14))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: window.frame.midX, dy: window.frame.height * 0.98)))
        Thread.sleep(forTimeInterval: 1)
    }

    /// A wide canvas with the height for it has the legend in a panel at its
    /// side (PreviewScreen's legendBeside), whose summary is a button.
    var legendBeside: Bool { legendSummary() != nil }

    /// The panel's summary, the button that unfolds it: the print time and the filament.
    private func legendSummary() -> XCUIElement? {
        let summary = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Print time'")).firstMatch
        return summary.exists ? summary : nil
    }

    // MARK: The system's file picker

    /// The system's "Save as" of an export: it offers `name` (or, without
    /// `name`, whatever the export names its file, with the extension `ext`),
    /// and Save writes it into On My iPhone (or iPad), where the app then
    /// writes the file. Returns the file, once it has its content.
    @discardableResult
    func saveInPicker(_ name: String? = nil, extension ext: String? = nil, minimumSize: Int = 1, shot shotName: String? = nil) -> URL? {
        let field = app.descendants(matching: .any).matching(identifier: "DOCPicker.filenameTextField").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 60), "The system's Save as opens")
        // The field shows the name without its extension.
        let offered = field.value as? String ?? ""
        let fileName: String
        if let name {
            let stem = (name as NSString).deletingPathExtension
            XCTAssertTrue(offered == name || offered == stem, "Save as offers \(name), not \(offered)")
            fileName = name
        } else {
            fileName = offered + "." + (ext ?? "")
        }
        // An earlier run's file goes, so Save writes this one anew.
        M7Files.remove([fileName])
        if let shotName { shot(shotName) }
        let save = app.navigationBars.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10), "Save as has its Save")
        save.tap()
        // A file of that name already there is replaced.
        let replace = app.buttons["Replace"]
        if replace.waitForExistence(timeout: 2) { replace.tap() }
        guard let storage = M7Files.onThisDevice else {
            XCTFail("On My iPhone has no folder in the simulator's data")
            return nil
        }
        let file = storage.appendingPathComponent(fileName)
        let written = eventually(60) {
            guard let size = M7Files.size(file), size >= minimumSize else { return false }
            Thread.sleep(forTimeInterval: 1)
            return M7Files.size(file) == size
        }
        XCTAssertTrue(written, "\(fileName) is written into On My iPhone")
        return written ? file : nil
    }

    /// The nearest element of `type` under the text `title`, as a field stands under its label.
    func element(_ type: XCUIElement.ElementType, below title: String) -> XCUIElement? {
        guard let heading = app.staticTexts.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.last(where: { $0.exists }) else { return nil }
        let top = heading.frame.maxY
        return app.descendants(matching: type).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY >= top - 1 && $0.frame.minY < top + 60 }
            .min { $0.frame.minY < $1.frame.minY }
    }

    /// Types `text` into the field under the label `title`.
    func typeIntoField(below title: String, _ text: String) throws {
        let field = try XCTUnwrap(element(.textField, below: title), "The field under \(title)")
        field.tap()
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text, "\(title) holds what was typed")
    }

    /// The rename sheet of a project's file given `name`, taken with OK.
    func typeIntoRename(_ name: String) throws {
        XCTAssertTrue(app.staticTexts["Rename"].waitForExistence(timeout: 5) || app.navigationBars["Rename"].exists, "The rename sheet opens")
        let field = try XCTUnwrap(app.textFields.allElementsBoundByIndex.last { $0.exists }, "The name's field")
        field.tap()
        let old = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2) + name)
        app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last?.tap()
        Thread.sleep(forTimeInterval: 1)
    }

    /// The system's Save as given the file name `stem` in place of the one it
    /// offers; the picker adds the extension.
    func typeFileName(_ stem: String) {
        let field = app.descendants(matching: .any).matching(identifier: "DOCPicker.filenameTextField").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 60), "The system's Save as opens")
        // From the end of the name offered, which goes letter by letter.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (field.value as? String ?? "").count + 4) + stem)
    }

    /// The system's picker of a file to open: the file `name`, among its
    /// recent files or in On My iPhone, picked; a picker of several files is
    /// then opened with its Open.
    func openInPicker(_ name: String) {
        // The picker's entries are cells; the page under it may list the file too, as a button.
        let stem = (name as NSString).deletingPathExtension
        let cell = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", stem)).firstMatch
        if !cell.waitForExistence(timeout: 45) {
            let browse = app.buttons["Browse"].firstMatch
            if browse.exists { browse.tap() }
            let place = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'On My'")).firstMatch
            if place.waitForExistence(timeout: 10) { place.tap() }
            if !cell.waitForExistence(timeout: 5) { app.scrollPicker(to: cell) }
        }
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "The picker lists \(name)")
        shot("picker-open-\(stem)")
        // A list that has just come may let the first touch go: again while the
        // picker stays. The picker keeps the pages it is not showing (Recents
        // under Browse), whose cells are not hittable.
        let cells = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", stem))
        for _ in 0..<3 where cell.exists {
            let shown = cells.allElementsBoundByIndex.first { $0.exists && $0.isHittable } ?? cell
            shown.tap()
            let open = app.navigationBars.buttons["Open"].firstMatch
            if open.waitForExistence(timeout: 3) { open.tap() }
            eventually(4) { !cell.exists }
        }
        XCTAssertFalse(cell.exists, "The picker closes with \(name)")
    }
}

/// The files of "On My iPhone" in the simulator: the Files app's local storage,
/// a folder of the device's data, which the test runner reads and writes as the
/// app's exports land there.
enum M7Files {
    /// The folder of the local storage (group.com.apple.FileProvider.LocalStorage).
    static var onThisDevice: URL? {
        guard let data = ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] else { return nil }
        let groups = URL(fileURLWithPath: data).appendingPathComponent("Containers/Shared/AppGroup")
        let manager = FileManager.default
        for group in (try? manager.contentsOfDirectory(at: groups, includingPropertiesForKeys: nil)) ?? [] {
            let metadata = group.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard let plist = NSDictionary(contentsOf: metadata),
                  plist["MCMMetadataIdentifier"] as? String == "group.com.apple.FileProvider.LocalStorage" else { continue }
            let storage = group.appendingPathComponent("File Provider Storage")
            try? manager.createDirectory(at: storage, withIntermediateDirectories: true)
            return storage
        }
        return nil
    }

    /// The folder of the G-code the app slices into (filesDir's gcode, in Application Support/orca-app).
    static var appGcode: URL? {
        guard let data = ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] else { return nil }
        let applications = URL(fileURLWithPath: data).appendingPathComponent("Containers/Data/Application")
        for application in (try? FileManager.default.contentsOfDirectory(at: applications, includingPropertiesForKeys: nil)) ?? [] {
            let gcode = application.appendingPathComponent("Library/Application Support/orca-app/gcode")
            if FileManager.default.fileExists(atPath: gcode.path) { return gcode }
        }
        return nil
    }

    /// The size of the file, nil while there is none.
    static func size(_ file: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue
    }

    /// Removes the files of these names from On My iPhone, so Save as writes them anew.
    static func remove(_ names: [String]) {
        guard let storage = onThisDevice else { return }
        for name in names { try? FileManager.default.removeItem(at: storage.appendingPathComponent(name)) }
    }

    /// Puts a copy of `source` into On My iPhone under `name`, for the system's picker to offer.
    @discardableResult
    static func put(_ source: URL, as name: String) -> URL? {
        guard let storage = onThisDevice else { return nil }
        let target = storage.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: target)
        return (try? FileManager.default.copyItem(at: source, to: target)) != nil ? target : nil
    }

    /// Writes `data` into On My iPhone under `name`.
    @discardableResult
    static func put(_ data: Data, as name: String) -> URL? {
        guard let storage = onThisDevice else { return nil }
        let target = storage.appendingPathComponent(name)
        return (try? data.write(to: target)) != nil ? target : nil
    }
}

/// A ZIP archive read whole: a 3MF project's entries, as the test reads them back.
struct M7Zip {
    struct Entry {
        let method: Int
        let compressedSize: Int
        let size: Int
        let localOffset: Int
    }

    let names: [String]
    private let entries: [String: Entry]
    private let bytes: [UInt8]

    init(_ file: URL) throws {
        let bytes = [UInt8](try Data(contentsOf: file))
        self.bytes = bytes
        func u16(_ at: Int) -> Int { Int(bytes[at]) | Int(bytes[at + 1]) << 8 }
        func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
        func u64(_ at: Int) -> Int { u32(at) | u32(at + 4) << 32 }
        // The end of the central directory: its signature, searched from the end.
        var end = bytes.count - 22
        while end >= 0 && !(bytes[end] == 0x50 && bytes[end + 1] == 0x4B && bytes[end + 2] == 0x05 && bytes[end + 3] == 0x06) { end -= 1 }
        guard end >= 0 else { throw M7ZipError.notAnArchive }
        var count = u16(end + 10)
        var offset = u32(end + 16)
        // ZIP64's end of the central directory, through its locator before the end record.
        let locator = end - 20
        if locator >= 0 && u32(locator) == 0x0706_4B50 {
            let end64 = u64(locator + 8)
            count = u64(end64 + 32)
            offset = u64(end64 + 48)
        }
        var names: [String] = []
        var entries: [String: Entry] = [:]
        for _ in 0..<count {
            guard u32(offset) == 0x0201_4B50 else { throw M7ZipError.badDirectory }
            let method = u16(offset + 10)
            var compressed = u32(offset + 20)
            var size = u32(offset + 24)
            let nameLength = u16(offset + 28)
            let extraLength = u16(offset + 30)
            let commentLength = u16(offset + 32)
            var local = u32(offset + 42)
            let name = String(decoding: bytes[(offset + 46)..<(offset + 46 + nameLength)], as: UTF8.self)
            // ZIP64's sizes and offset, in the extra field 0x0001, for the fields that overflowed.
            var extra = offset + 46 + nameLength
            let extraEnd = extra + extraLength
            while extra + 4 <= extraEnd {
                let id = u16(extra)
                let length = u16(extra + 2)
                if id == 1 {
                    var field = extra + 4
                    if size == 0xFFFF_FFFF { size = u64(field); field += 8 }
                    if compressed == 0xFFFF_FFFF { compressed = u64(field); field += 8 }
                    if local == 0xFFFF_FFFF { local = u64(field) }
                }
                extra += 4 + length
            }
            names.append(name)
            entries[name] = Entry(method: method, compressedSize: compressed, size: size, localOffset: local)
            offset = extraEnd + commentLength
        }
        self.names = names
        self.entries = entries
    }

    /// The entry's content, inflated.
    func data(_ name: String) throws -> Data {
        guard let entry = entries[name] else { throw M7ZipError.missing(name) }
        func u16(_ at: Int) -> Int { Int(bytes[at]) | Int(bytes[at + 1]) << 8 }
        let start = entry.localOffset + 30 + u16(entry.localOffset + 26) + u16(entry.localOffset + 28)
        let stored = Data(bytes[start..<(start + entry.compressedSize)])
        switch entry.method {
        case 0:
            return stored
        case 8:
            if entry.size == 0 { return Data() }
            var output = Data(count: entry.size)
            let written = output.withUnsafeMutableBytes { target in
                stored.withUnsafeBytes { source in
                    // COMPRESSION_ZLIB is raw DEFLATE, as ZIP stores it.
                    compression_decode_buffer(
                        target.bindMemory(to: UInt8.self).baseAddress!, entry.size,
                        source.bindMemory(to: UInt8.self).baseAddress!, stored.count,
                        nil, COMPRESSION_ZLIB
                    )
                }
            }
            guard written == entry.size else { throw M7ZipError.inflate(name) }
            return output
        default:
            throw M7ZipError.method(entry.method)
        }
    }

    func text(_ name: String) throws -> String {
        String(decoding: try data(name), as: UTF8.self)
    }
}

enum M7ZipError: Error {
    case notAnArchive
    case badDirectory
    case missing(String)
    case inflate(String)
    case method(Int)
}

/// A PNG's pixels, RGBA with 8 bits each (premultiplied: a pixel at full alpha keeps its colour).
struct M7Pixels {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init?(_ png: Data) {
        guard let image = UIImage(data: png)?.cgImage else { return nil }
        width = image.width
        height = image.height
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = rgba.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.setBlendMode(.copy)
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn else { return nil }
        self.rgba = rgba
    }

    /// How many pixels match.
    func count(_ matches: (_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8) -> Bool) -> Int {
        var count = 0
        for index in stride(from: 0, to: rgba.count, by: 4) where matches(rgba[index], rgba[index + 1], rgba[index + 2], rgba[index + 3]) {
            count += 1
        }
        return count
    }
}

/// A duration as OrcaSlicer's short_time() writes it ("1h4m53s", "9m51s", "23s"), in seconds.
func m7Seconds(_ text: String) -> Int? {
    let units: [Character: Int] = ["d": 86_400, "h": 3_600, "m": 60, "s": 1]
    var total = 0
    var digits = ""
    var any = false
    for character in text.trimmingCharacters(in: .whitespaces) {
        if character.isNumber {
            digits.append(character)
        } else if let unit = units[character], let value = Int(digits) {
            total += value * unit
            digits = ""
            any = true
        } else {
            return nil
        }
    }
    return any && digits.isEmpty ? total : nil
}

extension Array {
    /// Kotlin's getOrNull().
    func m7Get(_ index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// The hexadecimal MD5 of the data, in capitals, as Orca writes a G-code's.
func m7MD5(_ data: Data) -> String {
    Insecure.MD5.hash(data: data).map { String(format: "%02X", $0) }.joined()
}

/// A metadata value of OrcaSlicer's XML configurations: `<metadata key="key" value="value"/>`.
func m7Metadata(_ xml: String, _ key: String) -> String? {
    guard let range = xml.range(of: #"key="\#(key)" value="([^"]*)""#, options: .regularExpression) else { return nil }
    let match = String(xml[range])
    return match.components(separatedBy: "value=\"").last.map { String($0.dropLast()) }
}

import UIKit
import XCTest

/// What the scenarios of the 3D view and of the objects' menus share: the app
/// launched on the Prepare page, the canvas's buttons and its View menu, the
/// switches of Preferences, the screenshots each step attaches, and the pixels
/// of the canvas, which the rendering checks compare.
class CanvasMenuScenarioCase: XCTestCase {
    /// The app the scenario launched.
    @MainActor var app: XCUIApplication { launched ?? XCUIApplication() }
    @MainActor private var launched: XCUIApplication?

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    override func tearDown() async throws {
        // The scenario ran on the main actor, and is done with.
        nonisolated(unsafe) let scenario = self
        await MainActor.run {
            XCUIDevice.shared.orientation = .portrait
            scenario.putLabelsAway()
        }
    }

    /// The scenario turned the View menu's Labels on (setViewSwitch()) and not off since.
    @MainActor private var labelsShown = false

    /// The objects' labels turned off again after a scenario that turned them
    /// on: the app keeps the View menu's Labels for its next launch, where they
    /// stand over the objects that later scenarios touch and measure by their
    /// pixels. A scenario that stopped half way may have left a menu, a sheet or
    /// a tool open, where the View menu does not open: the app is launched anew
    /// for it. Nothing here asserts, as the scenario's own result stands.
    @MainActor
    private func putLabelsAway() {
        guard labelsShown else { return }
        labelsShown = false
        if app.state == .runningForeground && labelsOff() { return }
        print("The labels are put away after a launch anew")
        launched = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.ready()
        if !labelsOff() { print("The labels stay on: the View menu did not open") }
        app.terminate()
    }

    /// The View menu's Labels of the Prepare page turned off, the menu closed
    /// again; false where the menu did not open.
    @MainActor
    private func labelsOff() -> Bool {
        // The workspace's tabs: a page over them (Preferences, a tool's dialog) has none.
        let prepare = app.buttons["Prepare"].firstMatch
        guard prepare.waitForExistence(timeout: 3), prepare.isHittable else { return false }
        if !prepare.isSelected {
            prepare.tap()
            settle()
        }
        // The Prepare page's button, the first one (viewButton()).
        let button = app.buttons.matching(identifier: "View").firstMatch
        let menu = app.buttons["Default View"]
        for _ in 0..<2 where !menu.exists {
            guard button.waitForExistence(timeout: 5) else { return false }
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = menu.waitForExistence(timeout: 4)
        }
        guard menu.exists else { return false }
        let labels = app.switches.matching(NSPredicate(format: "label == 'Labels' OR label BEGINSWITH 'Labels, '")).firstMatch
        if labels.waitForExistence(timeout: 5) && isOn(labels) {
            labels.tap()
            settle(0.5)
        }
        let off = labels.exists && !isOn(labels)
        let grabber = app.buttons["Sheet Grabber"]
        for _ in 0..<3 where menu.exists {
            if grabber.exists {
                grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: windowPoint(0.5, 0.99))
            } else {
                windowPoint(0.12, 0.92).tap()
            }
            _ = menu.waitForNonExistence(timeout: 3)
        }
        return off
    }

    // MARK: The app

    /// The app launched on the Prepare page, set up, the backup of an earlier run declined.
    @MainActor
    func launchApp(_ arguments: [String] = []) {
        // A document handed over at launch while a backup waits makes the workspace present the
        // load's progress and the restore question at once; UIKit refuses both ("while a
        // presentation is in progress") and the page presents no sheet after. The scenario starts
        // from a launch that declined the backup, its plate empty.
        if arguments.contains("-OrcinusOpen") {
            let clean = XCUIApplication()
            clean.launchArguments = ["-OrcinusTab", "prepare"]
            clean.launch()
            clean.ready()
            // Declined, the backup goes a moment later.
            settle(3)
            clean.terminate()
        }
        launched = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"] + arguments
        app.launch()
        app.ready()
    }

    /// The app on the Prepare page with an empty plate, its tools enabled.
    @MainActor
    func launchOnPrepare(_ arguments: [String] = []) {
        launchApp(arguments)
        let cube = app.buttons["Add a 20 mm test cube"]
        XCTAssertTrue(cube.waitForExistence(timeout: 30))
        // The restore question can come after ready() stopped looking, while a document opens.
        let no = app.alerts.buttons["No"]
        waitFor(90, "\"Add a 20 mm test cube\" is enabled") {
            if no.exists { no.tap() }
            return cube.isEnabled
        }
    }

    /// The window is a tablet's or a phone's on its side: the canvas lays its
    /// toolbars out as OrcaSlicer's (600 points, as the app's Wide layout).
    @MainActor
    var wide: Bool { app.windows.firstMatch.frame.width >= 600 }

    /// Adds the 20 mm test cube, which the plate selects, and waits for the
    /// plate to be sliceable and the notification to describe the cube.
    @MainActor
    func addTestCube() {
        tapCanvasButton("Add a 20 mm test cube")
        wait(until: "isEnabled == true", app.buttons["Slice plate"], 60)
        // The new cube is selected: the info notification names it.
        waitFor(30, "The new cube is selected") { self.objectNameNotices() > 0 }
        settle(2)
    }

    /// Waits until `condition` holds, looking every quarter of a second.
    @MainActor
    func waitFor(_ timeout: TimeInterval, _ message: String, _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertTrue(condition(), message)
    }

    /// A spot of the canvas over empty space in the default view, above the plate.
    @MainActor
    func emptySpot() -> XCUICoordinate {
        windowPoint(0.25, 0.3)
    }

    /// The lines "Object name: …" the info notification shows.
    @MainActor
    func objectNameNotices() -> Int {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: '")).count
    }

    /// A touch where a button over the 3D view is: XCUITest finds the view's
    /// own accessibility element over the canvas's toolbars and buttons.
    @MainActor
    func tapCanvasButton(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(label) is shown")
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// A tool of the canvas's toolbar: on a phone the row scrolls, so the tool
    /// is brought into the window first.
    @MainActor
    func tapToolbarButton(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(label) is shown")
        // The row that holds the tool, whose frame shows what of it is in sight.
        let toolbar = app.scrollViews.allElementsBoundByIndex.first { row in
            row.frame.minY <= button.frame.midY && row.frame.maxY >= button.frame.midY
        }
        if let toolbar {
            // A phone's window shows six of the row's thirty tools, and a drag brings some two more.
            for _ in 0..<14 {
                let row = toolbar.frame.insetBy(dx: 4, dy: -1)
                let tool = button.frame
                if row.contains(tool) { break }
                // The row moves the tool into sight with a margin, half the row at most, and is
                // held at the end of the drag so that it does not fling on.
                let shift = tool.maxX > row.maxX ? tool.maxX - row.maxX + 16 : tool.minX - row.minX - 16
                let limit = row.width / 2 - 8
                let start = toolbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                start.press(
                    forDuration: 0.05,
                    thenDragTo: start.withOffset(CGVector(dx: -max(min(shift, limit), -limit), dy: 0)),
                    withVelocity: .slow,
                    thenHoldForDuration: 0.4
                )
            }
        }
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// An item of the menu that is open: iOS's menus list their items as buttons.
    @MainActor
    func menuItem(_ label: String) -> XCUIElement {
        let item = app.collectionViews.buttons[label].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "The menu offers \(label)")
        return item
    }

    /// The labels of the items of the menu that is open, in their order.
    @MainActor
    func menuItems() -> [String] {
        // One snapshot of the menu: a submenu that opens replaces the items while they are read.
        settle(0.5)
        guard let menu = try? app.collectionViews.firstMatch.snapshot() else { return [] }
        var labels: [String] = []
        func collect(_ element: XCUIElementSnapshot) {
            if element.elementType == .button { labels.append(element.label) }
            element.children.forEach(collect)
        }
        collect(menu)
        return labels
    }

    /// Closes the menu that is open with a touch beside it.
    @MainActor
    func dismissMenu() {
        windowPoint(0.95, 0.97).tap()
        _ = app.collectionViews.firstMatch.waitForNonExistence(timeout: 3)
    }

    /// The plate arranged: the toolbar's Arrange opens its options
    /// (GLCanvas3D::_render_arrange_menu()), whose Arrange arranges; the
    /// toolbar's button closes them again.
    @MainActor
    func arrangePlate() {
        tapToolbarButton("Arrange all objects")
        let arrange = app.buttons["Arrange"].firstMatch
        XCTAssertTrue(arrange.waitForExistence(timeout: 5), "The arrange options open")
        arrange.tap()
        settle(4)
        if app.buttons["Arrange"].firstMatch.exists { tapToolbarButton("Arrange all objects") }
        _ = app.buttons["Arrange"].firstMatch.waitForNonExistence(timeout: 3)
        settle()
    }

    /// The menu of the plate's empty space: a finger held on the canvas beside the plate.
    @MainActor
    func openEmptySpaceMenu() {
        emptySpot().press(forDuration: 1.2)
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5), "A finger held on empty space opens its menu")
    }

    /// The current plate printed object by object: a second plate shows the
    /// plates' strip, whose first plate's settings (PlateSettingsDialog) take
    /// "By Object"; the first plate stays the current one.
    @MainActor
    func printPlateByObject() {
        tapToolbarButton("Add plate")
        let first = app.buttons["01"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10), "Two plates show the plates' strip")
        first.press(forDuration: 1.2)
        menuItem("Customize current plate").tap()
        let sequence = app.buttons["Same as Global Print Sequence"].firstMatch
        XCTAssertTrue(sequence.waitForExistence(timeout: 5), "The plate's settings open")
        sequence.tap()
        app.buttons["By Object"].firstMatch.tap()
        app.buttons["OK"].firstMatch.tap()
        _ = sequence.waitForNonExistence(timeout: 5)
        settle()
    }

    /// The 3D view of the Prepare page.
    @MainActor
    var canvas: XCUIElement {
        app.otherElements.matching(NSPredicate(format: "label BEGINSWITH '3D view of the plate'")).firstMatch
    }

    /// A point of the window, by its fractions.
    @MainActor
    func windowPoint(_ dx: CGFloat, _ dy: CGFloat) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy))
    }

    /// A point of the window, in points.
    @MainActor
    func windowPoint(_ point: CGPoint) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y))
    }

    /// The canvas draws for a moment after a change: a camera's turn of the
    /// navigator takes 40 frames, a new mesh a frame or two.
    @MainActor
    func settle(_ seconds: TimeInterval = 1.5) {
        Thread.sleep(forTimeInterval: seconds)
    }

    @MainActor
    func wait(until predicate: String, _ element: XCUIElement, _ timeout: TimeInterval, _ message: String = "") {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, message.isEmpty ? "\(element) did not become \(predicate)" : message)
    }

    /// Attaches a screenshot of the step, kept with the result.
    @MainActor
    func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.drawnScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: The View menu

    /// The View menu's button of the page shown. While the preview shows, the
    /// Prepare page's buttons stay among the elements, before the preview's.
    @MainActor
    func viewButton() -> XCUIElement {
        let buttons = app.buttons.matching(identifier: "View")
        if app.buttons["Preview"].isSelected && buttons.count > 1 {
            return buttons.element(boundBy: buttons.count - 1)
        }
        return buttons.firstMatch
    }

    /// Opens the canvas's View menu: a sheet on a phone, a popover by its button in a wide window.
    @MainActor
    func openViewMenu() {
        let button = viewButton()
        XCTAssertTrue(button.waitForExistence(timeout: 10), "The View menu's button is shown")
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        // A touch while a model just opened settles can go unheard: once more.
        if !app.buttons["Default View"].waitForExistence(timeout: 4) {
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.buttons["Default View"].waitForExistence(timeout: 5), "The View menu opens")
    }

    /// Closes the View menu without choosing anything: the sheet dragged down
    /// by its grabber, the popover touched beside.
    @MainActor
    func closeViewMenu() {
        let grabber = app.buttons["Sheet Grabber"]
        for _ in 0..<3 where app.buttons["Default View"].exists {
            if grabber.exists {
                grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: windowPoint(0.5, 0.99))
            } else {
                windowPoint(0.12, 0.92).tap()
            }
            _ = app.buttons["Default View"].waitForNonExistence(timeout: 3)
        }
        XCTAssertFalse(app.buttons["Default View"].exists, "The View menu closes")
    }

    /// A switch of the View menu, which is open.
    @MainActor
    func viewSwitch(_ label: String) -> XCUIElement {
        // A row with a detail has it in its label after a comma.
        let row = app.switches.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", label, label + ", ")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The View menu has \(label)")
        return row
    }

    /// Whether a switch is on.
    @MainActor
    func isOn(_ toggle: XCUIElement) -> Bool {
        (toggle.value as? String) == "1"
    }

    /// Turns a switch of the open View menu on or off.
    @MainActor
    func setViewSwitch(_ label: String, _ on: Bool) {
        let row = viewSwitch(label)
        // The tear-down puts the labels away again (putLabelsAway()).
        if label == "Labels" && on { labelsShown = true }
        if isOn(row) != on {
            row.tap()
            wait(until: "value == '\(on ? 1 : 0)'", row, 5, "\(label) turns \(on ? "on" : "off")")
        }
        if label == "Labels" && !on { labelsShown = false }
    }

    /// Opens the View menu, sets its switches, and closes it.
    @MainActor
    func setViewSwitches(_ switches: KeyValuePairs<String, Bool>) {
        openViewMenu()
        for (label, on) in switches { setViewSwitch(label, on) }
        closeViewMenu()
    }

    /// A camera view of the View menu, which closes it.
    @MainActor
    func selectView(_ label: String) {
        openViewMenu()
        app.buttons[label].firstMatch.tap()
        _ = app.buttons["Default View"].waitForNonExistence(timeout: 3)
        settle()
    }

    /// The canvas's View menu as the scenarios start from: the perspective
    /// camera, no auto perspective, the navigator and the zoom button, the
    /// axes and the gridlines, and nothing else.
    @MainActor
    func resetViewMenu() {
        openViewMenu()
        app.buttons["Use Perspective View"].tap()
        for (label, on) in [
            ("Auto Perspective", false), ("3D Navigator", true), ("Zoom button", true), ("Overhangs", false),
            ("Outline", false), ("Realistic View", false), ("Axes", true), ("Gridlines", true), ("Labels", false),
        ] {
            setViewSwitch(label, on)
        }
        closeViewMenu()
    }

    // MARK: Preferences

    /// Opens Preferences on its page `page` (⌘P, as the keyboard shortcut opens it).
    @MainActor
    func openPreferences(_ page: String) {
        // The simulator attaches its hardware keyboard with the first key typed, and loses the modifiers held with it.
        app.typeKey(UITestRun.idleKey, modifierFlags: [])
        app.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["Preferences"].waitForExistence(timeout: 5), "⌘P opens Preferences")
        app.buttons[page].firstMatch.tap()
    }

    @MainActor
    func closePreferences() {
        app.navigationBars["Preferences"].buttons.firstMatch.tap()
        _ = app.navigationBars["Preferences"].waitForNonExistence(timeout: 5)
        settle()
    }

    /// The switch of a Preferences item: the switch in the row of its title.
    @MainActor
    func preferenceSwitch(_ title: String) -> XCUIElement? {
        let label = app.buttons[title].firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5), "Preferences show \(title)")
        let row = label.frame
        let toggle = app.switches.allElementsBoundByIndex.first { $0.frame.minY <= row.midY && $0.frame.maxY >= row.midY }
        XCTAssertNotNil(toggle, "\(title) has a switch")
        return toggle
    }

    @MainActor
    func setPreference(_ title: String, _ on: Bool) {
        guard let toggle = preferenceSwitch(title) else { return }
        if isOn(toggle) != on {
            toggle.tap()
            wait(until: "value == '\(on ? 1 : 0)'", toggle, 5, "\(title) turns \(on ? "on" : "off")")
        }
    }

    /// The combo box of a Preferences item, in the row of its title, set to `choice`.
    @MainActor
    func setPreferenceChoice(_ title: String, _ choice: String) {
        let label = app.buttons[title].firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5), "Preferences show \(title)")
        let row = label.frame
        let combo = app.buttons.allElementsBoundByIndex.first { $0.frame.minY <= row.midY && $0.frame.maxY >= row.midY && $0.frame.minX >= row.maxX - 4 }
        guard let combo else { return XCTFail("\(title) has a combo box") }
        if combo.label.hasPrefix(choice) { return }
        combo.tap()
        let item = app.buttons.matching(NSPredicate(format: "label == %@", choice)).allElementsBoundByIndex.last { $0.exists && $0.isHittable }
        guard let item else { return XCTFail("\(title) offers \(choice)") }
        item.tap()
        settle(0.5)
        XCTAssertTrue(combo.label.hasPrefix(choice), "\(title) is \(choice): \(combo.label)")
    }

    // MARK: The canvas's pixels

    /// The screen as it is now, read by window points.
    @MainActor
    func pixels() -> CanvasPixels {
        CanvasPixels(XCUIScreen.main.drawnScreenshot(), pointWidth: app.windows.firstMatch.frame.width)
    }

    /// The part of the canvas the rendering checks compare: under the toolbar
    /// and the navigator's corner, over the controls at the bottom.
    @MainActor
    func comparedRegion() -> CGRect {
        let frame = app.windows.firstMatch.frame
        let top = app.buttons["Fit camera to scene or selected object."].firstMatch
        let minY = top.exists ? top.frame.maxY + 8 : frame.height * 0.3
        return CGRect(x: frame.width * 0.04, y: minY, width: frame.width * 0.92, height: frame.height * 0.72 - minY)
    }

    /// Where the 3D navigator stands: over the canvas's first button on a phone,
    /// "Section view", beside it in a wide window (NavigatorStack).
    @MainActor
    func navigatorSquare() -> CGRect {
        let section = app.buttons["Section view"].firstMatch
        let button = (section.exists ? section : app.buttons["View"].firstMatch).frame
        let size: CGFloat = 104
        return wide
            ? CGRect(x: button.maxX + 8, y: button.minY, width: size, height: size)
            : CGRect(x: button.midX - size / 2, y: button.minY - 8 - size, width: size, height: size)
    }

    /// The navigator's square, the cube in its middle seen from the default
    /// view: the top face over the middle, the front face under it.
    @MainActor
    func navigatorPoint(_ fx: CGFloat, _ fy: CGFloat) -> XCUICoordinate {
        let square = navigatorSquare()
        return windowPoint(CGPoint(x: square.minX + square.width * fx, y: square.minY + square.height * fy))
    }
}

/// A screenshot's pixels, by window point.
struct CanvasPixels {
    let width: Int
    let height: Int
    /// Pixels per point.
    let scale: CGFloat
    private let bytes: [UInt8]

    init(_ screenshot: XCUIScreenshot, pointWidth: CGFloat) {
        let image = screenshot.image.cgImage!
        let w = image.width
        let h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        width = w
        height = h
        scale = CGFloat(w) / pointWidth
        bytes = pixels
    }

    /// The colour of a pixel, 0–255 a component.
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
    func differing(from other: CanvasPixels, in rect: CGRect, threshold: Double = 24) -> Double {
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

    /// The pixels of `rect` darker than `other`'s by more than `threshold`: their part of all, and
    /// the window point at their middle.
    func darkened(from other: CanvasPixels, in rect: CGRect, threshold: Double = 15) -> (share: Double, centre: CGPoint) {
        var count = 0.0
        var darker = 0.0
        var sumX = 0.0
        var sumY = 0.0
        let x0 = Int(rect.minX * scale), x1 = Int(rect.maxX * scale)
        let y0 = Int(rect.minY * scale), y1 = Int(rect.maxY * scale)
        for y in stride(from: y0, to: y1, by: 2) {
            for x in stride(from: x0, to: x1, by: 2) {
                count += 1
                if pixel(x, y).brightness < other.pixel(x, y).brightness - threshold {
                    darker += 1
                    sumX += Double(x)
                    sumY += Double(y)
                }
            }
        }
        if darker == 0 { return (0, .zero) }
        return (darker / count, CGPoint(x: sumX / darker / scale, y: sumY / darker / scale))
    }

    /// The window rectangle around the pixels of `rect` that satisfy `test`; nil for none.
    func bounds(in rect: CGRect, where test: (CanvasColor) -> Bool) -> CGRect? {
        var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
        let x0 = Int(rect.minX * scale), x1 = Int(rect.maxX * scale)
        let y0 = Int(rect.minY * scale), y1 = Int(rect.maxY * scale)
        for y in stride(from: y0, to: y1, by: 2) {
            for x in stride(from: x0, to: x1, by: 2) where test(pixel(x, y)) {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        if minX == Int.max { return nil }
        return CGRect(x: CGFloat(minX) / scale, y: CGFloat(minY) / scale, width: CGFloat(maxX - minX) / scale, height: CGFloat(maxY - minY) / scale)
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

/// A colour, 0–255 a component.
struct CanvasColor: CustomStringConvertible {
    var r: Double
    var g: Double
    var b: Double

    /// The largest difference of a component.
    func distance(to other: CanvasColor) -> Double {
        max(abs(r - other.r), abs(g - other.g), abs(b - other.b))
    }

    var brightness: Double { (r + g + b) / 3 }

    var description: String { String(format: "(%.0f, %.0f, %.0f)", r, g, b) }
}

/// The 3D view of the Prepare page and its View menu (status table rows 81–88
/// and 92): the camera's views and projection, the axes and the gridlines, the
/// 3D navigator, overhangs and the outline, the objects' labels, the realistic
/// view with Phong shading, shadows, SSAO and smooth normals, and the
/// clearances of a plate printed object by object. Each step attaches a
/// screenshot; the rendering is judged from them and from the pixels of the
/// canvas, which the simulator's software renderer draws.
final class CanvasScenarios: CanvasMenuScenarioCase {
    /// Row 81. The View menu: Orca's views of the camera (add_common_view_menu_items()),
    /// the perspective and orthographic camera, kept in OrcaSlicer.conf, Auto
    /// Perspective, the zoom button framing the selection and the plate, the
    /// axes and the gridlines.
    @MainActor
    func testViewMenuViewsProjectionAxesAndGridlines() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()

        // The menu's items in Orca's order: the views, the projection, then the canvas menu's items.
        openViewMenu()
        let views = ["Default View", "Top", "Bottom", "Front", "Rear", "Left", "Right"]
        for view in views { XCTAssertTrue(app.buttons[view].exists, "The View menu offers \(view)") }
        let rows = ["Use Perspective View", "Use Orthogonal View"].map { app.buttons[$0].frame.minY } +
            ["Auto Perspective", "3D Navigator", "Zoom button", "Overhangs", "Outline", "Realistic View", "Axes", "Gridlines", "Labels"]
            .map { viewSwitch($0).frame.minY }
        XCTAssertEqual(rows, rows.sorted(), "The items stand in Orca's order")
        XCTAssertTrue(app.buttons["Use Perspective View"].isSelected)
        snapshot("81-1-view-menu")
        closeViewMenu()

        // Each view turns the camera, and the navigator with it: the cube seen
        // from the front and from the rear differs little but for the axes.
        let region = comparedRegion()
        let square = navigatorSquare()
        var previous = pixels()
        for view in ["Top", "Bottom", "Front", "Rear", "Left", "Right", "Default View"] {
            selectView(view)
            snapshot("81-2-view-\(view)")
            let now = pixels()
            XCTAssertGreaterThan(now.differing(from: previous, in: region), 0.0005, "\(view) turns the camera")
            XCTAssertGreaterThan(now.differing(from: previous, in: square), 0.02, "\(view) turns the navigator")
            previous = now
        }

        // The orthographic camera, which OrcaSlicer.conf keeps: it is there after a relaunch.
        openViewMenu()
        app.buttons["Use Orthogonal View"].tap()
        XCTAssertTrue(app.buttons["Use Orthogonal View"].isSelected)
        closeViewMenu()
        settle()
        snapshot("81-3-orthogonal")
        XCTAssertGreaterThan(pixels().differing(from: previous, in: region), 0.01, "The orthographic camera draws the plate differently")
        app.terminate()
        launchOnPrepare()
        openViewMenu()
        XCTAssertTrue(app.buttons["Use Orthogonal View"].isSelected, "The projection is kept in OrcaSlicer.conf")
        app.buttons["Use Perspective View"].tap()
        XCTAssertTrue(app.buttons["Use Perspective View"].isSelected)

        // Auto Perspective: a side view is orthographic, the others in perspective (Camera::auto_type()),
        // and the type is written as Camera::set_type() writes it.
        setViewSwitch("Auto Perspective", true)
        closeViewMenu()
        addTestCube()
        selectView("Left")
        snapshot("81-4-auto-perspective-left")
        openViewMenu()
        XCTAssertTrue(app.buttons["Use Orthogonal View"].isSelected, "Auto Perspective: the side view is orthographic")
        app.buttons["Default View"].tap()
        settle()
        openViewMenu()
        XCTAssertTrue(app.buttons["Use Perspective View"].isSelected, "Auto Perspective: the default view is in perspective")
        setViewSwitch("Auto Perspective", false)
        closeViewMenu()

        // The zoom button: select_view("plate") and zoom_to_selection() of the selected cube,
        // then, with nothing selected, zoom_to_bed(), as Default View frames the plate.
        selectView("Default View")
        let plate = pixels()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        snapshot("81-5-zoom-to-cube")
        let zoomed = pixels()
        XCTAssertGreaterThan(zoomed.differing(from: plate, in: region), 0.05, "The zoom button frames the selected cube")
        // The cube fills the middle of the view.
        let middle = CGPoint(x: canvas.frame.midX, y: canvas.frame.midY)
        XCTAssertGreaterThan(zoomed.color(at: middle).distance(to: plate.color(at: CGPoint(x: middle.x, y: region.minY + 4))), 30)
        // A touch on empty space selects nothing: the notification goes.
        selectView("Default View")
        emptySpot().tap()
        XCTAssertTrue(app.staticTexts["Object name: Test cube 20 mm"].waitForNonExistence(timeout: 5), "Nothing is selected")
        let unselected = pixels()
        selectView("Top")
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        snapshot("81-6-zoom-to-plate")
        XCTAssertLessThan(pixels().differing(from: unselected, in: region), 0.02, "The zoom button frames the plate as Default View does")

        // "Zoom button" hides the button and shows it again.
        setViewSwitches(["Zoom button": false])
        XCTAssertFalse(app.buttons["Fit camera to scene or selected object."].exists, "The zoom button is hidden")
        snapshot("81-7-no-zoom-button")
        setViewSwitches(["Zoom button": true])
        XCTAssertTrue(app.buttons["Fit camera to scene or selected object."].waitForExistence(timeout: 3), "The zoom button is shown")

        // The axes from the origin of the plate, and the gridlines, each turned off and on.
        let withBoth = pixels()
        setViewSwitches(["Axes": false])
        settle()
        snapshot("81-8-no-axes")
        let withoutAxes = pixels().differing(from: withBoth, in: region, threshold: 40)
        XCTAssertGreaterThan(withoutAxes, 0.0002, "The axes go")
        XCTAssertLessThan(withoutAxes, 0.02, "The axes alone go")
        setViewSwitches(["Axes": true, "Gridlines": false])
        settle()
        snapshot("81-9-no-gridlines")
        XCTAssertGreaterThan(pixels().differing(from: withBoth, in: region), 0.01, "The gridlines go")
        setViewSwitches(["Gridlines": true])
        settle()
        XCTAssertLessThan(pixels().differing(from: withBoth, in: region), 0.01, "The axes and the gridlines are back")
    }

    /// Row 82. The 3D navigator (ImGuizmo::ViewManipulate()): a touch on its
    /// top or front face gives Orca's Top or Front view, a drag of the cube
    /// turns the camera, the cube follows the camera as a finger turns the
    /// view, and a touch in its square beside the cube goes to the view. It
    /// stays after a page over the workspace has closed.
    @MainActor
    func testNavigatorTurnsTheCameraAndFollowsIt() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        selectView("Default View")
        let region = comparedRegion()
        let square = navigatorSquare()
        let start = pixels()
        snapshot("82-1-navigator")
        // The cube is drawn in its square: the faces differ from the canvas around them.
        XCTAssertGreaterThan(start.color(at: CGPoint(x: square.midX, y: square.minY + square.height * 0.35))
            .distance(to: start.color(at: CGPoint(x: square.minX + 4, y: square.minY + 4))), 12, "The navigator's cube is drawn")

        // The top face: Orca's Top view, as the View menu's.
        navigatorPoint(0.5, 0.33).tap()
        settle(3)
        snapshot("82-2-navigator-top")
        let top = pixels()
        XCTAssertTrue(app.staticTexts["Object name: Test cube 20 mm"].exists, "A touch on the cube is the navigator's: the selection stays")
        selectView("Default View")
        selectView("Top")
        XCTAssertLessThan(pixels().differing(from: top, in: region), 0.02, "The navigator's top face gives the Top view")
        snapshot("82-3-menu-top")

        // The front face from the default view: the Front view.
        selectView("Default View")
        navigatorPoint(0.5, 0.68).tap()
        settle(3)
        snapshot("82-4-navigator-front")
        let front = pixels()
        selectView("Default View")
        selectView("Front")
        XCTAssertLessThan(pixels().differing(from: front, in: region), 0.02, "The navigator's front face gives the Front view")

        // A drag of the cube turns the camera.
        selectView("Default View")
        let before = pixels()
        navigatorPoint(0.5, 0.5).press(forDuration: 0.1, thenDragTo: navigatorPoint(1.1, 0.5))
        settle()
        snapshot("82-5-navigator-dragged")
        let dragged = pixels()
        XCTAssertGreaterThan(dragged.differing(from: before, in: region), 0.01, "A drag of the cube turns the camera")

        // A finger turning the view turns the cube with the camera.
        selectView("Default View")
        let cube = pixels()
        windowPoint(0.3, 0.75).press(forDuration: 0.1, thenDragTo: windowPoint(0.55, 0.75))
        settle()
        snapshot("82-6-view-turned")
        XCTAssertGreaterThan(pixels().differing(from: cube, in: square), 0.02, "The cube follows the camera")

        // A touch in the square beside the cube goes to the view: on empty space, it selects nothing.
        selectView("Default View")
        XCTAssertTrue(app.staticTexts["Object name: Test cube 20 mm"].exists)
        navigatorPoint(0.06, 0.06).tap()
        XCTAssertTrue(app.staticTexts["Object name: Test cube 20 mm"].waitForNonExistence(timeout: 5), "A touch beside the cube is the view's")

        // A page over the workspace and back: the navigator is still drawn.
        openPreferences("Graphics")
        closePreferences()
        snapshot("82-7-after-a-page")
        let after = pixels()
        XCTAssertLessThan(after.differing(from: start, in: square), 0.05, "The navigator is drawn after a page closed")
    }

    /// Row 83. "Overhangs" (show_overhang): gouraud's slope tints the face
    /// lying on the plate light blue. "Outline" (show_outline) edges the
    /// selected cube's silhouette. The preview offers neither, and shows
    /// Overhangs off (Plater::priv::is_view3D_overhang_shown()).
    @MainActor
    func testOverhangsAndOutline() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        // The cube from below, the face on the plate filling the middle of the view.
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        selectView("Bottom")
        let face = CGRect(x: canvas.frame.midX - 12, y: canvas.frame.midY - 12, width: 24, height: 24)
        let plain = pixels().mean(in: face)
        snapshot("83-1-from-below")
        setViewSwitches(["Overhangs": true])
        settle()
        snapshot("83-2-overhangs")
        // gouraud.fs's LightBlue, vec3(0.73, 1.0, 1.0), lit.
        let tinted = pixels().mean(in: face)
        XCTAssertGreaterThan(tinted.g - tinted.r, 30, "The face on the plate is Orca's light blue: \(tinted)")
        XCTAssertLessThan(abs(tinted.g - tinted.b), 10, "The face on the plate is Orca's light blue: \(tinted)")
        XCTAssertGreaterThan(tinted.distance(to: plain), 20, "Overhangs tints the face: \(plain) → \(tinted)")

        // The outline of the selected cube.
        selectView("Default View")
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        let region = comparedRegion()
        let before = pixels()
        setViewSwitches(["Outline": true])
        settle()
        snapshot("83-3-outline")
        let outlined = pixels().differing(from: before, in: region, threshold: 12)
        XCTAssertGreaterThan(outlined, 0.0005, "The outline edges the selected cube")
        // The cube itself stays (Android bug 23, fixed on iOS).
        XCTAssertLessThan(outlined, 0.05, "The outline alone changes")

        // The preview's View menu: neither can be switched, Overhangs shows off.
        app.buttons["Preview"].tap()
        wait(until: "isSelected == true", app.buttons["Preview"], 5)
        settle()
        openViewMenu()
        let overhangs = viewSwitch("Overhangs")
        XCTAssertFalse(overhangs.isEnabled, "The preview offers no overhangs")
        XCTAssertFalse(isOn(overhangs), "The preview shows no overhangs")
        XCTAssertFalse(viewSwitch("Outline").isEnabled, "The preview offers no outline")
        snapshot("83-4-preview-menu")
        closeViewMenu()
        app.buttons["Prepare"].tap()
        setViewSwitches(["Overhangs": false, "Outline": false])
    }

    /// Row 84. "Labels" (show_labels, GLCanvas3D::Labels::render()): the name
    /// of each copy at the middle of its box, numbered while the object has
    /// several copies, none while a tool is open; the menu of empty space's
    /// Show Labels is the same switch, the preview has none, and a plate
    /// printed object by object adds each copy's "Sequence#".
    @MainActor
    func testLabelsNameTheCopies() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        selectView("Default View")
        let region = comparedRegion()
        let unlabelled = pixels()
        setViewSwitches(["Labels": true])
        let label = app.staticTexts["Test cube 20 mm"].firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5), "The cube is labelled")
        settle()
        snapshot("84-1-label")
        // The label stands over the cube, whose colour the label covers.
        let labelled = pixels()
        let covered = labelled.differing(from: unlabelled, in: label.frame)
        XCTAssertGreaterThan(covered, 0.3, "The label is drawn where its text is")
        let cube = unlabelled.bounds(in: label.frame.insetBy(dx: -40, dy: -40)) { $0.g > $0.r + 40 && $0.b > $0.r + 25 }
        XCTAssertNotNil(cube, "The cube is around the label")
        if let cube {
            XCTAssertTrue(cube.insetBy(dx: -8, dy: -8).contains(CGPoint(x: label.frame.midX, y: label.frame.midY)), "The label is at the cube's middle")
        }
        XCTAssertLessThan(labelled.differing(from: unlabelled, in: region), 0.05, "The labels do not change the scene")

        // The copies of an object are numbered.
        tapToolbarButton("Add instance")
        XCTAssertTrue(app.staticTexts["Test cube 20 mm (1)"].waitForExistence(timeout: 10), "The copies are numbered")
        XCTAssertTrue(app.staticTexts["Test cube 20 mm (2)"].exists, "The copies are numbered")
        settle()
        snapshot("84-2-copies")

        // A tool open hides them (GLGizmosManager::is_running()).
        tapToolbarButton("Move")
        XCTAssertTrue(app.staticTexts["Test cube 20 mm (1)"].waitForNonExistence(timeout: 5), "No labels while a tool is open")
        snapshot("84-3-tool-open")
        tapToolbarButton("Move")
        XCTAssertTrue(app.staticTexts["Test cube 20 mm (1)"].waitForExistence(timeout: 5), "The labels come back as the tool closes")

        // Show Labels of the menu of empty space, checked, hides them: it is the View menu's Labels.
        openEmptySpaceMenu()
        snapshot("84-4-empty-space-menu")
        menuItem("Show Labels").tap()
        XCTAssertTrue(app.staticTexts["Test cube 20 mm (1)"].waitForNonExistence(timeout: 5), "Show Labels hides the labels")
        openViewMenu()
        XCTAssertFalse(isOn(viewSwitch("Labels")), "Show Labels is the View menu's Labels")
        setViewSwitch("Labels", true)
        closeViewMenu()

        // A plate printed object by object: each copy's place in the order (Print::validate()).
        printPlateByObject()
        XCTAssertTrue(app.staticTexts["Sequence#: 1"].waitForExistence(timeout: 30), "The copies show their order")
        XCTAssertTrue(app.staticTexts["Sequence#: 2"].exists, "The copies show their order")
        settle()
        snapshot("84-5-sequence")

        // The preview: Labels off and disabled (Plater::priv::are_view3D_labels_shown()).
        app.buttons["Preview"].tap()
        wait(until: "isSelected == true", app.buttons["Preview"], 5)
        settle()
        openViewMenu()
        XCTAssertFalse(viewSwitch("Labels").isEnabled, "The preview offers no labels")
        XCTAssertFalse(isOn(viewSwitch("Labels")), "The preview shows no labels")
        closeViewMenu()
        app.buttons["Prepare"].tap()
        setViewSwitches(["Labels": false])
    }

    /// Row 85. "Realistic View" (opengl_realistic_mode) draws the objects with
    /// Orca's phong shader while "Phong shading" is on, with gouraud otherwise
    /// (GLCanvas3D::_render_objects()). Support Painting turns it off while it
    /// is open, and it is on again after (GLGizmosManager::open_gizmo()).
    @MainActor
    func testRealisticViewDrawsWithPhong() throws {
        launchOnPrepare()
        resetViewMenu()
        setRealisticPreferences(phong: true)
        addTestCube()
        tapCanvasButton("Fit camera to scene or selected object.")
        settle()
        let faces = cubeFaces()
        let gouraud = pixels()
        setViewSwitches(["Realistic View": true])
        settle()
        snapshot("85-1-phong")
        let phong = pixels()
        let shaded = faces.map { phong.mean(in: $0).distance(to: gouraud.mean(in: $0)) }.max() ?? 0
        XCTAssertGreaterThan(shaded, 6, "Phong draws the faces in other colours")

        // "Phong shading" off: the realistic view draws with gouraud.
        setRealisticPreferences(phong: false)
        snapshot("85-2-realistic-gouraud")
        let realisticGouraud = pixels()
        let plain = faces.map { realisticGouraud.mean(in: $0).distance(to: gouraud.mean(in: $0)) }.max() ?? 0
        XCTAssertLessThan(plain, 3, "Without Phong shading the realistic view draws with gouraud")
        setRealisticPreferences(phong: true)

        // Support Painting on one cube: the other cube is drawn as without the realistic view.
        // A cube added stands where the first is: the plate is arranged.
        addTestCube()
        arrangePlate()
        selectView("Default View")
        let region = comparedRegion()
        let realistic = pixels()
        setViewSwitches(["Realistic View": false])
        let notRealistic = pixels()
        // Two small cubes in the default view: their faces are the pixels that change.
        let phongShare = realistic.differing(from: notRealistic, in: region, threshold: 6)
        XCTAssertGreaterThan(phongShare, 0.0008, "Phong draws both cubes otherwise")
        tapToolbarButton("Support Painting")
        settle()
        let paintingPlain = pixels()
        tapToolbarButton("Support Painting")
        settle()
        setViewSwitches(["Realistic View": true])
        tapToolbarButton("Support Painting")
        settle()
        snapshot("85-3-painting")
        let paintingRealistic = pixels()
        XCTAssertLessThan(paintingRealistic.differing(from: paintingPlain, in: region, threshold: 6), phongShare / 4, "Support Painting turns the realistic view off")
        tapToolbarButton("Support Painting")
        settle()
        snapshot("85-4-after-painting")
        XCTAssertLessThan(pixels().differing(from: realistic, in: region, threshold: 6), phongShare / 4, "The realistic view is on again after the tool")
        setViewSwitches(["Realistic View": false])
    }

    /// Row 86. "Shadows" (opengl_phong_basic_plate_shadows): the realistic view
    /// casts each printable part's shadow on the current plate
    /// (GLCanvas3D::_render_cast_shadows_on_plate()), along a light from the
    /// camera's upper left, so it falls to the right of the cube; through the
    /// offscreen frame of SSAO too.
    @MainActor
    func testRealisticViewCastsShadowsOnThePlate() throws {
        launchOnPrepare()
        resetViewMenu()
        setRealisticPreferences(phong: true)
        addTestCube()
        selectView("Default View")
        let cube = cubeCentre()
        setViewSwitches(["Realistic View": true])
        emptySpot().tap()
        XCTAssertTrue(app.staticTexts["Object name: Test cube 20 mm"].waitForNonExistence(timeout: 5), "Nothing is selected")
        let region = comparedRegion()
        let without = pixels()
        setRealisticPreferences(phong: true, shadows: true)
        snapshot("86-1-shadow")
        let shadow = pixels().darkened(from: without, in: region)
        XCTAssertGreaterThan(shadow.share, 0.0004, "A shadow darkens the plate")
        XCTAssertGreaterThan(shadow.centre.x, cube.x, "The shadow falls to the right of the cube")
        // SSAO draws the frame off screen: the shadow is still there. The occlusion
        // darkens the plate around the cube too, so it is in both frames compared.
        setRealisticPreferences(phong: true, ssao: true)
        let withoutOffscreen = pixels()
        setRealisticPreferences(phong: true, ssao: true, shadows: true)
        snapshot("86-2-shadow-with-ssao")
        let shadowOffscreen = pixels().darkened(from: withoutOffscreen, in: region)
        XCTAssertGreaterThan(shadowOffscreen.share, 0.0004, "The shadow is drawn through the offscreen frame")
        XCTAssertGreaterThan(shadowOffscreen.centre.x, cube.x, "The shadow falls to the right of the cube")
        setRealisticPreferences(phong: true)
        setViewSwitches(["Realistic View": false])
    }

    /// Row 87. "SSAO ambient occlusion" (opengl_phong_ssao): with the realistic
    /// view the frame is drawn off screen, its colour and depth resolved for
    /// Orca's ssao pass (GLCanvas3D::_render_ssao_pass()), and shown: the scene
    /// and the selection are where they were, on both pages.
    @MainActor
    func testRealisticViewWithSsao() throws {
        launchOnPrepare()
        resetViewMenu()
        setRealisticPreferences(phong: true)
        addTestCube()
        setViewSwitches(["Realistic View": true])
        selectView("Default View")
        let region = comparedRegion()
        let plain = pixels()
        setRealisticPreferences(phong: true, ssao: true)
        snapshot("87-1-ssao")
        let ssao = pixels()
        XCTAssertLessThan(ssao.differing(from: plain, in: region), 0.1, "The frame with SSAO draws the same scene")
        XCTAssertGreaterThan(ssao.mean(in: region).brightness, 60, "The frame with SSAO is drawn")
        XCTAssertTrue(app.staticTexts["Object name: Test cube 20 mm"].exists, "The cube stays selected")
        let selection = canvas.frame
        XCTAssertLessThan(ssao.differing(from: plain, in: selection.insetBy(dx: selection.width * 0.3, dy: selection.height * 0.3)), 0.1)

        // The preview draws its frame the same way.
        app.buttons["Preview"].tap()
        wait(until: "isSelected == true", app.buttons["Preview"], 5)
        settle(3)
        snapshot("87-2-ssao-preview")
        XCTAssertGreaterThan(pixels().mean(in: region).brightness, 60, "The preview's frame with SSAO is drawn")
        app.buttons["Prepare"].tap()
        setRealisticPreferences(phong: true)
        setViewSwitches(["Realistic View": false])
    }

    /// Row 88. "Smooth normals" (opengl_phong_smooth_normals): the realistic
    /// view gives each corner igl::per_corner_normals() of 5°; the cube's
    /// faces meet at 90°, so it is drawn as before.
    @MainActor
    func testSmoothNormalsKeepTheCubesEdges() throws {
        launchOnPrepare()
        resetViewMenu()
        setRealisticPreferences(phong: true)
        addTestCube()
        setViewSwitches(["Realistic View": true])
        let region = comparedRegion()
        selectView("Default View")
        XCTAssertTrue(fitCameraToCube(region), "The camera frames the cube")
        snapshot("88-1-flat-normals")
        let flat = pixels()
        setRealisticPreferences(phong: true, smooth: true)
        // Smooth normals read the bed anew, and a bed of another instance has the
        // view frame the plate again (PlateViewController.invalidate()), as on
        // Android: once it has, the cube is framed again from the same view.
        let deadline = Date().addingTimeInterval(20)
        while pixels().differing(from: flat, in: region) < 0.3 && Date() < deadline { settle(1) }
        let reframed = Date() < deadline
        print("Smooth normals: the view framed the plate again: \(reframed)")
        if reframed {
            settle(2)
            selectView("Default View")
            XCTAssertTrue(fitCameraToCube(region), "The camera frames the cube again")
        }
        snapshot("88-2-smooth-normals")
        let smooth = pixels()
        // The framed cube's faces and the edge between them, in the middle of the window:
        // the bed, read with smooth normals too, may be shaded otherwise around it.
        let window = app.windows.firstMatch.frame
        let cube = CGRect(x: window.width * 0.3, y: window.height * 0.35, width: window.width * 0.4, height: window.height * 0.3)
        print("Smooth normals: \(smooth.differing(from: flat, in: region)) of the view differs, \(smooth.differing(from: flat, in: cube)) of the cube")
        XCTAssertLessThan(smooth.differing(from: flat, in: cube), 0.01, "The cube's edges of 90° keep the faces' normals")
        XCTAssertGreaterThan(smooth.mean(in: region).brightness, 40, "The view is drawn")
        setRealisticPreferences(phong: true)
        setViewSwitches(["Realistic View": false])
    }

    /// Row 92. GLCanvas3D::SequentialPrintClearance: while the check of a
    /// plate printed object by object fails, the copies' clearances lie on
    /// the plate, their union filled lilac; arranged apart, they go.
    @MainActor
    func testClearancesOfAPlatePrintedByObject() throws {
        launchOnPrepare()
        resetViewMenu()
        // The second cube stands where the first is.
        addTestCube()
        addTestCube()
        printPlateByObject()
        selectView("Default View")
        emptySpot().tap()
        settle(3)
        let region = comparedRegion()
        // FILL_COLOR (0.8, 0.8, 1, 0.5) over the plate; the saturated purple of the height limits is no fill.
        let lilac: (CanvasColor) -> Bool = { $0.b > $0.r + 18 && $0.b < $0.r + 70 && $0.b > $0.g + 18 && abs($0.r - $0.g) < 16 && $0.brightness > 90 }
        snapshot("92-1-clearances")
        let close = pixels().share(in: region, where: lilac)
        XCTAssertGreaterThan(close, 0.004, "The clearances are filled lilac")
        // The plate's own Arrange: init_arrange_params() takes the plate's print sequence from
        // its menu (PREPARE_STATE_MENU), the toolbar's Arrange the global one's.
        app.buttons["01"].firstMatch.press(forDuration: 1.2)
        menuItem("Arrange objects on current plate").tap()
        settle(6)
        snapshot("92-2-arranged")
        let apart = pixels().share(in: region, where: lilac)
        XCTAssertLessThan(apart, close / 4, "Arranged apart, the clearances go")
    }

    // MARK: Helpers of the rendering checks

    /// "Fit camera to scene or selected object." of the toolbar, which frames
    /// the selected cube: touched again while the view stays as it was, as a
    /// touch just after a menu closed can go unheard. False when the view did
    /// not change.
    @MainActor
    func fitCameraToCube(_ region: CGRect) -> Bool {
        let before = pixels()
        for _ in 0..<3 {
            tapCanvasButton("Fit camera to scene or selected object.")
            settle(2)
            if pixels().differing(from: before, in: region) > 0.3 { return true }
        }
        return false
    }

    /// Sets the Realistic View group of Preferences' Graphics page.
    @MainActor
    func setRealisticPreferences(phong: Bool, ssao: Bool = false, shadows: Bool = false, smooth: Bool = false) {
        openPreferences("Graphics")
        setPreference("Phong shading", phong)
        setPreference("SSAO ambient occlusion", ssao)
        // Off, Static or Orbit: Orbit's light turns with the camera, as the shadows' only one did before OrcaSlicer 2.5.3.
        setPreferenceChoice("Shadows", shadows ? "Orbit" : "Off")
        setPreference("Smooth normals", smooth)
        closePreferences()
    }

    /// The top and the front face of the cube the zoom button framed: over and under the middle of the view.
    @MainActor
    func cubeFaces() -> [CGRect] {
        let frame = canvas.frame
        let side: CGFloat = 32
        return [-0.12, 0.12].map { offset in
            CGRect(x: frame.midX - side / 2, y: frame.midY + frame.height * offset - side / 2, width: side, height: side)
        }
    }

    /// Where the test cube's middle is on the screen: its label's middle, which the View menu shows a moment.
    @MainActor
    func cubeCentre() -> CGPoint {
        setViewSwitches(["Labels": true])
        let label = app.staticTexts["Test cube 20 mm"].firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5), "The cube is labelled")
        let centre = CGPoint(x: label.frame.midX, y: label.frame.midY)
        setViewSwitches(["Labels": false])
        return centre
    }
}

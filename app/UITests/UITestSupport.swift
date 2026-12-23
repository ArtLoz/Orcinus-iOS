import XCTest

extension XCUIScreen {
    /// The screen once the canvas shows what it was asked for: the simulator
    /// draws OpenGL ES on the CPU, and compiles a shader for it at its first
    /// frame, which took 2.75 s with OrcaSlicer 2.5.3's. The canvas tells it in its
    /// identifier (PlateTouchView).
    @MainActor
    func drawnScreenshot() -> XCUIScreenshot {
        let drawing = XCUIApplication().otherElements["canvas.drawing"].firstMatch
        let end = Date().addingTimeInterval(20)
        while drawing.exists && Date() < end { Thread.sleep(forTimeInterval: 0.1) }
        // The frame's way from the layer to the screen.
        Thread.sleep(forTimeInterval: 0.1)
        return screenshot()
    }
}

/// An element as one snapshot of the app shows it.
struct ShownElement {
    let type: XCUIElement.ElementType
    let label: String
    let frame: CGRect
}

extension XCUIApplication {
    /// Brings the file `cell` of the system's picker into its window: the
    /// picker has cells only for the files in sight, and what earlier scenarios
    /// saved fills more than a phone's window.
    @MainActor
    func scrollPicker(to cell: XCUIElement) {
        for _ in 0..<8 where !cell.exists {
            let window = windows.firstMatch
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(
                forDuration: 0.05,
                thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)),
                withVelocity: .default,
                thenHoldForDuration: 0.3
            )
            _ = cell.waitForExistence(timeout: 1.5)
        }
    }

    /// The elements of these types, read in one query: a frame asked of each
    /// element is a query of its own, and the rows of the sidebar took 80 s.
    @MainActor
    func shownElements(_ types: Set<XCUIElement.ElementType>) -> [ShownElement] {
        guard let root = try? snapshot() else { return [] }
        var found: [ShownElement] = []
        var left: [any XCUIElementSnapshot] = [root]
        while let element = left.popLast() {
            if types.contains(element.elementType) {
                found.append(ShownElement(type: element.elementType, label: element.label, frame: element.frame))
            }
            left.append(contentsOf: element.children.reversed())
        }
        return found
    }

    /// The splash screen takes the touches of the window until the engine has answered (SplashScreen).
    @MainActor
    func splashScreenGone() {
        XCTAssertTrue(otherElements["splash-screen"].waitForNonExistence(timeout: 20), "The splash screen goes")
    }

    /// The app as a scenario starts from: the Setup Wizard of a fresh install
    /// gone through, and the backup of an earlier run declined. Call it right
    /// after launch().
    ///
    /// The wizard opens once the engine has loaded the profiles, seconds after
    /// the launch. Only the first launch of a run waits for it: a wizard gone
    /// through leaves the app set up for the rest of the run, so the
    /// scenarios pass in any order.
    @MainActor
    func ready() {
        splashScreenGone()
        let wizard = navigationBars["Printer Selection"]
        let no = alerts.buttons["No"]
        // The plate takes objects once the engine is ready and has asked what it asks at a start.
        let cube = buttons["Add a 20 mm test cube"]
        let settled = { no.exists || (cube.exists && cube.isEnabled) }
        if !UITestRun.setupChecked {
            UITestRun.setupChecked = true
            let deadline = Date().addingTimeInterval(20)
            while Date() < deadline && !wizard.exists && !settled() { Thread.sleep(forTimeInterval: 0.25) }
            if wizard.exists { goThroughSetupWizard() }
        }
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline && !settled() { Thread.sleep(forTimeInterval: 0.25) }
        // The question may come a moment after the plate.
        if no.waitForExistence(timeout: 2) { no.tap() }
    }

    /// The Setup Wizard from its first page to Finish: the Klipper printer and
    /// the filaments it offers. `snapshot` is given the name of each page shown.
    @MainActor
    func goThroughSetupWizard(snapshot: (String) -> Void = { _ in }) {
        snapshot("setup-1-printers")
        // The card of the Klipper printer, which toggles its check box.
        let klipper = descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Klipper'")).firstMatch
        XCTAssertTrue(klipper.waitForExistence(timeout: 20))
        klipper.tap()
        snapshot("setup-2-printer-checked")
        buttons["Next"].tap()

        XCTAssertTrue(navigationBars["Filament Selection"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 2)
        snapshot("setup-3-filaments")
        // The pages after the filaments, up to the last one's Finish.
        let finish = buttons["Finish"]
        for _ in 0..<5 where !finish.exists {
            buttons["Next"].tap()
            _ = finish.waitForExistence(timeout: 5)
        }
        snapshot("setup-4-last-page")
        finish.tap()

        // The wizard closes on the workspace.
        XCTAssertTrue(buttons["Home"].waitForExistence(timeout: 60))
        XCTAssertFalse(navigationBars["Filament Selection"].exists)
    }

    /// "Previously unsaved items have been detected": a run that ended with
    /// objects on the plate leaves a backup, which the next start offers back.
    @MainActor
    func declineRestore() {
        let no = alerts.buttons["No"]
        if no.waitForExistence(timeout: 15) { no.tap() }
    }

    /// PrimitiveSizeDialog of Orca 2.5.3, which asks for the size of a shape
    /// before it is added: OK with the size it offers.
    @MainActor
    func acceptPrimitiveSize(file: StaticString = #filePath, line: UInt = #line) {
        let row = descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Save these settings as default'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The shape's size is asked for", file: file, line: line)
        // The sheet rises with the keyboard of its first field, and its OK with it.
        for _ in 0..<3 where row.exists {
            Thread.sleep(forTimeInterval: 1)
            buttons["OK"].firstMatch.tap()
            if row.waitForNonExistence(timeout: 5) { break }
        }
    }
}

/// What the scenarios of one run of the UI tests share.
@MainActor
enum UITestRun {
    /// Whether a launch of this run has looked for the Setup Wizard yet.
    static var setupChecked = false

    /// A key without a shortcut, for the simulator to attach its hardware
    /// keyboard with: Space opens the Speed Dial since OrcaSlicer 2.5.3.
    static let idleKey = "j"
}

/// Files the scenarios open, by their path in the repository: the app in the
/// simulator reads the Mac's files, so a path goes to it as is, for example
/// `app.launchArguments = ["-OrcinusOpen", Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj")]`.
enum Fixtures {
    /// The repository this file is in: app/UITests/UITestSupport.swift.
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static func path(_ relative: String) -> String {
        repository.appendingPathComponent(relative).path
    }
}

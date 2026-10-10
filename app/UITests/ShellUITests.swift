import XCTest

/// The workspace's shell in the simulator: tabs, the sidebar on a phone and in
/// a wide window, and a page over the workspace. Each step attaches a screenshot
/// that scripts/ui-scenarios.sh exports, to pair with the Android version's.
final class ShellUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    /// A phone in portrait: the tabs share the width, the sidebar is a drawer
    /// over everything with the plate's presets, and opening a page from it
    /// closes it.
    @MainActor
    func testCompactShell() throws {
        let app = XCUIApplication()
        app.launch()
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 600, "The window is wide: run on a phone")
        app.declineRestore()

        XCTAssertTrue(app.buttons["Home"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Home"].isSelected)
        snapshot("shell-compact-home")

        app.buttons["Prepare"].tap()
        XCTAssertTrue(app.buttons["Prepare"].isSelected)
        snapshot("shell-compact-prepare")

        // A touch where the button is: XCUITest finds the 3D view's own
        // accessibility element over it.
        app.buttons["Expand sidebar"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Printer"].waitForExistence(timeout: 10))
        snapshot("shell-compact-drawer")

        // Help's About is the sidebar's last action.
        let about = app.buttons["About"]
        let window = app.windows.firstMatch
        for _ in 0..<15 where !(about.exists && about.isHittable) {
            // A drag up the drawer, which lies over the left of the window.
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)))
        }
        about.tap()
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 2))
        snapshot("shell-page")

        app.navigationBars["About"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Expand sidebar"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["Printer"].exists, "The drawer closes when a page opens from it")
        XCTAssertTrue(app.buttons["Prepare"].isSelected, "The tab stays under the page")
    }

    /// A wide window: the titles of every tab, the sidebar docked beside the
    /// content, collapsing with its button.
    @MainActor
    func testWideShell() throws {
        let app = XCUIApplication()
        app.launch()
        // The sidebar docks in an expanded window, from 840 points: a phone and
        // an 11-inch iPad are that wide on their sides.
        if app.windows.firstMatch.frame.width < 840 {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        app.declineRestore()
        XCTAssertTrue(app.buttons["Collapse sidebar"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Printer"].waitForExistence(timeout: 10))
        snapshot("shell-wide")

        app.buttons["Preview"].tap()
        XCTAssertTrue(app.buttons["Preview"].isSelected)
        app.buttons["Collapse sidebar"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Expand sidebar"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["Printer"].exists)
        snapshot("shell-wide-collapsed")
    }

    @MainActor
    private func snapshot(_ name: String) {
        // The sidebar and the tabs animate; the screenshot waits for them to settle.
        Thread.sleep(forTimeInterval: 0.5)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCUIApplication {
    /// "Previously unsaved items have been detected": a run that ended with
    /// objects on the plate leaves a backup, which the next start offers back.
    @MainActor
    func declineRestore() {
        let no = alerts.buttons["No"]
        if no.waitForExistence(timeout: 15) { no.tap() }
    }
}

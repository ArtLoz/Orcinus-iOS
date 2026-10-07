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
    /// over everything, and opening a page from it closes it.
    @MainActor
    func testCompactShell() throws {
        let app = XCUIApplication()
        app.launch()
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 600, "The window is wide: run on a phone")

        XCTAssertTrue(app.buttons["Home"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Home"].isSelected)
        snapshot("shell-compact-home")

        app.buttons["Prepare"].tap()
        XCTAssertTrue(app.buttons["Prepare"].isSelected)
        snapshot("shell-compact-prepare")

        app.buttons["Expand sidebar"].tap()
        XCTAssertTrue(app.buttons["About"].waitForExistence(timeout: 2))
        snapshot("shell-compact-drawer")

        app.buttons["About"].tap()
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 2))
        snapshot("shell-page")

        app.navigationBars["About"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Expand sidebar"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["About"].exists, "The drawer closes when a page opens from it")
        XCTAssertTrue(app.buttons["Prepare"].isSelected, "The tab stays under the page")
    }

    /// A wide window: the titles of every tab, the sidebar docked beside the
    /// content, collapsing with its button.
    @MainActor
    func testWideShell() throws {
        let app = XCUIApplication()
        app.launch()
        if app.windows.firstMatch.frame.width < 600 {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        XCTAssertTrue(app.buttons["Collapse sidebar"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["About"].exists)
        snapshot("shell-wide")

        app.buttons["Preview"].tap()
        XCTAssertTrue(app.buttons["Preview"].isSelected)
        app.buttons["Collapse sidebar"].tap()
        XCTAssertTrue(app.buttons["Expand sidebar"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["About"].exists)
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

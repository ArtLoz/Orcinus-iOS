import XCTest

/// The first run in the simulator: the Setup Wizard opens by itself while no
/// printer is set up, and its printer and filaments set up the plate. Run it
/// on a fresh install (`xcrun simctl uninstall <device> app.orcinus.shadow`);
/// with a printer set up it is skipped.
final class SetupUITests: XCTestCase {
    @MainActor
    func testTheFirstRunSetsUpAPrinter() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.splashScreenGone()

        let printers = app.navigationBars["Printer Selection"]
        try XCTSkipUnless(printers.waitForExistence(timeout: 20), "A printer is set up: run on a fresh install")
        UITestRun.setupChecked = true
        app.goThroughSetupWizard(snapshot: snapshot)

        // The printer is in the sidebar.
        app.buttons["Prepare"].tap()
        app.buttons["Expand sidebar"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Printer"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snapshot("setup-5-sidebar")
    }

    @MainActor
    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.drawnScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

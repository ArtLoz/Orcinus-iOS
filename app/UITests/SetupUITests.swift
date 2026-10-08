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

        let printers = app.navigationBars["Printer Selection"]
        try XCTSkipUnless(printers.waitForExistence(timeout: 20), "A printer is set up: run on a fresh install")
        snapshot("setup-1-printers")

        // The card of the Klipper printer, which toggles its check box.
        let klipper = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Klipper'")).firstMatch
        XCTAssertTrue(klipper.waitForExistence(timeout: 20))
        klipper.tap()
        snapshot("setup-2-printer-checked")
        app.buttons["Next"].tap()

        XCTAssertTrue(app.navigationBars["Filament Selection"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 2)
        snapshot("setup-3-filaments")
        // The pages after the filaments, up to the last one's Finish.
        let finish = app.buttons["Finish"]
        for _ in 0..<5 where !finish.exists {
            app.buttons["Next"].tap()
            _ = finish.waitForExistence(timeout: 5)
        }
        snapshot("setup-4-last-page")
        finish.tap()

        // The wizard closes on the workspace, with the printer in the sidebar.
        XCTAssertTrue(app.buttons["Home"].waitForExistence(timeout: 60))
        XCTAssertFalse(app.navigationBars["Filament Selection"].exists)
        app.buttons["Prepare"].tap()
        app.buttons["Expand sidebar"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Printer"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snapshot("setup-5-sidebar")
    }

    @MainActor
    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

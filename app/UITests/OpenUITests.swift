import XCTest

/// Models the scenarios open: a path given with -OrcinusOpen goes the way of a
/// document another app hands over, onto the plate of the Prepare tab once a
/// printer is set up.
final class OpenUITests: XCTestCase {
    @MainActor
    func testALaunchArgumentOpensAModel() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusOpen", Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj")]
        app.launch()
        app.ready()

        // The plate has an object to slice.
        XCTAssertTrue(app.buttons["Prepare"].waitForExistence(timeout: 30))
        let slice = app.buttons["Slice plate"]
        XCTAssertTrue(slice.waitForExistence(timeout: 30))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: slice)
        waitForExpectations(timeout: 60)
        XCTAssertTrue(app.buttons["Prepare"].isSelected, "The model opens on the Prepare tab")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.drawnScreenshot())
        attachment.name = "open-1-model"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

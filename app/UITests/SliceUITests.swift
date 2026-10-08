import XCTest

/// The main cycle in the simulator: the 20 mm test cube on the plate, its
/// slice, and the preview the slice opens. Each step attaches a screenshot.
final class SliceUITests: XCTestCase {
    @MainActor
    func testSliceTheTestCube() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare", "-OrcinusTrace"]
        app.launch()
        app.declineRestore()

        // The tools are enabled once the engine has described the plate.
        let cube = app.buttons["Add a 20 mm test cube"]
        XCTAssertTrue(cube.waitForExistence(timeout: 30))
        wait(until: "isEnabled == true", cube, 60)
        snapshot("slice-1-empty-plate")

        // A touch where the button is: XCUITest finds the 3D view's own
        // accessibility element over the toolbar.
        cube.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let slice = app.buttons["Slice plate"]
        XCTAssertTrue(slice.waitForExistence(timeout: 10))
        wait(until: "isEnabled == true", slice, 60)
        Thread.sleep(forTimeInterval: 2)
        snapshot("slice-2-cube")

        slice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        // The page asks for the slice and the workspace shows its preview.
        wait(until: "isSelected == true", app.buttons["Preview"], 30)
        // The slice, its thumbnails and the toolpaths' load.
        Thread.sleep(forTimeInterval: 10)
        snapshot("slice-3-preview")
    }

    @MainActor
    private func wait(until predicate: String, _ element: XCUIElement, _ timeout: TimeInterval) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    @MainActor
    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

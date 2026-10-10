import XCTest

/// The system's file picker opens from the pages inside the workspace: Add
/// model on Prepare and Open Project on Home. A file importer above the tabs
/// once kept theirs from showing.
final class PickerUITests: XCTestCase {
    @MainActor
    func testPreparesAddModelOpensTheFilePicker() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.declineRestore()

        let add = app.buttons["Add model"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: add)
        waitForExpectations(timeout: 60)
        add.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        dismissPicker(app, "picker-prepare")
    }

    @MainActor
    func testHomesOpenProjectOpensTheFilePicker() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "home"]
        app.launch()
        app.declineRestore()

        let open = app.staticTexts["Open Project"]
        XCTAssertTrue(open.waitForExistence(timeout: 30))
        open.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        dismissPicker(app, "picker-home")
    }

    /// Save Project of a project without a document asks where to save it:
    /// the workspace's own picker.
    @MainActor
    func testSaveProjectAsksWhereToSave() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.declineRestore()

        let cube = app.buttons["Add a 20 mm test cube"]
        XCTAssertTrue(cube.waitForExistence(timeout: 30))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: cube)
        waitForExpectations(timeout: 60)
        cube.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Slice plate"].waitForExistence(timeout: 10))

        app.buttons["Expand sidebar"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let save = app.buttons["Save Project"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 20)
        save.tap()
        // The system's "Save as" with the name the project offers; it has no
        // Cancel. iOS 26 names the field of the name; iOS 18 names the picker.
        let picker = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'DOCPicker.filenameTextField' OR identifier == 'Browse View (Picker)'")
        ).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 15), "The file picker did not open")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "picker-save-as"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The picker shows, with its Cancel, which closes it.
    @MainActor
    private func dismissPicker(_ app: XCUIApplication, _ name: String) {
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 15), "The file picker did not open")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        cancel.tap()
    }
}

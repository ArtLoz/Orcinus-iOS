import UIKit
import XCTest

/// The workspace's Home and Project tabs (rows 102 and 135 of the status
/// table, stage M7): the recent projects and the project's information.
/// Each step attaches a screenshot.
final class TabsScenarios: M7ScenarioCase {
    /// Row 102: the Home tab's "New Project" and "Open Project", and the
    /// recently opened projects, which a saved project joins with its
    /// picture; one opens with a touch, goes with "Remove", and one whose file
    /// is gone says so, staying in the list.
    @MainActor
    func testTheHomeTab() throws {
        let steps = M7Steps(self)
        steps.launch(tab: "home")
        XCTAssertTrue(steps.app.buttons["New Project, Create new project"].waitForExistence(timeout: 30), "New Project")
        XCTAssertTrue(steps.app.buttons["Open Project, 3mf"].exists, "Open Project")
        XCTAssertTrue(steps.app.staticTexts["Recently opened"].exists, "The recent files' title")
        // An earlier run's files go: "Clear all" shows while there are any.
        let clear = steps.app.buttons["Clear all"]
        if clear.exists { steps.touch(clear) }
        XCTAssertTrue(steps.eventually(5) { !steps.app.buttons["Clear all"].exists }, "Clear all goes with the files")
        steps.shot("102-1-home")

        // New Project over a project with changes: Orca's question, and No leaves an empty plate on Prepare.
        steps.app.buttons["Prepare"].tap()
        steps.waitForTools()
        steps.addCube()
        steps.app.buttons["Home"].tap()
        steps.touch(steps.app.buttons["New Project, Create new project"])
        XCTAssertTrue(steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The current project has unsaved changes'")).firstMatch.waitForExistence(timeout: 10), "New Project asks about the changes")
        XCTAssertTrue(steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Remember my choice'")).firstMatch.exists
            || steps.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remember my choice'")).firstMatch.exists, "with Remember my choice")
        steps.shot("102-2-save-changes")
        steps.app.buttons.matching(NSPredicate(format: "label == 'No'")).allElementsBoundByIndex.last?.tap()
        XCTAssertTrue(steps.eventually(10) { steps.app.buttons["Prepare"].isSelected }, "The new project shows on Prepare")
        XCTAssertTrue(steps.app.staticTexts["Add a model to the plate"].waitForExistence(timeout: 10), "An empty plate")

        // A saved project joins the list with its picture, and opens with a touch.
        steps.addCube()
        XCTAssertTrue(steps.fileMenu("Save Project as"))
        steps.typeFileName("recent-check")
        let saved = try XCTUnwrap(steps.saveInPicker("recent-check.3mf"))
        steps.closeSidebar()
        steps.app.buttons["Home"].tap()
        let item = steps.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'recent-check'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "The saved project is in the list")
        steps.shot("102-3-recent-project")
        steps.app.buttons["Prepare"].tap()
        steps.app.buttons["Home"].tap()
        // A new project first, so the touch opens the saved one.
        steps.touch(steps.app.buttons["New Project, Create new project"])
        XCTAssertTrue(steps.eventually(10) { steps.app.buttons["Prepare"].isSelected })
        steps.app.buttons["Home"].tap()
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        steps.touch(item)
        XCTAssertTrue(steps.eventually(30) { steps.app.buttons["Prepare"].isSelected }, "The project opens on Prepare")
        steps.waitIdle(timeout: 60)
        XCTAssertEqual(steps.projectTitle(), "recent-check", "The project opened")
        steps.closeSidebar()

        // "Open Project": the system's picker, then the project.
        steps.app.buttons["Home"].tap()
        steps.touch(steps.app.buttons["New Project, Create new project"])
        XCTAssertTrue(steps.eventually(10) { steps.app.buttons["Prepare"].isSelected })
        steps.app.buttons["Home"].tap()
        steps.touch(steps.app.buttons["Open Project, 3mf"])
        steps.openInPicker("recent-check.3mf")
        XCTAssertTrue(steps.eventually(30) { steps.app.buttons["Prepare"].isSelected }, "The project picked opens on Prepare")
        steps.waitIdle(timeout: 60)
        XCTAssertEqual(steps.projectTitle(), "recent-check")
        steps.closeSidebar()

        // A file gone: the list says so, a touch tells the project is no longer there, and it stays.
        try FileManager.default.removeItem(at: saved)
        steps.app.buttons["Home"].tap()
        XCTAssertTrue(steps.eventually(10) { item.exists && item.label.contains("File is missing") }, "The list tells the file is missing: \(item.label)")
        steps.touch(item)
        XCTAssertTrue(steps.app.staticTexts["The project is no longer available."].waitForExistence(timeout: 10), "OrcaSlicer's message")
        steps.shot("102-4-missing-file")
        steps.app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last?.tap()
        XCTAssertTrue(item.waitForExistence(timeout: 5), "The entry stays in the list")

        // "Remove" of its menu takes it out of the list.
        steps.window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: item.frame.midX, dy: item.frame.minY + item.frame.height * 0.3)).press(forDuration: 1.2)
        let remove = steps.app.buttons["Remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "The entry's menu has Remove")
        remove.tap()
        XCTAssertTrue(steps.eventually(5) { !item.exists }, "The entry goes")
        steps.shot("102-5-removed")
    }
}

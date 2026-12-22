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

    /// Row 135: the Project tab: empty, then edited (author, model name,
    /// licence, description), with a picture made the cover and renamed (a
    /// name with ":" refused with OrcaSlicer's text); the page shows them, the
    /// saved project holds them, the picture deleted takes the cover with it,
    /// and a new project empties the tab again. (A text among the others is
    /// not added here: the system picker's Browse page takes no touch on it
    /// in the simulator.)
    @MainActor
    func testTheProjectTab() throws {
        let steps = M7Steps(self)
        // The picture the picker offers.
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 90)).pngData { context in
            UIColor(red: 0, green: 0.59, blue: 0.53, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 90))
        }
        M7Files.remove(["m7-picture.png", "project-check.3mf"])
        XCTAssertNotNil(M7Files.put(picture, as: "m7-picture.png"))

        steps.launch(tab: "project")
        let edit = steps.app.buttons["Edit Project Info"]
        XCTAssertTrue(edit.waitForExistence(timeout: 30), "Edit Project Info")
        XCTAssertTrue(steps.app.staticTexts["No model information"].exists, "No information yet")
        steps.shot("135-1-empty")
        steps.touch(edit)

        // Basic Info: the fields write as they are typed.
        XCTAssertTrue(steps.app.buttons["Return"].waitForExistence(timeout: 10), "The editor opens")
        try steps.typeIntoField(below: "Author", "Orcinus Tester")
        try steps.typeIntoField(below: "Model Name", "Test Cube")
        let licence = try XCTUnwrap(steps.element(.button, below: "License"), "The licence's field")
        steps.touch(licence)
        let by = steps.app.buttons.matching(NSPredicate(format: "label == 'BY'")).allElementsBoundByIndex.last
        XCTAssertNotNil(by, "The licences of OrcaSlicer's list")
        by?.tap()
        let description = try XCTUnwrap(steps.element(.textView, below: "Description:") ?? steps.element(.textField, below: "Description:"), "The description")
        description.tap()
        description.typeText("A cube to test with.")
        steps.shot("135-2-basic-info")

        // Pictures: one added, made the cover, renamed past a name OrcaSlicer refuses.
        steps.touch(steps.app.buttons["Pictures"])
        steps.touch(steps.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Add File'")).firstMatch)
        steps.openInPicker("m7-picture.png")
        XCTAssertTrue(steps.app.staticTexts["m7-picture.png"].waitForExistence(timeout: 15), "The picture is the project's")
        steps.touch(steps.app.buttons["Set as cover"])
        XCTAssertTrue(steps.app.staticTexts["Cover"].waitForExistence(timeout: 5), "The cover's mark")
        steps.touch(steps.app.buttons["Rename"])
        try steps.typeIntoRename("bad:name")
        let refused = steps.app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'not allowed' OR label CONTAINS[c] 'illegal' OR label CONTAINS[c] 'invalid'")).firstMatch
        XCTAssertTrue(refused.waitForExistence(timeout: 5), "A name with \":\" is refused, with OrcaSlicer's text")
        print("M7 135 refused \(refused.label)")
        steps.shot("135-3-name-refused")
        try steps.typeIntoRename("good-picture")
        XCTAssertTrue(steps.app.staticTexts["good-picture.png"].waitForExistence(timeout: 10), "The picture renamed")
        steps.shot("135-4-picture")

        // The page: name, author, licence, picture and description.
        steps.touch(steps.app.buttons["Return"])
        XCTAssertTrue(steps.app.staticTexts["Model name: Test Cube"].waitForExistence(timeout: 10), "The model's name")
        // The author's title of a model of one's own ("Created by"), from OrcaSlicer's catalogue.
        XCTAssertTrue(steps.app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ': Orcinus Tester'")).firstMatch.exists, "The author")
        XCTAssertTrue(steps.app.images["BY"].exists, "The licence's badge")
        XCTAssertTrue(steps.app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'A cube to test with.'")).firstMatch.exists, "The description")
        steps.shot("135-5-page")

        // The project saved holds them.
        XCTAssertTrue(steps.fileMenu("Save Project as"))
        steps.typeFileName("project-check")
        let saved = try XCTUnwrap(steps.saveInPicker("project-check.3mf"))
        steps.closeSidebar()
        let archive = try M7Zip(saved)
        print("M7 135 entries \(archive.names)")
        let model = try archive.text("3D/3dmodel.model")
        for value in ["Test Cube", "Orcinus Tester", "A cube to test with."] {
            XCTAssertTrue(model.contains(value), "3dmodel.model holds \(value)")
        }
        XCTAssertTrue(archive.names.contains { $0.hasSuffix("/good-picture.png") }, "The picture")
        XCTAssertTrue(archive.names.contains { $0.contains("thumbnail_3mf") || $0.contains("thumbnail_middle") }, "The cover's pictures")

        // The picture deleted goes with its cover.
        steps.app.buttons["Project"].tap()
        // The page's edit icon ends the row of its sections' menu, 8 points from
        // the edge (XCUITest gives its element the page's whole frame).
        let sections = steps.app.buttons["Model Information"]
        XCTAssertTrue(sections.waitForExistence(timeout: 10), "The page's sections")
        steps.touch(at: CGPoint(x: steps.window.frame.width - 32, y: sections.frame.midY))
        steps.touch(steps.app.buttons["Pictures"])
        let delete = steps.app.buttons.matching(NSPredicate(format: "label == 'Delete'")).allElementsBoundByIndex.last
        XCTAssertNotNil(delete, "The picture's delete button")
        if let delete { steps.touch(delete) }
        XCTAssertTrue(steps.eventually(5) { !steps.app.staticTexts["good-picture.png"].exists && !steps.app.staticTexts["Cover"].exists }, "The picture and its cover go")
        steps.shot("135-6-picture-deleted")

        // A new project empties the tab.
        XCTAssertTrue(steps.fileMenu("New Project"))
        // The new project shows on Prepare, as Plater::new_project() selects it.
        XCTAssertTrue(steps.eventually(15) { steps.app.buttons["Prepare"].isSelected }, "The new project shows on Prepare")
        steps.closeSidebar()
        steps.app.buttons["Project"].tap()
        XCTAssertTrue(steps.app.staticTexts["No model information"].waitForExistence(timeout: 15), "A new project has no information")
        steps.shot("135-7-new-project")
    }
}

import XCTest

/// The scenarios of projects and of the data's protection in the status
/// table's rows (stage M3): the backup and its restore after the app ended,
/// 3MF projects opened, saved and started anew, with the system's file picker.
final class ProjectScenarios: PlateScenarioCase {
    /// Row 79 with a document handed over at the start: the import's question
    /// and the restore question both show, one after the other, and the plate
    /// is free once both are answered. Swapped in one update, as Compose swaps
    /// dialogs, UIKit showed neither and the plate waited (7 starts in 8).
    @MainActor
    func testTheRestoreAndADocumentsQuestionBothShow() throws {
        var app = launchPrepare()
        let backup = try XCTUnwrap(PlateAppFiles.noBackup?.appendingPathComponent("backup/.3mf"))
        var rounds: [String] = []
        for round in 0..<4 {
            if !FileManager.default.fileExists(atPath: backup.path) {
                addTestCube(app)
                let start = Date()
                while !FileManager.default.fileExists(atPath: backup.path) && Date().timeIntervalSince(start) < 25 { Thread.sleep(forTimeInterval: 0.5) }
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: backup.path), "A backup for the next start")
            app.terminate()
            app = XCUIApplication()
            app.launchArguments = ["-OrcinusTab", "prepare", "-OrcinusOpen", Fixtures.path("app/UITests/Fixtures/tiny.obj")]
            app.launch()
            // Whatever asks first is answered, until both have asked.
            var asked: [String] = []
            let tiny = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The object from file tiny.obj is too small'")).firstMatch
            let start = Date()
            while asked.count < 2 && Date().timeIntervalSince(start) < 30 {
                if app.alerts["Restore"].exists {
                    asked.append("restore")
                    app.alerts["Restore"].buttons["Yes"].tap()
                } else if tiny.exists {
                    asked.append("too small")
                    app.buttons["No"].firstMatch.tap()
                }
                Thread.sleep(forTimeInterval: 0.3)
            }
            rounds.append("start \(round + 1): \(asked)")
            if asked.count < 2 { snapshot("79-race-\(round + 1)") }
            XCTAssertEqual(Set(asked), ["restore", "too small"], "Both questions show")
            wait(until: "isEnabled == true", app.buttons["Add a 20 mm test cube"], 30, "The plate is free once both are answered")
        }
        attach("79-race", rounds.joined(separator: "\n"))
        snapshot("79-race-done")
    }

    /// Plater::close_with_confirm()'s question, "The current project has unsaved
    /// changes, save it before continue?", as Orca's English catalogue words it.
    @MainActor
    private func saveChangesQuestion(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The current project has unsaved changes'")).firstMatch
    }

    /// The field of a process option in the sidebar's Global mode.
    @MainActor
    private func processField(_ app: XCUIApplication, _ option: String) -> XCUIElement {
        let label = processOption(app, tab: "Quality", option: option)
        let field = app.textFields.allElementsBoundByIndex.first { abs($0.frame.midY - label.frame.midY) < 14 && $0.frame.minX > label.frame.minX }
        XCTAssertNotNil(field, "The option \(option) has a field")
        return field ?? app.textFields.firstMatch
    }
}

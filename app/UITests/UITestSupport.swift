import XCTest

extension XCUIApplication {
    /// The app as a scenario starts from: the Setup Wizard of a fresh install
    /// gone through, and the backup of an earlier run declined. Call it right
    /// after launch().
    ///
    /// The wizard opens once the engine has loaded the profiles, seconds after
    /// the launch. Only the first launch of a run waits for it: a wizard gone
    /// through leaves the app set up for the rest of the run, so the
    /// scenarios pass in any order.
    @MainActor
    func ready() {
        if !UITestRun.setupChecked {
            UITestRun.setupChecked = true
            if navigationBars["Printer Selection"].waitForExistence(timeout: 20) {
                goThroughSetupWizard()
            }
        }
        declineRestore()
    }

    /// The Setup Wizard from its first page to Finish: the Klipper printer and
    /// the filaments it offers. `snapshot` is given the name of each page shown.
    @MainActor
    func goThroughSetupWizard(snapshot: (String) -> Void = { _ in }) {
        snapshot("setup-1-printers")
        // The card of the Klipper printer, which toggles its check box.
        let klipper = descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Klipper'")).firstMatch
        XCTAssertTrue(klipper.waitForExistence(timeout: 20))
        klipper.tap()
        snapshot("setup-2-printer-checked")
        buttons["Next"].tap()

        XCTAssertTrue(navigationBars["Filament Selection"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 2)
        snapshot("setup-3-filaments")
        // The pages after the filaments, up to the last one's Finish.
        let finish = buttons["Finish"]
        for _ in 0..<5 where !finish.exists {
            buttons["Next"].tap()
            _ = finish.waitForExistence(timeout: 5)
        }
        snapshot("setup-4-last-page")
        finish.tap()

        // The wizard closes on the workspace.
        XCTAssertTrue(buttons["Home"].waitForExistence(timeout: 60))
        XCTAssertFalse(navigationBars["Filament Selection"].exists)
    }

    /// "Previously unsaved items have been detected": a run that ended with
    /// objects on the plate leaves a backup, which the next start offers back.
    @MainActor
    func declineRestore() {
        let no = alerts.buttons["No"]
        if no.waitForExistence(timeout: 15) { no.tap() }
    }
}

/// What the scenarios of one run of the UI tests share.
@MainActor
enum UITestRun {
    /// Whether a launch of this run has looked for the Setup Wizard yet.
    static var setupChecked = false
}

/// Files the scenarios open, by their path in the repository: the app in the
/// simulator reads the Mac's files, so a path goes to it as is, for example
/// `app.launchArguments = ["-OrcinusOpen", Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj")]`.
enum Fixtures {
    /// The repository this file is in: app/UITests/UITestSupport.swift.
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static func path(_ relative: String) -> String {
        repository.appendingPathComponent(relative).path
    }
}

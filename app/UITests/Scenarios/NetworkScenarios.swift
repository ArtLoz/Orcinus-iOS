import XCTest

/// The printers' network in the simulator (stage M8): Help's Network Test
/// against the internet, the printer dialog's Test of a host that is not
/// there, and an OctoPrint of the test's own (FakeOctoPrint) found with
/// Browse, tested, and sent the sliced cube from Preview, once taken and once
/// refused. Each step attaches a screenshot.
final class NetworkScenarios: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    /// NetworkTestDialog: both of its pages answer, with the address they came from.
    @MainActor
    func testTheNetworkTestReachesGitHubAndBing() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.ready()

        openSidebarAction(app, "Open Network Test")
        XCTAssertTrue(app.navigationBars["Network Test"].waitForExistence(timeout: 10))
        snapshot("network-test-1-page")

        app.buttons["Start Test Multi-Thread"].tap()
        XCTAssertTrue(app.staticTexts["test OrcaSlicer(GitHub) ok"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["test Bing ok"].waitForExistence(timeout: 30))
        snapshot("network-test-2-done")
    }

    /// PhysicalPrinterDialog's Test of an address where nothing listens: the host's error, as the dialog words it.
    @MainActor
    func testATestOfAHostThatIsNotThereSaysWhy() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.ready()

        openConnection(app)
        replaceText(of: field(app, besides: "Hostname, IP or URL"), with: "127.0.0.1:9")
        app.buttons["Test"].tap()
        let failure = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Could not connect to OctoPrint'")).firstMatch
        XCTAssertTrue(failure.waitForExistence(timeout: 30))
        snapshot("network-host-1-not-there")
    }

    /// iOS: on a larger window a dialog closes with its button, or with a tap beside it;
    /// on a phone with a swipe down. One opened from another closes alone.
    @MainActor
    func testTheLookupAndThePrinterDialogClose() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.ready()
        openConnection(app)
        let form = app.staticTexts["Host Type"], lookup = app.staticTexts["Network lookup"]
        let close = app.buttons.matching(identifier: "OrcaDialogClose")
        let window = app.windows.firstMatch
        let browse = app.buttons.matching(identifier: "Browse ...").firstMatch
        if window.frame.width >= 840 || close.firstMatch.exists {
            // The dialog opened while its settings loaded, and grew to hold them.
            XCTAssertTrue(app.buttons["OK"].waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            snapshot("network-printer-whole")
            XCTAssertTrue(app.buttons["OK"].isHittable, "The dialog shows its last button")
        }
        browse.tap()
        XCTAssertTrue(lookup.waitForExistence(timeout: 10))
        snapshot("network-lookup-close")
        guard window.frame.width >= 840 || close.firstMatch.exists else {
            lookup.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)))
            XCTAssertTrue(lookup.waitForNonExistence(timeout: 5))
            XCTAssertTrue(form.exists)
            return
        }
        try XCTUnwrap(close.allElementsBoundByIndex.last(where: \.isHittable)).tap()
        XCTAssertTrue(lookup.waitForNonExistence(timeout: 5))
        XCTAssertTrue(form.exists, "The printer's dialog stays")
        browse.tap()
        XCTAssertTrue(lookup.waitForExistence(timeout: 10))
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.96)).tap()
        XCTAssertTrue(lookup.waitForNonExistence(timeout: 5))
        XCTAssertTrue(form.exists, "The printer's dialog stays")
        snapshot("network-printer-close")
        try XCTUnwrap(close.allElementsBoundByIndex.last(where: \.isHittable)).tap()
        XCTAssertTrue(form.waitForNonExistence(timeout: 5))
    }

    /// Browse finds the test's OctoPrint on the network, Test says it answers,
    /// and Preview's "Send to printer" uploads the sliced cube to it, with its
    /// progress in the queue; an upload the host refuses ends with its error.
    @MainActor
    func testAnOctoPrintIsFoundTestedAndSentTheSlicedPlate() throws {
        // Slow, as a printer's board takes a file: the queue shows the upload under way.
        let host = try FakeOctoPrint(readDelay: 0.25)
        defer { host.stop() }
        // The connection makes a user's printer of the Klipper one, which the other scenarios work with.
        addTeardownBlock { @MainActor in try self.removeTheConnectedPrinter() }
        let name = "Orcinus Scenario \(host.port)"
        XCTAssertTrue(host.announce(name), "The Mac's mDNS took the fake OctoPrint")

        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.ready()

        // PhysicalPrinterDialog: Browse lists the host, and choosing it fills the address.
        openConnection(app)
        snapshot("network-printer-1-dialog")
        // The host's Browse, above the CA file's.
        app.buttons.matching(identifier: "Browse ...").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Network lookup"].waitForExistence(timeout: 10))
        // Not the link-local address of a device connected to the Mac by cable, which leads nowhere from the app.
        let found = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label CONTAINS 'fe80'", ":\(host.port)")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 20), "Browse found the host")
        Thread.sleep(forTimeInterval: 1)
        snapshot("network-printer-2-browse")
        found.tap()
        XCTAssertTrue(app.staticTexts["Host Type"].waitForExistence(timeout: 10))
        XCTAssertTrue(field(app, besides: "Hostname, IP or URL").stringValue.hasSuffix(":\(host.port)"))

        // Test: a wrong key is the host's 403; the right one passes.
        replaceText(of: field(app, besides: "API Key / Password"), with: "wrong")
        app.buttons["Test"].tap()
        let refused = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'HTTP 403: Invalid API key'")).firstMatch
        XCTAssertTrue(refused.waitForExistence(timeout: 20))
        snapshot("network-printer-3-wrong-key")
        replaceText(of: field(app, besides: "API Key / Password"), with: FakeOctoPrint.apiKey)
        app.buttons["Test"].tap()
        XCTAssertTrue(app.staticTexts["Connection to OctoPrint is working correctly."].waitForExistence(timeout: 20))
        snapshot("network-printer-4-test-ok")
        app.buttons["OK"].tap()
        XCTAssertFalse(app.staticTexts["Host Type"].waitForExistence(timeout: 3) && app.staticTexts["Host Type"].isHittable)
        closeSidebar(app)

        // The cube, sliced, and sent from Preview.
        let cube = app.buttons["Add a 20 mm test cube"]
        XCTAssertTrue(cube.waitForExistence(timeout: 30))
        wait(until: "isEnabled == true", cube, 60)
        cube.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let slice = app.buttons["Slice plate"]
        XCTAssertTrue(slice.waitForExistence(timeout: 10))
        wait(until: "isEnabled == true", slice, 60)
        slice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        wait(until: "isSelected == true", app.buttons["Preview"], 60)
        let send = app.buttons["Send to printer"]
        XCTAssertTrue(send.waitForExistence(timeout: 60))
        wait(until: "isEnabled == true", send, 120)
        send.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        // PrintHostSendDialog, with its own "Send to printer".
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ":\(host.port)")).firstMatch.waitForExistence(timeout: 10))
        snapshot("network-send-1-dialog")
        sendFromDialog(app)
        let queue = app.buttons["Print host upload queue"]
        XCTAssertTrue(queue.waitForExistence(timeout: 20))
        queue.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", " · Uploading ")).firstMatch.waitForExistence(timeout: 10)
        snapshot("network-send-2-uploading")
        // The job's line: "<host> · <size> · Completed".
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", " · Completed")).firstMatch.waitForExistence(timeout: 120))
        snapshot("network-send-3-completed")
        XCTAssertEqual(host.uploads.count, 1)
        XCTAssertTrue(host.uploads.first?.fileName.hasSuffix(".gcode") == true)
        XCTAssertGreaterThan(host.uploads.first?.size ?? 0, 10_000)
        XCTAssertEqual(host.uploads.first?.fields["print"], "false")

        // The host refuses the next one: the job ends with the host's words.
        host.failUploads = true
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        send.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ":\(host.port)")).firstMatch.waitForExistence(timeout: 10))
        sendFromDialog(app)
        // on_error(): the app says so at once, Orca's words before the host's.
        let failure = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'HTTP 409: File exists'")).firstMatch
        XCTAssertTrue(failure.waitForExistence(timeout: 60))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Error uploading to print host'")).firstMatch.exists)
        snapshot("network-send-4-error")
        XCTAssertEqual(host.uploads.count, 2)
        app.alerts.buttons.firstMatch.tap()
        // The queue keeps the job with its error.
        queue.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", " · Error")).firstMatch.waitForExistence(timeout: 10))
        snapshot("network-send-5-queue")
    }

    // MARK: - Helpers

    /// The Setup Wizard's printer selected again, and the user's one that the connection was kept in deleted.
    @MainActor
    private func removeTheConnectedPrinter() throws {
        let copy = "MyKlipper 0.4 nozzle - Copy"
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.ready()
        openSidebar(app)
        let printer = app.buttons[copy]
        if printer.waitForExistence(timeout: 5) {
            printer.tap()
            let klipper = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Generic Klipper Printer'")).firstMatch
            XCTAssertTrue(klipper.waitForExistence(timeout: 10), "The Klipper printer is offered")
            klipper.tap()
            XCTAssertTrue(app.buttons["Generic Klipper Printer"].waitForExistence(timeout: 30), "The Klipper printer again")
            XCTAssertTrue(app.buttons["0.20mm Standard @MyKlipper"].waitForExistence(timeout: 30), "With its 0.4 mm nozzle")
        }
        app.terminate()
        try SettingsScenarioFiles.removeUserPreset("machine", copy)
    }

    /// The sidebar's drawer, scrolled to the action `title`, which is tapped.
    @MainActor
    private func openSidebarAction(_ app: XCUIApplication, _ title: String) {
        openSidebar(app)
        let action = app.buttons[title]
        let window = app.windows.firstMatch
        for _ in 0..<15 where !(action.exists && action.isHittable) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)))
        }
        action.tap()
    }

    @MainActor
    private func openSidebar(_ app: XCUIApplication) {
        let expand = app.buttons["Expand sidebar"]
        if expand.waitForExistence(timeout: 10) {
            expand.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.staticTexts["Printer"].waitForExistence(timeout: 10))
    }

    /// PrintHostSendDialog's "Send to printer", over Preview's button of the same name.
    @MainActor
    private func sendFromDialog(_ app: XCUIApplication) {
        let buttons = app.buttons.matching(identifier: "Send to printer").allElementsBoundByIndex
        let dialog = buttons.filter(\.isHittable).min { $0.frame.minY < $1.frame.minY }
        XCTAssertNotNil(dialog, "The dialog's button is there")
        dialog?.tap()
    }

    /// A drawer closes with its collapse button, or on a phone with a tap on
    /// the scrim beside it; a sidebar docked beside the plate (from 840 points) stays.
    @MainActor
    private func closeSidebar(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        guard window.frame.width < 840 else { return }
        let collapse = app.buttons["Collapse sidebar"]
        if collapse.exists && collapse.isHittable {
            collapse.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.buttons["Expand sidebar"].waitForExistence(timeout: 5))
    }

    /// PhysicalPrinterDialog, from the printer's Connection button.
    @MainActor
    private func openConnection(_ app: XCUIApplication) {
        openSidebar(app)
        let connection = app.buttons["Connection"]
        XCTAssertTrue(connection.waitForExistence(timeout: 30))
        wait(until: "isEnabled == true", connection, 60)
        connection.tap()
        XCTAssertTrue(app.staticTexts["Host Type"].waitForExistence(timeout: 10))
    }

    /// The text field on the row of the label `title`.
    @MainActor
    private func field(_ app: XCUIApplication, besides title: String) -> XCUIElement {
        let label = app.staticTexts[title]
        XCTAssertTrue(label.waitForExistence(timeout: 10), "\(title) is shown")
        let row = label.frame.midY
        let fields = app.textFields.allElementsBoundByIndex
        return fields.min { abs($0.frame.midY - row) < abs($1.frame.midY - row) } ?? app.textFields.firstMatch
    }

    @MainActor
    private func replaceText(of field: XCUIElement, with text: String) {
        field.tap()
        let current = field.stringValue
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2) + text)
    }

    @MainActor
    private func wait(until predicate: String, _ element: XCUIElement, _ timeout: TimeInterval) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    @MainActor
    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.drawnScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCUIElement {
    /// The text a field holds; empty for none.
    var stringValue: String { value as? String ?? "" }
}

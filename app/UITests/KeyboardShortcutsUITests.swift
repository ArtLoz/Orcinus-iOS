import XCTest

/// OrcaSlicer's keyboard shortcuts in the simulator, with the keys of a
/// hardware keyboard: "?" and its list, the tab bar's Ctrl+Tab, a key typed
/// in a text field, which the field keeps, and ⌘R, which slices the plate.
/// Each step attaches a screenshot.
final class KeyboardShortcutsUITests: XCTestCase {
    @MainActor
    func testKeyboardShortcuts() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare"]
        app.launch()
        app.declineRestore()

        // The tools are enabled once the engine has described the plate.
        let cube = app.buttons["Add a 20 mm test cube"]
        XCTAssertTrue(cube.waitForExistence(timeout: 30))
        wait(until: "isEnabled == true", cube, 60)

        // The simulator attaches its hardware keyboard with the first key typed
        // after a launch, and loses the modifiers held with that one: a key
        // without a shortcut, on any layout, comes first.
        app.typeKey(XCUIKeyboardKey.space.rawValue, modifierFlags: [])

        // "?" opens KBShortcutsDialog, a page of each group. Close closes it:
        // XCUITest's Esc does not reach the app as a key.
        let dialog = app.navigationBars["Keyboard Shortcuts"]
        app.typeKey("?", modifierFlags: [])
        XCTAssertTrue(dialog.waitForExistence(timeout: 5), "\"?\" shows the list of the shortcuts")
        XCTAssertTrue(app.staticTexts["Ctrl+R"].exists, "The Global page's rows")
        app.buttons["Objects list"].tap()
        XCTAssertTrue(app.staticTexts["Ctrl+K"].waitForExistence(timeout: 2), "The Objects list page's rows")
        snapshot("shortcuts-1-dialog")
        // The dialog keeps the keys while it shows: the tab under it stays.
        app.typeKey(XCUIKeyboardKey.tab.rawValue, modifierFlags: .control)
        dialog.buttons["Close"].tap()
        wait(until: "exists == false", dialog, 5)
        XCTAssertTrue(app.buttons["Prepare"].isSelected, "Ctrl+Tab under the dialog does nothing")

        // Ctrl+Tab is the notebook's next page, with Shift the one before.
        app.typeKey(XCUIKeyboardKey.tab.rawValue, modifierFlags: .control)
        wait(until: "isSelected == true", app.buttons["Preview"], 5)
        app.typeKey(XCUIKeyboardKey.tab.rawValue, modifierFlags: [.control, .shift])
        wait(until: "isSelected == true", app.buttons["Prepare"], 5)

        // ⌘P opens Preferences over the workspace, which keeps its keys while it is covered.
        let preferences = app.navigationBars["Preferences"]
        app.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(preferences.waitForExistence(timeout: 5), "⌘P opens Preferences")
        app.typeKey(XCUIKeyboardKey.tab.rawValue, modifierFlags: .control)
        preferences.buttons.firstMatch.tap()
        wait(until: "exists == false", preferences, 5)
        XCTAssertTrue(app.buttons["Prepare"].isSelected, "Ctrl+Tab under a page does nothing")

        // A touch where the button is: XCUITest finds the 3D view's own
        // accessibility element over the toolbar.
        cube.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let slice = app.buttons["Slice plate"]
        XCTAssertTrue(slice.waitForExistence(timeout: 10))
        wait(until: "isEnabled == true", slice, 60)

        // The sidebar's object search, which the Objects mode shows: what is
        // typed in it stays in it, "?" and an arrow too, which neither the
        // shortcuts nor their key commands in the main menu may take. The
        // digits stand for the letters: where the Mac's layout is not Latin,
        // XCUITest holds ⌘ to type a Latin letter.
        let window = app.windows.firstMatch
        if app.buttons["Expand sidebar"].exists {
            app.buttons["Expand sidebar"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        let objects = app.buttons["Objects"]
        XCTAssertTrue(objects.waitForExistence(timeout: 10))
        for _ in 0..<10 where !objects.isHittable {
            // A drag up the sidebar, which lies at the left of the window.
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4)))
        }
        objects.tap()
        // The bar stands under the switch and the list's title: a short drag brings it up from the window's edge.
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.45)))
        // XCUITest reads no label of the bar's field: it is the first field under the switch.
        let switchBottom = objects.frame.maxY
        let search = try XCTUnwrap(
            app.textFields.allElementsBoundByIndex.filter { $0.frame.minY > switchBottom }.min { $0.frame.minY < $1.frame.minY },
            "The object search shows in the Objects mode"
        )
        snapshot("shortcuts-2-objects")
        search.tap()
        for key in ["?", "1", "2"] { app.typeKey(key, modifierFlags: []) }
        app.typeKey(XCUIKeyboardKey.leftArrow.rawValue, modifierFlags: [])
        app.typeKey("3", modifierFlags: [])
        snapshot("shortcuts-3-typing")
        XCTAssertEqual(search.value as? String, "?132", "The field keeps what is typed in it")
        XCTAssertFalse(dialog.exists, "\"?\" typed in a field opens no list")
        // The sidebar as it was: the search closed, the presets' settings shown.
        app.buttons["Clear search"].tap()
        if app.buttons["Global"].exists { app.buttons["Global"].tap() }

        // ⌘R slices the plate, and the workspace shows its preview, as the Slice button does.
        app.typeKey("r", modifierFlags: .command)
        wait(until: "isSelected == true", app.buttons["Preview"], 30)
        XCTAssertTrue(app.descendants(matching: .any)["Layer slider"].waitForExistence(timeout: 120), "The plate is sliced")
        snapshot("shortcuts-4-sliced")
    }

    @MainActor
    private func wait(until predicate: String, _ element: XCUIElement, _ timeout: TimeInterval) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    @MainActor
    private func snapshot(_ name: String) {
        // The sheet and the tabs animate; the screenshot waits for them to settle.
        Thread.sleep(forTimeInterval: 0.5)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

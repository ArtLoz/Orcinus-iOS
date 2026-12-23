import XCTest

/// The status table's rows of stage M4 on the app's Preferences, as the
/// Android version checked them on a phone: the window and its first items,
/// the lists of presets, automatic slicing, units, the camera, FXAA and the
/// frame rate, and the language. An item writes the "app" section of
/// OrcaSlicer.conf, which the scenarios read from the app's container; each
/// one puts back what it changed.
final class PreferencesScenarios: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { SettingsScenarioDriver.orient() }
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    /// Row 72, the window and its first items: its pages, an item's tooltip,
    /// the Draco quality shown at 8 bits for a lossless 0, the mixed
    /// temperature warning that Cancel leaves off, the orbit speed written with
    /// two decimals, and the developer mode the settings' mode switch shows.
    @MainActor
    func testPreferencesWindow() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openPreferences()
        for page in ["General", "Control", "Graphics", "Online", "Developer"] {
            XCTAssertTrue(driver.button(page).exists, "Preferences has the page \(page)")
        }
        driver.snapshot("72-01-general")

        // A tap on an item's name shows its tooltip.
        driver.tapLabel("Default page")
        let tooltip = driver.text(containing: "Set the page opened on startup.")
        driver.waitFor(tooltip)
        driver.snapshot("72-02-tooltip")
        driver.tap(driver.button("OK"))
        driver.waitUntil(tooltip, "exists == false", 10)

        // The Draco quality: a lossless 0 shows as the field's lowest, 8 bits.
        if try SettingsScenarioFiles.appValue("drc_bits") == "0" {
            driver.reveal(driver.label("Quality level for Draco export"))
            XCTAssertTrue(driver.preferenceShows("Quality level for Draco export", "8"), "0 shows as 8 bits")
        }

        // The mixed temperature restriction asks first, and Cancel keeps it.
        driver.openPage("Control")
        driver.toggle("Remove mixed temperature restriction")
        let warning = driver.app.navigationBars["Bed Temperature Difference Warning"]
        driver.waitFor(warning)
        driver.waitFor(driver.button("Click Wiki for help."))
        driver.snapshot("72-03-temperature-warning")
        driver.tap(warning.buttons["Cancel"])
        driver.waitUntil(warning, "exists == false", 10)
        XCTAssertFalse(driver.isOn("Remove mixed temperature restriction"))
        XCTAssertEqual(try SettingsScenarioFiles.appValue("enable_high_low_temp_mixed_printing"), "false")

        // The orbit speed is written with two decimals, as Orca's field does.
        driver.setValue("Orbit speed multiplier", "0.5")
        XCTAssertEqual(driver.value(of: "Orbit speed multiplier"), "0.50")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("camera_orbit_mult"), "0.50")
        driver.setValue("Orbit speed multiplier", "1")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("camera_orbit_mult"), "1.00")

        // The developer mode: the settings' mode switch says DEV (on the
        // screenshot) and takes no taps, as OrcaSlicer's ModeSwitchButton.
        driver.openPage("Developer")
        driver.setSwitch("Developer mode", true)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("developer_mode"), "true")
        driver.closePage("Preferences")
        driver.openSidebar()
        let mode = driver.app.buttons.matching(NSPredicate(format: "label IN %@", ["Simple settings", "Advanced settings", "Expert settings"])).firstMatch
        driver.waitUntil(mode, "isEnabled == false", 10)
        driver.snapshot("72-04-developer-mode")
        driver.openPreferences()
        driver.openPage("Developer")
        driver.setSwitch("Developer mode", false)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("developer_mode"), "false")

        // Back closes the page over the workspace, on the tab it opened from.
        driver.closePage("Preferences")
        XCTAssertTrue(driver.app.buttons["Prepare"].isSelected)
    }

    /// Row 73, the lists of presets and the remembered choices: the
    /// incompatible filaments in their own group, which cannot be picked; the
    /// grouping and 3MF load behaviour written; Remember my choice in the
    /// question about an unsaved project, which No without it does not keep.
    @MainActor
    func testPresetListsAndRememberedChoice() throws {
        let marlinFilament = "Orcinus Marlin PLA"
        // What a run stopped midway left: the files of the preset, which the next start reads.
        try? SettingsScenarioFiles.removeUserPreset("filament", marlinFilament)
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openPreferences()

        // The grouping of user filaments and the 3MF load behaviour are written as Orca writes them.
        driver.chooseValue("Group user filament presets", "By type")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("group_filament_presets"), "2")
        driver.chooseValue("Group user filament presets", "None")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("group_filament_presets"), "1")
        let behaviour = try SettingsScenarioFiles.appValue("project_load_behaviour")
        driver.chooseValue("Load behaviour", "Always Ask")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("project_load_behaviour"), "always_ask")
        driver.chooseValue("Load behaviour", "Ask When Relevant")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("project_load_behaviour"), behaviour ?? "ask_when_relevant")

        // A filament for the Marlin printer alone: a copy of Generic PLA with
        // its compatible printers narrowed, saved, and left by the Klipper printer.
        driver.closePage("Preferences")
        driver.openPresetPage(1, "Filament")
        // A fresh install starts in the Simple mode, which has no Dependencies page.
        driver.chooseMode("Expert")
        driver.openPage("Dependencies")
        driver.tap(driver.button("All"))
        let printers = driver.app.navigationBars["Compatible printers"]
        driver.waitFor(printers)
        driver.tap(driver.app.switches["All"])
        let marlinPrinter = driver.app.switches["MyMarlin 0.4 nozzle"]
        driver.waitFor(marlinPrinter)
        driver.raise(marlinPrinter)
        // The dialog's list scrolls within 320 points; the printers of every vendor that an earlier
        // test installed stand before the user's.
        let all = driver.app.switches["All"].frame
        for _ in 0..<40 where marlinPrinter.frame.maxY > all.maxY + 320 {
            driver.drag(from: CGPoint(x: all.midX, y: all.maxY + 300), to: CGPoint(x: all.midX, y: all.maxY + 20))
        }
        driver.tap(marlinPrinter)
        driver.waitUntil(marlinPrinter, "value == '1'", 5)
        driver.tap(printers.buttons["OK"])
        driver.waitFor(driver.button(startingWith: "* Generic PLA"))
        driver.tapButton("Save current Filament")
        driver.waitFor(driver.app.staticTexts["Save Filament as"])
        driver.typeInField(below: driver.app.staticTexts["Save Filament as"], marlinFilament)
        driver.tap(driver.dialogButton("OK"))
        driver.waitUntil(driver.app.staticTexts["Save Filament as"], "exists == false", 10)
        driver.snapshot("73-01-marlin-filament")
        // Generic PLA again, which leaves the new filament, as the Klipper printer does not take it.
        driver.choosePreset(marlinFilament, "Generic PLA @System")
        driver.waitFor(driver.button("Generic PLA @System"))
        driver.closePage("Filament")
        defer {
            // The preset goes with its files, which the engine reads again at the next start.
            try? SettingsScenarioFiles.removeUserPreset("filament", marlinFilament)
            driver.app.terminate()
        }

        // Show unsupported presets: the presets the printer does not take, last, which cannot be picked.
        driver.openPreferences()
        driver.openPage("Developer")
        driver.setSwitch("Developer mode", false)
        driver.setSwitch("Show unsupported presets", true)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("show_unsupported_presets"), "true")
        driver.closePage("Preferences")
        driver.openSidebar()
        let selected = driver.button("Generic PLA")
        let current = "Generic PLA"
        driver.reveal(selected)
        driver.tap(selected)
        // PlaterPresetComboBox::update(): the unsupported presets last, in their group.
        let group = driver.text(containing: "Unsupported presets")
        driver.scrollList(below: driver.button("Generic PETG"), until: group)
        driver.waitFor(group)
        let marlin = driver.button(marlinFilament)
        // After those of the vendors whose printers an earlier test installed.
        if !marlin.waitForExistence(timeout: 3) { driver.scrollList(below: driver.button("Generic PETG"), until: marlin) }
        driver.waitFor(marlin)
        XCTAssertFalse(marlin.isEnabled, "An unsupported preset cannot be picked")
        driver.snapshot("73-02-unsupported-presets")
        driver.dismissSheet()
        XCTAssertTrue(driver.button(current).exists, "The filament is still \(current)")
        driver.openPreferences()
        driver.openPage("Developer")
        driver.setSwitch("Show unsupported presets", false)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("show_unsupported_presets"), "false")
        driver.closePage("Preferences")

        // The question about the unsaved project has Remember my choice; No without it keeps nothing.
        // A docked sidebar stays where Preferences left it, at its foot.
        driver.openSidebar()
        driver.sidebarToTop()
        driver.tapButton("File")
        driver.pickMenuItem("New Project")
        let remember = driver.app.switches["Remember my choice."]
        driver.waitFor(remember)
        driver.snapshot("73-03-unsaved-project")
        driver.tap(driver.button("No"))
        driver.waitUntil(remember, "exists == false", 10)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("save_project_choise") ?? "", "")
    }

    /// Row 75, slicing again after a change: the item and its seconds, which
    /// are off while it is; a change in the preview slices again by itself,
    /// one on Prepare only takes the slice away.
    @MainActor
    func testAutoSlice() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openPreferences()
        driver.openPage("Control")
        driver.setSwitch("Auto slice after changes", false)
        XCTAssertFalse(driver.fieldEnabled("Auto slice after changes"), "The seconds wait for the item")
        driver.setSwitch("Auto slice after changes", true)
        XCTAssertTrue(driver.fieldEnabled("Auto slice after changes"))
        XCTAssertEqual(try SettingsScenarioFiles.appValue("auto_slice_after_change"), "true")
        driver.snapshot("75-01-auto-slice")
        driver.closePage("Preferences")

        driver.slice()
        XCTAssertEqual(driver.layerCount(), 100)
        // In the preview, a change slices again after its second.
        driver.openSidebar()
        driver.chooseMode("Expert")
        driver.openPage("Quality")
        driver.setValue("Layer height", "0.3")
        driver.closeSidebar()
        let slider = driver.app.descendants(matching: .any)["Layer slider"]
        driver.waitUntil(slider, "value ENDSWITH '67'", 120)
        driver.snapshot("75-02-sliced-again")

        // On Prepare a change takes the slice away and slices nothing: the
        // Slice button, off while the G-code holds, stays on. (Showing Preview
        // slices again, as set_current_panel()'s do_reslice() does.)
        driver.showTab("Prepare")
        let sliceButton = driver.app.buttons["Slice plate"].firstMatch
        XCTAssertFalse(sliceButton.isEnabled, "The G-code holds")
        driver.openSidebar()
        driver.resetAllChanges()
        driver.closeSidebar()
        driver.waitUntil(sliceButton, "isEnabled == true", 10)
        Thread.sleep(forTimeInterval: 3)
        XCTAssertTrue(sliceButton.isEnabled, "No slice after a change on Prepare")
        XCTAssertTrue(driver.app.buttons["Prepare"].isSelected)
        driver.snapshot("75-03-not-sliced")

        driver.openPreferences()
        driver.openPage("Control")
        driver.setSwitch("Auto slice after changes", false)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("auto_slice_after_change"), "false")
    }

    /// Row 76, the units: Imperial shows the cube's size in inches and the
    /// slice's filament in inches and ounces; Metric puts back millimetres.
    @MainActor
    func testUnits() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openPreferences()
        driver.chooseValue("Units", "Imperial (in, oz)")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("use_inches"), "1")
        driver.closePage("Preferences")
        // Plater's object info: boost::format of the sizes in inches, six digits, as Orca shows them.
        driver.waitFor(driver.text(containing: "Size: 0.787402 x 0.787402 x 0.787402 in"))
        driver.snapshot("76-01-size-in-inches")
        driver.slice()
        driver.waitFor(driver.text(containing: " in"))
        XCTAssertTrue(driver.text(containing: "oz").exists, "The filament's weight in ounces")
        driver.snapshot("76-02-legend-in-inches")

        driver.showTab("Prepare")
        driver.openPreferences()
        driver.chooseValue("Units", "Metric (mm, g)")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("use_inches"), "0")
        driver.closePage("Preferences")
        driver.waitFor(driver.app.staticTexts["Size: 20 x 20 x 20 mm"])
    }

    /// Row 77, the camera: both items written; the same drags turn the view
    /// to the top without the free camera, and over the top with it.
    @MainActor
    func testCamera() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openPreferences()
        driver.openPage("Control")
        driver.setSwitch("Zoom to mouse position", false)
        driver.setSwitch("Use free camera", false)
        driver.closePage("Preferences")
        driver.orbitDownThenRight()
        driver.snapshot("77-01-bound-camera")

        driver.openPreferences()
        driver.openPage("Control")
        driver.setSwitch("Use free camera", true)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("use_free_camera"), "true")
        driver.closePage("Preferences")
        driver.orbitDownThenRight()
        driver.snapshot("77-02-free-camera")

        driver.openPreferences()
        driver.openPage("Control")
        driver.setSwitch("Use free camera", false)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("use_free_camera"), "false")
    }

    /// Row 78, FXAA and the frame rate: the items, the counter on Prepare and
    /// in the preview while the view turns with FXAA, and the same turn
    /// without FXAA, with no cap and with one. XCUITest reads the counter only
    /// once the view is still, so its rate while the view turns is read from a
    /// recording of the screen. The simulator draws OpenGL ES on the CPU, below
    /// a cap of 10 with FXAA on, so the cap is set to 4 where it shows.
    @MainActor
    func testFxaaAndFrameRate() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.addCube()
        driver.openPreferences()
        driver.openPage("Graphics")
        driver.setSwitch("FXAA post-processing", true)
        driver.setSwitch("Show FPS overlay", true)
        driver.setSpin("FPS cap", 10)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("opengl_fxaa_enabled"), "true")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("opengl_show_fps_overlay"), "true")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("opengl_fps_cap"), "10")
        driver.snapshot("78-01-graphics")
        driver.closePage("Preferences")

        let counter = driver.text(containing: "FPS: ")
        driver.waitFor(counter)
        driver.turnSlowly()
        driver.snapshot("78-02-counter-prepare")
        driver.slice()
        driver.waitFor(driver.text(containing: "FPS: "))
        driver.turnSlowly()
        driver.snapshot("78-03-counter-preview")

        // Without FXAA and with no cap: the same turn as fast as the view draws.
        driver.showTab("Prepare")
        driver.openPreferences()
        driver.openPage("Graphics")
        driver.setSwitch("FXAA post-processing", false)
        driver.setSpin("FPS cap", 0)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("opengl_fps_cap"), "0")
        driver.closePage("Preferences")
        driver.turnSlowly()
        driver.snapshot("78-04-counter-uncapped")

        // A cap of 4 holds the same turn to it.
        driver.openPreferences()
        driver.openPage("Graphics")
        driver.setSpin("FPS cap", 4)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("opengl_fps_cap"), "4")
        driver.closePage("Preferences")
        driver.turnSlowly()
        driver.snapshot("78-05-counter-capped")

        driver.openPreferences()
        driver.openPage("Graphics")
        driver.setSpin("FPS cap", 0)
        driver.setSwitch("Show FPS overlay", false)
        XCTAssertEqual(try SettingsScenarioFiles.appValue("opengl_fxaa_enabled"), "false")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("opengl_show_fps_overlay"), "false")
    }

    /// Row 80, the language: Orca's question, the name written, and the app in
    /// that language from its next start (iOS reads the per-app language as the
    /// app starts); then English again.
    @MainActor
    func testLanguage() throws {
        let driver = SettingsScenarioDriver(self)
        driver.launch()
        driver.openPreferences()
        driver.chooseLanguage(from: "English", to: "Русский", snapshot: "80-01-question")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("language"), "ru_RU")
        driver.snapshot("80-02-before-restart")

        driver.app.terminate()
        driver.launch(tab: "prepare")
        driver.waitFor(driver.app.buttons["Подготовка"], 30)
        driver.snapshot("80-03-russian")

        // English again, from the Russian Preferences, which ⌘P opens. The
        // simulator attaches its hardware keyboard with the first key typed.
        driver.app.typeKey(UITestRun.idleKey, modifierFlags: [])
        driver.app.typeKey("p", modifierFlags: .command)
        driver.waitFor(driver.button("Русский"))
        driver.chooseLanguage(from: "Русский", to: "English")
        XCTAssertEqual(try SettingsScenarioFiles.appValue("language"), "en_GB")
        driver.app.terminate()
        driver.launch(tab: "prepare")
        driver.waitFor(driver.app.buttons["Prepare"], 30)
        driver.snapshot("80-04-english")
    }
}

extension SettingsScenarioDriver {
    /// The item's switch, turned to `on` if it is not.
    func setSwitch(_ item: String, _ on: Bool) {
        if isOn(item) != on {
            toggle(item)
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertEqual(isOn(item), on, "\(item) is \(on ? "on" : "off")")
    }

    /// Drags the list that `anchor` is in up, until `target` shows.
    func scrollList(below anchor: XCUIElement, until target: XCUIElement) {
        waitFor(anchor)
        let frame = anchor.frame
        for _ in 0..<12 where !target.exists {
            drag(from: CGPoint(x: frame.midX, y: frame.midY + 120), to: CGPoint(x: frame.midX, y: frame.midY - 80))
            Thread.sleep(forTimeInterval: 0.4)
        }
    }

    /// A spin's value, which its arrows step to: SpinInput has no field to type in.
    /// The item's label carries its second title ("FPS cap, (0 = unlimited)").
    func setSpin(_ item: String, _ value: Int, file: StaticString = #filePath, line: UInt = #line) {
        let label = button(startingWith: item)
        reveal(label, file: file, line: line)
        let row = label.frame
        func inRow(_ element: XCUIElementSnapshot) -> Bool {
            abs(element.frame.midY - row.midY) < 22 && element.frame.minX >= row.maxX - 4
        }
        func shown() -> Int? {
            snapshots(.staticText).filter(inRow).compactMap { Int($0.label.split(separator: " ").first ?? "") }.first
        }
        for _ in 0..<300 {
            guard let current = shown() else {
                XCTFail("“\(item)” shows no value", file: file, line: line)
                return
            }
            if current == value { return }
            let arrow = current < value ? "Increase" : "Decrease"
            guard let button = snapshots(.button).first(where: { inRow($0) && $0.label == arrow }) else {
                XCTFail("“\(item)” has no \(arrow)", file: file, line: line)
                return
            }
            tap(at: CGPoint(x: button.frame.midX, y: button.frame.midY))
        }
        XCTFail("“\(item)” does not reach \(value)", file: file, line: line)
    }

    /// Closes the sheet on top with a swipe down its handle, or a tap above it on a tablet's popover.
    func dismissSheet() {
        if docked {
            // A popover goes with a tap beside it, on the canvas.
            tap(at: CGPoint(x: window.frame.width * 0.95, y: window.frame.height * 0.6))
        } else {
            // A sheet goes down with its handle; the list under it, scrolled, would take the drag to itself.
            let grabber = app.buttons["Sheet Grabber"].firstMatch
            let top = grabber.exists ? grabber.frame.midY : window.frame.height * 0.37
            drag(from: CGPoint(x: window.frame.midX, y: top), to: CGPoint(x: window.frame.midX, y: window.frame.height * 0.95))
        }
        Thread.sleep(forTimeInterval: 1)
    }

    /// Preferences, from the sidebar's action.
    func openPreferences() {
        openSidebar()
        let action = button("Preferences")
        reveal(action)
        tap(action)
        waitFor(app.navigationBars["Preferences"])
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// An item's combo box, set to `choice` from its menu.
    func chooseValue(_ item: String, _ choice: String, file: StaticString = #filePath, line: UInt = #line) {
        choose(item, choice, file: file, line: line)
    }

    /// Whether the row of `item` shows `text` in a field or a label of its control.
    func preferenceShows(_ item: String, _ text: String) -> Bool {
        let label = label(item)
        let row = label.frame
        return snapshots(.any).contains { element in
            abs(element.frame.midY - row.midY) < 22 && element.frame.minX >= row.maxX - 4
                && ((element.value as? String) == text || element.label == text || element.label.hasPrefix(text + " "))
        }
    }

    /// Whether the text field of the item's row may be edited.
    func fieldEnabled(_ item: String) -> Bool {
        let label = label(item)
        reveal(label)
        let row = label.frame
        return snapshots(.textField).first { abs($0.frame.midY - row.midY) < 22 && $0.frame.minX >= row.maxX - 4 }?.isEnabled ?? false
    }

    /// The language's combo box, from the language it shows to another, and the question's OK.
    func chooseLanguage(from current: String, to language: String, snapshot name: String? = nil) {
        let combo = button(current)
        reveal(combo)
        tap(combo)
        pickMenuItem(language)
        let alert = app.alerts.firstMatch
        waitFor(alert)
        if let name { snapshot(name) }
        // OK, the button that is not Cancel in the language shown.
        let ok = alert.buttons.allElementsBoundByIndex.first { !["Cancel", "Отмена"].contains($0.label) }
        ok?.tap()
        waitUntil(alert, "exists == false", 10)
        Thread.sleep(forTimeInterval: 1)
    }

    /// One finger down the 3D view, then to the right: the view turns over its
    /// top, and on with the free camera.
    /// One finger turns the view for some seconds, slowly enough for the
    /// counter's window of a second to measure the turning.
    func turnSlowly() {
        closeSidebar()
        let canvas = window.frame
        let y = canvas.height * 0.45
        // Right of a tablet's docked sidebar; four seconds across.
        let from = canvas.width * 0.4, to = canvas.width * 0.9
        drag(from: CGPoint(x: from, y: y), to: CGPoint(x: to, y: y), velocity: XCUIGestureVelocity((to - from) / 4))
        Thread.sleep(forTimeInterval: 1)
    }

    func orbitDownThenRight() {
        closeSidebar()
        let canvas = window.frame
        let x = canvas.midX
        let y = canvas.height * 0.45
        drag(from: CGPoint(x: x, y: y - 120), to: CGPoint(x: x, y: y + 200), velocity: .slow)
        drag(from: CGPoint(x: x - 120, y: y), to: CGPoint(x: x + 120, y: y), velocity: .slow)
        Thread.sleep(forTimeInterval: 1)
    }
}

extension SettingsScenarioFiles {
    /// Deletes the files of a user preset of `kind` (filament, process, machine).
    static func removeUserPreset(_ kind: String, _ name: String) throws {
        let folder = try appContainer().appendingPathComponent("Library/Application Support/orca/data/user/default/\(kind)")
        for suffix in [".json", ".info"] {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name + suffix))
        }
    }

    /// An item of OrcaSlicer.conf's "app" section as Orca writes it: a JSON
    /// boolean as "true" or "false"; nil for none.
    static func appValue(_ key: String) throws -> String? {
        guard let value = try appConfig()[key] else { return nil }
        if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue ? "true" : "false"
        }
        return "\(value)"
    }
}

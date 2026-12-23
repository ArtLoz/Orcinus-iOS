import XCTest

/// Stage M9's integration with iOS, as the Android version's MainActivity
/// takes the files another app opens with it or shares with it (its VIEW and
/// SEND filters): a model opened with the app, or shared to it from the Files
/// app, opens on the plate of the Prepare tab, selected, as one handed over at
/// launch does (OpenUITests). The tests go in their order: the first launches
/// the app with the file, on a fresh install, so the Setup Wizard comes first.
final class IntegrationScenarios: XCTestCase {
    @MainActor private var app: XCUIApplication { XCUIApplication() }
    /// The Files app, which shares the model.
    @MainActor private var files: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp") }

    override func setUp() {
        continueAfterFailure = false
    }

    /// A file of On My iPhone opened with the app while it is not running:
    /// the app starts with it (the scene's connection options), and opens it
    /// once a printer is set up.
    @MainActor
    func test1AFileOpenedWithTheAppLaunchesItWithTheModel() throws {
        let name = "m9-launched-cube.obj"
        let file = try XCTUnwrap(M9Files.put(URL(fileURLWithPath: Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj")), as: name))
        defer { M9Files.remove(name) }
        app.terminate()
        app.open(file)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60), "The file launches the app")
        app.ready()
        m9ExpectOnThePlate(name)
        m9Snapshot("m9-open-1-launched")
    }

    /// A file opened with the app while it runs: the window takes it
    /// (scene(_:openURLContexts:)), as MainActivity's onNewIntent().
    @MainActor
    func test2AFileOpenedWithTheRunningAppOpensOnThePlate() throws {
        let name = "m9-opened-cube.obj"
        let file = try XCTUnwrap(M9Files.put(URL(fileURLWithPath: Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj")), as: name))
        defer { M9Files.remove(name) }
        app.launch()
        app.ready()
        let home = app.buttons["Home"]
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        home.tap()
        app.open(file)
        m9ExpectOnThePlate(name)
        m9Snapshot("m9-open-2-opened")
    }

    /// "Open in": the Files app's Share of a model in On My iPhone, and the
    /// app among the share sheet's apps. The app comes to the front with the
    /// model on its plate, selected, as load_model_objects() leaves it.
    @MainActor
    func test3AModelSharedFromTheFilesAppOpensOnThePlate() throws {
        let name = "m9-shared-cube.obj"
        let fixture = URL(fileURLWithPath: Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj"))
        XCTAssertNotNil(M9Files.put(fixture, as: name), "The model is put into On My iPhone")
        defer { M9Files.remove(name) }

        app.launch()
        app.ready()
        XCTAssertTrue(app.buttons["Prepare"].waitForExistence(timeout: 30))

        files.launch()
        let cell = try m9FileCell(name)
        m9Snapshot("m9-open-3-files")
        cell.press(forDuration: 1.2)
        let share = files.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10), "The file's menu has Share")
        share.tap()
        let orcinus = m9ShareSheetApp("Orcinus")
        m9Snapshot("m9-open-4-share-sheet")
        orcinus.tap()

        // The app comes to the front with the model on the Prepare tab, selected.
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "The app comes to the front")
        m9ExpectOnThePlate(name)
        m9Snapshot("m9-open-5-shared")
    }

    /// A slice goes on while the app is left for the Home Screen, as the
    /// slicing service goes on with its notification: on iOS 26 the system
    /// shows its progress ("Slicing: 20mm_cube") while it runs it
    /// (ContinuedWork), which the test reports, as a simulator may not run it.
    @MainActor
    func test4ASliceGoesOnOnceTheAppIsLeft() throws {
        let app = self.app
        app.launchArguments = ["-OrcinusOpen", Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj")]
        app.launch()
        app.ready()
        m9ExpectOnThePlate("20mm_cube.obj")
        let slice = app.buttons["Slice plate"]
        slice.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let progress = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Slicing'")).firstMatch
        let shown = progress.waitForExistence(timeout: 15)
        print("M9: the system shows the slice's progress: \(shown)\(shown ? " (\(progress.label))" : "")")
        m9Snapshot("m9-background-1-home-screen")
        app.activate()
        // The slice has gone through: the workspace shows its preview.
        let preview = app.buttons["Preview"]
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: preview)
        waitForExpectations(timeout: 120)
        m9Snapshot("m9-background-2-sliced")
    }

    /// Files dragged from the Files app's window beside the app's (Windowed
    /// Apps, iPadOS 26), as PlaterDropTarget takes them: dropped on the Home
    /// tab, a model opens on the Prepare tab; dropped on the 3D view, it
    /// joins the plate.
    @MainActor
    func test5FilesDroppedOnTheWindowAndOnTheCanvasLoad() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "A phone shows one app at a time")
        let names = ["m9-dropped-home.obj", "m9-dropped-canvas.obj"]
        for name in names {
            XCTAssertNotNil(M9Files.put(URL(fileURLWithPath: Fixtures.path("upstream/OrcaSlicer/tests/data/20mm_cube.obj")), as: name))
        }
        defer { names.forEach(M9Files.remove) }
        let app = self.app
        app.launch()
        app.ready()
        let home = app.buttons["Home"]
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        home.tap()
        XCTAssertTrue(home.isSelected)

        // Both apps become windows: a full screen one leaves as another app comes. The Files app's,
        // the smaller, lies over the app's, which shows around it.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let screen = springboard.windows.firstMatch
        func resize(_ app: String, _ corner: CGVector) throws {
            let grabber = springboard.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier == 'resize-grabber' AND label ENDSWITH %@", app)).firstMatch
            try XCTSkipUnless(grabber.waitForExistence(timeout: 10), "Settings > Multitasking & Gestures > Windowed Apps shows windows side by side")
            grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).press(
                forDuration: 0.2,
                thenDragTo: screen.coordinate(withNormalizedOffset: corner),
                withVelocity: .slow,
                thenHoldForDuration: 0.5
            )
        }
        try resize("Orcinus", CGVector(dx: 0.97, dy: 0.95))
        // Not launch(): the window of a Files app ended and started again stays black in the simulator.
        files.activate()
        try resize("Files", CGVector(dx: 0.9, dy: 0.5))
        m9Snapshot("m9-drop-1-windows")
        // The buttons of a window (close, minimize, resize) lie beside the first tab, not over it.
        XCTAssertGreaterThan(home.frame.minX - app.windows.firstMatch.frame.minX, 40, "Home starts after the window's buttons")

        for (name, tab) in zip(names, ["Home", "Prepare"]) {
            XCTAssertTrue(app.buttons[tab].isSelected, "The app shows \(tab)")
            try m9FileCell(name).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(
                forDuration: 1.0,
                thenDragTo: screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)),
                withVelocity: .slow,
                thenHoldForDuration: 1.0
            )
            m9ExpectOnThePlate(name)
            m9Snapshot("m9-drop-2-on-\(tab)")
        }

        // Both windows full screen again, as the other scenarios have them.
        try resize("Files", CGVector(dx: 1, dy: 1))
        app.activate()
        try resize("Orcinus", CGVector(dx: 1, dy: 1))
        expectation(for: NSPredicate { _, _ in app.windows.firstMatch.frame.height == screen.frame.height }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        XCTAssertLessThan(home.frame.minX, 8, "Without the window's buttons Home starts at the edge")
        m9Snapshot("m9-drop-3-full-screen")
    }

    /// The model `name` is on the plate of the Prepare tab, selected, and the plate can be sliced.
    @MainActor
    private func m9ExpectOnThePlate(_ name: String) {
        let selected = app.staticTexts.matching(NSPredicate(format: "label == %@", "Object name: \(name)")).firstMatch
        if !selected.waitForExistence(timeout: 120) { m9Snapshot("m9-open-missing-\(name)") }
        XCTAssertTrue(selected.exists, "\(name) is on the plate, selected")
        XCTAssertTrue(app.buttons["Prepare"].isSelected, "The model opens on the Prepare tab")
        let slice = app.buttons["Slice plate"]
        XCTAssertTrue(slice.waitForExistence(timeout: 30))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: slice)
        waitForExpectations(timeout: 60)
    }

    // MARK: Helpers

    /// The hittable cell of `name` in the Files app's On My iPhone (On My iPad).
    @MainActor
    private func m9FileCell(_ name: String) throws -> XCUIElement {
        // Browse, then the device's own storage.
        let browse = files.buttons["Browse"].firstMatch
        if browse.waitForExistence(timeout: 10) && browse.isHittable { browse.tap() }
        for _ in 0..<3 {
            let device = files.descendants(matching: .any)
                .matching(NSPredicate(format: "label == 'On My iPhone' OR label == 'On My iPad'"))
                .allElementsBoundByIndex.first { $0.isHittable }
            if let device {
                device.tap()
                break
            }
            // The sidebar or the Browse page shows the locations one level up.
            let back = files.navigationBars.buttons.element(boundBy: 0)
            if back.exists && back.isHittable { back.tap() }
            Thread.sleep(forTimeInterval: 1)
        }
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            let cells = files.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", (name as NSString).deletingPathExtension))
                .allElementsBoundByIndex.filter { $0.isHittable }
            if let cell = cells.first { return cell }
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }
        print(files.debugDescription)
        XCTFail("The Files app lists \(name) in On My iPhone")
        throw M9Missing()
    }

    /// The app named `name` in the share sheet's row of apps, scrolled into sight.
    @MainActor
    private func m9ShareSheetApp(_ name: String) -> XCUIElement {
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline {
            let found = files.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name))
                .allElementsBoundByIndex.first { $0.isHittable }
            if let found { return found }
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }
        // The apps row scrolls sideways; the app may be further along, or under "More".
        let more = files.descendants(matching: .any).matching(NSPredicate(format: "label == 'More'")).allElementsBoundByIndex.first { $0.isHittable }
        more?.tap()
        let listed = files.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
        if !listed.waitForExistence(timeout: 10) { print(files.debugDescription) }
        XCTAssertTrue(listed.exists, "The share sheet lists \(name)")
        return listed
    }

    @MainActor
    private func m9Snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.drawnScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// An element a scenario looked for is not there.
struct M9Missing: Error {}

/// The files of "On My iPhone" in the simulator: the Files app's local
/// storage, a folder of the device's data, which the test runner writes.
enum M9Files {
    static var onThisDevice: URL? {
        guard let data = ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] else { return nil }
        let groups = URL(fileURLWithPath: data).appendingPathComponent("Containers/Shared/AppGroup")
        let manager = FileManager.default
        for group in (try? manager.contentsOfDirectory(at: groups, includingPropertiesForKeys: nil)) ?? [] {
            let metadata = group.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard let plist = NSDictionary(contentsOf: metadata),
                  plist["MCMMetadataIdentifier"] as? String == "group.com.apple.FileProvider.LocalStorage" else { continue }
            let storage = group.appendingPathComponent("File Provider Storage")
            try? manager.createDirectory(at: storage, withIntermediateDirectories: true)
            return storage
        }
        return nil
    }

    @discardableResult
    static func put(_ source: URL, as name: String) -> URL? {
        guard let storage = onThisDevice else { return nil }
        let target = storage.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: target)
        return (try? FileManager.default.copyItem(at: source, to: target)) != nil ? target : nil
    }

    static func remove(_ name: String) {
        guard let storage = onThisDevice else { return }
        try? FileManager.default.removeItem(at: storage.appendingPathComponent(name))
    }
}

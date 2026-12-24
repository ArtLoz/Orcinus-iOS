import XCTest

/// The pictures of the App Store's page (scripts/store-screenshots.sh): the app
/// itself, with the models OrcaSlicer ships, on the printer the pictures of the
/// Google Play page show. Not a check: it is skipped unless the script names the
/// language of the pictures in ORCINUS_STORE_LANGUAGE.
final class StoreScreenshots: M7ScenarioCase {
    @MainActor
    private func language() throws -> String {
        try XCTUnwrap(ProcessInfo.processInfo.environment["ORCINUS_STORE_LANGUAGE"].map { $0.isEmpty ? nil : $0 } ?? nil)
    }

    /// The Setup Wizard gone through and the Creality K2 Plus selected, in English,
    /// as the other scenarios do it: the pictures of each language start from it.
    @MainActor
    func test1SetUp() throws {
        try XCTSkipIf((try? language()) == nil, "Run by scripts/store-screenshots.sh")
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.mcSelectPrinter(.k2Plus)
    }

    @MainActor
    func test2Pictures() throws {
        guard let language = try? language() else { throw XCTSkip("Run by scripts/store-screenshots.sh") }
        let words = StoreWords(language)
        let models = "upstream/OrcaSlicer/resources/handy_models/"
        let steps = StoreSteps(self, words)
        XCUIDevice.shared.orientation = steps.tablet ? .landscapeLeft : .portrait

        steps.launch(language, open: [Fixtures.path(models + "3DBenchy.drc"), Fixtures.path(models + "OrcaCube_v2.drc")])
        steps.arrange()
        steps.turnCamera()
        steps.shot("1-prepare")

        steps.slice()
        // A tablet's legend stands over the canvas: folded for the first picture, open for the next.
        if steps.tablet { steps.touchLegendSummary() }
        steps.turnCamera()
        steps.shot("2-preview")
        if steps.tablet { steps.touchLegendSummary() }
        steps.dragLayers(to: 0.35)
        steps.shot("3-layers")
        if !steps.tablet {
            steps.pullLegend()
            steps.shot("4-legend")
            steps.app.buttons[words("Prepare")].tap()
            steps.openSidebar()
            steps.shot("5-sidebar")
        }
    }
}

/// The app's words in the pictures' language, from the translations the app is built with.
struct StoreWords {
    private let words: [String: String]

    init(_ language: String) {
        let files = FileManager.default
        var words: [String: String] = [:]
        for module in ["app", "core/ui"] + ["about", "device", "objecttable", "preferences", "prepare", "preview", "settings", "setup", "sidebar"].map({ "feature/" + $0 }) {
            let path = { (language: String) in Fixtures.path("\(module)/Resources/\(language).lproj/Localizable.strings") }
            guard files.fileExists(atPath: path("en")),
                  let english = NSDictionary(contentsOfFile: path("en")) as? [String: String],
                  let translated = NSDictionary(contentsOfFile: path(language)) as? [String: String] else { continue }
            for (key, word) in english where words[word] == nil { words[word] = translated[key] }
        }
        self.words = words
    }

    /// The translation of an English text of the app; the text itself where it has none.
    func callAsFunction(_ english: String) -> String { words[english] ?? english }
}

/// The steps between the pictures, by the words of their language.
@MainActor
final class StoreSteps {
    let app = XCUIApplication()
    private let words: StoreWords
    private unowned let test: XCTestCase
    let tablet = UIDevice.current.userInterfaceIdiom == .pad

    init(_ test: XCTestCase, _ words: StoreWords) {
        self.test = test
        self.words = words
    }

    private var window: XCUIElement { app.windows.firstMatch }

    func launch(_ language: String, open files: [String]) {
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-OrcinusTab", "prepare", "-OrcinusOpen"] + files
        app.launch()
        app.splashScreenGone()
        Thread.sleep(forTimeInterval: 12)
        // What the start asks: the backup of an earlier run, or whether the files are one object.
        let no = app.buttons[words("No")].firstMatch
        for _ in 0..<3 where no.waitForExistence(timeout: 5) {
            no.tap()
            Thread.sleep(forTimeInterval: 8)
        }
    }

    /// Turns the camera with a finger on the bed, clear of the models, and brings it near with a pinch.
    ///
    /// No nearer: the simulator's software renderer loses the depth of triangles far
    /// larger than the screen, and shows the bed's black underside through its top.
    func turnCamera() {
        let frame = window.frame
        let zoom = tablet ? 1.12 : 1.15
        let turn = CGVector(dx: tablet ? -52 : -46, dy: 0)
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let start = CGVector(dx: frame.width * (tablet ? 0.78 : 0.3), dy: frame.height * 0.32)
        origin.withOffset(start).press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: start.dx + turn.dx, dy: start.dy + turn.dy)))
        Thread.sleep(forTimeInterval: 1)
        window.pinch(withScale: zoom, velocity: 1)
        Thread.sleep(forTimeInterval: 1.5)
    }

    func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1.5)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.drawnScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }

    private func touch(_ element: XCUIElement) {
        let frame = element.frame
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
    }

    /// The last button of that label in the window: the tabs behind keep their pages.
    private func button(_ english: String, _ timeout: TimeInterval = 20) -> XCUIElement {
        let query = app.buttons.matching(NSPredicate(format: "label == %@", words(english)))
        let bounds = window.frame
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let found = query.allElementsBoundByIndex.last(where: { $0.exists && !$0.frame.isEmpty && bounds.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }) { return found }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return query.firstMatch
    }

    func arrange() {
        touch(button("Arrange all objects"))
        let arrange = button("Arrange")
        XCTAssertTrue(arrange.waitForExistence(timeout: 10), "The arrange options show")
        arrange.tap()
        Thread.sleep(forTimeInterval: 4)
        if arrange.exists { touch(button("Arrange all objects")) }
        Thread.sleep(forTimeInterval: 2)
    }

    func slice() {
        let slice = button("Slice plate")
        XCTAssertTrue(slice.exists, "The Slice button shows")
        touch(slice)
        let slider = app.descendants(matching: .any)[words("Layer slider")]
        XCTAssertTrue(slider.waitForExistence(timeout: 400), "The preview shows the toolpaths")
        Thread.sleep(forTimeInterval: 8)
    }

    /// The top layer shown, brought to this share of the slider's height.
    func dragLayers(to share: CGFloat) {
        let frame = app.descendants(matching: .any)[words("Layer slider")].firstMatch.frame
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: frame.midX, dy: frame.minY + 6))
            .press(forDuration: 0.2, thenDragTo: origin.withOffset(CGVector(dx: frame.midX, dy: frame.maxY - frame.height * share)))
        Thread.sleep(forTimeInterval: 3)
    }

    /// Folds or unfolds a tablet's legend with its summary.
    func touchLegendSummary() {
        let summary = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", words("Print time"))).firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 10), "The legend has its summary")
        touch(summary)
        Thread.sleep(forTimeInterval: 1.5)
    }

    func pullLegend() {
        let save = button("Save G-code")
        let origin = window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: window.frame.midX, dy: save.frame.maxY + 14))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: window.frame.midX, dy: window.frame.height * 0.15)))
        Thread.sleep(forTimeInterval: 2)
    }

    func openSidebar() {
        touch(button("Expand sidebar"))
        Thread.sleep(forTimeInterval: 2)
    }
}

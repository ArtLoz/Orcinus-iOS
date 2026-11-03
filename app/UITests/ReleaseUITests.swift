import XCTest

/// What a release build is checked for besides SliceUITests' slice of the test
/// cube (docs/release.md), run with `-configuration Release`: the About page of
/// a release, whose version has no "-debug", and the third-party components it
/// lists, from the engine's libraries to the Swift packages the app links.
final class ReleaseUITests: PlateScenarioCase {
    @MainActor
    func testTheAboutPageOfAReleaseListsTheThirdPartyComponents() throws {
        let app = launchPrepare()
        openSidebar(app)
        let about = app.buttons["About"]
        scroll(app, to: about)
        about.tap()
        expect(app.navigationBars["About"], 5, "The About page opens")
        let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version '")).firstMatch
        expect(version, 5, "The page tells the version")
        XCTAssertFalse(version.label.hasSuffix("-debug"), "A release does not say debug: \(version.label)")
        snapshot("release-1-about")

        let thirdParty = row(app, "Third-party components")
        scroll(app, to: thirdParty)
        snapshot("release-2-about-bottom")
        thirdParty.tap()
        expect(app.navigationBars["Third-party components"], 5, "The list of components opens")
        Thread.sleep(forTimeInterval: 1)
        snapshot("release-3-components")
        // glad's notice, which only the iOS list has. Its page shows two licenses
        // one after the other: glad's own text must follow the Apache License,
        // not repeat it.
        let glad = row(app, "glad (OpenGL ES loader)")
        scroll(app, to: glad)
        glad.tap()
        let spdx = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'SPDX-License-Identifier: (WTFPL OR CC0-1.0) AND Apache-2.0'")).firstMatch
        scroll(app, to: spdx)
        XCTAssertTrue(spdx.exists && spdx.isHittable, "glad's notice shows its license")
        snapshot("release-4-glad")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        expect(app.navigationBars["Third-party components"], 5, "Back on the list")

        // The engine's, the web page's and the Swift packages' components, in the
        // list's order (by name): it makes rows as they come into view.
        for name in ["Firebase Apple SDK", "Google Analytics for Firebase (GoogleAppMeasurement)", "jQuery", "Nanopb",
                     "OpenSSL (libcrypto)", "OrcaSlicer", "Swift Collections"] {
            let component = row(app, name)
            scroll(app, to: component)
            XCTAssertTrue(component.exists && component.isHittable, "\(name) is listed")
        }
        snapshot("release-5-components-end")
    }

    /// A row of the About pages, by the text it starts with.
    @MainActor
    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// Drags the page up or down until `element` can be touched.
    @MainActor
    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        let window = app.windows.firstMatch
        for _ in 0..<40 where !(element.exists && element.isHittable) {
            let down = element.exists && element.frame.minY < window.frame.midY
            let from = CGVector(dx: 0.3, dy: down ? 0.3 : 0.8), to = CGVector(dx: 0.3, dy: down ? 0.6 : 0.3)
            window.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: to))
        }
    }
}

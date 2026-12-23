import XCTest

// The interface changes of the Android version's 0.1.1 in the simulator, each
// with a screenshot and a close-up of what changed: a collapsed notification's
// "..More" after its text, the View menu's camera views in one row, a menu
// without icons, the About page, and the collapsed sheet of the slice preview.

/// The notification, the File menu and the About page, on Prepare.
final class SyncUIPlateScenarios: PlateScenarioCase {
    /// A notification of more than six lines shows its first two, the second
    /// ending in "..More" right after its text, its last whole character before
    /// the link (Android 7e6e2101, 94bb8feb): Orca's error of an object over the
    /// bed's edge. "More" shows it whole.
    @MainActor
    func testACollapsedNotificationEndsInMoreAfterItsText() throws {
        let app = launchPrepare()
        addTestCube(app)
        tool(app, "Move")
        type(positionFields(app, "Position")[0], "245")
        let outside = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'laid over the boundary of plate'")).firstMatch
        expect(outside, 10, "Orca's message of an object over the bed's edge")
        app.buttons["Done"].tap()
        let more = app.buttons["More"]
        expect(more, 5, "The message is collapsed and ends in More")
        Thread.sleep(forTimeInterval: 1)
        snapshot("su-1-collapsed-notification")
        suCloseUp("su-1-collapsed-notification-close", around: more.frame, width: 380, height: 120)
        // "..More" stands on the second line, inside the notification.
        let error = app.staticTexts["Error:"]
        XCTAssertTrue(error.exists, "The message's first line")
        XCTAssertGreaterThan(more.frame.minY, error.frame.minY, "More stands under the first line")
        more.tap()
        wait(until: "exists == false", more, 5, "More shows the whole message")
        Thread.sleep(forTimeInterval: 1)
        snapshot("su-2-whole-notification")
        suCloseUp("su-2-whole-notification-close", around: error.frame, width: 380, height: 260, below: true)
    }

    /// The sidebar's File menu has neither icons nor check marks (Android
    /// b175c52c): iOS's menu draws its items without an empty column before them.
    @MainActor
    func testTheFileMenuHasNoEmptyIconColumn() throws {
        let app = launchPrepare()
        openSidebar(app)
        app.buttons["File"].firstMatch.tap()
        let item = app.buttons["New Project"]
        expect(item, 5, "The File menu opens")
        Thread.sleep(forTimeInterval: 1)
        snapshot("su-3-file-menu")
        suCloseUp("su-3-file-menu-close", around: item.frame, width: 360, height: 360, below: true)
        // Closed by a touch at the right edge, beside it: the simulator may raise its keyboard under a menu.
        canvasPoint(app, CGPoint(x: app.windows.firstMatch.frame.maxX - 6, y: app.windows.firstMatch.frame.height * 0.3)).tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 5), "The File menu closes")
    }

    /// The About page: the version of a debug build marked as one (Android
    /// 87911cc0), and no "Rate" or "Share" while the app has no store page
    /// (Android 76bb799c: AppInfo.storeUrl is nil on iOS).
    @MainActor
    func testTheAboutPageMarksADebugBuildAndHasNoStoreRows() throws {
        let app = launchPrepare()
        openSidebar(app)
        let about = app.buttons["About"]
        let window = app.windows.firstMatch
        for _ in 0..<15 where !(about.exists && about.isHittable) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)))
        }
        about.tap()
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 5), "The About page opens")
        let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version '")).firstMatch
        expect(version, 5, "The page tells the version")
        XCTAssertTrue(version.label.hasSuffix("-debug"), "A debug build says so: \(version.label)")
        XCTAssertFalse(app.buttons["Rate on Google Play"].exists, "No store page to rate the app on")
        XCTAssertFalse(app.buttons["Share the app"].exists, "No store page to share")
        snapshot("su-4-about")
        app.navigationBars["About"].buttons.firstMatch.tap()
    }
}

/// The View menu's camera views.
final class SyncUICanvasScenarios: CanvasMenuScenarioCase {
    /// The seven camera views stand in one row that scrolls sideways (Android
    /// e446b028), and the radio buttons of the projection stand where the
    /// switch rows' text starts.
    @MainActor
    func testTheViewMenusCameraViewsStandInOneRow() throws {
        launchOnPrepare()
        openViewMenu()
        let views = ["Default View", "Top", "Bottom", "Front", "Rear", "Left", "Right"]
        let first = app.buttons["Default View"].frame
        for view in views {
            XCTAssertEqual(app.buttons[view].firstMatch.frame.midY, first.midY, accuracy: 2, "\(view) stands in the row of the views")
        }
        Thread.sleep(forTimeInterval: 1)
        snapshot("su-5-view-menu")
        suCloseUp("su-5-view-menu-close", around: first, width: 420, height: 220, below: true, from: -16)
        // A finger drags the row to its last view.
        let right = app.buttons["Right"].firstMatch
        // The menu's right edge: a phone's sheet, a tablet's drop-down.
        let edge = app.buttons["Use Perspective View"].frame.maxX
        for _ in 0..<3 where right.frame.maxX > edge - 8 {
            app.buttons["Rear"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.buttons["Top"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertLessThanOrEqual(right.frame.maxX, edge - 8, "The row scrolls to Right")
        XCTAssertLessThan(app.buttons["Default View"].frame.minX, first.minX, "Default View scrolls away")
        XCTAssertTrue(app.buttons["Use Perspective View"].exists, "The menu stays open")
        snapshot("su-6-view-menu-scrolled")
        closeViewMenu()
    }
}

/// The collapsed sheet of the slice preview.
final class SyncUIPreviewScenarios: M7ScenarioCase {
    /// Collapsed, the preview's sheet shows its handle on top, the print
    /// actions, and the whole summary under them, above the home indicator
    /// (Android ebed3e11).
    @MainActor
    func testTheCollapsedPreviewSheetShowsTheWholeSummary() throws {
        let steps = M7Steps(self)
        steps.launch()
        steps.waitForTools()
        steps.addCube()
        steps.slicePlate()
        Thread.sleep(forTimeInterval: 1)
        steps.shot("su-7-preview-collapsed")
        let window = steps.window.frame
        if steps.legendBeside { return }
        let save = steps.app.buttons["Save G-code"]
        XCTAssertTrue(save.exists, "The print actions")
        let time = steps.app.staticTexts["Print time"]
        XCTAssertTrue(time.exists, "The summary")
        XCTAssertGreaterThan(time.frame.minY, save.frame.maxY, "The summary stands under the print actions")
        XCTAssertLessThan(time.frame.maxY, window.maxY - 20, "The whole summary shows, above the home indicator")
        suCloseUp("su-7-preview-collapsed-close", around: save.frame, width: window.width, height: window.maxY - save.frame.minY + 40, below: true, from: -save.frame.minX)

        // The handle moves the sheet: up, the legend shows under the summary; down, the summary alone again.
        let collapsed = save.frame.minY
        let origin = steps.window.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: window.midX, dy: save.frame.minY - 12))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: window.midX, dy: window.height * 0.15)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(save.frame.minY, collapsed - 100, "The sheet expands")
        steps.shot("su-8-preview-expanded")
        origin.withOffset(CGVector(dx: window.midX, dy: save.frame.minY - 12))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: window.midX, dy: window.height * 0.98)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(save.frame.minY, collapsed, accuracy: 4, "The handle collapses the sheet")
        // Expanded again by the print actions' row, and let down by it.
        origin.withOffset(CGVector(dx: window.midX, dy: save.frame.midY))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: window.midX, dy: window.height * 0.15)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(save.frame.minY, collapsed - 100, "The print actions' row expands the sheet")
        origin.withOffset(CGVector(dx: window.midX, dy: save.frame.midY))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: window.midX, dy: window.height * 0.98)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(save.frame.minY, collapsed, accuracy: 4, "The print actions' row collapses the sheet")
        steps.shot("su-9-preview-collapsed-again")
    }
}

// MARK: - Close-ups

extension XCTestCase {
    /// A part of the screen, `width` × `height` points: centred on `rect`, or,
    /// `below`, from its top; `from` points left of its left edge.
    @MainActor
    func suCloseUp(_ name: String, around rect: CGRect, width: CGFloat, height: CGFloat, below: Bool = false, from left: CGFloat? = nil) {
        let screenshot = XCUIScreen.main.drawnScreenshot()
        let image = screenshot.image
        let scale = image.scale
        let x = left.map { rect.minX + $0 } ?? rect.midX - width / 2
        let y = below ? rect.minY - 20 : rect.midY - height / 2
        let area = CGRect(x: x * scale, y: y * scale, width: width * scale, height: height * scale)
            .intersection(CGRect(x: 0, y: 0, width: image.size.width * scale, height: image.size.height * scale))
        guard let cropped = image.cgImage?.cropping(to: area) else { return }
        let attachment = XCTAttachment(image: UIImage(cgImage: cropped, scale: scale, orientation: .up))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

import UIKit
import XCTest

/// The large model of Android 0.1.1's render changes (821a3832 to d32cdc9f),
/// which the Android version checked by hand on a phone with a model of four
/// million triangles: a sphere of about two million triangles opens, a touch
/// selects it, a finger turns the view, the plate slices, and a finger turns
/// the slice preview. The scenario writes the sphere itself, under the
/// repository's build/large-models, and attaches how long each step took (and
/// when, as seconds since 1970, to line up with what is measured outside the
/// app, such as its memory or a recording of the screen). It takes about two
/// minutes in the simulator.
///
/// LARGE_MODEL_SEGMENTS in the runner's environment (xcodebuild passes
/// TEST_RUNNER_LARGE_MODEL_SEGMENTS on) changes the sphere's segments around:
/// it has about their square in triangles.
final class LargeModelScenarios: PlateScenarioCase {
    @MainActor
    func testALargeModelShowsAnswersATouchAndSlices() throws {
        let segments = Int(ProcessInfo.processInfo.environment["LARGE_MODEL_SEGMENTS"] ?? "") ?? 1414
        let model = try LargeSphere.file(segments: segments)
        var timings: [String] = ["model \(model.lastPathComponent): \(LargeSphere.triangles(segments)) triangles"]
        func record(_ step: String, since start: Date) {
            let line = String(format: "%@: %.1f s (ended at %.1f)", step, Date().timeIntervalSince(start), Date().timeIntervalSince1970)
            timings.append(line)
            attach("large-\(timings.count)", line)
        }

        // A first launch sets the app up; the model comes on the next, as another app hands it over.
        launchPrepare().terminate()
        let app = XCUIApplication()
        app.launchArguments = ["-OrcinusTab", "prepare", "-OrcinusOpen", model.path]
        let launched = Date()
        timings.append(String(format: "launched at %.1f", launched.timeIntervalSince1970))
        app.launch()
        app.splashScreenGone()
        let sliceButton = app.buttons["Slice plate"]
        expect(sliceButton, 120, "The Prepare tab shows")
        wait(until: "isEnabled == true", sliceButton, 600, "The engine reads the model")
        record("the engine has the model", since: launched)
        var drawn: PlateScreen.Found?
        let deadline = Date().addingTimeInterval(600)
        while drawn == nil && Date() < deadline {
            drawn = PlateScreen.capture(app).find(.object).flatMap { $0.bounds.width > 40 ? $0 : nil }
            if drawn == nil { Thread.sleep(forTimeInterval: 0.5) }
        }
        let sphere = try XCTUnwrap(drawn, "The 3D view draws the sphere")
        record("the 3D view draws it", since: launched)
        snapshot("large-1-shown")

        // A touch on empty space, then on the sphere, which selects it.
        let bed = try XCTUnwrap(PlateScreen.capture(app).find(.bed), "The bed is drawn")
        let size = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Size: '")).firstMatch
        var touched = Date()
        canvasPoint(app, emptyBedPoint(bed, away: sphere.bounds)).tap()
        wait(until: "exists == false", size, 120, "A touch on empty space deselects")
        record("a touch on empty space deselects", since: touched)
        touched = Date()
        canvasPoint(app, sphere.center).tap()
        expect(size, 120, "A touch on the sphere selects it")
        record("a touch on the sphere selects it", since: touched)
        attach("large-size", size.label)
        snapshot("large-2-selected")

        // A finger turns the view slowly, four seconds across: on the bed under
        // the sphere, which it would move, right of a tablet's legend.
        let window = app.windows.firstMatch.frame
        func turn(_ name: String) {
            let y = min(sphere.bounds.maxY + 40, window.height * 0.6)
            let from = CGPoint(x: window.width * 0.5, y: y), to = CGPoint(x: window.width * 0.85, y: y)
            let started = Date()
            timings.append(String(format: "%@ starts at %.1f", name, started.timeIntervalSince1970))
            canvasPoint(app, from).press(forDuration: 0.05, thenDragTo: canvasPoint(app, to), withVelocity: XCUIGestureVelocity((to.x - from.x) / 4), thenHoldForDuration: 0.2)
            record(name, since: started)
        }
        canvasPoint(app, emptyBedPoint(bed, away: sphere.bounds)).tap()
        wait(until: "exists == false", size, 120)
        turn("turning the view in Prepare")
        Thread.sleep(forTimeInterval: 2)
        snapshot("large-3-turned")

        // The slice, and the preview turned the same way.
        let sliced = Date()
        let layers = slice(app, timeout: 1800)
        record("the slice and its preview (layers \(layers ?? "none"))", since: sliced)
        Thread.sleep(forTimeInterval: 3)
        snapshot("large-4-preview")
        // While it turns the print is drawn in part, every n-th segment, and
        // whole once the finger lets go: in the simulator, whose OpenGL ES
        // draws on the CPU, a frame of the whole print takes seconds.
        turn("turning the preview")
        Thread.sleep(forTimeInterval: 0.1)
        snapshot("large-5-preview-turning-let-go")
        Thread.sleep(forTimeInterval: 8)
        snapshot("large-6-preview-still")
        turn("turning the preview again")
        Thread.sleep(forTimeInterval: 3)
        attach("large-timings", timings.joined(separator: "\n"))
        XCTAssertNotNil(layers, "The sphere is sliced")
    }
}

/// A UV sphere of 80 mm across, in a binary STL. Every vertex of a sphere is
/// on its convex hull, the most a hull keeps; with `bumps` (LARGE_MODEL_BUMPS
/// in the runner's environment) its surface rises and falls 2 mm that many
/// times around, as a model's does, and the hull keeps few of them.
enum LargeSphere {
    /// Two triangles a segment and ring, and one at each pole: segments × rings × 2 in all.
    static func triangles(_ segments: Int) -> Int {
        let rings = segments / 2
        return segments * 2 + segments * 2 * (rings - 2)
    }

    /// The sphere of `segments` around, written once under build/large-models.
    static func file(segments: Int, bumps: Int = Int(ProcessInfo.processInfo.environment["LARGE_MODEL_BUMPS"] ?? "") ?? 0) throws -> URL {
        let folder = URL(fileURLWithPath: Fixtures.path("build/large-models"))
        let url = folder.appendingPathComponent(bumps == 0 ? "sphere-\(segments).stl" : "sphere-\(segments)-bumps-\(bumps).stl")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let radius = 40.0
        let rings = segments / 2
        // The circles between the poles, north to south.
        let circles: [[SIMD3<Float>]] = (1..<rings).map { ring in
            let theta = Double.pi * Double(ring) / Double(rings)
            return (0..<segments).map { k in
                let phi = 2 * Double.pi * Double(k) / Double(segments)
                let bump = bumps == 0 ? 0 : 2 * sin(Double(bumps) * phi) * sin(Double(bumps) * theta)
                let z = (radius + bump) * cos(theta) + radius, r = (radius + bump) * sin(theta)
                return SIMD3(Float(r * cos(phi)), Float(r * sin(phi)), Float(z))
            }
        }
        let north = SIMD3<Float>(0, 0, Float(2 * radius)), south = SIMD3<Float>(0, 0, 0)
        let count = triangles(segments)
        var data = Data(count: 84 + 50 * count)
        data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            bytes.storeBytes(of: UInt32(count).littleEndian, toByteOffset: 80, as: UInt32.self)
            var at = 84
            func triangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
                let u = b - a, v = c - a
                var n = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
                let length = (n * n).sum().squareRoot()
                if length > 0 { n /= length }
                for value in [n.x, n.y, n.z, a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z] {
                    bytes.storeBytes(of: value.bitPattern.littleEndian, toByteOffset: at, as: UInt32.self)
                    at += 4
                }
                at += 2
            }
            for k in 0..<segments { triangle(north, circles[0][k], circles[0][(k + 1) % segments]) }
            for ring in 0..<(circles.count - 1) {
                let upper = circles[ring], lower = circles[ring + 1]
                for k in 0..<segments {
                    let next = (k + 1) % segments
                    triangle(upper[k], lower[k], lower[next])
                    triangle(upper[k], lower[next], upper[next])
                }
            }
            let last = circles[circles.count - 1]
            for k in 0..<segments { triangle(south, last[(k + 1) % segments], last[k]) }
        }
        try data.write(to: url)
        return url
    }
}

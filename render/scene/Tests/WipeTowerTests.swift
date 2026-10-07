// Port of :render:scene WipeTowerTest.kt of the Android version, which tests
// SceneLoader.loadWipeTower() of SceneData.kt.

import CoreModel
import Testing
@testable import RenderScene

@Suite struct WipeTowerTests {
    private let red = ColorRgba(red: 1, green: 0, blue: 0)
    private let green = ColorRgba(red: 0, green: 1, blue: 0)
    private let blue = ColorRgba(red: 0, green: 0, blue: 1)

    @Test func beforeSlicingTheTowerIsAStripePerFilamentFrontToBackInTheirColours() throws {
        let tower = WipeTower(shown: true, x: 10.0, y: 20.0, width: 30.0, depth: 12.0, height: 5.0, filaments: [1, 3])

        let stripes = try SceneLoader.loadWipeTower(tower, [red, green, blue])

        #expect(2 == stripes.count)
        #expect([red, blue] == stripes.map { stripe in
            var color = stripe.color
            color.alpha = 1
            return color
        })
        // Each as deep as the tower over the filaments, the second behind the first.
        #expect([[0.0, 6.0], [6.0, 12.0]] == stripes.map { [$0.mesh.bounds.min.y, $0.mesh.bounds.max.y] })
        #expect([30.0, 30.0] == stripes.map { $0.mesh.bounds.size().x })
        #expect([20.0, 26.0] == stripes.map(\.bounds.min.y))
    }
}

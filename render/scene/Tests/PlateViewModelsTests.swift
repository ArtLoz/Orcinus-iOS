// iOS: PlateView.kt has no tests; these check its two pure helpers.

import Foundation
import Testing
@testable import RenderScene

@Suite struct PlateViewModelsTests {
    @Test func theHullOfASquareLeavesOutItsInsideItsEdgesAndItsRepeats() {
        let points: [(first: Double, second: Double)] = [(10, 0), (0, 0), (5, 5), (10, 10), (5, 0), (0, 10), (10, 0)]

        let hull = convexHull(points)

        // Counterclockwise from the leftmost, lowest corner.
        #expect(hull.map(\.first) == [0, 10, 10, 0])
        #expect(hull.map(\.second) == [0, 0, 10, 10])
        // Fewer than three distinct points are given back sorted.
        let pair = convexHull([(3, 1), (1, 2), (3, 1)])
        #expect(pair.map(\.first) == [1, 3])
        #expect(pair.map(\.second) == [2, 1])
    }

    @Test func theCentroidIsTheCentreOfTheArea() throws {
        let square = try #require(polygonCentroid([(0, 0), (10, 0), (10, 10), (0, 10)]))
        #expect(abs(square.first - 5) < 1e-12 && abs(square.second - 5) < 1e-12)
        let triangle = try #require(polygonCentroid([(0, 0), (6, 0), (0, 6)]))
        #expect(abs(triangle.first - 2) < 1e-12 && abs(triangle.second - 2) < 1e-12)
        // A polygon without area is its first point; none, nothing.
        let line = try #require(polygonCentroid([(1, 1), (2, 2), (3, 3)]))
        #expect(line.first == 1 && line.second == 1)
        #expect(polygonCentroid([]) == nil)
    }
}

// PlateView.kt has no tests of its own; this checks a pure function of the port.

import CoreGraphics
import Foundation
import Testing
@testable import RenderScene

@Suite struct PlateViewTests {
    /// Clockwise on the screen, whose y runs down, is positive, and a turn across the
    /// negative x axis stays small rather than nearly a whole turn.
    @Test func twistAngleIsClockwiseOnTheScreenAndWithinPi() {
        #expect(abs(twistAngle(CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1)) - Double.pi / 2) < 1e-12)
        #expect(abs(twistAngle(CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0)) + Double.pi / 2) < 1e-12)
        #expect(abs(twistAngle(CGPoint(x: -1, y: 0.1), CGPoint(x: -1, y: -0.1)) - 2 * atan(0.1)) < 1e-12)
        #expect(abs(twistAngle(CGPoint(x: -1, y: -0.1), CGPoint(x: -1, y: 0.1)) + 2 * atan(0.1)) < 1e-12)
    }
}

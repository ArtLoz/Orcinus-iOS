// Port of :core:ui settings/RammingChart.kt of the Android version.

import CoreModel
import Foundation

/// OrcaSlicer's RammingPanel and its Chart (RammingChart.cpp, WipeTowerDialog.cpp):
/// the ramming speeds of a filament as a spline through points the user drags up
/// and down, and the parameter string the dialog writes back
/// ("<width %> <spacing %> <speeds...>| <time> <speed> ...").
///
/// The desktop chart works in its own pixels — the spline is sampled once per
/// pixel column and the written speeds are read back from those samples — so
/// the numbers depend on the size of the chart. This port keeps that pixel grid
/// as the desktop app lays it out at 100% scaling (a 480 x 360 chart with a
/// 50 px legend) and keeps upstream's int, float and double arithmetic, so the
/// dialog writes what the desktop app writes; the screen only scales the grid.
public final class RammingChart {
    /// The ramming line's width and spacing, in percent (m_ramming_*_multiplicator).
    public var lineWidth: Int
    public var lineSpacing: Int

    private let buttonX: [Double]
    private var buttonY: [Double]

    /// visible_area: from 0 s to the ramming time, from 0 to 60 mm³/s.
    public private(set) var visibleWidth: Double
    public let visibleHeight: Double = 60.0

    /// m_line_to_draw: the spline's height in chart pixels, a column per pixel of the chart.
    public private(set) var line: [Int] = []

    /// m_total_volume: the filament the ramming pushes out, mm³.
    public private(set) var volume: Float = 0

    private init(lineWidth: Int, lineSpacing: Int, buttons: [(Float, Float)], rammingSpeedSize: Int) {
        self.lineWidth = lineWidth
        self.lineSpacing = lineSpacing
        buttonX = buttons.map { Double($0.0) }
        buttonY = buttons.map { Double($0.1) }
        visibleWidth = Double(Self.sampling * Float(rammingSpeedSize))
        recalculateLine()
    }

    public var buttonCount: Int { buttonX.count }

    /// A draggable point in chart units: seconds and mm³/s.
    public func button(_ index: Int) -> (Double, Double) { (buttonX[index], buttonY[index]) }

    /// get_time(): the ramming time, in seconds.
    public var time: Float { Float(visibleWidth) }

    /// The time spin control (m_widget_time, milliseconds, 0 to 5000 in steps of
    /// 250): set_xy_range() keeps whole quarters of a second.
    public func setTime(_ milliseconds: Int) {
        var x = Float(Double(milliseconds) * 0.001)
        x = Float(Double((Double(x) / 0.25).toInt()) * 0.25)
        if x >= 0 { visibleWidth = Double(x) - 0.0 }
        recalculateLine()
    }

    /// mouse_moved(): the point `index` dragged by `deltaY` chart pixels, down
    /// being positive; the time of a point stays (fixed_x). With `uniform` every
    /// point takes the dragged point's new speed, as the desktop app's Ctrl drag
    /// gives a constant flow rate.
    public func drag(_ index: Int, _ deltaY: Double, uniform: Bool) {
        let newY = buttonY[index] - deltaY / Double(Self.rectHeight) * visibleHeight
        if uniform {
            for b in buttonY.indices { buttonY[b] += newY - buttonY[b] }
        } else {
            buttonY[index] += newY - buttonY[index]
        }
        recalculateLine()
    }

    /// RammingPanel::get_parameters(): the string the dialog writes into filament_ramming_parameters.
    public func parameters() -> String {
        var result = "\(lineWidth) \(lineSpacing)"
        for speed in rammingSpeed(Self.sampling) { result += " " + Self.cppFloat(speed) }
        result += "|"
        for b in buttonX.indices {
            result += " " + Self.cppFloat(Float(buttonX[b])) + " " + Self.cppFloat(Float(buttonY[b]))
        }
        return result
    }

    /// get_ramming_speed(): the speed every `sampling` seconds, averaged from the
    /// spline's pixels at both ends of the step. Upstream reads outside the line
    /// when fewer than two points lie in the time shown (a line of none); the
    /// port writes no speeds then, which is no ramming.
    public func rammingSpeed(_ sampling: Float) -> [Float] {
        var speeds: [Float] = []
        let numberOfSamples = (visibleWidth / Double(sampling)).roundToInt()
        if numberOfSamples > 0 && !line.isEmpty {
            let dx = (line.count - 1) / numberOfSamples
            for j in 0..<numberOfSamples {
                let left = Float(screenToMathY(line[j * dx]))
                let right = Float(screenToMathY(line[(j + 1) * dx]))
                speeds.append((left + right) / 2)
            }
        }
        return speeds
    }

    /// math_to_screen(): chart pixels of a point, the y axis pointing down.
    public func mathToScreen(_ x: Double, _ y: Double) -> (Int, Int) {
        // Kotlin's Int: 32 bits that wrap around, as the pixels of the points
        // do when a time of 0 stretches them to infinity.
        let screenX = Int32(((x - 0.0) * (Double(Self.rectWidth) / visibleWidth)).toInt()) &+ Int32(Self.rectLeft)
        var screenY = Int32(((y - 0.0) * (Double(Self.rectHeight) / visibleHeight)).toInt())
        screenY &*= -1
        return (Int(screenX), Int(screenY &+ Int32(Self.rectBottom)))
    }

    /// screen_to_math() for a height in chart pixels.
    public func screenToMathY(_ screenY: Int) -> Double {
        var y = Double(screenY - Self.rectBottom)
        y *= -1
        y *= visibleHeight / Double(Self.rectHeight)
        return y + 0.0
    }

    /// recalculate_line(): the cubic spline through the points, with a flat start and end.
    private func recalculateLine() {
        volume = 0
        // The pixels in Kotlin's 32-bit Int, whose arithmetic wraps around.
        var xs: [Int32] = []
        var ys: [Int32] = []
        for b in buttonX.indices {
            let (px, py) = mathToScreen(buttonX[b], buttonY[b])
            xs.append(Int32(px))
            ys.append(Int32(py))
            if xs.count > 1 && xs[xs.count - 1] == xs[xs.count - 2] {
                xs.removeLast()
                ys.removeLast()
            }
            if xs.count > 1 && xs[xs.count - 1] > Self.rectRight {
                xs.removeLast()
                ys.removeLast()
                break
            }
        }
        if xs.count <= 1 {
            line = []
            return
        }
        let order = xs.indices.stableSorted(by: { xs[$0] })
        let px = order.map { xs[$0] }
        let py = order.map { ys[$0] }

        let n = px.count - 1
        var diag = [Float](repeating: 2, count: n + 1)
        var mu = [Float](repeating: 0, count: n + 1)
        var lambda = [Float](repeating: 0, count: n + 1)
        var h = [Float](repeating: 0, count: n + 1)
        var rhs = [Float](repeating: 0, count: n + 1)
        for i in 1...n { h[i] = Float(px[i] &- px[i - 1]) }
        for i in 1..<n {
            mu[i] = h[i] / (h[i] + h[i + 1])
            lambda[i] = 1 - mu[i]
            rhs[i] = 6 * (
                Float(py[i + 1] &- py[i]) / (h[i + 1] * Float(px[i + 1] &- px[i - 1])) -
                    Float(py[i] &- py[i - 1]) / (h[i] * Float(px[i + 1] &- px[i - 1]))
            )
        }
        // boundary_first_derivative: the first derivative is 0 at both ends.
        let endpointsDerivative: Float = 0
        lambda[0] = 1
        mu[n] = 1
        rhs[0] = (6 / h[1]) * (Float(py[0] &- py[1]) / Float(px[0] &- px[1]) - endpointsDerivative)
        rhs[n] = (6 / h[n]) * (endpointsDerivative - Float(py[n - 1] &- py[n]) / Float(px[n - 1] &- px[n]))
        for i in 1...n {
            let multiple = mu[i] / diag[i - 1]
            diag[i] -= multiple * lambda[i - 1]
            rhs[i] -= multiple * rhs[i - 1]
        }
        rhs[n] = rhs[n] / diag[n]
        for i in stride(from: n - 1, through: 0, by: -1) { rhs[i] = (rhs[i] - lambda[i] * rhs[i + 1]) / diag[i] }

        var drawn = [Int](repeating: 0, count: Self.rectRight - Self.rectLeft + 1)
        var i = 1
        var y: Float
        for x in Int32(Self.rectLeft)...Int32(Self.rectRight) {
            if i < px.count - 1 && px[i] < x { i += 1 }
            if px[0] > x {
                y = Float(py[0])
            } else if px[n] < x {
                y = Float(py[n])
            } else {
                let cubic = (Double(rhs[i - 1]) * pow(Double(px[i] &- x), 3) + Double(rhs[i]) * pow(Double(x &- px[i - 1]), 3)) /
                    Double(6 * h[i])
                let left = (Float(py[i - 1]) - rhs[i - 1] * h[i] * h[i] / 6) * Float(px[i] &- x) / h[i]
                let right = (Float(py[i]) - rhs[i] * h[i] * h[i] / 6) * Float(x &- px[i - 1]) / h[i]
                y = Float(cubic + Double(left) + Double(right))
            }
            var sample = y.toInt()
            sample = max(sample, Self.rectTop - 1)
            sample = min(sample, Self.rectBottom - 1)
            drawn[Int(x) - Self.rectLeft] = sample
            volume = Float(
                Double(volume) + Double(Self.rectBottom - sample) * (visibleWidth / Double(Self.rectWidth)) * (visibleHeight / Double(Self.rectHeight))
            )
        }
        line = drawn
    }

    /// The seconds a written speed stands for (RammingPanel samples by 0.25 s).
    public static let sampling: Float = 0.25

    // Chart's m_rect at em_unit 10: the 480 x 360 chart less its 50 px legend.
    public static let rectLeft = 50
    public static let rectTop = 0
    public static let rectWidth = 430
    public static let rectHeight = 310
    public static let rectRight = rectLeft + rectWidth - 1
    public static let rectBottom = rectTop + rectHeight - 1

    /// The whole chart, legend included, in the same pixels.
    public static let chartWidth = 480
    public static let chartHeight = 360
    public static let legendSide = 50

    /// RammingPanel's constructor: the multiplicators, the speeds (only
    /// counted: their number is the time), and the points after the "|".
    public static func parse(_ parameters: String) -> RammingChart {
        let bar = parameters.indexOf("|")
        let head = (bar < 0 ? parameters : parameters.substring(0, bar)).trim().unicodeScalars
            .split(omittingEmptySubsequences: false, whereSeparator: whitespace.contains).map(String.init).filter { !$0.isEmpty }
        // Int32() and Float() stand for Kotlin's toIntOrNull() and toFloatOrNull():
        // they read alike what OrcaSlicer writes, though Kotlin also takes digits
        // other than ASCII ones and an f or d suffix, and spells infinity and NaN
        // only "Infinity" and "NaN".
        let lineWidth = head.getOrNull(0).flatMap { Int32($0) }.map { Int($0) } ?? 0
        let lineSpacing = head.getOrNull(1).flatMap { Int32($0) }.map { Int($0) } ?? 0
        // while (stream >> dummy) ++ramming_speed_size;
        let speeds = head.dropFirst(2).prefix(while: { Float($0) != nil }).count
        let tail = bar < 0 ? [] : parameters.substring(bar + 1).trim().unicodeScalars
            .split(omittingEmptySubsequences: false, whereSeparator: whitespace.contains).map(String.init).filter { !$0.isEmpty }
        let numbers = tail.map { Float($0) }.prefix(while: { $0 != nil }).map { $0! }
        let buttons = stride(from: 0, to: numbers.count, by: 2)
            .map { Array(numbers[$0..<min($0 + 2, numbers.count)]) }
            .filter { $0.count == 2 }
            .map { ($0[0], $0[1]) }
        return RammingChart(lineWidth: lineWidth, lineSpacing: lineSpacing, buttons: buttons, rammingSpeedSize: speeds)
    }

    /// Regex("\\s+"): Java's \s, which is ASCII whitespace only.
    private static let whitespace: Set<Unicode.Scalar> = [" ", "\t", "\n", "\u{0B}", "\u{0C}", "\r"]

    /// std::ostream << float: %g with six significant digits.
    public static func cppFloat(_ value: Float) -> String { cppNumber(Double(value)) }
}

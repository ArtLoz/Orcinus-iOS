import CoreModel
import Testing
@testable import CoreUI

/// The expected strings are what OrcaSlicer's own RammingChart and RammingPanel
/// code writes for the same steps: their logic compiled on its own with
/// stand-ins for the wx point and rectangle types, at 100% scaling.
@Suite struct RammingChartTests {
    private let `default` = "120 100 6.6 6.8 7.2 7.6 7.9 8.2 8.7 9.4 9.9 10.0| " +
        "0.05 6.6 0.45 6.8 0.95 7.8 1.45 8.3 1.95 9.7 2.45 10 2.95 7.6 3.45 7.6 3.95 7.6 4.45 7.6 4.95 7.6"
    private let points = "0.05 6.6 0.45 6.8 0.95 7.8 1.45 8.3 1.95 9.7 2.45 10 2.95 7.6 3.45 7.6 3.95 7.6 4.45 7.6 4.95 7.6"

    @Test func theDialogClosedAtOnceWritesTheSpeedsReadBackFromTheSpline() {
        let chart = RammingChart.parse(`default`)

        #expect((chart.time * 1000).toInt() == 2500)
        #expect(chart.volume.toInt() == 20)
        #expect(
            chart.parameters()
                == "120 100 6.67742 6.87097 7.16129 7.64516 7.93548 8.12903 8.70968 9.48387 9.96774 10.0645| \(points)"
        )
    }

    @Test func aLongerRammingTimeSamplesMoreOfTheSpline() {
        let chart = RammingChart.parse(`default`)

        chart.setTime(3500)

        #expect(chart.volume.toInt() == 28)
        #expect(
            chart.parameters()
                == "120 100 6.67742 6.87097 7.16129 7.64516 7.93548 8.12903 8.6129 9.3871 10.0645 10.1613 9.48387 8.32258 7.64516 7.54839| \(points)"
        )
    }

    @Test func aDraggedPointChangesItsSpeedAndAUniformDragGivesEveryPointTheSame() {
        let chart = RammingChart.parse(`default`)
        chart.setTime(3500)

        chart.drag(2, -40.0, uniform: false)

        #expect(chart.volume.toInt() == 32)
        #expect(
            chart.parameters()
                == "120 100 6.3871 6.77419 9.96774 14.0323 13.8387 10.1613 8.03226 8.90323 10.1613 10.2581 9.3871 8.22581 7.64516 7.54839| " +
                "0.05 6.6 0.45 6.8 0.95 15.5419 1.45 8.3 1.95 9.7 2.45 10 2.95 7.6 3.45 7.6 3.95 7.6 4.45 7.6 4.95 7.6"
        )

        chart.drag(4, 25.0, uniform: true)

        #expect(chart.volume.toInt() == 16)
        #expect(
            chart.parameters()
                == "120 100" + String(repeating: " 4.83871", count: 14) + "| 0.05 4.86129 0.45 4.86129 0.95 4.86129 1.45 4.86129 1.95 4.86129 " +
                "2.45 4.86129 2.95 4.86129 3.45 4.86129 3.95 4.86129 4.45 4.86129 4.95 4.86129"
        )
    }

    @Test func aRammingTooShortToHoldTwoPointsWritesNoSpeeds() {
        let chart = RammingChart.parse(`default`)

        chart.setTime(250)

        #expect(chart.volume.toInt() == 0)
        #expect(chart.parameters() == "120 100| \(points)")
    }

    @Test func theLineWidthAndSpacingAreWrittenAsTheSpinControlsHoldThem() {
        let chart = RammingChart.parse(`default`)

        chart.lineWidth = 150
        chart.lineSpacing = 80

        #expect(chart.parameters().hasPrefix("150 80 6.67742 "))
    }

    @Test func floatsAreWrittenAsTheCppStreamWritesThem() {
        #expect(RammingChart.cppFloat(0.05) == "0.05")
        #expect(RammingChart.cppFloat(10) == "10")
        #expect(RammingChart.cppFloat(7.6) == "7.6")
        #expect(RammingChart.cppFloat(10.064516) == "10.0645")
        #expect(RammingChart.cppFloat(1_000_000) == "1e+06")
        #expect(RammingChart.cppFloat(0.000015) == "1.5e-05")
    }
}

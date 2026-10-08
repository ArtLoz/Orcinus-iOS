// Port of :feature:preview LegendFormatTest.kt of the Android version.

@testable import FeaturePreview
import Testing

@Suite struct LegendFormatTests {
    @Test func timesReadAsShortTimeGetTimeDhmsWritesThem() {
        #expect(LegendFormat.shortTime(0) == "0s")
        #expect(LegendFormat.shortTime(0.4) == "<1s")
        #expect(LegendFormat.shortTime(1) == "1s")
        #expect(LegendFormat.shortTime(45.7) == "45s")
        #expect(LegendFormat.shortTime(729.2) == "12m9s")
        #expect(LegendFormat.shortTime(2 * 3_600 + 5 * 60 + 29) == "2h5m")
        // With hours, 30 seconds and more round the minutes up, carrying into hours and days.
        #expect(LegendFormat.shortTime(2 * 3_600 + 5 * 60 + 30) == "2h6m")
        #expect(LegendFormat.shortTime(23 * 3_600 + 59 * 60 + 45) == "1d0h0m")
        #expect(LegendFormat.shortTime(86_400 + 2 * 3_600 + 3 * 60) == "1d2h3m")
    }

    @Test func sharesDistancesCountsAndWeightsReadAsTheLegendWritesThem() {
        #expect(LegendFormat.percent(0) == "0")
        #expect(LegendFormat.percent(0.0005) == "<0.1")
        #expect(LegendFormat.percent(0.193) == "19.3")
        #expect(LegendFormat.distance(845.4, imperial: false) == "845mm")
        #expect(LegendFormat.distance(8_450, imperial: false) == "8.45m")
        #expect(LegendFormat.compactCount(362) == "362")
        #expect(LegendFormat.compactCount(1_234) == "1.2K")
        #expect(LegendFormat.compactCount(3_000_000) == "3M")
        #expect(LegendFormat.compactWeight(3.611, imperial: false) == "3.61g")
        #expect(LegendFormat.compactWeight(1_500.0, imperial: false) == "1.50kg")
        #expect(LegendFormat.meters(0.354, imperial: false) == "0.35m")
        #expect(LegendFormat.decimal(0.2, 2) == "0.20")
    }

    @Test func imperialUnitsWriteInchesAndOunces() {
        #expect(LegendFormat.distance(845.4, imperial: true) == "33.28in")
        #expect(LegendFormat.compactWeight(28.34952, imperial: true) == "1.00 oz")
        #expect(LegendFormat.meters(1.0, imperial: true) == "39.37in")
        #expect(LegendFormat.spacedMeters(1.0, imperial: true) == "39.37 in")
    }
}

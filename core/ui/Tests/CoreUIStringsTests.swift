import CoreUI
import Testing

/// The module's strings come from the Android version's :core:ui.
@Suite struct CoreUIStringsTests {
    @Test func aStringWithArgumentsIsFormattedAsAndroidFormatsIt() {
        #expect(CoreUIStrings.durationHoursMinutes(2, 5) == "2 h 5 min")
        #expect(CoreUIStrings.printerHostPrinter("Voron") == "Printer: Voron")
    }
}

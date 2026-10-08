// Port of :feature:preview LegendFormat.kt of the Android version.

import CoreModel
import Foundation

/// The legend's number formats, as OrcaSlicer writes them with sprintf in the
/// C locale: libslic3r's get_time_dhms() and short_time(), and the helpers of
/// GCodeViewer::render_legend(). OrcaSlicer leaves their units untranslated.
/// With [imperial] units (use_inches) lengths are in inches and weights in
/// ounces, as render_legend() writes them.
///
/// iOS: Kotlin's `String.format(Locale.ROOT, "%.Nf", x)` is formatFixed(), which
/// rounds as Java does; a Float is widened to Double first, as Java's
/// Formatter widens it.
internal enum LegendFormat {
    /// short_time(get_time_dhms(seconds)): "1d2h3m", "2h5m", "12m9s", "45s", "<1s".
    static func shortTime(_ seconds: Float) -> String {
        var rest = seconds
        var days = (rest / 86_400).toInt()
        rest -= Float(days) * 86_400
        var hours = (rest / 3_600).toInt()
        rest -= Float(hours) * 3_600
        var minutes = (rest / 60).toInt()
        rest -= Float(minutes) * 60
        let wholeSeconds = rest.toInt()
        // get_time_dhms() keeps a fraction only for a time of at most one second.
        let fractionalSeconds = days == 0 && hours == 0 && minutes == 0 && rest <= 1 ? rest : Float(wholeSeconds)
        if days + hours > 0 && wholeSeconds >= 30 {
            minutes += 1
            if minutes == 60 {
                minutes = 0
                hours += 1
                if hours == 24 {
                    hours = 0
                    days += 1
                }
            }
        }
        return if days > 0 {
            "\(days)d\(hours)h\(minutes)m"
        } else if hours > 0 {
            "\(hours)h\(minutes)m"
        } else if minutes > 0 {
            "\(minutes)m\(wholeSeconds)s"
        } else if wholeSeconds >= 1 {
            "\(wholeSeconds)s"
        } else if fractionalSeconds > 0 && fractionalSeconds < 1 {
            "<1s"
        } else {
            "0s"
        }
    }

    /// The share columns: "0", "12.3", or "<0.1", without the percent sign.
    static func percent(_ fraction: Float) -> String {
        if fraction == 0 {
            "0"
        } else if fraction > 0.001 {
            formatFixed(Double(fraction * 100), 1)
        } else {
            "<0.1"
        }
    }

    /// format_distance(): inches, or millimetres below a metre and metres above.
    static func distance(_ millimeters: Float, imperial: Bool) -> String {
        if imperial {
            formatFixed(Double(millimeters / Float(ImperialUnits.inToMm)), 2) + "in"
        } else if abs(millimeters) < 1_000 {
            formatFixed(Double(millimeters), 0) + "mm"
        } else {
            formatFixed(Double(millimeters / 1_000), 2) + "m"
        }
    }

    /// format_compact_count(): 999, 1.2K, 3M.
    static func compactCount(_ value: Int64) -> String {
        if value < 1_000 { return String(value) }
        let suffixes = ["", "K", "M", "B", "T", "P", "E"]
        var index = 0
        var divisor: Int64 = 1
        while index + 1 < suffixes.count && value / divisor >= 1_000 {
            divisor *= 1_000
            index += 1
        }
        let whole = value / divisor
        // Kotlin's Long arithmetic wraps where Swift's traps.
        let tenths = ((value % divisor) &* 10) / divisor
        var text = String(whole)
        if tenths != 0 { text += "." + String(tenths) }
        text += suffixes[index]
        return text
    }

    /// format_compact_weight(): ounces, or grams, kilograms, or tonnes with two decimals.
    static func compactWeight(_ grams: Double, imperial: Bool) -> String {
        if imperial { return formatFixed(grams / ImperialUnits.ozToG, 2) + " oz" }
        var scaled = abs(grams)
        var unit = "g"
        if scaled >= 1_000_000.0 {
            scaled /= 1_000_000.0
            unit = "t"
        } else if scaled >= 1_000.0 {
            scaled /= 1_000.0
            unit = "kg"
        }
        return (grams < 0.0 ? "-" : "") + formatFixed(scaled, 2) + unit
    }

    /// Filament length in metres or inches, as the Usage column writes it.
    static func meters(_ meters: Double, imperial: Bool) -> String {
        imperial ? formatFixed(inches(meters), 2) + "in" : formatFixed(meters, 2) + "m"
    }

    /// Filament length in metres or inches with a spaced unit, as the totals write it.
    static func spacedMeters(_ meters: Double, imperial: Bool) -> String {
        imperial ? formatFixed(inches(meters), 2) + " in" : formatFixed(meters, 2) + " m"
    }

    private static func inches(_ meters: Double) -> Double { meters * 1_000.0 / ImperialUnits.inToMm }

    /// A cost with two decimals.
    static func cost(_ value: Double) -> String { formatFixed(value, 2) }

    /// A colour range value with the view type's decimals.
    /// get_time_dhms(): days, hours, minutes and seconds, each part from the largest one there is.
    static func dhms(_ seconds: Float) -> String {
        var time = seconds
        let days = (time / 86_400).toInt()
        time -= Float(days) * 86_400
        let hours = (time / 3_600).toInt()
        time -= Float(hours) * 3_600
        let minutes = (time / 60).toInt()
        time -= Float(minutes) * 60
        return if days > 0 {
            "\(days)d \(hours)h \(minutes)m \(time.toInt())s"
        } else if hours > 0 {
            "\(hours)h \(minutes)m \(time.toInt())s"
        } else if minutes > 0 {
            "\(minutes)m \(time.toInt())s"
        } else if time > 1 {
            "\(time.toInt())s"
        } else {
            formatFixed(Double(time), 6) + "s"
        }
    }

    static func decimal(_ value: Float, _ decimals: Int) -> String { formatFixed(Double(value), decimals) }
}

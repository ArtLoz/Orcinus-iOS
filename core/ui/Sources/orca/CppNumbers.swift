import Foundation

/// std::ostream << double, as OrcaSlicer's streams and boost::format's "%1%"
/// write a number: %g with six significant digits. The Android version
/// emulates %g with BigDecimal; here the C library's own %g writes it, with
/// the C locale's decimal point.
public func cppNumber(_ value: Double) -> String {
    if value.isNaN { return "nan" }
    if value.isInfinite { return value > 0 ? "inf" : "-inf" }
    return String(format: "%g", locale: nil, value)
}

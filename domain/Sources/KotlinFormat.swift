// What Kotlin's String.format() gives the domain's code and Swift's
// String(format:) does not: Java's rounding of a fixed number of decimals.

/// Kotlin's `String.format(Locale.ROOT, "%.<decimals>f", value)`. Java's
/// Formatter rounds the shortest decimal form of the value half up, where
/// printf, which String(format:) is, rounds its exact binary value half to
/// even: 262.5 is "263" in Kotlin and "262" in Swift, 0.125 with two decimals
/// "0.13" and "0.12".
func formatFixed(_ value: Double, _ decimals: Int) -> String {
    if value.isNaN { return "NaN" }
    if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
    // Swift's description is the shortest form, as Java's FloatingDecimal gives
    // it: "262.5", "1e-05", "1.5e+20".
    let parts = "\(value.magnitude)".split(separator: "e", omittingEmptySubsequences: false)
    let number = parts[0].split(separator: ".", omittingEmptySubsequences: false)
    let fraction = number.count > 1 ? number[1] : ""
    var digits = (number[0] + fraction).compactMap(\.wholeNumberValue)
    // The digits before the decimal point; negative when zeros follow the point first.
    var point = number[0].count + (parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
    let kept = point + decimals
    if kept < digits.count {
        let roundsUp = kept >= 0 && digits[kept] >= 5
        digits = Array(digits.prefix(max(kept, 0)))
        if roundsUp {
            var index = digits.count - 1
            while index >= 0 && digits[index] == 9 {
                digits[index] = 0
                index -= 1
            }
            if index >= 0 {
                digits[index] += 1
            } else {
                digits.insert(1, at: 0)
                point += 1
            }
        }
    }
    func digit(_ at: Int) -> String { at >= 0 && at < digits.count ? String(digits[at]) : "0" }
    // Double.compare(value, 0.0) == -1 writes the sign, of -0.0 too.
    var text = value.sign == .minus ? "-" : ""
    text += point <= 0 ? "0" : (0..<point).map(digit).joined()
    if decimals > 0 {
        text += "." + (point..<(point + decimals)).map(digit).joined()
    }
    return text
}

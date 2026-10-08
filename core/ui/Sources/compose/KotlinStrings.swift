// What Kotlin's strings give the Android version's views and Swift's do not,
// under Kotlin's names: substringBefore() and its kin, trimEnd(), the digits
// Char.isDigit() takes, toIntOrNull(), toDoubleOrNull() and contains(ignoreCase).
// Kotlin's strings are UTF-16, so these cut and count at UTF-16 indices, as
// CoreModel's indexOf() and substring() do.

import CoreModel

extension String {
    /// Kotlin's substringBefore(delimiter): the text before the first
    /// `delimiter`; without one, `missingDelimiterValue`, the whole text by default.
    public func substringBefore(_ delimiter: String, missingDelimiterValue: String? = nil) -> String {
        let index = indexOf(delimiter)
        return index < 0 ? missingDelimiterValue ?? self : substring(0, index)
    }

    /// Kotlin's substringAfter(delimiter): the text after the first `delimiter`.
    public func substringAfter(_ delimiter: String, missingDelimiterValue: String? = nil) -> String {
        let index = indexOf(delimiter)
        return index < 0 ? missingDelimiterValue ?? self : substring(index + delimiter.utf16.count)
    }

    /// Kotlin's substringBeforeLast(delimiter): the text before the last `delimiter`.
    public func substringBeforeLast(_ delimiter: String, missingDelimiterValue: String? = nil) -> String {
        let index = lastIndexOf(delimiter)
        return index < 0 ? missingDelimiterValue ?? self : substring(0, index)
    }

    /// Kotlin's substringAfterLast(delimiter): the text after the last `delimiter`.
    public func substringAfterLast(_ delimiter: String, missingDelimiterValue: String? = nil) -> String {
        let index = lastIndexOf(delimiter)
        return index < 0 ? missingDelimiterValue ?? self : substring(index + delimiter.utf16.count)
    }

    /// Kotlin's lastIndexOf(): the UTF-16 index where `string` last stands, -1
    /// where it does not; an empty string stands at the end.
    func lastIndexOf(_ string: String) -> Int {
        let units = Array(utf16)
        let target = Array(string.utf16)
        if target.count > units.count { return -1 }
        for start in stride(from: units.count - target.count, through: 0, by: -1)
        where units[start..<start + target.count].elementsEqual(target) {
            return start
        }
        return -1
    }

    /// Kotlin's trimEnd(): without the whitespace it ends with, as Kotlin's
    /// Char.isWhitespace() takes it.
    public func trimEnd() -> String {
        guard let last = unicodeScalars.lastIndex(where: { !$0.isKotlinWhitespace }) else { return "" }
        return String(unicodeScalars[...last])
    }

    /// Kotlin's toIntOrNull(): an optional sign and the decimal digits of any
    /// script, as Character.digit() reads them, within Kotlin's 32-bit Int;
    /// nil for anything else.
    public func toIntOrNull() -> Int? {
        let units = Array(utf16)
        guard let first = units.first else { return nil }
        var start = 0
        var negative = false
        if first < 0x30 {
            if units.count == 1 { return nil }
            start = 1
            if first == 0x2D {
                negative = true
            } else if first != 0x2B {
                return nil
            }
        }
        var result: Int64 = 0
        for unit in units[start...] {
            guard let scalar = Unicode.Scalar(unit), let digit = scalar.decimalDigit else { return nil }
            result = result * 10 + Int64(digit)
            if result > Int64(Int32.max) + (negative ? 1 : 0) { return nil }
        }
        return Int(negative ? -result : result)
    }

    /// Kotlin's toLongOrNull(): an optional sign and the decimal digits of any
    /// script, as Character.digit() reads them, within Kotlin's 64-bit Long;
    /// nil for anything else.
    public func toLongOrNull() -> Int64? {
        let units = Array(utf16)
        guard let first = units.first else { return nil }
        var start = 0
        var negative = false
        if first < 0x30 {
            if units.count == 1 { return nil }
            start = 1
            if first == 0x2D {
                negative = true
            } else if first != 0x2B {
                return nil
            }
        }
        var result: Int64 = 0
        for unit in units[start...] {
            guard let scalar = Unicode.Scalar(unit), let digit = scalar.decimalDigit else { return nil }
            // Accumulated negatively, as Kotlin does, so that Long.MIN_VALUE fits.
            let (times, overflowTimes) = result.multipliedReportingOverflow(by: 10)
            let (next, overflowNext) = times.subtractingReportingOverflow(Int64(digit))
            if overflowTimes || overflowNext { return nil }
            result = next
        }
        if negative { return result }
        return result == Int64.min ? nil : -result
    }

    /// Kotlin's toDoubleOrNull(): a Java floating-point literal (digits with a
    /// point and an exponent, a hexadecimal one, NaN or Infinity, with a sign
    /// and an f or d after it), the control characters and spaces around it
    /// left out, read as Double.parseDouble() reads it; nil for anything else.
    public func toDoubleOrNull() -> Double? {
        let scalars = Array(unicodeScalars)
        var start = 0
        var end = scalars.count
        while start < end && scalars[start].value <= 0x20 { start += 1 }
        while end > start && scalars[end - 1].value <= 0x20 { end -= 1 }
        var text = ""
        text.unicodeScalars.append(contentsOf: scalars[start..<end])
        guard let match = text.wholeMatch(of: javaFloatLiteral) else { return nil }
        let sign = match.output.1 == "-" ? -1.0 : 1.0
        let literal = String(match.output.2)
        if literal == "NaN" { return .nan }
        if literal == "Infinity" { return sign * .infinity }
        // The type suffix f, F, d or D says nothing of the value.
        let number = literal.last.map { "fFdD".contains($0) } == true ? String(literal.dropLast()) : literal
        return Double(number).map { sign * $0 }
    }

    /// Kotlin's indexOf(other, startIndex, ignoreCase = true): the first UTF-16
    /// index from `startIndex` where `other` stands in the text, unit for unit,
    /// two units alike when their upper or their lower cases are, as
    /// Char.equals(ignoreCase) compares them; -1 where it does not.
    public func indexOf(_ other: String, _ startIndex: Int = 0, ignoreCase: Bool) -> Int {
        let units = Array(utf16)
        let target = Array(other.utf16)
        var start = max(startIndex, 0)
        while start + target.count <= units.count {
            var matches = true
            for offset in 0..<target.count {
                let alike = ignoreCase ? unitsEqualIgnoringCase(units[start + offset], target[offset]) : units[start + offset] == target[offset]
                if !alike {
                    matches = false
                    break
                }
            }
            if matches { return start }
            start += 1
        }
        return -1
    }

    /// Kotlin's contains(other, ignoreCase = true): `other` stands in the text,
    /// UTF-16 unit for unit, two units alike when their upper or their lower
    /// cases are, as Char.equals(ignoreCase) compares them.
    public func containsIgnoreCase(_ other: String) -> Bool {
        let units = Array(utf16)
        let target = Array(other.utf16)
        if target.count > units.count { return false }
        for start in 0...(units.count - target.count) {
            var matches = true
            for offset in 0..<target.count where !unitsEqualIgnoringCase(units[start + offset], target[offset]) {
                matches = false
                break
            }
            if matches { return true }
        }
        return false
    }
}

extension Character {
    /// Kotlin's Char.isDigit() of a character Kotlin holds in one Char: a
    /// decimal digit of any script.
    public var isKotlinDigit: Bool {
        guard unicodeScalars.count == 1, let scalar = unicodeScalars.first, scalar.value <= 0xFFFF else { return false }
        return scalar.properties.generalCategory == .decimalNumber
    }
}

extension Unicode.Scalar {
    /// Kotlin's Char.isWhitespace(): Java's Character.isWhitespace() or
    /// isSpaceChar(), as CoreModel's trim() takes it.
    fileprivate var isKotlinWhitespace: Bool {
        switch properties.generalCategory {
        case .spaceSeparator, .lineSeparator, .paragraphSeparator: true
        default: (0x09...0x0D).contains(value) || (0x1C...0x1F).contains(value)
        }
    }

    /// Character.digit(c, 10): the value of a decimal digit of any script.
    fileprivate var decimalDigit: Int? {
        guard properties.numericType == .decimal, let value = properties.numericValue else { return nil }
        return Int(value)
    }

    /// Character.toUpperCase() and toLowerCase(), which map a character to one
    /// character: the full mapping where it gives one scalar, the scalar itself
    /// where it gives more.
    fileprivate var simpleUppercase: Unicode.Scalar {
        let mapping = properties.uppercaseMapping.unicodeScalars
        return mapping.count == 1 ? mapping.first! : self
    }

    fileprivate var simpleLowercase: Unicode.Scalar {
        let mapping = properties.lowercaseMapping.unicodeScalars
        return mapping.count == 1 ? mapping.first! : self
    }
}

/// Char.equals(other, ignoreCase = true) of two UTF-16 units: alike when their
/// upper cases are, or the lower cases of those; a surrogate equals only itself.
private func unitsEqualIgnoringCase(_ first: UInt16, _ second: UInt16) -> Bool {
    if first == second { return true }
    guard let a = Unicode.Scalar(first), let b = Unicode.Scalar(second) else { return false }
    let upperA = a.simpleUppercase
    let upperB = b.simpleUppercase
    return upperA == upperB || upperA.simpleLowercase == upperB.simpleLowercase
}

/// Kotlin's ScreenFloatValueRegEx without the spaces around it: the sign, then
/// NaN, Infinity, or a decimal or hexadecimal literal with its type suffix.
/// Java's \p{Digit} is the ASCII digits alone.
nonisolated(unsafe) private let javaFloatLiteral = /([+-]?)(NaN|Infinity|(?:(?:[0-9]+\.?[0-9]*(?:[eE][+-]?[0-9]+)?|\.[0-9]+(?:[eE][+-]?[0-9]+)?|(?:0[xX][0-9a-fA-F]+\.?|0[xX][0-9a-fA-F]*\.[0-9a-fA-F]+)[pP][+-]?[0-9]+)[fFdD]?))/

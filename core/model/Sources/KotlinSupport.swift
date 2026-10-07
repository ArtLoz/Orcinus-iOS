// What Kotlin's standard library gives the Android version's model and Swift's
// does not, under the names docs/porting-guide.md uses.

extension CaseIterable where Self: Equatable {
    /// The position of the case among the enum's cases, as Kotlin's `ordinal`.
    public var ordinal: Int {
        Self.allCases.firstIndex(of: self).map { Self.allCases.distance(from: Self.allCases.startIndex, to: $0) } ?? 0
    }
}

extension Sequence {
    /// The elements sorted by `areInIncreasingOrder`, equal ones kept in their
    /// order, as Kotlin's `sortedWith`.
    public func stableSorted(by areInIncreasingOrder: (Element, Element) throws -> Bool) rethrows -> [Element] {
        try enumerated()
            .sorted { lhs, rhs in
                if try areInIncreasingOrder(lhs.element, rhs.element) { return true }
                if try areInIncreasingOrder(rhs.element, lhs.element) { return false }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// The elements sorted by a key, equal ones kept in their order, as Kotlin's `sortedBy`.
    public func stableSorted<Key: Comparable>(by key: (Element) throws -> Key) rethrows -> [Element] {
        try map { (key: try key($0), element: $0) }
            .enumerated()
            .sorted { lhs, rhs in
                lhs.element.key != rhs.element.key ? lhs.element.key < rhs.element.key : lhs.offset < rhs.offset
            }
            .map(\.element.element)
    }
}

extension CaseIterable where Self: Equatable {
    /// Kotlin's `name` of an enum constant: the case in UPPER_SNAKE, as the
    /// Android version writes it (`slicingFailed` is SLICING_FAILED,
    /// `calibrationCube20Mm` CALIBRATION_CUBE_20_MM).
    public var name: String {
        var result = ""
        var previous: Character?
        for character in String(describing: self) {
            if let previous, character.isUppercase || (character.isNumber && !previous.isNumber) {
                result.append("_")
            }
            result.append(character)
            previous = character
        }
        return result.uppercased()
    }
}

extension String {
    /// Kotlin's isBlank(): empty or whitespace only, as Kotlin's Char.isWhitespace() tells it.
    public var isBlank: Bool {
        unicodeScalars.allSatisfy(\.isKotlinWhitespace)
    }

    /// Kotlin's ifBlank { }: `defaultValue` for a blank string.
    public func ifBlank(_ defaultValue: @autoclosure () -> String) -> String {
        isBlank ? defaultValue() : self
    }

    /// Kotlin's ifEmpty { }: `defaultValue` for an empty string.
    public func ifEmpty(_ defaultValue: @autoclosure () -> String) -> String {
        isEmpty ? defaultValue() : self
    }
}

extension Array {
    /// Kotlin's getOrNull(): the element at `index`, nil outside the array.
    public func getOrNull(_ index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// Kotlin's strings are UTF-16: their indices and lengths count UTF-16 units,
// where Swift's String counts characters. These take and give Kotlin's indices.
extension String {
    /// Kotlin's indexOf(): the UTF-16 index where `string` first stands, -1 where it does not.
    public func indexOf(_ string: String) -> Int {
        let units = Array(utf16)
        let target = Array(string.utf16)
        if target.count > units.count { return -1 }
        for start in 0...(units.count - target.count) where units[start..<start + target.count].elementsEqual(target) {
            return start
        }
        return -1
    }

    /// Kotlin's substring(): the UTF-16 units from `startIndex` up to `endIndex`.
    /// A surrogate pair cut in two leaves U+FFFD, where Kotlin keeps the half.
    public func substring(_ startIndex: Int, _ endIndex: Int) -> String {
        let units = Array(utf16)
        precondition(
            startIndex >= 0 && startIndex <= endIndex && endIndex <= units.count,
            "begin \(startIndex), end \(endIndex), length \(units.count)"
        )
        return String(decoding: units[startIndex..<endIndex], as: UTF16.self)
    }

    /// Kotlin's substring(): the UTF-16 units from `startIndex` on.
    public func substring(_ startIndex: Int) -> String {
        substring(startIndex, utf16.count)
    }

    /// Kotlin's take(): the first `n` UTF-16 units, or the whole string when it is shorter.
    public func take(_ n: Int) -> String {
        precondition(n >= 0, "Requested character count \(n) is less than zero.")
        return substring(0, Swift.min(n, utf16.count))
    }

    /// Kotlin's trim(): without the whitespace at either end, as Kotlin's
    /// Char.isWhitespace() takes it.
    public func trim() -> String {
        guard let first = unicodeScalars.firstIndex(where: { !$0.isKotlinWhitespace }),
              let last = unicodeScalars.lastIndex(where: { !$0.isKotlinWhitespace }) else { return "" }
        return String(unicodeScalars[first...last])
    }

    /// Kotlin's trimStart(): without the whitespace it starts with, as Kotlin's
    /// Char.isWhitespace() takes it.
    public func trimStart() -> String {
        String(unicodeScalars.drop(while: \.isKotlinWhitespace))
    }
}

extension Unicode.Scalar {
    /// Kotlin's Char.isWhitespace(): Java's Character.isWhitespace() or
    /// isSpaceChar(), so a space, line or paragraph separator, \t to \r, or
    /// U+001C to U+001F. Unicode's White_Space differs at U+001C to U+001F and U+0085.
    fileprivate var isKotlinWhitespace: Bool {
        switch properties.generalCategory {
        case .spaceSeparator, .lineSeparator, .paragraphSeparator: true
        default: (0x09...0x0D).contains(value) || (0x1C...0x1F).contains(value)
        }
    }
}

// Kotlin's Int is 32 bits, and its conversions from floating point never fail.
extension BinaryFloatingPoint {
    /// Kotlin's toInt(): toward zero, NaN as 0, and beyond Kotlin's 32-bit Int
    /// its MIN_VALUE or MAX_VALUE, where Swift's Int() traps.
    public func toInt() -> Int {
        if isNaN { return 0 }
        if self >= Self(Int32.max) { return Int(Int32.max) }
        if self <= Self(Int32.min) { return Int(Int32.min) }
        return Int(self)
    }
}

extension Double {
    /// Kotlin's roundToInt(): Math.round(), which rounds a half up, and beyond
    /// Kotlin's 32-bit Int its MIN_VALUE or MAX_VALUE; NaN cannot be rounded.
    public func roundToInt() -> Int {
        precondition(!isNaN, "Cannot round NaN value.")
        if self > Double(Int32.max) { return Int(Int32.max) }
        if self < Double(Int32.min) { return Int(Int32.min) }
        // floor(x + 1/2) without the rounding of the addition.
        let floor = rounded(.down)
        return Int(self - floor >= 0.5 ? floor + 1 : floor)
    }
}

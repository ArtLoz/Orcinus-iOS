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
    /// Kotlin's isBlank(): empty or whitespace only.
    public var isBlank: Bool {
        allSatisfy(\.isWhitespace)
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

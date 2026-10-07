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

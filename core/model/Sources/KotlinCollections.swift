import OrderedCollections

// Kotlin's Map and Set as the Android version's code has them: mapOf, setOf,
// toMap, groupBy and their mutable kinds are LinkedHashMap and LinkedHashSet.
// Their entries iterate in insertion order, yet two of them are equal when they
// hold the same entries in any order, and hash alike. OrderedDictionary and
// OrderedSet keep the order too but compare it, and a data class holding one
// would inherit that: equal plates would differ, ported tests would fail.

/// Kotlin's Map: insertion order for iteration, order-free equality and hashing.
public struct LinkedHashMap<Key: Hashable, Value> {
    /// The entries in their order.
    public var ordered: OrderedDictionary<Key, Value>

    public init() {
        ordered = [:]
    }

    public init(_ ordered: OrderedDictionary<Key, Value>) {
        self.ordered = ordered
    }

    /// Kotlin's toMap() and associate(): a later entry of a key replaces its
    /// value and keeps its first position.
    public init<S: Sequence>(_ keysAndValues: S) where S.Element == (Key, Value) {
        var ordered = OrderedDictionary<Key, Value>()
        for (key, value) in keysAndValues {
            ordered[key] = value
        }
        self.ordered = ordered
    }

    public init<S: Sequence>(uniqueKeysWithValues keysAndValues: S) where S.Element == (Key, Value) {
        ordered = OrderedDictionary(uniqueKeysWithValues: keysAndValues)
    }

    public init<S: Sequence>(
        _ keysAndValues: S,
        uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows where S.Element == (Key, Value) {
        ordered = try OrderedDictionary(keysAndValues, uniquingKeysWith: combine)
    }

    /// Kotlin's groupBy(): the keys in the order they first appear.
    public init<S: Sequence>(grouping values: S, by keyForValue: (S.Element) throws -> Key) rethrows
    where Value == [S.Element] {
        ordered = try OrderedDictionary(grouping: values, by: keyForValue)
    }

    public subscript(key: Key) -> Value? {
        get { ordered[key] }
        set { ordered[key] = newValue }
    }

    public subscript(key: Key, default defaultValue: @autoclosure () -> Value) -> Value {
        get { ordered[key, default: defaultValue()] }
        set { ordered[key, default: defaultValue()] = newValue }
    }

    public var count: Int { ordered.count }
    public var isEmpty: Bool { ordered.isEmpty }

    /// Kotlin's keys: a set, equal to another regardless of order.
    public var keys: LinkedHashSet<Key> { LinkedHashSet(ordered.keys) }
    public var values: OrderedDictionary<Key, Value>.Values { ordered.values }
    /// The entries as a collection, by position.
    public var elements: OrderedDictionary<Key, Value>.Elements { ordered.elements }

    public func index(forKey key: Key) -> Int? {
        ordered.index(forKey: key)
    }

    @discardableResult
    public mutating func updateValue(_ value: Value, forKey key: Key) -> Value? {
        ordered.updateValue(value, forKey: key)
    }

    @discardableResult
    public mutating func removeValue(forKey key: Key) -> Value? {
        ordered.removeValue(forKey: key)
    }

    public mutating func removeAll() {
        ordered.removeAll()
    }

    public mutating func removeAll(where shouldBeRemoved: (Element) throws -> Bool) rethrows {
        try ordered.removeAll(where: shouldBeRemoved)
    }

    public mutating func merge<S: Sequence>(
        _ keysAndValues: S,
        uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows where S.Element == (key: Key, value: Value) {
        try ordered.merge(keysAndValues, uniquingKeysWith: combine)
    }

    public mutating func merge<S: Sequence>(
        _ keysAndValues: S,
        uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows where S.Element == (Key, Value) {
        try ordered.merge(keysAndValues, uniquingKeysWith: combine)
    }

    public func merging<S: Sequence>(
        _ other: S,
        uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows -> Self where S.Element == (key: Key, value: Value) {
        Self(try ordered.merging(other, uniquingKeysWith: combine))
    }

    /// Kotlin's `map + other`: the other map's values win, new keys go last.
    public func merging(_ other: Self) -> Self {
        Self(ordered.merging(other.ordered) { _, new in new })
    }

    public func filter(_ isIncluded: (Element) throws -> Bool) rethrows -> Self {
        Self(try ordered.filter(isIncluded))
    }

    public func mapValues<T>(_ transform: (Value) throws -> T) rethrows -> LinkedHashMap<Key, T> {
        LinkedHashMap<Key, T>(try ordered.mapValues(transform))
    }

    public func compactMapValues<T>(_ transform: (Value) throws -> T?) rethrows -> LinkedHashMap<Key, T> {
        LinkedHashMap<Key, T>(try ordered.compactMapValues(transform))
    }
}

extension LinkedHashMap: Sequence {
    public typealias Element = (key: Key, value: Value)

    public func makeIterator() -> OrderedDictionary<Key, Value>.Iterator {
        ordered.makeIterator()
    }

    public var underestimatedCount: Int { ordered.count }
}

extension LinkedHashMap: ExpressibleByDictionaryLiteral {
    /// As Kotlin's mapOf(): a key given twice keeps its last value at its first position.
    public init(dictionaryLiteral elements: (Key, Value)...) {
        self.init(elements)
    }
}

extension LinkedHashMap: Equatable where Value: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.count == rhs.count else { return false }
        for (key, value) in lhs.ordered {
            guard let other = rhs.ordered[key], other == value else { return false }
        }
        return true
    }
}

extension LinkedHashMap: Hashable where Value: Hashable {
    public func hash(into hasher: inout Hasher) {
        var entries = 0
        for (key, value) in ordered {
            var entry = Hasher()
            entry.combine(key)
            entry.combine(value)
            entries ^= entry.finalize()
        }
        hasher.combine(ordered.count)
        hasher.combine(entries)
    }
}

extension LinkedHashMap: Sendable where Key: Sendable, Value: Sendable {}

extension LinkedHashMap: CustomStringConvertible {
    /// Kotlin's toString(): {a=1, b=2}.
    public var description: String {
        "{" + ordered.map { "\($0.key)=\($0.value)" }.joined(separator: ", ") + "}"
    }
}

/// Kotlin's Set: insertion order for iteration, order-free equality and hashing.
/// A set whose order nothing observes may just as well be Swift's Set.
public struct LinkedHashSet<Element: Hashable> {
    /// The elements in their order.
    public var ordered: OrderedSet<Element>

    public init() {
        ordered = []
    }

    public init(_ ordered: OrderedSet<Element>) {
        self.ordered = ordered
    }

    /// Kotlin's toSet(): an element given twice keeps its first position.
    public init<S: Sequence>(_ elements: S) where S.Element == Element {
        ordered = OrderedSet(elements)
    }

    public var isEmpty: Bool { ordered.isEmpty }

    public func contains(_ element: Element) -> Bool {
        ordered.contains(element)
    }

    /// Kotlin's add(): true when the element was not there; it goes last.
    @discardableResult
    public mutating func insert(_ element: Element) -> Bool {
        ordered.append(element).inserted
    }

    /// Kotlin's remove(): true when the element was there.
    @discardableResult
    public mutating func remove(_ element: Element) -> Bool {
        ordered.remove(element) != nil
    }

    public mutating func removeAll() {
        ordered.removeAll()
    }

    public mutating func removeAll(where shouldBeRemoved: (Element) throws -> Bool) rethrows {
        try ordered.removeAll(where: shouldBeRemoved)
    }

    /// Kotlin's `set + other` and union(): this set's order, then the new elements.
    public func union<S: Sequence>(_ other: S) -> Self where S.Element == Element {
        Self(ordered.union(other))
    }

    public mutating func formUnion<S: Sequence>(_ other: S) where S.Element == Element {
        ordered.formUnion(other)
    }

    /// Kotlin's intersect(): this set's order.
    public func intersection<S: Sequence>(_ other: S) -> Self where S.Element == Element {
        Self(ordered.intersection(other))
    }

    /// Kotlin's `set - other` and subtract().
    public func subtracting<S: Sequence>(_ other: S) -> Self where S.Element == Element {
        Self(ordered.subtracting(other))
    }

    public mutating func subtract<S: Sequence>(_ other: S) where S.Element == Element {
        ordered.subtract(other)
    }

    public func isSubset(of other: Self) -> Bool {
        ordered.isSubset(of: other.ordered)
    }

    public func isSuperset(of other: Self) -> Bool {
        ordered.isSuperset(of: other.ordered)
    }

    public func isDisjoint(with other: Self) -> Bool {
        ordered.isDisjoint(with: other.ordered)
    }

    public func filter(_ isIncluded: (Element) throws -> Bool) rethrows -> Self {
        Self(try ordered.filter(isIncluded))
    }
}

extension LinkedHashSet: RandomAccessCollection {
    public typealias Index = Int

    public var startIndex: Int { ordered.startIndex }
    public var endIndex: Int { ordered.endIndex }
    public subscript(position: Int) -> Element { ordered[position] }

    public func makeIterator() -> OrderedSet<Element>.Iterator {
        ordered.makeIterator()
    }

    public func _customContainsEquatableElement(_ element: Element) -> Bool? {
        ordered.contains(element)
    }
}

extension LinkedHashSet: ExpressibleByArrayLiteral {
    /// As Kotlin's setOf(): an element given twice keeps its first position.
    public init(arrayLiteral elements: Element...) {
        self.init(elements)
    }
}

extension LinkedHashSet: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.count == rhs.count && lhs.ordered.allSatisfy { rhs.ordered.contains($0) }
    }
}

extension LinkedHashSet: Hashable {
    public func hash(into hasher: inout Hasher) {
        var elements = 0
        for element in ordered {
            var single = Hasher()
            single.combine(element)
            elements ^= single.finalize()
        }
        hasher.combine(ordered.count)
        hasher.combine(elements)
    }
}

extension LinkedHashSet: Sendable where Element: Sendable {}

extension LinkedHashSet: CustomStringConvertible {
    /// Kotlin's toString(): [a, b].
    public var description: String {
        "[" + ordered.map { "\($0)" }.joined(separator: ", ") + "]"
    }
}

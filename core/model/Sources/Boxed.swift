// iOS's own: no Kotlin counterpart, where a data class holds its fields by reference.

/// A field of a large state kept on the heap, copied when it is written while shared.
///
/// Kotlin's data classes hold references; a Swift struct holds its fields
/// themselves, and a state of a hundred of them came to kilobytes, which an
/// unoptimised build copies onto the stack for every call and closure that
/// takes the state. PlateState.toPrepareUiState() alone then took more than
/// the stack of a cooperative thread (544 KB) and the app died as it started.
/// Two states that share a field compare it by its place, without reading it.
@propertyWrapper
public struct Boxed<Value> {
    private final class Storage {
        var value: Value

        init(_ value: Value) {
            self.value = value
        }
    }

    private var storage: Storage

    public init(wrappedValue: Value) {
        storage = Storage(wrappedValue)
    }

    public var wrappedValue: Value {
        get { storage.value }
        set {
            if isKnownUniquelyReferenced(&storage) { storage.value = newValue } else { storage = Storage(newValue) }
        }
        _modify {
            if !isKnownUniquelyReferenced(&storage) { storage = Storage(storage.value) }
            yield &storage.value
        }
    }
}

// A storage is written only while one value holds it.
extension Boxed: @unchecked Sendable where Value: Sendable {}

extension Boxed: Equatable where Value: Equatable {
    public static func == (left: Boxed, right: Boxed) -> Bool {
        left.storage === right.storage || left.storage.value == right.storage.value
    }
}

extension Boxed: Hashable where Value: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(storage.value)
    }
}

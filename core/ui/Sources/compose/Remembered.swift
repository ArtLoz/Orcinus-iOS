// Compose's `remember(keys) { mutableStateOf(initial) }` for a view that,
// as a composable that returns early, draws nothing while it is hidden.
//
// SwiftUI can reset a @State when a value changes only from onChange, which
// needs a view to hang on: an empty container would still be a child of the
// stack the view stands in, and take its spacing, where a composable that
// returns early emits nothing. Remembered keeps the value in an object the
// view holds in @State and reads in its body, so the keys reset it there; a
// write is followed by a change of a @State the body reads (its `redraws`),
// which draws the view again.

/// A value a view keeps while its keys stay the same, back to `initial` once they change.
public final class Remembered<Value> {
    private let initial: Value
    private var keys: [AnyHashable?]?
    private var value: Value

    public init(_ initial: Value) {
        self.initial = initial
        self.value = initial
    }

    /// The value for `keys`: the initial one when they differ from the last keys.
    public func value(_ keys: [AnyHashable?]) -> Value {
        if self.keys != keys {
            self.keys = keys
            value = initial
        }
        return value
    }

    /// Keeps `value` for `keys`.
    public func set(_ value: Value, _ keys: [AnyHashable?]) {
        self.keys = keys
        self.value = value
    }
}

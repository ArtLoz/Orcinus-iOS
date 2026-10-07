/// The facade's calls with Swift values, as the Android version's
/// NativeBindings.kt with its JNI bridge: the only Swift that sees C++.
///
/// The calls and the Native* mirrors of the facade's structures and enums are
/// generated from orca_engine_adapter.hpp (Generated/, by
/// scripts/generate-native-bridge.py). Each call throws `NativeEngineError`
/// when a C++ exception escaped the facade, which the Android version's
/// separate engine process would have survived; SlicingNative turns it into
/// a failure of the request, as the Android version's RemoteSlicerEngine
/// turns a remote exception into one.
public enum NativeBindings {}

public struct NativeEngineError: Error, Sendable, CustomStringConvertible {
    public let message: String

    init(_ message: String) {
        self.message = message
    }

    public var description: String {
        message
    }
}

/// Carries a Swift closure through a facade callback's context pointer: the
/// generated calls pass the facade a C function that unboxes and calls it.
final class CallbackBox<Function>: @unchecked Sendable {
    let call: Function

    init(_ call: Function) {
        self.call = call
    }
}

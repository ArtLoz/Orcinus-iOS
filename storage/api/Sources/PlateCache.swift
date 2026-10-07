// Port of :storage:api PlateCache.kt of the Android version.

import CoreModel

/// The plate the app drew last, kept so the 3D view has a bed while the engine
/// loads OrcaSlicer's profiles, which takes seconds. It is derived data: the
/// engine describes the plate again as soon as it is ready, and its answer
/// replaces this one.
public protocol PlateCache: Sendable {
    /// The plate of [printer] from an earlier run, or null when there is none.
    func read() -> CachedPlate?

    func write(printer: String, description: PlateDescription)

    func clear()
}

/// A plate description with the printer preset it was described for.
public struct CachedPlate: Hashable, Sendable {
    public var printer: String
    public var description: PlateDescription

    public init(printer: String, description: PlateDescription) {
        self.printer = printer
        self.description = description
    }
}

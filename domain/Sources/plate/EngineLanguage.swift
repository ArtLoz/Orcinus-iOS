/// The app's language as the engine's messages need it: OrcaSlicer's
/// [catalog] the engine translates its messages with, and the name the app
/// gives its calibration cube in that language, which the messages call it by.
public struct EngineLanguage: Hashable, Sendable {
    public var catalog: String
    public var calibrationCubeName: String

    public init(catalog: String, calibrationCubeName: String) {
        self.catalog = catalog
        self.calibrationCubeName = calibrationCubeName
    }
}

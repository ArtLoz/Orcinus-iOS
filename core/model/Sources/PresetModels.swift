// Port of the Android version's :core:model PresetModels.kt, the part the app
// uses so far.

/// The presets OrcaSlicer's sidebar offers, for the selection its app configuration remembers.
public struct Presets: Hashable, Sendable {
    /// The selected printer, first filament, and process.
    public let selection: SlicingProfileSelection
    /// OrcaSlicer would run its Setup Wizard: nothing was set up yet, or only
    /// default printers are installed.
    public let setupRequired: Bool

    public init(selection: SlicingProfileSelection, setupRequired: Bool) {
        self.selection = selection
        self.setupRequired = setupRequired
    }
}

public enum PresetsOutcome: Hashable, Sendable {
    case success(Presets)
    case failure(message: String)
}

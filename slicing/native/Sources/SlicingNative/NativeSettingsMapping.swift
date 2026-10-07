import CoreModel
import NativeBridge

// The Android version's NativeSettingsMapping.kt: the settings' structures of
// the facade as the app's model. Ported as the ports that use them arrive.

extension NativeUiText {
    func toText() -> OrcaText {
        OrcaText(
            msgid: msgid,
            args: args,
            translateArgs: translateArgs,
            context: context,
            msgidPlural: msgidPlural,
            count: count
        )
    }
}

extension NativePresetChange {
    /// PresetChange in orca_engine_adapter.hpp.
    func toChange() -> PresetChange {
        PresetChange(
            id: id,
            category: category.map { $0.toText() },
            group: group.map { $0.toText() },
            label: label.map { $0.toText() },
            oldValue: oldValue.map { $0.toText() },
            newValue: newValue.map { $0.toText() }
        )
    }
}

// Port of :core:ui plate/SliceButton.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// MainFrame's slice button with its drop-down: "Slice plate" or "Slice all",
/// as the drop-down chose (`mode`); choosing changes what the button does and
/// slices nothing yet.
public struct SliceButton: View {
    private let mode: SliceMode
    private let enabled: Bool
    private let onSlice: () -> Void
    private let onModeChange: (SliceMode) -> Void
    private let text: String?
    @Environment(\.orcaCatalog) private var catalog

    public init(
        mode: SliceMode,
        enabled: Bool,
        onSlice: @escaping () -> Void,
        onModeChange: @escaping (SliceMode) -> Void,
        /// What the button says instead, such as the progress of the slice.
        text: String? = nil
    ) {
        self.mode = mode
        self.enabled = enabled
        self.onSlice = onSlice
        self.onModeChange = onModeChange
        self.text = text
    }

    public var body: some View {
        OrcaSplitButton(
            text ?? catalog.translate(label(mode)),
            onClick: onSlice,
            menuDescription: catalog.translate("Slice all") + ", " + catalog.translate("Slice plate"),
            menu: {
                // The drop-down lists "Slice all" first.
                for choice in [SliceMode.all, SliceMode.plate] {
                    OrcaMenuCheckItem(
                        catalog.translate(label(choice)),
                        checked: choice == mode,
                        onClick: { onModeChange(choice) }
                    )
                }
            },
            enabled: enabled
        )
    }
}

private func label(_ mode: SliceMode) -> String {
    switch mode {
    case .plate: "Slice plate"
    case .all: "Slice all"
    }
}

// Port of :core:ui plate/ProjectDropSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// ProjectDropDialog: what a 3MF file picked for a plate with objects loads as.
/// The desktop dialog chooses with radio buttons and OK; a phone lists the two
/// actions in a sheet, and dismissing it is Cancel.
///
/// A bottom sheet, shown while `fileName` is set, at half the screen or all of
/// it; a swipe down is Cancel.
public struct ProjectDropSheet: ViewModifier {
    let fileName: String?
    let onChoose: (ModelLoad?) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    public init(fileName: String?, onChoose: @escaping (ModelLoad?) -> Void) {
        self.fileName = fileName
        self.onChoose = onChoose
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: fileName, onDismissRequest: { onChoose(nil) }) { fileName in
            let colors = theme.colors
            BottomSheet {
                Text(catalog.translate("Please select an action"))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body14)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                // ORCA use file name on new line to create room for longer names
                Text(fileName)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head14)
                    .padding(.leading, 16)
                    .padding(.trailing, 16)
                    .padding(.bottom, 8)
                DropAction(catalog.translate("Open as project")) { onChoose(.project) }
                DropAction(catalog.translate("Import geometry only")) { onChoose(.geometry) }
            }
        }
    }
}

extension View {
    /// ProjectDropSheet while `fileName` is set.
    public func projectDropSheet(fileName: String?, onChoose: @escaping (ModelLoad?) -> Void) -> some View {
        modifier(ProjectDropSheet(fileName: fileName, onChoose: onChoose))
    }
}

private struct DropAction: View {
    let text: String
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    init(_ text: String, onClick: @escaping () -> Void) {
        self.text = text
        self.onClick = onClick
    }

    var body: some View {
        Button(action: onClick) {
            Text(text)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
        }
        .buttonStyle(.orcaPlain)
    }
}

// Port of :core:ui preset/ChoiceListSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// The length a list is searched from, as the preset list uses.
private let searchThreshold = 12

/// The drop-down list of a combo box that offers plain texts, such as the vendor
/// and the type of a filament the user creates: a bottom sheet on a phone, and
/// on a larger window the drop-down of the combo box of `anchor`. A long list
/// can be searched.
///
/// Shown while `isPresented`: on a phone a bottom sheet at half the screen or
/// all of it, a long list at all of it, under `title`; on a larger window iOS's
/// popover from the combo box of `anchor`, or without one a dialog in its
/// middle under `title`. A swipe down, or a tap beside it, is `onDismiss`. The
/// list takes the rest of a phone's sheet, and stops at 420 points in the
/// drop-down and the dialog, which are as tall as their content.
public struct ChoiceListSheet: ViewModifier {
    let isPresented: Bool
    let title: String
    let items: [String]
    let onDismiss: () -> Void
    let onChoose: (String) -> Void
    let anchor: OrcaPickerAnchor?

    public init(
        isPresented: Bool,
        title: String,
        items: [String],
        onDismiss: @escaping () -> Void,
        onChoose: @escaping (String) -> Void,
        /// The combo box the list belongs to.
        anchor: OrcaPickerAnchor? = nil
    ) {
        self.isPresented = isPresented
        self.title = title
        self.items = items
        self.onDismiss = onDismiss
        self.onChoose = onChoose
        self.anchor = anchor
    }

    public func body(content: Content) -> some View {
        content.orcaPickerSheet(
            isPresented: isPresented,
            anchor: anchor,
            onDismissRequest: onDismiss,
            title: title,
            skipPartiallyExpanded: items.count > searchThreshold
        ) {
            ChoiceListContent(items: items, onChoose: onChoose)
        }
    }
}

extension View {
    /// ChoiceListSheet while `isPresented`.
    public func choiceListSheet(
        isPresented: Bool,
        title: String,
        items: [String],
        onDismiss: @escaping () -> Void,
        onChoose: @escaping (String) -> Void,
        anchor: OrcaPickerAnchor? = nil
    ) -> some View {
        modifier(ChoiceListSheet(isPresented: isPresented, title: title, items: items, onDismiss: onDismiss, onChoose: onChoose, anchor: anchor))
    }
}

private struct ChoiceListContent: View {
    let items: [String]
    let onChoose: (String) -> Void
    @State private var search = ""
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shown = search.isBlank ? items : items.filter { $0.containsIgnoreCase(search.trim()) }
        VStack(alignment: .leading, spacing: 0) {
            // A long list is searched, as the preset list of a combo box is.
            if items.count > searchThreshold {
                OrcaTextField(search, onValueChange: { search = $0 }, hint: catalog.translate("Search"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(shown, id: \.self) { item in
                        Button { onChoose(item) } label: {
                            Text(item)
                                .foregroundStyle(colors.text)
                                .font(theme.typography.body14)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
                        }
                        .buttonStyle(.orcaPlain)
                        Rectangle()
                            .fill(colors.separator)
                            .frame(height: 1)
                    }
                }
            }
            .sheetListHeight(max: 420)
        }
    }
}

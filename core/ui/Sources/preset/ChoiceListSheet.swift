// Port of :core:ui preset/ChoiceListSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// The length a list is searched from, as the preset list uses.
private let searchThreshold = 12

/// The drop-down list of a combo box that offers plain texts, such as the vendor
/// and the type of a filament the user creates, as a bottom sheet. A long list
/// can be searched.
///
/// A bottom sheet, shown while `isPresented`, at half the screen or all of it,
/// a long list at all of it; the list takes the sheet's height, where the
/// Android sheet's stops at 420 points. A swipe down is `onDismiss`.
public struct ChoiceListSheet: ViewModifier {
    let isPresented: Bool
    let title: String
    let items: [String]
    let onDismiss: () -> Void
    let onChoose: (String) -> Void

    public init(isPresented: Bool, title: String, items: [String], onDismiss: @escaping () -> Void, onChoose: @escaping (String) -> Void) {
        self.isPresented = isPresented
        self.title = title
        self.items = items
        self.onDismiss = onDismiss
        self.onChoose = onChoose
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(isPresented: isPresented, onDismissRequest: onDismiss) {
            ChoiceListContent(title: title, items: items, onChoose: onChoose)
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
        onChoose: @escaping (String) -> Void
    ) -> some View {
        modifier(ChoiceListSheet(isPresented: isPresented, title: title, items: items, onDismiss: onDismiss, onChoose: onChoose))
    }
}

private struct ChoiceListContent: View {
    let title: String
    let items: [String]
    let onChoose: (String) -> Void
    @State private var search = ""
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shown = search.isBlank ? items : items.filter { $0.containsIgnoreCase(search.trim()) }
        BottomSheet(detents: items.count > searchThreshold ? [.large] : [.medium, .large]) {
            Text(title)
                .foregroundStyle(colors.text)
                .font(theme.typography.head16)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .accessibilityAddTraits(.isHeader)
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
        }
    }
}

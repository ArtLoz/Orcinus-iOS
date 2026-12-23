// Port of :core:ui shortcuts/KeyboardShortcutsDialog.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// KBShortcutsDialog: "Keyboard Shortcuts", a page of each group of
/// fill_shortcuts() — its buttons down the left of a large window, as on the
/// desktop, or across the top of a phone's — with the keys of each row in bold
/// and what they do beside them, both through OrcaSlicer's catalogue.
///
/// iOS: a sheet, shown while `isPresented`, whose navigation bar holds the
/// title and Close, as the bar of core/ui's dialog sheets holds their buttons;
/// Esc and a swipe down close it too. It is of the screen's height on a phone
/// and a page sheet on an iPad, which leaves the pages' buttons room beside
/// the rows; the rows scroll under the title and the buttons, as the Android
/// dialog's list scrolls within its window.
public struct KeyboardShortcutsDialog: ViewModifier {
    let isPresented: Bool
    let onDismiss: () -> Void

    public init(isPresented: Bool, onDismiss: @escaping () -> Void) {
        self.isPresented = isPresented
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(isPresented: isPresented, onDismissRequest: onDismiss) {
            KeyboardShortcutsContent(onDismiss: onDismiss)
        }
    }
}

extension View {
    /// KeyboardShortcutsDialog while `isPresented`.
    public func keyboardShortcutsDialog(isPresented: Bool, onDismiss: @escaping () -> Void) -> some View {
        modifier(KeyboardShortcutsDialog(isPresented: isPresented, onDismiss: onDismiss))
    }
}

private struct KeyboardShortcutsContent: View {
    let onDismiss: () -> Void
    @State private var selected = 0
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let groups = OrcaKeyboardShortcuts.groups
        NavigationStack {
            // BoxWithConstraints
            GeometryReader { proxy in
                let titles = groups.map { catalog.translate($0.title) }
                if proxy.size.width >= sideBySideWidth {
                    HStack(alignment: .top, spacing: 0) {
                        // m_panel_selects: the pages' buttons, the selected one in ORCA's light teal.
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(titles.indices, id: \.self) { index in
                                Button { selected = index } label: {
                                    Text(titles[index])
                                        .foregroundStyle(colors.text)
                                        .font(index == selected ? theme.typography.head13 : theme.typography.body13)
                                        .padding(.horizontal, 22)
                                        .padding(.vertical, 10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        // The row's own colour, up to the window's leading edge, not under the bar.
                                        .background(index == selected ? colors.accentSelected : colors.sideTabBar, ignoresSafeAreaEdges: .leading)
                                }
                                .buttonStyle(.clickable)
                                .accessibilityAddTraits(index == selected ? .isSelected : [])
                            }
                        }
                        .frame(width: selectsWidth)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .background(colors.sideTabBar, ignoresSafeAreaEdges: [.leading, .bottom])
                        ShortcutRows(group: groups[selected])
                    }
                    .padding(.top, 8)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        OrcaChoiceChips(titles, selected: selected, onSelect: { selected = $0 })
                        ShortcutRows(group: groups[selected])
                    }
                    .padding(.top, 8)
                }
            }
            .background(colors.window)
            .navigationTitle(catalog.translate("Keyboard Shortcuts"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(catalog.translate("Close"), action: onDismiss)
                        // The Android dialog's Esc: onDismissRequest.
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        .tint(colors.accent)
        .presentationDetents([.large])
        .presentationSizing(.page)
        .presentationBackground(colors.window)
    }
}

/// create_page(): the keys, then what they do, wrapped at about 600 pixels.
private struct ShortcutRows: View {
    let group: ShortcutGroup
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(group.rows.indices, id: \.self) { index in
                    let row = group.rows[index]
                    // _(shortcut): the keys as a whole, which a catalogue translates when it names them alone ("Del", "Esc"),
                    // or as KeyChord names a key, under the "Keyboard Shortcut" context (L_CONTEXT("Space", ...)).
                    let keys = appleShortcutLabel(row.keys)
                    let translated = catalog.translate(keys)
                    HStack(alignment: .center, spacing: 20) {
                        // iOS: as OrcaSlicer writes them on a Mac, with ⌘ for Ctrl (appleShortcutLabel()).
                        Text(translated != keys ? translated : catalog.translate(keys, context: keyContext))
                            .foregroundStyle(colors.text)
                            // Body13 in bold is Head13.
                            .font(theme.typography.head13)
                            .frame(width: keysWidth, alignment: .leading)
                        Text(catalog.translate(row.description))
                            .foregroundStyle(colors.text)
                            .font(theme.typography.body13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Below this the pages' buttons stand above the page, as chips.
private let sideBySideWidth: CGFloat = 560
private let selectsWidth: CGFloat = 150
/// KeyChord's context of the names of keys.
private let keyContext = "Keyboard Shortcut"

private let keysWidth: CGFloat = 150

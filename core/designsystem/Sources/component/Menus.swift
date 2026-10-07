import SwiftUI

// OrcaSlicer's menus are iOS's own: iOS draws them, opens them where they are
// asked for and closes them when an item is chosen. The items below are the
// content of SwiftUI's menus: a Button, a Toggle and a nested Menu.

extension View {
    /// OrcaSlicer's context menu (a wxMenu from MenuFactory), opened where it
    /// was asked for: OrcaContextMenu in the Android version. A long press on
    /// the view opens `content`, OrcaMenuItem and the other items below, where
    /// the finger is, as a right click does on the desktop. A menu that opens
    /// with a tap is SwiftUI's `Menu { content } label: { … }`, as
    /// OrcaSplitButton's arrow and OrcaComboBox are.
    ///
    /// The Android version's expanded, position and onDismissRequest have no
    /// counterpart: iOS keeps the menu's state, and its items need no dismiss.
    public func orcaContextMenu<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        contextMenu(menuItems: content)
    }
}

/// An item of an OrcaSlicer menu (append_menu_item).
public struct OrcaMenuItem: View {
    private let text: String
    private let onClick: () -> Void
    private let enabled: Bool
    private let leading: Image?

    /// `leading` is what stands where OrcaSlicer's menu icon does: an image,
    /// which iOS draws beside the text. iOS keeps the items aligned itself.
    public init(_ text: String, onClick: @escaping () -> Void, enabled: Bool = true, leading: Image? = nil) {
        self.text = text
        self.onClick = onClick
        self.enabled = enabled
        self.leading = leading
    }

    public var body: some View {
        Button(action: onClick) {
            if let leading {
                Label {
                    Text(text)
                } icon: {
                    leading
                }
            } else {
                Text(text)
            }
        }
        .disabled(!enabled)
    }
}

/// wxMenu::AppendSeparator().
public struct OrcaMenuSeparator: View {
    public init() {}

    public var body: some View {
        Divider()
    }
}

/// A check item of an OrcaSlicer menu (append_menu_check_item), marked with
/// iOS's check mark.
public struct OrcaMenuCheckItem: View {
    private let text: String
    private let checked: Bool
    private let onClick: () -> Void
    private let enabled: Bool

    public init(_ text: String, checked: Bool, onClick: @escaping () -> Void, enabled: Bool = true) {
        self.text = text
        self.checked = checked
        self.onClick = onClick
        self.enabled = enabled
    }

    public var body: some View {
        Toggle(text, isOn: Binding(get: { checked }, set: { _ in onClick() }))
            .disabled(!enabled)
    }
}

/// A submenu of an OrcaSlicer menu (append_submenu), which iOS opens from its
/// item.
public struct OrcaSubmenu<Content: View>: View {
    private let text: String
    private let enabled: Bool
    private let content: Content

    public init(_ text: String, enabled: Bool = true, @ViewBuilder content: () -> Content) {
        self.text = text
        self.enabled = enabled
        self.content = content()
    }

    public var body: some View {
        Menu(text) {
            content
        }
        .disabled(!enabled)
    }
}

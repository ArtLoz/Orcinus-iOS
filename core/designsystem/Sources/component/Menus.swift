import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// OrcaSlicer's menus are iOS's own: iOS draws them, opens them where they are
// asked for and closes them when an item is chosen.
//
// A menu's content is written as the Android version writes it, item by item
// with `if` and `for` (OrcaMenuItem, OrcaMenuCheckItem, OrcaSubmenu,
// OrcaMenuSeparator), into an OrcaMenuBuilder, which makes it data: a list of
// OrcaMenuElement. SwiftUI's menus draw that list (OrcaMenuContent, inside a
// `Menu` or a long press's context menu), and so does UIKit's menu that
// orcaContextMenu(expanded:position:onDismissRequest:content:) opens at a point
// of a view, as the Android version's OrcaContextMenu opens at the finger. A
// SwiftUI view could not be both: SwiftUI opens a menu only from a tap or a
// long press on it.

/// An element of an OrcaSlicer menu.
public enum OrcaMenuElement {
    case item(OrcaMenuItem)
    case check(OrcaMenuCheckItem)
    case submenu(OrcaSubmenu)
    case separator
}

/// A composable of the Android version that adds items to a menu, such as
/// ObjectMenuItems: its items, which a menu takes as it takes an item.
public protocol OrcaMenuComponent {
    @MainActor var elements: [OrcaMenuElement] { get }
}

/// Collects the items of a menu, written as the Android version's composable
/// content writes them.
@resultBuilder
@MainActor
public enum OrcaMenuBuilder {
    public static func buildExpression(_ item: OrcaMenuItem) -> [OrcaMenuElement] { [.item(item)] }
    public static func buildExpression(_ item: OrcaMenuCheckItem) -> [OrcaMenuElement] { [.check(item)] }
    public static func buildExpression(_ submenu: OrcaSubmenu) -> [OrcaMenuElement] { [.submenu(submenu)] }
    public static func buildExpression(_: OrcaMenuSeparator) -> [OrcaMenuElement] { [.separator] }
    /// The items of another builder, as one composable calls another inside a menu.
    public static func buildExpression(_ elements: [OrcaMenuElement]) -> [OrcaMenuElement] { elements }
    public static func buildExpression(_ component: some OrcaMenuComponent) -> [OrcaMenuElement] { component.elements }
    public static func buildBlock(_ parts: [OrcaMenuElement]...) -> [OrcaMenuElement] { parts.flatMap { $0 } }
    public static func buildOptional(_ part: [OrcaMenuElement]?) -> [OrcaMenuElement] { part ?? [] }
    public static func buildEither(first part: [OrcaMenuElement]) -> [OrcaMenuElement] { part }
    public static func buildEither(second part: [OrcaMenuElement]) -> [OrcaMenuElement] { part }
    public static func buildArray(_ parts: [[OrcaMenuElement]]) -> [OrcaMenuElement] { parts.flatMap { $0 } }
    public static func buildLimitedAvailability(_ part: [OrcaMenuElement]) -> [OrcaMenuElement] { part }
}

/// What stands where OrcaSlicer's menu icon does (the Android version's
/// `leading`), which iOS draws beside the text.
public enum OrcaMenuLeading {
    /// MenuIcon(R.drawable.orca_<icon>): an OrcaSlicer icon.
    case icon(OrcaIconName)
    /// OrcaFilamentSlot(number, color): a filament's slot.
    case filamentSlot(Int, Color?)
}

/// An item of an OrcaSlicer menu (append_menu_item).
public struct OrcaMenuItem {
    public let text: String
    public let onClick: () -> Void
    public let enabled: Bool
    public let leading: OrcaMenuLeading?

    /// iOS keeps the items aligned itself, so an item without `leading` needs
    /// none of the Android version's empty space.
    public init(_ text: String, onClick: @escaping () -> Void, enabled: Bool = true, leading: OrcaMenuLeading? = nil) {
        self.text = text
        self.onClick = onClick
        self.enabled = enabled
        self.leading = leading
    }
}

/// wxMenu::AppendSeparator().
public struct OrcaMenuSeparator {
    public init() {}
}

/// A check item of an OrcaSlicer menu (append_menu_check_item), marked with
/// iOS's check mark.
public struct OrcaMenuCheckItem {
    public let text: String
    public let checked: Bool
    public let onClick: () -> Void
    public let enabled: Bool

    public init(_ text: String, checked: Bool, onClick: @escaping () -> Void, enabled: Bool = true) {
        self.text = text
        self.checked = checked
        self.onClick = onClick
        self.enabled = enabled
    }
}

/// A submenu of an OrcaSlicer menu (append_submenu), which iOS opens from its
/// item.
public struct OrcaSubmenu {
    public let text: String
    public let enabled: Bool
    public let content: [OrcaMenuElement]

    public init(_ text: String, enabled: Bool = true, @OrcaMenuBuilder content: () -> [OrcaMenuElement]) {
        self.text = text
        self.enabled = enabled
        self.content = content()
    }
}

/// The elements of a menu as SwiftUI's menus draw them: the content of a
/// `Menu { }` or of a context menu.
public struct OrcaMenuContent: View {
    private let elements: [OrcaMenuElement]
    @Environment(\.displayScale) private var displayScale

    public init(_ elements: [OrcaMenuElement]) {
        self.elements = elements
    }

    public init(@OrcaMenuBuilder _ content: () -> [OrcaMenuElement]) {
        self.elements = content()
    }

    public var body: some View {
        ForEach(elements.indices, id: \.self) { index in
            element(elements[index])
        }
    }

    @ViewBuilder
    private func element(_ element: OrcaMenuElement) -> some View {
        switch element {
        case .item(let item):
            Button(action: item.onClick) {
                if let leading = item.leading {
                    Label {
                        Text(item.text)
                    } icon: {
                        if let image = leading.image(displayScale) { image }
                    }
                } else {
                    Text(item.text)
                }
            }
            .disabled(!item.enabled)
        case .check(let item):
            Toggle(item.text, isOn: Binding(get: { item.checked }, set: { _ in item.onClick() }))
                .disabled(!item.enabled)
        case .submenu(let submenu):
            Menu(submenu.text) {
                OrcaMenuContent(submenu.content)
            }
            .disabled(!submenu.enabled)
        case .separator:
            Divider()
        }
    }
}

extension OrcaMenuLeading {
    /// The picture beside the item's text, at `scale` pixels per point: a
    /// menu draws an image there, not a view.
    @MainActor func image(_ scale: CGFloat) -> Image? {
        switch self {
        case .icon(let icon):
            OrcaIcon.image(icon)
        case .filamentSlot(let number, let color):
            Self.picture(OrcaFilamentSlot(number, color: color), scale).map { Image(decorative: $0, scale: scale) }
        }
    }

    @MainActor fileprivate static func picture(_ view: some View, _ scale: CGFloat) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return renderer.cgImage
    }
}

#if canImport(UIKit)
extension OrcaMenuLeading {
    /// The picture UIKit's menu draws beside the item's text.
    @MainActor var uiImage: UIImage {
        let scale = UITraitCollection.current.displayScale
        switch self {
        case .icon(let icon):
            return UIImage(named: "orca/\(icon.rawValue)", in: .module, compatibleWith: nil) ?? UIImage()
        case .filamentSlot(let number, let color):
            guard let picture = Self.picture(OrcaFilamentSlot(number, color: color), scale) else { return UIImage() }
            return UIImage(cgImage: picture, scale: scale, orientation: .up).withRenderingMode(.alwaysOriginal)
        }
    }
}

extension UIMenu {
    /// The menu of `elements` as UIKit draws it. Its separators part the
    /// elements into groups, which is how UIKit draws a separator.
    @MainActor public convenience init(orca elements: [OrcaMenuElement], title: String = "") {
        self.init(title: title, children: Self.children(of: elements))
    }

    @MainActor private static func children(of elements: [OrcaMenuElement]) -> [UIMenuElement] {
        var groups: [[UIMenuElement]] = [[]]
        for element in elements {
            switch element {
            case .item(let item):
                groups[groups.count - 1].append(
                    UIAction(title: item.text, image: item.leading?.uiImage, attributes: item.enabled ? [] : .disabled) { _ in item.onClick() }
                )
            case .check(let item):
                groups[groups.count - 1].append(
                    UIAction(title: item.text, attributes: item.enabled ? [] : .disabled, state: item.checked ? .on : .off) { _ in item.onClick() }
                )
            case .submenu(let submenu):
                // UIKit cannot disable a submenu: a disabled one stands as a disabled item.
                groups[groups.count - 1].append(
                    submenu.enabled
                        ? UIMenu(title: submenu.text, children: children(of: submenu.content))
                        : UIAction(title: submenu.text, attributes: .disabled) { _ in }
                )
            case .separator:
                groups.append([])
            }
        }
        let shown = groups.filter { !$0.isEmpty }
        return shown.count == 1 ? shown[0] : shown.map { UIMenu(options: .displayInline, children: $0) }
    }
}
#endif

extension View {
    /// OrcaSlicer's context menu (a wxMenu from MenuFactory) on a long press of
    /// the view, where the finger is, as a right click does on the desktop. A
    /// menu that opens with a tap is SwiftUI's `Menu { OrcaMenuContent … }`,
    /// as OrcaSplitButton's arrow is.
    public func orcaContextMenu(@OrcaMenuBuilder content: () -> [OrcaMenuElement]) -> some View {
        let elements = content()
        return contextMenu { OrcaMenuContent(elements) }
    }

    /// The Android version's OrcaContextMenu: while `expanded`, the menu of
    /// `content` is open at `position`, in pixels from the view's top left as
    /// Compose's IntOffset. iOS closes it when an item is chosen or the user
    /// taps elsewhere, which calls `onDismissRequest`.
    public func orcaContextMenu(
        expanded: Bool,
        position: CGPoint,
        onDismissRequest: @escaping () -> Void,
        @OrcaMenuBuilder content: () -> [OrcaMenuElement]
    ) -> some View {
        #if canImport(UIKit)
        overlay(alignment: .topLeading) {
            MenuAnchor(expanded: expanded, position: position, elements: content(), onDismissRequest: onDismissRequest)
        }
        #else
        // The Mac builds the package for its tests only.
        self
        #endif
    }
}

#if canImport(UIKit)

/// Where orcaContextMenu(expanded:…) opens its menu: an invisible menu button
/// at the position, which opens the menu as its primary action. Touches pass
/// through it to the view below.
private struct MenuAnchor: UIViewRepresentable {
    let expanded: Bool
    let position: CGPoint
    let elements: [OrcaMenuElement]
    let onDismissRequest: () -> Void
    @Environment(\.displayScale) private var displayScale

    func makeUIView(context: Context) -> MenuAnchorView {
        MenuAnchorView()
    }

    func updateUIView(_ view: MenuAnchorView, context: Context) {
        view.update(
            expanded: expanded,
            at: CGPoint(x: position.x / displayScale, y: position.y / displayScale),
            menu: UIMenu(orca: elements),
            onDismiss: onDismissRequest
        )
    }
}

private final class MenuAnchorView: UIView {
    private let button = MenuAnchorButton(type: .custom)

    override init(frame: CGRect) {
        super.init(frame: frame)
        button.showsMenuAsPrimaryAction = true
        // OrcaSlicer's order, also where UIKit opens the menu above the point.
        button.preferredMenuElementOrder = .fixed
        button.isAccessibilityElement = false
        addSubview(button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Never the target of a touch: the view below takes them all.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        nil
    }

    func update(expanded: Bool, at point: CGPoint, menu: UIMenu, onDismiss: @escaping () -> Void) {
        button.onDismiss = onDismiss
        if button.isOpen {
            // The open menu shows the items as they are now.
            button.contextMenuInteraction?.updateVisibleMenu { _ in menu }
        } else {
            button.frame = CGRect(origin: point, size: CGSize(width: 1, height: 1))
        }
        button.menu = menu
        if expanded, !button.isOpen {
            button.isOpen = true
            // On the next turn of the main loop: opened at once, UIKit puts the
            // menu where the button stood before it moved to the point.
            DispatchQueue.main.async { [button] in button.performPrimaryAction() }
        } else if !expanded, button.isOpen {
            button.contextMenuInteraction?.dismissMenu()
        }
    }
}

private final class MenuAnchorButton: UIButton {
    var onDismiss: (() -> Void)?
    var isOpen = false

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        willEndFor configuration: UIContextMenuConfiguration,
        animator: (any UIContextMenuInteractionAnimating)?
    ) {
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
        isOpen = false
        onDismiss?()
    }
}
#endif

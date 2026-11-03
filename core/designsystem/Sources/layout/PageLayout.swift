import SwiftUI

/// The widest a page's content gets on a large window.
public enum OrcaPageWidth {
    /// A settings page: OrcaSlicer's label (OptionsGroup::label_width, 20 em)
    /// and field close together, as in ParamsDialog and PreferencesDialog
    /// (DESIGN_WINDOW_SIZE, 640 px), with room for a finger.
    public static let settings: CGFloat = 600

    /// A page of text and lists, such as About: lines a reader can follow.
    public static let text: CGFloat = 720

    /// The list of pages beside a page (Tab::m_tabctrl, 20 em, and touch room).
    public static let pageList: CGFloat = 240
}

/// The padding at each side that centres content of at most `maxWidth` in `width`.
public func centringPadding(_ width: CGFloat, _ maxWidth: CGFloat) -> CGFloat {
    max((width - maxWidth) / 2, 0)
}

/// A box whose content, such as a lazy list, gets `contentPadding` that keeps
/// its rows at most `maxWidth` wide in the middle, while the list itself, and
/// so its scrolling, spans the whole box.
///
/// iOS: the box fills the room it is given, as BoxWithConstraints in a page
/// does, and its content stacks from the top start; a scroll view takes the
/// padding as the margins of its content (`contentMargins`) or as the padding
/// of its stack.
public struct OrcaCentredContent<Content: View>: View {
    private let maxWidth: CGFloat
    private let content: (EdgeInsets) -> Content

    public init(_ maxWidth: CGFloat, @ViewBuilder content: @escaping (EdgeInsets) -> Content) {
        self.maxWidth = maxWidth
        self.content = content
    }

    public var body: some View {
        GeometryReader { proxy in
            let padding = centringPadding(proxy.size.width, maxWidth)
            content(EdgeInsets(top: 0, leading: padding, bottom: 0, trailing: padding))
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }
}

extension View {
    /// Keeps a column of content at most `maxWidth` wide, in the middle of the width it has.
    public func orcaContentWidth(_ maxWidth: CGFloat) -> some View {
        frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}

/// A page with its list of pages at the start, as OrcaSlicer's settings tabs
/// and Preferences list theirs: `list` in a pane of `listWidth` on the
/// sidebar's colour, `content` in the rest.
public struct OrcaListDetailPanes<List: View, Content: View>: View {
    private let listWidth: CGFloat
    private let list: List
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    public init(listWidth: CGFloat = OrcaPageWidth.pageList, @ViewBuilder list: () -> List, @ViewBuilder content: () -> Content) {
        self.listWidth = listWidth
        self.list = list()
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: 0) {
            list
                .frame(width: listWidth)
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .background(theme.colors.sidebarBackground)
            // VerticalDivider
            Rectangle()
                .fill(theme.colors.separator)
                .frame(width: 1)
                .frame(maxHeight: .infinity)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The list of a window's pages down its side (TabCtrl as Tab and
/// PreferencesDialog fill it): the selected page in bold on the accent's tint,
/// a page with a modified value in the colour of a modified value
/// (Tab::update_changed_tree_ui()). `icons` stand before the titles where the
/// page has one.
public struct OrcaPageList: View {
    private let titles: [String]
    private let selectedIndex: Int
    private let onSelect: (Int) -> Void
    private let modified: [Bool]
    private let icons: [OrcaIconName?]
    @Environment(\.orcaTheme) private var theme

    public init(titles: [String], selectedIndex: Int, onSelect: @escaping (Int) -> Void, modified: [Bool] = [], icons: [OrcaIconName?] = []) {
        self.titles = titles
        self.selectedIndex = selectedIndex
        self.onSelect = onSelect
        self.modified = modified
        self.icons = icons
    }

    public var body: some View {
        let colors = theme.colors
        let withIcons = icons.contains { $0 != nil }
        ScrollView {
            VStack(spacing: 0) {
                ForEach(titles.indices, id: \.self) { index in
                    let selected = index == selectedIndex
                    let isModified = index < modified.count && modified[index]
                    Button { onSelect(index) } label: {
                        HStack(spacing: 0) {
                            if withIcons {
                                if let icon = index < icons.count ? icons[index] : nil {
                                    OrcaIconView(icon, size: theme.dimensions.icon)
                                } else {
                                    Color.clear.frame(width: theme.dimensions.icon, height: theme.dimensions.icon)
                                }
                            }
                            Text(titles[index])
                                .foregroundStyle(isModified ? colors.labelModified : selected ? colors.text : colors.textDimmed)
                                .font(selected ? theme.typography.head14 : theme.typography.body14)
                                .lineLimit(2)
                                .truncationMode(.tail)
                                .padding(.leading, withIcons ? 12 : 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
                        .padding(.horizontal, 16)
                        .background(selected ? colors.accentSelected : Color.clear)
                    }
                    .buttonStyle(.clickable)
                    .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
                }
            }
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

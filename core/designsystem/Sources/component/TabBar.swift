import SwiftUI

/// A page of the main tab bar, as Prepare and Preview in OrcaSlicer. A tab
/// without a `title`, as Home, shows its icon alone, which `description` names.
public struct OrcaTab: Hashable, Sendable {
    public var title: String
    public var icon: OrcaIconName
    public var description: String?

    public init(_ title: String, icon: OrcaIconName, description: String? = nil) {
        self.title = title
        self.icon = icon
        self.description = description
    }
}

/// OrcaSlicer's main tab bar. It runs under the status bar; its content stays
/// below it. With `fillWidth` the tabs share the whole width and `actions` are
/// not shown, for narrow windows.
public struct OrcaTabBar<Actions: View>: View {
    private let tabs: [OrcaTab]
    private let selectedIndex: Int
    private let onSelect: (Int) -> Void
    private let fillWidth: Bool
    private let actions: Actions
    @Environment(\.orcaTheme) private var theme

    public init(
        tabs: [OrcaTab],
        selectedIndex: Int,
        onSelect: @escaping (Int) -> Void,
        fillWidth: Bool = false,
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.tabs = tabs
        self.selectedIndex = selectedIndex
        self.onSelect = onSelect
        self.fillWidth = fillWidth
        self.actions = actions()
    }

    public var body: some View {
        let colors = theme.colors
        HStack(spacing: 0) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, tab in
                let selected = index == selectedIndex
                let content = selected ? colors.onTabBar : colors.onTabBarInactive
                // On a phone the tabs share its width: the selected one with its
                // title, the others with their icons alone, which still name them.
                let iconOnly = fillWidth && !tab.title.isEmpty && !selected
                let titled = !tab.title.isEmpty && !iconOnly
                Button { onSelect(index) } label: {
                    HStack(spacing: 0) {
                        OrcaIconView(tab.icon, tint: content, size: theme.dimensions.icon)
                        if titled {
                            Text(tab.title)
                                .font(theme.typography.body15)
                                .foregroundStyle(content)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(.leading, 8)
                        }
                    }
                    .padding(.horizontal, iconOnly ? 4 : 16)
                    .frame(maxWidth: iconOnly ? .infinity : nil, maxHeight: .infinity)
                    // The selected tab is coloured below the status bar only.
                    .background(selected ? colors.accent : Color.clear, ignoresSafeAreaEdges: [])
                }
                .buttonStyle(.clickable)
                .layoutPriority(iconOnly ? 0 : 1)
                .accessibilityLabel(tab.description ?? tab.title)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
            if !fillWidth {
                // Compose's weight(1f): the actions take what the tabs leave, the
                // tabs being laid out first, and shrink when it is little.
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    actions
                }
                .padding(.horizontal, 12)
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .layoutPriority(-1)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: theme.dimensions.tabBarHeight)
        .modifier(BesideWindowControls())
        .background(colors.tabBar)
        .accessibilityElement(children: .contain)
    }
}

/// iOS: an iPad's window that is not full screen has its close, minimize and
/// resize buttons in the top leading corner (iPadOS 26), over the content: the
/// first tab starts after them, as the system's own bars do. A full screen
/// window and a phone have none.
private struct BesideWindowControls: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad {
            content.containerCornerOffset(.leading, sizeToFit: true)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

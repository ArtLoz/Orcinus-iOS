import SwiftUI

/// Title bar of a sidebar section (Printer, Filament, Process), with its gradient and actions.
public struct OrcaSidebarTitle<Actions: View>: View {
    private let title: String
    private let icon: OrcaIconName
    private let actions: Actions
    @Environment(\.orcaTheme) private var theme

    public init(_ title: String, icon: OrcaIconName, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.icon = icon
        self.actions = actions()
    }

    public var body: some View {
        let colors = theme.colors
        HStack(spacing: 0) {
            OrcaIconView(icon, tint: colors.textSide, size: theme.dimensions.icon)
            Text(title)
                .font(theme.typography.body15)
                .foregroundStyle(colors.text)
                .lineLimit(1)
                .padding(.leading, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            actions
        }
        // The actions of a title, such as the mode switch, take touches up
        // to the edge of the panel; their own padding keeps them in place.
        .padding(.leading, 12)
        .frame(maxWidth: .infinity)
        .frame(height: theme.dimensions.sidebarTitleHeight)
        .background(LinearGradient(colors: [colors.sidebarTitleTop, colors.sidebarTitleBottom], startPoint: .top, endPoint: .bottom))
    }
}

extension OrcaSidebarTitle where Actions == EmptyView {
    public init(_ title: String, icon: OrcaIconName) {
        self.init(title, icon: icon) { EmptyView() }
    }
}

/// Content area under a sidebar title.
public struct OrcaSidebarSection<Content: View>: View {
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(theme.colors.window)
    }
}

/// Heading of a parameter group (Layer height, Seam, ...) with its param_ icon,
/// drawn in its own colours at 18 as StaticLine draws it.
public struct OrcaParameterGroupHeader: View {
    private let title: String
    private let icon: OrcaIconName
    @Environment(\.orcaTheme) private var theme

    public init(_ title: String, icon: OrcaIconName) {
        self.title = title
        self.icon = icon
    }

    public var body: some View {
        let colors = theme.colors
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                OrcaIconView(icon, size: 18)
                Text(title)
                    .font(theme.typography.head14)
                    .foregroundStyle(colors.text)
                    .padding(.leading, 8)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
        }
    }
}

/// A parameter line: label on the left, its control on the right.
public struct OrcaParameterRow<Control: View>: View {
    private let label: String
    private let control: Control
    @Environment(\.orcaTheme) private var theme

    public init(_ label: String, @ViewBuilder control: () -> Control) {
        self.label = label
        self.control = control()
    }

    public var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .font(theme.typography.body14)
                .foregroundStyle(theme.colors.textLabel)
                .frame(maxWidth: .infinity, alignment: .leading)
            control
                .frame(width: 140, alignment: .trailing)
        }
        .frame(minHeight: 40)
        .padding(.leading, 24)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity)
    }
}

/// OrcaSlicer's settings page tabs (Quality, Strength, Support, ...): accent text
/// and underline when selected. The tabs scroll sideways when they do not fit.
/// A tab of `modified` has the colour of a modified value, selected or not
/// (Tab::update_changed_tree_ui()).
public struct OrcaUnderlineTabs: View {
    private let titles: [String]
    private let selectedIndex: Int
    private let onSelect: (Int) -> Void
    private let modified: [Bool]
    @Environment(\.orcaTheme) private var theme

    public init(_ titles: [String], selectedIndex: Int, onSelect: @escaping (Int) -> Void, modified: [Bool] = []) {
        self.titles = titles
        self.selectedIndex = selectedIndex
        self.onSelect = onSelect
        self.modified = modified
    }

    public var body: some View {
        let colors = theme.colors
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(titles.indices, id: \.self) { index in
                        let selected = index == selectedIndex
                        let isModified = modified.indices.contains(index) && modified[index]
                        Button { onSelect(index) } label: {
                            Text(titles[index])
                                .font(selected ? theme.typography.head14 : theme.typography.body14)
                                .foregroundStyle(isModified ? colors.labelModified : selected ? colors.text : colors.textDimmed)
                                .orcaFirstLine()
                                .padding(.vertical, 10)
                                // The underline, as wide as the title.
                                .padding(.bottom, 2)
                                .overlay(alignment: .bottom) {
                                    Rectangle()
                                        .fill(selected ? colors.accent : Color.clear)
                                        .frame(height: 2)
                                }
                                .padding(.horizontal, 10)
                        }
                        .buttonStyle(.orcaPlain)
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
        }
        .frame(maxWidth: .infinity)
    }
}

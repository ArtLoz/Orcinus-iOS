import SwiftUI

private let sheetPadding: CGFloat = 16
private let chipShape = RoundedRectangle(cornerRadius: 16, style: .circular)

/// The small bar at the top of a bottom sheet that shows it can be dragged.
///
/// A bottom sheet of the Android version is iOS's sheet with detents, and the
/// bar is iOS's own drag indicator: OrcaSheetHandle stands where the Android
/// sheet draws its handle, asks the sheet it is in to show the indicator, and
/// keeps the room the Android handle takes, so the content below starts where
/// it does on Android. A screen shows such a sheet as
///
///     .sheet(isPresented: $shown) {
///         VStack(spacing: 0) {
///             OrcaSheetHandle()
///             // The content of the Android version's ModalBottomSheet.
///         }
///         .presentationDetents([.medium, .large])
///         .presentationBackground(theme.colors.window)
///     }
///
/// and a sheet that stays over the screen, as the preview's legend, adds
/// `.interactiveDismissDisabled()` and `.presentationBackgroundInteraction(.enabled)`.
/// Outside a sheet, as in the component previews, it draws the Android
/// version's bar.
public struct OrcaSheetHandle: View {
    @Environment(\.orcaTheme) private var theme
    @Environment(\.isPresented) private var inSheet

    public init() {}

    public var body: some View {
        Capsule(style: .circular)
            .fill(inSheet ? Color.clear : theme.colors.textSide.opacity(0.4))
            .frame(width: 36, height: 4)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .presentationDragIndicator(.visible)
            .accessibilityHidden(true)
    }
}

/// A figure of the preview's summary: an icon, the value, and what it is.
public struct OrcaSummaryItem: Hashable, Sendable {
    public var icon: OrcaIconName
    public var value: String
    public var caption: String

    public init(icon: OrcaIconName, value: String, caption: String) {
        self.icon = icon
        self.value = value
        self.caption = caption
    }
}

/// The preview's key figures side by side, as the collapsed bottom sheet shows them.
public struct OrcaSummaryRow: View {
    private let items: [OrcaSummaryItem]
    @Environment(\.orcaTheme) private var theme
    /// The width inside the padding, which BoxWithConstraints gives the Android version.
    @State private var maxWidth: CGFloat?

    public init(_ items: [OrcaSummaryItem]) {
        self.items = items
    }

    public var body: some View {
        let colors = theme.colors
        // A narrow panel (the legend over a tablet's canvas) keeps the figures
        // whole: the icons give way before the numbers do.
        let showIcons = items.isEmpty || (maxWidth ?? .infinity) / CGFloat(items.count) >= summaryItemWithIconMinWidth
        HStack(alignment: .top, spacing: 12) {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                HStack(spacing: 0) {
                    if showIcons {
                        OrcaIconView(item.icon, tint: colors.textSide, size: 18)
                            .frame(width: 36, height: 36)
                            .background(colors.accentSubtle, in: Circle())
                            .padding(.trailing, 8)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.value)
                            .font(theme.typography.head14)
                            .foregroundStyle(colors.text)
                            .lineLimit(1)
                        Text(item.caption)
                            .font(theme.typography.body11)
                            .foregroundStyle(colors.textSide)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { maxWidth = $0 }
        .padding(.horizontal, sheetPadding)
    }
}

/// The width a figure needs beside its icon to show a time like 10m54s whole.
private let summaryItemWithIconMinWidth: CGFloat = 112

/// Choices as a row of chips that scrolls sideways, the selected one filled with the accent.
public struct OrcaChoiceChips: View {
    private let items: [String]
    private let selected: Int
    private let onSelect: (Int) -> Void
    @Environment(\.orcaTheme) private var theme

    public init(_ items: [String], selected: Int, onSelect: @escaping (Int) -> Void) {
        self.items = items
        self.selected = selected
        self.onSelect = onSelect
    }

    public var body: some View {
        let colors = theme.colors
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items.indices, id: \.self) { index in
                    let isSelected = index == selected
                    Button { onSelect(index) } label: {
                        Text(items[index])
                            .font(theme.typography.body13)
                            .foregroundStyle(isSelected ? colors.onAccent : colors.text)
                            .orcaFirstLine()
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                            .background(isSelected ? colors.accent : Color.clear, in: chipShape)
                            .overlay(chipShape.strokeBorder(isSelected ? colors.accent : colors.border, lineWidth: 1))
                    }
                    .buttonStyle(.clickable(in: chipShape))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, sheetPadding)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .frame(maxWidth: .infinity)
    }
}

/// A titled group of the legend.
public struct OrcaLegendSection<Content: View>: View {
    private let title: String
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    public init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(theme.typography.head12)
                .foregroundStyle(theme.colors.textSide)
                .padding(EdgeInsets(top: 16, leading: sheetPadding, bottom: 4, trailing: sheetPadding))
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A line of the legend: what `color` stands for, its `detail` (time and
/// share), a bar of its `share` of the print, the `usage` at the end, and, when
/// `visible` is set, the eye that shows or hides it; a tap on the line does too.
public struct OrcaLegendItem: View {
    private let color: Color
    private let title: String
    private let detail: String?
    private let share: Float?
    private let usage: String?
    private let usageDetail: String?
    private let visible: Bool?
    private let onToggle: (() -> Void)?
    @Environment(\.orcaTheme) private var theme
    @Environment(\.self) private var environment

    public init(
        color: Color,
        title: String,
        detail: String?,
        share: Float?,
        usage: String?,
        usageDetail: String?,
        visible: Bool?,
        onToggle: (() -> Void)?
    ) {
        self.color = color
        self.title = title
        self.detail = detail
        self.share = share
        self.usage = usage
        self.usageDetail = usageDetail
        self.visible = visible
        self.onToggle = onToggle
    }

    public var body: some View {
        if let onToggle {
            // Role.Checkbox: the line is a toggle, on while it is shown.
            OrcaToggle(isOn: visible != false, onToggle: onToggle) { line }
        } else {
            line
        }
    }

    private var line: some View {
        let colors = theme.colors
        let shown = visible != false
        // color.copy(alpha = color.alpha * 0.3f), and color.copy(alpha = 0.3f) in the bar.
        let swatch = shown ? color : color.opacity(0.3)
        var faded = color.resolve(in: environment)
        let alpha = faded.opacity
        faded.opacity = 0.3
        let bar = shown ? color : Color(faded)
        return HStack(spacing: 0) {
            Circle()
                .fill(swatch)
                .frame(width: 14, height: 14)
                .background { if alpha > 0 && alpha < 1 { Checkerboard().clipShape(Circle()) } }
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(theme.typography.body14)
                    .foregroundStyle(shown ? colors.text : colors.textSide)
                    .lineLimit(1)
                if let share {
                    Capsule(style: .circular)
                        .fill(colors.border.opacity(0.6))
                        .frame(height: 3)
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                Capsule(style: .circular)
                                    .fill(bar)
                                    .frame(width: proxy.size.width * CGFloat(min(max(share, 0), 1)), height: 3)
                            }
                        }
                        .padding(.top, 4)
                        .padding(.bottom, 2)
                }
                if let detail {
                    Text(detail)
                        .font(theme.typography.body12)
                        .foregroundStyle(colors.textSide)
                        .orcaFirstLine()
                }
            }
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            if usage != nil || usageDetail != nil {
                VStack(alignment: .trailing, spacing: 0) {
                    if let usage {
                        Text(usage)
                            .font(theme.typography.body13)
                            .foregroundStyle(colors.text)
                            .orcaFirstLine()
                    }
                    if let usageDetail {
                        Text(usageDetail)
                            .font(theme.typography.body12)
                            .foregroundStyle(colors.textSide)
                            .orcaFirstLine()
                    }
                }
                .padding(.leading, 12)
            }
            if let visible {
                // OrcaSlicer's eye keeps its own ORCA colour; the closed one is dimmed.
                OrcaIconView(visible ? .imVisible : .imHidden, tint: visible ? nil : colors.textSide, size: 20)
                    .padding(.leading, 12)
            }
        }
        .padding(.horizontal, sheetPadding)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }
}

/// add_swatch() of GCodeViewer.cpp: a translucent filament's swatch goes over
/// the checkerboard of the sidebar's clear swatch, four squares a side, white
/// and light grey.
private struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let cell = CGSize(width: size.width / 4, height: size.height / 4)
            for i in 0..<4 {
                for j in 0..<4 {
                    let square = CGRect(origin: CGPoint(x: CGFloat(i) * cell.width, y: CGFloat(j) * cell.height), size: cell)
                    context.fill(Path(square), with: .color((i + j) % 2 == 0 ? .white : checkerGrey))
                }
            }
        }
    }
}

/// IM_COL32(217, 217, 217, 255) of add_swatch().
private let checkerGrey = Color(0xFFD9_D9D9)

/// A colour range step by step, as the desktop legend lists it: each step's
/// colour beside its value, in the given order. The swatches stand one on
/// another as a bar.
public struct OrcaColorSteps: View {
    private let steps: [(Color, String)]
    @Environment(\.orcaTheme) private var theme

    public init(_ steps: [(Color, String)]) {
        self.steps = steps
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(steps.indices, id: \.self) { index in
                let (color, value) = steps[index]
                let top: CGFloat = index == 0 ? 3 : 0
                let bottom: CGFloat = index == steps.count - 1 ? 3 : 0
                HStack(spacing: 0) {
                    UnevenRoundedRectangle(
                        topLeadingRadius: top,
                        bottomLeadingRadius: bottom,
                        bottomTrailingRadius: bottom,
                        topTrailingRadius: top,
                        style: .circular
                    )
                    .fill(color)
                    .frame(width: 16)
                    Text(value)
                        .font(theme.typography.body13)
                        .foregroundStyle(theme.colors.text)
                        .padding(.leading, 12)
                }
                .frame(height: 22)
            }
        }
        .padding(.horizontal, sheetPadding)
        .padding(.vertical, 8)
    }
}

/// A label and its value on one line of the legend, the value at the end.
public struct OrcaLegendValue: View {
    private let label: String
    private let value: String
    private let emphasized: Bool
    @Environment(\.orcaTheme) private var theme

    public init(_ label: String, value: String, emphasized: Bool = false) {
        self.label = label
        self.value = value
        self.emphasized = emphasized
    }

    public var body: some View {
        let colors = theme.colors
        HStack(spacing: 0) {
            Text(label)
                .font(theme.typography.body14)
                .foregroundStyle(colors.textSide)
                .frame(maxWidth: .infinity, alignment: .leading)
            // Body14 in bold is Head14.
            Text(value)
                .font(emphasized ? theme.typography.head14 : theme.typography.body14)
                .foregroundStyle(colors.text)
                .orcaFirstLine()
                .layoutPriority(1)
        }
        .padding(.horizontal, sheetPadding)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
    }
}

/// Space between the groups of a sheet.
public struct OrcaSheetSpacer: View {
    public init() {}

    public var body: some View {
        Color.clear.frame(width: 1, height: 8)
    }
}

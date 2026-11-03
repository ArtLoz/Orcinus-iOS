// Compose's layouts and modifiers that the Android version's views use and
// SwiftUI has not: FlowRow, widthIn(max), a column that scrolls once it
// reaches a height, and a row that toggles.

import CoreDesignSystem
import SwiftUI

/// Compose's `toggleable(value, role)` of a row, such as a check box and its
/// text: a SwiftUI Toggle, so VoiceOver reads its state, drawn by its label
/// alone, a button which a tap toggles. A control in the label that takes taps
/// itself, as OrcaSwitch does, keeps them. The row ripples as toggleable's
/// indication does, in `shape` when Compose clips the row to it first; a nil
/// `ripple` is `indication = null`.
public struct RowToggleStyle: ToggleStyle {
    private let ripple: OrcaRipple?
    private let shape: AnyShape

    public init(_ ripple: OrcaRipple? = OrcaRipple(), in shape: some Shape = Rectangle()) {
        self.ripple = ripple
        self.shape = AnyShape(shape)
    }

    public func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .buttonStyle(OrcaClickableButtonStyle(ripple, in: shape))
    }
}

/// Compose's FlowRow: the children side by side, `horizontalSpacing` apart,
/// in as many lines as the width takes, `verticalSpacing` apart, each child at
/// the top of its line.
public struct FlowRow: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    public init(horizontalSpacing: CGFloat, verticalSpacing: CGFloat) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(subviews, maxWidth: proposal.width ?? .infinity)
        let width = lines.map { $0.width }.max() ?? 0
        let height = lines.reduce(0) { $0 + $1.height } + verticalSpacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, maxWidth: bounds.width) {
            var x = bounds.minX
            for (index, size) in line.items {
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
                x += size.width + horizontalSpacing
            }
            y += line.height + verticalSpacing
        }
    }

    private struct Line {
        var items: [(Int, CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    /// The children line by line: a child goes on the next line where it would pass `maxWidth`.
    private func lines(_ subviews: Subviews, maxWidth: CGFloat) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let width = line.items.isEmpty ? size.width : line.width + horizontalSpacing + size.width
            if !line.items.isEmpty && width > maxWidth {
                lines.append(line)
                line = Line()
                line.width = size.width
            } else {
                line.width = width
            }
            line.items.append((index, size))
            line.height = max(line.height, size.height)
        }
        if !line.items.isEmpty { lines.append(line) }
        return lines
    }
}

/// Compose's `widthIn(max = maxWidth)`: the content as wide as it wants to be,
/// up to `maxWidth`, where SwiftUI's `frame(maxWidth:)` takes the width it is
/// offered up to that, whatever the content's.
public struct WidthAtMost: Layout {
    let maxWidth: CGFloat

    public init(maxWidth: CGFloat) {
        self.maxWidth = maxWidth
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        return content.sizeThatFits(ProposedViewSize(width: min(proposal.width ?? .infinity, maxWidth), height: proposal.height))
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

/// Compose's `heightIn(max = maxHeight).verticalScroll()` of a column: as
/// tall as its content up to `maxHeight`, past which it scrolls.
public struct ScrollingColumn<Content: View>: View {
    private let maxHeight: CGFloat
    private let content: Content
    @State private var height: CGFloat = 0

    public init(maxHeight: CGFloat, @ViewBuilder content: () -> Content) {
        self.maxHeight = maxHeight
        self.content = content()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(height, maxHeight))
    }
}

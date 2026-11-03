import SwiftUI

/// OrcaSlicer's sidebar collapse button (collapse.svg) in the top-left corner of
/// the canvas.
public struct OrcaSidebarToggle: View {
    private let contentDescription: String
    private let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    public init(contentDescription: String, onClick: @escaping () -> Void) {
        self.contentDescription = contentDescription
        self.onClick = onClick
    }

    public var body: some View {
        Button(action: onClick) {
            OrcaIconView(.collapse, size: theme.dimensions.icon)
                .frame(width: 36, height: 36)
                .orcaSurface(theme.colors.canvasPanel, in: theme.shapes.canvasPanel, elevation: 2)
                .indication(in: theme.shapes.canvasPanel)
                .orcaMinimumTouchTarget()
        }
        .buttonStyle(.orcaPlain)
        .accessibilityLabel(contentDescription)
    }
}

/// A label and its value in OrcaInfoPanel.
public struct OrcaInfoItem: Hashable, Sendable {
    public var label: String
    public var value: String

    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

/// A panel docked to the bottom edge of the canvas, in the style of OrcaSlicer's
/// "Sliced Info" box: a title and label-value pairs in two columns. The
/// background runs under the home indicator; the content stays above it.
public struct OrcaInfoPanel: View {
    private let title: String
    private let items: [OrcaInfoItem]
    @Environment(\.orcaTheme) private var theme

    public init(title: String, items: [OrcaInfoItem]) {
        self.title = title
        self.items = items
    }

    public var body: some View {
        let colors = theme.colors
        let shape = UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12, style: .circular)
        // items.chunked(2)
        let pairs = stride(from: 0, to: items.count, by: 2).map { Array(items[$0..<min($0 + 2, items.count)]) }
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(theme.typography.head14)
                .foregroundStyle(colors.text)
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
                .padding(.vertical, 8)
            ForEach(pairs.indices, id: \.self) { index in
                let pair = pairs[index]
                HStack(spacing: 0) {
                    ForEach(pair.indices, id: \.self) { column in
                        let item = pair[column]
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.label)
                                .font(theme.typography.body12)
                                .foregroundStyle(colors.textSide)
                                .lineLimit(1)
                            Text(item.value)
                                .font(theme.typography.head14)
                                .foregroundStyle(colors.text)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if pair.count == 1 {
                        Color.clear
                            .frame(height: 0)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            shape
                .orcaFill(colors.window, elevation: 8)
                .ignoresSafeArea(edges: [.bottom, .horizontal])
        }
    }
}

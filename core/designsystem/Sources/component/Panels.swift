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
                .background(theme.colors.canvasPanel, in: theme.shapes.canvasPanel)
                .compositingGroup()
                // Compose's shadow(2.dp): a material elevation of 2.
                .shadow(color: .black.opacity(0.24), radius: 1.5, y: 1)
        }
        .buttonStyle(.orcaPlain)
        .orcaMinimumTouchTarget()
        .accessibilityLabel(contentDescription)
    }
}

import SwiftUI

// OrcaPageTopBar is iOS's navigation bar in the colours of the tab bar, with
// the system's back button and gesture: OrcaPage in the app.

/// A line of a list page that opens another page: title, optional details, and a chevron.
public struct OrcaListRow: View {
    private let title: String
    private let onClick: () -> Void
    private let details: String?
    @Environment(\.orcaTheme) private var theme

    public init(_ title: String, onClick: @escaping () -> Void, details: String? = nil) {
        self.title = title
        self.onClick = onClick
        self.details = details
    }

    public var body: some View {
        let colors = theme.colors
        VStack(spacing: 0) {
            Button(action: onClick) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title)
                            .font(theme.typography.body15)
                            .foregroundStyle(colors.text)
                        if let details {
                            Text(details)
                                .font(theme.typography.body12)
                                .foregroundStyle(colors.textSide)
                                .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    OrcaIconView(.hmsArrow, tint: colors.textSide, size: theme.dimensions.iconSmall)
                        .padding(.leading, 8)
                }
                .padding(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 12))
                .frame(minHeight: theme.dimensions.minimumTouchTarget)
            }
            .buttonStyle(.clickable)
            Rectangle()
                .fill(colors.separator)
                .frame(height: 1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A text link in the accent colour, with a touch target of its own.
public struct OrcaLink: View {
    private let text: String
    private let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    public init(_ text: String, onClick: @escaping () -> Void) {
        self.text = text
        self.onClick = onClick
    }

    public var body: some View {
        Button(action: onClick) {
            Text(text)
                .font(theme.typography.body14)
                .foregroundStyle(theme.colors.accent)
                .padding(.vertical, 4)
                .indication(in: theme.shapes.control)
                .orcaMinimumTouchTarget()
        }
        .buttonStyle(.orcaPlain)
    }
}

import SwiftUI

/// How much of OrcaSlicer's desktop layout fits the window.
public enum OrcaWindowLayout: Hashable, Sendable {
    /// Phone in portrait: panels move into sheets, actions next to the thumb.
    case compact

    /// Landscape phone, tablet: sidebar beside the canvas, actions in the tab bar.
    case wide

    /// Wide from 600 points of window width, the lower bound of Android's medium
    /// width class, which the Android version's currentOrcaWindowLayout() reads.
    /// A size class would not do: an iPhone in landscape is compact in height
    /// and regular only on the largest models, while Android counts it as Wide.
    public init(windowWidth: CGFloat) {
        self = windowWidth >= 600 ? .wide : .compact
    }
}

extension EnvironmentValues {
    /// currentOrcaWindowLayout(): set at the root by `orcaWindowLayout()`.
    @Entry public var orcaWindowLayout: OrcaWindowLayout = .compact
}

extension View {
    /// Measures the window this view fills, safe areas included, and gives the
    /// views inside its OrcaWindowLayout. Apply it once, at the root.
    public func orcaWindowLayout() -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
            self
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.orcaWindowLayout, OrcaWindowLayout(windowWidth: width))
        }
    }
}

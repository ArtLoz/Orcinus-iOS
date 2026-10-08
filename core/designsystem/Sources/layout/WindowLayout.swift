import SwiftUI

/// How much of OrcaSlicer's desktop layout fits the window, by Material's width
/// classes: compact below 600 points, medium up to 840 points, expanded from there.
public enum OrcaWindowLayout: Hashable, Sendable {
    /// Phone in portrait: panels move into sheets, actions next to the thumb.
    case compact

    /// Tablet in portrait: the canvas keeps the whole width and the sidebar
    /// opens over it; the canvas and the tab bar as on desktop.
    case medium

    /// Tablet in landscape, desktop window: the sidebar docked beside the canvas, as on desktop.
    case expanded

    /// Wider than a phone: the canvas's toolbars, windows and panels as on desktop, the slice button in the tab bar.
    public var wide: Bool { self != .compact }

    /// The sidebar stands beside the content; otherwise it opens over it (orcaSidebarDocked).
    public var docksSidebar: Bool { self == .expanded }

    /// Medium from 600 points of window width and expanded from 840, the lower
    /// bounds of Android's medium and expanded width classes, which the Android
    /// version's currentOrcaWindowLayout() reads. A size class would not do: an
    /// iPhone in landscape is compact in height and regular only on the largest
    /// models, while Android counts it by its width.
    public init(windowWidth: CGFloat) {
        self =
            if windowWidth >= expandedWidth { .expanded }
            else if windowWidth >= mediumWidth { .medium }
            else { .compact }
    }
}

/// WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND, WIDTH_DP_EXPANDED_LOWER_BOUND and
/// WIDTH_DP_LARGE_LOWER_BOUND, and HEIGHT_DP_MEDIUM_LOWER_BOUND, in points.
private let mediumWidth: CGFloat = 600
private let expandedWidth: CGFloat = 840
private let largeWidth: CGFloat = 1200
private let mediumHeight: CGFloat = 480

extension EnvironmentValues {
    /// currentOrcaWindowLayout(): set at the root by `orcaWindowLayout()`.
    @Entry public var orcaWindowLayout: OrcaWindowLayout = .compact

    /// currentOrcaWindowTall(): whether the window is at least Material's medium
    /// height (480 points), with room for a column of tools beside the canvas; a
    /// phone in landscape is wide but not tall. Set at the root by `orcaWindowLayout()`.
    @Entry public var orcaWindowTall = true

    /// The size of the window, safe areas included, as `orcaWindowLayout()`
    /// measures it; zero without it. The sidebar's width and the dialogs, which
    /// keep within the window, read it.
    @Entry var orcaWindowSize = CGSize.zero

    /// currentOrcaSidebarDocked(): whether the sidebar stands beside the content
    /// rather than opening over it.
    public var orcaSidebarDocked: Bool { orcaWindowLayout.docksSidebar }

    /// currentOrcaSidebarWidth(): the width of the docked sidebar: wider on a
    /// large window (from 1200 points), as OrcaSlicer's sidebar is at least 39 em
    /// (Sidebar::Sidebar(), msw_rescale()), so the names of the presets and of
    /// the plate type fit.
    var orcaSidebarWidth: CGFloat {
        orcaWindowSize.width >= largeWidth ? orcaTheme.dimensions.sidebarWidthLarge : orcaTheme.dimensions.sidebarWidth
    }
}

extension View {
    /// Measures the window this view fills, safe areas included, and gives the
    /// views inside its OrcaWindowLayout, whether it is tall, and its size.
    /// Apply it once, at the root.
    public func orcaWindowLayout() -> some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let size = CGSize(width: proxy.size.width + insets.leading + insets.trailing, height: proxy.size.height + insets.top + insets.bottom)
            self
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.orcaWindowLayout, OrcaWindowLayout(windowWidth: size.width))
                .environment(\.orcaWindowTall, size.height >= mediumHeight)
                .environment(\.orcaWindowSize, size)
        }
    }
}

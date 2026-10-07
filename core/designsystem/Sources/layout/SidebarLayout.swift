import SwiftUI

private let sidebarTogglePadding: CGFloat = 8

/// The width the sidebar collapse button takes at the start of the canvas,
/// touch target included. OrcaSlicer starts the canvas toolbar after it
/// (GLCanvas3D::get_main_toolbar_offset).
public let OrcaSidebarToggleSpace: CGFloat = sidebarTogglePadding * 2 + 48

/// Material's modal drawer, which the Android version's compact sidebar is:
/// at most 360 points wide, with rounded trailing corners, over a black scrim at 32 %.
private let drawerMaximumWidth: CGFloat = 360
private let drawerCornerRadius: CGFloat = 16
private let scrimOpacity = 0.32

/// The main window with OrcaSlicer's sidebar.
///
/// - Wide: the tab bar spans the top; below it the sidebar is docked beside the
///   content and collapses, as on desktop.
/// - Compact: the sidebar is a drawer over the whole screen, tab bar included.
///   It opens with the collapse button and closes with a swipe, a tap on the
///   scrim, or VoiceOver's escape gesture. It does not open with a swipe: the
///   left edge belongs to the system's back gesture, and a page in the content
///   (the printer's web page) takes sideways drags itself.
///
/// OrcaSlicer's collapse button sits in the top-left corner of the content in
/// both layouts.
public struct OrcaSidebarLayout<TopBar: View, Sidebar: View, Content: View>: View {
    private let layout: OrcaWindowLayout
    @Binding private var sidebarVisible: Bool
    private let toggleDescription: String
    private let topBar: TopBar
    private let sidebar: Sidebar
    private let content: Content
    @Environment(\.orcaTheme) private var theme
    @GestureState private var drawerDrag: CGFloat = 0

    public init(
        layout: OrcaWindowLayout,
        sidebarVisible: Binding<Bool>,
        toggleDescription: String,
        @ViewBuilder topBar: () -> TopBar,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder content: () -> Content
    ) {
        self.layout = layout
        self._sidebarVisible = sidebarVisible
        self.toggleDescription = toggleDescription
        self.topBar = topBar()
        self.sidebar = sidebar()
        self.content = content()
    }

    public var body: some View {
        Group {
            switch layout {
            case .wide: wide
            case .compact: compact
            }
        }
        .animation(.easeInOut(duration: 0.25), value: sidebarVisible)
    }

    private var contentWithToggle: some View {
        ZStack(alignment: .topLeading) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            OrcaSidebarToggle(contentDescription: toggleDescription) { sidebarVisible.toggle() }
                .padding(sidebarTogglePadding)
        }
    }

    private var wide: some View {
        VStack(spacing: 0) {
            topBar
            HStack(spacing: 0) {
                if sidebarVisible {
                    sidebar
                        .frame(width: theme.dimensions.sidebarWidth)
                        .frame(maxHeight: .infinity)
                        .background(theme.colors.window)
                        .transition(.move(edge: .leading))
                }
                contentWithToggle
            }
        }
    }

    private var compact: some View {
        GeometryReader { proxy in
            let drawerWidth = min(drawerMaximumWidth, proxy.size.width)
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    topBar
                    contentWithToggle
                }
                .accessibilityHidden(sidebarVisible)
                if sidebarVisible {
                    Color.black.opacity(scrimOpacity)
                        .ignoresSafeArea()
                        .onTapGesture { sidebarVisible = false }
                        .transition(.opacity)
                        .accessibilityHidden(true)
                    sidebar
                        .frame(width: drawerWidth)
                        .frame(maxHeight: .infinity)
                        .background(
                            UnevenRoundedRectangle(bottomTrailingRadius: drawerCornerRadius, topTrailingRadius: drawerCornerRadius)
                                .fill(theme.colors.window)
                                .ignoresSafeArea()
                        )
                        .offset(x: min(0, drawerDrag))
                        .gesture(
                            DragGesture(minimumDistance: 12)
                                .updating($drawerDrag) { value, state, _ in state = value.translation.width }
                                .onEnded { value in
                                    // Closes past half its width, or on a fling towards the edge.
                                    if value.translation.width < -drawerWidth / 2 || value.predictedEndTranslation.width < -drawerWidth {
                                        sidebarVisible = false
                                    }
                                }
                        )
                        .transition(.move(edge: .leading))
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape) { sidebarVisible = false }
                }
            }
        }
    }
}

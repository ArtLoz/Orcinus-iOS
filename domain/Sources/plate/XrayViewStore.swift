import CoreConcurrency

/// Plater::priv::show_xray: the canvas menu's "X-Ray", which the Prepare
/// page's 3D views draw the volumes see-through with and the preview's menu
/// shows; one for the whole app as long as it runs, not kept in OrcaSlicer.conf
/// (Plater::toggle_show_xray()).
public final class XrayViewStore: Sendable {
    private let state = StateFlow(false)
    public var shown: StateFlow<Bool> { state }

    public init() {}

    /// Plater::toggle_show_xray()
    public func toggle() { state.update { $0.toggle() } }
}

// Port of :render:gcode ToolpathsMemory.kt of the Android version.

import Foundation

/// What OrcaSlicer's preview keeps from one G-code to the next, which every
/// [ToolpathsLayer] of the page shares: the viewer's settings, which
/// libvgcode::Viewer::load() leaves as they were (ViewerImpl::reset() keeps
/// m_settings) — the view type, the feature types and options shown, the time
/// mode —, what GCodeViewer last applied a default view type for
/// (m_applied_default_view_type_key), and the layer slider's span, which
/// Preview::update_layers_slider() keeps at its heights.
public final class ToolpathsMemory: @unchecked Sendable {
    /// Kotlin's synchronized(memory): the layers read and write it on their GL threads.
    internal let lock = NSLock()
    internal var viewType: ToolpathsViewType?
    internal var appliedDefaultViewTypeKey: String?
    internal var roleVisibility: [ToolpathsRole: Bool] = [:]
    internal var optionVisibility: [ToolpathsOption: Bool] = [:]
    internal var timeMode = ToolpathsTimeMode.normal

    /// The slider's span the last G-code showed; null before any.
    internal var span: LayerSpan?

    /// iOS: what beltView and beltShowDesigned hold, under the lock, since the
    /// layers write the first off the main thread.
    internal var beltViewShown = false
    private var beltDesigned = true

    /// GCodeViewer::m_belt_view_enabled of the G-code loaded last: belt
    /// G-code (is_belt_view()), whose designed view the View menu and the B key toggle.
    public var beltView: Bool { lock.withLock { beltViewShown } }

    /// GCodeViewer::m_belt_show_designed: belt G-code shows its designed (upright) view, else its raw G-code.
    public var beltShowDesigned: Bool {
        get { lock.withLock { beltDesigned } }
        set { lock.withLock { beltDesigned = newValue } }
    }

    public init() {}
}

/// The layer slider's span: the heights of its ends, whether they stood at the
/// slider's ends (IMSlider::is_lower_at_min() and is_higher_at_max()), and
/// the height of its top layer (GetMaxValueD()).
internal struct LayerSpan: Hashable, Sendable {
    var lowZ: Float
    var highZ: Float
    var lowerAtMin: Bool
    var higherAtMax: Bool
    var maxZ: Float
}

/// Preview::update_layers_slider() for new layers [zs] after [previous]: a
/// slider that was empty, or whose top height changed, shows every layer;
/// otherwise an end that stood at the slider's end stays there, and the other
/// goes to the layer of its height (find_close_layer_idx()), or to the end
/// when no layer has it.
internal func spanAfterReload(_ previous: LayerSpan?, _ zs: [Float]) -> (first: Int, second: Int) {
    let last = max(zs.count - 1, 0)
    if zs.isEmpty { return (0, 0) }
    let full = previous == nil || abs(zs[zs.count - 1] - previous!.maxZ) > spanEpsilon
    let snapToMin = full || previous!.lowerAtMin
    let snapToMax = full || previous!.higherAtMax
    let low = snapToMin ? 0 : closeLayer(zs, previous!.lowZ) ?? 0
    let high = snapToMax ? last : closeLayer(zs, previous!.highZ) ?? last
    // IMSlider::SetSelectionSpan(): the higher end never stands below the lower.
    return (low, max(high, low))
}

/// find_close_layer_idx(): the layer at [z] within the epsilon; null for none.
private func closeLayer(_ zs: [Float], _ z: Float) -> Int? {
    // minByOrNull: the first of the closest.
    guard let index = zs.indices.min(by: { abs(zs[$0] - z) < abs(zs[$1] - z) }) else { return nil }
    return abs(zs[index] - z) < spanEpsilon ? index : nil
}

/// epsilon() of Preview::update_layers_slider(), for heights the G-code writes as floats.
private let spanEpsilon: Float = 1e-6

import CoreModel

/// The layer slider's codes (IMSlider's TickCodeInfo, Plater's
/// EVT_CUSTOMEVT_TICKSCHANGED): a pause, a filament change, the printer's
/// template or G-code of the user's own where a layer starts. They stay with
/// the plate and reach the next slice; the G-code sliced before no longer
/// matches them, but the preview keeps showing it, as the desktop app does.
public final class EditLayerGcodesUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    /// IMSlider::add_code_as_tick(): a code of [type] on the layer at
    /// [printZ]; a filament change there takes [filament], and a pause or a
    /// template on a layer that has a code already changes nothing.
    public func add(_ printZ: Double, _ type: LayerGcodeType, _ filament: Int = 0) {
        repository.update { state in
            guard let rules = state.result?.layerGcodeRules else { return }
            if rules.sequential || state.busy { return }
            if type == .template && !rules.hasTemplate { return }
            if type == .toolChange && (!rules.canChangeFilament || state.filamentCount() <= 1) { return }
            let extruder = filament > 0 ? filament : state.onlyExtruder()
            let existing = state.layerGcodes.first { $0.onLayer(printZ) }
            let code: LayerGcode
            if existing == nil {
                code = LayerGcode(printZ: printZ, type: type, extruder: extruder, color: type == .toolChange ? state.filamentColor(extruder) : "")
            } else if let existing, type == .toolChange && existing.type == .toolChange {
                // TickCodeInfo::switch_code_for_tick(): a filament change switches to the other filament.
                var switched = existing
                switched.extruder = extruder
                switched.color = state.filamentColor(extruder)
                code = switched
            } else {
                return
            }
            state.layerGcodes = (state.layerGcodes.filter { $0 != existing } + [code]).stableSorted(by: \.printZ)
        }
    }

    /// IMSlider::add_custom_gcode(): [gcode] of the user's own on the layer, in place of the code it had.
    public func addCustom(_ printZ: Double, _ gcode: String) {
        repository.update { state in
            guard let rules = state.result?.layerGcodeRules else { return }
            if rules.sequential || state.busy { return }
            let code = LayerGcode(printZ: printZ, type: .custom, extruder: state.onlyExtruder(), extra: gcode)
            state.layerGcodes = (state.layerGcodes.filter { !$0.onLayer(printZ) } + [code]).stableSorted(by: \.printZ)
        }
    }

    /// IMSlider::delete_tick()
    public func delete(_ printZ: Double) {
        repository.update { state in
            if state.busy || !state.layerGcodes.contains(where: { $0.onLayer(printZ) }) { return }
            state.layerGcodes = state.layerGcodes.filter { !$0.onLayer(printZ) }
        }
    }
}

// The member extensions of EditLayerGcodesUseCase, which Swift keeps outside the class.

private extension PlateState {
    /// std::max(1, m_only_extruder): the filament the plate prints with, the first one without any.
    func onlyExtruder() -> Int { flushing.filaments.first.flatMap { filamentCount() > 1 ? $0 : nil } ?? 1 }

    func filamentCount() -> Int { profiles?.allFilaments.count ?? 1 }

    /// TickCodeInfo::get_color_for_tick() of a filament change: the filament's colour.
    func filamentColor(_ filament: Int) -> String { presets?.filamentColors.getOrNull(filament - 1) ?? "" }
}

extension LayerGcode {
    /// Whether the code stands on the layer at [printZ] (the slider keeps one code per tick).
    public func onLayer(_ printZ: Double) -> Bool { abs(self.printZ - printZ) < layerEpsilon }
}

extension Array where Element == LayerGcode {
    /// IMSlider::SetTicksValues() for a new slice: a print by object keeps no
    /// codes, and one that cannot change filament keeps no filament change.
    func allowedBy(_ rules: LayerGcodeRules, _ lastSpiralVase: Bool) -> [LayerGcode] {
        // Preview::check_layers_slider_values(): the codes past the last layer.
        let onLayers = filter { !($0.printZ - layerEpsilon > rules.topZ) }
        // last_spiral_vase_status: a print that turned into a spiral vase or out of one keeps none.
        if rules.spiralVase != lastSpiralVase { return [] }
        if rules.sequential { return [] }
        if !rules.canChangeFilament { return onLayers.filter { $0.type != .toolChange } }
        return onLayers
    }
}

private let layerEpsilon = 1e-4

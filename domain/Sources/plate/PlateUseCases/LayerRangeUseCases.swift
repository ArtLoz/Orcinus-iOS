// Port of :domain PlateUseCases.kt of the Android version, from
// AddLayerRangeUseCase to RANGE_ORDER: the height ranges of an object, and,
// between them as in Kotlin, the warnings of the jobs on locked plates.

import CoreModel
import SlicingAPI

/// ObjectList::layers_editing() and add_layer_range_after_current(): a height
/// range of the object, which prints with a layer height of its own. The first
/// range the desktop app adds is 0 to 2 mm; every later one starts where the
/// range it follows ends and is 2 mm high, unless a range comes after it (the
/// next by its heights): a range that touches it splits in two, and a gap up to
/// it is filled, each only with room for the printer's least layer heights
/// (get_min_layer_height()); a next range that overlaps it leaves nothing to
/// add. The range starts with the settings of get_default_layer_config(): the
/// layer height of the object or of the process, and the object's filament.
/// G-code sliced before no longer applies.
public final class AddLayerRangeUseCase: Sendable {
    private let repository: any PlateRepository
    private let editor: any PresetSettingsEditor

    public init(repository: any PlateRepository, editor: any PresetSettingsEditor) {
        self.repository = repository
        self.editor = editor
    }

    /// [after] is the range the new one follows; null adds the first one.
    public func callAsFunction(_ mesh: ScenePath, _ after: LayerRangeId? = nil) async -> LayerRangeId? {
        guard let owner = repository.state.value.objects.withMesh(mesh) else { return nil }
        guard case .success(let success) = await editor.defaultLayerConfig(objectSettings: owner.settings) else { return nil }
        let defaults = success.settings
        var added: LayerRangeId?
        repository.update { state in
            added = nil
            let target = state.objects.withMesh(mesh)
            guard let target, !state.busy else { return }
            let ranges = target.layerRanges
            let current = after.flatMap { ranges.getOrNull($0.index) }
            let next = after.flatMap { ranges.getOrNull($0.index + 1) }
            let newMin = state.minLayerHeight(0)
            let range: LayerRange?
            switch (current, next) {
            case (nil, _):
                // ObjectList::layers_editing(): the first range of an object.
                range = ranges.isEmpty ? LayerRange(bottom: 0.0, top: Self.firstRangeHeight, settings: defaults) : nil
            case let (current?, nil):
                // Adding a range after the last one is always possible.
                range = LayerRange(bottom: current.top, top: current.top + Self.firstRangeHeight, settings: defaults)
            case let (current?, next?) where current.top > next.bottom:
                range = nil
            case let (current?, next?) where next.bottom == current.top:
                // Splitting the next range in two, which needs room for a layer of each.
                let delta = next.top - next.bottom
                let oldMin = state.minLayerHeight(next.settings.values["extruder"].flatMap { Int($0) } ?? 0)
                if delta < oldMin + newMin - Self.epsilon {
                    range = nil
                } else {
                    let middle = newMin > 0.5 * delta ? next.top - newMin : next.bottom + max(oldMin, 0.5 * delta)
                    range = LayerRange(bottom: current.top, top: middle, settings: defaults)
                }
            case let (current?, next?):
                // Filling the gap between this range and the next one.
                range = next.bottom - current.top >= newMin - Self.epsilon ? LayerRange(bottom: current.top, top: next.bottom, settings: defaults) : nil
            }
            guard let range else { return }
            var kept = ranges
            if let current, let next, let after, next.bottom == current.top {
                // The next range keeps its settings and starts where the new one ends.
                // (Kotlin finds it by identity, `it === next`: it is the one after [after].)
                kept[after.index + 1].bottom = range.top
            }
            let updated = target.withLayerRanges(kept + [range])
            added = LayerRangeId(mesh: mesh, index: updated.layerRanges.firstIndex(where: { $0.bottom == range.bottom && $0.top == range.top }) ?? -1)
            state = state.recorded()
            state.objects = state.objects.replaced(updated)
            state.result = nil
        }
        return added
    }

    /// ObjectList::layers_editing() ("Height range Modifier"): an object without
    /// ranges takes its first, 0 to 2 mm; one with ranges keeps them. The desktop
    /// app then selects the "Layers" row, whose panel edits every range; a phone
    /// edits each range from its own row, so the first range stands in for it.
    public func layersEditing(_ mesh: ScenePath) async -> LayerRangeId? {
        guard let ranges = repository.state.value.objects.withMesh(mesh)?.layerRanges else { return nil }
        return ranges.isEmpty ? await self(mesh) : LayerRangeId(mesh: mesh, index: 0)
    }

    /// The 2 mm of ObjectList::layers_editing() and add_layer_range_after_current().
    private static let firstRangeHeight = 2.0

    private static let epsilon = 1e-4
}

// AddLayerRangeUseCase's private member extension.
fileprivate extension PlateState {
    /// get_min_layer_height(): the printer's min_layer_height of the 1-based extruder, the first for 0.
    func minLayerHeight(_ extruder: Int) -> Double {
        let heights = presets?.minLayerHeights ?? []
        return heights.getOrNull(max(0, extruder - 1)) ?? heights.first ?? 0.0
    }
}

/// ObjectList::del_layer_range(): the range leaves the object.
public final class RemoveLayerRangeUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ id: LayerRangeId) { remove(id.mesh, [id.index]) }

    /// ObjectList::remove() of the height ranges the list holds selected: "Delete selected", as one step of Undo.
    public func selected() {
        let ranges = repository.state.value.selectedRanges()
        if let first = ranges.first { remove(first.mesh, Set(ranges.map { $0.index })) }
    }

    /// del_subobject_item() of the "Layers" row (del_layers_from_object()): every range of the object goes.
    public func all(_ mesh: ScenePath) {
        remove(mesh, Set(repository.state.value.objects.withMesh(mesh)?.layerRanges.indices ?? 0..<0))
    }

    private func remove(_ mesh: ScenePath, _ indexes: Set<Int>) {
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard let target, !indexes.isEmpty, !indexes.contains(where: { target.layerRanges.getOrNull($0) == nil }), !state.busy else { return }
            state = state.recorded()
            state.selectedRange = state.selectedRange.flatMap { $0.mesh == mesh && $0.index >= indexes.min()! ? nil : $0 }
            state.selectedRangeGroup = []
            state.objects = state.objects.replaced(target.withLayerRanges(target.layerRanges.enumerated().filter { !indexes.contains($0.offset) }.map { $0.element }))
            state.result = nil
        }
    }
}

/// ObjectList::edit_layer_range(): the range keeps its settings and spans other
/// heights, as the two fields of ObjectLayers take them, the bottom first: a
/// bottom at or above the top lifts the top half a millimetre above it, and a
/// top below the bottom is refused. Ranges may overlap; a range of the very same
/// heights gives way to the edited one, as the desktop app's map of ranges keeps
/// one per span. The fields refuse a negative height ("Invalid numeric.").
public final class EditLayerRangeUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ id: LayerRangeId, _ bottom: Double, _ top: Double) {
        repository.update { state in
            let target = state.objects.withMesh(id.mesh)
            let range = target?.layerRanges.getOrNull(id.index)
            guard let target, let range, !state.busy, !(bottom < 0.0), !(top < 0.0) else { return }
            var span = (range.bottom, range.top)
            // The "Min Z" field.
            if abs(bottom - span.0) >= Self.epsilon { span = (bottom, bottom < span.1 ? span.1 : bottom + Self.topAboveBottom) }
            // The "Max Z" field, of the range the bottom left.
            if abs(top - span.1) >= Self.epsilon && span.0 <= top { span = (span.0, top) }
            if span == (range.bottom, range.top) { return }
            var moved = range
            moved.bottom = span.0
            moved.top = span.1
            let others = target.layerRanges.enumerated()
                .filter { $0.offset != id.index && !($0.element.bottom == moved.bottom && $0.element.top == moved.top) }
                .map { $0.element }
            let updated = target.withLayerRanges(others + [moved])
            state = state.recorded()
            // Kotlin finds the moved range by identity (`it === moved`); no other has its heights.
            state.selectedRange = LayerRangeId(mesh: id.mesh, index: updated.layerRanges.firstIndex(of: moved) ?? -1)
            state.selectedRangeGroup = []
            state.objects = state.objects.replaced(updated)
            state.result = nil
        }
    }

    private static let epsilon = 1e-4

    /// ObjectLayers' "Min Z" field: max_z = min_z + 0.5 when the bottom passes the top.
    private static let topAboveBottom = 0.5
}

/// The warnings of ArrangeJob and OrientJob that are BBLPlateInfo notifications, which their next run closes.
internal let plateInfo: Set<PlateProblemKind> = [
    .plateLockedArrange,
    .plateLockedOrient,
    .selectionLockedArrange,
    .selectionLockedOrient,
    .noArrangeableObjects,
]

extension PlateState {
    /// ArrangeJob::prepare_all() and OrientJob::prepare_selection(): the copies on
    /// the [locked] plates stay out; with none of the others to arrange, or with
    /// every selected copy on a locked plate, the job warns.
    internal func lockedWarning(_ asked: PlateManipulation, _ locked: Set<Int>) -> PlateProblemKind? {
        func onLocked(_ copy: PlateInstance) -> Bool { plateOf(copy).map { locked.contains($0) } == true }
        switch asked {
        case .arrange:
            let copies = objects.flatMap { $0.instances }
            return if copies.contains(where: { $0.printable && !onLocked($0) }) {
                nil
            } else if copies.contains(where: onLocked) {
                .selectionLockedArrange
            } else {
                .noArrangeableObjects
            }
        case .autoOrient(let autoOrient):
            let selected = objects.filter { autoOrient.selected.contains($0.mesh) }.flatMap { $0.instances }
            return !selected.isEmpty && selected.allSatisfy(onLocked) ? .selectionLockedOrient : nil
        default:
            return nil
        }
    }
}

/// The object list selects one height range of an object (its itLayer row),
/// whose own settings the parameter panel then edits; the object it belongs to
/// is selected with it, as the desktop list selects both. The 3D view shows the
/// range, none of its fields focused yet (ObjectLayers::reset_selection()).
public final class SelectLayerRangeUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ id: LayerRangeId?) {
        repository.update { state in
            let target = id.flatMap { id in (state.objects.withMesh(id.mesh)?.layerRanges.count ?? 0) > id.index ? id : nil }
            guard let target else {
                if state.selectedRange != nil { state.selectedRange = nil }
                return
            }
            state.selectedInstances = [PlateInstanceId(mesh: target.mesh)]
            state.selectedPart = nil
            state.selectedRange = target
            state.selectedRangeGroup = []
            state.layerRangeEditor = .layerHeight
        }
    }

    /// LayerRangeEditor's wxEVT_SET_FOCUS: a field of the selected range takes the focus.
    public func focus(_ field: LayerRangeEditor) {
        repository.update { state in
            if state.selectedRange == nil || state.layerRangeEditor == field { return }
            state.layerRangeEditor = field
        }
    }
}

/// ObjectList::copy_layers_to_clipboard(): Copy over the height ranges of the
/// object list. The "Layers" row takes every range of its object in place of
/// what the clipboard kept; a range row adds its range to them, in place of
/// one of the same heights.
public final class CopyLayerRangesUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ id: LayerRangeId) { copy([id]) }

    /// The range rows the list holds selected, each added in turn.
    public func selected() { copy(repository.state.value.selectedRanges()) }

    private func copy(_ ids: [LayerRangeId]) {
        repository.update { state in
            let ranges = ids.compactMap { id in state.objects.withMesh(id.mesh)?.layerRanges.getOrNull(id.index) }
            if ranges.isEmpty { return }
            let kept = (state.listClipboard?.ranges ?? []).filter { cached in !ranges.contains { $0.bottom == cached.bottom && $0.top == cached.top } }
            state.listClipboard = ListClipboard(holdsRanges: true, ranges: (kept + ranges).stableSorted(by: rangeOrder))
        }
    }

    /// The "Layers" row: every range of the object with the [mesh] file.
    public func all(_ mesh: ScenePath) {
        repository.update { state in
            guard let ranges = state.objects.withMesh(mesh)?.layerRanges, !ranges.isEmpty else { return }
            state.listClipboard = ListClipboard(holdsRanges: true, ranges: ranges.stableSorted(by: rangeOrder))
        }
    }
}

/// t_layer_config_ranges' order: by the bottom, then by the top of a range.
internal let rangeOrder: @Sendable (LayerRange, LayerRange) -> Bool = { ($0.bottom, $0.top) < ($1.bottom, $1.top) }

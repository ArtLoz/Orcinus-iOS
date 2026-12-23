import CoreConcurrency
import CoreModel

/// The slice button's drop-down (MainFrame's m_slice_option_btn): what the button slices from then on.
public final class SetSliceModeUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ mode: SliceMode) {
        repository.update { $0.sliceMode = mode }
    }
}

/// The slice button (MainFrame::m_slice_btn): "Slice plate" slices the current
/// plate (on_action_slice_plate), "Slice all" every plate (on_action_slice_all),
/// as its drop-down chose.
public final class SliceActionUseCase: Sendable {
    private let slicePlate: SlicePlateUseCase
    private let sliceAllPlates: SliceAllPlatesUseCase
    private let repository: any PlateRepository
    /// The IDEX/IQEX parallel mode warnings both actions show first; null for none.
    private let imexWarnings: ImexSliceWarnings?
    private let applicationScope: AppScope?

    public init(
        slicePlate: SlicePlateUseCase,
        sliceAllPlates: SliceAllPlatesUseCase,
        repository: any PlateRepository,
        imexWarnings: ImexSliceWarnings? = nil,
        applicationScope: AppScope? = nil
    ) {
        self.slicePlate = slicePlate
        self.sliceAllPlates = sliceAllPlates
        self.repository = repository
        self.imexWarnings = imexWarnings
        self.applicationScope = applicationScope
    }

    public func callAsFunction() {
        let all = repository.state.value.sliceMode == .all
        guard let warnings = imexWarnings, let scope = applicationScope, warnings.concerns(all) else {
            slice(all)
            return
        }
        // A No leaves the plates unsliced.
        scope.launch { if await warnings.proceed(all) { self.slice(all) } }
    }

    private func slice(_ all: Bool) {
        if all { sliceAllPlates() } else { slicePlate() }
    }
}

/// "Slice all" (Plater::priv::on_action_slice_all): the plates are sliced one
/// after another from the first, each becoming the current plate in its turn
/// (on_process_completed() selects the next one and start_next_slice() slices
/// it). A plate whose G-code still applies, or with nothing to print, is passed
/// over, as restart_background_process() has nothing to do for it; slicing
/// stops at a plate that cannot be sliced (PartPlate::can_slice(), an object
/// laid over its boundary), at a slice that failed and at one the user
/// cancelled, with that plate current.
public final class SliceAllPlatesUseCase: Sendable {
    private let slicePlate: SlicePlateUseCase
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(slicePlate: SlicePlateUseCase, repository: any PlateRepository, applicationScope: AppScope) {
        self.slicePlate = slicePlate
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func callAsFunction() {
        var started = false
        repository.update { state in
            started = state.canSliceAll
            // _update_select_plate_toolbar_stats_item(true): the statistics of all plates show once there is an item for them.
            if started {
                state.allPlatesStats = state.allPlatesStats || state.nonemptyPlates().count > 1
                state.slicingAll = true
                state.problem = nil
            }
        }
        if !started { return }
        applicationScope.launch {
            defer { self.repository.update { $0.slicingAll = false } }
            var index = 0
            while index < self.repository.state.value.plates.count {
                guard let plate = await self.onPlate(index) else { break }
                let laidOver = plate.copies().contains { $0.inspection.fit == .partlyOutside }
                let nothingToPrint = !plate.copies().contains { $0.inspection.fit == .inside && $0.printable }
                if plate.gcodeApplies || (nothingToPrint && !laidOver) {
                } else if !plate.plateSliceable {
                    break
                } else if case .success? = await self.slicePlate.sliceForAll() {
                } else {
                    break
                }
                index += 1
            }
        }
    }

    /// Plater::select_plate() of the plate at [index] for the next turn, the
    /// selection cleared, once the engine knows it; null when it does not come.
    private func onPlate(_ index: Int) async -> PlateState? {
        repository.update { state in
            if state.currentPlate == index || !state.plates.indices.contains(index) || state.busy || state.objects.contains(where: { $0.placing }) {
                return
            }
            var selected = state.withPlates(state.platesLeft(), index)
            selected.selectedInstances = []
            selected.selectedPart = nil
            selected.selectedRange = nil
            state = selected
        }
        return await repository.settledOn(index)
    }
}

/// A plate picked in the preview's plate bar (Plater::select_sliced_plate): it
/// becomes current, and once the engine knows it, a plate without G-code that
/// still applies is sliced when it can be (select_plate() with need_slice).
public final class SelectSlicedPlateUseCase: Sendable {
    private let selectPlate: SelectPlateUseCase
    private let slicePlate: SlicePlateUseCase
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(selectPlate: SelectPlateUseCase, slicePlate: SlicePlateUseCase, repository: any PlateRepository, applicationScope: AppScope) {
        self.selectPlate = selectPlate
        self.slicePlate = slicePlate
        self.repository = repository
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ index: Int) {
        selectPlate(index)
        if repository.state.value.currentPlate != index { return }
        applicationScope.launch {
            guard let plate = await self.repository.settledOn(index) else { return }
            if !plate.gcodeApplies && plate.canSlice { self.slicePlate() }
        }
    }
}

/// The all plates stats item of the preview's plate bar
/// (GLCanvas3D::_render_imgui_select_plate_toolbar): picked, it slices every
/// plate (EVT_GLTOOLBAR_SLICE_ALL), whose statistics then show, unless
/// something is being sliced already.
public final class ShowAllPlatesStatsUseCase: Sendable {
    private let sliceAllPlates: SliceAllPlatesUseCase
    private let repository: any PlateRepository

    public init(sliceAllPlates: SliceAllPlatesUseCase, repository: any PlateRepository) {
        self.sliceAllPlates = sliceAllPlates
        self.repository = repository
    }

    public func callAsFunction() {
        if repository.state.value.canSliceAll { sliceAllPlates() }
    }
}

/// IMToolbarItem::SliceState of an item of the preview's plate bar.
public enum PlateSliceState: Hashable, Sendable, CaseIterable {
    case unsliced
    case slicing
    case sliced

    /// SLICE_FAILED: a plate's G-code may not be printed, or a plate with a
    /// printable copy cannot be sliced (an object laid over its boundary, its
    /// print not valid); the all plates stats item, when a plate's is.
    case failed
}

/// A plate of the preview's plate bar (IMToolbarItem): its slice state, and how far its slice has got, 0 to 1.
public struct PlateSlice: Hashable, Sendable {
    public var state: PlateSliceState
    public var progress: Float

    public init(state: PlateSliceState, progress: Float = 0) {
        self.state = state
        self.progress = progress
    }
}

extension PlateState {
    /// GLCanvas3D::_render_imgui_select_plate_toolbar()'s slice state of every
    /// plate: sliced when its G-code still applies and may be printed
    /// (is_slice_result_ready_for_print()), failed when it may not, or when the
    /// plate has a printable copy inside it but cannot be sliced (has_printable_instances()
    /// and not can_slice()); slicing while its slice runs, unsliced otherwise.
    public func plateSlices() -> [PlateSlice] { plateSlices(sliceResults()) }

    private func plateSlices(_ results: [PlateSliceResult?]) -> [PlateSlice] {
        let grid = plateGrid
        let height = plate?.geometry.printableHeight
        let origins = plateOrigins()
        let copies = self.copies()
        let plateOfCopies = copies.map { plateOf($0) }
        return plates.indices.map { index -> PlateSlice in
            let onPlate = copies.indices.filter { plateOfCopies[$0] == index }.map { copies[$0] }
            let inside = { (copy: PlateInstance) -> Bool in
                guard let grid, let height else { return true }
                return grid.contains(copy.inspection, origins[index], height)
            }
            // PartPlate::can_slice(): no copy laid over the plate's boundary (m_ready_for_slice), nor the current plate's print invalid.
            let sliceable = onPlate.allSatisfy(inside) && (index != currentPlate || validation?.error == nil)
            let result = results[index]
            if let result { return PlateSlice(state: result.printReady ? .sliced : .failed) }
            if onPlate.contains(where: { $0.printable && inside($0) }) && !sliceable { return PlateSlice(state: .failed) }
            if index == currentPlate && slicing != nil { return PlateSlice(state: .slicing, progress: slicing?.progress?.fraction ?? 0) }
            return PlateSlice(state: .unsliced)
        }
    }

    /// PartPlate::is_slice_result_valid(): the current plate's G-code, and another plate's while what it was sliced from stays.
    private func sliceResults() -> [PlateSliceResult?] {
        let basis = sliceBasis()
        return partPlates().enumerated().map { index, plate in
            index == currentPlate ? result : plate.result.flatMap { plate.basis == nil || plate.basis == basis ? $0 : nil }
        }
    }
}

/// The all plates stats item of the preview's plate bar: with more than one
/// plate with objects on it (_update_select_plate_toolbar_stats_item), how many
/// of them have G-code that still applies, and once all of them have, what
/// each was sliced into, for GCodeViewer::render_all_plates_stats().
public struct AllPlatesStats: Hashable, Sendable {
    public var state: PlateSliceState
    public var sliced: Int
    public var total: Int
    /// The plate being sliced, from 1, while slicing runs.
    public var slicingPlate: Int?
    /// The share of the slicing done, 0 to 1, over the plates with objects.
    public var progress: Float
    public var selected: Bool
    /// The statistics of the plates with objects, once they are all sliced.
    public var statistics: [SliceStatistics]

    public init(
        state: PlateSliceState,
        sliced: Int,
        total: Int,
        slicingPlate: Int?,
        progress: Float,
        selected: Bool,
        statistics: [SliceStatistics]
    ) {
        self.state = state
        self.sliced = sliced
        self.total = total
        self.slicingPlate = slicingPlate
        self.progress = progress
        self.selected = selected
        self.statistics = statistics
    }
}

extension PlateState {
    /// The all plates stats item of the plates; null while there is no item. A
    /// plate counts as sliced once its G-code may be printed; a plate of the bar
    /// that failed fails the item, which is then not selected.
    public func allPlatesStats() -> AllPlatesStats? {
        if plateGrid == nil || plate == nil { return nil }
        let nonempty = nonemptyPlates()
        if nonempty.count <= 1 { return nil }
        let results = sliceResults()
        let slices = plateSlices(results)
        let sliced = nonempty.filter { slices[$0].state == .sliced }.count
        let failed = slices.contains { $0.state == .failed }
        let running = slicing.flatMap { job in nonempty.contains(currentPlate) ? job.progress?.fraction ?? 0 : nil }
        let state: PlateSliceState = if failed {
            .failed
        } else if sliced == 0 {
            .unsliced
        } else if sliced == nonempty.count {
            .sliced
        } else {
            .slicing
        }
        return AllPlatesStats(
            state: state,
            sliced: sliced,
            total: nonempty.count,
            slicingPlate: slicing != nil ? currentPlate + 1 : nil,
            progress: (Float(sliced) + (running ?? 0)) / Float(nonempty.count),
            selected: allPlatesStats && !failed,
            statistics: sliced == nonempty.count ? nonempty.compactMap { results[$0]?.statistics } : []
        )
    }
}

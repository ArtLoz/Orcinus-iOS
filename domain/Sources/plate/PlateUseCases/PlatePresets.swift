// Port of :domain PlateUseCases.kt of the Android version: PresetsApplier,
// PlatePresets, and the helpers that bring the plates to another printer or
// plate type.

import CoreModel
import SlicingAPI
import StorageAPI

/// Brings the plate to the presets the engine reports. G-code sliced with other
/// presets no longer applies. The plate is described again for another printer
/// or filament, whose colour it shows, and the objects' fit is judged against
/// another printer's build volume, as Plater::on_config_change() does; the
/// process tab loads the selection. Presets that still need the Setup Wizard
/// leave the plate undescribed.
///
/// `apply`: Lets the sidebar and the plate follow [outcome] of a change that started from [before].
public typealias PresetsApplier = @Sendable (_ before: SlicingProfileSelection?, _ outcome: PresetsOutcome) async -> Void

// PresetsApplier is a function: `port` is apply(before:outcome:), which the
// Kotlin class implements PresetsApplier with.
public final class PlatePresets: Sendable {
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let plateCache: any PlateCache
    private let repository: any PlateRepository
    private let placePlateObjects: PlacePlateObjectsUseCase
    private let settingsTabs: PresetSettingsTabs
    /// Plater::on_config_change() after another preset is selected (auto slice after changes).
    private let onConfigChange: @Sendable () -> Void
    /// Tab::on_presets_changed() of the printer tab when another printer is selected (the profile updater's check).
    private let onPrinterChange: @Sendable () -> Void

    public init(
        inspector: any PlateInspector,
        sceneFiles: any SceneFiles,
        plateCache: any PlateCache,
        repository: any PlateRepository,
        placePlateObjects: PlacePlateObjectsUseCase,
        settingsTabs: PresetSettingsTabs,
        onConfigChange: @escaping @Sendable () -> Void = {},
        onPrinterChange: @escaping @Sendable () -> Void = {}
    ) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.plateCache = plateCache
        self.repository = repository
        self.placePlateObjects = placePlateObjects
        self.settingsTabs = settingsTabs
        self.onConfigChange = onConfigChange
        self.onPrinterChange = onPrinterChange
    }

    /// Applies [outcome] of a change that started from the selection [before].
    ///
    /// iOS: [opensProject] when a project brought the presets along with its
    /// plates. Its towers and objects stand where the file puts them, on the
    /// plates of its own printer: Plater::load_project() selects that printer
    /// without on_select_preset(), which moves them for another one. The Android
    /// version moves them then too (docs/android-bugs.md, 42).
    public func apply(before: SlicingProfileSelection?, outcome: PresetsOutcome, opensProject: Bool = false) async {
        // The plates as they stood for the printer before (Plater::priv::on_select_preset()'s old_plate_pos).
        let previousPlate = repository.state.value.plate
        let presets: Presets
        switch outcome {
        case .failure(let failure):
            repository.update { state in
                state.changingPresets = false
                state.problem = PlateProblem(kind: .presetsFailed, detail: failure.message)
            }
            return
        // A selection that asks about unsaved changes is answered before it
        // reaches the plate (SelectPresetUseCase).
        case .unsavedChanges(let unsavedChanges):
            presets = unsavedChanges.presets
        case .success(let success):
            presets = success.presets
        }
        var bedTypeChanged = false
        var colorsChanged = false
        var nozzlesChanged = false
        repository.update { state in
            var updated = state
            updated.presets = presets
            updated.changingPresets = false
            // Plater::priv::on_select_bed_type(): the G-code of the plates that
            // print on the project's plate type no longer applies to another one.
            bedTypeChanged = state.presets.map { $0.bedType != presets.bedType } ?? false
            // Plater::on_config_change() of filament_colour: the G-code export
            // writes the colours (Print's steps_gcode).
            colorsChanged = state.presets.map { $0.filamentColors != presets.filamentColors } ?? false
            // The sidebar's extruder cards changed the printer's nozzle_diameter,
            // nozzle_volume_type or extruder_ams_count, which the print reads.
            nozzlesChanged = state.presets.map { $0.extruderCards != presets.extruderCards } ?? false
            var changed = updated
            changed.result = (state.keepsGcode || updated.profiles == before && !colorsChanged && !nozzlesChanged) ? state.result : nil
            if bedTypeChanged && !state.keepsGcode { changed = changed.withoutResultsOnProjectBedType() }
            // Sidebar::reset_bed_type_combox_choices() for another printer:
            // PartPlateList::check_all_plate_local_bed_type().
            if let before, before.printer != presets.selection.printer { changed = changed.withSupportedBedTypes(presets.bedTypes) }
            // Sidebar::update_presets() of the printer: the arrangement aligns to the Y axis on an i3 printer.
            if before == nil || before?.printer != presets.selection.printer {
                var settings = changed.currentArrangeSettings
                settings.alignToYAxis = presets.i3Structure
                changed = changed.withArrangeSettings(settings)
            }
            state = changed
        }
        guard let profiles = repository.state.value.profiles else { return }
        let plateChanged = before?.printer != profiles.printer || before?.filament != profiles.filament
        let state = repository.state.value
        if plateChanged || state.plate == nil || state.plateFromCache {
            // Without a description the 3D view shows no plate; slicing does not depend on it.
            let plate = await inspector.describePlate(profiles: profiles, directory: sceneFiles.plateDirectory())
            if case .success(let plate) = plate {
                repository.update { state in
                    if state.profiles == profiles {
                        state.plate = plate.description
                        state.plateFromCache = false
                    }
                }
                // The next run draws this plate while the engine starts.
                plateCache.write(printer: profiles.printer.value, description: plate.description)
            }
        }
        if let before, before.printer != profiles.printer {
            if !opensProject { repository.update { $0 = $0.withPrinterPlates(previousPlate) } }
            placePlateObjects(.updatePrintVolume)
            onPrinterChange()
        }
        await settingsTabs.refresh()
        if before != profiles || bedTypeChanged || colorsChanged || nozzlesChanged { onConfigChange() }
    }

    /// The port.
    public var port: PresetsApplier {
        { before, outcome in await self.apply(before: before, outcome: outcome) }
    }

    /// The port of a project that opens (iOS).
    public var projectPort: PresetsApplier {
        { before, outcome in await self.apply(before: before, outcome: outcome, opensProject: true) }
    }
}

extension PlateState {
    /// Plater::priv::on_select_preset() of another printer, on the plates laid out
    /// for it: update_objects_position_when_select_preset() puts every plate's wipe
    /// tower where a new one stands (set_default_wipe_tower_pos_for_plate(), which
    /// the tower's description writes), and when the current plate's centre moved
    /// ("Model reset by plate center"), the objects whose first copy stood on each
    /// plate before move together, keeping their height, until the centre of
    /// their box stands over that plate's centre (Selection::center_plate()).
    func withPrinterPlates(_ previous: PlateDescription?) -> PlateState {
        var towersReset = self
        towersReset.plateSettings = ModelSettings(plateSettings.values.filter { !wipeTowerKeys.contains($0.key) })
        towersReset.plates = plates.map { plate in
            var reset = plate
            reset.settings = ModelSettings(plate.settings.values.filter { !wipeTowerKeys.contains($0.key) })
            return reset
        }
        guard let previous else { return towersReset }
        let oldGrid = PlateGrid(printableArea: previous.geometry.printableArea)
        guard let newGrid = plateGrid else { return towersReset }
        let count = plates.count
        if oldGrid.centerOf(currentPlate, count) == newGrid.centerOf(currentPlate, count) { return towersReset }
        let oldHeight = previous.geometry.printableHeight
        var moved = towersReset.objects
        for plate in 0..<count {
            let origin = oldGrid.originOf(plate, count)
            // contain_instance(object, 0) on the plates before.
            let group = Set(
                towersReset.objects.filter { plateObject in
                    plateObject.instances.first.map { oldGrid.intersects($0.inspection, origin, oldHeight) } == true
                }.map { $0.mesh }
            )
            let copies = moved.filter { group.contains($0.mesh) }.flatMap { $0.instances }
            if copies.isEmpty { continue }
            let minX = copies.map { $0.inspection.boxCenter.x - $0.inspection.dimensions.widthMillimeters / 2 }.min()!
            let maxX = copies.map { $0.inspection.boxCenter.x + $0.inspection.dimensions.widthMillimeters / 2 }.max()!
            let minY = copies.map { $0.inspection.boxCenter.y - $0.inspection.dimensions.depthMillimeters / 2 }.min()!
            let maxY = copies.map { $0.inspection.boxCenter.y + $0.inspection.dimensions.depthMillimeters / 2 }.max()!
            let center = newGrid.centerOf(plate, count)
            let dx = center.x - (minX + maxX) / 2
            let dy = center.y - (minY + maxY) / 2
            moved = moved.map { plateObject in
                if !group.contains(plateObject.mesh) { return plateObject }
                return plateObject.withInstances(
                    plateObject.instances.map { instance in
                        var copy = instance
                        copy.inspection = instance.inspection.movedBy(dx, dy)
                        return copy
                    }
                )
            }
        }
        // Selection::center_plate()'s do_move() takes "Move Object".
        if moved == towersReset.objects { return towersReset }
        var recorded = towersReset.recorded()
        recorded.objects = moved
        recorded.result = nil
        return recorded
    }
}

extension ModelInspection {
    /// The copy moved by [dx], [dy] across the plate: its placement, box and sphere with it.
    func movedBy(_ dx: Double, _ dy: Double) -> ModelInspection {
        var moved = self
        moved.placement = Transform3(
            columns: placement.columns.enumerated().map { index, value in
                let offset: Double = switch index {
                case 12: dx
                case 13: dy
                default: 0.0
                }
                return value + offset
            }
        )
        moved.boxCenter = Vector3(x: boxCenter.x + dx, y: boxCenter.y + dy, z: boxCenter.z)
        moved.boundingSphere.center = Vector3(x: boundingSphere.center.x + dx, y: boundingSphere.center.y + dy, z: boundingSphere.center.z)
        return moved
    }
}

/// wipe_tower_x and wipe_tower_y of a plate.
// Private, unlike the file's other helpers: Plates.kt keeps a WIPE_TOWER_KEYS
// of its own, and Swift takes two module-level declarations of one name as a
// redeclaration once either of them is internal.
private let wipeTowerKeys: Set<String> = ["wipe_tower_x", "wipe_tower_y"]

/// The plate type of a plate's own settings (PartPlate::get_bed_type), none for the project's.
let plateBedType = "curr_bed_type"

extension PlateState {
    /// update_slice_result_valid_state(false) of every plate on the project's plate type (btDefault).
    func withoutResultsOnProjectBedType() -> PlateState {
        var state = self
        state.result = plateSettings.values[plateBedType] != nil ? result : nil
        state.plates = plates.enumerated().map { index, plate in
            if index == currentPlate || plate.settings.values[plateBedType] != nil { return plate }
            var cleared = plate
            cleared.result = nil
            cleared.basis = nil
            return cleared
        }
        return state
    }

    /// PartPlateList::check_all_plate_local_bed_type(): a plate whose own plate
    /// type the printer lacks prints on the project's (set_bed_type(btDefault)).
    func withSupportedBedTypes(_ types: [BedTypeChoice]) -> PlateState {
        if types.isEmpty { return self }
        func supported(_ settings: ModelSettings) -> ModelSettings {
            guard let own = settings.values[plateBedType] else { return settings }
            if types.contains(where: { $0.value == own }) { return settings }
            var values = settings.values
            values.removeValue(forKey: plateBedType)
            return ModelSettings(values)
        }
        var state = self
        state.plateSettings = supported(plateSettings)
        state.plates = plates.map { plate in
            var checked = plate
            checked.settings = supported(plate.settings)
            return checked
        }
        return state
    }
}

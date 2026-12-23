import CoreModel
import SlicingAPI
import StorageAPI

/// The plate follows its filaments as the desktop app's plater does:
/// Plater::on_filaments_delete() when one leaves, and
/// Plater::on_filament_count_change() when there come to be another number of
/// them. The settings of the objects, the plates' filament orders and their
/// filament changes follow at once; the colours painted on the objects follow
/// on the engine, object by object.
public final class PlateFilamentRenumbering: Sendable {
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository

    public init(inspector: any PlateInspector, sceneFiles: any SceneFiles, repository: any PlateRepository) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
    }

    /// Sidebar::delete_filament(): [filament] (from 0) has left the [count]
    /// filaments that stay, and [replace] (from 0 among them, -1 for none)
    /// takes its objects and facets, as "Merge with" asks.
    public func deleted(_ filament: Int, _ replace: Int, _ count: Int) async {
        repository.update { $0 = $0.withFilamentDeleted(filament: filament, replace: replace) }
        await renumberPainting(count, deleted: filament + 1, replace: replace + 1)
    }

    /// Sidebar::add_custom_filament() with mixed filaments: a physical filament
    /// went in at [insertPos] (from 0), before them, so the objects, their parts
    /// and the painting on the filaments from it on move up one.
    public func inserted(_ insertPos: Int) async {
        let threshold = insertPos + 1
        repository.update { $0 = $0.withFilamentInserted(threshold) }
        await repaint { target, profiles, prefix in
            await inspector.shiftPaintedFilaments(plateObject: target, firstFilament: threshold, profiles: profiles, outputPrefix: prefix)
        }
    }

    /// on_filament_count_change() of [count] filaments, from [before].
    public func countChanged(_ count: Int, _ before: Int?) async {
        repository.update { $0 = $0.withFilamentCount(count) }
        // ModelVolume::update_extruder_count(): only fewer filaments take colours away.
        if let before, count < before { await renumberPainting(count, deleted: 0, replace: 0) }
    }

    private func renumberPainting(_ count: Int, deleted: Int, replace: Int) async {
        await repaint { target, profiles, prefix in
            await inspector.renumberPaintedFilaments(
                plateObject: target,
                filamentCount: count,
                deletedFilament: deleted,
                replaceFilament: replace,
                profiles: profiles,
                outputPrefix: prefix
            )
        }
    }

    /// Runs [change] on the painting of every painted object, and keeps what it gives the object.
    private func repaint(_ change: (PlacedModel, SlicingProfileSelection, ScenePath) async -> PaintingOutcome) async {
        let state = repository.state.value
        guard let profiles = state.profiles else { return }
        for target in state.objects {
            let paintings = target.paintings()
            if paintings.allSatisfy({ $0.isEmpty }) { continue }
            let outcome = await change(target.placed(), profiles, sceneFiles.newPaintedMeshes())
            guard case .success(let success) = outcome else { continue }
            let surface = success.surface
            repository.update { current in
                let now = current.objects.first { $0.mesh == target.mesh }
                // The object changed meanwhile: its painting is another one.
                guard let now, now.paintings() == paintings else { return }
                let parts = now.parts.enumerated().map { index, part in
                    surface.partFacets.getOrNull(index).map { painted in
                        var part = part
                        part.painted = painted
                        return part
                    } ?? part
                }
                if surface.facets == now.painted && parts == now.parts { return }
                // The 3D view draws the colours anew (PaintedColorUpdates).
                let renumbered = now.withPainted(surface.facets, []).withParts(parts)
                current.objects = current.objects.map { $0.mesh == target.mesh ? renumbered : $0 }
            }
        }
    }
}

private extension PlateObject {
    /// The painting of the object's own mesh and of each part.
    func paintings() -> [PaintedFacets] { [painted] + parts.map(\.painted) }
}

extension PlateState {
    /// Sidebar::add_custom_filament() with mixed filaments: the objects and parts on
    /// filament [threshold] (from 1) or later move up one, as their mixed slots did.
    func withFilamentInserted(_ threshold: Int) -> PlateState {
        func shifted(_ settings: ModelSettings) -> ModelSettings {
            guard let extruder = settings.int(extruderKey), extruder >= threshold else { return settings }
            return settings.with(extruderKey, extruder + 1)
        }
        var state = self
        state.objects = objects.map { target in
            var volume = target.volume
            volume.settings = shifted(volume.settings)
            return target.withSettings(shifted(target.settings))
                .withVolume(volume)
                .withParts(target.parts.map { part in
                    var part = part
                    part.settings = shifted(part.settings)
                    return part
                })
        }
        return state
    }

    /// Plater::on_filaments_delete() and PartPlateList::on_filament_deleted() of
    /// the plate: filament [filament] (from 0) has left, and [replace] (from 0
    /// among the filaments left, -1 for none) takes its place.
    ///
    /// Orca's object list renumbers the objects, their parts and height ranges
    /// (update_filament_values_for_items_when_delete_filament()). Two things of
    /// Orca 2.4.2 are not repeated: ModelVolume::update_extruder_count_when_delete_filament()
    /// first drops the filament of a part numbered beyond the filaments left, so
    /// the last filament's parts would take their object's; and a part's support
    /// filament, renumbered, would go to its object. Each part keeps its own,
    /// renumbered.
    func withFilamentDeleted(filament: Int, replace: Int) -> PlateState {
        let deleted = filament + 1
        func renumbered(_ value: Int) -> Int { value > deleted ? value - 1 : value }
        // An object or part on the deleted filament takes the replacement, or the first filament.
        let replacement = replace == -1 ? 1 : replace + 1

        func supportsRenumbered(_ settings: ModelSettings) -> ModelSettings {
            supportFilamentKeys.reduce(settings) { settings, key in
                switch settings.int(key) {
                case nil: settings
                case deleted: settings.without(key)
                case let value?: settings.with(key, renumbered(value))
                }
            }
        }

        func volumeRenumbered(_ settings: ModelSettings) -> ModelSettings {
            let supports = supportsRenumbered(settings)
            return switch supports.int(extruderKey) {
            case nil: supports
            case deleted: supports.with(extruderKey, replacement)
            case let extruder?: supports.with(extruderKey, renumbered(extruder))
            }
        }

        func renumbered(_ plateObject: PlateObject) -> PlateObject {
            let extruder = switch plateObject.settings.int(extruderKey) {
            case nil: 1
            case deleted: replacement
            case let own?: renumbered(own)
            }
            let ranges = plateObject.layerRanges.map { range in
                // A range on the deleted filament takes the replacement, or its object's.
                var renumberedRange = range
                switch range.settings.int(extruderKey) {
                case nil: return range
                case deleted: renumberedRange.settings = range.settings.with(extruderKey, replace == -1 ? 0 : replace + 1)
                case let value?: renumberedRange.settings = range.settings.with(extruderKey, renumbered(value))
                }
                return renumberedRange
            }
            var volume = plateObject.volume
            volume.settings = volumeRenumbered(volume.settings)
            return plateObject.withSettings(supportsRenumbered(plateObject.settings).with(extruderKey, extruder))
                .withVolume(volume)
                .withParts(plateObject.parts.map { part in
                    var part = part
                    part.settings = volumeRenumbered(part.settings)
                    return part
                })
                .withLayerRanges(ranges)
        }

        // The filament changes of the plates' layers (Model::plates_custom_gcodes):
        // those to the deleted filament go, or go to the replacement, and those to
        // a later one come one lower. Orca 2.4.2 sets the replacement on the first
        // element std::remove_if() left behind and renumbers it again; this keeps
        // what that code means.
        func renumbered(_ gcodes: [LayerGcode]) -> [LayerGcode] {
            gcodes.compactMap { gcode in
                var changed = gcode
                if gcode.type != .toolChange { return gcode }
                if gcode.extruder == deleted {
                    if replace == -1 { return nil }
                    changed.extruder = replace + 1
                    return changed
                }
                if gcode.extruder > deleted {
                    changed.extruder = gcode.extruder - 1
                    return changed
                }
                return gcode
            }
        }

        var state = self
        state.objects = objects.map { renumbered($0) }
        state.plateSettings = plateSettings.withFilamentDeletedFromSequences(deleted)
        state.layerGcodes = renumbered(layerGcodes)
        state.plates = plates.map { plate in
            var plate = plate
            plate.settings = plate.settings.withFilamentDeletedFromSequences(deleted)
            plate.layerGcodes = renumbered(plate.layerGcodes)
            return plate
        }
        return state
    }

    /// Plater::on_filament_count_change() of [count] filaments:
    /// ObjectList::update_filament_values_for_items() gives an object without a
    /// filament, or beyond them, the first one and takes away its support
    /// filaments beyond them, and those of the volumes of an object with parts;
    /// ModelVolume::update_extruder_count() takes away the filament of a volume
    /// beyond them; and every plate's filament orders are as long as the filaments
    /// (PartPlate::update_first_layer_print_sequence()).
    func withFilamentCount(_ count: Int) -> PlateState {
        func withoutSupportsBeyond(_ settings: ModelSettings) -> ModelSettings {
            supportFilamentKeys.reduce(settings) { settings, key in (settings.int(key) ?? 0) > count ? settings.without(key) : settings }
        }

        func volumeLimited(_ settings: ModelSettings, _ withParts: Bool) -> ModelSettings {
            let supports = withParts ? withoutSupportsBeyond(settings) : settings
            return (supports.int(extruderKey) ?? 0) > count ? supports.without(extruderKey) : supports
        }

        func limited(_ plateObject: PlateObject) -> PlateObject {
            let extruder = plateObject.settings.int(extruderKey).flatMap { $0 <= count ? $0 : nil } ?? 1
            let withParts = !plateObject.parts.isEmpty
            var volume = plateObject.volume
            volume.settings = volumeLimited(volume.settings, withParts)
            return plateObject.withSettings(withoutSupportsBeyond(plateObject.settings).with(extruderKey, extruder))
                .withVolume(volume)
                .withParts(plateObject.parts.map { part in
                    var part = part
                    part.settings = volumeLimited(part.settings, withParts)
                    return part
                })
        }

        var state = self
        state.objects = objects.map { limited($0) }
        state.plateSettings = plateSettings.withSequencesForFilamentCount(count)
        state.plates = plates.map { plate in
            var plate = plate
            plate.settings = plate.settings.withSequencesForFilamentCount(count)
            return plate
        }
        return state
    }
}

private extension ModelSettings {
    // toIntOrNull(), which reads a 32-bit Int.
    func int(_ key: String) -> Int? { values[key].flatMap { Int32($0) }.map { Int($0) } }

    func with(_ key: String, _ value: Int) -> ModelSettings {
        values[key] == String(value) ? self : ModelSettings(values.merging([key: String(value)]))
    }

    func without(_ key: String) -> ModelSettings {
        guard values[key] != nil else { return self }
        var values = self.values
        values.removeValue(forKey: key)
        return ModelSettings(values)
    }
}

// EXTRUDER in Kotlin, renamed: Swift's locals named extruder would hide it.
private let extruderKey = "extruder"

/// The support filaments an object or a volume may choose for itself.
private let supportFilamentKeys = ["support_filament", "support_interface_filament"]

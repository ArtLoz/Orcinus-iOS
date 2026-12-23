import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI

/// Plater::priv::ensure_belt_purge_tower(), which update_background_process()
/// runs before the plate is applied to its print: a belt printer routes the
/// purge of its filament changes into a prism of its own, a real object of the
/// plate that is sliced through the normal pipeline (BeltPurgeTower.cpp). Every
/// plate whose parts print with more than one filament gets one, kept in sync
/// with the presets, the plate's settings and what stands on the plates; the
/// app asks the engine on the same changes the desktop app updates its print on.
///
/// The prisms are auto-managed: like the desktop app, which changes its model
/// without an undo snapshot, the change is not a step of Undo, and a project
/// that needed no save still needs none. A prism the user moved stays where it
/// was put until the inputs it was made from change ([signatures]).
public final class BeltPurgeTowerUpdates: Sendable {
    private let inspector: any PlateInspector
    private let sceneFiles: any SceneFiles
    private let repository: any PlateRepository
    private let applicationScope: AppScope

    public init(inspector: any PlateInspector, sceneFiles: any SceneFiles, repository: any PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    private struct Input: Hashable, Sendable {
        var objects: [PlacedModel]
        var profiles: SlicingProfileSelection?
        var plateSettings: ModelSettings
        var presetValues: [[String]?]
        /// The plates the engine knows of, every one of which gets its prism.
        var plate: EnginePlate
        /// A change of the plate that runs is left to finish; the prisms follow it.
        var busy: Bool
    }

    public func start() {
        applicationScope.launch {
            // m_belt_purge_sigs: the inputs each plate's prism was last made from, as the engine keeps them.
            var signatures: [Int64] = []
            // map { } and distinctUntilChanged() as the collector runs them: on
            // each state it takes, the newest while it was busy.
            var last: Input?
            for await state in self.repository.state.values() {
                let input = Input(
                    objects: state.objects.map { $0.placed() },
                    profiles: state.profiles,
                    plateSettings: state.plateSettings,
                    presetValues: state.presetValues(),
                    plate: state.enginePlate,
                    busy: state.busy
                )
                if input == last { continue }
                last = input
                await self.ensure(input, &signatures)
            }
        }
    }

    private func ensure(_ input: Input, _ signatures: inout [Int64]) async {
        guard let profiles = input.profiles else { return }
        if input.busy { return }
        if input.objects.isEmpty {
            signatures = []
            return
        }
        let prefix = sceneFiles.newImportPrefix()
        // Kotlin turns the engine's IllegalStateException into a failure; the
        // Swift port answers without throwing.
        let outcome = await inspector.ensureBeltPurgeTower(
            plate: input.objects,
            profiles: profiles,
            plateSettings: input.plateSettings,
            signatures: signatures,
            prefix: prefix
        )
        guard case .success(let outcome) = outcome, !Task.isCancelled else {
            sceneFiles.deleteImport(prefix: prefix)
            return
        }
        if !outcome.changed {
            signatures = outcome.signatures
            sceneFiles.deleteImport(prefix: prefix)
            return
        }
        var applied = false
        repository.update { state in
            applied = false
            // The plate changed meanwhile: its own change asks again.
            if state.busy || state.profiles != profiles || state.objects.map({ $0.placed() }) != input.objects { return }
            applied = true
            state = state.withBeltPurgeTowers(outcome)
        }
        if applied { signatures = outcome.signatures } else { sceneFiles.deleteImport(prefix: prefix) }
    }
}

extension PlateState {
    /// The prisms of [outcome] applied: the removed ones leave the plate (and the
    /// selection), the new ones join the end of its list (add_object_to_list()
    /// without selecting them), and G-code sliced before no longer applies. A
    /// project that needed no save still needs none.
    func withBeltPurgeTowers(_ outcome: BeltPurgeTowerOutcome.Success) -> PlateState {
        let removed = Set(outcome.removed)
        let gone = Set(objects.enumerated().filter { removed.contains($0.offset) }.map(\.element.mesh))
        // The name is the object's own: no file names its G-code.
        let added = outcome.added.map { $0.toPlateObject($0.name) }
        var changed = self
        changed.objects = objects.enumerated().filter { !removed.contains($0.offset) }.map(\.element) + added
        changed.selectedInstances = selectedInstances.filter { !gone.contains($0.mesh) }
        changed.selectedPart = selectedPart.flatMap { gone.contains($0.mesh) ? nil : $0 }
        changed.selectedPartGroup = selectedPartGroup.filter { !gone.contains($0.mesh) }
        changed.selectedRange = selectedRange.flatMap { gone.contains($0.mesh) ? nil : $0 }
        changed.selectedRangeGroup = selectedRangeGroup.filter { !gone.contains($0.mesh) }
        changed.selectedConnectors = selectedConnectors.flatMap { gone.contains($0.mesh) ? nil : $0 }
        changed.result = nil
        if projectUpToDate { changed.project.baseline = changed.projectContent() }
        return changed
    }
}

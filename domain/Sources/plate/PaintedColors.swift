import CoreConcurrency
import CoreModel
import SlicingAPI
import StorageAPI
import Synchronization

/// GLVolume draws the colours painted on a volume (mmu_segmentation_facets)
/// whenever the 3D view shows it, not only while the painting tool is open: an
/// object that comes to the plate painted (from a file, an OBJ file's colours,
/// an edit) has the engine write the triangles of each filament, which the view
/// draws over it. A painting tool that is open shows its own.
public final class PaintedColorUpdates: Sendable {
    private let inspector: PlateInspector
    private let sceneFiles: SceneFiles
    private let repository: PlateRepository
    private let applicationScope: AppScope

    public init(inspector: PlateInspector, sceneFiles: SceneFiles, repository: PlateRepository, applicationScope: AppScope) {
        self.inspector = inspector
        self.sceneFiles = sceneFiles
        self.repository = repository
        self.applicationScope = applicationScope
    }

    // The painting of every object asked for, by its mesh, which a change of either asks again.
    private let asked = Mutex<Set<Asked>>([])

    public func start() {
        applicationScope.launch {
            for await state in self.repository.state.values() { await self.ask(state) }
        }
    }

    private func ask(_ state: PlateState) async {
        if state.history.beforeTool != nil { return }
        guard let profiles = state.profiles else { return }
        for target in state.objects {
            if !target.paintedMeshes.isEmpty || !target.isPainted() { continue }
            let key = Asked(first: target.mesh, second: target.paintings())
            if !asked.withLock({ $0.insert(key).inserted }) { continue }
            guard let meshes = await paintedColors(target, profiles) else { continue }
            if meshes.isEmpty { continue }
            repository.update { current in
                let now = current.objects.first { $0.mesh == target.mesh }
                guard let now, now.paintings() == key.second, now.paintedMeshes.isEmpty, current.history.beforeTool == nil else { return }
                current.objects = current.objects.map { $0.mesh == target.mesh ? $0.withPainted($0.painted, meshes) : $0 }
            }
        }
    }

    private func paintedColors(_ target: PlateObject, _ profiles: SlicingProfileSelection) async -> [PaintedMesh]? {
        let outcome = await inspector.paintedColors(plateObject: target.placed(), profiles: profiles, meshPrefix: sceneFiles.newPaintedMeshes())
        guard case .success(let success) = outcome else { return nil }
        let surface = success.surface
        return surface.meshes.enumerated().map { index, path in
            PaintedMesh(state: surface.states[index], mesh: path, kind: .color, volume: surface.volumes.getOrNull(index) ?? 0)
        }
    }

    /// Kotlin's Pair of the mesh and the paintings, as the set of asked ones keeps it.
    private struct Asked: Hashable, Sendable {
        var first: ScenePath
        var second: [String]
    }
}

extension PlateObject {
    /// The painting of the object's own mesh and of each part.
    fileprivate func paintings() -> [String] {
        [painted.value] + parts.map { $0.painted.value }
    }

    fileprivate func isPainted() -> Bool {
        paintings().contains { !$0.isEmpty }
    }
}

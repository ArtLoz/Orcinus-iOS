import CoreModel
import SlicingAPI
import StorageAPI

// It throws: RenderThumbnailsUseCase catches what Kotlin's renderer throws.
/// GLCanvas3D::render_thumbnail() as OrcaSlicer runs it while it exports
/// G-code: pictures of the objects the plate prints, which the G-code carries
/// for the printer's screen.
///
/// `render`: Renders the [objects] standing on [plate] where it stands at [origin]
/// among the plates as [picture] shows them, each in the colour of the
/// filament it prints with ([filamentColors], "#RRGGBB" by filament), at
/// every one of [sizes], into the file [fileFor] names. A size it cannot
/// render is left out.
public typealias PlateThumbnailRenderer = @Sendable (
    _ objects: [PlateObject],
    _ plate: PlateDescription,
    _ origin: Point2,
    _ filamentColors: [String],
    _ sizes: [ThumbnailSize],
    _ picture: PlatePicture,
    _ fileFor: @escaping @Sendable (ThumbnailSize) -> ScenePath
) async throws -> [ThumbnailImage]

/// The thumbnails the G-code of the plate carries (the ThumbnailsGeneratorCallback
/// BackgroundSlicingProcess exports G-code with). The desktop app renders them
/// on its screen when the export asks for them; the engine slices in a process
/// without one, so the app renders the sizes the printer asks for before it
/// slices. A plate that cannot be rendered slices without them, as the desktop
/// app leaves out a thumbnail it failed to render.
public final class RenderThumbnailsUseCase: Sendable {
    private let engine: any SlicerEngine
    private let renderer: PlateThumbnailRenderer
    private let sceneFiles: any SceneFiles

    public init(engine: any SlicerEngine, renderer: @escaping PlateThumbnailRenderer, sceneFiles: any SceneFiles) {
        self.engine = engine
        self.renderer = renderer
        self.sceneFiles = sceneFiles
    }

    /// The thumbnails of a slice of the plate at [origin] whose toolpaths go to [toolpaths]; their files are kept and deleted with them.
    public func callAsFunction(
        _ objects: [PlateObject],
        _ plate: PlateDescription?,
        _ origin: Point2,
        _ filamentColors: [String],
        _ profiles: SlicingProfileSelection,
        _ toolpaths: ScenePath
    ) async -> [ThumbnailImage] {
        guard let plate else { return [] }
        let sizes: [ThumbnailSize] = if case .success(let success) = await engine.thumbnailSizes(profiles: profiles) { success.sizes } else { [] }
        if sizes.isEmpty { return [] }
        // Kotlin rethrows a cancellation; here the caller checks Task.isCancelled after the thumbnails.
        do {
            return try await renderer(objects, plate, origin, filamentColors, sizes, .gcode) { size in
                self.sceneFiles.thumbnailOf(toolpaths: toolpaths, size: size)
            }
        } catch {
            return []
        }
    }
}

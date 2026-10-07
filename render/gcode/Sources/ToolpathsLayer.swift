import Foundation
import NativeBridge

/// The sliced toolpaths drawn by OrcaSlicer's libvgcode, as the Android
/// version's ToolpathsLayer: the file is read off the GL thread, and the viewer
/// is made, loaded and drawn on it. A new context drops the viewer, and the
/// file is read again for the next one.
public final class ToolpathsLayer: @unchecked Sendable {
    private let lock = NSLock()
    private var path: String?
    private var pending: NativeToolpathsData?
    private var viewer: NativeToolpathsViewer?
    private var loadedBounds: [Float]?
    private var viewerFailed = false

    /// Asks the view for another frame, as the Android version's setOnChanged.
    /// libvgcode draws nothing in the frame that loads its moves, so a load asks for the next.
    public var onChanged: (@Sendable () -> Void)?

    public init() {}

    private var viewerDescription = ""

    /// What the viewer holds once loaded, for diagnostics.
    public var state: String {
        lock.withLock { viewerDescription }
    }

    /// The context could not run libvgcode's viewer.
    public var failed: Bool {
        lock.withLock { viewerFailed }
    }

    /// Minimum x, y, z, then maximum x, y, z of the moves, once the file was read.
    public var bounds: [Float]? {
        lock.withLock { loadedBounds }
    }

    /// Reads the file the engine wrote; the next frame on the GL thread shows it.
    public func load(path: String) async throws(NativeEngineError) {
        let data = try await Task.detached {
            Result<NativeToolpathsData, NativeEngineError> { () throws(NativeEngineError) in try NativeToolpaths.read(path: path) }
        }.value.get()
        lock.withLock {
            self.path = path
            pending = data
            loadedBounds = data.bounds
        }
    }

    /// The GL context is new: the viewer of the old one is gone.
    public func contextCreated() {
        viewer = nil
        let path = lock.withLock { pending == nil ? self.path : nil }
        if let path, let data = try? NativeToolpaths.read(path: path) {
            lock.withLock { pending = data }
        }
    }

    /// Draws the toolpaths with column-major view and projection matrices. Called on the GL thread.
    public func draw(view: [Float], projection: [Float]) {
        if let data = lock.withLock({ () -> NativeToolpathsData? in
            defer { pending = nil }
            return pending
        }) {
            if viewer == nil {
                viewer = NativeToolpathsViewer()
                let failed = viewer == nil
                lock.withLock { viewerFailed = failed }
            }
            viewer?.load(data)
            let description = viewer?.description ?? ""
            lock.withLock { viewerDescription = description }
            onChanged?()
        }
        viewer?.render(view: view, projection: projection)
    }
}

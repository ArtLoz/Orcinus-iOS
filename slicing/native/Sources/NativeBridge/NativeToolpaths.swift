internal import CxxStdlib
internal import OrcaEngine

/// A toolpaths file the engine wrote, read off the GL thread, until a viewer
/// takes its moves: the Android version's NativeToolpaths.read() handle.
public final class NativeToolpathsData: @unchecked Sendable {
    fileprivate var handle: UInt
    /// Minimum x, y, z, then maximum x, y, z of every move but no-ops.
    public let bounds: [Float]

    fileprivate init(handle: UInt, bounds: [Float]) {
        self.handle = handle
        self.bounds = bounds
    }

    deinit {
        if handle != 0 {
            orcinus.bridge.toolpaths.destroy_data(handle)
        }
    }
}

public enum NativeToolpaths {
    public static func read(path: String) throws(NativeEngineError) -> NativeToolpathsData {
        let result = orcinus.bridge.toolpaths.read(std.string(path))
        guard result.data != 0 else {
            throw NativeEngineError(String(result.error))
        }
        let bounds = result.bounds
        return NativeToolpathsData(handle: result.data, bounds: (0..<6).map { bounds[$0] })
    }
}

/// OrcaSlicer's G-code viewer (libvgcode) in the current OpenGL ES context.
/// Created, used and released on the GL thread of that context.
public final class NativeToolpathsViewer {
    private let handle: UInt

    /// GCodeViewer::init(); nil when the context cannot run the viewer.
    public init?() {
        handle = orcinus.bridge.toolpaths.create_viewer()
        if handle == 0 {
            return nil
        }
    }

    deinit {
        orcinus.bridge.toolpaths.destroy_viewer(handle)
    }

    /// GCodeViewer::load_as_gcode(): the viewer takes the data's moves.
    public func load(_ data: NativeToolpathsData) {
        guard data.handle != 0 else { return }
        orcinus.bridge.toolpaths.load(handle, data.handle)
        data.handle = 0
    }

    /// GCodeViewer::render() with column-major view and projection matrices.
    public func render(view: [Float], projection: [Float]) {
        orcinus.bridge.toolpaths.render(handle, Self.matrix(view), Self.matrix(projection))
    }

    /// What the viewer holds: vertices, layers and the ranges it shows.
    public var description: String {
        String(orcinus.bridge.toolpaths.describe(handle))
    }

    private static func matrix(_ values: [Float]) -> orcinus.bridge.toolpaths.Matrix {
        var matrix = orcinus.bridge.toolpaths.Matrix()
        for index in 0..<min(values.count, 16) {
            matrix[index] = values[index]
        }
        return matrix
    }
}

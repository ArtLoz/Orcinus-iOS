// Port of :render:scene TextureViewFiles.kt of the Android version.

import Foundation

/// The texture view file the engine writes for GLGizmoTextureDisplacement's
/// "Fast", "Checker" and "Distortion" views (write_texture_view() of
/// texture_displacement.cpp): what rebuild_shaded_preview_mesh() and
/// rebuild_uvcheck_mesh() hand their shaders, little-endian.
public final class TextureViewFile: @unchecked Sendable {
    /// Where the part's own coordinates, which the vertices are in, lie in the frame the view draws the part in (column-major).
    public let inObject: [Float]
    /// 0 Fast, 1 Checker, 2 Distortion.
    public let view: Int
    /// The uvs ride the vertices (Unwrap, From view, Model UV); else the shader projects them.
    public let useVertexUv: Bool
    /// 0 planar, 1 cylindrical, 2 spherical, with the patch's `center` and `axis` the wrapping ones wrap around.
    public let projectionMode: Int
    public let center: [Float]
    public let axis: [Float]
    /// layer_texture_aspect(): the image's width over its height.
    public let aspect: Float
    /// The printable palette the fast preview quantizes the colour image against: rgb, Lab and the two filaments of each.
    public let paletteRgb: [Float]
    public let paletteLab: [Float]
    public let paletteA: [Int]
    public let paletteB: [Int]
    public let pureOnly: Bool
    public let preferPureDe: Float
    /// The height (the shader reads its red) and the colour images, empty for none.
    public let heightImage: String
    public let colorImage: String
    /// Eight floats a vertex: position, the normal's channels and the uv, as the shaders read them.
    public let vertices: [Float]
    /// Fast: the UV editor's island of each painted triangle, -1 for none; the painted triangles come first.
    public let faceCharts: [Int]

    public init(
        inObject: [Float],
        view: Int,
        useVertexUv: Bool,
        projectionMode: Int,
        center: [Float],
        axis: [Float],
        aspect: Float,
        paletteRgb: [Float],
        paletteLab: [Float],
        paletteA: [Int],
        paletteB: [Int],
        pureOnly: Bool,
        preferPureDe: Float,
        heightImage: String,
        colorImage: String,
        vertices: [Float],
        faceCharts: [Int]
    ) {
        self.inObject = inObject
        self.view = view
        self.useVertexUv = useVertexUv
        self.projectionMode = projectionMode
        self.center = center
        self.axis = axis
        self.aspect = aspect
        self.paletteRgb = paletteRgb
        self.paletteLab = paletteLab
        self.paletteA = paletteA
        self.paletteB = paletteB
        self.pureOnly = pureOnly
        self.preferPureDe = preferPureDe
        self.heightImage = heightImage
        self.colorImage = colorImage
        self.vertices = vertices
        self.faceCharts = faceCharts
    }

    public var paletteCount: Int { paletteA.count }

    private static let magic: [UInt8] = [UInt8(ascii: "O"), UInt8(ascii: "T"), UInt8(ascii: "D"), UInt8(ascii: "V")]
    private static let version = 1
    public static let floatsPerVertex = 8
    /// A palette entry in the file: its rgb, Lab and two filaments.
    private static let paletteEntryBytes = 6 * 4 + 2 * 4

    /// iOS: throws for a file cut short or of sizes that do not fit it, as
    /// Android's buffers throw, and for islands of more triangles than the
    /// file has vertices for, which Android finds out only when it draws them.
    public static func read(_ file: URL) throws -> TextureViewFile {
        var reader = try TextureFileReader(file)
        try reader.magic(magic, version)
        let inObject = try reader.floats(16)
        let view = try reader.int()
        let useVertexUv = try reader.int() != 0
        let projectionMode = try reader.int()
        let center = try reader.floats(3)
        let axis = try reader.floats(3)
        let aspect = try reader.float()
        let count = try reader.int()
        let pureOnly = try reader.int() != 0
        let preferPureDe = try reader.float()
        try reader.require(count, paletteEntryBytes)
        var rgb: [Float] = []
        var lab: [Float] = []
        var a: [Int] = []
        var b: [Int] = []
        for _ in 0..<count {
            rgb += try reader.floats(3)
            lab += try reader.floats(3)
            a.append(try reader.int())
            b.append(try reader.int())
        }
        let height = try reader.string()
        let color = try reader.string()
        let vertices = try reader.floatArray()
        let charts = try reader.intArray()
        if charts.count > vertices.count / (3 * floatsPerVertex) { throw IOException("Texture view file is corrupt") }
        return TextureViewFile(
            inObject: inObject,
            view: view,
            useVertexUv: useVertexUv,
            projectionMode: projectionMode,
            center: center,
            axis: axis,
            aspect: aspect,
            paletteRgb: rgb,
            paletteLab: lab,
            paletteA: a,
            paletteB: b,
            pureOnly: pureOnly,
            preferPureDe: preferPureDe,
            heightImage: height,
            colorImage: color,
            vertices: vertices,
            faceCharts: charts
        )
    }
}

/// The UV editor file the engine writes for the UV editor's pane
/// (write_uv_editor() of texture_displacement.cpp): push_uv_pane_state()'s
/// PaneState, every island's placement, the unwrap's geometry when it is new
/// to the pane (UVEditorCanvas::Islands, with each vertex's place on the
/// volume), and the seams and the seam path's start drawn on the model.
///
/// Compared by identity, as the Kotlin class is.
public final class TextureUvFile: Hashable, @unchecked Sendable {
    /// Where the part's own coordinates, which the seams and the islands' positions are in, lie in the frame the view draws the part in.
    public let inObject: [Float]
    public let hasLayer: Bool
    public let unwrapped: Bool
    public let stale: Bool
    public let hasSeams: Bool
    public let hasUvEdits: Bool
    public let connectIslands: Bool
    public let seamAngle: Float
    public let islandCount: Int
    public let faceCount: Int
    /// The unwrap these islands are of; the geometry is sent only to a pane holding another.
    public let generation: Int64
    /// The mesh vertex under the finger the job asked about, -1 for none.
    public let picked: Int
    /// Per island: its centroid in the unwrap (x, y), its offset (x, y), rotation (degrees) and scale (TextureIsland).
    public let placements: [Float]
    /// Per island: its join group (island_group_of()).
    public let groups: [Int]
    /// Per island: its distortion colour, RGBA.
    public let distortion: [Float]
    public let geometry: TextureUvGeometry?
    /// Segments in the volume's own coordinates, six floats each: the seams, and the edges of the seam path's start.
    public let seams: [Float]
    public let ring: [Float]

    public init(
        inObject: [Float],
        hasLayer: Bool,
        unwrapped: Bool,
        stale: Bool,
        hasSeams: Bool,
        hasUvEdits: Bool,
        connectIslands: Bool,
        seamAngle: Float,
        islandCount: Int,
        faceCount: Int,
        generation: Int64,
        picked: Int,
        placements: [Float],
        groups: [Int],
        distortion: [Float],
        geometry: TextureUvGeometry?,
        seams: [Float],
        ring: [Float]
    ) {
        self.inObject = inObject
        self.hasLayer = hasLayer
        self.unwrapped = unwrapped
        self.stale = stale
        self.hasSeams = hasSeams
        self.hasUvEdits = hasUvEdits
        self.connectIslands = connectIslands
        self.seamAngle = seamAngle
        self.islandCount = islandCount
        self.faceCount = faceCount
        self.generation = generation
        self.picked = picked
        self.placements = placements
        self.groups = groups
        self.distortion = distortion
        self.geometry = geometry
        self.seams = seams
        self.ring = ring
    }

    public static func == (lhs: TextureUvFile, rhs: TextureUvFile) -> Bool { lhs === rhs }

    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    private static let magic: [UInt8] = [UInt8(ascii: "O"), UInt8(ascii: "T"), UInt8(ascii: "D"), UInt8(ascii: "U")]
    private static let version = 1
    public static let placementFloats = 6
    /// An island in the file: its placement, its group and its colour.
    private static let islandBytes = placementFloats * 4 + 4 + 4 * 4

    /// iOS: throws for a file cut short or of sizes that do not fit it, as Android's buffers throw.
    public static func read(_ file: URL) throws -> TextureUvFile {
        var reader = try TextureFileReader(file)
        try reader.magic(magic, version)
        let inObject = try reader.floats(16)
        var flags: [Bool] = []
        for _ in 0..<6 { flags.append(try reader.int() != 0) }
        let seamAngle = try reader.float()
        let islands = try reader.int()
        let faces = try reader.int()
        let generation = try reader.long()
        let picked = try reader.int()
        try reader.require(islands, islandBytes)
        var placements: [Float] = []
        var groups: [Int] = []
        var distortion: [Float] = []
        for _ in 0..<islands {
            placements += try reader.floats(placementFloats)
            groups.append(try reader.int())
            distortion += try reader.floats(4)
        }
        let geometry: TextureUvGeometry? = if try reader.int() != 0 {
            try TextureUvGeometry(
                uvs: reader.floatArray(),
                positions: reader.floatArray(),
                islands: reader.intArray(),
                triangles: reader.intArray(),
                edges: reader.intArray()
            ).checked(islands)
        } else {
            nil
        }
        return TextureUvFile(
            inObject: inObject,
            hasLayer: flags[0],
            unwrapped: flags[1],
            stale: flags[2],
            hasSeams: flags[3],
            hasUvEdits: flags[4],
            connectIslands: flags[5],
            seamAngle: seamAngle,
            islandCount: islands,
            faceCount: faces,
            generation: generation,
            picked: picked,
            placements: placements,
            groups: groups,
            distortion: distortion,
            geometry: geometry,
            seams: try reader.floatArray(),
            ring: try reader.floatArray()
        )
    }
}

/// UVEditorCanvas::Islands: the unwrap in its own millimetres, two floats an
/// unwrapped vertex (`uvs`), with each vertex's place on the volume
/// (`positions`, three floats) and island (`islands`); the triangles, three
/// vertices each, grouped by island; and the islands' outlines, two vertices an edge.
///
/// Compared by identity, as the Kotlin class is.
public final class TextureUvGeometry: Hashable, @unchecked Sendable {
    public let uvs: [Float]
    public let positions: [Float]
    public let islands: [Int]
    public let triangles: [Int]
    public let edges: [Int]

    public init(uvs: [Float], positions: [Float], islands: [Int], triangles: [Int], edges: [Int]) {
        self.uvs = uvs
        self.positions = positions
        self.islands = islands
        self.triangles = triangles
        self.edges = edges
    }

    public var vertexCount: Int { islands.count }

    public static func == (lhs: TextureUvGeometry, rhs: TextureUvGeometry) -> Bool { lhs === rhs }

    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    /// iOS: the geometry as a file of `islandCount` islands may have it: a uv,
    /// a position and an island for every vertex, and triangles and edges of
    /// those vertices. Kotlin finds a vertex out of range only where the pane
    /// reads it, which throws there; Swift ends the app.
    fileprivate func checked(_ islandCount: Int) throws -> TextureUvGeometry {
        guard uvs.count == vertexCount * 2, positions.count == vertexCount * 3,
              islands.allSatisfy({ $0 < islandCount }),
              triangles.allSatisfy({ $0 >= 0 && $0 < vertexCount }),
              edges.allSatisfy({ $0 >= 0 && $0 < vertexCount })
        else { throw IOException("UV editor file is corrupt") }
        return self
    }
}

/// The engine's little-endian files, read through one mapping.
///
/// iOS: every read checks that the file has the bytes it takes, and throws an
/// IOException where Android's buffer throws a BufferUnderflowException.
private struct TextureFileReader {
    private let data: Data
    private var position = 0

    init(_ file: URL) throws {
        data = try Data(contentsOf: file, options: .alwaysMapped)
    }

    /// `count` values of `size` bytes are left in the file.
    func require(_ count: Int, _ size: Int) throws {
        if count < 0 || count > (data.count - position) / size { throw IOException("Texture file is truncated") }
    }

    /// Where the next `count` values of `size` bytes stand, which are read.
    private mutating func take(_ count: Int, _ size: Int) throws -> Range<Int> {
        try require(count, size)
        let start = position
        position += count * size
        return start..<position
    }

    private mutating func value<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        let at = try take(1, MemoryLayout<T>.size)
        return T(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at.lowerBound, as: T.self) })
    }

    mutating func magic(_ magic: [UInt8], _ version: Int) throws {
        let at = try take(magic.count, 1)
        let read = data.withUnsafeBytes { Array($0[at]) }
        if try read != magic || int() != version { throw IOException("Not a texture file of version \(version)") }
    }

    mutating func int() throws -> Int { Int(try value(Int32.self)) }

    mutating func long() throws -> Int64 { try value(Int64.self) }

    mutating func float() throws -> Float { Float(bitPattern: try value(UInt32.self)) }

    /// iOS: copied as they lie, little-endian as every iOS device is.
    mutating func floats(_ count: Int) throws -> [Float] {
        let at = try take(count, MemoryLayout<Float>.size)
        return data.withUnsafeBytes { bytes in
            [Float](unsafeUninitializedCapacity: count) { values, initialized in
                UnsafeMutableRawBufferPointer(values).copyMemory(from: UnsafeRawBufferPointer(rebasing: bytes[at]))
                initialized = count
            }
        }
    }

    mutating func string() throws -> String {
        let at = try take(int(), 1)
        return data.withUnsafeBytes { String(decoding: $0[at], as: UTF8.self) }
    }

    /// iOS: floatBuffer() too, a float array as a vertex array takes it: Swift's array goes to GL as it is.
    mutating func floatArray() throws -> [Float] { try floats(int()) }

    mutating func intArray() throws -> [Int] {
        let count = try int()
        let at = try take(count, MemoryLayout<Int32>.size)
        return data.withUnsafeBytes { bytes in
            (0..<count).map { Int(Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: at.lowerBound + 4 * $0, as: Int32.self))) }
        }
    }
}

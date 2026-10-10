import CoreModel
import Foundation
import OpenGLES
import OSLog
import RenderGCode
import RenderScene
import SlicingAPI
import SwiftUI
import simd

// A temporary screen of stage M0: does OpenGL ES 3 on a CAEAGLLayer do what the
// plate view needs in the simulator, with multisampling, an 8-bit stencil and
// a resolving blit, and does libvgcode draw the toolpaths of a slice? It slices
// the 20 mm cube with its toolpaths file, draws them over a triangle masked by
// the stencil, and shows what the context reports. Launch with -OrcinusGLCheck.

final class GLCheckRenderer: GLRenderer, @unchecked Sendable {
    private var program: GLuint = 0
    private var shown: ToolpathsLayer?

    /// The toolpaths the next frames draw.
    func show(_ layer: ToolpathsLayer) {
        lock.withLock { shown = layer }
    }

    func contextCreated() {
        program = Self.makeProgram()
        lock.withLock { shown }?.onContextCreated()
    }

    func draw(framebuffer: GLuint, width: Int, height: Int) {
        let before = glGetError()
        // OrcaSlicer's dark canvas.
        glClearColor(0.16, 0.16, 0.18, 1)
        glClearStencil(0)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT | GL_STENCIL_BUFFER_BIT))

        // The stencil: a triangle marks it, then a full-screen quad shows only there.
        glUseProgram(program)
        glEnable(GLenum(GL_STENCIL_TEST))
        glStencilFunc(GLenum(GL_ALWAYS), 1, 0xFF)
        glStencilOp(GLenum(GL_KEEP), GLenum(GL_KEEP), GLenum(GL_REPLACE))
        glColorMask(GLboolean(GL_FALSE), GLboolean(GL_FALSE), GLboolean(GL_FALSE), GLboolean(GL_FALSE))
        drawTriangles([-0.9, -0.9, -0.3, -0.9, -0.6, -0.4], color: (1, 1, 1))
        glColorMask(GLboolean(GL_TRUE), GLboolean(GL_TRUE), GLboolean(GL_TRUE), GLboolean(GL_TRUE))
        glStencilFunc(GLenum(GL_EQUAL), 1, 0xFF)
        glStencilOp(GLenum(GL_KEEP), GLenum(GL_KEEP), GLenum(GL_KEEP))
        drawTriangles([-1, -1, 1, -1, 1, 1, -1, -1, 1, 1, -1, 1], color: (0, 0.59, 0.53))
        glDisable(GLenum(GL_STENCIL_TEST))
        glUseProgram(0)
        let afterStencil = glGetError()

        guard let toolpaths = lock.withLock({ shown }) else { return }
        let low = SIMD3<Float>(Float(toolpaths.bounds.min.x), Float(toolpaths.bounds.min.y), Float(toolpaths.bounds.min.z))
        let high = SIMD3<Float>(Float(toolpaths.bounds.max.x), Float(toolpaths.bounds.max.y), Float(toolpaths.bounds.max.z))
        let center = (low + high) / 2
        // The box's diagonal fits it seen from any side.
        let size = max(simd_length(high - low), 1)
        let topDown = ProcessInfo.processInfo.arguments.contains("-TopDown")
        let aspect = Float(width) / Float(max(height, 1))
        // Far enough for the whole box to fit the narrower side of the view.
        let distance = size / (2 * tan(0.3) * min(aspect, 1)) * 1.1
        let eye = center + (topDown ? SIMD3<Float>(0, 0, 1) : simd_normalize(SIMD3<Float>(1, -1.3, 1.1))) * distance
        let view = Self.lookAt(eye: eye, center: center, up: topDown ? SIMD3<Float>(0, 1, 0) : SIMD3<Float>(0, 0, 1))
        let projection = Self.perspective(fovY: 0.6, aspect: aspect, near: distance * 0.1, far: distance * 10)
        toolpaths.draw(view, projection)
        let afterToolpaths = glGetError()
        lock.withLock { lastError = "before 0x\(String(before, radix: 16)), stencil 0x\(String(afterStencil, radix: 16)), toolpaths 0x\(String(afterToolpaths, radix: 16))" }
    }

    private let lock = NSLock()
    private var lastError = ""

    /// The GL errors before the frame, after the stencil test and after the toolpaths.
    var drawError: String {
        lock.withLock { lastError }
    }

    private func drawTriangles(_ points: [GLfloat], color: (GLfloat, GLfloat, GLfloat)) {
        var vao: GLuint = 0
        var vbo: GLuint = 0
        glGenVertexArrays(1, &vao)
        glBindVertexArray(vao)
        glGenBuffers(1, &vbo)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), vbo)
        points.withUnsafeBytes { bytes in
            glBufferData(GLenum(GL_ARRAY_BUFFER), bytes.count, bytes.baseAddress, GLenum(GL_STATIC_DRAW))
        }
        glEnableVertexAttribArray(0)
        glVertexAttribPointer(0, 2, GLenum(GL_FLOAT), GLboolean(GL_FALSE), 0, nil)
        glUniform3f(glGetUniformLocation(program, "color"), color.0, color.1, color.2)
        glDrawArrays(GLenum(GL_TRIANGLES), 0, GLsizei(points.count / 2))
        glDeleteBuffers(1, &vbo)
        glDeleteVertexArrays(1, &vao)
    }

    private static func makeProgram() -> GLuint {
        func shader(_ type: Int32, _ source: String) -> GLuint {
            let shader = glCreateShader(GLenum(type))
            source.withCString { pointer in
                var string: UnsafePointer<GLchar>? = pointer
                glShaderSource(shader, 1, &string, nil)
            }
            glCompileShader(shader)
            return shader
        }
        let program = glCreateProgram()
        glAttachShader(program, shader(GL_VERTEX_SHADER, "#version 300 es\nlayout(location = 0) in vec2 position;\nvoid main() { gl_Position = vec4(position, 0.0, 1.0); }\n"))
        glAttachShader(program, shader(GL_FRAGMENT_SHADER, "#version 300 es\nprecision highp float;\nuniform vec3 color;\nout vec4 fragment;\nvoid main() { fragment = vec4(color, 1.0); }\n"))
        glLinkProgram(program)
        return program
    }

    /// Column-major, as OpenGL and libvgcode take matrices.
    private static func lookAt(eye: SIMD3<Float>, center: SIMD3<Float>, up: SIMD3<Float>) -> [Float] {
        let forward = simd_normalize(center - eye)
        let side = simd_normalize(simd_cross(forward, up))
        let upward = simd_cross(side, forward)
        return [
            side.x, upward.x, -forward.x, 0,
            side.y, upward.y, -forward.y, 0,
            side.z, upward.z, -forward.z, 0,
            -simd_dot(side, eye), -simd_dot(upward, eye), simd_dot(forward, eye), 1,
        ]
    }

    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> [Float] {
        let f = 1 / tan(fovY / 2)
        return [
            f / aspect, 0, 0, 0,
            0, f, 0, 0,
            0, 0, (far + near) / (near - far), -1,
            0, 0, 2 * far * near / (near - far), 0,
        ]
    }
}

struct GLCheckView: UIViewRepresentable {
    let renderer: GLCheckRenderer
    let onCreated: (OrcaGLView) -> Void

    func makeUIView(context: Context) -> OrcaGLView {
        let view = OrcaGLView(renderer: renderer)
        onCreated(view)
        return view
    }

    func updateUIView(_ view: OrcaGLView, context: Context) {}
}

struct GLCheckScreen: View {
    let slicerEngine: any SlicerEngine
    let presetManager: any PresetManager
    @State private var renderer = GLCheckRenderer()
    @State private var glView: OrcaGLView?
    @State private var status = "Slicing the 20 mm cube…"
    private let log = Logger(subsystem: "app.orcinus", category: "GLCheck")

    var body: some View {
        ZStack(alignment: .top) {
            GLCheckView(renderer: renderer) { view in
                Task { @MainActor in glView = view }
            }
            .ignoresSafeArea()
            Text(status)
                .font(.footnote)
                .padding(8)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                .padding()
        }
        .task { await sliceAndShow() }
    }

    private func sliceAndShow() async {
        guard await slicerEngine.status().ready else {
            status = "The engine is not ready"
            return
        }
        var presetsOutcome = await presetManager.presets()
        if case .success(let success) = presetsOutcome, success.presets.setupRequired {
            presetsOutcome = await presetManager.applyDefaultSetup()
        }
        guard case .success(let success) = presetsOutcome else {
            status = "Presets: \(presetsOutcome)"
            return
        }
        let presets = success.presets
        let directory = FileManager.default.temporaryDirectory
        let request = SliceRequest(
            jobId: SliceJobId("gl-check"),
            objects: [PlacedModel(model: .builtIn(.init(model: .calibrationCube20Mm)), mesh: ScenePath(""), instances: [])],
            output: OutputPath(directory.appending(path: "gl-check.gcode").path(percentEncoded: false)),
            toolpaths: ScenePath(directory.appending(path: "gl-check.toolpaths").path(percentEncoded: false)),
            printerProfile: presets.selection.printer,
            filamentProfile: presets.selection.filament,
            processProfile: presets.selection.process
        )
        guard case .success(let success) = await slicerEngine.slice(request: request, progressListener: { _ in }), let toolpaths = success.toolpaths else {
            status = "The cube did not slice with its toolpaths"
            return
        }
        guard let layer = await ToolpathsLayer.load(toolpaths) else {
            status = "The toolpaths could not be read"
            return
        }
        // requestRender() is the view's to call from any thread.
        nonisolated(unsafe) weak let view = glView
        layer.setOnChanged { view?.requestRender() }
        renderer.show(layer)
        glView?.requestRender()
        try? await Task.sleep(for: .seconds(2))
        let info = glView?.contextInfo ?? "no view"
        let shown = layer.view.value.map { "\($0.layerZs.count) layers, \($0.moves.count) moves of the top layer, \($0.roles.count) feature types" } ?? "nothing drawn"
        let bounds = [layer.bounds.min.x, layer.bounds.min.y, layer.bounds.min.z, layer.bounds.max.x, layer.bounds.max.y, layer.bounds.max.z]
        status = "\(info)\nGL errors: \(renderer.drawError)\nViewer: \(shown)\nToolpaths bounds: \(bounds.map { String(format: "%.1f", $0) }.joined(separator: " "))"
        log.notice("GL check: \(status, privacy: .public)")
    }
}

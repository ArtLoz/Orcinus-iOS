// Port of :render:scene gl/GlResources.kt of the Android version.

import Foundation
import OpenGLES

// Thin wrappers over OpenGL ES 3.0 objects. Every call runs on the GL thread
// with the context current; objects die with the context and are created
// again when it is recreated.

/// One of OrcaSlicer's shader programs, loaded from the assets converted at build time.
final class GlProgram {
    let id: GLuint
    private var uniforms: [String: GLint] = [:]

    /// `assets`: the bundle whose `shaders` folder holds the programs, as
    /// Android's assets hold them in `orca/shaders`. Kotlin's check() throws.
    init(_ assets: Bundle, _ name: String) throws {
        let vertex = try GlProgram.compile(GLenum(GL_VERTEX_SHADER), try GlProgram.readShader(assets, "\(name).vs"), "\(name).vs")
        let fragment = try GlProgram.compile(GLenum(GL_FRAGMENT_SHADER), try GlProgram.readShader(assets, "\(name).fs"), "\(name).fs")
        id = glCreateProgram()
        glAttachShader(id, vertex)
        glAttachShader(id, fragment)
        // Fixed locations let one vertex array serve every program.
        glBindAttribLocation(id, GLuint(GlProgram.position), "v_position")
        glBindAttribLocation(id, GLuint(GlProgram.normal), "v_normal")
        glBindAttribLocation(id, GLuint(GlProgram.texCoord), "v_tex_coord")
        glLinkProgram(id)
        glDeleteShader(vertex)
        glDeleteShader(fragment)
        var status: GLint = 0
        glGetProgramiv(id, GLenum(GL_LINK_STATUS), &status)
        guard status == GL_TRUE else {
            throw IllegalStateException("Linking shader \(name) failed: \(GlProgram.infoLog(id, glGetProgramiv, glGetProgramInfoLog))")
        }
    }

    func use() {
        glUseProgram(id)
    }

    private func location(_ name: String) -> GLint {
        if let location = uniforms[name] { return location }
        let location = glGetUniformLocation(id, name)
        uniforms[name] = location
        return location
    }

    func setMatrix4(_ name: String, _ columns: [Float]) {
        let location = location(name)
        if location >= 0 { glUniformMatrix4fv(location, 1, GLboolean(GL_FALSE), columns) }
    }

    func setMatrix3(_ name: String, _ columns: [Float]) {
        let location = location(name)
        if location >= 0 { glUniformMatrix3fv(location, 1, GLboolean(GL_FALSE), columns) }
    }

    func setVec4(_ name: String, _ x: Float, _ y: Float, _ z: Float, _ w: Float) {
        let location = location(name)
        if location >= 0 { glUniform4f(location, x, y, z, w) }
    }

    func setVec3(_ name: String, _ x: Float, _ y: Float, _ z: Float) {
        let location = location(name)
        if location >= 0 { glUniform3f(location, x, y, z) }
    }

    func setVec2(_ name: String, _ x: Float, _ y: Float) {
        let location = location(name)
        if location >= 0 { glUniform2f(location, x, y) }
    }

    func setFloat(_ name: String, _ value: Float) {
        let location = location(name)
        if location >= 0 { glUniform1f(location, value) }
    }

    func setInt(_ name: String, _ value: Int) {
        let location = location(name)
        if location >= 0 { glUniform1i(location, GLint(value)) }
    }

    func setBoolean(_ name: String, _ value: Bool) {
        setInt(name, value ? 1 : 0)
    }

    func release() {
        glDeleteProgram(id)
    }

    private static func compile(_ type: GLenum, _ source: String, _ name: String) throws -> GLuint {
        let shader = glCreateShader(type)
        source.withCString { text in
            var sources: UnsafePointer<GLchar>? = text
            glShaderSource(shader, 1, &sources, nil)
        }
        glCompileShader(shader)
        var status: GLint = 0
        glGetShaderiv(shader, GLenum(GL_COMPILE_STATUS), &status)
        guard status == GL_TRUE else {
            throw IllegalStateException("Compiling shader \(name) failed: \(infoLog(shader, glGetShaderiv, glGetShaderInfoLog))")
        }
        return shader
    }

    private static func readShader(_ assets: Bundle, _ file: String) throws -> String {
        guard let shaders = assets.url(forResource: "shaders", withExtension: nil) else {
            throw IllegalStateException("No shaders in \(assets.bundlePath)")
        }
        return try String(contentsOf: shaders.appending(path: file), encoding: .utf8)
    }

    /// GLES30.glGetProgramInfoLog() and glGetShaderInfoLog(): the log of `object`.
    private static func infoLog(
        _ object: GLuint,
        _ parameter: (GLuint, GLenum, UnsafeMutablePointer<GLint>?) -> Void,
        _ read: (GLuint, GLsizei, UnsafeMutablePointer<GLsizei>?, UnsafeMutablePointer<GLchar>?) -> Void
    ) -> String {
        var length: GLint = 0
        parameter(object, GLenum(GL_INFO_LOG_LENGTH), &length)
        guard length > 0 else { return "" }
        var buffer = [GLchar](repeating: 0, count: Int(length))
        read(object, length, nil, &buffer)
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    static let position = 0
    static let normal = 1
    static let texCoord = 2
}

/// A vertex array with one interleaved float buffer.
final class GlVertexArray {
    private var vertexArray: GLuint = 0
    private var buffer: GLuint = 0
    private let stride: Int
    let vertexCount: Int
    private let mode: GLenum

    init(
        data: [Float],
        /// Attribute locations (GlProgram.position, ...) and their component counts, in buffer order.
        layout: [(Int, Int)],
        mode: GLenum
    ) {
        self.mode = mode
        stride = layout.reduce(0) { $0 + $1.1 }
        vertexCount = data.count / stride
        glGenVertexArrays(1, &vertexArray)
        glBindVertexArray(vertexArray)
        glGenBuffers(1, &buffer)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), buffer)
        data.withUnsafeBytes { bytes in
            glBufferData(GLenum(GL_ARRAY_BUFFER), bytes.count, bytes.baseAddress, GLenum(GL_STATIC_DRAW))
        }
        var offset = 0
        for (location, size) in layout {
            glEnableVertexAttribArray(GLuint(location))
            glVertexAttribPointer(
                GLuint(location),
                GLint(size),
                GLenum(GL_FLOAT),
                GLboolean(GL_FALSE),
                GLsizei(stride * MemoryLayout<Float>.size),
                UnsafeRawPointer(bitPattern: offset * MemoryLayout<Float>.size)
            )
            offset += size
        }
        glBindVertexArray(0)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), 0)
    }

    /// A tile-based GPU keeps every vertex of a render pass it shaded in memory
    /// until the pass ends: the twelve million vertices of a model of four
    /// million triangles take more than a phone has left after a few quick
    /// frames, and the GPU stops. A large array is drawn [VERTICES_PER_PASS] at
    /// a time, glFlush() ending each pass.
    func draw() {
        if vertexCount == 0 { return }
        glBindVertexArray(vertexArray)
        var first = 0
        while first < vertexCount {
            if first > 0 { glFlush() }
            let count = min(GlVertexArray.verticesPerPass, vertexCount - first)
            glDrawArrays(mode, GLint(first), GLsizei(count))
            first += count
        }
        glBindVertexArray(0)
    }

    func release() {
        glDeleteBuffers(1, &buffer)
        glDeleteVertexArrays(1, &vertexArray)
    }

    /// A multiple of both 3 (GL_TRIANGLES) and 2 (GL_LINES), so no primitive is split.
    private static let verticesPerPass = 3 * 2 * 262_144

    /// Kotlin's direct FloatBuffer of `values`; on iOS the array goes to GL as it is.
    static func floatBuffer(_ values: [Float]) -> [Float] {
        values
    }
}

/// An RGBA texture with mipmaps.
final class GlTexture {
    let id: GLuint

    init(width: Int, height: Int, rgba: [UInt8]) {
        var ids: GLuint = 0
        glGenTextures(1, &ids)
        id = ids
        glBindTexture(GLenum(GL_TEXTURE_2D), id)
        glPixelStorei(GLenum(GL_UNPACK_ALIGNMENT), 1)
        rgba.withUnsafeBytes { pixels in
            glTexImage2D(
                GLenum(GL_TEXTURE_2D), 0, GL_RGBA, GLsizei(width), GLsizei(height), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), pixels.baseAddress
            )
        }
        glGenerateMipmap(GLenum(GL_TEXTURE_2D))
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR_MIPMAP_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
        if glGetString(GLenum(GL_EXTENSIONS)).map({ String(cString: $0) })?.contains(GlTexture.anisotropicExtension) == true {
            var maxAnisotropy: GLfloat = 0
            glGetFloatv(GlTexture.maxTextureMaxAnisotropy, &maxAnisotropy)
            glTexParameterf(GLenum(GL_TEXTURE_2D), GlTexture.textureMaxAnisotropy, maxAnisotropy)
        }
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
    }

    func release() {
        var ids = id
        glDeleteTextures(1, &ids)
    }

    private static let anisotropicExtension = "GL_EXT_texture_filter_anisotropic"
    private static let textureMaxAnisotropy: GLenum = 0x84FE
    private static let maxTextureMaxAnisotropy: GLenum = 0x84FF
}

/// A frame drawn off screen for the passes over the whole of it: a colour and a
/// depth and stencil buffer, multisampled with [samples] as the surface would
/// be, which [resolve] copies into [texture] and, when asked, [depthTexture],
/// as desktop OpenGL copies the frame it drew (glCopyTexSubImage2D cannot read
/// the surface's depth on OpenGL ES). [complete] tells whether the driver took it.
final class GlOffscreenFrame {
    let width: Int
    let height: Int
    let texture: GLuint
    let depthTexture: GLuint
    private let resolveFramebuffer: GLuint
    private let drawFramebuffer: GLuint
    private let renderbuffers: [GLuint]
    let complete: Bool

    /// iOS: the surface's framebuffer, which [bind] finds bound and [resolve]
    /// binds again; Android's surface is framebuffer 0.
    private var surface: GLuint = 0

    init(width: Int, height: Int, samples: Int) {
        self.width = width
        self.height = height
        // iOS: the framebuffer bound before, which the frame binds again once made, as Android binds 0.
        var previous: GLint = 0
        glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &previous)
        var ids: [GLuint] = [0, 0]
        glGenTextures(2, &ids)
        texture = ids[0]
        depthTexture = ids[1]
        glBindTexture(GLenum(GL_TEXTURE_2D), texture)
        glTexImage2D(GLenum(GL_TEXTURE_2D), 0, GL_RGBA8, GLsizei(width), GLsizei(height), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), nil)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), GL_CLAMP_TO_EDGE)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
        // A depth texture is read with nearest filtering alone on OpenGL ES.
        glBindTexture(GLenum(GL_TEXTURE_2D), depthTexture)
        glTexImage2D(
            GLenum(GL_TEXTURE_2D), 0, GL_DEPTH24_STENCIL8, GLsizei(width), GLsizei(height), 0, GLenum(GL_DEPTH_STENCIL), GLenum(GL_UNSIGNED_INT_24_8), nil
        )
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_NEAREST)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_NEAREST)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), GL_CLAMP_TO_EDGE)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)

        glGenFramebuffers(2, &ids)
        resolveFramebuffer = ids[0]
        drawFramebuffer = ids[1]
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), resolveFramebuffer)
        glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_TEXTURE_2D), texture, 0)
        glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_STENCIL_ATTACHMENT), GLenum(GL_TEXTURE_2D), depthTexture, 0)
        let resolveComplete = glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER)) == GLenum(GL_FRAMEBUFFER_COMPLETE)

        // The frame is drawn apart from the textures, which the passes over it read.
        var renderbuffers: [GLuint] = [0, 0]
        glGenRenderbuffers(2, &renderbuffers)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), drawFramebuffer)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), renderbuffers[0])
        glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), GLsizei(samples), GLenum(GL_RGBA8), GLsizei(width), GLsizei(height))
        glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_RENDERBUFFER), renderbuffers[0])
        // The surface's depth and stencil, as the canvas asks for them.
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), renderbuffers[1])
        glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), GLsizei(samples), GLenum(GL_DEPTH24_STENCIL8), GLsizei(width), GLsizei(height))
        glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_STENCIL_ATTACHMENT), GLenum(GL_RENDERBUFFER), renderbuffers[1])
        self.renderbuffers = renderbuffers
        complete = resolveComplete && glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER)) == GLenum(GL_FRAMEBUFFER_COMPLETE)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), 0)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), GLuint(previous))
    }

    /// Draws into the frame from now on.
    func bind() {
        // iOS: the surface is the framebuffer bound until now.
        var bound: GLint = 0
        glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &bound)
        surface = GLuint(bound)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), drawFramebuffer)
    }

    /// Resolves the samples into [texture], and with [depth] into [depthTexture] too, and draws on the surface again.
    func resolve(depth: Bool = false) {
        glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), drawFramebuffer)
        glBindFramebuffer(GLenum(GL_DRAW_FRAMEBUFFER), resolveFramebuffer)
        glBlitFramebuffer(
            0, 0, GLint(width), GLint(height), 0, 0, GLint(width), GLint(height), GLbitfield(GL_COLOR_BUFFER_BIT), GLenum(GL_NEAREST)
        )
        if depth {
            glBlitFramebuffer(
                0, 0, GLint(width), GLint(height), 0, 0, GLint(width), GLint(height), GLbitfield(GL_DEPTH_BUFFER_BIT), GLenum(GL_NEAREST)
            )
        }
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), surface)
    }

    func release() {
        var framebuffers = [resolveFramebuffer, drawFramebuffer]
        glDeleteFramebuffers(2, &framebuffers)
        var renderbuffers = renderbuffers
        glDeleteRenderbuffers(2, &renderbuffers)
        var textures = [texture, depthTexture]
        glDeleteTextures(2, &textures)
    }
}

/// GLVolume::render_with_outline()'s first pass: a framebuffer of [width] by
/// [height] with a depth texture alone (GL_DEPTH_COMPONENT32F), into which a
/// volume is drawn so its second pass can find its silhouette. OpenGL ES samples
/// a depth texture only with nearest filtering, which reads the same texels the
/// shader asks for at the pixels' centres.
final class GlDepthTarget {
    let width: Int
    let height: Int
    let texture: GLuint
    private let framebuffer: GLuint
    let complete: Bool

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        var ids: GLuint = 0
        glGenTextures(1, &ids)
        texture = ids
        glBindTexture(GLenum(GL_TEXTURE_2D), texture)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_S), GL_CLAMP_TO_EDGE)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_NEAREST)
        glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_NEAREST)
        glTexImage2D(
            GLenum(GL_TEXTURE_2D), 0, GL_DEPTH_COMPONENT32F, GLsizei(width), GLsizei(height), 0, GLenum(GL_DEPTH_COMPONENT), GLenum(GL_FLOAT), nil
        )
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)

        var previous: GLint = 0
        glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &previous)
        glGenFramebuffers(1, &ids)
        framebuffer = ids
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), framebuffer)
        glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_ATTACHMENT), GLenum(GL_TEXTURE_2D), texture, 0)
        complete = glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER)) == GLenum(GL_FRAMEBUFFER_COMPLETE)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), GLuint(previous))
    }

    /// Draws into the depth texture, cleared, until [unbind] goes back to [previous].
    func bind() {
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), framebuffer)
        glClear(GLbitfield(GL_DEPTH_BUFFER_BIT))
    }

    func unbind(_ previous: GLuint) {
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), previous)
    }

    func release() {
        var framebuffers = framebuffer
        glDeleteFramebuffers(1, &framebuffers)
        var textures = texture
        glDeleteTextures(1, &textures)
    }
}

/// java.lang.IllegalStateException, which Kotlin's check() throws where the
/// GL objects cannot be made: the plate view's GL thread dies of it, the
/// thumbnails' caller goes without them.
struct IllegalStateException: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

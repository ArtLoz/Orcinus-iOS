import Foundation
import OpenGLES
import Testing
@testable import RenderScene

/// OrcaSlicer's shaders, as scripts/convert-orca-shaders.py turns them into
/// OpenGL ES 3.0, compile and link with iOS's OpenGL ES.
@Suite struct OrcaShadersTests {
    @Test(arguments: [
        "flat", "flat_clip", "flat_texture", "fxaa", "gouraud", "gouraud_light", "hotbed", "phong", "printbed", "printbed_shadow", "ssao",
        "texture_displacement_shaded", "texture_displacement_uvcheck", "thumbnail",
        "variable_layer_height", "xray",
    ])
    func everyShaderCompilesAndLinks(name: String) throws {
        try GLTestLock.withLock { try compileAndLink(name) }
    }

    private func compileAndLink(_ name: String) throws {
        let context = try #require(EAGLContext(api: .openGLES3))
        #expect(EAGLContext.setCurrent(context))
        defer { EAGLContext.setCurrent(nil) }

        let shaders = try #require(Bundle.module.url(forResource: "shaders", withExtension: nil))
        let vertex = try compile(GLenum(GL_VERTEX_SHADER), shaders.appending(path: "\(name).vs"))
        let fragment = try compile(GLenum(GL_FRAGMENT_SHADER), shaders.appending(path: "\(name).fs"))
        let program = glCreateProgram()
        glAttachShader(program, vertex)
        glAttachShader(program, fragment)
        glLinkProgram(program)
        var linked: GLint = 0
        glGetProgramiv(program, GLenum(GL_LINK_STATUS), &linked)
        #expect(linked == GL_TRUE, "\(name): \(log(program, glGetProgramiv, glGetProgramInfoLog))")
        glDeleteProgram(program)
        glDeleteShader(vertex)
        glDeleteShader(fragment)
    }

    private func compile(_ kind: GLenum, _ file: URL) throws -> GLuint {
        let source = try String(contentsOf: file, encoding: .utf8)
        let shader = glCreateShader(kind)
        source.withCString { pointer in
            var text: UnsafePointer<GLchar>? = pointer
            glShaderSource(shader, 1, &text, nil)
        }
        glCompileShader(shader)
        var compiled: GLint = 0
        glGetShaderiv(shader, GLenum(GL_COMPILE_STATUS), &compiled)
        #expect(compiled == GL_TRUE, "\(file.lastPathComponent): \(log(shader, glGetShaderiv, glGetShaderInfoLog))")
        return shader
    }

    private func log(
        _ object: GLuint,
        _ parameter: (GLuint, GLenum, UnsafeMutablePointer<GLint>?) -> Void,
        _ read: (GLuint, GLsizei, UnsafeMutablePointer<GLsizei>?, UnsafeMutablePointer<GLchar>?) -> Void
    ) -> String {
        var length: GLint = 0
        parameter(object, GLenum(GL_INFO_LOG_LENGTH), &length)
        guard length > 0 else { return "" }
        var buffer = [GLchar](repeating: 0, count: Int(length))
        read(object, length, nil, &buffer)
        return String(cString: buffer)
    }
}

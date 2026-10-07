import Foundation
import OpenGLES
import QuartzCore
import UIKit

/// What draws into an `OrcaGLView`, on its GL thread: the counterpart of the
/// Android version's GLSurfaceView.Renderer.
public protocol GLRenderer: AnyObject {
    /// The context is new: every GL object made before is gone.
    func contextCreated()
    /// Draws a frame of `width` × `height` pixels into `framebuffer`, which is
    /// bound. It is not 0: iOS has no default framebuffer.
    func draw(framebuffer: GLuint, width: Int, height: Int)
}

/// The surface the plate view draws on: OpenGL ES 3.0 on a `CAEAGLLayer`, with
/// its own GL thread, as the Android version's GLSurfaceView. Frames are drawn
/// on request (RENDERMODE_WHEN_DIRTY) into a multisampled framebuffer with a
/// depth and an 8-bit stencil buffer, which is resolved into the layer's.
public final class OrcaGLView: UIView {
    override public class var layerClass: AnyClass {
        CAEAGLLayer.self
    }

    private let thread: GLThread

    /// `samples`: the multisampling asked for, clamped to GL_MAX_SAMPLES; 0 for none.
    public init(renderer: GLRenderer, samples: Int = 4) {
        thread = GLThread(renderer: renderer, samples: samples)
        super.init(frame: .zero)
        let layer = layer as! CAEAGLLayer
        // The plate view is opaque, which also saves the compositor the premultiplied blend.
        layer.isOpaque = true
        layer.drawableProperties = [
            kEAGLDrawablePropertyRetainedBacking: false,
            kEAGLDrawablePropertyColorFormat: kEAGLColorFormatRGBA8,
        ]
        contentScaleFactor = UIScreen.main.scale
        thread.attach(layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        thread.stop()
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        thread.resize()
        thread.requestRender()
    }

    public func requestRender() {
        thread.requestRender()
    }

    /// What the context reports once it is made: GL_VERSION, GL_RENDERER and GL_MAX_SAMPLES.
    public var contextInfo: String {
        thread.contextInfo
    }
}

/// The GL thread: owns the EAGL context and the framebuffers, and runs the
/// renderer. Requests from the main thread are coalesced into one frame.
private final class GLThread: @unchecked Sendable {
    private let condition = NSCondition()
    private weak var renderer: GLRenderer?
    private let requestedSamples: Int
    private var layer: CAEAGLLayer?
    private var renderRequested = false
    private var resizeRequested = false
    private var stopped = false
    private var info = ""

    private var context: EAGLContext?
    private var framebuffer: GLuint = 0
    private var colorRenderbuffer: GLuint = 0
    private var multisampleFramebuffer: GLuint = 0
    private var multisampleColor: GLuint = 0
    private var depthStencil: GLuint = 0
    private var samples: GLsizei = 0
    private var width: GLint = 0
    private var height: GLint = 0

    init(renderer: GLRenderer, samples: Int) {
        self.renderer = renderer
        requestedSamples = samples
        let thread = Thread { [self] in run() }
        thread.name = "OrcaSlicer GL"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    var contextInfo: String {
        condition.withLock { info }
    }

    func attach(_ layer: CAEAGLLayer) {
        condition.withLock { self.layer = layer }
    }

    func resize() {
        condition.withLock {
            resizeRequested = true
            condition.signal()
        }
    }

    func requestRender() {
        condition.withLock {
            renderRequested = true
            condition.signal()
        }
    }

    func stop() {
        condition.withLock {
            stopped = true
            condition.signal()
        }
    }

    private func run() {
        guard let context = EAGLContext(api: .openGLES3) else {
            condition.withLock { info = "OpenGL ES 3 is unavailable" }
            return
        }
        self.context = context
        EAGLContext.setCurrent(context)
        var maxSamples: GLint = 0
        glGetIntegerv(GLenum(GL_MAX_SAMPLES), &maxSamples)
        samples = GLsizei(min(requestedSamples, Int(maxSamples)))
        let version = String(cString: glGetString(GLenum(GL_VERSION)))
        let rendererName = String(cString: glGetString(GLenum(GL_RENDERER)))
        condition.withLock { info = "\(version); \(rendererName); GL_MAX_SAMPLES \(maxSamples)" }
        renderer?.contextCreated()

        while true {
            condition.lock()
            while !renderRequested && !resizeRequested && !stopped {
                condition.wait()
            }
            let stop = stopped
            let resize = resizeRequested
            let layer = self.layer
            renderRequested = false
            resizeRequested = false
            condition.unlock()
            if stop {
                break
            }
            if resize, let layer {
                makeFramebuffers(layer)
            }
            drawFrame()
        }
        deleteFramebuffers()
        EAGLContext.setCurrent(nil)
    }

    private func makeFramebuffers(_ layer: CAEAGLLayer) {
        deleteFramebuffers()
        glGenFramebuffers(1, &framebuffer)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), framebuffer)
        glGenRenderbuffers(1, &colorRenderbuffer)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), colorRenderbuffer)
        context?.renderbufferStorage(Int(GL_RENDERBUFFER), from: layer)
        glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_RENDERBUFFER), colorRenderbuffer)
        glGetRenderbufferParameteriv(GLenum(GL_RENDERBUFFER), GLenum(GL_RENDERBUFFER_WIDTH), &width)
        glGetRenderbufferParameteriv(GLenum(GL_RENDERBUFFER), GLenum(GL_RENDERBUFFER_HEIGHT), &height)
        guard width > 0, height > 0 else { return }

        // What the frame is drawn into: multisampled colour with depth and an
        // 8-bit stencil (cast shadows and the SSAO mask need it), resolved with
        // glBlitFramebuffer into the layer's renderbuffer.
        glGenFramebuffers(1, &multisampleFramebuffer)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), multisampleFramebuffer)
        glGenRenderbuffers(1, &multisampleColor)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), multisampleColor)
        glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), samples, GLenum(GL_RGBA8), width, height)
        glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_RENDERBUFFER), multisampleColor)
        glGenRenderbuffers(1, &depthStencil)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), depthStencil)
        glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), samples, GLenum(GL_DEPTH24_STENCIL8), width, height)
        glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_STENCIL_ATTACHMENT), GLenum(GL_RENDERBUFFER), depthStencil)
        let status = glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER))
        if status != GLenum(GL_FRAMEBUFFER_COMPLETE) {
            condition.withLock { info += "; incomplete framebuffer 0x\(String(status, radix: 16))" }
        }
    }

    private func deleteFramebuffers() {
        for var name in [framebuffer, multisampleFramebuffer] where name != 0 {
            glDeleteFramebuffers(1, &name)
        }
        for var name in [colorRenderbuffer, multisampleColor, depthStencil] where name != 0 {
            glDeleteRenderbuffers(1, &name)
        }
        framebuffer = 0
        multisampleFramebuffer = 0
        colorRenderbuffer = 0
        multisampleColor = 0
        depthStencil = 0
    }

    private func drawFrame() {
        guard multisampleFramebuffer != 0, let renderer else { return }
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), multisampleFramebuffer)
        glViewport(0, 0, width, height)
        renderer.draw(framebuffer: multisampleFramebuffer, width: Int(width), height: Int(height))

        glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), multisampleFramebuffer)
        glBindFramebuffer(GLenum(GL_DRAW_FRAMEBUFFER), framebuffer)
        glBlitFramebuffer(0, 0, width, height, 0, 0, width, height, GLbitfield(GL_COLOR_BUFFER_BIT), GLenum(GL_NEAREST))
        // The multisampled buffers are not needed once resolved.
        var discarded: [GLenum] = [GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_DEPTH_ATTACHMENT), GLenum(GL_STENCIL_ATTACHMENT)]
        glInvalidateFramebuffer(GLenum(GL_READ_FRAMEBUFFER), GLsizei(discarded.count), &discarded)
        glBindRenderbuffer(GLenum(GL_RENDERBUFFER), colorRenderbuffer)
        context?.presentRenderbuffer(Int(GL_RENDERBUFFER))
    }
}

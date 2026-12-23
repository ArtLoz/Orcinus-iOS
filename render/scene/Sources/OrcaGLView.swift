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
///
/// As GLSurfaceView's, the GL thread runs while the view is in a window: it
/// starts once the view enters one and makes its context, and it ends when the
/// view leaves it, the context with it (onAttachedToWindow() and
/// onDetachedFromWindow()); back in a window, a new thread makes a new
/// context. `onPause()` and `onResume()` are GLSurfaceView's: paused, the
/// thread issues no GL call, as iOS ends an app that uses the GPU in the
/// background. The plate view's PlateSurfaceView extends it, as Kotlin's
/// extends GLSurfaceView, and overrides `requestRender()` for the FPS cap.
public class OrcaGLView: UIView {
    override public class var layerClass: AnyClass {
        CAEAGLLayer.self
    }

    private let thread: GLThread
    /// The drawable's size the framebuffers were last made for; nil before the first layout.
    private var framebufferSize: CGSize?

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
        thread.attach(layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        thread.stop()
    }

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        if let window {
            // A layer drawn by OpenGL ES keeps a scale of 1 unless it is given the screen's.
            let scale = window.traitCollection.displayScale
            if contentScaleFactor != scale {
                contentScaleFactor = scale
                setNeedsLayout()
            }
            thread.start()
        } else {
            // onDetachedFromWindow(): waits for the GL thread to end, which destroys the context.
            thread.stopAndWait()
        }
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        // GLSurfaceView's surfaceChanged(): new framebuffers when the drawable's size changes.
        let size = drawableSize
        if size == framebufferSize { return }
        framebufferSize = size
        thread.resize()
        thread.requestRender()
    }

    /// The size of the layer's drawable in whole pixels, which the GL thread's framebuffers take: the bounds at the content scale.
    var drawableSize: CGSize {
        CGSize(width: (bounds.width * contentScaleFactor).rounded(), height: (bounds.height * contentScaleFactor).rounded())
    }

    /// Asks the GL thread for a frame. As GLSurfaceView's, it may be called from any thread.
    nonisolated public func requestRender() {
        thread.requestRender()
    }

    /// GLSurfaceView.onPause(): returns once the GL thread has finished its
    /// frame and the GPU its work (glFinish()); the thread then draws nothing,
    /// and issues no GL call, until onResume(). The context is kept.
    public func onPause() {
        thread.onPause()
    }

    /// GLSurfaceView.onResume(): the GL thread goes on, and draws a frame.
    public func onResume() {
        thread.onResume()
    }

    /// What the context reports once it is made: GL_VERSION, GL_RENDERER and GL_MAX_SAMPLES.
    public var contextInfo: String {
        thread.contextInfo
    }

    /// A frame was asked for that is not on the layer yet.
    var isDrawing: Bool {
        thread.isDrawing
    }
}

/// The GL thread: owns the EAGL context and the framebuffers, and runs the
/// renderer. Requests from the main thread are coalesced into one frame. The
/// thread runs from start() until stop() or stopAndWait(), and start() runs
/// it again with a new context, as GLSurfaceView makes a new GLThread.
private final class GLThread: @unchecked Sendable {
    private let condition = NSCondition()
    private weak var renderer: GLRenderer?
    private let requestedSamples: Int
    private var layer: CAEAGLLayer?
    private var renderRequested = false
    private var resizeRequested = false
    /// requestExitAndWait(): the thread ends after its frame.
    private var exitRequested = false
    /// A thread runs run(), from start() until it has ended.
    private var running = false
    /// onPause() asked for a pause, and the thread is paused: it finished its frame and called glFinish().
    private var pauseRequested = false
    private var paused = false
    /// drawFrame() runs.
    private var drawing = false
    private var info = ""

    // The GL thread's own.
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
    }

    var contextInfo: String {
        condition.withLock { info }
    }

    var isDrawing: Bool {
        condition.withLock { running && !pauseRequested && (renderRequested || resizeRequested || drawing) }
    }

    func attach(_ layer: CAEAGLLayer) {
        condition.withLock { self.layer = layer }
    }

    /// onAttachedToWindow(): a thread, which makes a new context and its framebuffers and draws.
    func start() {
        let starts = condition.withLock {
            if running { return false }
            running = true
            exitRequested = false
            resizeRequested = true
            renderRequested = true
            return true
        }
        guard starts else { return }
        let thread = Thread { [self] in run() }
        thread.name = "OrcaSlicer GL"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func resize() {
        condition.withLock {
            resizeRequested = true
            condition.broadcast()
        }
    }

    func requestRender() {
        condition.withLock {
            renderRequested = true
            condition.broadcast()
        }
    }

    /// The view goes: the thread ends after its frame.
    func stop() {
        condition.withLock {
            exitRequested = true
            condition.broadcast()
        }
    }

    /// requestExitAndWait(): returns once the thread has ended and its context is gone.
    func stopAndWait() {
        condition.withLock {
            exitRequested = true
            condition.broadcast()
            while running {
                condition.wait()
            }
        }
    }

    func onPause() {
        condition.withLock {
            pauseRequested = true
            condition.broadcast()
            while running && !paused {
                condition.wait()
            }
        }
    }

    func onResume() {
        condition.withLock {
            pauseRequested = false
            renderRequested = true
            condition.broadcast()
        }
    }

    private func run() {
        // Paused when the thread ends: no GL call then, not even to delete.
        var endsPaused = false
        while true {
            condition.lock()
            while !exitRequested && !pauseRequested && !renderRequested && !resizeRequested {
                condition.wait()
            }
            if exitRequested {
                condition.unlock()
                break
            }
            if pauseRequested {
                condition.unlock()
                // What the GPU was given is done before onPause() returns.
                if context != nil {
                    glFinish()
                }
                condition.lock()
                paused = true
                condition.broadcast()
                while pauseRequested && !exitRequested {
                    condition.wait()
                }
                endsPaused = exitRequested
                if !endsPaused {
                    paused = false
                }
                condition.unlock()
                if endsPaused {
                    break
                }
                continue
            }
            let resize = resizeRequested
            let layer = self.layer
            renderRequested = false
            resizeRequested = false
            drawing = true
            condition.unlock()
            // GLSurfaceView makes its context once it has something to draw and is not paused.
            if context == nil && !makeContext() {
                break
            }
            if resize, let layer {
                makeFramebuffers(layer)
            }
            drawFrame()
            condition.withLock { drawing = false }
        }
        if context != nil {
            if !endsPaused {
                deleteFramebuffers()
            }
            EAGLContext.setCurrent(nil)
            context = nil
        }
        condition.withLock {
            running = false
            paused = false
            drawing = false
            condition.broadcast()
        }
    }

    private func makeContext() -> Bool {
        guard let context = EAGLContext(api: .openGLES3) else {
            condition.withLock { info = "OpenGL ES 3 is unavailable" }
            return false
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
        return true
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
        // 8-bit stencil, as OpenGLManager::create_wxglcanvas() asks for one,
        // resolved with glBlitFramebuffer into the layer's renderbuffer.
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

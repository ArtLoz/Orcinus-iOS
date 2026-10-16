// Port of :render:scene PlateNavigator.kt of the Android version.

import CoreDesignSystem
import CoreModel
import Observation
import QuartzCore
import SwiftUI

/// The place of GLCanvas3D::_render_3d_navigator(): a square of the page's
/// layout, beside the canvas toolbar, where the [PlateView] that [camera]
/// drives draws ImGuizmo::ViewManipulate()'s cube. The view draws the cube and
/// takes the touches on it itself, as OrcaSlicer's canvas holds the ImGui
/// window: a finger on a face, an edge or a corner of the cube is the
/// navigator's, and one beside it goes on turning the view.
///
/// [faceLabels] are the faces' names in ImGuizmo::FACES order: back, top,
/// right, front, bottom and left.
///
/// iOS: the square's bounds are in the window's points (Compose's boundsInRoot()
/// gives the root's pixels), and the page applies its own modifiers to the view.
public struct PlateNavigator: View {
    private let camera: PlateViewCamera
    private let faceLabels: [String]
    /// Where the view was measured last, which the camera gets again as the view shows again.
    @State private var slot: NavigatorSlot?

    public init(camera: PlateViewCamera, faceLabels: [String]) {
        self.camera = camera
        self.faceLabels = faceLabels
    }

    public var body: some View {
        Color.clear
            .frame(width: navigatorSize, height: navigatorSize)
            .onGeometryChange(for: NavigatorSlot.self) { coordinates in
                NavigatorSlot(bounds: coordinates.frame(in: .global), faceLabels: faceLabels)
            } action: { slot in
                self.slot = slot
                camera.navigatorSlot = slot
            }
            // DisposableEffect(camera) { onDispose { … } }: the task ends when the view goes or the camera changes.
            // iOS: SwiftUI also ends it while a page covers the view (a full-screen page on a phone), and
            // measures the view again only once it moves, so the task gives the camera the slot again as
            // the view shows again: without it the cube was gone after such a page closed.
            .task(id: ObjectIdentifier(camera)) { [camera] in
                if let slot { camera.navigatorSlot = slot }
                while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
                camera.navigatorSlot = nil
            }
    }
}

/// Where the page placed the navigator, in the root's pixels, and the names of its faces.
internal struct NavigatorSlot: Hashable, Sendable {
    var bounds: CGRect
    var faceLabels: [String]

    init(bounds: CGRect, faceLabels: [String]) {
        self.bounds = bounds
        self.faceLabels = faceLabels
    }
}

/// The navigator of a view: ViewManipulate()'s state, the box the finger
/// holds, and the clicks whose turn is under way. [square] is where it stands
/// in the view, in pixels; null while the page shows none.
@MainActor
@Observable
internal final class NavigatorInput {
    private let controller: PlateViewController
    let navigator = ViewNavigator()
    var pressedBox = -1
    var turns = 0
    @ObservationIgnored var square: CGRect?
    @ObservationIgnored var density: Float = 1
    @ObservationIgnored var touchSlop: Float = 0

    /// The locals of Android's handle() while its finger stays down: where it
    /// was last, how far it travelled, and whether it drags.
    @ObservationIgnored private var gesture: (last: CGPoint, travelled: Float, dragging: Bool)?

    init(controller: PlateViewController) {
        self.controller = controller
    }

    /// ImGuizmo captures the mouse over a box of the cube (SetNextFrameWantCaptureMouse()),
    /// so GLCanvas3D::on_mouse() leaves it alone: when [down] presses a box, the
    /// whole gesture is the navigator's and true is returned; otherwise the view
    /// takes it.
    ///
    /// iOS: Android's handle() awaits the finger's events until it goes up; here
    /// the view hands them over as they come: this the press, handleMove() each
    /// event while the finger stays down, handleUp() its end, which a cancelled
    /// touch ends too. The points are in the view's coordinates, as [square].
    func handle(_ down: CGPoint) -> Bool {
        guard let square else { return false }
        if !square.contains(down) { return false }
        let origin = square.origin
        if !navigator.press(controller.navigatorView.value, Float(down.x - origin.x), Float(down.y - origin.y), Float(square.width)) { return false }
        pressedBox = navigator.pressedBox
        gesture = (last: down, travelled: 0, dragging: false)
        return true
    }

    /// An event of the finger [handle] took while it stays down.
    func handleMove(_ position: CGPoint) {
        guard var gesture else { return }
        let delta = CGPoint(x: position.x - gesture.last.x, y: position.y - gesture.last.y)
        gesture.last = position
        gesture.travelled += Float(hypot(Double(delta.x), Double(delta.y)))
        defer { self.gesture = gesture }
        // A fingertip trembles: the click becomes a drag past the touch slop, not at the first motion.
        if !gesture.dragging && gesture.travelled <= touchSlop { return }
        gesture.dragging = true
        // ImGui's MouseDelta, in desktop pixels.
        if let view = navigator.drag(controller.navigatorView.value, Float(delta.x) / density, Float(delta.y) / density) {
            controller.turnFromNavigator(view, dragging: true, clickedBox: -1)
        }
        pressedBox = navigator.pressedBox
    }

    /// The finger [handle] took went up, or its touch was cancelled.
    func handleUp() {
        guard gesture != nil else { return }
        gesture = nil
        let clicked = navigator.release()
        pressedBox = -1
        if clicked >= 0 {
            controller.turnFromNavigator(controller.navigatorView.value, dragging: false, clickedBox: clicked)
            turns += 1
        }
    }
}

/// GLCanvas3D::_render_3d_navigator(): the cube in [square] of the view, turned
/// as the camera looks at the plate, with the plate's axes from its corner;
/// the turn a click started goes on frame by frame. ImGuizmo fills every face
/// with one flat colour; on a phone's small cube the faces are shaded by where
/// they turn, edged, and their names set small to fit them, so the cube reads
/// as one at a glance.
///
/// iOS: the view places it in a ZStack aligned at its top leading corner, as
/// Compose's Box places it; [square] is in points.
internal struct NavigatorCube: View {
    let controller: PlateViewController
    let input: NavigatorInput
    let square: CGRect
    let faceLabels: [String]

    @Environment(\.orcaTheme) private var theme
    /// controller.navigatorView.collectAsState(): nil until the first value comes.
    @State private var collectedView: [Float]?

    var body: some View {
        let view = collectedView ?? controller.navigatorView.value
        let navigator = input.navigator
        let colors = theme.colors
        let dark = colors.isDark
        let labelStyle = theme.typography.head10
        let axisStyle = theme.typography.head10
        let faceColor = dark ? faceDark : faceLight
        let edgeColor = dark ? edgeDark : edgeLight
        let textColor = dark ? textDark : textLight
        let highlight = colors.accent.opacity(Double(highlightAlpha))
        let pressedBox = input.pressedBox

        Canvas { context, size in
            let faceTexts = faceLabels.map { label in
                var text = context.resolve(Text(label.uppercased()).font(labelStyle).tracking(0.4))
                text.shading = .color(textColor)
                return text
            }
            let drawing = navigator.draw(view, Float(size.width), pressedBox)
            let hairline = edgeWidth
            for face in drawing.faces {
                let path = face.corners.toPath()
                // Lit from the camera's upper left, as the realistic view lights the plate (LIGHT_TOP_DIR).
                let n = face.viewNormal
                let lambert = max(n.x * light.x + n.y * light.y + n.z * light.z, 0)
                let shade = ambient + (1 - ambient) * lambert
                context.fill(
                    path,
                    with: .color(
                        Color(
                            .sRGB,
                            red: Double(faceColor.red * shade),
                            green: Double(faceColor.green * shade),
                            blue: Double(faceColor.blue * shade),
                            opacity: 1
                        )
                    )
                )
            }
            for panel in drawing.panels {
                if panel.pressed { context.fill(panel.corners.toPath(), with: .color(highlight)) }
            }
            for face in drawing.faces { context.stroke(face.corners.toPath(), with: .color(edgeColor), lineWidth: hairline) }
            // In a frontal view a face spans half the square and the text is drawn at its own size.
            let faceWidth = Float(size.width) * 0.5
            for label in drawing.labels {
                guard let text = faceTexts.getOrNull(label.face) else { continue }
                let textSize = text.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity))
                let halfWidth = Float(textSize.width) * 0.5
                let halfHeight = Float(textSize.height) * 0.5
                let scale = min(faceWidth * labelFill / Float(textSize.width), 1)
                // The text's vertices go where ViewManipulate() puts them, which an orthographic cube maps affinely.
                let origin = label.map(0, 0, halfWidth, halfHeight, scale)
                let unitX = label.map(1, 0, halfWidth, halfHeight, scale)
                let unitY = label.map(0, 1, halfWidth, halfHeight, scale)
                let matrix = CGAffineTransform(
                    a: CGFloat(unitX.x - origin.x),
                    b: CGFloat(unitX.y - origin.y),
                    c: CGFloat(unitY.x - origin.x),
                    d: CGFloat(unitY.y - origin.y),
                    tx: CGFloat(origin.x),
                    ty: CGFloat(origin.y)
                )
                var labelContext = context
                labelContext.concatenate(matrix)
                labelContext.draw(text, at: .zero, anchor: .topLeading)
            }
            for axis in drawing.axes {
                let color = axis.visible ? axisColors[axis.axis] : axisColors[axis.axis].opacity(Double(hiddenAxisAlpha))
                var line = Path()
                line.move(to: CGPoint(x: CGFloat(axis.start.x), y: CGFloat(axis.start.y)))
                line.addLine(to: CGPoint(x: CGFloat(axis.end.x), y: CGFloat(axis.end.y)))
                context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: axisThickness, lineCap: .round))
                var text = context.resolve(Text(axisLabels[axis.axis]).font(axisStyle))
                text.shading = .color(color)
                let textSize = text.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity))
                context.draw(
                    text,
                    at: CGPoint(x: CGFloat(axis.label.x) - textSize.width * 0.5, y: CGFloat(axis.label.y) - textSize.height * 0.5),
                    anchor: .topLeading
                )
            }
        }
        .frame(width: square.width, height: square.width)
        .offset(x: square.minX, y: square.minY)
        .task(id: ObjectIdentifier(controller)) {
            for await value in controller.navigatorView.values() { collectedView = value }
        }
        // LaunchedEffect(navigator, input.turns)
        .task(id: Turn(navigator: ObjectIdentifier(navigator), turns: input.turns)) {
            while navigator.turning {
                await NavigatorCube.awaitFrame()
                if Task.isCancelled { return }
                if let next = navigator.step(controller.navigatorView.value, cameraDistance) {
                    controller.turnFromNavigator(next, dragging: false, clickedBox: -1)
                }
            }
        }
    }

    /// The keys of the LaunchedEffect that turns the camera after a click.
    private struct Turn: Hashable {
        let navigator: ObjectIdentifier
        let turns: Int
    }

    /// withFrameNanos {}: until the display shows its next frame.
    private static func awaitFrame() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let tick = FrameTick(continuation)
            CADisplayLink(target: tick, selector: #selector(FrameTick.tick(_:))).add(to: .main, forMode: .common)
        }
    }

    /// A display link's target that resumes its continuation at the first frame and stops the link.
    @MainActor
    private final class FrameTick: NSObject {
        private var continuation: CheckedContinuation<Void, Never>?

        init(_ continuation: CheckedContinuation<Void, Never>) {
            self.continuation = continuation
        }

        @objc func tick(_ link: CADisplayLink) {
            link.invalidate()
            continuation?.resume()
            continuation = nil
        }
    }
}

extension [Vec2] {
    fileprivate func toPath() -> Path {
        var path = Path()
        path.move(to: CGPoint(x: CGFloat(self[0].x), y: CGFloat(self[0].y)))
        for corner in dropFirst() { path.addLine(to: CGPoint(x: CGFloat(corner.x), y: CGFloat(corner.y))) }
        path.closeSubpath()
        return path
    }
}

/// The navigator's side: ImGuizmo's 128 desktop pixels would crowd a phone's canvas.
public let navigatorSize: CGFloat = 104

/// camDistance of GLCanvas3D::_render_3d_navigator(), ViewManipulate()'s length.
private let cameraDistance: Float = 8

/// How much of a face's width its name may take.
private let labelFill: Float = 0.84

private let axisThickness: CGFloat = 1.5
private let edgeWidth: CGFloat = 1

/// AxisLabels: the navigator's X, Y and Z are the plate's Y, Z and X.
private let axisLabels = ["Y", "Z", "X"]

/// DIRECTION_X, DIRECTION_Y and DIRECTION_Z: ColorRGBA::Y(), Z() and X().
private let axisColors = [navigatorColor(100, 200, 24), navigatorColor(47, 136, 233), navigatorColor(255, 60, 91)]

/// An axis behind the cube is drawn at this part of its alpha.
private let hiddenAxisAlpha: Float = 0.35

/// LIGHT_TOP_DIR of the phong shader, in eye space, and the light every face gets.
private let light = Vec4(x: -0.4574957, y: 0.4574957, z: 0.7624929)
private let ambient: Float = 0.62

/// Compose's Color(0xFF5A5A62) and Color(0xFFF4F4F5), whose components the faces' shading scales.
private let faceDark = ColorRgba(red: Float(0x5A) / 255, green: Float(0x5A) / 255, blue: Float(0x62) / 255)
private let faceLight = ColorRgba(red: Float(0xF4) / 255, green: Float(0xF4) / 255, blue: Float(0xF5) / 255)
private let edgeDark = navigatorColor(0x66FF_FFFF)
private let edgeLight = navigatorColor(0x4000_0000)
private let textDark = navigatorColor(0xFFEF_EFF0)
private let textLight = navigatorColor(0xFF32_3A3D)

/// The box under the finger, in the app's accent.
private let highlightAlpha: Float = 0.55

/// Compose's Color(0xAARRGGBB).
private func navigatorColor(_ argb: UInt32) -> Color {
    Color(
        .sRGB,
        red: Double((argb >> 16) & 0xFF) / 255,
        green: Double((argb >> 8) & 0xFF) / 255,
        blue: Double(argb & 0xFF) / 255,
        opacity: Double(argb >> 24) / 255
    )
}

/// Compose's Color(red, green, blue) of 0–255 components.
private func navigatorColor(_ red: Int, _ green: Int, _ blue: Int) -> Color {
    Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255, opacity: 1)
}

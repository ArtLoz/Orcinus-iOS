// Port of :core:ui color/ColorSampler.kt of the Android version.

import CoreDesignSystem
import CoreGraphics
import SwiftUI
#if os(iOS)
import UIKit
#endif

// ColorSampler of OrcaSlicer 2.5's ColorPickerDialog.cpp for iOS. The
// desktop samples the whole screen (a GDI snapshot under a topmost overlay on
// Windows); iOS lets an app read only its own windows, so the snapshot is
// the app's window under the picker: the window's own view, with the plate's
// GL canvas in it, and the sheets the picker was opened from.
//
// iOS: the picker's sheet stays where it is, with what it holds, and the
// overlay covers it as a full-screen cover without an animation, where the
// Android version closes the sheet's window for the time and opens it again:
// UIKit draws the views under the sheet without the sheet.

/// The window ColorSampler reads: the one the view it was given is in.
@MainActor
internal final class ColorSamplerHost {
    /// can_sample_screen(): a Mac, which the package also builds for, has no
    /// window of UIKit's to read; the page hides the eyedropper there.
    static var canSample: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }

    #if os(iOS)
    /// A view of the picker's sheet.
    fileprivate weak var view: UIView?
    #endif

    /// Overlay::take_snapshot(): the pixels of what the window shows under the
    /// picker, black where nothing is (pixel() past the screen edge); nil when
    /// the window cannot be read.
    func capture() -> ScreenSnapshot? {
        #if os(iOS)
        guard let view, let window = view.window, let root = window.rootViewController, !window.bounds.isEmpty else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = window.traitCollection.displayScale
        format.opaque = true
        format.preferredRange = .standard
        let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { context in
            UIColor.black.setFill()
            context.fill(window.bounds)
            // The window's own view, then each sheet over it with the dimming behind it, as
            // they are on the screen, up to the picker's. drawHierarchy() reads what the
            // screen shows of a view, a GL layer's frame too.
            root.view.drawHierarchy(in: root.view.bounds, afterScreenUpdates: false)
            var controller = root
            while let presented = controller.presentedViewController,
                  let container = presented.presentationController?.containerView,
                  !view.isDescendant(of: container) {
                container.drawHierarchy(in: container.convert(container.bounds, to: window), afterScreenUpdates: false)
                controller = presented
            }
        }
        return picture.cgImage.flatMap { ScreenSnapshot($0, scale: format.scale) }
        #else
        return nil
        #endif
    }
}

/// A frozen picture of the app's window, `scale` pixels a point.
internal final class ScreenSnapshot {
    let image: CGImage
    let scale: CGFloat
    /// The pixels in sRGB, four bytes each: red, green, blue and one unused.
    private let pixels: [UInt8]

    /// nil when there is no memory for the pixels.
    init?(_ image: CGImage, scale: CGFloat) {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: bytes.baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width * 4,
                      space: space,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                  )
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        if !drawn { return nil }
        self.image = image
        self.scale = scale
        self.pixels = pixels
    }

    /// Overlay::pixel(): the colour at the window's pixel `x`, `y`; black past the edge.
    func pixel(_ x: Int, _ y: Int) -> SampledColor {
        guard x >= 0, x < image.width, y >= 0, y < image.height else { return SampledColor(red: 0, green: 0, blue: 0) }
        let at = (y * image.width + x) * 4
        return SampledColor(red: Int(pixels[at]), green: Int(pixels[at + 1]), blue: Int(pixels[at + 2]))
    }
}

/// A pixel of a ScreenSnapshot, opaque, in 0–255 components.
internal struct SampledColor: Hashable {
    let red: Int
    let green: Int
    let blue: Int

    var color: Color { Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255, opacity: 1) }

    /// "#%02X%02X%02X"
    var hex: String {
        "#" + [red, green, blue].map { byte in
            let text = String(byte, radix: 16, uppercase: true)
            return text.count < 2 ? "0" + text : text
        }.joined()
    }
}

extension View {
    /// The ColorSampler of the sheet this view is in: `sampler` reads the
    /// window under it, and ColorSamplerOverlay covers it while `snapshot` is
    /// set, which the caller sets and lets go without an animation.
    @ViewBuilder
    internal func colorSampler(
        _ sampler: ColorSamplerHost,
        snapshot: ScreenSnapshot?,
        onPick: @escaping (_ red: Int, _ green: Int, _ blue: Int) -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        #if os(iOS)
        background { SamplerAnchor(sampler: sampler).accessibilityHidden(true) }
            .fullScreenCover(isPresented: Binding(get: { snapshot != nil }, set: { if !$0, snapshot != nil { onCancel() } })) {
                if let snapshot { ColorSamplerOverlay(snapshot: snapshot, onPick: onPick, onCancel: onCancel) }
            }
        #else
        self
        #endif
    }
}

#if os(iOS)
/// A view of the picker's sheet, by which ColorSamplerHost finds the window and the sheet.
private struct SamplerAnchor: UIViewRepresentable {
    let sampler: ColorSamplerHost

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        sampler.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        sampler.view = view
    }
}

/// ColorSampler::Overlay: the snapshot over the whole screen, frozen, with a
/// loupe (Overlay::update_loupe()) of the pixels round the one under the finger,
/// and that pixel's colour. Lifting the finger picks it, opaque (WM_LBUTTONUP,
/// finish(true)). iOS has no Back, which cancels on Android: a button at the
/// top does, away while a finger is down, and so do Escape (finish(false)) and
/// VoiceOver's escape. One of `onPick` and `onCancel` runs, once.
private struct ColorSamplerOverlay: View {
    let snapshot: ScreenSnapshot
    let onPick: (_ red: Int, _ green: Int, _ blue: Int) -> Void
    let onCancel: () -> Void
    /// m_finished
    @State private var finished = false
    /// The finger (m_target) in the window, none before the first touch.
    @State private var finger: CGPoint?
    @Environment(\.orcaCatalog) private var catalog

    private func finish(_ picked: SampledColor?) {
        if finished { return }
        finished = true
        if let picked { onPick(picked.red, picked.green, picked.blue) } else { onCancel() }
    }

    private func pixel(_ finger: CGPoint) -> (x: Int, y: Int) {
        (Int((finger.x * snapshot.scale).rounded(.down)), Int((finger.y * snapshot.scale).rounded(.down)))
    }

    var body: some View {
        GeometryReader { geometry in
            // The overlay's own place in the window.
            let origin = geometry.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                Color.black
                Image(decorative: snapshot.image, scale: snapshot.scale)
                    .interpolation(.none)
                    .offset(x: -origin.x, y: -origin.y)
                if let finger {
                    marks(finger, CGPoint(x: finger.x - origin.x, y: finger.y - origin.y), width: geometry.size.width)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .clipped()
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { finger = $0.location }
                .onEnded { value in
                    let at = pixel(value.location)
                    finish(snapshot.pixel(at.x, at.y))
                }
        )
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel(catalog.translate("Pick color from screen"))
        .accessibilityDirectTouch()
        .accessibilityAction(.escape) { finish(nil) }
        .overlay(alignment: .topTrailing) {
            OrcaIconButton(.cross, contentDescription: catalog.translate("Cancel"), onClick: { finish(nil) })
                .keyboardShortcut(.cancelAction)
                .modifier(OverlayChip())
                .padding(8)
                .opacity(finger == nil ? 1 : 0)
        }
        .statusBarHidden()
        .defersSystemGestures(on: .all)
    }

    /// The loupe and the colour chip beside the finger, at `at` in the overlay.
    @ViewBuilder
    private func marks(_ finger: CGPoint, _ at: CGPoint, width: CGFloat) -> some View {
        let target = pixel(finger)
        // Above the finger, so that it does not cover the loupe; below it near the top edge.
        let above = at.y - loupeGap - loupeSize - chipSpace - chipHeight >= 0
        let left = min(max(at.x - loupeSize / 2, 0), max(0, width - loupeSize))
        let top = above ? at.y - loupeGap - loupeSize : at.y + loupeGap
        Loupe(snapshot: snapshot, x: target.x, y: target.y)
            .frame(width: loupeSize, height: loupeSize)
            .offset(x: left, y: top)
        ColorChip(color: snapshot.pixel(target.x, target.y))
            .frame(height: chipHeight)
            .fixedSize()
            .offset(x: left, y: above ? top - chipSpace - chipHeight : top + loupeSize + chipSpace)
    }
}

/// Overlay::update_loupe(): loupeCells × loupeCells pixels round the target,
/// magnified, with a black outer line, a white inner line, and the same two
/// lines inside the target cell, which sits in the middle.
private struct Loupe: View {
    let snapshot: ScreenSnapshot
    let x: Int
    let y: Int
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Canvas { context, size in
            let side = size.width
            // first(): the first pixel of a cell.
            let first = { (index: Int) in (CGFloat(index) * side * displayScale / CGFloat(loupeCells)).rounded(.down) / displayScale }
            let middle = loupeCells / 2
            let cell = { (row: Int, column: Int) in
                CGRect(x: first(column), y: first(row), width: first(column + 1) - first(column), height: first(row + 1) - first(row))
            }
            for row in 0..<loupeCells {
                for column in 0..<loupeCells {
                    context.fill(Path(cell(row, column)), with: .color(snapshot.pixel(x + column - middle, y + row - middle).color))
                }
            }
            frame(context, cell(middle, middle))
            frame(context, CGRect(x: 0, y: 0, width: side, height: side))
        }
    }

    /// Ring 0 black and ring 1 white inside `area`.
    private func frame(_ context: GraphicsContext, _ area: CGRect) {
        context.stroke(Path(area.insetBy(dx: 0.5, dy: 0.5)), with: .color(.black), lineWidth: 1)
        context.stroke(Path(area.insetBy(dx: 1.5, dy: 1.5)), with: .color(.white), lineWidth: 1)
    }
}

/// The colour under the finger and its hex, beside the loupe.
private struct ColorChip: View {
    let color: SampledColor
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .circular)
                .fill(color.color)
                .strokeBorder(theme.colors.border, lineWidth: 1)
                .frame(width: chipHeight - 8, height: chipHeight - 8)
            Text(color.hex)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body13)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .modifier(OverlayChip())
    }
}

/// What stands over the picture: the window's colour with a border.
private struct OverlayChip: ViewModifier {
    @Environment(\.orcaTheme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .circular)
        content
            .background(theme.colors.window, in: shape)
            .overlay(shape.strokeBorder(theme.colors.border, lineWidth: 1))
    }
}

/// LOUPE_CELLS: screen pixels per side; odd, so one sits in the middle.
private let loupeCells = 9

/// LOUPE_SIZE, 64 at 96 DPI on the desktop; larger for a finger.
private let loupeSize: CGFloat = 120

/// How far the loupe stands from the finger.
private let loupeGap: CGFloat = 40

// The colour chip beside the loupe, and the space between them.
private let chipHeight: CGFloat = 28
private let chipSpace: CGFloat = 6
#endif

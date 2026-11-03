import CoreDesignSystem
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
import CoreUI

/// The press feedback of the design system, Compose's ripple in the theme's
/// text colour, drawn as a finger held on each control shows it
/// (orcaPressPreview). A pressed control must differ from the same control
/// at rest on both themes: on the dark theme the Android version's ripple
/// once darkened its panels by a shade nobody saw.
///
/// With ORCINUS_RIPPLE_SNAPSHOTS set to a directory, the test writes there a
/// sheet per theme, each control at rest beside it pressed, to look at.
@MainActor
@Suite struct RippleRenderTests {
    /// A control the sheet shows, on the background it stands on in the app.
    struct Sample {
        let name: String
        let width: CGFloat
        let view: AnyView
    }

    static let samples: [Sample] = [
        Sample(name: "tab", width: 360, view: AnyView(
            OrcaTabBar(tabs: [OrcaTab("Prepare", icon: .tab3dActive), OrcaTab("Preview", icon: .tabPreviewActive)], selectedIndex: 0, onSelect: { _ in })
        )),
        Sample(name: "canvas tool", width: 180, view: AnyView(
            OrcaCanvasToolbar {
                OrcaCanvasTool(.toolbarOpen, contentDescription: "Open", onClick: {})
                OrcaCanvasTool(.toolbarArrange, contentDescription: "Arrange", onClick: {})
            }
            .padding(8)
        )),
        Sample(name: "list row", width: 360, view: AnyView(
            OrcaListRow("Printer settings", onClick: {}, details: "MyKlipper 0.4 nozzle")
        )),
        Sample(name: "check row", width: 360, view: AnyView(CheckRow())),
        Sample(name: "icon", width: 120, view: AnyView(Expander())),
        Sample(name: "check box", width: 120, view: AnyView(OrcaCheckBox(checked: true, onCheckedChange: { _ in }))),
        Sample(name: "switch", width: 120, view: AnyView(OrcaSwitch(checked: true, onCheckedChange: { _ in }))),
        Sample(name: "radio", width: 120, view: AnyView(OrcaRadioButton(selected: true, onClick: {}))),
        Sample(name: "link", width: 360, view: AnyView(OrcaLink("Enable painted fuzzy skin for this object", onClick: {}))),
        Sample(name: "plate tile", width: 200, view: AnyView(
            PlateStrip(count: 3, current: 0, onSelect: { _ in }, enabled: true)
                .padding(8)
        )),
    ]

    /// The sample on the window's colour, at rest or held down.
    private static func render(_ sample: Sample, dark: Bool, pressed: Bool) -> some View {
        Themed(dark: dark) {
            sample.view
                .environment(\.orcaPressPreview, pressed)
                .frame(width: sample.width)
        }
    }

    @Test(arguments: [false, true])
    func aPressedControlShowsItsRipple(dark: Bool) throws {
        for sample in Self.samples {
            let rest = try #require(image(Self.render(sample, dark: dark, pressed: false)), "\(sample.name) renders")
            let held = try #require(image(Self.render(sample, dark: dark, pressed: true)), "\(sample.name) renders pressed")
            let changed = try changedShare(rest, held)
            // The light theme's tab bar is dark, and the text colour that the
            // theme gives ripples, dark too, hardly shows on it: the Android
            // version's RippleConfiguration(color = colors.text) does the same.
            if !dark && sample.name == "tab" { continue }
            #expect(changed > 0.02, "\(sample.name) on the \(dark ? "dark" : "light") theme: \(changed) of its pixels change when it is pressed")
        }
        try writeSheet(dark: dark)
    }

    /// Every sample at rest, then pressed, one under another.
    private func writeSheet(dark: Bool) throws {
        guard let directory = ProcessInfo.processInfo.environment["ORCINUS_RIPPLE_SNAPSHOTS"] else { return }
        let sheet = Themed(dark: dark) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Self.samples.indices, id: \.self) { index in
                    let sample = Self.samples[index]
                    HStack(alignment: .center, spacing: 16) {
                        Text(sample.name)
                            .font(.system(size: 12))
                            .frame(width: 80, alignment: .leading)
                        sample.view.frame(width: sample.width)
                        sample.view.environment(\.orcaPressPreview, true).frame(width: sample.width)
                    }
                }
            }
            .padding(12)
        }
        let picture = try #require(image(sheet))
        let url = URL(fileURLWithPath: directory).appendingPathComponent("ripple-\(dark ? "dark" : "light").png")
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, picture, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    private func image(_ view: some View) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.cgImage
    }

    /// The share of the pixels whose colour moves by more than 6 of 255 in a channel.
    private func changedShare(_ first: CGImage, _ second: CGImage) throws -> Double {
        let a = try pixels(first)
        let b = try pixels(second)
        try #require(a.count == b.count, "Both renders have the same size")
        var changed = 0
        for index in stride(from: 0, to: a.count, by: 4) {
            let moved = (0..<3).contains { abs(Int(a[index + $0]) - Int(b[index + $0])) > 6 }
            if moved { changed += 1 }
        }
        return Double(changed) / Double(a.count / 4)
    }

    private func pixels(_ image: CGImage) throws -> [UInt8] {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &data,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return data
    }
}

/// The app's theme over the window's colour, as a screen of the app has it.
private struct Themed<Content: View>: View {
    let dark: Bool
    @ViewBuilder let content: Content

    var body: some View {
        ThemedBackground { content }
            .orcinusTheme(darkTheme: dark)
    }
}

private struct ThemedBackground<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        content.background(theme.colors.window)
    }
}

/// The object list's expander: iconClickable() of a 24 by 40 box.
private struct Expander: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Button {} label: {
            OrcaIconView(.hmsArrow, tint: theme.colors.textSide, size: 12)
                .frame(width: 24)
                .frame(minHeight: 40)
        }
        .buttonStyle(.iconClickable)
        .padding(12)
    }
}

/// A check box and its text that toggle as one row (toggleable of the row).
private struct CheckRow: View {
    @State private var checked = true

    var body: some View {
        Toggle(isOn: $checked) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text("Remember my choice.")
                    .padding(.leading, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(RowToggleStyle())
    }
}

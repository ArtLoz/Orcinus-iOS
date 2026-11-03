// Port of :core:ui settings/BedShapeSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import Foundation
import SwiftUI

/// What BedShapeDialog reads and writes besides the shape: its files and its drawing.
public final class BedShapeFileActions: @unchecked Sendable {
    /// BedShapePanel::load_stl(): the shape of the STL document, or Orca's message.
    public let loadShape: @MainActor (ExternalDocumentReference) async -> BedShapeOutcome
    /// load_texture() (true) and load_model(): the document kept for the preset, or Orca's message.
    public let keep: @MainActor (ExternalDocumentReference, Bool) async -> BedFileOutcome
    /// Bed_2D::repaint()'s grid over the shape.
    public let preview: @MainActor ([Point2]) async -> BedPreview
    /// Whether a texture or model file is still there.
    public let exists: (String) -> Bool

    public init(
        loadShape: @escaping @MainActor (ExternalDocumentReference) async -> BedShapeOutcome,
        keep: @escaping @MainActor (ExternalDocumentReference, Bool) async -> BedFileOutcome,
        preview: @escaping @MainActor ([Point2]) async -> BedPreview,
        exists: @escaping (String) -> Bool
    ) {
        self.loadShape = loadShape
        self.keep = keep
        self.preview = preview
        self.exists = exists
    }

    public static let none = BedShapeFileActions(
        loadShape: { _ in .failure(BedShapeOutcome.Failure(message: "")) },
        keep: { _, _ in .failure(BedFileOutcome.Failure(message: "")) },
        preview: { _ in BedPreview() },
        exists: { _ in true }
    )
}

/// BedShapeDialog (BedShapePanel): the "Shape" with its pages — the size and
/// origin of a rectangle, the diameter of a circle, or a custom shape loaded
/// from an STL file — the "Texture" and the "Model" of the bed, each with its
/// file's name ("None" without one, red when the file is missing), "Load..."
/// and "Remove", and the drawing of the shape (Bed_2D) with its grid, axes and
/// origin. OK writes the shape, texture and model.
///
/// A sheet, shown while `isPresented`, with Cancel and OK in its bar; a swipe
/// down is Cancel. "Load..." opens iOS's document picker; an error is iOS's
/// alert over the sheet.
public struct BedShapeSheet: ViewModifier {
    let isPresented: Bool
    let load: @MainActor () async -> BedShapeOutcome
    let files: BedShapeFileActions
    let onApply: (BedShape) -> Void
    let onDismiss: () -> Void

    public init(
        isPresented: Bool,
        load: @escaping @MainActor () async -> BedShapeOutcome,
        files: BedShapeFileActions,
        onApply: @escaping (BedShape) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.isPresented = isPresented
        self.load = load
        self.files = files
        self.onApply = onApply
        self.onDismiss = onDismiss
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(isPresented: isPresented, onDismissRequest: onDismiss) {
            BedShapeContent(load: load, files: files, onApply: onApply, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// BedShapeSheet while `isPresented`.
    public func bedShapeSheet(
        isPresented: Bool,
        load: @escaping @MainActor () async -> BedShapeOutcome,
        files: BedShapeFileActions,
        onApply: @escaping (BedShape) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(BedShapeSheet(isPresented: isPresented, load: load, files: files, onApply: onApply, onDismiss: onDismiss))
    }
}

/// The document a picker of the sheet is open for.
private enum BedFile {
    case shape
    case texture
    case model
}

private struct BedShapeContent: View {
    let load: @MainActor () async -> BedShapeOutcome
    let files: BedShapeFileActions
    let onApply: (BedShape) -> Void
    let onDismiss: () -> Void
    @State private var shape: BedShape?
    @State private var problem: String?
    @State private var error: String?
    @State private var kind = BedShapeKind.rectangle
    @State private var sizeX = ""
    @State private var sizeY = ""
    @State private var originX = ""
    @State private var originY = ""
    @State private var diameter = ""
    // m_loaded_shape, m_custom_texture and m_custom_model ("" for NONE).
    @State private var loadedShape: [Point2] = []
    @State private var texture = ""
    @State private var model = ""
    // update_shape(): the shape of the page, or the last one while its fields give none.
    @State private var drawn: [Point2] = []
    @State private var preview = BedPreview()
    @State private var picking = false
    @State private var picked = BedFile.shape
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let points = shapeOf(kind, sizeX, sizeY, originX, originY, diameter, loadedShape)
        let current = shape
        let apply = {
            if let current {
                var applied = current
                applied.kind = kind
                applied.sizeX = sizeX.toDoubleOrNull() ?? 0.0
                applied.sizeY = sizeY.toDoubleOrNull() ?? 0.0
                applied.originX = originX.toDoubleOrNull() ?? 0.0
                applied.originY = originY.toDoubleOrNull() ?? 0.0
                applied.diameter = diameter.toDoubleOrNull() ?? 0.0
                applied.texture = texture
                applied.model = model
                applied.points = loadedShape
                onApply(applied)
            } else {
                onDismiss()
            }
        }
        DialogSheet(
            catalog.translate("Bed Shape"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: current != nil, action: apply)
        ) {
            if let problem {
                Text(problem)
                    .foregroundStyle(colors.error)
                    .font(theme.typography.body13)
            }
            if current == nil && problem == nil {
                ProgressView()
                    .tint(colors.accent)
            } else {
                // The right pane of the desktop dialog, Bed_2D.
                BedPreviewCanvas(shape: drawn, preview: preview)
                // BedShapePanel::build_panel(): "Shape" with its three pages.
                Text(catalog.translate("Shape"))
                    .foregroundStyle(colors.textLabel)
                    .font(theme.typography.body13)
                    .padding(.top, 8)
                OrcaSegmentedSwitch(
                    [catalog.translate("Rectangular"), catalog.translate("Circular"), catalog.translate("Custom")],
                    selectedIndex: kind.ordinal,
                    onSelect: { kind = BedShapeKind.allCases[$0] }
                )
                .padding(.vertical, 8)
                switch kind {
                case .rectangle:
                    BedShapeRow(label: catalog.translate("Size"), first: sizeX, second: sizeY, onFirst: { sizeX = $0 }, onSecond: { sizeY = $0 })
                    BedShapeRow(label: catalog.translate("Origin"), first: originX, second: originY, onFirst: { originX = $0 }, onSecond: { originY = $0 })
                case .circle:
                    BedShapeRow(label: catalog.translate("Diameter"), first: diameter, second: nil, onFirst: { diameter = $0 }, onSecond: { _ in })
                case .custom:
                    OrcaButton(
                        catalog.translate("Load shape from STL..."),
                        onClick: { pick(.shape) },
                        style: .regular
                    )
                    .orcaButtonFillsWidth()
                    .padding(.vertical, 4)
                }
                // init_texture_panel() and init_model_panel()
                BedFilePanel(title: catalog.translate("Texture"), path: texture, exists: files.exists, onLoad: { pick(.texture) }, onRemove: { texture = "" })
                BedFilePanel(title: catalog.translate("Model"), path: model, exists: files.exists, onLoad: { pick(.model) }, onRemove: { model = "" })
            }
        }
        .task {
            switch await load() {
            case .success(let outcome):
                shape = outcome.shape
                kind = outcome.shape.kind
                sizeX = number(outcome.shape.sizeX)
                sizeY = number(outcome.shape.sizeY)
                originX = number(outcome.shape.originX)
                originY = number(outcome.shape.originY)
                diameter = number(outcome.shape.diameter > 0.0 ? outcome.shape.diameter : defaultDiameter)
                // set_shape(): a custom shape's points are the loaded shape.
                if outcome.shape.kind == .custom { loadedShape = outcome.shape.points }
                texture = outcome.shape.texture
                model = outcome.shape.model
            case .failure(let outcome):
                problem = outcome.message
            }
        }
        .onChange(of: points, initial: true) {
            if let points, points != drawn { drawn = points }
        }
        .task(id: drawn) {
            let shown = drawn.count >= 3 ? await files.preview(drawn) : BedPreview()
            if Task.isCancelled { return }
            preview = shown
        }
        .documentPicker(isPresented: $picking) { document in
            switch picked {
            case .shape:
                Task { @MainActor in
                    switch await files.loadShape(document) {
                    case .success(let loaded): loadedShape = loaded.shape.points
                    case .failure(let loaded): error = loaded.message
                    }
                }
            case .texture:
                texture = ""
                Task { @MainActor in
                    switch await files.keep(document, true) {
                    case .kept(let kept): texture = kept.path
                    case .failure(let kept): error = kept.message
                    // BedShapeDialog takes a file of any size.
                    case .tooLarge: break
                    }
                }
            case .model:
                model = ""
                Task { @MainActor in
                    switch await files.keep(document, false) {
                    case .kept(let kept): model = kept.path
                    case .failure(let kept): error = kept.message
                    // BedShapeDialog takes a file of any size.
                    case .tooLarge: break
                    }
                }
            }
        }
        // show_error()
        .dialogAlert(catalog.translate("Error"), value: error) { _ in
            Button(catalog.translate("OK")) { error = nil }
        } message: { message in
            Text(catalog.translate(message))
        }
    }

    /// The launcher of the picker for `file`.
    private func pick(_ file: BedFile) {
        picked = file
        picking = true
    }
}

/// A texture or model of the bed: its file's name, red and "Not found:" when it is missing, "Load..." and "Remove".
private struct BedFilePanel: View {
    let title: String
    let path: String
    let exists: (String) -> Bool
    let onLoad: () -> Void
    let onRemove: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let missing = !path.isEmpty && !exists(path)
        Text(title)
            .foregroundStyle(colors.textLabel)
            .font(theme.typography.body13)
            .padding(.top, 12)
        Text(path.isEmpty ? catalog.translate(noneFile) : (missing ? catalog.translate("Not found:") + " " : "") + path.substringAfterLast("/"))
            .foregroundStyle(missing ? missingColor : colors.text)
            .font(theme.typography.body14)
            .lineLimit(2)
            .padding(.vertical, 4)
        HStack(alignment: .top, spacing: 8) {
            OrcaButton(catalog.translate("Load..."), onClick: onLoad, style: .regular)
            OrcaButton(catalog.translate("Remove"), onClick: onRemove, style: .regular, enabled: !path.isEmpty)
        }
        .orcaButtonFillsWidth()
    }
}

/// Bed_2D::repaint(): the shape filled in the bed's colour, its grid and
/// contour, the X and Y axes and the origin with "(0,0)", fitted with a
/// border, and "1x1 Grid: %d mm" under it.
private struct BedPreviewCanvas: View {
    let shape: [Point2]
    let preview: BedPreview
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.self) private var environment

    var body: some View {
        let window = theme.colors.window.resolve(in: environment)
        let dark = luminance(window) < 0.5
        let gridLabel = catalog.translate("1x1 Grid: %d mm").replacingOccurrences(of: "%d", with: String(preview.step))
        let labelColor = theme.colors.text
        Canvas { context, size in
            if shape.count < 3 { return }
            let border: CGFloat = 10
            let cw = size.width - 2 * border
            let ch = size.height - 2 * border
            // The shape's box with the origin in it.
            let minX = min(shape.map(\.x).min()!, 0.0)
            let maxX = max(shape.map(\.x).max()!, 0.0)
            let minY = min(shape.map(\.y).min()!, 0.0)
            let maxY = max(shape.map(\.y).max()!, 0.0)
            let factor = min(Double(cw) / (maxX - minX), Double(ch) / (maxY - minY))
            let shiftX = Double(cw) / 2 - (minX + maxX) / 2 * factor
            let shiftY = Double(ch) / 2 - (minY + maxY) / 2 * factor
            func pixels(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: CGFloat(x * factor + shiftX) + border, y: ch - CGFloat(y * factor + shiftY) + border)
            }

            let bedBase = dark ? bedColorDark : bedColor
            let bedFill = Color(.sRGB, red: bedBase.red * 0.8, green: bedBase.green * 0.8, blue: bedBase.blue * 0.8, opacity: 1)
            let boldBase = dark ? gridColorDark : gridColor
            let bold = Color(.sRGB, red: boldBase.red, green: boldBase.green, blue: boldBase.blue, opacity: 1)
            let thin = Color(.sRGB, red: boldBase.red * 0.85, green: boldBase.green * 0.85, blue: boldBase.blue * 0.85, opacity: 1)
            var contour = Path()
            for (index, point) in shape.enumerated() {
                let at = pixels(point.x, point.y)
                if index == 0 { contour.move(to: at) } else { contour.addLine(to: at) }
            }
            contour.closeSubpath()
            context.fill(contour, with: .color(bedFill))
            drawLines(context, preview.thin, thin, pixels)
            drawLines(context, preview.bold, bold, pixels)
            context.stroke(contour, with: .color(bold), lineWidth: 1)
            // The axes, five em long, and the origin.
            let origin = pixels(0.0, 0.0)
            let axis: CGFloat = 50
            var xAxis = Path()
            xAxis.move(to: origin)
            xAxis.addLine(to: CGPoint(x: origin.x + axis, y: origin.y))
            context.stroke(xAxis, with: .color(axisX), lineWidth: 2)
            var yAxis = Path()
            yAxis.move(to: origin)
            yAxis.addLine(to: CGPoint(x: origin.x, y: origin.y - axis))
            context.stroke(yAxis, with: .color(axisY), lineWidth: 2)
            context.fill(Path(ellipseIn: CGRect(x: origin.x - 3, y: origin.y - 3, width: 6, height: 6)), with: .color(axisZ))
            let originLabel = context.resolve(Text(verbatim: "(0,0)").font(.system(size: 10)).foregroundStyle(Color.white))
            let originSize = originLabel.measure(in: size)
            let labelTopLeft = CGPoint(x: origin.x + 2, y: origin.y - originSize.height - 2)
            context.fill(Path(CGRect(origin: labelTopLeft, size: originSize)), with: .color(bedFill))
            context.draw(originLabel, at: labelTopLeft, anchor: .topLeading)
            if preview.step > 0 {
                let corner = pixels(min(0.0, minX), min(0.0, minY))
                let label = context.resolve(Text(gridLabel).font(.system(size: 10)).foregroundStyle(labelColor))
                context.draw(label, at: CGPoint(x: corner.x, y: corner.y + 5), anchor: .topLeading)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 240)
    }
}

private func drawLines(_ context: GraphicsContext, _ lines: [[Point2]], _ color: Color, _ pixels: (Double, Double) -> CGPoint) {
    for line in lines {
        // zipWithNext
        for (a, b) in zip(line, line.dropFirst()) {
            var path = Path()
            path.move(to: pixels(a.x, a.y))
            path.addLine(to: pixels(b.x, b.y))
            context.stroke(path, with: .color(color), lineWidth: 1)
        }
    }
}

/// Compose's Color.luminance(): the relative luminance of the linear components.
private func luminance(_ color: Color.Resolved) -> Float {
    let luminance = 0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
    return min(max(luminance, 0), 1)
}

/// BedShapePanel::update_shape(): the points of the page's fields; nil while they give none.
private func shapeOf(
    _ kind: BedShapeKind,
    _ sizeX: String,
    _ sizeY: String,
    _ originX: String,
    _ originY: String,
    _ diameter: String,
    _ loaded: [Point2]
) -> [Point2]? {
    switch kind {
    case .rectangle:
        let x = sizeX.toDoubleOrNull()
        let y = sizeY.toDoubleOrNull()
        let dx = originX.toDoubleOrNull()
        let dy = originY.toDoubleOrNull()
        guard let x, let y, let dx, let dy, x != 0.0, y != 0.0 else { return nil }
        return [Point2(x: -dx, y: -dy), Point2(x: x - dx, y: -dy), Point2(x: x - dx, y: y - dy), Point2(x: -dx, y: y - dy)]
    case .circle:
        guard let d = diameter.toDoubleOrNull(), d != 0.0 else { return nil }
        // Don't change this value without adjusting BuildVolume constructor detecting circle diameter!
        return (1...circleEdges).map { i in
            let angle = Double(i) * 2 * Double.pi / Double(circleEdges)
            return Point2(x: d / 2 * cos(angle), y: d / 2 * sin(angle))
        }
    case .custom:
        return loaded
    }
}

/// One line of the bed shape dialog: a label and one or two millimetre fields.
private struct BedShapeRow: View {
    let label: String
    let first: String
    let second: String?
    let onFirst: (String) -> Void
    let onSecond: (String) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                .frame(maxWidth: .infinity, alignment: .leading)
            OrcaTextField(first, onValueChange: onFirst, unit: second == nil ? catalog.translate("mm") : "x")
                .millimetres()
                .frame(width: 96)
            if let second {
                OrcaTextField(second, onValueChange: onSecond, unit: catalog.translate("mm"))
                    .millimetres()
                    .frame(width: 96)
                    .padding(.leading, 6)
            }
        }
        .padding(.vertical, 4)
    }
}

extension View {
    /// KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Next):
    /// iOS's keyboard of numbers and punctuation, as its decimal pad has no
    /// return key, which goes to the next field.
    fileprivate func millimetres() -> some View {
        #if os(iOS)
        orcaNumberKeyboard(.numbersAndPunctuation)
            .submitLabel(.next)
        #else
        self
        #endif
    }
}

/// A length as the desktop dialog writes it: without a trailing ".0".
///
/// Kotlin's Double.toString() writes a value below 0.001 or from 10⁷ up in
/// its exponent form ("1.0E-4"), Swift's description in its decimal form.
private func number(_ value: Double) -> String {
    // value == value.toLong().toDouble()
    if value.isFinite && value.magnitude < 9.2e18 && value == value.rounded(.towardZero) { return String(Int64(value)) }
    return "\(value)"
}

/// The 200 mm BedShape::append_option_line() starts a circular plate with.
private let defaultDiameter = 200.0

/// BedShapePanel::update_shape()'s edges of a circle.
private let circleEdges = 72

/// BedShapePanel::NONE
private let noneFile = "None"

/// The colour of a missing file's name.
private let missingColor = Color(.sRGB, red: Double(0xE1) / 255, green: Double(0x47) / 255, blue: Double(0x47) / 255, opacity: 1)

/// Compose's Color(red, green, blue) of 0–1 components, which the drawing darkens.
private struct Rgb {
    let red: Double
    let green: Double
    let blue: Double
}

/// Bed3D::DEFAULT_MODEL_COLOR and DEFAULT_MODEL_COLOR_DARK.
private let bedColor = Rgb(red: 0.3255, green: 0.337, blue: 0.337)
private let bedColorDark = Rgb(red: 0.255, green: 0.255, blue: 0.283)

/// PartPlate::LINE_TOP_SEL_COLOR and LINE_TOP_SEL_DARK_COLOR.
private let gridColor = Rgb(red: 0.5294, green: 0.5451, blue: 0.5333)
private let gridColorDark = Rgb(red: 0.298, green: 0.298, blue: 0.3333)

/// ColorRGB::X(), Y() and Z().
private let axisX = Color(.sRGB, red: 255 / 255.0, green: 60 / 255.0, blue: 91 / 255.0, opacity: 1)
private let axisY = Color(.sRGB, red: 100 / 255.0, green: 200 / 255.0, blue: 24 / 255.0, opacity: 1)
private let axisZ = Color(.sRGB, red: 47 / 255.0, green: 136 / 255.0, blue: 233 / 255.0, opacity: 1)

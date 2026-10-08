// Port of :core:ui plate/ObjColorDialog.kt of the Android version.

import CoreDesignSystem
import CoreGraphics
import CoreModel
import Foundation
import SwiftUI

/// What ObjColorDialog's controls do, through ObjColorPrompt.
public final class ObjColorActions: @unchecked Sendable {
    public let setClusterNumber: (Int) -> Void
    /// The view the thumbnail is drawn from.
    public let setView: (CameraView) -> Void
    public let select: (_ cluster: Int, _ index: Int) -> Void
    public let append: () -> Void
    public let colorMatch: () -> Void
    public let reset: () -> Void
    /// OK (true) or Cancel (false).
    public let answer: (Bool) -> Void

    public init(
        setClusterNumber: @escaping (Int) -> Void,
        setView: @escaping (CameraView) -> Void,
        select: @escaping (_ cluster: Int, _ index: Int) -> Void,
        append: @escaping () -> Void,
        colorMatch: @escaping () -> Void,
        reset: @escaping () -> Void,
        answer: @escaping (Bool) -> Void
    ) {
        self.setClusterNumber = setClusterNumber
        self.setView = setView
        self.select = select
        self.append = append
        self.colorMatch = colorMatch
        self.reset = reset
        self.answer = answer
    }
}

/// ObjColorDialog ("OBJ file import color"): the number of colours the file's
/// are clustered into, between 1 and the recommended one; the plate's
/// filaments; for each colour the filament that prints it ("Matching"), one
/// to choose from the filaments and the colours "Append" added; and the quick
/// settings Append, Color match and Reset. OK waits until every colour has a
/// filament. A file whose MTL file lacks a material, or with faces without a
/// colour, shows only its error, with OK alone. Below the number of colours,
/// the thumbnail of the object in the chosen filaments, from the view chosen
/// beside it.
///
/// A sheet, shown while `dialog` is set, with Cancel and OK in its bar and
/// "Wiki Guide" under the settings; as the Android dialog takes no tap outside
/// it, a swipe does not close it. The combo boxes open iOS's menus.
public struct ObjColorDialog: ViewModifier {
    let dialog: ObjColorDialogState?
    let actions: ObjColorActions

    public init(dialog: ObjColorDialogState?, actions: ObjColorActions) {
        self.dialog = dialog
        self.actions = actions
    }

    public func body(content: Content) -> some View {
        content.dialogSheet(value: dialog, onDismissRequest: { actions.answer(false) }) { dialog in
            ObjColorContent(dialog: dialog, actions: actions)
        }
    }
}

extension View {
    /// ObjColorDialog while `dialog` is set.
    public func objColorDialog(dialog: ObjColorDialogState?, actions: ObjColorActions) -> some View {
        modifier(ObjColorDialog(dialog: dialog, actions: actions))
    }
}

private struct ObjColorContent: View {
    let dialog: ObjColorDialogState
    let actions: ObjColorActions
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let panel = dialog.panel
        DialogSheet(
            catalog.translate("OBJ file import color"),
            dismiss: panel == nil ? nil : DialogButton(catalog.translate("Cancel")) { actions.answer(false) },
            confirm: DialogButton(
                catalog.translate("OK"),
                enabled: panel == nil || (panel!.isOk && !dialog.clustering)
            ) { actions.answer(true) }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if let panel {
                    PanelPage(dialog: dialog, panel: panel, enabled: !dialog.clustering, actions: actions)
                    OrcaLink(catalog.translate("Wiki Guide")) {
                        if let url = URL(string: wikiGuide) { openURL(url) }
                    }
                } else {
                    ErrorPage(dialog: dialog)
                }
            }
        }
        .interactiveDismissDisabled()
    }
}

private struct ErrorPage: View {
    let dialog: ObjColorDialogState
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let title = if !dialog.question.lostMaterialName.isEmpty {
            catalog.translate("MTL file exist error, could not find the material:") + " " + dialog.question.lostMaterialName + "."
        } else {
            catalog.translate("Some faces don't have color defined.")
        }
        Text(title)
            .font(theme.typography.head12)
        Text(catalog.translate("Please check OBJ or MTL file."))
            .font(theme.typography.head12)
    }
}

private struct PanelPage: View {
    let dialog: ObjColorDialogState
    let panel: ObjColorPanel
    let enabled: Bool
    let actions: ObjColorActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Text(catalog.translate("Specify number of colors:"))
            .font(theme.typography.head14)
        HStack(alignment: .center, spacing: 15) {
            OrcaSpinInput(
                panel.clusterNumber,
                onValueChange: actions.setClusterNumber,
                range: 1...max(1, panel.recommended),
                decreaseDescription: catalog.translate("Specify number of colors:"),
                increaseDescription: catalog.translate("Specify number of colors:"),
                enabled: enabled
            )
            .frame(width: 140)
            Text("(" + String(panel.recommended) + " " + catalog.translate("Recommended ") + ")")
                .font(theme.typography.body13)
                .foregroundStyle(colors.textSide)
        }
        Thumbnail(image: dialog.preview)
            .frame(maxWidth: .infinity, alignment: .center)
        ViewChoice(view: dialog.view, enabled: enabled, onView: actions.setView)
            .frame(maxWidth: .infinity, alignment: .trailing)
        Text(catalog.translate("Current filament colors"))
            .font(theme.typography.head14)
        FlowRow(horizontalSpacing: 7, verticalSpacing: 5) {
            ForEach(panel.colours.indices, id: \.self) { index in
                OrcaFilamentSlot(index + 1, color: swatch(panel.colours[index]))
            }
        }
        Text(catalog.translate("Matching"))
            .font(theme.typography.head14)
        FlowRow(horizontalSpacing: 16, verticalSpacing: 8) {
            ForEach(panel.clusterColours.indices, id: \.self) { cluster in
                ClusterRow(panel: panel, cluster: cluster, colour: panel.clusterColours[cluster], enabled: enabled) { index in
                    actions.select(cluster, index)
                }
            }
        }
        Text(catalog.translate("Quick set"))
            .font(theme.typography.head12)
        FlowRow(horizontalSpacing: 10, verticalSpacing: 8) {
            OrcaButton(catalog.translate("Append"), onClick: actions.append, style: .regular, enabled: enabled)
            OrcaButton(catalog.translate("Color match"), onClick: actions.colorMatch, style: .regular, enabled: enabled)
            OrcaButton(catalog.translate("Reset"), onClick: actions.reset, style: .regular, enabled: enabled)
        }
        if panel.note {
            Text(catalog.translate("Note") + ": " + catalog.translate("The color has been selected, you can choose OK \n to continue or manually adjust it."))
                .font(theme.typography.body13)
                .foregroundStyle(colors.textSide)
        }
    }
}

/// m_image_button: the thumbnail, the bottom row of its pixels first; empty until it is drawn.
private struct Thumbnail: View {
    let image: ThumbnailImage?
    @State private var bitmap: CGImage?

    var body: some View {
        ZStack {
            if let bitmap {
                Image(decorative: bitmap, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(width: thumbnailSize, height: thumbnailSize)
            }
        }
        .frame(width: thumbnailSize, height: thumbnailSize)
        // produceState(null, image): the last picture stays until the next is read.
        .task(id: image) {
            guard let image else {
                bitmap = nil
                return
            }
            let pixels = await Task.detached { readRgba(image) }.value
            if Task.isCancelled { return }
            bitmap = pixels.flatMap { cgImage($0, image.size) }
        }
    }
}

/// The file's RGBA pixels with the top row first; nil for a file that is not there or too short.
private func readRgba(_ image: ThumbnailImage) -> Data? {
    let width = image.size.width
    let height = image.size.height
    guard let bytes = try? Data(contentsOf: URL(fileURLWithPath: image.path.value)), bytes.count >= width * height * 4 else { return nil }
    var pixels = Data(count: width * height * 4)
    bytes.withUnsafeBytes { source in
        pixels.withUnsafeMutableBytes { target in
            let rowBytes = width * 4
            for row in 0..<height {
                let from = (height - 1 - row) * rowBytes
                target.baseAddress!.advanced(by: row * rowBytes)
                    .copyMemory(from: source.baseAddress!.advanced(by: from), byteCount: rowBytes)
            }
        }
    }
    return pixels
}

/// Bitmap.createBitmap() of the pixels: straight RGBA, as Android's ARGB_8888 takes the colours.
private func cgImage(_ pixels: Data, _ size: ThumbnailSize) -> CGImage? {
    guard let provider = CGDataProvider(data: pixels as CFData) else { return nil }
    return CGImage(
        width: size.width,
        height: size.height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: size.width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
        provider: provider,
        decode: nil,
        shouldInterpolate: true,
        intent: .defaultIntent
    )
}

/// The "view" combo box: the views get_all_camera_view_type() lists.
private struct ViewChoice: View {
    let view: CameraView
    let enabled: Bool
    let onView: (CameraView) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(catalog.translate("view"))
                .font(theme.typography.body14)
            OrcaComboField(
                catalog.translate(objPreviewViews.first { $0.first == view }?.second ?? "isometric"),
                enabled: enabled,
                menu: {
                    for (choice, name) in objPreviewViews {
                        OrcaMenuItem(catalog.translate(name), onClick: { onView(choice) })
                    }
                }
            )
            .frame(width: 130)
        }
    }
}

/// A colour of the file, an arrow, and the combo box of the filament that prints it.
private struct ClusterRow: View {
    let panel: ObjColorPanel
    let cluster: Int
    let colour: String
    let enabled: Bool
    let onSelect: (Int) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let selection = panel.selections.getOrNull(cluster) ?? 0
        HStack(alignment: .center, spacing: 10) {
            ColourSwatch(colour: colour)
            Text("—> ")
                .font(theme.typography.head12)
            OrcaComboField(
                "",
                enabled: enabled,
                menu: {
                    for index in 0...panel.items.count {
                        OrcaMenuItem("", onClick: { onSelect(index) }, leading: itemSwatch(panel, index))
                    }
                },
                leading: { ItemSwatch(panel: panel, index: selection) }
            )
            .frame(width: 76)
        }
    }
}

/// get_extruder_color_icon() of a combo box's item: the undefined colour is numbered -1.
private struct ItemSwatch: View {
    let panel: ObjColorPanel
    let index: Int

    var body: some View {
        OrcaFilamentSlot(index == 0 ? -1 : index, color: swatch(panel.itemColor(index)))
    }
}

/// ItemSwatch as iOS's menu draws it beside an item.
private func itemSwatch(_ panel: ObjColorPanel, _ index: Int) -> OrcaMenuLeading {
    .filamentSlot(index == 0 ? -1 : index, swatch(panel.itemColor(index)))
}

/// A colour of the file, which the dialog draws without a number.
private struct ColourSwatch: View {
    let colour: String

    var body: some View {
        swatch(colour)
            .frame(width: 22, height: 22)
    }
}

private func swatch(_ colour: String) -> Color {
    parseFilamentColor(colour).map { Color(.sRGB, red: Double($0.red), green: Double($0.green), blue: Double($0.blue), opacity: Double($0.alpha)) } ?? Color.clear
}

private let wikiGuide = "https://www.orcaslicer.com/wiki/import_export#obj"

/// IMAGE_SIZE_WIDTH
private let thumbnailSize: CGFloat = 240

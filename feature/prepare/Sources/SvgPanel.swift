// Port of :feature:prepare SvgPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import RenderScene
import SwiftUI
import UIKit

/// What the SVG tool's window does (GLGizmoSVG).
final class SvgActions: @unchecked Sendable {
    /// "SVG" of the menus: over the copy [copy] where [hit] says, or as an object at [bedPoint], once a file is picked.
    let choose: (_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?) -> Void
    /// The object list's "Add part" > "SVG", which the canvas places, or its plate menu's as an object at [Point2].
    let chooseRequested: (EmbossRequest.Add, SurfaceHit?, Point2?) -> Void
    /// choose_svg_file(): the picker of SVG files.
    let pickFile: () -> Void
    /// "Change file": the picker, for the open SVG.
    let changeFile: () -> Void
    /// "Edit SVG" of the menus.
    let edit: (ObjectPartId) -> Void
    let close: () -> Void
    let setDepth: (Double) -> Void
    let setUseSurface: (Bool) -> Void
    /// The size, in millimetres: a width, or a height with the ratio unlocked.
    let setSize: (_ width: Double?, _ height: Double?) -> Void
    let resetSize: () -> Void
    let setKeepRatio: (Bool) -> Void
    /// From surface let go, in millimetres; null for none.
    let move: (Double?) -> Void
    /// Rotation let go, in degrees clockwise.
    let rotate: (Double) -> Void
    let setKeepUp: (Bool) -> Void
    let mirror: (CoreModel.Axis) -> Void
    let faceCamera: (CameraEye?) -> Void
    let setType: (VolumeType) -> Void
    /// The file menu: reload, forget the path, bake, and the picker of "Save as".
    let reload: () -> Void
    let forgetPath: () -> Void
    let bake: () -> Void
    let saveAs: () -> Void
    /// The SVG where a finger left it on its object (SurfaceDrag).
    let drag: (Transform3) -> Void
    /// The SVG let go on its rotation ring, turned by the angle (radians) about its own Z axis.
    let turn: (Double) -> Void

    init(
        choose: @escaping (_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?) -> Void,
        chooseRequested: @escaping (EmbossRequest.Add, SurfaceHit?, Point2?) -> Void,
        pickFile: @escaping () -> Void,
        changeFile: @escaping () -> Void,
        edit: @escaping (ObjectPartId) -> Void,
        close: @escaping () -> Void,
        setDepth: @escaping (Double) -> Void,
        setUseSurface: @escaping (Bool) -> Void,
        setSize: @escaping (_ width: Double?, _ height: Double?) -> Void,
        resetSize: @escaping () -> Void,
        setKeepRatio: @escaping (Bool) -> Void,
        move: @escaping (Double?) -> Void,
        rotate: @escaping (Double) -> Void,
        setKeepUp: @escaping (Bool) -> Void,
        mirror: @escaping (CoreModel.Axis) -> Void,
        faceCamera: @escaping (CameraEye?) -> Void,
        setType: @escaping (VolumeType) -> Void,
        reload: @escaping () -> Void,
        forgetPath: @escaping () -> Void,
        bake: @escaping () -> Void,
        saveAs: @escaping () -> Void,
        drag: @escaping (Transform3) -> Void,
        turn: @escaping (Double) -> Void
    ) {
        self.choose = choose
        self.chooseRequested = chooseRequested
        self.pickFile = pickFile
        self.changeFile = changeFile
        self.edit = edit
        self.close = close
        self.setDepth = setDepth
        self.setUseSurface = setUseSurface
        self.setSize = setSize
        self.resetSize = resetSize
        self.setKeepRatio = setKeepRatio
        self.move = move
        self.rotate = rotate
        self.setKeepUp = setKeepUp
        self.mirror = mirror
        self.faceCamera = faceCamera
        self.setType = setType
        self.reload = reload
        self.forgetPath = forgetPath
        self.bake = bake
        self.saveAs = saveAs
        self.drag = drag
        self.turn = turn
    }

    static let none = SvgActions(
        choose: { _, _, _, _ in }, chooseRequested: { _, _, _ in }, pickFile: {}, changeFile: {}, edit: { _ in }, close: {},
        setDepth: { _ in }, setUseSurface: { _ in }, setSize: { _, _ in }, resetSize: {}, setKeepRatio: { _ in }, move: { _ in },
        rotate: { _ in }, setKeepUp: { _ in }, mirror: { _ in }, faceCamera: { _ in }, setType: { _ in }, reload: {}, forgetPath: {},
        bake: {}, saveAs: {}, drag: { _ in }, turn: { _ in }
    )
}

/// GLGizmoSVG::draw_window(): the picture of the SVG, its file with the warnings
/// about its shapes and the file menu, its depth and size, the surface, the
/// distance from it, the rotation, the mirrors, facing the camera, and the
/// operation of an SVG that is not its object's only part. The desktop app
/// moves an SVG as a slider moves; here a slider's value applies once the
/// finger lets go.
///
/// The file menu is iOS's menu of the arrow; the warnings show in an alert,
/// without the warning sign the Android dialog has above them.
struct SvgPanel: View {
    private let mode: SvgMode
    private let actions: SvgActions
    private let imperial: Bool
    private let eye: () -> CameraEye?
    private let modifiersOffered: Bool
    @State private var warningsShown = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    init(mode: SvgMode, actions: SvgActions, imperial: Bool, eye: @escaping () -> CameraEye?, modifiersOffered: Bool = true) {
        self.mode = mode
        self.actions = actions
        self.imperial = imperial
        self.eye = eye
        self.modifiersOffered = modifiersOffered
    }

    var body: some View {
        let described = mode.described
        let enabled = described != nil && !mode.busy
        PaintingPanelFrame(title: catalog.translate("SVG"), done: catalog.translate("Done"), onDone: actions.close) {
            if let preview = mode.preview {
                SvgPicture(preview: preview, version: mode.previewVersion)
            }
            SvgFileRow(mode: mode, enabled: enabled, actions: actions, onWarnings: { warningsShown = true })
            // draw_depth(): the depth in the world, in inches with "use_inches".
            let depthScale = described?.scaleDepth ?? 1.0
            TextRow(label: catalog.translate("Depth")) {
                LengthField(millimetres: mode.depth * depthScale, imperial: imperial, enabled: enabled) { value in actions.setDepth(value / depthScale) }
            }
            size(described, enabled)
            // draw_use_surface(): an SVG that is its object has no surface, but one that uses it can stop.
            TextCheck(
                text: catalog.translate("Use surface"),
                checked: mode.useSurface,
                enabled: enabled && (mode.useSurface || !mode.onlyPart),
                onChange: { use in actions.setUseSurface(use) }
            )
            placement(enabled)
            // draw_mirroring()
            TextRow(label: catalog.translate("Mirror")) {
                OrcaIconButton(.reflectionX, contentDescription: catalog.translate("Mirror vertically"), onClick: { actions.mirror(.x) }, enabled: enabled, tint: nil)
                OrcaIconButton(.reflectionY, contentDescription: catalog.translate("Mirror horizontally"), onClick: { actions.mirror(.y) }, enabled: enabled, tint: nil)
            }
            // draw_face_the_camera()
            OrcaButton(catalog.translate("Face the camera"), onClick: { actions.faceCamera(eye()) }, style: .regular, size: .compact, enabled: enabled)
                .padding(.top, 8)
            if !mode.onlyPart {
                EmbossOperation(type: described?.type, enabled: enabled, modifiersOffered: modifiersOffered, onType: actions.setType)
            }
        }
        .modifier(SvgWarningsDialog(warnings: warningsShown ? mode.preview?.warnings ?? [] : nil, onDismiss: { warningsShown = false }))
    }

    /// draw_size(): the width with the ratio locked, or the width and the height.
    private func size(_ described: EmbossVolume?, _ enabled: Bool) -> some View {
        let colors = theme.colors
        let unit = imperial ? mmToIn : 1.0
        let width = described?.width ?? 0.0
        let height = described?.height ?? 0.0
        return HStack(alignment: .center, spacing: 0) {
            Group {
                if mode.keepRatio {
                    CommittedSlider(
                        label: catalog.translate("Size"),
                        value: Float(width * unit),
                        range: imperial ? uiSizeIn : uiSizeMm,
                        text: { shown in
                            let ratio = width > 0.0 ? Double(shown) / (width * unit) : 1.0
                            return localeFixed(Double(shown), 2, locale) + " x " + localeFixed(height * unit * ratio, 2, locale) + " " + (imperial ? "in" : "mm")
                        },
                        revert: nil,
                        hasRevert: false,
                        enabled: enabled,
                        onCommit: { value in if let value { actions.setSize(Double(value) / unit, nil) } },
                        modified: mode.scaled
                    )
                } else {
                    TextRow(label: catalog.translate("Size"), labelColor: mode.scaled ? colors.labelModified : colors.onCanvasPanel) {
                        LengthField(millimetres: width, imperial: imperial, enabled: enabled) { value in actions.setSize(value, nil) }
                        LengthField(millimetres: height, imperial: imperial, enabled: enabled) { value in actions.setSize(nil, value) }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            // Lock on ratio m_keep_ratio
            OrcaIconButton(
                mode.keepRatio ? .lockClosed : .lockOpen,
                contentDescription: catalog.translate("Lock/unlock the aspect ratio of the SVG."),
                onClick: { actions.setKeepRatio(!mode.keepRatio) },
                tint: nil
            )
            if mode.scaled {
                OrcaIconButton(.undo, contentDescription: catalog.translate("Reset scale"), onClick: actions.resetSize, enabled: enabled)
            }
        }
    }

    /// draw_distance() and draw_rotation().
    @ViewBuilder
    private func placement(_ enabled: Bool) -> some View {
        let unit = imperial ? mmToIn : 1.0
        let maxDistance = Float(2 * mode.depth * unit)
        CommittedSlider(
            label: catalog.translate("From surface"),
            value: mode.distance.map { Float($0 * unit) },
            range: -maxDistance...maxDistance,
            text: { imperial ? localeFixed(Double($0), 3, locale) + " in" : localeFixed(Double($0), 2, locale) + " mm" },
            revert: nil,
            hasRevert: mode.distance != nil,
            enabled: enabled && !mode.useSurface && !mode.onlyPart,
            onCommit: { value in actions.move(value.map { Double($0) / unit }) },
            modified: mode.distance != nil
        )
        // draw_rotation(): clockwise degrees from the counterclockwise angle.
        HStack(alignment: .center, spacing: 0) {
            CommittedSlider(
                label: catalog.translate("Rotation"),
                value: Float(-(mode.angle ?? 0.0) * (180 / Double.pi)),
                range: -180...180,
                text: { localeFixed(Double($0), 2, locale) + " °" },
                revert: 0,
                hasRevert: mode.angle != nil,
                enabled: enabled,
                onCommit: { value in actions.rotate(Double(value ?? 0)) },
                modified: mode.angle != nil
            )
            .frame(maxWidth: .infinity)
            // Keep up - lock button icon
            if !mode.onlyPart {
                OrcaIconButton(
                    mode.keepUp ? .lockClosed : .lockOpen,
                    contentDescription: catalog.translate("Lock/unlock rotation angle when dragging above the surface."),
                    onClick: { actions.setKeepUp(!mode.keepUp) },
                    tint: nil
                )
            }
        }
    }
}

/// draw_preview(): the picture of the SVG's shape, centred.
///
/// The picture as large as its pixels at the screen's scale, as Compose's
/// Image of a bitmap stands, within the window's width and the picture's height.
private struct SvgPicture: View {
    let preview: SvgPreview
    let version: Int
    @State private var picture: UIImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack {
            if let picture {
                let width = picture.size.width * picture.scale / displayScale
                let height = picture.size.height * picture.scale / displayScale
                Image(uiImage: picture)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: width, maxHeight: min(height, pictureHeight))
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        }
        // produceState(null, preview.picture, version): the picture read last until the next one is.
        .task(id: Pair(preview.picture, version)) {
            let path = preview.picture.value
            picture = await Task.detached { UIImage(contentsOfFile: path) }.value
        }
    }
}

/// draw_filename(): the warnings' sign, the file's name with ".svg" in grey,
/// its reload while it has a path, and the file menu.
private struct SvgFileRow: View {
    let mode: SvgMode
    let enabled: Bool
    let actions: SvgActions
    let onWarnings: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let preview = mode.preview
        let hasPath = !(preview?.svgPath.isEmpty ?? true)
        // TRN - Preview of filename after clear local filepath.
        let name = mode.described.map(\.svgName).flatMap { $0.isEmpty ? nil : $0 } ?? catalog.translate("Unknown filename")
        HStack(alignment: .center, spacing: 0) {
            if !(preview?.warnings.isEmpty ?? true) {
                OrcaIconButton(.objWarning, contentDescription: catalog.translate("Warning"), onClick: onWarnings, tint: nil)
            }
            Text(name)
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body13)
                .orcaFirstLine()
            Text(".svg")
                .foregroundStyle(colors.textDimmed)
                .font(theme.typography.body13)
                // Modifier.weight(1f): what the row leaves, as Compose measures a weighted child last.
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            // Re-Load button
            if hasPath {
                OrcaIconButton(.refresh, contentDescription: catalog.translate("Reload SVG file from disk."), onClick: actions.reload, enabled: enabled, tint: nil)
            }
            // The arrow's menu, as OrcaIconButton draws the arrow.
            Menu {
                OrcaMenuContent {
                    OrcaMenuItem(catalog.translate("Change file") + "...", onClick: actions.changeFile)
                    OrcaMenuItem(catalog.translate("Forget the file path"), onClick: actions.forgetPath, enabled: hasPath)
                    // TRN: An menu option to convert the SVG into an unmodifiable model part.
                    OrcaMenuItem(catalog.translate("Bake"), onClick: actions.bake)
                    OrcaMenuItem(catalog.translate("Save as") + "...", onClick: actions.saveAs)
                }
            } label: {
                OrcaIconView(.dropDown, tint: enabled ? colors.textSide : colors.textDisabledOnBox, size: theme.dimensions.icon)
                    .frame(width: 26, height: 26)
                    .orcaMinimumTouchTarget()
            }
            .menuStyle(.button)
            .buttonStyle(.orcaPlain)
            .disabled(!enabled)
            .accessibilityLabel(catalog.translate("File"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The warnings' tooltip of draw_filename(), as a box a finger opens.
///
/// iOS's alert, shown while `warnings` is set: its lines under each other and OK.
private struct SvgWarningsDialog: ViewModifier {
    let warnings: [SvgWarning]?
    let onDismiss: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.dialogAlert("", value: warnings) { _ in
            Button(catalog.translate("OK"), action: onDismiss)
        } message: { warnings in
            Text(lines(warnings).joined(separator: "\n"))
        }
    }

    private func lines(_ warnings: [SvgWarning]) -> [String] {
        warnings.map { warning in
            if warning.unsupported.isEmpty {
                catalog.format(warning.text)
            } else {
                catalog.format(
                    OrcaText(
                        msgid: warning.text.msgid,
                        args: warning.text.args + [warning.unsupported.map { catalog.format($0) }.joined(separator: ", ")],
                        context: warning.text.context
                    )
                )
            }
        }
    }
}

/// limits.ui_size and ui_size_in of GLGizmoSVG.cpp: the size slider's range.
private let uiSizeMm: ClosedRange<Float> = 5...100
private let uiSizeIn: ClosedRange<Float> = 0.1...4

/// The picture's height on the window, which its width follows.
private let pictureHeight: CGFloat = 140

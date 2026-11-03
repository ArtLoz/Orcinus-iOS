// Port of :feature:prepare TextPanel.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreText
import CoreUI
import Foundation
import RenderScene
import SwiftUI

/// What the text tool's window does (GLGizmoEmboss).
final class TextActions: @unchecked Sendable {
    /// The toolbar's Text: the tool opens on the selected text, or adds one
    /// where the canvas says ([hit] on the selected copy, [bedPoint] on the
    /// plate without one), named [defaultText].
    let toggle: (_ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) -> Void
    /// "Text" of the menus: over the copy [copy] where [hit] says, or as an object at [bedPoint].
    let add: (_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) -> Void
    /// The object list's "Add part" > "Text", which the canvas places, or its plate menu's as an object at [Point2].
    let addRequested: (EmbossRequest.Add, SurfaceHit?, Point2?, String) -> Void
    /// "Edit text" of the menus.
    let edit: (ObjectPartId) -> Void
    let close: () -> Void
    let setText: (String) -> Void
    let setStyle: ((TextStyle) -> TextStyle) -> Void
    let setFont: (TextFontFamily) -> Void
    let toggleItalic: () -> Void
    let toggleBold: () -> Void
    /// The style list: the stored style at the index.
    let selectStyle: (Int) -> Void
    let reset: () -> Void
    let setAdvanced: (Bool) -> Void
    let setType: (VolumeType) -> Void
    /// The style list's buttons: save, save as a new style, rename, and delete with its answer.
    let saveStyle: () -> Void
    let addStyle: (String) -> Void
    let renameStyle: (String) -> Void
    let askDeleteStyle: () -> Void
    let deleteStyle: (Bool) -> Void
    /// A style dragged over its neighbour.
    let swapStyles: (Int, Int) -> Void
    let dismissNotice: () -> Void
    /// The From surface slider let go, in millimetres; null for none.
    let moveText: (Double?) -> Void
    /// The Rotation slider let go, in degrees clockwise.
    let rotateText: (Double) -> Void
    /// The lock beside Rotation.
    let setKeepUp: (Bool) -> Void
    /// "Set text to face camera", with the camera of the canvas.
    let faceCamera: (CameraEye?) -> Void
    /// "Collection": a face of a font file of several.
    let setCollection: (Int) -> Void
    /// The text where a finger left it on its object (SurfaceDrag).
    let drag: (Transform3) -> Void
    /// The text let go on its rotation ring, turned by the angle (radians) about its own Z axis.
    let turn: (Double) -> Void
    /// A double tap on the volume (its mesh) of the copy at an index: a text or an SVG opens its tool.
    let openByDoubleTap: (_ index: Int, _ key: String) -> Void

    init(
        toggle: @escaping (_ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) -> Void,
        add: @escaping (_ copy: Int?, _ type: VolumeType, _ hit: SurfaceHit?, _ bedPoint: Point2?, _ defaultText: String) -> Void,
        addRequested: @escaping (EmbossRequest.Add, SurfaceHit?, Point2?, String) -> Void,
        edit: @escaping (ObjectPartId) -> Void,
        close: @escaping () -> Void,
        setText: @escaping (String) -> Void,
        setStyle: @escaping ((TextStyle) -> TextStyle) -> Void,
        setFont: @escaping (TextFontFamily) -> Void,
        toggleItalic: @escaping () -> Void,
        toggleBold: @escaping () -> Void,
        selectStyle: @escaping (Int) -> Void,
        reset: @escaping () -> Void,
        setAdvanced: @escaping (Bool) -> Void,
        setType: @escaping (VolumeType) -> Void,
        saveStyle: @escaping () -> Void,
        addStyle: @escaping (String) -> Void,
        renameStyle: @escaping (String) -> Void,
        askDeleteStyle: @escaping () -> Void,
        deleteStyle: @escaping (Bool) -> Void,
        swapStyles: @escaping (Int, Int) -> Void,
        dismissNotice: @escaping () -> Void,
        moveText: @escaping (Double?) -> Void,
        rotateText: @escaping (Double) -> Void,
        setKeepUp: @escaping (Bool) -> Void,
        faceCamera: @escaping (CameraEye?) -> Void,
        setCollection: @escaping (Int) -> Void,
        drag: @escaping (Transform3) -> Void,
        turn: @escaping (Double) -> Void,
        openByDoubleTap: @escaping (_ index: Int, _ key: String) -> Void = { _, _ in }
    ) {
        self.toggle = toggle
        self.add = add
        self.addRequested = addRequested
        self.edit = edit
        self.close = close
        self.setText = setText
        self.setStyle = setStyle
        self.setFont = setFont
        self.toggleItalic = toggleItalic
        self.toggleBold = toggleBold
        self.selectStyle = selectStyle
        self.reset = reset
        self.setAdvanced = setAdvanced
        self.setType = setType
        self.saveStyle = saveStyle
        self.addStyle = addStyle
        self.renameStyle = renameStyle
        self.askDeleteStyle = askDeleteStyle
        self.deleteStyle = deleteStyle
        self.swapStyles = swapStyles
        self.dismissNotice = dismissNotice
        self.moveText = moveText
        self.rotateText = rotateText
        self.setKeepUp = setKeepUp
        self.faceCamera = faceCamera
        self.setCollection = setCollection
        self.drag = drag
        self.turn = turn
        self.openByDoubleTap = openByDoubleTap
    }

    static let none = TextActions(
        toggle: { _, _, _ in }, add: { _, _, _, _, _ in }, addRequested: { _, _, _, _ in }, edit: { _ in }, close: {},
        setText: { _ in }, setStyle: { _ in }, setFont: { _ in }, toggleItalic: {}, toggleBold: {}, selectStyle: { _ in },
        reset: {}, setAdvanced: { _ in }, setType: { _ in }, saveStyle: {}, addStyle: { _ in }, renameStyle: { _ in },
        askDeleteStyle: {}, deleteStyle: { _ in }, swapStyles: { _, _ in }, dismissNotice: {},
        moveText: { _ in }, rotateText: { _ in }, setKeepUp: { _ in }, faceCamera: { _ in }, setCollection: { _ in },
        drag: { _ in }, turn: { _ in }
    )
}

/// GLGizmoEmboss::draw_window(): the text, its style and font with italic and
/// bold, its height and depth, the advanced options, the operation of a text
/// that is not its object's only part, Reset and Done. The desktop window
/// edits a style's every value with a slider and a field; a phone keeps the
/// sliders, with the values beside them, and the fields for the sizes. While
/// the font is one the phone has not, only another font can be chosen.
///
/// The font and style lists are sheets at half the screen or all of it on a
/// phone, and drop down from their combo boxes on a larger window
/// (OrcaPickerSheet); the names of a style ask in a sheet, as an alert takes
/// no warning under its field. A style the list chose over a modified one asks
/// its question once the list went away, as iOS presents one thing at a time.
struct TextPanel: View {
    private let mode: TextMode
    private let families: [TextFontFamily]
    private let actions: TextActions
    private let imperial: Bool
    private let eye: () -> CameraEye?
    private let modifiersOffered: Bool
    @State private var choosingFont = false
    @State private var choosingStyle = false
    // The combo boxes the lists of fonts and styles drop down from on a large window.
    @State private var fontAnchor = rememberOrcaPickerAnchor()
    @State private var styleAnchor = rememberOrcaPickerAnchor()
    @State private var naming: StyleNaming?
    // draw_style_list()'s question before a modified style is left.
    @State private var leavingFor: Int?
    /// The style the list chose over a modified one, until the list went away.
    @State private var chosenStyle: Int?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        mode: TextMode,
        families: [TextFontFamily],
        actions: TextActions,
        imperial: Bool,
        eye: @escaping () -> CameraEye?,
        modifiersOffered: Bool = true
    ) {
        self.mode = mode
        self.families = families
        self.actions = actions
        self.imperial = imperial
        self.eye = eye
        self.modifiersOffered = modifiersOffered
    }

    var body: some View {
        let style = mode.style
        let stored = mode.storedStyle
        let face = families.flatMap(\.faces).first { $0.path == style.fontPath && $0.index == (style.collectionNumber ?? 0) }
        let family = families.first { $0.faces.contains { face in face.path == style.fontPath } }
        let editable = !mode.unknownFont
        // m_scale_height and m_scale_depth: how large the text stands in the world.
        let heightScale = mode.described?.scaleHeight ?? 1.0
        let depthScale = mode.described?.scaleDepth ?? 1.0
        PaintingPanelFrame(title: catalog.translate("Emboss"), done: catalog.translate("Done"), onDone: actions.close) {
            textInput(face, heightScale, editable)
            styleList(editable)
            fontLine(face, family, stored, editable)
            sizes(stored, heightScale, depthScale, editable)
            advancedToggle(editable)
            if mode.advanced && editable {
                // ff.font_file->infos: the faces of the font's file.
                let collection = families.reduce(0) { sum, item in sum + item.faces.count { $0.path == style.fontPath } }
                Advanced(
                    mode: mode,
                    ascent: face?.ascent ?? defaultAscent,
                    stored: stored,
                    actions: actions,
                    imperial: imperial,
                    collection: collection,
                    eye: eye
                )
            }
            // draw_model_type(): not for a text that is its object.
            if !mode.onlyPart {
                EmbossOperation(type: mode.described?.type, enabled: editable && !mode.busy, modifiersOffered: modifiersOffered, onType: actions.setType)
            }
            // Reset: every option of the first style but the text and the operation.
            OrcaButton(catalog.translate("Reset"), onClick: actions.reset, style: .regular, size: .compact, enabled: editable && mode.resettable)
                .padding(.top, 8)
        }
        .fontSheet(
            isPresented: choosingFont,
            families: families,
            current: family,
            sample: mode.text,
            anchor: fontAnchor,
            onDismiss: { choosingFont = false },
            onChoose: { chosen in
                choosingFont = false
                actions.setFont(chosen)
            }
        )
        .styleSheet(
            isPresented: choosingStyle,
            mode: mode,
            sample: mode.text,
            anchor: styleAnchor,
            onDismiss: { choosingStyle = false },
            onSwap: actions.swapStyles,
            onChoose: { index in
                choosingStyle = false
                // Check whether user wants lose actual style modification
                if mode.styleModified { chosenStyle = index } else { actions.selectStyle(index) }
            },
            // iOS: the list went away, and the question of the style it chose shows.
            onGone: {
                if let index = chosenStyle {
                    chosenStyle = nil
                    leavingFor = index
                }
            }
        )
        .modifier(StyleDialogs(mode: mode, naming: naming, leavingFor: leavingFor, onNamed: { naming = nil }, onLeft: { leavingFor = nil }, actions: actions))
    }

    /// draw_text_input(): the text in its font, at the size the style gives it
    /// (get_imgui_font_size()) within the input's limits, and its warning.
    @ViewBuilder
    private func textInput(_ face: FontFace?, _ heightScale: Double, _ editable: Bool) -> some View {
        let style = mode.style
        let inputFont = face.flatMap { inputFontOf($0.path, $0.index) }
        let inputSize = inputFont.map { $0.lineHeightPerEm * abs(style.sizeInMm) / pointMm * heightScale }
        TextInput(
            text: mode.text,
            onChange: actions.setText,
            enabled: editable,
            font: face.flatMap { typefaceOf($0.path, $0.index) },
            size: min(max(inputSize ?? minInputFontSize, minInputFontSize), maxInputFontSize)
        )
        if let warning = inputWarning(mode, known: face != nil, font: inputFont, size: inputSize, catalog: catalog) {
            Warning(text: warning)
        }
    }

    /// draw_style_list(): the label in OrcaSlicer's colour while the style is a temporary one.
    @ViewBuilder
    private func styleList(_ editable: Bool) -> some View {
        let colors = theme.colors
        TextRow(label: catalog.translate("Style"), labelColor: mode.styleIndex == nil ? colors.accent : colors.onCanvasPanel) {
            OrcaComboField(
                // add_text_modify(): the mark of a modified preset.
                mode.style.name.ifEmpty("—") + (mode.styleModified ? catalog.translate("*") : ""),
                enabled: editable && !mode.styles.isEmpty,
                onClick: { choosingStyle = true }
            )
            .frame(maxWidth: .infinity)
            .orcaPickerAnchor(styleAnchor)
        }
        StyleButtons(mode: mode, editable: editable, onRename: { naming = .rename }, onSaveAs: { naming = .saveAs }, actions: actions)
    }

    /// draw_font_list_line(): the font, then italic and bold, and the revert of
    /// the font's changes; the label in the colour of a modified value.
    @ViewBuilder
    private func fontLine(_ face: FontFace?, _ family: TextFontFamily?, _ stored: TextStyle?, _ editable: Bool) -> some View {
        let colors = theme.colors
        let style = mode.style
        let fontModified = stored.map { fontChanged(style, $0, families) } ?? false
        TextRow(label: catalog.translate("Font"), labelColor: fontModified || stored == nil ? colors.labelModified : colors.onCanvasPanel) {
            OrcaComboField(family?.name ?? style.faceName.ifEmpty(" --- "), onClick: { choosingFont = true })
                .frame(maxWidth: .infinity)
                .orcaPickerAnchor(fontAnchor)
            let italic = style.skew != nil || face?.italic == true
            OrcaIconButton(
                italic ? .makeUnitalic : .makeItalic,
                contentDescription: catalog.translate(italic ? "Unset italic" : "Set italic"),
                onClick: actions.toggleItalic,
                enabled: editable && face != nil,
                tint: nil
            )
            let bold = style.boldness != nil || (face?.weight ?? 400) > 400
            OrcaIconButton(
                bold ? .makeUnbold : .makeBold,
                contentDescription: catalog.translate(bold ? "Unset bold" : "Set bold"),
                onClick: actions.toggleBold,
                enabled: editable && face != nil,
                tint: nil
            )
            if fontModified, let stored {
                RevertButton(description: catalog.translate("Revert font changes."), enabled: editable) {
                    actions.setStyle {
                        var reverted = $0
                        reverted.fontPath = stored.fontPath
                        reverted.collectionNumber = stored.collectionNumber
                        reverted.faceName = stored.faceName
                        reverted.boldness = stored.boldness
                        reverted.skew = stored.skew
                        return reverted
                    }
                }
            }
        }
    }

    /// draw_height() and draw_depth(): millimetres, or inches with "use_inches",
    /// as large as the text stands in the world (rev_input_mm() with
    /// m_scale_height and m_scale_depth); the limits hold for the style.
    /// Each reverts to the stored style's.
    @ViewBuilder
    private func sizes(_ stored: TextStyle?, _ heightScale: Double, _ depthScale: Double, _ editable: Bool) -> some View {
        let colors = theme.colors
        let style = mode.style
        let heightChanged = stored.map { abs(style.sizeInMm - $0.sizeInMm) > revertEpsilon } ?? false
        TextRow(label: catalog.translate("Height"), labelColor: heightChanged || stored == nil ? colors.labelModified : colors.onCanvasPanel) {
            LengthField(millimetres: style.sizeInMm * heightScale, imperial: imperial, enabled: editable) { value in
                actions.setStyle {
                    var changed = $0
                    changed.sizeInMm = min(max(value / heightScale, sizeMin), sizeMax)
                    return changed
                }
            }
            if heightChanged, let stored {
                RevertButton(description: catalog.translate("Revert text size."), enabled: editable) {
                    actions.setStyle {
                        var reverted = $0
                        reverted.sizeInMm = stored.sizeInMm
                        return reverted
                    }
                }
            }
        }
        let depthChanged = stored.map { style.depth != $0.depth } ?? false
        TextRow(label: catalog.translate("Depth"), labelColor: depthChanged || stored == nil ? colors.labelModified : colors.onCanvasPanel) {
            LengthField(millimetres: style.depth * depthScale, imperial: imperial, enabled: editable) { value in
                actions.setStyle {
                    var changed = $0
                    changed.depth = min(max(value / depthScale, depthMin), depthMax)
                    return changed
                }
            }
            if depthChanged, let stored {
                RevertButton(description: catalog.translate("Revert embossed depth."), enabled: editable) {
                    actions.setStyle {
                        var reverted = $0
                        reverted.depth = stored.depth
                        return reverted
                    }
                }
            }
        }
    }

    /// "Advanced"
    private func advancedToggle(_ editable: Bool) -> some View {
        let colors = theme.colors
        return Toggle(isOn: Binding(get: { mode.advanced }, set: { actions.setAdvanced($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaIconView(.dropDown, tint: colors.onCanvasPanel, size: 16)
                    .rotationEffect(.degrees(mode.advanced ? 0 : -90))
                Text(catalog.translate("Advanced"))
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body13)
                    .padding(.leading, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(RowToggleStyle())
        .disabled(!editable)
        .padding(.top, 4)
    }
}

/// The popups of draw_style_rename_button() and draw_style_add_button().
private enum StyleNaming: Hashable, Sendable, CaseIterable { case rename, saveAs }

/// draw_style_rename_button(), draw_style_save_button(), draw_style_add_button()
/// and draw_delete_style_button(), under the style list; their tooltips name them.
private struct StyleButtons: View {
    let mode: TextMode
    let editable: Bool
    let onRename: () -> Void
    let onSaveAs: () -> Void
    let actions: TextActions
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let stored = mode.styleIndex != nil
        let name = mode.style.name
        let last = mode.styles.count == 1
        HStack(spacing: 0) {
            OrcaIconButton(
                .editButton,
                contentDescription: catalog.translate(stored ? "Rename current style." : "Can't rename temporary style."),
                onClick: onRename,
                enabled: editable && stored,
                tint: nil
            )
            OrcaIconButton(
                .save,
                contentDescription: !stored ? catalog.translate("First Add style to list.")
                    : mode.styleModified ? catalog.format(OrcaText(msgid: "Save %1% style", args: [name]))
                    : catalog.translate("No changes to save."),
                onClick: actions.saveStyle,
                enabled: editable && mode.styleModified,
                tint: nil
            )
            OrcaIconButton(
                .addCopies,
                contentDescription: catalog.translate(stored ? "Save as new style." : "Add style to my list."),
                // A temporary style joins the list as it is.
                onClick: { if stored { onSaveAs() } else { actions.saveStyle() } },
                enabled: editable,
                tint: nil
            )
            OrcaIconButton(
                .delete,
                contentDescription: stored && !last ? catalog.format(OrcaText(msgid: "Delete \"%1%\" style.", args: [name]))
                    : last ? catalog.format(OrcaText(msgid: "Can't delete \"%1%\". It is last style.", args: [name]))
                    : catalog.format(OrcaText(msgid: "Can't delete temporary style \"%1%\".", args: [name])),
                onClick: actions.askDeleteStyle,
                enabled: editable && stored && !last,
                tint: nil
            )
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// The window's popups and message boxes: a style's new name (rename, or save
/// as a new style), leaving a modified style, removing a style, and the
/// messages of the style list.
private struct StyleDialogs: ViewModifier {
    let mode: TextMode
    let naming: StyleNaming?
    let leavingFor: Int?
    let onNamed: () -> Void
    let onLeft: () -> Void
    let actions: TextActions
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        let leaving = leavingFor
        let notice: SettingsDialog? = switch mode.notice {
        case .invalidStyle(let invalid)?:
            SettingsDialog(
                id: "emboss_style_invalid",
                icon: .info,
                title: [OrcaText(msgid: "Not valid style.")],
                text: [OrcaText(msgid: "Style \"%1%\" can't be used and will be removed from a list.", args: [invalid.name])],
                question: false,
                yes: nil,
                no: nil
            )
        case .lastStyle?:
            SettingsDialog(
                id: "emboss_style_last",
                icon: .error,
                title: [OrcaText(msgid: "Remove style")],
                text: [OrcaText(msgid: "Can't remove the last existing style.")],
                question: false,
                yes: nil,
                no: nil
            )
        case nil: nil
        }
        content
            .dialogSheet(value: naming, onDismissRequest: onNamed) { naming in
                switch naming {
                case .rename:
                    let old = mode.storedStyle?.name ?? ""
                    StyleNameDialog(
                        title: catalog.translate("Rename style"),
                        label: catalog.format(OrcaText(msgid: "Rename style (%1%) for embossing text", args: [old])) + ": ",
                        initial: mode.style.name,
                        // could be same as before rename
                        unique: { name in name == old || !mode.styles.contains { $0.name == name } },
                        onDismiss: onNamed,
                        onConfirm: { name in
                            onNamed()
                            actions.renameStyle(name)
                        }
                    )
                case .saveAs:
                    StyleNameDialog(
                        title: catalog.translate("Save as new style"),
                        label: catalog.translate("New name of style") + ": ",
                        initial: mode.style.name,
                        unique: { name in !mode.styles.contains { $0.name == name } },
                        onDismiss: onNamed,
                        onConfirm: { name in
                            onNamed()
                            actions.addStyle(name)
                        }
                    )
                }
            }
            .settingsQuestionDialog(
                dialog: leaving.map { index in
                    let name = mode.styles.getOrNull(index)?.name ?? ""
                    return SettingsDialog(
                        id: "emboss_style_change",
                        icon: .warning,
                        title: [OrcaText(msgid: "Warning")],
                        text: [
                            OrcaText(
                                msgid: "Changing style to \"%1%\" will discard current style modification.\n\nWould you like to continue anyway?",
                                args: [name]
                            ),
                        ],
                        question: true,
                        yes: nil,
                        no: nil
                    )
                },
                onAnswer: { yes in
                    onLeft()
                    if yes, let leaving { actions.selectStyle(leaving) }
                }
            )
            .settingsQuestionDialog(
                dialog: mode.deleting.map { name in
                    SettingsDialog(
                        id: "emboss_style_remove",
                        icon: .warning,
                        title: [OrcaText(msgid: "Remove style")],
                        text: [OrcaText(msgid: "Are you sure you want to permanently remove the \"%1%\" style?", args: [name])],
                        question: true,
                        yes: nil,
                        no: nil
                    )
                },
                onAnswer: actions.deleteStyle
            )
            .settingsNoticeDialog(dialog: notice, onDismiss: actions.dismissNotice)
    }
}

/// The popups of the style list's names: an empty name or one another style
/// has can't be taken ([unique]), as the popups tell under the field.
private struct StyleNameDialog: View {
    let title: String
    let label: String
    let unique: (String) -> Bool
    let onDismiss: () -> Void
    let onConfirm: (String) -> Void
    @State private var name: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(title: String, label: String, initial: String, unique: @escaping (String) -> Bool, onDismiss: @escaping () -> Void, onConfirm: @escaping (String) -> Void) {
        self.title = title
        self.label = label
        self.unique = unique
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
        _name = State(initialValue: initial)
    }

    var body: some View {
        let problem: String? = if name.isEmpty {
            catalog.translate("Name can't be empty.")
        } else if !unique(name) {
            catalog.translate("Name has to be unique.")
        } else {
            nil
        }
        DialogSheet(
            title,
            dismiss: DialogButton(catalog.translate("Cancel"), action: onDismiss),
            confirm: DialogButton(catalog.translate("OK"), enabled: problem == nil) { onConfirm(name) }
        ) {
            Text(label)
                .font(theme.typography.body14)
            OrcaTextField(name, onValueChange: { name = $0 })
                .submitLabel(.done)
                .onSubmit { if problem == nil { onConfirm(name) } }
                .padding(.top, 8)
            if let problem {
                Text(problem)
                    .foregroundStyle(theme.colors.warning)
                    .font(theme.typography.body13)
                    .padding(.top, 8)
            }
        }
    }
}

/// draw_style_list()'s combo box: the stored styles, the text written in each
/// one's font (init_style_images()), the tool's marked. After a long press a
/// style is dragged over its neighbours, as the desktop list reorders them. A
/// phone shows it as a sheet; a larger window drops it down from the combo box.
///
/// iOS: shown while `isPresented`; a swipe down, or a tap beside the
/// drop-down, is `onDismiss`. `onGone` runs once the list went away, however
/// it did, which is when iOS can show a question about what it chose.
private struct StyleSheet: ViewModifier {
    let isPresented: Bool
    let mode: TextMode
    let sample: String
    let anchor: OrcaPickerAnchor
    let onDismiss: () -> Void
    let onSwap: (Int, Int) -> Void
    let onChoose: (Int) -> Void
    let onGone: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        let count = mode.styles.count
        content.orcaPickerSheet(isPresented: isPresented, anchor: anchor, onDismissRequest: onDismiss, title: catalog.translate("Style")) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(mode.styles.enumerated()), id: \.element.name) { index, item in
                        StyleSheetRow(
                            item: item,
                            at: index,
                            count: count,
                            selected: index == mode.styleIndex,
                            sample: sample,
                            onSwap: onSwap,
                            onChoose: onChoose
                        )
                    }
                }
            }
            .onDisappear(perform: onGone)
        }
    }
}

extension View {
    /// StyleSheet while `isPresented`.
    fileprivate func styleSheet(
        isPresented: Bool,
        mode: TextMode,
        sample: String,
        anchor: OrcaPickerAnchor,
        onDismiss: @escaping () -> Void,
        onSwap: @escaping (Int, Int) -> Void,
        onChoose: @escaping (Int) -> Void,
        onGone: @escaping () -> Void
    ) -> some View {
        modifier(
            StyleSheet(
                isPresented: isPresented,
                mode: mode,
                sample: sample,
                anchor: anchor,
                onDismiss: onDismiss,
                onSwap: onSwap,
                onChoose: onChoose,
                onGone: onGone
            )
        )
    }
}

/// A row of StyleSheet, keyed by its style's name as the Android version's
/// key(item.name): the finger's drag after a long press follows it as it
/// changes places.
private struct StyleSheetRow: View {
    let item: TextStyle
    let at: Int
    let count: Int
    let selected: Bool
    let sample: String
    let onSwap: (Int, Int) -> Void
    let onChoose: (Int) -> Void
    @State private var dragged: CGFloat = 0
    /// The drag's translation at its last change, from which a change moves it.
    @State private var translation: CGFloat = 0
    /// selectable's press: the finger down and not yet dragging the row.
    @GestureState private var pressed = false
    @ScaledMetric(relativeTo: .body) private var sampleSize: CGFloat = 14
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let font = typefaceOf(item.fontPath, item.collectionNumber ?? 0)
        HStack(alignment: .center, spacing: 0) {
            Text(item.name)
                .foregroundStyle(colors.text)
                .font(theme.typography.body14)
                .orcaFirstLine()
                .frame(maxWidth: .infinity, alignment: .leading)
            if let font {
                Text(firstLine(sample).isBlank ? item.name : firstLine(sample))
                    .foregroundStyle(colors.textSide)
                    .font(Font(CTFontCreateWithFontDescriptor(font, sampleSize, nil)))
                    .orcaFirstLine()
                    .padding(.leading, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: styleRowHeight, alignment: .leading)
        .background(selected ? colors.accentSelected : Color.clear)
        .contentShape(Rectangle())
        .indication(pressed: pressed)
        .onTapGesture { onChoose(at) }
        .gesture(
            // The finger's own movement, as Compose's drag amounts are: the row
            // moving to its new place under the finger changes nothing of it.
            LongPressGesture()
                .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                .updating($pressed) { value, pressed, _ in
                    if case .first(true) = value { pressed = true } else { pressed = false }
                }
                .onChanged { value in
                    guard case .second(true, let drag?) = value else { return }
                    dragged += drag.translation.height - translation
                    translation = drag.translation.height
                    // reorder items
                    if dragged > styleRowHeight / 2 && at + 1 < count {
                        onSwap(at, at + 1)
                        dragged -= styleRowHeight
                    } else if dragged < -styleRowHeight / 2 && at > 0 {
                        onSwap(at, at - 1)
                        dragged += styleRowHeight
                    }
                }
                .onEnded { _ in
                    dragged = 0
                    translation = 0
                }
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// draw_advanced(): use surface and per glyph (for a text that is not its
/// object's only part, or already using them), the alignment, the gaps
/// between characters and lines, the boldness and the skew, in the font's
/// points scaled by its ascent as the desktop sliders are; a value that is
/// not the style's has its revert.
private struct Advanced: View {
    let mode: TextMode
    let ascent: Int
    let stored: TextStyle?
    let actions: TextActions
    let imperial: Bool
    let collection: Int
    let eye: () -> CameraEye?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    var body: some View {
        checks
        alignment
        gaps
        moves
        // when more collection add selector
        if collection > 1 {
            TextRow(label: catalog.translate("Collection")) {
                OrcaComboField(String(mode.style.collectionNumber ?? 0), menu: {
                    for index in 0..<collection {
                        OrcaMenuItem(String(index), onClick: { actions.setCollection(index) })
                    }
                })
                .frame(maxWidth: .infinity)
            }
        }
        OrcaButton(
            catalog.translate("Set text to face camera"),
            onClick: { actions.faceCamera(eye()) },
            style: .regular,
            size: .compact,
            enabled: !mode.busy
        )
        .padding(.top, 8)
    }

    private func labelColor(_ changed: Bool) -> Color {
        changed || stored == nil ? theme.colors.labelModified : theme.colors.onCanvasPanel
    }

    @ViewBuilder
    private var checks: some View {
        let style = mode.style
        let onlyPart = mode.onlyPart
        // when using surface distance is not used
        let useSurface = { (use: Bool) in
            actions.setStyle {
                var changed = $0
                changed.useSurface = use
                changed.distance = use ? nil : $0.distance
                return changed
            }
        }
        let surfaceChanged = stored.map { style.useSurface != $0.useSurface } ?? false
        TextCheck(
            text: catalog.translate("Use surface"),
            checked: style.useSurface,
            enabled: style.useSurface || !onlyPart,
            labelColor: labelColor(surfaceChanged),
            revert: surfaceChanged ? stored.map { stored in { useSurface(stored.useSurface) } } : nil,
            revertDescription: catalog.translate("Revert using of model surface."),
            onChange: useSurface
        )
        let perGlyphChanged = stored.map { style.perGlyph != $0.perGlyph } ?? false
        TextCheck(
            text: catalog.translate("Per glyph"),
            checked: style.perGlyph,
            enabled: style.perGlyph || !onlyPart,
            labelColor: labelColor(perGlyphChanged),
            revert: perGlyphChanged ? stored.map { stored in
                {
                    actions.setStyle { current in
                        var reverted = current
                        reverted.perGlyph = stored.perGlyph
                        return reverted
                    }
                }
            } : nil,
            revertDescription: catalog.translate("Revert Transformation per glyph.")
        ) { use in
            actions.setStyle {
                var changed = $0
                changed.perGlyph = use
                return changed
            }
        }
    }

    @ViewBuilder
    private var alignment: some View {
        let style = mode.style
        let alignChanged = stored.map { style.horizontalAlign != $0.horizontalAlign || style.verticalAlign != $0.verticalAlign } ?? false
        TextRow(label: catalog.translate("Alignment"), labelColor: labelColor(alignChanged)) {
            ForEach(TextHorizontalAlign.allCases, id: \.self) { align in
                AlignButton(
                    icon: alignIconsHorizontal[align]!,
                    description: catalog.translate(alignNamesHorizontal[align]!, context: "Alignment"),
                    selected: style.horizontalAlign == align
                ) {
                    actions.setStyle {
                        var changed = $0
                        changed.horizontalAlign = align
                        return changed
                    }
                }
            }
            Color.clear.frame(width: 8, height: 0)
            ForEach(TextVerticalAlign.allCases, id: \.self) { align in
                AlignButton(
                    icon: alignIconsVertical[align]!,
                    description: catalog.translate(alignNamesVertical[align]!, context: "Alignment"),
                    selected: style.verticalAlign == align
                ) {
                    actions.setStyle {
                        var changed = $0
                        changed.verticalAlign = align
                        return changed
                    }
                }
            }
            if alignChanged, let stored {
                RevertButton(description: catalog.translate("Revert alignment.")) {
                    actions.setStyle {
                        var reverted = $0
                        reverted.horizontalAlign = stored.horizontalAlign
                        reverted.verticalAlign = stored.verticalAlign
                        return reverted
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var gaps: some View {
        let style = mode.style
        let halfAscent = max(ascent / 2, 1)
        let points = catalog.translate("points")
        OptionalSlider(
            label: catalog.translate("Char gap"),
            value: style.charGap.map { Float($0) },
            range: -Float(halfAscent)...Float(halfAscent),
            text: { localeFixed(Double($0), 0, locale) + " " + points },
            revert: stored?.charGap.map { Float($0) },
            onChange: { value in
                actions.setStyle {
                    var changed = $0
                    changed.charGap = value.map { min(max($0.toInt(), -charGapLimit), charGapLimit) }
                    return changed
                }
            },
            hasRevert: stored != nil
        )
        OptionalSlider(
            label: catalog.translate("Line gap"),
            value: style.lineGap.map { Float($0) },
            range: -Float(halfAscent)...Float(halfAscent),
            text: { localeFixed(Double($0), 0, locale) + " " + points },
            revert: stored?.lineGap.map { Float($0) },
            onChange: { value in
                actions.setStyle {
                    var changed = $0
                    changed.lineGap = value.map { min(max($0.toInt(), -charGapLimit), charGapLimit) }
                    return changed
                }
            },
            enabled: mode.text.unicodeScalars.contains("\n"),
            hasRevert: stored != nil
        )
        OptionalSlider(
            label: catalog.translate("Boldness"),
            value: style.boldness.map { Float($0) },
            range: (Float(ascent) * boldnessGuiMin)...(Float(ascent) * boldnessGuiMax),
            text: { localeFixed(Double($0), 0, locale) + " " + points },
            revert: stored?.boldness.map { Float($0) },
            onChange: { value in
                actions.setStyle {
                    var changed = $0
                    changed.boldness = value.map { Double($0) }
                    return changed
                }
            },
            hasRevert: stored != nil
        )
        OptionalSlider(
            label: catalog.translate("Skew ratio"),
            value: style.skew.map { Float($0) },
            range: skewGuiMin...skewGuiMax,
            text: { localeFixed(Double($0), 2, locale) },
            revert: stored?.skew.map { Float($0) },
            onChange: { value in
                actions.setStyle {
                    var changed = $0
                    changed.skew = value.map { Double($0) }
                    return changed
                }
            },
            hasRevert: stored != nil
        )
    }

    @ViewBuilder
    private var moves: some View {
        let style = mode.style
        let onlyPart = mode.onlyPart
        // input surface distance, in inches with "use_inches"
        let scale = imperial ? mmToIn : 1.0
        let maxDistance = Float(2 * style.depth * scale)
        CommittedSlider(
            label: catalog.translate("From surface"),
            value: style.distance.map { Float($0 * scale) },
            range: -maxDistance...maxDistance,
            text: { imperial ? localeFixed(Double($0), 3, locale) + " in" : localeFixed(Double($0), 2, locale) + " mm" },
            revert: stored.flatMap { $0.distance.map { distance in Float(distance * scale) } },
            hasRevert: stored != nil,
            enabled: !style.useSurface && !onlyPart && !mode.busy,
            onCommit: { value in actions.moveText(value.map { Double($0) / scale }) },
            modified: stored.map { style.distance != $0.distance } ?? true
        )
        // slider for Clockwise angle in degress; stored angle is optional CCW and in radians
        HStack(alignment: .center, spacing: 0) {
            CommittedSlider(
                label: catalog.translate("Rotation"),
                value: Float(-(style.angle ?? 0.0) * (180 / Double.pi)),
                range: angleMin...angleMax,
                text: { localeFixed(Double($0), 2, locale) + " °" },
                revert: stored.map { Float(-($0.angle ?? 0.0) * (180 / Double.pi)) },
                hasRevert: stored != nil,
                enabled: !mode.busy,
                onCommit: { value in actions.rotateText(Double(value ?? 0)) },
                modified: stored.map { style.angle != $0.angle } ?? true
            )
            .frame(maxWidth: .infinity)
            // Keep up - lock button icon
            if !onlyPart {
                OrcaIconButton(
                    mode.keepUp ? .lockClosed : .lockOpen,
                    contentDescription: catalog.translate(
                        mode.keepUp
                            ? "Unlock the text's rotation when moving text along the object's surface."
                            : "Lock the text's rotation when moving text along the object's surface."
                    ),
                    onClick: { actions.setKeepUp(!mode.keepUp) },
                    tint: nil
                )
            }
        }
    }
}

/// rev_slider() of a value the text is moved by: the slider follows the
/// finger, and the change applies once it lets go, as the desktop app moves
/// the model once the slider is left (deactivated_after_edit); the revert to
/// the stored style's value applies at once.
struct CommittedSlider: View {
    private let label: String
    private let value: Float?
    private let range: ClosedRange<Float>
    private let text: (Float) -> String
    private let revert: Float?
    private let hasRevert: Bool
    private let enabled: Bool
    private let onCommit: (Float?) -> Void
    /// The label in ImGuiWrapper::COL_MODIFIED, as the SVG window marks a value it has.
    private let modified: Bool
    @State private var held: Float?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(
        label: String,
        value: Float?,
        range: ClosedRange<Float>,
        text: @escaping (Float) -> String,
        revert: Float?,
        hasRevert: Bool,
        enabled: Bool,
        onCommit: @escaping (Float?) -> Void,
        modified: Bool = false
    ) {
        self.label = label
        self.value = value
        self.range = range
        self.text = text
        self.revert = revert
        self.hasRevert = hasRevert
        self.enabled = enabled
        self.onCommit = onCommit
        self.modified = modified
    }

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(!enabled ? colors.textDimmed : modified ? colors.labelModified : colors.onCanvasPanel)
                .font(theme.typography.body12)
                .frame(width: labelWidth, alignment: .leading)
            Slider(
                value: Binding(
                    get: { min(max(held ?? value ?? 0, range.lowerBound), range.upperBound) },
                    set: { held = $0 }
                ),
                in: range,
                onEditingChanged: { editing in
                    if editing { return }
                    if let held { onCommit(held) }
                    held = nil
                }
            )
            .disabled(!enabled)
            // Modifier.weight(1f): the width the row leaves once its other children
            // have theirs, as Compose measures a weighted child last, and at least
            // the 48 points of Material's minimum interactive size.
            .frame(minWidth: theme.dimensions.minimumTouchTarget, maxWidth: .infinity)
            .layoutPriority(-1)
            Text(text(held ?? value ?? 0))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .frame(width: valueWidth, alignment: .leading)
                .padding(.leading, 6)
            if hasRevert && value != revert {
                OrcaIconButton(.undo, contentDescription: catalog.translate("Reset"), onClick: { onCommit(revert) }, enabled: enabled)
            }
        }
    }
}

/// ImGui::InputTextMultiline("##Text"): the text in its own font, as the desktop input shows it.
///
/// iOS's text view keeps the text being typed until the window's state
/// follows it, a main-actor hop later, as Compose's field keeps its value.
/// The texts it handed over come back one by one, each a hop late: one that
/// comes back is not put into the view, which has the keys typed since, and
/// only a text of another source (a style's reset, Undo) is.
private struct TextInput: View {
    let text: String
    let onChange: (String) -> Void
    let enabled: Bool
    let font: CTFontDescriptor?
    let size: Double
    @State private var shown: String
    /// The texts handed over that have not come back yet, the oldest first.
    @State private var sent: [String] = []
    @Environment(\.orcaTheme) private var theme

    init(text: String, onChange: @escaping (String) -> Void, enabled: Bool, font: CTFontDescriptor?, size: Double) {
        self.text = text
        self.onChange = onChange
        self.enabled = enabled
        self.font = font
        self.size = size
        _shown = State(initialValue: text)
    }

    var body: some View {
        let colors = theme.colors
        // FontFamily.Default is the system's font.
        let face = font.map { CTFontCreateWithFontDescriptor($0, CGFloat(size), nil) } ?? CTFontCreateUIFontForLanguage(.system, CGFloat(size), nil)
        // lineHeight = fontSize * INPUT_LINE_HEIGHT: the space the font's own line height leaves to it.
        let lineHeight = face.map { CTFontGetAscent($0) + CTFontGetDescent($0) + CTFontGetLeading($0) } ?? CGFloat(size)
        TextEditor(text: $shown)
            .font(face.map { Font($0) } ?? .system(size: CGFloat(size)))
            .lineSpacing(max(CGFloat(size) * inputLineHeight - lineHeight, 0))
            .foregroundStyle(enabled ? colors.text : colors.textDisabled)
            .tint(colors.accent)
            .scrollContentBackground(.hidden)
            .disabled(!enabled)
            // UITextView's own insets, 5 points across and 8 down, stand for most of the 8 and 6 of the Android input.
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity)
            .frame(height: textInputHeight)
            .background(colors.window, in: theme.shapes.control)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
            .padding(.vertical, 4)
            .onChange(of: shown) {
                // The window's text once the texts handed over have come back.
                if shown != (sent.last ?? text) {
                    sent.append(shown)
                    onChange(shown)
                }
            }
            .onChange(of: text) {
                if let index = sent.firstIndex(of: text) {
                    sent.removeFirst(index + 1)
                    return
                }
                sent.removeAll()
                if shown != text { shown = text }
            }
    }
}

/// A field of millimetres, or of inches with the Preferences' "use_inches", as rev_input_mm() takes it.
///
/// Compose's RowScope.LengthField: the field and its unit stand in the row it is in.
struct LengthField: View {
    private let millimetres: Double
    private let imperial: Bool
    private let enabled: Bool
    private let onValue: (Double) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(millimetres: Double, imperial: Bool, enabled: Bool, onValue: @escaping (Double) -> Void) {
        self.millimetres = millimetres
        self.imperial = imperial
        self.enabled = enabled
        self.onValue = onValue
    }

    var body: some View {
        let scale = imperial ? mmToIn : 1.0
        PositionField(value: millimetres * scale, onValue: { if enabled { onValue($0 / scale) } })
            .frame(maxWidth: .infinity)
            .layoutPriority(-1)
        Text(imperial ? "in" : catalog.translate("mm"))
            .foregroundStyle(theme.colors.textSide)
            .font(theme.typography.body12)
            .padding(.leading, 6)
    }
}

/// `labelColor` nil is the theme's onCanvasPanel, the Android version's default.
struct TextRow<Content: View>: View {
    private let label: String
    private let labelColor: Color?
    private let content: Content
    @Environment(\.orcaTheme) private var theme

    init(label: String, labelColor: Color? = nil, @ViewBuilder content: () -> Content) {
        self.label = label
        self.labelColor = labelColor
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(labelColor ?? theme.colors.onCanvasPanel)
                .font(theme.typography.body13)
                .frame(width: labelWidth, alignment: .leading)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
    }
}

/// `labelColor` nil is the theme's onCanvasPanel, the Android version's default.
struct TextCheck: View {
    private let text: String
    private let checked: Bool
    private let enabled: Bool
    private let labelColor: Color?
    /// rev_checkbox()'s revert to the stored style, while the value differs from it.
    private let revert: (() -> Void)?
    private let revertDescription: String
    private let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    init(
        text: String,
        checked: Bool,
        enabled: Bool,
        labelColor: Color? = nil,
        revert: (() -> Void)? = nil,
        revertDescription: String = "",
        onChange: @escaping (Bool) -> Void
    ) {
        self.text = text
        self.checked = checked
        self.enabled = enabled
        self.labelColor = labelColor
        self.revert = revert
        self.revertDescription = revertDescription
        self.onChange = onChange
    }

    var body: some View {
        let colors = theme.colors
        HStack(alignment: .center, spacing: 0) {
            Toggle(isOn: Binding(get: { checked }, set: { onChange($0) })) {
                HStack(alignment: .center, spacing: 0) {
                    OrcaCheckBox(checked: checked, onCheckedChange: nil, enabled: enabled)
                    Text(text)
                        .foregroundStyle(enabled ? labelColor ?? colors.onCanvasPanel : colors.textDimmed)
                        .font(theme.typography.body12)
                        .padding(.leading, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(RowToggleStyle())
            .disabled(!enabled)
            if let revert {
                RevertButton(description: revertDescription, enabled: enabled, onClick: revert)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// revertible()'s undo icon: back to the stored style's value.
private struct RevertButton: View {
    let description: String
    var enabled = true
    let onClick: () -> Void

    var body: some View {
        OrcaIconButton(.undo, contentDescription: description, onClick: onClick, enabled: enabled)
    }
}

private struct AlignButton: View {
    let icon: OrcaIconName
    let description: String
    let selected: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        OrcaIconButton(icon, contentDescription: description, onClick: onClick, tint: nil)
            // The row of six with its label is wider than a phone's window (96 + 6 x 48
            // + 8 points): the buttons narrow to share what the row leaves, as Compose
            // measures them within it, rather than widening the window.
            .frame(minWidth: 0, maxWidth: theme.dimensions.minimumTouchTarget)
            .background(selected ? theme.colors.accentSelected : Color.clear, in: theme.shapes.control)
    }
}

/// rev_slider() of an optional value: unset shows 0, a move sets it, and the
/// revert sets the stored style's value again.
private struct OptionalSlider: View {
    let label: String
    let value: Float?
    let range: ClosedRange<Float>
    let text: (Float) -> String
    let revert: Float?
    let onChange: (Float?) -> Void
    var enabled = true
    /// A stored style to revert to; without one the label shows the value modified (revertible()).
    var hasRevert = true
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shown = min(max(value ?? 0, range.lowerBound), range.upperBound)
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(!enabled ? colors.textDimmed : !hasRevert || value != revert ? colors.labelModified : colors.onCanvasPanel)
                .font(theme.typography.body12)
                .frame(width: labelWidth, alignment: .leading)
            Slider(value: Binding(get: { shown }, set: { onChange($0) }), in: range)
                .disabled(!enabled)
                .frame(minWidth: theme.dimensions.minimumTouchTarget, maxWidth: .infinity)
                .layoutPriority(-1)
            Text(text(value ?? 0))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
                .frame(width: valueWidth, alignment: .leading)
                .padding(.leading, 6)
            if hasRevert && value != revert {
                OrcaIconButton(.undo, contentDescription: catalog.translate("Reset"), onClick: { onChange(revert) }, enabled: enabled)
            }
        }
    }
}

/// draw_model_type() of the text and SVG tools: Join, Cut or, but in simple
/// mode ([modifiersOffered] off), Modifier, the volume's [type] chosen.
struct EmbossOperation: View {
    private let type: VolumeType?
    private let enabled: Bool
    private let modifiersOffered: Bool
    private let onType: (VolumeType) -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(type: VolumeType?, enabled: Bool, modifiersOffered: Bool, onType: @escaping (VolumeType) -> Void) {
        self.type = type
        self.enabled = enabled
        self.modifiersOffered = modifiersOffered
        self.onType = onType
    }

    var body: some View {
        let colors = theme.colors
        let operations: [(item: VolumeType, label: String)] = [
            (.part, catalog.translate("Join")),
            (.negative, catalog.translate("Cut", context: "EmbossOperation")),
        ] + (modifiersOffered ? [(.modifier, catalog.translate("Modifier"))] : [])
        Text(catalog.translate("Operation"))
            .foregroundStyle(colors.onCanvasPanel)
            .font(theme.typography.body13)
            .padding(.top, 8)
        HStack(spacing: 12) {
            ForEach(operations, id: \.item) { operation in
                Button { onType(operation.item) } label: {
                    HStack(alignment: .center, spacing: 0) {
                        OrcaRadioButton(selected: type == operation.item, onClick: nil)
                        Text(operation.label)
                            .foregroundStyle(colors.onCanvasPanel)
                            .font(theme.typography.body12)
                    }
                }
                .buttonStyle(.clickable)
                .disabled(!enabled)
                .accessibilityAddTraits(type == operation.item ? .isSelected : [])
            }
        }
    }
}

struct Warning: View {
    private let text: String
    @Environment(\.orcaTheme) private var theme

    init(text: String) {
        self.text = text
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            OrcaIconView(.objWarning, size: 16)
            Text(text)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.leading, 6)
        }
        .padding(.vertical, 2)
    }
}

/// draw_font_list(): the phone's fonts by family, each name written in its
/// own font (draw_font_preview()), with a filter as the desktop combo box has.
/// A phone shows it as a sheet; a larger window drops it down from the combo box.
///
/// iOS: shown while `isPresented`; a swipe down, or a tap beside the
/// drop-down, is `onDismiss`. The list takes the rest of a phone's sheet, and
/// stops at 480 points in the drop-down, which is as tall as its content.
private struct FontSheet: ViewModifier {
    let isPresented: Bool
    let families: [TextFontFamily]
    let current: TextFontFamily?
    let sample: String
    let anchor: OrcaPickerAnchor
    let onDismiss: () -> Void
    let onChoose: (TextFontFamily) -> Void
    @Environment(\.orcaCatalog) private var catalog

    func body(content: Content) -> some View {
        content.orcaPickerSheet(isPresented: isPresented, anchor: anchor, onDismissRequest: onDismiss, title: catalog.translate("Font")) {
            FontSheetContent(families: families, current: current, sample: sample, onChoose: onChoose)
        }
    }
}

extension View {
    /// FontSheet while `isPresented`.
    fileprivate func fontSheet(
        isPresented: Bool,
        families: [TextFontFamily],
        current: TextFontFamily?,
        sample: String,
        anchor: OrcaPickerAnchor,
        onDismiss: @escaping () -> Void,
        onChoose: @escaping (TextFontFamily) -> Void
    ) -> some View {
        modifier(
            FontSheet(isPresented: isPresented, families: families, current: current, sample: sample, anchor: anchor, onDismiss: onDismiss, onChoose: onChoose)
        )
    }
}

/// The inside of FontSheet, which keeps the filter while the list shows.
private struct FontSheetContent: View {
    let families: [TextFontFamily]
    let current: TextFontFamily?
    let sample: String
    let onChoose: (TextFontFamily) -> Void
    @State private var filter = ""
    @ScaledMetric(relativeTo: .body) private var sampleSize: CGFloat = 14
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shown = families.filter { $0.name.containsIgnoreCase(filter.trim()) }
        VStack(alignment: .leading, spacing: 0) {
            OrcaTextField(filter, onValueChange: { filter = $0 }, hint: catalog.translate("Search"))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(shown, id: \.name) { family in
                        let face = family.faces.first!
                        let font = typefaceOf(face.path, face.index)
                        let selected = family.name == current?.name
                        Button { onChoose(family) } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(family.name)
                                    .foregroundStyle(colors.text)
                                    .font(theme.typography.body14)
                                if let font {
                                    Text(firstLine(sample).isBlank ? family.name : firstLine(sample))
                                        .foregroundStyle(colors.textSide)
                                        .font(Font(CTFontCreateWithFontDescriptor(font, sampleSize, nil)))
                                        .orcaFirstLine()
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(selected ? colors.accentSelected : Color.clear)
                        }
                        .buttonStyle(.clickable)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .sheetListHeight(max: 480)
        }
    }
}

/// Kotlin's lineSequence().first(): the text up to its first line break (\r\n, \n or \r).
private func firstLine(_ text: String) -> String {
    let scalars = text.unicodeScalars
    guard let end = scalars.firstIndex(where: { $0 == "\n" || $0 == "\r" }) else { return text }
    return String(scalars[..<end])
}

/// The faces of the font files read so far, by path, as remember() keeps them
/// in the Android version while the window shows them.
@MainActor private var fontFileFaces: [String: [CTFontDescriptor]] = [:]

/// The faces of the font file at `path`, in the file's order (the faces of a collection); none when it does not load.
@MainActor private func fontFileFacesOf(_ path: String) -> [CTFontDescriptor] {
    if let read = fontFileFaces[path] { return read }
    let faces = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: path) as CFURL) as? [CTFontDescriptor] ?? []
    fontFileFaces[path] = faces
    return faces
}

/// The face [index] of the font file at [path] as Compose draws it; null when Android can't load it.
@MainActor private func typefaceOf(_ path: String, _ index: Int) -> CTFontDescriptor? {
    fontFileFacesOf(path).getOrNull(index)
}

/// The face of a font file as the text input draws the text with it
/// (StyleManager::create_imgui_font()): its line height in ems, (ascent -
/// descent + line gap) / units per em, and the file's first face without the
/// system's fallback fonts, which tells the glyphs the font has
/// (create_range_text()).
private final class InputFont {
    let lineHeightPerEm: Double
    private let glyphs: CTFont

    init(lineHeightPerEm: Double, glyphs: CTFont) {
        self.lineHeightPerEm = lineHeightPerEm
        self.glyphs = glyphs
    }

    /// create_range_text()'s exist_unknown: a character but a new line, a return or a tab the font has no glyph for.
    func lacksGlyph(_ text: String) -> Bool {
        for code in text.unicodeScalars {
            if code == "\n" || code == "\r" || code == "\t" { continue }
            var characters = Array(String(code).utf16)
            var found = [CGGlyph](repeating: 0, count: characters.count)
            if !CTFontGetGlyphsForCharacters(glyphs, &characters, &found, characters.count) { return true }
        }
        return false
    }
}

/// The face [index] of the font file at [path] for the text input; null when it does not load.
@MainActor private func inputFontOf(_ path: String, _ index: Int) -> InputFont? {
    guard let face = faceWithoutFallback(path, index), let first = faceWithoutFallback(path, 0) else { return nil }
    // Paint's fontMetrics: the ascent above the baseline, which Android counts negative.
    let lineHeight = CTFontGetAscent(face) + CTFontGetDescent(face) + CTFontGetLeading(face)
    return InputFont(lineHeightPerEm: Double(lineHeight) / Double(probeTextSize), glyphs: first)
}

/// A typeface of the face alone, which falls back to no other font: a font
/// made from the file's own face maps the characters of its own table, as
/// the fallback fonts join only where text is laid out.
@MainActor private func faceWithoutFallback(_ path: String, _ index: Int) -> CTFont? {
    typefaceOf(path, index).map { CTFontCreateWithFontDescriptor($0, probeTextSize, nil) }
}

/// draw_text_input()'s warning, its lines under each other: the font that
/// cannot write the text ([known] faces only), the empty text, the glyphs the
/// font lacks, what the input does not show of the style, and the input font
/// of [size] beyond its limits.
private func inputWarning(_ mode: TextMode, known: Bool, font: InputFont?, size: Double?, catalog: OrcaCatalog) -> String? {
    let style = mode.style
    var warnings: [String] = []
    if known && font == nil {
        warnings.append(catalog.translate("The text cannot be written using the selected font. Please try choosing a different font."))
    } else {
        if mode.blank { warnings.append(catalog.translate("Embossed text cannot contain only white spaces.")) }
        if font?.lacksGlyph(mode.text) == true { warnings.append(catalog.translate("Text contains character glyph (represented by '?') unknown by font.")) }
        if style.skew != nil { warnings.append(catalog.translate("Text input doesn't show font skew.")) }
        if style.boldness != nil { warnings.append(catalog.translate("Text input doesn't show font boldness.")) }
        if style.lineGap != nil { warnings.append(catalog.translate("Text input doesn't show gap between lines.")) }
        if let size, size > maxInputFontSize { warnings.append(catalog.translate("Too tall, diminished font height inside text input.")) }
        if let size, size < minInputFontSize { warnings.append(catalog.translate("Too small, enlarged font height inside text input.")) }
        // m_text_lines, which the text holds while it is transformed per glyph.
        let multiline = style.perGlyph && mode.text.unicodeScalars.contains("\n")
        if multiline && (style.horizontalAlign == .center || style.horizontalAlign == .right) {
            warnings.append(catalog.translate("Text doesn't show current horizontal alignment."))
        }
    }
    return warnings.isEmpty ? nil : warnings.joined(separator: "\n")
}

/// StyleManager::is_font_changed(): another face name than the stored style's,
/// or italic or bold where it is not, or the other way round.
private func fontChanged(_ style: TextStyle, _ stored: TextStyle, _ families: [TextFontFamily]) -> Bool {
    func faceOf(_ of: TextStyle) -> FontFace? { families.flatMap(\.faces).first { $0.path == of.fontPath && $0.index == (of.collectionNumber ?? 0) } }
    func familyOf(_ of: TextStyle) -> String { families.first { family in family.faces.contains { $0.path == of.fontPath } }?.name ?? of.faceName }
    if familyOf(style) != familyOf(stored) { return true }
    let face = faceOf(style)
    let storedFace = faceOf(stored)
    if (style.skew != nil || face?.italic == true) != (stored.skew != nil || storedFace?.italic == true) { return true }
    return (style.boldness != nil || (face?.weight ?? 400) > 400) != (stored.boldness != nil || (storedFace?.weight ?? 400) > 400)
}

/// String.format(textLocale(), "%.<decimals>f", value) of the Android version:
/// the digits as Java rounds them (formatFixed()), with the decimal separator
/// of `locale`.
func localeFixed(_ value: Double, _ decimals: Int, _ locale: Locale) -> String {
    let text = formatFixed(value, decimals)
    guard let separator = locale.decimalSeparator, separator != "." else { return text }
    return text.replacingOccurrences(of: ".", with: separator)
}

/// StyleManager::min_imgui_font_size and max_imgui_font_size, the input's font limits in desktop pixels.
private let minInputFontSize = 18.0
private let maxInputFontSize = 60.0

/// get_imgui_font_size(): a point, 1/72 of an inch, in millimetres.
private let pointMm = 0.3528

/// The text size the font's metrics are read at.
private let probeTextSize: CGFloat = 1000

/// The input's lines, apart by the font's own height.
private let inputLineHeight: CGFloat = 1.2

/// create_gui_configuration(): the input holds three lines of the smallest input font, and scrolls.
private let textInputHeight: CGFloat = 72

/// is_approx()'s EPSILON, which the reverts of floats compare with.
private let revertEpsilon = 1e-4

/// GLGizmoEmboss.cpp's limits: size_in_mm, emboss depth, char and line gaps, and the sliders of boldness and skew.
private let sizeMin = 0.1
private let sizeMax = 1000.0
private let depthMin = 0.01
private let depthMax = 1e4
private let charGapLimit = 20000
private let boldnessGuiMin: Float = -0.5
private let boldnessGuiMax: Float = 0.5
private let skewGuiMin: Float = -1
private let skewGuiMax: Float = 1

/// limits.angle of GLGizmoEmboss.cpp, in degrees.
private let angleMin: Float = -180
private let angleMax: Float = 180

/// An ascent for the sliders' ranges while the font is not known.
private let defaultAscent = 1000

/// GizmoObjectManipulation::mm_to_in
let mmToIn = 0.0393700787

private let alignIconsHorizontal: [TextHorizontalAlign: OrcaIconName] = [
    .left: .alignHorizontalLeft,
    .center: .alignHorizontalCenter,
    .right: .alignHorizontalRight,
]
private let alignIconsVertical: [TextVerticalAlign: OrcaIconName] = [
    .top: .alignVerticalTop,
    .center: .alignVerticalCenter,
    .bottom: .alignVerticalBottom,
]
private let alignNamesHorizontal: [TextHorizontalAlign: String] = [.left: "Left", .center: "Center", .right: "Right"]
private let alignNamesVertical: [TextVerticalAlign: String] = [.top: "Top", .center: "Middle", .bottom: "Bottom"]

private let labelWidth: CGFloat = 96

/// A row of the style list, which a dragged style passes over half of to change places.
private let styleRowHeight: CGFloat = 48
private let valueWidth: CGFloat = 72

// Port of :slicing:api EmbossEditor.kt of the Android version.

import CoreModel

/// OrcaSlicer's text and SVG tools (GLGizmoEmboss, GLGizmoSVG): text and SVG
/// embossed on the objects of a plate. The edits write the object anew, named
/// after the prefix, as the other edits of an object do.
public protocol EmbossEditor: Sendable {
    /// The faces of the font files at [paths]; a file the engine can't read has none.
    func describeFonts(paths: [String]) async -> [FontFace]

    /// GLGizmoEmboss::create_volume(): [text] in [style] as a volume of [type] at [placement].
    func createText(
        plate: [PlacedModel],
        placement: EmbossPlacement,
        type: VolumeType,
        text: String,
        style: TextStyle,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// GLGizmoEmboss::process(): the text [volume] of the object at [index] embossed anew; [placement] places it first.
    func updateText(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        text: String,
        style: TextStyle,
        placement: Transform3?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// GLGizmoSVG::create_volume(): the SVG file [svg] as a volume of [type] at [placement].
    func createSvg(
        plate: [PlacedModel],
        placement: EmbossPlacement,
        type: VolumeType,
        svg: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// GLGizmoSVG::process(): the SVG [volume] of the object at [index] [depth] deep, from [svg] when given.
    func updateSvg(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        depth: Double,
        useSurface: Bool,
        svg: ModelPath?,
        placement: Transform3?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// What the text or SVG [volume] of the object at [index] is.
    func describeEmboss(plate: [PlacedModel], index: Int, volume: Int, profiles: SlicingProfileSelection) async -> EmbossVolumeOutcome

    /// The text [volume] of the object at [index], seen on its copy [instance],
    /// turned and moved as [transform] says; then embossed anew from [text] and
    /// [style] when [reEmboss] is set, or when it uses the surface or is placed per glyph.
    func transformEmboss(
        plate: [PlacedModel],
        index: Int,
        instance: Int,
        volume: Int,
        transform: EmbossTransform,
        text: String,
        style: TextStyle,
        reEmboss: Bool,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// draw_style_rename_popup(): the texts of the object at [index] whose
    /// style is [oldName] take [newName]; the object anew when one did, none otherwise.
    func renameTextStyle(
        plate: [PlacedModel],
        index: Int,
        oldName: String,
        newName: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// GLGizmoSVG::draw_preview(): the SVG [volume] drawn into [picture], at most [maxSize] pixels on its longer side.
    func previewSvg(plate: [PlacedModel], index: Int, volume: Int, picture: ScenePath, maxSize: Int, profiles: SlicingProfileSelection) async -> SvgPreviewOutcome

    /// The SVG window's file menu on the SVG [volume]; [path] is where "Save as" writes it.
    func editSvgFile(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        edit: SvgFileEdit,
        path: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome

    /// StyleManager's styles as the app configuration keeps them (load_styles(), load_style_index()).
    func textStyles() async -> TextStylesOutcome

    /// store_styles() and store_style_index(): [styles] kept, with [active] the active one's index.
    func storeTextStyles(styles: [TextStyle], active: Int?) async -> TextStylesOutcome
}

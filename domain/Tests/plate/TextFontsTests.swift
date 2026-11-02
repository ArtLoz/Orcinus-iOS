// iOS: the text tool's fonts of Apple's systems, which the Android version has no test of.

import CoreModel
@testable import Domain
import SlicingAPI
import Testing

@Suite struct TextFontsTests {
    /// iOS's font files: Helvetica's collection, Times New Roman's and Courier
    /// New's files, and Al Nile's collection, which holds a face of the
    /// system's own hidden family ".Al Nile PUA" beside its own.
    private let faces = [
        FontFace(path: "/fonts/AlNile.ttc", index: 0, family: "Al Nile", subfamily: "Regular", weight: 400, italic: false),
        FontFace(path: "/fonts/AlNile.ttc", index: 1, family: ".Al Nile PUA", subfamily: "Regular", weight: 400, italic: false),
        FontFace(path: "/fonts/CourierNew.ttf", index: 0, family: "Courier New", subfamily: "Regular", weight: 400, italic: false),
        FontFace(path: "/fonts/Helvetica.ttc", index: 0, family: "Helvetica", subfamily: "Regular", weight: 400, italic: false),
        FontFace(path: "/fonts/Helvetica.ttc", index: 1, family: "Helvetica", subfamily: "Bold", weight: 700, italic: false),
        FontFace(path: "/fonts/Helvetica.ttc", index: 2, family: "Helvetica", subfamily: "Oblique", weight: 400, italic: true),
        FontFace(path: "/fonts/TimesNewRoman.ttf", index: 0, family: "Times New Roman", subfamily: "Regular", weight: 400, italic: false),
        FontFace(path: "/fonts/TimesNewRomanItalic.ttf", index: 0, family: "Times New Roman", subfamily: "Italic", weight: 400, italic: true),
    ]

    private func fonts(_ faces: [FontFace]) -> TextFontsUseCase {
        TextFontsUseCase(systemFonts: { Array(Set(faces.map(\.path))).sorted() }, editor: FontsEditor(faces: faces))
    }

    @Test func theSystemsHiddenFamiliesAreLeftOut() async {
        let families = await fonts(faces).families()
        #expect(families.map(\.name) == ["Al Nile", "Courier New", "Helvetica", "Times New Roman"])
        #expect(families.first?.faces.map(\.index) == [0])
    }

    @Test func theDefaultStylesTakeHelveticaTimesNewRomanAndCourierNew() async {
        let styles = await fonts(faces).defaultStyles { $0 }
        #expect(styles.map(\.name) == ["NORMAL", "SMALL", "ITALIC", "SWISS", "MODERN"])
        #expect(styles.map(\.fontPath) == [
            "/fonts/Helvetica.ttc", "/fonts/Helvetica.ttc", "/fonts/TimesNewRomanItalic.ttf", "/fonts/Helvetica.ttc", "/fonts/CourierNew.ttf",
        ])
        #expect(styles.allSatisfy { $0.collectionNumber == nil })
    }

    /// Without those families the style is the first font's, which is no longer a hidden one.
    @Test func theFirstFontIsNoHiddenOne() async {
        let styles = await fonts(faces.filter { $0.path == "/fonts/AlNile.ttc" }).defaultStyles { $0 }
        #expect(styles.map(\.name) == ["First font"])
        #expect(styles.first?.faceName == "Al Nile")
        #expect(styles.first?.collectionNumber == nil)
    }
}

/// An engine that describes the given faces of the files it is asked for, and does nothing else.
private struct FontsEditor: EmbossEditor {
    let faces: [FontFace]

    func describeFonts(paths: [String]) async -> [FontFace] { faces.filter { paths.contains($0.path) } }

    func createText(
        plate: [PlacedModel],
        placement: EmbossPlacement,
        type: VolumeType,
        text: String,
        style: TextStyle,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { fatalError() }

    func updateText(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        text: String,
        style: TextStyle,
        placement: Transform3?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { fatalError() }

    func createSvg(
        plate: [PlacedModel],
        placement: EmbossPlacement,
        type: VolumeType,
        svg: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { fatalError() }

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
    ) async -> ModelLoadOutcome { fatalError() }

    func describeEmboss(plate: [PlacedModel], index: Int, volume: Int, profiles: SlicingProfileSelection) async -> EmbossVolumeOutcome { fatalError() }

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
    ) async -> ModelLoadOutcome { fatalError() }

    func renameTextStyle(
        plate: [PlacedModel],
        index: Int,
        oldName: String,
        newName: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { fatalError() }

    func previewSvg(plate: [PlacedModel], index: Int, volume: Int, picture: ScenePath, maxSize: Int, profiles: SlicingProfileSelection) async -> SvgPreviewOutcome {
        fatalError()
    }

    func editSvgFile(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        edit: SvgFileEdit,
        path: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome { fatalError() }

    func textStyles() async -> TextStylesOutcome { fatalError() }

    func storeTextStyles(styles: [TextStyle], active: Int?) async -> TextStylesOutcome { fatalError() }
}

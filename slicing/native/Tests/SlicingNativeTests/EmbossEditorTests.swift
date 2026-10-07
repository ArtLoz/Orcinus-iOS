import CoreModel
import CoreText
import Foundation
import SlicingNative
import Testing

extension NativeSlicerEngineTests {
    /// The text tool's fonts on the phone: the files of the fonts the system
    /// has, as CoreText names them, whose faces the engine reads; a file it
    /// can't read has none.
    @Test func theEngineDescribesTheFacesOfTheSystemsFontFiles() async throws {
        let engine = Self.engine
        let helvetica = try #require(Self.systemFontFile("Helvetica"))
        let missing = Self.work.appending(path: "missing.ttf").path(percentEncoded: false)
        let faces = await engine.describeFonts(paths: [helvetica, missing])
        #expect(faces.allSatisfy { $0.path == helvetica && $0.family == "Helvetica" && $0.ascent > 0 })
        // Helvetica.ttc: Regular, Bold, Oblique, Bold Oblique, Light and Light Oblique.
        #expect(faces.map(\.index) == Array(0..<6))
        #expect(faces.first == FontFace(path: helvetica, index: 0, family: "Helvetica", subfamily: "Regular", weight: 400, italic: false, ascent: faces.first?.ascent ?? 0))
        #expect(faces.filter(\.italic).map(\.subfamily) == ["Oblique", "Bold Oblique", "Light Oblique"])
        #expect(faces.map(\.weight) == [400, 700, 400, 700, 300, 300])

        // Every font CoreText has: its PostScript names lead to the files.
        var files: [String] = []
        for name in CTFontManagerCopyAvailablePostScriptNames() as? [String] ?? [] {
            if let file = Self.systemFontFile(name), !files.contains(file) {
                files.append(file)
            }
        }
        let all = await engine.describeFonts(paths: files)
        let described = Set(all.map(\.path))
        print("CoreText has \(files.count) font files, of which the engine reads \(all.count) faces; none in", files.filter { !described.contains($0) })
        #expect(described.count > files.count / 2)
        #expect(await engine.describeFonts(paths: []).isEmpty)
    }

    /// StyleManager's styles in the app configuration (store_styles(),
    /// load_styles()): every value comes back, and an unset one stays unset.
    @Test func theTextStylesAreKeptInTheAppConfiguration() async throws {
        let engine = Self.engine
        let before = try #require(Self.textStylesOf(await engine.textStyles()))
        let helvetica = try #require(Self.systemFontFile("Helvetica"))
        let normal = TextStyle(name: "NORMAL", fontPath: helvetica, sizeInMm: 9)
        let small = TextStyle(
            name: "SMALL",
            fontPath: helvetica,
            sizeInMm: 7,
            perGlyph: true,
            horizontalAlign: .left,
            verticalAlign: .bottom,
            charGap: 2,
            lineGap: -3,
            boldness: 0.5,
            skew: 0.25,
            collectionNumber: 1,
            depth: 2.5,
            useSurface: true,
            angle: 0.5,
            distance: 1.5
        )

        let stored = try #require(Self.textStylesOf(await engine.storeTextStyles(styles: [normal, small], active: 1)))
        #expect(stored == StoredTextStyles(styles: [normal, small], active: 1))
        let loaded = try #require(Self.textStylesOf(await engine.textStyles()))
        #expect(loaded.styles == [normal, small])
        // store_style_index() writes the index from 0, which load_style_index() reads from 1.
        #expect(loaded.active == 0)

        _ = await engine.storeTextStyles(styles: before.styles, active: before.active)
        #expect(Self.textStylesOf(await engine.textStyles())?.styles == before.styles)
    }

    /// GLGizmoEmboss::create_volume() on the top of the 20 mm cube: the cube
    /// comes back with the text as a part, which describe_emboss() tells as
    /// the text in its style; the text embossed anew keeps its place.
    @Test func aTextEmbossedOnTheCubeIsAPartOfIt() async throws {
        let engine = Self.engine
        let presets = try #require(Self.presets(await engine.presets()))
        let helvetica = try #require(Self.systemFontFile("Helvetica"))
        let style = TextStyle(name: "NORMAL", fontPath: helvetica, sizeInMm: 9, depth: 1)
        let prefix = ScenePath(Self.work.appending(path: "text").path(percentEncoded: false))

        let created = await engine.createText(
            plate: [Self.cubeStandingAt(x: 100, y: 100)],
            placement: EmbossPlacement(objectIndex: 0, instanceIndex: 0, position: Vector3(x: 100, y: 100, z: 20), normal: Vector3(x: 0, y: 0, z: 1)),
            type: .part,
            text: "Orca",
            style: style,
            profiles: presets.selection,
            prefix: prefix
        )
        guard case .success(let success) = created else {
            Issue.record("The text was not created: \(created)")
            return
        }
        #expect(!success.appended)
        #expect(success.selectedVolume == 1)
        let object = try #require(success.objects.first)
        #expect(success.objects.count == 1)
        let text = try #require(object.parts.first)
        #expect(object.parts.count == 1)
        #expect(text.type == .part)
        #expect(text.emboss?.kind == .text)
        #expect(object.instances.count == 1)
        #expect(object.instances.first?.inspection.facetCount ?? 0 > 12)

        let plate = [Self.placedModelOf(object)]
        guard case .success(let described) = await engine.describeEmboss(plate: plate, index: 0, volume: 1, profiles: presets.selection) else {
            Issue.record("The text was not described")
            return
        }
        #expect(described.volume.kind == .text)
        #expect(described.volume.text == "Orca")
        #expect(described.volume.style.fontPath == helvetica)
        #expect(described.volume.style.sizeInMm == 9)
        #expect(described.volume.type == .part)
        #expect(!described.volume.onlyPart)

        let updated = await engine.updateText(
            plate: plate,
            index: 0,
            volume: 1,
            text: "Orcinus",
            style: style,
            placement: nil,
            profiles: presets.selection,
            prefix: prefix
        )
        guard case .success(let anew) = updated, let part = anew.objects.first?.parts.first else {
            Issue.record("The text was not embossed anew: \(updated)")
            return
        }
        #expect(part.placement == text.placement)
        #expect(part.emboss?.kind == .text)

        // do_local_z_rotate(): a quarter turn about the text's own Z axis.
        let turned = await engine.transformEmboss(
            plate: plate,
            index: 0,
            instance: 0,
            volume: 1,
            transform: EmbossTransform(rotate: Double.pi / 2),
            text: "Orca",
            style: style,
            reEmboss: false,
            profiles: presets.selection,
            prefix: prefix
        )
        guard case .success(let rotated) = turned, let rotatedPart = rotated.objects.first?.parts.first else {
            Issue.record("The text was not turned: \(turned)")
            return
        }
        #expect(rotatedPart.placement != text.placement)

        // draw_style_rename_popup(): the text of the style takes the new name.
        let renamed = await engine.renameTextStyle(plate: plate, index: 0, oldName: "NORMAL", newName: "Renamed", profiles: presets.selection, prefix: prefix)
        guard case .success(let withNewName) = renamed, let renamedObject = withNewName.objects.first else {
            Issue.record("The text's style was not renamed: \(renamed)")
            return
        }
        guard case .success(let describedAnew) = await engine.describeEmboss(
            plate: [Self.placedModelOf(renamedObject)],
            index: 0,
            volume: 1,
            profiles: presets.selection
        ) else {
            Issue.record("The renamed text was not described")
            return
        }
        #expect(describedAnew.volume.style.name == "Renamed")
    }

    /// GLGizmoSVG on the top of the 20 mm cube: an SVG of a square becomes a
    /// part of it, which its window previews and its file menu saves elsewhere,
    /// to be reloaded from there.
    @Test func anSvgEmbossedOnTheCubeIsPreviewedAndSavedElsewhere() async throws {
        let engine = Self.engine
        let presets = try #require(Self.presets(await engine.presets()))
        let svg = Self.work.appending(path: "square.svg")
        try #"<svg xmlns="http://www.w3.org/2000/svg" width="10mm" height="10mm" viewBox="0 0 10 10"><rect x="0" y="0" width="10" height="10" fill="black"/></svg>"#
            .write(to: svg, atomically: true, encoding: .utf8)
        let prefix = ScenePath(Self.work.appending(path: "svg").path(percentEncoded: false))

        let created = await engine.createSvg(
            plate: [Self.cubeStandingAt(x: 100, y: 100)],
            placement: EmbossPlacement(objectIndex: 0, instanceIndex: 0, position: Vector3(x: 100, y: 100, z: 20), normal: Vector3(x: 0, y: 0, z: 1)),
            type: .part,
            svg: ModelPath(svg.path(percentEncoded: false)),
            profiles: presets.selection,
            prefix: prefix
        )
        guard case .success(let success) = created, let object = success.objects.first else {
            Issue.record("The SVG was not created: \(created)")
            return
        }
        #expect(success.selectedVolume == 1)
        #expect(object.parts.first?.emboss?.kind == .svg)
        let plate = [Self.placedModelOf(object)]

        guard case .success(let described) = await engine.describeEmboss(plate: plate, index: 0, volume: 1, profiles: presets.selection) else {
            Issue.record("The SVG was not described")
            return
        }
        #expect(described.volume.kind == .svg)
        #expect(described.volume.svgName == "square")
        #expect(described.volume.svgReloadable)
        #expect(described.volume.width > 0 && described.volume.height > 0)

        let picture = ScenePath(Self.work.appending(path: "square.png").path(percentEncoded: false))
        guard case .success(let preview) = await engine.previewSvg(plate: plate, index: 0, volume: 1, picture: picture, maxSize: 64, profiles: presets.selection) else {
            Issue.record("The SVG was not previewed")
            return
        }
        #expect(preview.preview.picture == picture)
        #expect(preview.preview.width > 0 && preview.preview.width <= 64 && preview.preview.height > 0 && preview.preview.height <= 64)
        #expect(preview.preview.svgPath == svg.path(percentEncoded: false))
        #expect(preview.preview.warnings.isEmpty)
        #expect(preview.preview.points > 0)
        #expect(FileManager.default.fileExists(atPath: picture.value))

        let deeper = await engine.updateSvg(
            plate: plate,
            index: 0,
            volume: 1,
            depth: 2,
            useSurface: false,
            svg: nil,
            placement: nil,
            profiles: presets.selection,
            prefix: prefix
        )
        guard case .success = deeper else {
            Issue.record("The SVG was not embossed anew: \(deeper)")
            return
        }

        let saved = Self.work.appending(path: "saved.svg")
        let edited = await engine.editSvgFile(
            plate: plate,
            index: 0,
            volume: 1,
            edit: .saveAs,
            path: saved.path(percentEncoded: false),
            profiles: presets.selection,
            prefix: prefix
        )
        guard case .success(let savedAs) = edited, let savedObject = savedAs.objects.first else {
            Issue.record("The SVG was not saved: \(edited)")
            return
        }
        #expect(FileManager.default.fileExists(atPath: saved.path(percentEncoded: false)))
        guard case .success(let describedAnew) = await engine.describeEmboss(
            plate: [Self.placedModelOf(savedObject)],
            index: 0,
            volume: 1,
            profiles: presets.selection
        ) else {
            Issue.record("The saved SVG was not described")
            return
        }
        #expect(describedAnew.volume.svgName == "saved")
    }

    static func textStylesOf(_ outcome: TextStylesOutcome) -> StoredTextStyles? {
        if case .success(let success) = outcome {
            return success.stored
        }
        Issue.record("The text styles failed: \(outcome)")
        return nil
    }

    /// An object the engine wrote, as the plate hands it back.
    static func placedModelOf(_ object: LoadedObject) -> PlacedModel {
        PlacedModel(
            model: .localFile(.init(path: object.source)),
            mesh: object.instances.first?.inspection.mesh ?? ScenePath(""),
            instances: object.instances.map { PlacedInstance(placement: $0.inspection.placement, autoDrop: $0.autoDrop, printable: $0.printable) },
            settings: object.settings,
            parts: object.parts,
            layerRanges: object.layerRanges,
            painted: object.painted,
            frame: object.frame,
            volume: object.volume,
            name: object.name,
            layerHeightProfile: object.layerHeightProfile,
            cutId: object.cutId,
            brimPoints: object.brimPoints,
            originTranslation: object.originTranslation
        )
    }

    /// The file of the font CoreText has under a name (kCTFontURLAttribute).
    static func systemFontFile(_ name: String) -> String? {
        let descriptor = CTFontDescriptorCreateWithNameAndSize(name as CFString, 12)
        guard let url = CTFontDescriptorCopyAttribute(descriptor, kCTFontURLAttribute) as? URL else { return nil }
        return url.path(percentEncoded: false)
    }
}

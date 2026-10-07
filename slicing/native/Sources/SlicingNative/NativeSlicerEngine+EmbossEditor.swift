import CoreModel
import NativeBridge
import SlicingAPI

// EmbossEditor of the Android version's NativeSlicerEngine.kt, with the
// file-level helpers of the Kotlin file the text and SVG tools use.
extension NativeSlicerEngine: EmbossEditor {
    public func describeFonts(paths: [String]) async -> [FontFace] {
        await thread.perform {
            ((try? NativeBindings.describeFonts(paths: paths)) ?? []).map { face in
                FontFace(
                    path: face.path,
                    index: Int(face.index),
                    family: face.family,
                    subfamily: face.subfamily,
                    weight: Int(face.weight),
                    italic: face.italic,
                    ascent: Int(face.ascent)
                )
            }
        }
    }

    public func createText(
        plate: [PlacedModel],
        placement: EmbossPlacement,
        type: VolumeType,
        text: String,
        style: TextStyle,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.createText(
                plate: nativePlate(plate),
                placement: nativeEmbossPlacement(placement),
                type: NativeVolumeType(rawValue: Int64(type.ordinal)) ?? .part,
                text: text,
                style: style.toNative(),
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func updateText(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        text: String,
        style: TextStyle,
        placement: Transform3?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.updateText(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                text: text,
                style: style.toNative(),
                matrix: placement?.columns ?? [],
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func createSvg(
        plate: [PlacedModel],
        placement: EmbossPlacement,
        type: VolumeType,
        svg: ModelPath,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.createSvg(
                plate: nativePlate(plate),
                placement: nativeEmbossPlacement(placement),
                type: NativeVolumeType(rawValue: Int64(type.ordinal)) ?? .part,
                svgPath: svg.value,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func updateSvg(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        depth: Double,
        useSurface: Bool,
        svg: ModelPath?,
        placement: Transform3?,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.updateSvg(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                depth: depth,
                useSurface: useSurface,
                svgPath: svg?.value ?? "",
                matrix: placement?.columns ?? [],
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func transformEmboss(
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
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            var native = NativeEmbossTransform()
            native.rotate = transform.rotate
            native.move = transform.move
            native.cameraPosition = nativeVector(transform.cameraPosition)
            native.cameraForward = nativeVector(transform.cameraForward)
            native.perspective = transform.perspective
            native.keepUp = transform.keepUp
            native.scale = nativeVector(transform.scale)
            native.mirror = Int32(transform.mirror?.ordinal ?? -1)
            return try NativeBindings.transformEmboss(
                plate: nativePlate(plate),
                objectIndex: index,
                instanceIndex: instance,
                volumeIndex: volume,
                transform: native,
                text: text,
                style: style.toNative(),
                reEmboss: reEmboss,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func previewSvg(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        picture: ScenePath,
        maxSize: Int,
        profiles: SlicingProfileSelection
    ) async -> SvgPreviewOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let preview = try NativeBindings.previewSvg(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                pngPath: picture.value,
                maxSizePx: Int32(maxSize),
                profiles: nativeProfiles(profiles)
            )
            if preview.status != .success {
                return .failure(.init(message: preview.message.ifBlank("The SVG can't be shown")))
            }
            return .success(.init(preview: SvgPreview(
                picture: picture,
                width: Int(preview.width),
                height: Int(preview.height),
                svgPath: preview.svgPath,
                warnings: preview.warnings.map { SvgWarning(text: $0.text.toText(), unsupported: $0.unsupported.map { $0.toText() }) },
                points: preview.points
            )))
        }
    }

    public func editSvgFile(
        plate: [PlacedModel],
        index: Int,
        volume: Int,
        edit: SvgFileEdit,
        path: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.editSvgFile(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                edit: NativeSvgFileEdit(rawValue: Int64(edit.ordinal)) ?? .forgetPath,
                path: path,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func renameTextStyle(
        plate: [PlacedModel],
        index: Int,
        oldName: String,
        newName: String,
        profiles: SlicingProfileSelection,
        prefix: ScenePath
    ) async -> ModelLoadOutcome {
        await emboss { () throws(NativeEngineError) in
            try NativeBindings.renameTextStyle(
                plate: nativePlate(plate),
                objectIndex: index,
                oldName: oldName,
                newName: newName,
                profiles: nativeProfiles(profiles),
                outputPrefix: prefix.value
            )
        }
    }

    public func textStyles() async -> TextStylesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.loadTextStyles().toOutcome()
        }
    }

    public func storeTextStyles(styles: [TextStyle], active: Int?) async -> TextStylesOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try NativeBindings.storeTextStyles(styles: styles.map { $0.toNative() }, active: Int64(active ?? -1)).toOutcome()
        }
    }
}

extension NativeTextStyles {
    fileprivate func toOutcome() -> TextStylesOutcome {
        if status != .success { return .failure(.init(message: message.ifBlank("OrcaSlicer could not keep the text styles"))) }
        return .success(.init(stored: StoredTextStyles(styles: styles.map { $0.toStyle() }, active: active >= 0 ? Int(active) : nil)))
    }
}

extension NativeSlicerEngine {
    public func describeEmboss(plate: [PlacedModel], index: Int, volume: Int, profiles: SlicingProfileSelection) async -> EmbossVolumeOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            let described = try NativeBindings.describeEmboss(
                plate: nativePlate(plate),
                objectIndex: index,
                volumeIndex: volume,
                profiles: nativeProfiles(profiles)
            )
            let kind: EmbossKind? = switch described.kind {
            case embossText: .text
            case embossSvg: .svg
            default: nil
            }
            guard described.status == .success, let kind else {
                return .failure(.init(message: described.message.ifBlank("The volume is neither text nor SVG")))
            }
            return .success(.init(volume: EmbossVolume(
                kind: kind,
                text: described.text,
                style: described.style.toStyle(),
                svgName: described.svgName,
                svgReloadable: described.svgReloadable,
                width: described.width,
                height: described.height,
                type: VolumeType.allCases[Int(described.type.rawValue)],
                onlyPart: described.onlyPart,
                scaleHeight: described.scaleHeight,
                scaleDepth: described.scaleDepth,
                scaleWidth: described.scaleWidth,
                fix: described.fix.count == 16 ? Transform3(columns: described.fix) : nil
            )))
        }
    }

    /// A text or SVG edit, once the engine is ready.
    private func emboss(_ call: @escaping @Sendable () throws(NativeEngineError) -> NativeImportedModels) async -> ModelLoadOutcome {
        await whenReady({ .failure(.init(message: $0)) }) { () throws(NativeEngineError) in
            try call().toOutcome()
        }
    }
}


extension TextStyle {
    /// NativeTextStyle as native_bridge.cpp's to_text_style() reads Kotlin's,
    /// whose NaN numbers are unset.
    fileprivate func toNative() -> NativeTextStyle {
        var native = NativeTextStyle()
        native.name = name
        native.fontPath = fontPath
        native.sizeInMm = sizeInMm
        native.perGlyph = perGlyph
        native.horizontalAlign = Int32(horizontalAlign.ordinal)
        native.verticalAlign = Int32(verticalAlign.ordinal)
        native.charGap = charGap.map { Int32($0) }
        native.lineGap = lineGap.map { Int32($0) }
        native.boldness = boldness?.orNull()
        native.skew = skew?.orNull()
        native.collectionNumber = collectionNumber.map { Int32($0) }
        native.family = family
        native.faceName = faceName
        native.style = style
        native.weight = weight
        native.depth = depth
        native.useSurface = useSurface
        native.angle = angle?.orNull()
        native.distance = distance?.orNull()
        return native
    }
}

extension Double {
    fileprivate func orNull() -> Double? { isNaN ? nil : self }
}

extension NativeTextStyle {
    fileprivate func toStyle() -> TextStyle {
        TextStyle(
            name: name,
            fontPath: fontPath,
            sizeInMm: sizeInMm,
            perGlyph: perGlyph,
            horizontalAlign: TextHorizontalAlign.allCases.getOrNull(Int(horizontalAlign)) ?? .center,
            verticalAlign: TextVerticalAlign.allCases.getOrNull(Int(verticalAlign)) ?? .center,
            charGap: charGap.map { Int($0) },
            lineGap: lineGap.map { Int($0) },
            boldness: boldness?.orNull(),
            skew: skew?.orNull(),
            collectionNumber: collectionNumber.map { Int($0) },
            family: family,
            faceName: faceName,
            style: style,
            weight: weight,
            depth: depth,
            useSurface: useSurface,
            angle: angle?.orNull(),
            distance: distance?.orNull()
        )
    }
}

/// EmbossPlacement as the bridge takes it (to_placement() of
/// native_bridge.cpp): empty arrays for what it leaves out.
private func nativeEmbossPlacement(_ placement: EmbossPlacement) -> NativeEmbossPlacement {
    var native = NativeEmbossPlacement()
    native.objectIndex = Int32(placement.objectIndex)
    native.instanceIndex = Int32(placement.instanceIndex)
    native.position = nativeVector(placement.position)
    native.normal = nativeVector(placement.normal)
    native.bedPoint = nativePoint(placement.bedPoint)
    return native
}


/// EMBOSS_TEXT and EMBOSS_SVG of the Kotlin file: EmbossKind of orca_engine_adapter.hpp.
private let embossText = NativeEmbossKind.text
private let embossSvg = NativeEmbossKind.svg

// Port of :domain preferences/ColorPickerTest.kt of the Android version.

import CoreModel
import Domain
import Testing

/// The colour model of ColorPickerDialog, after OrcaSlicer's colorpicker.test.js.
@Suite struct ColorPickerTests {
    private func gradient(_ colors: String...) -> ColorSelection { ColorSelection(type: .gradient, colors: colors) }

    @Test func completeRgbOrRgbaHexAcceptsMixedCaseAndRejectsPartialInput() throws {
        #expect(ColorPickerModel.parseHex("#Ab12cD80") == ColorBytes(red: 171, green: 18, blue: 205, alpha: 128))
        for hex in ["", "123456", "#123", "#1234567", "#123456789", "#12345Z", "#123456GG", " #123456", nil] as [String?] {
            #expect(ColorPickerModel.parseHex(hex) == nil, "\(hex ?? "nil")")
        }
        #expect(ColorPickerModel.toHex(try #require(ColorPickerModel.parseHex("#0a0b0c"))) == "#0A0B0CFF")
    }

    @Test func hslConversionKeepsPrimaryChannelsAndHueWrapsAt360() {
        for rgb in [[255, 0, 0], [0, 255, 0], [0, 0, 255], [128, 128, 128], [37, 129, 240]] {
            #expect(ColorPickerModel.hslToRgb(ColorPickerModel.rgbToHsl(rgb[0], rgb[1], rgb[2])) == rgb)
        }
        #expect(ColorPickerModel.hslToRgb(360.0, 100.0, 50.0) == [255, 0, 0])
    }

    @Test func optionsWithoutAlphaOrGradientRejectThemAndMakeColoursOpaque() throws {
        let state = try #require(ColorPickerState.create(ColorPickerOptions(maxGradientColors: 2)))
        #expect(state.applySelection(gradient("#FF000080", "#0000FF20")) == nil)
        #expect(state.setMode(.gradient) == nil)
        #expect(state.setAlphaPercent(20.0) == nil)
        let opaque = try #require(
            ColorPickerState.create(ColorPickerOptions(allowGradient: true, maxGradientColors: 2), gradient("#FF000080", "#0000FF20"))
        )
        #expect(opaque.exportSelection() == gradient("#FF0000FF", "#0000FFFF"))
    }

    @Test func gradientEditsKeepOrderAndTheUntouchedAlpha() throws {
        var state = try #require(
            ColorPickerState.create(ColorPickerOptions(allowGradient: true, allowAlpha: true, maxGradientColors: 2), gradient("#FF000001", "#0000FF80"))
        )
        state.active = 0
        state = try #require(state.setRgb([0.0, 255.0, 0.0]))
        state.active = 1
        state = try #require(state.setHex("#112233"))
        #expect(state.exportSelection() == gradient("#00FF0001", "#11223380"))
        #expect(try #require(state.setAlphaPercent(0.0)?.exportSelection()).colors[1] == "#11223300")
    }

    @Test func addingAGradientColourTurnsTheSelectedOne75DegreesAndKeepsTheLimits() throws {
        var state = try #require(
            ColorPickerState.create(ColorPickerOptions(allowGradient: true, allowAlpha: true, maxGradientColors: 4), gradient("#FF000080", "#0000FFFF"))
        )
        #expect(state.removeGradientColor() == nil)
        state = try #require(state.addGradientColor())
        #expect(state.exportSelection()?.colors == ["#FF000080", "#BFFF0080", "#0000FFFF"])
        #expect(state.active == 1)
        state.active = 2
        state = try #require(state.addGradientColor())
        #expect(state.active == 3)
        #expect(state.addGradientColor() == nil)
        let solid = try #require(
            ColorPickerState.create(ColorPickerOptions(allowGradient: true, allowAlpha: true, maxGradientColors: 2), ColorSelection.solid("#FF000080"))
        )
        #expect(solid.setMode(.gradient)?.exportSelection()?.colors == ["#FF000080", "#BFFF0080"])
    }

    @Test func aFilamentKeepsRgbSpellingForOpaqueColoursAndRgbaForTranslucentOnes() throws {
        let result = FilamentColorPicker.result(gradient("#FF000080", "#00FF00FF"))
        #expect(result == FilamentColorPickerValue(colors: ["#FF000080", "#00FF00"], gradient: true))
        var presets = Presets(
            selection: SlicingProfileSelection(printer: ProfileId(""), filament: ProfileId(""), process: ProfileId("")),
            setupRequired: false,
            printers: [],
            filaments: [],
            processes: [],
            nozzleDiameters: [],
            nozzleDiameter: ""
        )
        presets.filamentColors = ["#112233", "#FF0000"]
        presets.filamentMultiColors = ["#112233", "#FF0000 #00FF00"]
        presets.filamentColorTypes = ["1", "1"]
        // A Bambu multi-colour filament (two colours, not a gradient) is more than the picker shows.
        let multi = FilamentColorPicker.value(presets, 1)
        #expect(FilamentColorPicker.selection(multi) == nil)
        let initial = FilamentColorPicker.initial(multi)
        #expect(initial == ColorSelection.solid("#FF0000FF"))
        #expect(!FilamentColorPicker.changed(initial, ColorSelection.solid("#ff0000")))
        #expect(FilamentColorPicker.changed(initial, ColorSelection.solid("#FF000080")))
        #expect(try #require(FilamentSwatch.of(presets, 1)).colors.count == 2)
        #expect(!(try #require(FilamentSwatch.of(presets, 1)).gradient))
    }

    @Test func favoritesAreKeptAsOrcaSlicerDumpsThemAndReadBack() {
        let favorites = [ColorSelection.solid("#ABCDEF80"), gradient("#FFFFFF00", "#00000010")]
        let json = ColorPickerFavorites.toJson(favorites)
        #expect(json == ##"[{"colors":["#ABCDEF80"],"type":"solid"},{"colors":["#FFFFFF00","#00000010"],"type":"gradient"}]"##)
        #expect(ColorPickerFavorites.fromJson(json) == favorites)
        #expect(ColorPickerFavorites.fromJson(##"[{"colors":["#12"],"type":"solid"}]"##) == nil)
        #expect(ColorPickerFavorites.fromJson("not json") == nil)
        #expect(ColorPickerFavorites.validate(Array(repeating: ColorSelection.solid("#000000"), count: 25)) == nil)
        #expect(ColorPickerFavorites.legacyColor("1,2,3,127") == ColorSelection.solid("#0102037F"))
        #expect(ColorPickerFavorites.legacyColor("1,2,3,256") == nil)
        #expect(ColorPickerFavorites.legacyColor("1,2,3") == nil)
        #expect(ColorPickerFavorites.legacyColor("#a0b0c0") != nil)
    }
}

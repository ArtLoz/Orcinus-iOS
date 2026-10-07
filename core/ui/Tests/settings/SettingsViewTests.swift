import CoreModel
import Testing
@testable import CoreUI

@Suite struct SettingsViewTests {
    @Test func aLineShowsWhenItsFirstOptionIsInTheModeAndTheTabDidNotHideIt() {
        let view = self.view(.simple, state("wall_loops"), state("seam_gap"), state("spiral_mode_smooth", visible: false))

        #expect(view.isVisible(line("wall_loops")))
        // An advanced setting in simple mode.
        #expect(!view.isVisible(line("seam_gap")))
        #expect(!view.isVisible(line("spiral_mode_smooth")))
        #expect(self.view(.advanced, state("seam_gap")).isVisible(line("seam_gap")))
        // A setting the preset does not have.
        #expect(!view.isVisible(line("unknown")))
    }

    @Test func aLineOfSeveralOptionsShowsUnlessTheTabHidOneOfThem() {
        let speeds = SettingsLine(
            label: "Overhang speed",
            options: [option("overhang_1_4_speed"), option("overhang_2_4_speed")]
        )

        #expect(view(.simple, state("overhang_1_4_speed"), state("overhang_2_4_speed")).isVisible(speeds))
        #expect(!view(.simple, state("overhang_1_4_speed"), state("overhang_2_4_speed", visible: false)).isVisible(speeds))
    }

    @Test func oneValueOfAVectorSettingIsItsOwnOption() throws {
        let line = SettingsLine(label: "Length", options: [option("retraction_length", index: 0)])
        let view = self.view(.simple, state("retraction_length#0", key: "retraction_length"))

        #expect(view.isVisible(line))
        let first = try #require(line.options.first)
        #expect(view.state(first)?.value == "1")
    }

    @Test func groupsAndPagesShowWhenTheyHaveAVisibleLineOtherThanASeparator() {
        let hidden = SettingsGroup(title: "Special mode", icon: "param_special", lines: [line("spiral_mode_smooth"), SettingsLine(separator: true)])
        let shown = SettingsGroup(title: "Walls", icon: "param_wall", lines: [line("wall_loops")])
        let view = self.view(.simple, state("wall_loops"), state("spiral_mode_smooth", visible: false))

        #expect(!view.isVisible(hidden))
        #expect(view.isVisible(shown))
        #expect(!view.isVisible(page("Others", hidden)))
        #expect(view.isVisible(page("Strength", hidden, shown)))
    }

    @Test func aLineOfAWidgetAloneShows() {
        let bed = SettingsLine(label: "Printable space", widget: .bedShape)

        #expect(view(.simple).isVisible(bed))
    }

    @Test func theVisiblePagesAreTheOnesOfTheEditedPreset() {
        let walls = page("Strength", SettingsGroup(title: "Walls", icon: "param_wall", lines: [line("wall_loops")]))
        let special = page("Others", SettingsGroup(title: "Special mode", icon: "param_special", lines: [line("spiral_mode_smooth")]))
        let view = self.view(.simple, state("wall_loops"), state("spiral_mode_smooth", visible: false), pages: [walls, special])

        #expect(view.visiblePages == [walls])
    }

    @Test func labelsTakeTheColourTabDecorateGivesThem() {
        let view = self.view(.simple)

        #expect(view.labelColor(state("wall_loops")) == .system)
        #expect(view.labelColor(state("wall_loops", modified: true, system: false)) == .modified)
        #expect(view.labelColor(state("wall_loops", system: false)) == .default)
        // A modified value that equals the parent's keeps the system colour.
        #expect(view.labelColor(state("wall_loops", modified: true)) == .system)
        #expect(self.view(.simple, default: true).labelColor(state("wall_loops")) == .default)
    }

    @Test func fieldsFollowOptionsGroupBuildFieldAndTheTabsEntriesReplaceTheDefinitions() {
        let choices = [SettingChoice(value: "default", label: "Default"), SettingChoice(value: "grid", label: "Grid")]

        #expect(SettingsView.fieldKind(definition("spiral_mode", .bool), state("spiral_mode")) == .checkBox)
        #expect(SettingsView.fieldKind(definition("layer_height", .float), state("layer_height")) == .number)
        #expect(SettingsView.fieldKind(definition("seam_position", .enum), state("seam_position")) == .choice)
        #expect(
            SettingsView.fieldKind(definition("support_top_z_distance", .float, .floatEnumOpen), state("support_top_z_distance"))
                == .openChoice
        )
        #expect(
            SettingsView.fieldKind(definition("support_filament", .int, .intEnumOpen), state("support_filament", choices: choices))
                == .choice
        )
        #expect(SettingsView.fieldKind(definition("post_process", .strings), state("post_process")) == .text)
        #expect(SettingsView.fieldKind(definition("printable_area", .points), state("printable_area")) == .point)
        #expect(
            SettingsView.fieldKind(definition("filament_colour", .strings, .color), state("filament_colour")) == .color
        )
        #expect(
            SettingsView.fieldKind(definition("cooling_tube_length", .float, .legend), state("cooling_tube_length")) == .legend
        )
        #expect(view(.simple).choices(definition("support_style", .enum), state("support_style", choices: choices)) == choices)
    }

    @Test func anOptionTakesTheLabelItsLineGaveItAndSpansTheWidthWhenEitherSaysSo() {
        let definition = self.definition("bed_custom_texture", .string)
        let named = option("bed_custom_texture", label: "Texture")
        let view = self.view(.simple)
        var fullWidth = named
        fullWidth.fullWidth = true
        var multiline = named
        multiline.multiline = true

        #expect(view.label(definition, named) == "Texture")
        #expect(view.label(definition, option("bed_custom_texture")) == "bed_custom_texture")
        #expect(SettingsView.isFullWidth(definition, fullWidth, .text))
        #expect(SettingsView.isFullWidth(definition, multiline, .text))
        #expect(!SettingsView.isFullWidth(definition, named, .text))
    }

    private func view(
        _ mode: SettingsMode,
        _ states: SettingState...,
        default isDefault: Bool = false,
        pages: [SettingsPage] = []
    ) -> SettingsView {
        SettingsView(
            SettingsTab(
                kind: .print,
                definitions: LinkedHashMap(
                    [
                        definition("wall_loops", .int),
                        definition("seam_gap", .floatOrPercent, mode: .advanced),
                        definition("spiral_mode_smooth", .bool),
                        definition("overhang_1_4_speed", .floatOrPercent),
                        definition("overhang_2_4_speed", .floatOrPercent),
                        definition("retraction_length", .floats),
                    ].map { ($0.key, $0) }
                )
            ),
            PresetSettings(
                kind: .print,
                preset: "0.20mm Standard",
                label: "0.20mm Standard",
                dirty: false,
                isDefault: isDefault,
                isSystem: !isDefault,
                hasParent: true,
                canDelete: false,
                mode: mode,
                pages: pages,
                activePage: pages.first?.title ?? "",
                settings: states,
                saveName: "0.20mm Standard",
                saveNameCopySuffix: true
            )
        )
    }

    private func line(_ key: String) -> SettingsLine {
        SettingsLine(options: [option(key)])
    }

    private func option(_ key: String, index: Int = -1, label: String = "") -> SettingsLineOption {
        SettingsLineOption(id: index < 0 ? key : "\(key)#\(index)", key: key, index: index, label: label)
    }

    private func page(_ title: String, _ groups: SettingsGroup...) -> SettingsPage {
        SettingsPage(title: title, label: [OrcaText(msgid: title)], icon: "custom-gcode_\(title)", groups: groups)
    }

    private func state(
        _ id: String,
        key: String? = nil,
        modified: Bool = false,
        system: Bool = true,
        visible: Bool = true,
        choices: [SettingChoice]? = nil
    ) -> SettingState {
        SettingState(id: id, key: key ?? id, value: "1", modified: modified, system: system, enabled: true, visible: visible, choices: choices)
    }

    private func definition(
        _ key: String,
        _ type: SettingType,
        _ control: SettingControl = .default,
        mode: SettingsMode = .simple
    ) -> SettingDefinition {
        SettingDefinition(
            key: key,
            type: type,
            label: key,
            sidetext: "",
            category: "",
            mode: mode,
            control: control,
            enumValues: [],
            enumLabels: [],
            multiline: false,
            fullWidth: false,
            isCode: false,
            height: -1
        )
    }
}

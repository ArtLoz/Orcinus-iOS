// Port of :domain plate/SupportThresholdAngleTest.kt of the Android version.

import CoreModel
@testable import Domain
import Testing

@Suite struct SupportThresholdAngleTests {
    @Test func theSupportPaintingHighlightsFromTheThresholdAngleOfAutoSupportsTheObjectSettingsOverTheProcessOnes() {
        let plate = plateWith(("enable_support", "1"), ("support_type", "tree(auto)"), ("support_threshold_angle", "30"))
        #expect(plate.supportThresholdAngle(cube()) == 30)
        #expect(plate.supportThresholdAngle(cube(("support_threshold_angle", "45"))) == 45)
        // is_auto(): manual supports, or none, highlight nothing.
        #expect(plate.supportThresholdAngle(cube(("support_type", "normal(manual)"))) == 0)
        #expect(plate.supportThresholdAngle(cube(("enable_support", "0"))) == 0)
        #expect(plateWith(("enable_support", "0"), ("support_type", "normal(auto)")).supportThresholdAngle(cube()) == 0)
        #expect(
            plateWith(("enable_support", "0"), ("support_threshold_angle", "20"))
                .supportThresholdAngle(cube(("enable_support", "1"), ("support_type", "normal(auto)"))) == 20
        )
    }

    private func cube(_ settings: (String, String)...) -> PlateObject {
        .calibrationCube(PlateObject.CalibrationCube(instances: [], settings: ModelSettings(LinkedHashMap(settings))))
    }

    private func plateWith(_ values: (String, String)...) -> PlateState {
        let process = PresetSettings(
            kind: .print,
            preset: "process",
            label: "process",
            dirty: false,
            isDefault: false,
            isSystem: true,
            hasParent: false,
            canDelete: false,
            mode: .simple,
            pages: [],
            activePage: "",
            settings: values.map { key, value in
                SettingState(id: key, key: key, value: value, modified: false, system: true, enabled: true, visible: true)
            },
            saveName: "process",
            saveNameCopySuffix: true
        )
        var state = PlateState()
        state.settingsTabs[.print] = SettingsTabState(kind: .print, settings: process)
        return state
    }
}

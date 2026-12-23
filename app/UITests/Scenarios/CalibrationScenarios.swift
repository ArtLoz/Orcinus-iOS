import XCTest

/// The Calibration menu (rows 171–176 of the status table, stage M6): each
/// test starts a project of its own with OrcaSlicer's model and the changes
/// it makes to the presets, which the scenario checks on the plate and in the
/// sliced G-code; "New Project" then lists the presets' changes, and Discard
/// takes them back. The tests run on the Setup Wizard's Klipper printer with
/// its 0.4 mm nozzle; the G-code's times and amounts belong to level G and
/// are only reported.
final class CalibrationScenarios: M7ScenarioCase {
    /// Landscape where the runner's environment asks for it, as the plate's
    /// scenarios do (PLATE_SCENARIOS_LANDSCAPE): a tablet's sidebar then docks.
    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run { XCUIDevice.shared.orientation = PlateScenarioCase.orientation }
    }

    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        try await super.tearDown()
    }

    /// Row 171: the Calibration menu with every test in Orca's order, and the
    /// temperature tower: the sheet's filament types fill in their
    /// temperatures; ABS/ASA starts "Nozzle temperature test" with the tower
    /// cut to 270–230 °C in the middle of the plate, nothing to undo; the
    /// slice steps the nozzle temperature down by 5 °C every 10 mm.
    @MainActor
    func testTheMenuAndTheTemperatureTower() throws {
        let steps = M7Steps(self)
        steps.calLaunch()
        let items = steps.calMenuItems(shot: "171-1-menu")
        print("MC 171 menu \(items)")
        XCTAssertEqual(items.map(\.0), calMenuOrder, "The tests in Orca's order")
        XCTAssertTrue(items.allSatisfy(\.1), "Every test is ported: \(items)")

        steps.calOpen("Temperature")
        XCTAssertTrue(steps.app.staticTexts["Temperature calibration"].waitForExistence(timeout: 10), "The temperature sheet opens")
        for type in ["PLA", "ABS/ASA", "PETG", "PCTG", "TPU", "PA-CF", "PET-CF", "Custom"] {
            XCTAssertTrue(steps.app.buttons[type].exists, "The filament type \(type)")
        }
        XCTAssertEqual(steps.calValue("Start temp:"), "230")
        XCTAssertEqual(steps.calValue("End temp:"), "190")
        steps.app.buttons["ABS/ASA"].tap()
        XCTAssertEqual(steps.calValue("Start temp:"), "270")
        XCTAssertEqual(steps.calValue("End temp:"), "230")
        XCTAssertEqual(steps.calValue("Temp step:"), "5")
        steps.shot("171-2-sheet-abs")
        steps.calOK()

        steps.calWaitForTest("Nozzle temperature test")
        let info = steps.calObjectInfo()
        print("MC 171 object \(info)")
        XCTAssertEqual(info.name, "temperature_tower.drc")
        steps.calAssertSize(info.size, [44.5, 10, 90])
        XCTAssertFalse(steps.app.buttons["Undo"].isEnabled, "A new project: nothing to undo")
        steps.shot("171-3-tower")

        steps.slicePlate(timeout: 600)
        XCTAssertEqual(steps.layerRange(), "1–450", "90 mm in layers of 0.2 mm")
        steps.shot("171-4-sliced")
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let temperatures = calTemperatureSteps(gcode)
        print("MC 171 nozzle temperatures by layer \(temperatures)")
        XCTAssertEqual(temperatures.first?.temperature, 270, "The tower starts at 270 °C")
        XCTAssertEqual(temperatures.map(\.temperature), Array(stride(from: 270, through: 230, by: -5)), "Down by 5 °C a block")
        steps.calDiscardPresetChanges(listing: "270", shot: "171-5-preset-changes")
    }

    /// Row 172: the sheet of a start, an end and a step with Orca's values for
    /// the max flowrate, the retraction and the VFA tests; each starts its
    /// project with Orca's model cut to the range, and its slice steps the
    /// outer wall's speed, or the retraction, as the layers go.
    @MainActor
    func testMaxFlowrateRetractionAndVfa() throws {
        let steps = M7Steps(self)
        steps.calLaunch()

        // Max flowrate: 5 to 20 mm³/s by 0.5.
        steps.calOpen("Max flowrate")
        XCTAssertTrue(steps.app.staticTexts["Max volumetric speed test"].waitForExistence(timeout: 10), "The flowrate sheet opens")
        XCTAssertEqual(steps.calValue("Start volumetric speed:"), "5")
        XCTAssertEqual(steps.calValue("End volumetric speed:"), "20")
        XCTAssertEqual(steps.calValue("Step:"), "0.5")
        steps.shot("172-1-flowrate-sheet")
        steps.calOK()
        steps.calWaitForTest("Max volumetric speed test")
        var info = steps.calObjectInfo()
        print("MC 172 flowrate object \(info)")
        XCTAssertEqual(info.name, "SpeedTestStructure.drc")
        steps.calAssertSize(info.size, [180, 100, 32])
        steps.shot("172-2-flowrate-plate")
        steps.slicePlate(timeout: 600)
        XCTAssertEqual(steps.layerRange(), "1–101", "Layers of 0.32 mm")
        var speeds = calOuterWallSpeeds(try XCTUnwrap(PlateGcode.latest()))
        print("MC 172 flowrate outer wall speeds by layer \(speeds)")
        XCTAssertGreaterThan(speeds.count, 50, "An outer wall on every layer")
        // The speeds themselves belong to level G: they grow with the layers past the first.
        XCTAssertGreaterThan(speeds.last ?? 0, (speeds.dropFirst().first ?? 0) * 2, "From slow to fast")
        steps.shot("172-3-flowrate-sliced")
        steps.calDiscardPresetChanges()

        // Retraction: 0 to 2 mm by 0.1.
        steps.calOpen("Retraction")
        XCTAssertTrue(steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Start retraction length:'")).firstMatch.waitForExistence(timeout: 10), "The retraction sheet opens")
        XCTAssertEqual(steps.calValue("Start retraction length:"), "0")
        XCTAssertEqual(steps.calValue("End retraction length:"), "2")
        XCTAssertEqual(steps.calValue("Step:"), "0.1")
        steps.shot("172-4-retraction-sheet")
        steps.calOK()
        steps.calWaitForTest("Retraction")
        info = steps.calObjectInfo()
        print("MC 172 retraction object \(info)")
        XCTAssertEqual(info.name, "retraction_tower.drc")
        steps.calAssertSize(info.size, [40, 15, 21.4])
        steps.slicePlate(timeout: 600)
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let lengths = gcode.lines.filter { $0.hasPrefix("; Calib_Retraction_tower:") }
            .compactMap { $0.components(separatedBy: "length:").last.flatMap { Double($0) } }
        print("MC 172 retraction lengths \(Array(Set(lengths)).sorted())")
        XCTAssertEqual(lengths.first ?? -1, 0, accuracy: 0.001, "From no retraction")
        XCTAssertEqual(lengths.max() ?? -1, 2, accuracy: 0.11, "To 2 mm at the top")
        XCTAssertEqual(lengths, lengths.sorted(), "Longer as the tower goes up")
        steps.shot("172-5-retraction-sliced")
        steps.calDiscardPresetChanges(expectChanges: nil)

        // VFA: 40 to 200 mm/s by 10, 5 mm a speed.
        steps.calOpen("VFA")
        XCTAssertTrue(steps.app.staticTexts["VFA test"].waitForExistence(timeout: 10), "The VFA sheet opens")
        XCTAssertEqual(steps.calValue("Start speed:"), "40")
        XCTAssertEqual(steps.calValue("End speed:"), "200")
        XCTAssertEqual(steps.calValue("Step:"), "10")
        steps.calOK()
        steps.calWaitForTest("VFA test")
        info = steps.calObjectInfo()
        print("MC 172 vfa object \(info)")
        XCTAssertEqual(info.name, "vfa.drc")
        steps.calAssertSize(info.size, [112.88, 113.25, 85], accuracy: 0.02)
        steps.slicePlate(timeout: 900)
        speeds = calOuterWallSpeeds(try XCTUnwrap(PlateGcode.latest()))
        let distinct = speeds.reduce(into: [Double]()) { if $0.last != $1 { $0.append($1) } }
        print("MC 172 vfa outer wall speeds \(distinct), layers \(steps.layerRange() ?? "-")")
        XCTAssertGreaterThan(distinct.count, 10, "The outer wall speeds up every 5 mm: \(distinct)")
        steps.shot("172-6-vfa-sliced")
        steps.calDiscardPresetChanges()
    }

    /// Row 173: the PA sheet, its extruder type and method setting Orca's
    /// figures again; the lines start "Pressure Advance Test" with Orca's
    /// model, whose G-code sets the PA from 0 to 0.1; the tower is cut to a
    /// millimetre a step and sets 0.02 at 10 mm.
    @MainActor
    func testPressureAdvanceTowerAndLines() throws {
        let steps = M7Steps(self)
        steps.calLaunch()
        steps.calOpen("Pressure advance")
        XCTAssertTrue(steps.app.staticTexts["PA Calibration"].waitForExistence(timeout: 10), "The PA sheet opens")
        steps.app.buttons["DDE"].tap()
        steps.app.buttons["PA Tower"].tap()
        XCTAssertEqual(steps.calPA(), ["0", "0.1", "0.002"], "The tower's figures for a direct drive")
        steps.app.buttons["Bowden"].tap()
        XCTAssertEqual(steps.calPA(), ["0", "1", "0.02"], "A Bowden's")
        steps.shot("173-1-bowden")
        steps.app.buttons["DDE"].tap()
        steps.app.buttons["PA Line"].tap()
        XCTAssertEqual(steps.calPA(), ["0", "0.1", "0.002"], "The lines' figures")
        steps.shot("173-2-lines")
        steps.calOK()
        steps.calWaitForTest("Pressure Advance Test")
        var info = steps.calObjectInfo()
        print("MC 173 lines object \(info)")
        XCTAssertEqual(info.name, "pressure_advance_test.drc")
        steps.calAssertSize(info.size, [67.97, 14.27, 0.2], accuracy: 0.02)
        steps.slicePlate(timeout: 600)
        var advances = calPressureAdvances(try XCTUnwrap(PlateGcode.latest()))
        print("MC 173 lines PA \(advances.count): \(advances.prefix(3)) … \(advances.suffix(3))")
        XCTAssertGreaterThanOrEqual(advances.count, 51, "A PA for each line")
        XCTAssertEqual(advances.min() ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(advances.max() ?? -1, 0.1, accuracy: 0.0001)
        steps.shot("173-3-lines-sliced")
        steps.calDiscardPresetChanges(expectChanges: false)

        steps.calOpen("Pressure advance")
        XCTAssertTrue(steps.app.staticTexts["PA Calibration"].waitForExistence(timeout: 10))
        steps.app.buttons["PA Tower"].tap()
        steps.calOK()
        steps.calWaitForTest("Pressure Advance Test")
        info = steps.calObjectInfo()
        print("MC 173 tower object \(info)")
        XCTAssertEqual(info.name, "tower_with_seam.drc")
        XCTAssertEqual(info.size.last ?? 0, 50, accuracy: 1.01, "A millimetre a step of 0.002 up to 0.1")
        steps.shot("173-4-tower")
        steps.slicePlate(timeout: 600)
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let atTen = calPressureAdvance(gcode, atZ: 10)
        advances = calPressureAdvances(gcode)
        print("MC 173 tower PA at 10 mm \(atTen ?? -1), \(advances.count) commands up to \(advances.max() ?? -1)")
        // start + int(print_z) × step (GCode::process_layer): 0.02 at 10 mm, or the step
        // below where the layer's height falls a hair under 10 in floating point;
        // the G-code's own figures belong to level G.
        XCTAssertEqual(atTen ?? -1, 0.02, accuracy: 0.0021, "A step of 0.002 a millimetre: about 0.02 at 10 mm")
        steps.shot("173-5-tower-sliced")
        steps.calDiscardPresetChanges()
    }

    /// Row 174: the PA sheet's pattern: speeds without accelerations take the
    /// outer wall's acceleration, which Orca's notice tells; a handle each
    /// speed named after it; the slice prints a pattern on each. Five
    /// accelerations by five speeds fill more plates than one.
    @MainActor
    func testPressureAdvancePattern() throws {
        let steps = M7Steps(self)
        steps.calLaunch()
        steps.calOpen("Pressure advance")
        XCTAssertTrue(steps.app.staticTexts["PA Calibration"].waitForExistence(timeout: 10), "The PA sheet opens")
        steps.app.buttons["DDE"].tap()
        steps.app.buttons["PA Pattern"].tap()
        let figures = steps.calPA()
        XCTAssertEqual(figures, ["0", "0.08", "0.005"], "The pattern's figures")
        steps.calType("Accelerations:", "")
        steps.calType("Speeds:", "100,200")
        steps.shot("174-1-pattern-sheet")
        steps.calOK()
        let notice = steps.app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'No accelerations provided'")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 60), "Orca's notice of the acceleration taken")
        print("MC 174 notice \(notice.label)")
        steps.shot("174-2-notice")
        steps.app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last?.tap()
        steps.calWaitForTest("Pressure Advance Test")
        steps.showObjectList()
        let handles = steps.calRows(prefix: "pa_pattern_")
        print("MC 174 handles \(handles)")
        XCTAssertEqual(handles.count, 2, "A handle a speed")
        XCTAssertTrue(handles.first?.hasPrefix("pa_pattern_100_") == true && handles.last?.hasPrefix("pa_pattern_200_") == true, "Named after their speeds: \(handles)")
        steps.shot("174-3-handles")
        steps.closeSidebar()
        steps.slicePlate(timeout: 600)
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let advances = Set(calPressureAdvances(gcode))
        print("MC 174 layers \(steps.layerRange() ?? "-"), PA values \(advances.sorted())")
        XCTAssertEqual(steps.layerRange(), "1–4", "The pattern's 4 layers")
        XCTAssertEqual(advances.max() ?? -1, 0.08, accuracy: 0.0001, "Up to 0.08")
        steps.shot("174-4-sliced")
        steps.calDiscardPresetChanges()

        // Five accelerations by five speeds.
        steps.calOpen("Pressure advance")
        XCTAssertTrue(steps.app.staticTexts["PA Calibration"].waitForExistence(timeout: 10))
        steps.app.buttons["PA Pattern"].tap()
        steps.calType("Accelerations:", "1000,2000,3000,4000,5000")
        steps.calType("Speeds:", "100,150,200,250,300")
        steps.calOK()
        steps.calWaitForTest("Pressure Advance Test")
        let plates = steps.stripPlates().count
        XCTAssertGreaterThan(plates, 1, "The handles take more plates than one")
        // Each plate's handles, selected with Select All (⌘A) on it.
        var counts: [Int] = []
        for plate in 1...max(plates, 1) {
            steps.touch(steps.stripPlate(plate))
            steps.waitIdle()
            steps.app.typeKey(UITestRun.idleKey, modifierFlags: [])
            steps.app.typeKey("a", modifierFlags: .command)
            let selected = steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Number of currently selected objects: '")).firstMatch
            let single = steps.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: '")).firstMatch
            _ = steps.eventually(10) { selected.exists || single.exists }
            counts.append(selected.exists ? Int(selected.label.split(separator: " ").last ?? "") ?? 0 : (single.exists ? 1 : 0))
            steps.shot("174-5-plate-\(plate)")
        }
        print("MC 174 25 handles by plate \(counts)")
        XCTAssertEqual(counts.reduce(0, +), 25, "25 handles over \(plates) plates: \(counts)")
        // The second plate slices with its own handles' patterns.
        steps.touch(steps.stripPlate(2))
        steps.waitIdle()
        steps.slicePlate(timeout: 900)
        let second = try XCTUnwrap(PlateGcode.latest())
        print("MC 174 plate 2 \(second.url.lastPathComponent): layers \(steps.layerRange() ?? "-"), PA values \(Set(calPressureAdvances(second)).count)")
        XCTAssertTrue(second.url.lastPathComponent.contains("plate_2"), "The second plate's G-code: \(second.url.lastPathComponent)")
        steps.shot("174-6-plate-2-sliced")
        steps.calDiscardPresetChanges()
    }

    /// Row 175: the flow ratio sheet with its four tests and two patterns; YOLO
    /// with the monotonic top starts "Orca YOLO Flow Calibration" with its 11
    /// blocks around the centre, sliced into 10 layers up to 2 mm.
    @MainActor
    func testFlowRatio() throws {
        let steps = M7Steps(self)
        steps.calLaunch()
        steps.calOpen("Flow ratio")
        XCTAssertTrue(steps.app.staticTexts["Flow Ratio Calibration"].waitForExistence(timeout: 10), "The flow ratio sheet opens")
        for row in ["Pass 1 (Coarse)", "Pass 2 (Fine)", "YOLO (Recommended)", "YOLO (Perfectionist)", "Archimedean Chords", "Monotonic"] {
            XCTAssertTrue(steps.app.buttons[row].exists, "The sheet offers \(row)")
        }
        steps.app.buttons["YOLO (Recommended)"].tap()
        steps.app.buttons["Monotonic"].tap()
        XCTAssertTrue(steps.app.buttons["YOLO (Recommended)"].isSelected && steps.app.buttons["Monotonic"].isSelected, "The choices are taken")
        steps.shot("175-1-sheet")
        steps.calOK()
        steps.calWaitForTest("Orca YOLO Flow Calibration")
        steps.showObjectList()
        let blocks = steps.calRows(prefix: "flowrate_")
        print("MC 175 blocks \(blocks)")
        XCTAssertEqual(blocks.count, 11, "11 blocks")
        XCTAssertTrue(blocks.contains("flowrate_m0.05") && blocks.contains("flowrate_0.05"), "From -0.05 to 0.05: \(blocks)")
        steps.shot("175-2-blocks")
        steps.closeSidebar()
        steps.slicePlate(timeout: 600)
        XCTAssertEqual(steps.layerRange(), "1–10", "10 layers")
        let gcode = try XCTUnwrap(PlateGcode.latest())
        let top = gcode.lines.last { $0.hasPrefix(";Z:") }
        print("MC 175 top \(top ?? "-")")
        XCTAssertEqual(top.map(String.init), ";Z:2", "Up to 2 mm")
        steps.shot("175-3-sliced")
        steps.calDiscardPresetChanges()
    }

    /// Row 176: the Input Shaping submenu and Cornering read the printer: the
    /// Klipper hint and its seven shaper types; Fast Tower starts "Input
    /// shaping Frequency test", whose slice sets the shaper on every layer;
    /// the cornering's end of 25 warns of layer shifts, and SCV-V2 starts the
    /// "Cornering test" stepping the corner velocity from 1 to 25; the damping
    /// sheet starts at 30/30 Hz and 0.000–0.400.
    @MainActor
    func testInputShapingAndCornering() throws {
        let steps = M7Steps(self)
        let app = steps.app
        steps.calLaunch()
        steps.calOpen("Input Shaping", then: "Input Shaping Frequency")
        XCTAssertTrue(app.staticTexts["Input shaping Frequency test"].waitForExistence(timeout: 20), "The frequency sheet opens once the printer is read")
        XCTAssertTrue(app.staticTexts["Klipper version => 0.9.0"].exists, "Klipper's hint")
        let types = calChoiceRows(app, after: "Input shaper type", before: "Klipper version => 0.9.0")
        print("MC 176 shaper types \(types)")
        XCTAssertEqual(types.count, 7, "Klipper's seven shaper types")
        XCTAssertEqual(steps.calValue("X Start / End:"), "15")
        XCTAssertEqual(steps.calValue("X Start / End:", index: 1), "110")
        XCTAssertEqual(steps.calValue("Damp:"), "0.150")
        app.buttons["Fast Tower"].tap()
        steps.shot("176-1-frequency-sheet")
        steps.calOK()
        steps.calWaitForTest("Input shaping Frequency test")
        let info = steps.calObjectInfo()
        print("MC 176 frequency object \(info)")
        XCTAssertEqual(info.name, "fast_tower_test.drc")
        steps.slicePlate(timeout: 600)
        var gcode = try XCTUnwrap(PlateGcode.latest())
        let shapers = gcode.lines.filter { $0.hasPrefix("SET_INPUT_SHAPER") }
        print("MC 176 layers \(steps.layerRange() ?? "-"), \(shapers.count) shaper commands: \(shapers.prefix(2)) … \(shapers.suffix(1))")
        XCTAssertEqual(steps.layerRange(), "1–301", "301 layers up to 60 mm")
        XCTAssertEqual(shapers.count, 301, "The shaper set on every layer")
        // The first layer sets the damping (with the start's frequency), the others the frequency alone.
        XCTAssertTrue(shapers.prefix(2).contains { $0.contains("DAMPING_RATIO_X=0.15") }, "The damping on the first layer: \(shapers.prefix(2))")
        XCTAssertTrue(shapers.last?.contains("SHAPER_FREQ_X=110") == true, "Up to 110 Hz: \(shapers.last ?? "-")")
        steps.shot("176-2-frequency-sliced")
        steps.calDiscardPresetChanges()

        // Cornering: SCV-V2, from 1 to 25 mm/s, past the warning.
        steps.calOpen("Cornering")
        XCTAssertTrue(app.staticTexts["Cornering test"].waitForExistence(timeout: 20), "The cornering sheet opens")
        app.buttons["SCV-V2"].tap()
        steps.calType("Start:", "1")
        steps.calType("End:", "25")
        steps.shot("176-3-cornering-sheet")
        steps.calOK()
        let warning = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'High values may cause Layer shift'")).firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "The warning of layer shifts")
        XCTAssertTrue(warning.label.contains("(>20.000)"), "Above 20 mm/s: \(warning.label)")
        steps.shot("176-4-warning")
        app.alerts.buttons["OK"].firstMatch.tap()
        steps.calWaitForTest("Cornering test")
        XCTAssertEqual(steps.calObjectInfo().name, "SCV-V2.drc")
        steps.slicePlate(timeout: 900)
        gcode = try XCTUnwrap(PlateGcode.latest())
        let corners = gcode.lines.filter { $0.contains("SQUARE_CORNER_VELOCITY=") }
            .compactMap { $0.components(separatedBy: "SQUARE_CORNER_VELOCITY=").last.flatMap { Double($0.split(whereSeparator: { $0 == " " || $0 == ";" }).first ?? "") } }
        print("MC 176 cornering layers \(steps.layerRange() ?? "-"), \(corners.count) steps from \(corners.min() ?? -1) to \(corners.max() ?? -1)")
        XCTAssertEqual(steps.layerRange(), "1–501", "501 layers up to 100 mm")
        XCTAssertGreaterThanOrEqual(corners.count, 500, "A step on every layer")
        XCTAssertEqual(corners.min() ?? -1, 1, accuracy: 0.01)
        XCTAssertEqual(corners.max() ?? -1, 25, accuracy: 0.01)
        steps.shot("176-5-cornering-sliced")
        steps.calDiscardPresetChanges()

        // The damping sheet's figures.
        steps.calOpen("Input Shaping", then: "Input Shaping Damping/zeta factor")
        XCTAssertTrue(app.staticTexts["Input shaping Damp test"].waitForExistence(timeout: 20), "The damping sheet opens")
        XCTAssertEqual(steps.calValue("Frequency X / Y:"), "30")
        XCTAssertEqual(steps.calValue("Frequency X / Y:", index: 1), "30")
        XCTAssertEqual(steps.calValue("Damp (Start / End):"), "0.000")
        XCTAssertEqual(steps.calValue("Damp (Start / End):", index: 1), "0.400")
        steps.shot("176-6-damping-sheet")
        steps.calDismissSheet()
    }
}

/// The labels of the choice rows of a sheet between two of its texts.
@MainActor
func calChoiceRows(_ app: XCUIApplication, after title: String, before end: String) -> [String] {
    let top = app.staticTexts[title].frame.maxY
    let bottom = app.staticTexts[end].frame.minY
    let left = app.staticTexts[title].frame.minX - 20
    // The sheet's rows: the page under the sheet keeps its buttons in the tree, which a touch does not reach.
    return app.buttons.allElementsBoundByIndex
        .filter { $0.exists && $0.frame.minY > top && $0.frame.maxY < bottom && $0.frame.minX >= left && $0.isHittable }
        .map(\.label)
}

/// The speed of each layer's first outer wall move, in mm/s.
func calOuterWallSpeeds(_ gcode: PlateGcode) -> [Double] {
    var speeds: [Double] = []
    var layer = 0
    var taken = -1
    var outer = false
    var feed = 0.0
    for line in gcode.lines {
        if line.hasPrefix(";LAYER_CHANGE") { layer += 1 }
        if line.hasPrefix(";TYPE:") { outer = line == ";TYPE:Outer wall" }
        guard line.hasPrefix("G1 ") else { continue }
        let words = line.split(separator: ";").first?.split(separator: " ") ?? []
        if let f = words.first(where: { $0.hasPrefix("F") }).flatMap({ Double($0.dropFirst()) }) { feed = f }
        if outer, taken != layer, words.contains(where: { $0.hasPrefix("E") }), words.contains(where: { $0.hasPrefix("X") || $0.hasPrefix("Y") }) {
            speeds.append((feed / 60).rounded())
            taken = layer
        }
    }
    return speeds
}

/// The pressure advances the G-code sets (Klipper's SET_PRESSURE_ADVANCE ADVANCE=…), in order.
func calPressureAdvances(_ gcode: PlateGcode) -> [Double] {
    gcode.lines.compactMap { line in
        guard line.hasPrefix("SET_PRESSURE_ADVANCE"), let value = line.components(separatedBy: "ADVANCE=").last?.split(whereSeparator: { $0 == " " || $0 == ";" }).first else { return nil }
        return Double(value)
    }
}

/// The pressure advance set at the layer of height `z` (";Z:10").
func calPressureAdvance(_ gcode: PlateGcode, atZ z: Double) -> Double? {
    var current: Double?
    var inLayer = false
    for line in gcode.lines {
        if line.hasPrefix(";Z:") {
            if inLayer { break }
            inLayer = abs((Double(line.dropFirst(3)) ?? -1) - z) < 0.001
        }
        if line.hasPrefix("SET_PRESSURE_ADVANCE"), let value = line.components(separatedBy: "ADVANCE=").last?.split(whereSeparator: { $0 == " " || $0 == ";" }).first {
            current = Double(value)
        }
    }
    return inLayer ? current : nil
}

/// The items of the Calibration menu, in Orca's order (MainFrame).
let calMenuOrder = ["Temperature", "Max flowrate", "Pressure advance", "Flow ratio", "Retraction", "Cornering", "Input Shaping", "VFA", "Calibration Guide"]

/// The temperatures the nozzle is set to as the layers go, with the layer each starts on.
func calTemperatureSteps(_ gcode: PlateGcode) -> [(layer: Int, temperature: Int)] {
    var layer = 0
    var steps: [(layer: Int, temperature: Int)] = []
    for line in gcode.lines {
        if line.hasPrefix(";LAYER_CHANGE") { layer += 1 }
        guard line.hasPrefix("M104 ") || line.hasPrefix("M109 ") else { continue }
        // The end G-code's heater off is no step.
        guard let word = line.split(separator: ";").first?.split(separator: " ").first(where: { $0.hasPrefix("S") }), let value = Int(word.dropFirst()), value > 0 else { continue }
        if steps.last?.temperature != value { steps.append((layer, value)) }
    }
    return steps
}

extension M7Steps {
    /// The app on Prepare with the Klipper printer the tests run on, which a
    /// multicolour scenario that stopped half way may have left on the K2 Plus.
    func calLaunch() {
        launch()
        waitForTools()
        mcSelectPrinter(.klipper)
        keepOneFilament()
        closeSidebar()
    }

    /// The Calibration menu of the sidebar's title, open.
    func calOpenMenu() {
        calSidebarTop()
        let button = app.buttons["Calibration"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "The sidebar's title has the Calibration menu")
        wait("isEnabled == true", button, 30, "The Calibration menu is enabled on Prepare")
        button.tap()
        XCTAssertTrue(app.collectionViews.buttons["Temperature"].waitForExistence(timeout: 5), "The Calibration menu opens")
    }

    /// The items of the Calibration menu with whether each is enabled, the menu closed again.
    func calMenuItems(shot name: String? = nil) -> [(String, Bool)] {
        calOpenMenu()
        if let name { shot(name) }
        let items = calMenuOrder.compactMap { label -> (String, Bool, CGFloat)? in
            let item = app.collectionViews.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
            return item.exists ? (label, item.isEnabled, item.frame.minY) : nil
        }
        dismissMenu()
        return items.sorted { $0.2 < $1.2 }.map { ($0.0, $0.1) }
    }

    /// A test of the Calibration menu, or of its submenu `item` opens.
    func calOpen(_ item: String, then subitem: String? = nil) {
        waitIdle()
        calOpenMenu()
        // The menu's own item: the process settings have a "Retraction" too.
        let entry = app.collectionViews.buttons.matching(NSPredicate(format: "label == %@", item)).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "The Calibration menu has \(item)")
        entry.tap()
        if let subitem {
            let next = app.collectionViews.buttons.matching(NSPredicate(format: "label == %@", subitem)).firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 5), "\(item) offers \(subitem)")
            next.tap()
        }
        Thread.sleep(forTimeInterval: 1)
    }

    /// The text field in the row of the sheet's label `label` (its words,
    /// without the trailing space), or of the row under it where a pair of
    /// fields stands under its label (RangeFields).
    func calField(_ label: String, index: Int = 0) -> XCUIElement? {
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", label)).allElementsBoundByIndex.last { $0.exists }
        guard let text else { return nil }
        let row = text.frame
        // The sheet's own fields: those of the smallest scroll view that holds
        // the label (a tablet's page beside the sheet has fields in the same rows).
        let sheet = app.scrollViews.containing(NSPredicate(format: "label BEGINSWITH %@", label)).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.contains(CGPoint(x: row.midX, y: row.midY)) }
            .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        let all = (sheet?.textFields ?? app.textFields).allElementsBoundByIndex.filter(\.exists)
        var fields = all.filter { abs($0.frame.midY - row.midY) < 22 && $0.frame.minX >= row.minX }
        if fields.isEmpty {
            fields = all.filter { $0.frame.minY >= row.maxY - 2 && $0.frame.minY < row.maxY + 40 }
        }
        return fields.sorted { $0.frame.minX < $1.frame.minX }.m7Get(index)
    }

    /// The value of the field in the row of `label`.
    func calValue(_ label: String, index: Int = 0) -> String? {
        calField(label, index: index)?.value as? String
    }

    /// The field in the row of `label` given `text` in place of what it held.
    func calType(_ label: String, _ text: String, index: Int = 0) {
        guard let field = calRaise(label, index: index) else {
            XCTFail("The sheet has the field \(label)")
            return
        }
        // A touch at the field's end, where the text ends: a tablet's sheet
        // has fields XCUITest calls not hittable, which take no tap() then.
        // A field it calls hittable takes tap(), which finds the field's own point.
        let frame = field.frame
        let old = field.value as? String ?? ""
        let placeholder = field.placeholderValue ?? ""
        let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        // iPadOS 26 shows the number pad in a popover, which takes the first
        // touch outside it to close: the field before keeps the focus then.
        for _ in 0..<2 {
            if field.isHittable { field.tap() } else { touch(at: CGPoint(x: frame.maxX - 3, y: frame.midY)) }
            _ = focused.waitForExistence(timeout: 5)
            if let now = calField(label, index: index), focused.exists, abs(focused.frame.midY - now.frame.midY) < 8 { break }
        }
        Thread.sleep(forTimeInterval: 0.5)
        // The field is found again for each read: the keyboard coming up
        // changes the tree, where an element found by its index goes stale.
        let value = { self.calField(label, index: index)?.value as? String ?? "" }
        if text.isEmpty {
            // An empty field shows its placeholder as its value.
            if old != placeholder { app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2)) }
            return
        }
        for _ in 0..<3 where value() != text {
            let shown = value()
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: shown.count + 2) + text)
            eventually(2) { value() == text }
        }
        XCTAssertEqual(value(), text, "\(label) holds what was typed")
    }

    /// The field in the row of `label`, clear of the keyboard a field above it
    /// left up: a touch on a field the keyboard covers reaches the keyboard,
    /// and the field before keeps the focus and the text typed next. The
    /// sheet's list is pulled up, as the user scrolls it, until the field
    /// stands above the keyboard and the bar of suggestions over its keys,
    /// which XCUITest leaves out of the keyboard's frame.
    func calRaise(_ label: String, index: Int = 0) -> XCUIElement? {
        let keyboard = app.keyboards.firstMatch
        // The top of the keyboard's bar of suggestions.
        let top = { min(keyboard.frame.minY - 60, self.window.frame.height) }
        for _ in 0..<4 {
            guard let field = calField(label, index: index) else { return nil }
            guard keyboard.exists, field.frame.maxY > top() else { return field }
            print("MC \(label) under the keyboard: field \(field.frame), keyboard \(keyboard.frame)")
            // In the sheet's margin right of the field, clear of its fields and choices.
            let x = min(field.frame.maxX + 6, window.frame.width - 4)
            let origin = window.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: x, dy: top() - 20))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: top() - 220)), withVelocity: .default, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.5)
        }
        let field = calField(label, index: index)
        print("MC \(label) left under the keyboard: field \(field?.frame ?? .null), keyboard \(keyboard.frame)")
        return field
    }

    /// The PA sheet's start, end and step.
    func calPA() -> [String] {
        Thread.sleep(forTimeInterval: 0.5)
        return ["Start PA:", "End PA:", "PA step:"].map { calValue($0) ?? "-" }
    }

    /// The object list's rows whose names start with `prefix`, top to bottom.
    func calRows(prefix: String) -> [String] {
        let sidebarEnd = app.buttons["File"].frame.maxX
        return app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minX < sidebarEnd }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    /// The sheet that shows, let go: dragged down on a phone, touched beside on a larger window.
    func calDismissSheet() {
        if compact {
            let origin = window.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: window.frame.midX, dy: 80))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: window.frame.midX, dy: window.frame.height * 0.98)), withVelocity: .fast, thenHoldForDuration: 0)
        } else {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap()
        }
        Thread.sleep(forTimeInterval: 1)
    }

    /// The sheet's OK, at its bottom.
    func calOK() {
        let ok = app.buttons.matching(NSPredicate(format: "label == 'OK'")).allElementsBoundByIndex.last { $0.exists }
        XCTAssertNotNil(ok, "The sheet has OK")
        guard let ok else { return }
        // A keyboard left up by a field may cover OK: its Return first, then
        // the sheet's list pulled up until OK stands above the keyboard.
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists && ok.frame.maxY > keyboard.frame.minY {
            // (A tablet's keyboard may stand partly below the window, where its key takes no tap().)
            let enter = keyboard.buttons.matching(NSPredicate(format: "label IN {'Return', 'return', 'Done', 'done'}")).firstMatch
            if enter.exists && window.frame.contains(CGPoint(x: enter.frame.midX, y: enter.frame.midY)) { touch(enter) }
            Thread.sleep(forTimeInterval: 1)
        }
        // A sheet longer than the window has OK below its edge, as a keyboard may cover it.
        let limit = { keyboard.exists ? keyboard.frame.minY : self.window.frame.height - 20 }
        for _ in 0..<6 where ok.frame.maxY > limit() {
            let origin = window.coordinate(withNormalizedOffset: .zero)
            // In the sheet's margin right of OK, clear of its fields and choices.
            let x = min(ok.frame.maxX + 6, window.frame.width - 4)
            origin.withOffset(CGVector(dx: x, dy: limit() - 40))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: limit() - 240)), withVelocity: .default, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.5)
        }
        touch(ok)
        Thread.sleep(forTimeInterval: 1.5)
        // iPadOS 26 shows the number pad in a popover, which takes the first touch outside it to close;
        // the keyboard that then comes for the field moves the sheet from under the next.
        for _ in 0..<3 where window.frame.width >= 700 && !app.alerts.firstMatch.exists && ok.exists && ok.isHittable {
            touch(ok)
            Thread.sleep(forTimeInterval: 2)
        }
    }

    /// The test's project: its name in the sidebar's title, and its plate settled.
    func calWaitForTest(_ project: String) {
        // A test starts a new project: the presets' changes left by an earlier one are discarded.
        let presets = app.navigationBars["Creating a new project: unsaved changes"]
        if presets.waitForExistence(timeout: 3) {
            shot("presets-changed-before-the-test")
            app.buttons["Discard"].tap()
        }
        XCTAssertTrue(eventually(60) { calProjectTitle()?.hasSuffix(project) == true }, "The test's project \(project): \(calProjectTitle() ?? "-")")
        closeSidebar()
        waitIdle(timeout: 120)
    }

    /// The selected object's name and size, as its information on the canvas shows them.
    func calObjectInfo() -> (name: String?, size: [Double]) {
        closeSidebar()
        let name = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Object name: '")).firstMatch
        let size = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Size: '")).firstMatch
        _ = size.waitForExistence(timeout: 10)
        let words = size.exists ? size.label.dropFirst("Size: ".count).split(separator: " ") : []
        return (name.exists ? String(name.label.dropFirst("Object name: ".count)) : nil, words.compactMap { Double($0) })
    }

    func calAssertSize(_ size: [Double], _ expected: [Double], accuracy: Double = 0.011, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(size.count, expected.count, "The size \(size)", file: file, line: line)
        for (shown, wanted) in zip(size, expected) {
            XCTAssertEqual(shown, wanted, accuracy: accuracy, "The size \(size), not \(expected)", file: file, line: line)
        }
    }

    /// The sidebar open with its list at the top, where the project's title and
    /// File menu are: a test that selects many objects leaves the list scrolled
    /// down to them, where M7Steps' openSidebar() does not find the File menu.
    func calSidebarTop() {
        let file = app.buttons["File"]
        let expand = shown(.button, "Expand sidebar", timeout: 2)
        if !file.exists && expand.exists && expand.isHittable {
            touch(expand)
            Thread.sleep(forTimeInterval: 1)
        }
        for _ in 0..<15 where !(file.exists && file.isHittable) {
            dragSidebar(from: 0.3, to: 0.9)
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(file.exists, "The sidebar shows the project's File menu")
    }

    /// The project's name in the sidebar's title (M7Steps' projectTitle(), from the list's top).
    func calProjectTitle() -> String? {
        calSidebarTop()
        let icon = app.images["orca/open_project"]
        guard icon.exists else { return nil }
        let mark = icon.frame
        return app.staticTexts.allElementsBoundByIndex
            .first { $0.frame.minX >= mark.maxX && $0.frame.minX < mark.maxX + 24 && abs($0.frame.midY - mark.midY) < 10 && $0.frame.height < 30 && !$0.label.isEmpty }?
            .label
    }

    /// "New Project": the test's project is not saved, and the presets' changes
    /// the test made are listed (one of them showing `listing`) and discarded.
    /// A test that changes no preset (the PA lines, Plater::calib_pa) starts
    /// the new project without the question.
    func calDiscardPresetChanges(expectChanges: Bool? = true, listing: String? = nil, shot name: String? = nil) {
        if !app.buttons["Prepare"].isSelected { app.buttons["Prepare"].tap() }
        calSidebarTop()
        app.buttons["File"].tap()
        let newProject = app.buttons["New Project"]
        XCTAssertTrue(newProject.waitForExistence(timeout: 5), "The File menu opens")
        newProject.tap()
        let question = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The current project has unsaved changes'")).firstMatch
        if question.waitForExistence(timeout: 10) { app.buttons["No"].tap() }
        let presets = app.navigationBars["Creating a new project: unsaved changes"]
        let asked = presets.waitForExistence(timeout: expectChanges == false ? 5 : 15)
        // nil: the test's changes may all be the printer's own values already (the retraction's on the Klipper printer).
        if let expectChanges {
            XCTAssertEqual(asked, expectChanges, expectChanges ? "The presets' changes are asked about" : "No preset changed, nothing to ask about")
        }
        if !asked {
            print("MC no preset changed")
            XCTAssertTrue(app.staticTexts["Add a model to the plate"].waitForExistence(timeout: 20), "A new, empty project")
            return
        }
        // The dialog's own texts: those under its bar, within its width, that a touch reaches (not the page under it).
        let bar = presets.frame
        let texts = app.staticTexts.allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minY > bar.maxY && $0.frame.minX >= bar.minX - 1 && $0.frame.maxX <= bar.maxX + 1 && $0.isHittable }
            .map(\.label)
        print("MC preset changes \(texts)")
        if let listing {
            XCTAssertTrue(texts.contains { $0.contains(listing) }, "The changes list \(listing): \(texts)")
        }
        if let name { shot(name) }
        app.buttons["Discard"].tap()
        XCTAssertTrue(presets.waitForNonExistence(timeout: 10), "Discard closes the question")
        XCTAssertTrue(app.staticTexts["Add a model to the plate"].waitForExistence(timeout: 20), "A new, empty project")
    }
}

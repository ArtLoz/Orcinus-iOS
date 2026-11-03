import XCTest

/// The fields of numbers (OrcaTextField with a keyboard of numbers): what
/// is typed stays as typed. iOS's autocorrection, smart dashes and smart
/// quotes would turn "1--2" into "1—2" or a quote into a curly one; Android's
/// keyboards of numbers correct nothing.
final class NumberFieldScenarios: ToolScenarioCase {
    /// The Move window's X field, which keeps the text typed until Return
    /// (ImGui::InputDouble()): each text, typed on the keys of the software
    /// keyboard as a finger types it, shows as typed.
    @MainActor
    func testNumberFieldsKeepWhatIsTyped() throws {
        launchOnPrepare()
        resetViewMenu()
        addTestCube()
        tapToolbarButton("Move")
        let caption = app.staticTexts["Position"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "The Move window shows the position")
        let field = try XCTUnwrap(positionFields(caption).first, "The Move window has its X field")
        typeReplacing(field, "")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The keyboard comes up")
        print("NF keys \(keyboard.keys.allElementsBoundByIndex.map(\.label))")
        snapshot("number-field-keyboard")
        var shown: [String: String] = [:]
        for typed in ["1--2", "1-2", "0.1,0.2", "'3'", "\"4\"", "7 - 8"] {
            // The field emptied, then the keys touched one by one.
            let current = positionFields(caption).first?.value as? String ?? ""
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
            for character in typed {
                let label = character == " " ? "space" : String(character)
                let key = keyboard.keys.matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label)).firstMatch
                if key.exists {
                    key.tap()
                } else {
                    print("NF no key \(label)")
                    app.typeText(String(character))
                }
                Thread.sleep(forTimeInterval: 0.3)
            }
            settle(1)
            shown[typed] = positionFields(caption).first?.value as? String ?? "-"
            snapshot("number-field-\(shown.count)")
        }
        print("NF typed → shown \(shown)")
        for (typed, value) in shown {
            XCTAssertEqual(value, typed, "\(typed) stays as typed")
        }
    }
}

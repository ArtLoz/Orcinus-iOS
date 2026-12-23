import CoreModel
import CoreUI
import Testing

/// iOS: KBShortcutsDialog names the keys as OrcaSlicer does on a Mac.
@Suite struct AppleShortcutLabelTests {
    @Test func ctrlIsCommandAndAltIsOption() {
        #expect(appleShortcutLabel(.combo(ShortcutKeys.Combo(key: .s, ctrl: true, shift: true))) == "⌘+Shift+S")
        #expect(appleShortcutLabel(.combo(ShortcutKeys.Combo(key: .delete))) == "Del")
        #expect(appleShortcutLabel(.combo(ShortcutKeys.Combo(key: .space))) == "Space")
        #expect(appleShortcutLabel(.words(ShortcutKeys.Words(msgid: "Any arrow", prefix: OrcaKeyboardShortcuts.ctrl))) == "⌘+Any arrow")
        #expect(appleShortcutLabel(.words(ShortcutKeys.Words(msgid: "Mouse wheel", prefix: OrcaKeyboardShortcuts.alt))) == "⌥+Mouse wheel")
        #expect(appleShortcutLabel(.words(ShortcutKeys.Words(msgid: "Mouse wheel", prefix: OrcaKeyboardShortcuts.shift))) == "Shift+Mouse wheel")
    }

    @Test func ctrlTabIsControls() {
        #expect(appleShortcutLabel(.combo(ShortcutKeys.Combo(key: .tab, ctrl: true))) == "⌃+Tab")
    }
}

// Port of :app AndroidKeyboardShortcuts.kt of the Android version: iOS's key
// presses as OrcaSlicer's shortcuts name them, here beside the keyboard
// (KeyboardShortcuts) so the app and the features can map the presses they
// get. UIKit's press (pressesBegan(_:with:) and its kin) tells where the key
// lies (UIKeyboardHIDUsage) and what it types with the modifiers held, as
// Android's key event does; SwiftUI's KeyPress (onKeyPress(phases:action:))
// tells only what the key types as if no modifier applied.
//
// Ctrl is ⌘ or Control: OrcaSlicer's wxMOD_CONTROL is ⌘ on Apple's keyboards
// (CmdDown() on a Mac), and Control counts too, for a PC keyboard and for
// Ctrl+Tab, as iPadOS keeps ⌘Tab for itself.
//
// iOS: systemShortcutGroups(), Android's list of the app's shortcuts (Meta+/),
// comes with the app's key commands, which iPadOS lists while ⌘ is held.
//
// The model's KeyPress shares its name with SwiftUI's, so this file writes
// CoreModel.KeyPress and SwiftUI.KeyPress.

import CoreModel
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

#if canImport(UIKit)
extension UIPress {
    /// The key of a UIKit press as OrcaSlicer's shortcuts name it, or null for
    /// one they do not use (KeyEvent.toKeyPress()): a press that began goes
    /// down, one that ended goes up, any other phase is none.
    @MainActor
    public func toKeyPress() -> CoreModel.KeyPress? {
        let down: Bool
        switch phase {
        case .began: down = true
        case .ended: down = false
        default: return nil
        }
        return key?.toKeyPress(down: down)
    }
}

extension UIKey {
    /// The key as OrcaSlicer's shortcuts name it, going [down] or up, or null
    /// for one they do not use. The keys that type are read as the keyboard's
    /// layout types them, so '?' and '+' are found wherever they lie, and a
    /// letter where its layout puts it; a key that types no Latin letter, such
    /// as on a Cyrillic layout, goes by the key's own letter, as Ctrl+S does.
    ///
    /// iOS: a UIKit press tells no count of repeats, so its [repeat] stays 0.
    public func toKeyPress(down: Bool) -> CoreModel.KeyPress? {
        guard let key = shortcutKey() else { return nil }
        return CoreModel.KeyPress(key: key, down: down, ctrl: isCtrlPressed, shift: modifierFlags.contains(.shift), alt: modifierFlags.contains(.alternate))
    }

    /// ⌘ or Control.
    private var isCtrlPressed: Bool { !modifierFlags.isDisjoint(with: [.command, .control]) }

    private func shortcutKey() -> ShortcutKey? {
        if let key = namedKeys[keyCode] { return key }
        // iOS knows no Num Lock: the keypad's digits are digits.
        if let digit = hidDigit(keyCode, one: .keypad1, zero: .keypad0) { return .ofDigit(digit) }
        // The character the key types with Shift alone, as Ctrl and Alt change what a layout gives:
        // with ⌘, Control or Option held, what it types ignoring every modifier, Shift too.
        let typed = singleScalar(modifierFlags.isDisjoint(with: [.command, .control, .alternate]) ? characters : charactersIgnoringModifiers)
        if let key = typedKey(typed) { return key }
        // A digit key typing something else (Shift+1 is '!') is no digit; with Ctrl it is.
        if let digit = hidDigit(keyCode, one: .keyboard1, zero: .keyboard0), isCtrlPressed { return .ofDigit(digit) }
        let letters = UIKeyboardHIDUsage.keyboardA.rawValue...UIKeyboardHIDUsage.keyboardZ.rawValue
        if letters.contains(keyCode.rawValue) && (typed == nil || typed!.value > 0x7F) {
            return ShortcutKey.allCases[keyCode.rawValue - UIKeyboardHIDUsage.keyboardA.rawValue]
        }
        return nil
    }
}

/// The digit of a key from [one] to [zero], HID's order of the digits: 1 to 9, then 0.
private func hidDigit(_ usage: UIKeyboardHIDUsage, one: UIKeyboardHIDUsage, zero: UIKeyboardHIDUsage) -> Int? {
    guard (one.rawValue...zero.rawValue).contains(usage.rawValue) else { return nil }
    return (usage.rawValue - one.rawValue + 1) % 10
}

private let namedKeys: LinkedHashMap<UIKeyboardHIDUsage, ShortcutKey> = [
    .keyboardTab: .tab,
    .keyboardDeleteForward: .delete,
    .keyboardDeleteOrBackspace: .backspace,
    .keyboardEscape: .escape,
    .keyboardUpArrow: .up,
    .keyboardDownArrow: .down,
    .keyboardLeftArrow: .left,
    .keyboardRightArrow: .right,
    .keyboardHome: .home,
    .keyboardEnd: .end,
    .keyboardPageUp: .pageUp,
    .keyboardPageDown: .pageDown,
    .keypadPlus: .plus,
    .keypadHyphen: .minus,
]
#endif

extension SwiftUI.KeyPress {
    /// The key of a SwiftUI key press as OrcaSlicer's shortcuts name it, or
    /// null for one they do not use, as toKeyPress() of a UIKit press names it.
    ///
    /// iOS: SwiftUI tells what the key types as if no modifier applied, Shift
    /// too, and not where the key lies. So a letter is known with Shift, but
    /// what another key types with Shift is not ('?' and '+' are Shift's on
    /// most layouts): that key is none, as is a key that types no Latin
    /// letter, ⌘S on a Cyrillic layout among them. A repeat counts 1: SwiftUI
    /// tells that a held key repeated, not how many times. A UIKit press
    /// names them all.
    public func toKeyPress() -> CoreModel.KeyPress? {
        let down: Bool
        var repeats = 0
        switch phase {
        case .down: down = true
        case .repeat:
            down = true
            repeats = 1
        case .up: down = false
        default: return nil
        }
        guard let key = shortcutKey() else { return nil }
        return CoreModel.KeyPress(
            key: key,
            down: down,
            ctrl: !modifiers.isDisjoint(with: [.command, .control]),
            shift: modifiers.contains(.shift),
            alt: modifiers.contains(.option),
            repeat: repeats
        )
    }

    private func shortcutKey() -> ShortcutKey? {
        if let key = namedKeyEquivalents[key.character] { return key }
        guard let key = typedKey(singleScalar(characters)) else { return nil }
        // The character the key types with Shift alone, as Ctrl and Alt change what a layout gives:
        // with Shift alone held, SwiftUI's is the one the key types without it, the same only for a letter.
        let shiftAlone = modifiers.contains(.shift) && modifiers.isDisjoint(with: [.command, .control, .option])
        return shiftAlone && !key.letter ? nil : key
    }
}

private let namedKeyEquivalents: LinkedHashMap<Character, ShortcutKey> = [
    KeyEquivalent.tab.character: .tab,
    KeyEquivalent.deleteForward.character: .delete,
    KeyEquivalent.delete.character: .backspace,
    KeyEquivalent.escape.character: .escape,
    KeyEquivalent.upArrow.character: .up,
    KeyEquivalent.downArrow.character: .down,
    KeyEquivalent.leftArrow.character: .left,
    KeyEquivalent.rightArrow.character: .right,
    KeyEquivalent.home.character: .home,
    KeyEquivalent.end.character: .end,
    KeyEquivalent.pageUp.character: .pageUp,
    KeyEquivalent.pageDown.character: .pageDown,
]

/// The key a typed character is: '?', '+', '-', a digit or a Latin letter.
private func typedKey(_ typed: Unicode.Scalar?) -> ShortcutKey? {
    guard let typed else { return nil }
    switch typed {
    case "?": return .questionMark
    case "+": return .plus
    case "-": return .minus
    case "0"..."9": return .ofDigit(Int(typed.value - ("0" as Unicode.Scalar).value))
    case "a"..."z": return ShortcutKey.allCases[Int(typed.value - ("a" as Unicode.Scalar).value)]
    case "A"..."Z": return ShortcutKey.allCases[Int(typed.value - ("A" as Unicode.Scalar).value)]
    default: return nil
    }
}

/// The one character a key types, as Android's getUnicodeChar() gives it; null for none or several.
private func singleScalar(_ characters: String) -> Unicode.Scalar? {
    characters.unicodeScalars.count == 1 ? characters.unicodeScalars.first : nil
}

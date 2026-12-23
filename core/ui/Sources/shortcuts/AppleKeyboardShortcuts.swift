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
// gives the app's main menu its key commands, which iPadOS lists while ⌘ is
// held; the app performs a command chosen from the list as the press of its keys.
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
    .keyboardSpacebar: .space,
    .keypadPlus: .plus,
    .keypadHyphen: .minus,
]

/// KBShortcutsDialog's pages for iPadOS's list of the app's shortcuts (the
/// list a held ⌘ shows, Android's Meta+/): the rows a key combination names,
/// in OrcaSlicer's words through [catalog]; the mouse's rows and the keys
/// named in words stay in the app's own list.
///
/// iOS: a menu of each page for the app's main menu (buildMenu(with:)), whose
/// key commands perform [action]; the command's shortcutPress is the press its
/// keys make. iPadOS lists a key combination once, so a row whose keys
/// [besides] (the main menu built so far) or an earlier page has is left out,
/// and a page left without rows. Ctrl is ⌘, as OrcaSlicer's Ctrl is on a
/// Mac, but for Ctrl+Tab, which is Control's: iPadOS keeps ⌘Tab.
@MainActor
public func systemShortcutGroups(_ catalog: OrcaCatalog, action: Selector, besides: UIMenu? = nil) -> [UIMenu] {
    var listed = Set(keyCommands(of: besides).map { KeyCombination($0.input ?? "", $0.modifierFlags) })
    return OrcaKeyboardShortcuts.groups.enumerated().compactMap { index, group in
        let items = group.rows.compactMap { row -> UIKeyCommand? in
            guard case .combo(let combo) = row.keys, let input = keyInput(of: combo.key) else { return nil }
            let modifiers = modifierFlags(of: combo)
            guard listed.insert(KeyCombination(input, modifiers)).inserted else { return nil }
            return UIKeyCommand(
                title: catalog.translate(row.description),
                action: action,
                input: input,
                modifierFlags: modifiers,
                propertyList: shortcutPropertyList(of: combo)
            )
        }
        if items.isEmpty { return nil }
        return UIMenu(title: catalog.translate(group.title), identifier: UIMenu.Identifier("app.orcinus.shortcuts.\(index)"), children: items)
    }
}

/// keyCodeOf(): the input of a key command for [key].
@MainActor
private func keyInput(of key: ShortcutKey) -> String? {
    if key.letter { return String(UnicodeScalar(UInt8(ascii: "a") + UInt8(key.ordinal))) }
    if let digit = key.digit { return String(digit) }
    switch key {
    case .tab: return "\t"
    case .delete: return UIKeyCommand.inputDelete
    case .backspace: return "\u{8}"
    case .escape: return UIKeyCommand.inputEscape
    case .up: return UIKeyCommand.inputUpArrow
    case .down: return UIKeyCommand.inputDownArrow
    case .left: return UIKeyCommand.inputLeftArrow
    case .right: return UIKeyCommand.inputRightArrow
    case .home: return UIKeyCommand.inputHome
    case .end: return UIKeyCommand.inputEnd
    case .pageUp: return UIKeyCommand.inputPageUp
    case .pageDown: return UIKeyCommand.inputPageDown
    case .plus: return "+"
    case .minus: return "-"
    case .questionMark: return "?"
    case .space: return " "
    default: return nil
    }
}

/// The modifiers of a row's keys: Ctrl is ⌘, but Control with Tab.
private func modifierFlags(of combo: ShortcutKeys.Combo) -> UIKeyModifierFlags {
    var modifiers: UIKeyModifierFlags = []
    if combo.ctrl { modifiers.insert(combo.key == .tab ? .control : .command) }
    if combo.shift { modifiers.insert(.shift) }
    if combo.alt { modifiers.insert(.alternate) }
    return modifiers
}

/// What a key command of the list keeps of its row's keys, which shortcutPress reads.
private func shortcutPropertyList(of combo: ShortcutKeys.Combo) -> [String: Any] {
    [shortcutKeyEntry: combo.key.ordinal, "ctrl": combo.ctrl, "shift": combo.shift, "alt": combo.alt]
}

private let shortcutKeyEntry = "shortcutKey"

extension UICommand {
    /// The press a key command of systemShortcutGroups() stands for, going
    /// down, as the row's keys make it; null for any other command.
    public var shortcutPress: CoreModel.KeyPress? {
        guard let entries = propertyList as? [String: Any], let ordinal = entries[shortcutKeyEntry] as? Int,
              ShortcutKey.allCases.indices.contains(ordinal) else { return nil }
        return CoreModel.KeyPress(
            key: ShortcutKey.allCases[ordinal],
            ctrl: entries["ctrl"] as? Bool ?? false,
            shift: entries["shift"] as? Bool ?? false,
            alt: entries["alt"] as? Bool ?? false
        )
    }
}

/// A key combination as iPadOS's list tells them apart: its input, in either
/// case, and its modifier keys.
private struct KeyCombination: Hashable {
    let input: String
    let modifiers: Int

    init(_ input: String, _ modifiers: UIKeyModifierFlags) {
        self.input = input.lowercased()
        self.modifiers = modifiers.intersection([.command, .control, .alternate, .shift]).rawValue
    }
}

/// The key commands of [menu] and of the menus in it.
@MainActor
private func keyCommands(of menu: UIMenu?) -> [UIKeyCommand] {
    guard let menu else { return [] }
    return menu.children.flatMap { child -> [UIKeyCommand] in
        if let submenu = child as? UIMenu { return keyCommands(of: submenu) }
        if let command = child as? UIKeyCommand { return [command] }
        return []
    }
}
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
    KeyEquivalent.space.character: .space,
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

/// The keys of a row of KBShortcutsDialog as OrcaSlicer writes them on a Mac,
/// whose shortkey_ctrl_prefix() is "⌘+" and shortkey_alt_prefix() "⌥+", where
/// the Android version writes them as off a Mac (OrcaKeyboardShortcuts.label()):
/// the keyboards of an iPad are Apple's, and ⌘ is the app's Ctrl. Ctrl+Tab is
/// Control's, "⌃+Tab", as iPadOS keeps ⌘Tab for itself.
public func appleShortcutLabel(_ keys: ShortcutKeys) -> String {
    switch keys {
    case .words(let words):
        let prefix = switch words.prefix {
        case OrcaKeyboardShortcuts.ctrl: appleCommandPrefix
        case OrcaKeyboardShortcuts.alt: appleOptionPrefix
        default: words.prefix
        }
        return prefix + words.msgid
    case .combo(let combo):
        var label = ""
        if combo.ctrl { label += combo.key == .tab ? appleControlPrefix : appleCommandPrefix }
        if combo.alt { label += appleOptionPrefix }
        if combo.shift { label += OrcaKeyboardShortcuts.shift }
        label += OrcaKeyboardShortcuts.keyName(combo.key)
        return label
    }
}

private let appleCommandPrefix = "\u{2318}+"
private let appleOptionPrefix = "\u{2325}+"
private let appleControlPrefix = "\u{2303}+"

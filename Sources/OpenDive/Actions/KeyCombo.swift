import Carbon.HIToolbox
import CoreGraphics

/// A shortcut such as "cmd+shift+4". Key codes assume a US keyboard layout.
struct KeyCombo: Equatable {
    let keyCode: CGKeyCode
    let flags: CGEventFlags
    /// Canonical spelling with modifiers in a fixed order, used to compare shortcuts.
    let name: String

    var isReturn: Bool { keyCode == CGKeyCode(kVK_Return) || keyCode == CGKeyCode(kVK_ANSI_KeypadEnter) }

    /// Moves around without activating or changing anything, whatever the model says it is for.
    var onlyNavigates: Bool { Self.navigationKeys.contains(Int(keyCode)) }

    private static let navigationKeys: Set<Int> = [
        kVK_UpArrow, kVK_DownArrow, kVK_LeftArrow, kVK_RightArrow, kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown,
        kVK_Tab, kVK_Escape,
    ]

    private static let modifiers: [Modifier] = [
        ("cmd", ["cmd", "command", "meta"], .maskCommand),
        ("ctrl", ["ctrl", "control"], .maskControl),
        ("option", ["option", "opt", "alt"], .maskAlternate),
        ("shift", ["shift"], .maskShift),
    ]

    init(_ text: String) throws {
        // "cmd++" means cmd and the plus key, which is typed as shift and equals.
        let compact = text.lowercased().replacingOccurrences(of: " ", with: "")
        let normalized = compact == "+" ? "shift+=" : compact.replacingOccurrences(of: "++", with: "+shift+=")
        var parts = normalized.split(separator: "+").map(String.init)
        let spokenKey = parts.popLast() ?? ""
        var key = Self.keyAliases[spokenKey] ?? spokenKey
        if key.count == 1, let base = Self.shiftedSymbols[Character(key)] {
            key = base
            parts.append("shift")
        }
        guard let code = Self.keyCodes[key] else { throw OpenDiveError("Unknown key: \(text)") }
        let used = try Self.modifiers(in: parts)
        keyCode = CGKeyCode(code)
        flags = Self.flags(of: used)
        name = (used.map(\.name) + [key]).joined(separator: "+")
    }

    /// Flags for modifiers held during a click, such as "cmd+shift". Empty text means none.
    static func modifierFlags(_ text: String) throws -> CGEventFlags {
        flags(of: try modifiers(in: text.lowercased().split { "+ ,".contains($0) }.map(String.init)))
    }

    /// The key that types a character on a US keyboard, or nil if it has none.
    static func key(for character: Character) -> (code: CGKeyCode, flags: CGEventFlags)? {
        let name = character == " " ? "space" : character == "\t" ? "tab" : character.lowercased()
        if let code = keyCodes[name] { return (CGKeyCode(code), character.isUppercase ? .maskShift : []) }
        if let base = shiftedSymbols[character], let code = keyCodes[base] { return (CGKeyCode(code), .maskShift) }
        return nil
    }

    private static let shiftedSymbols: [Character: String] = Dictionary(uniqueKeysWithValues: zip(
        "!@#$%^&*()_+{}|:\"<>?~", "1234567890-=[]\\;',./`".map(String.init)))

    private typealias Modifier = (name: String, aliases: Set<String>, flag: CGEventFlags)

    private static func modifiers(in names: [String]) throws -> [Modifier] {
        if let unknown = names.first(where: { name in !modifiers.contains { $0.aliases.contains(name) } }) {
            throw OpenDiveError("Unknown modifier: \(unknown)")
        }
        return modifiers.filter { !$0.aliases.isDisjoint(with: names) }
    }

    private static func flags(of modifiers: [Modifier]) -> CGEventFlags {
        modifiers.reduce(into: CGEventFlags()) { $0.insert($1.flag) }
    }

    private static let keyAliases = [
        "enter": "return", "esc": "escape", "backspace": "delete", "arrowup": "up", "arrowdown": "down",
        "arrowleft": "left", "arrowright": "right", "spacebar": "space",
    ]

    private static let keyCodes: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F,
        "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L,
        "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R,
        "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X,
        "y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
        "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket,
        ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period,
        "/": kVK_ANSI_Slash, "\\": kVK_ANSI_Backslash, "`": kVK_ANSI_Grave,
        "return": kVK_Return, "tab": kVK_Tab, "space": kVK_Space, "delete": kVK_Delete,
        "forwarddelete": kVK_ForwardDelete, "escape": kVK_Escape, "up": kVK_UpArrow, "down": kVK_DownArrow,
        "left": kVK_LeftArrow, "right": kVK_RightArrow, "home": kVK_Home, "end": kVK_End,
        "pageup": kVK_PageUp, "pagedown": kVK_PageDown,
        "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4, "f5": kVK_F5, "f6": kVK_F6,
        "f7": kVK_F7, "f8": kVK_F8, "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12,
    ]
}

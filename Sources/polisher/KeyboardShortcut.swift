import Carbon
import Foundation

struct KeyboardShortcut: Hashable, Sendable {
    let keyCode: UInt32
    let carbonModifiers: UInt32
    let displayString: String
}

extension KeyboardShortcut: Decodable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let stringValue = try container.decode(String.self)

        do {
            self = try KeyboardShortcutParser.parse(stringValue)
        } catch {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: error.localizedDescription
            )
        }
    }
}

enum KeyboardShortcutParser {
    static func parse(_ rawValue: String) throws -> KeyboardShortcut {
        let normalized = rawValue
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        guard let keyToken = normalized.last, normalized.count >= 2 else {
            throw ConfigError.invalid("Shortcut '\(rawValue)' must include modifiers and a key, for example 'option+e'.")
        }

        var modifiers: UInt32 = 0
        for token in normalized.dropLast() {
            switch token {
            case "cmd", "command":
                modifiers |= UInt32(cmdKey)
            case "option", "opt", "alt":
                modifiers |= UInt32(optionKey)
            case "shift":
                modifiers |= UInt32(shiftKey)
            case "control", "ctrl":
                modifiers |= UInt32(controlKey)
            default:
                throw ConfigError.invalid("Unsupported modifier '\(token)' in shortcut '\(rawValue)'.")
            }
        }

        guard let keyCode = keyCodeMap[keyToken] else {
            throw ConfigError.invalid("Unsupported key '\(keyToken)' in shortcut '\(rawValue)'.")
        }

        return KeyboardShortcut(
            keyCode: keyCode,
            carbonModifiers: modifiers,
            displayString: normalized.joined(separator: "+")
        )
    }

    private static let keyCodeMap: [String: UInt32] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
        "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28,
        "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38,
        "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47,
        "`": 50, "return": 36, "enter": 36, "space": 49, "escape": 53, "esc": 53
    ]
}

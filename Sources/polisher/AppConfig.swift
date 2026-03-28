import ApplicationServices
import Foundation

struct AppConfig: Decodable, Sendable {
    let model: String
    let promptTemplate: String
    let selectionShortcut: KeyboardShortcut
    let fullTextShortcut: KeyboardShortcut
    let requestTimeoutSeconds: TimeInterval
    let launchAtLogin: Bool

    enum CodingKeys: String, CodingKey {
        case model
        case promptTemplate = "prompt_template"
        case selectionShortcut = "selection_shortcut"
        case fullTextShortcut = "full_text_shortcut"
        case requestTimeoutSeconds = "request_timeout_seconds"
        case launchAtLogin = "launch_at_login"
    }
}

enum ConfigError: LocalizedError {
    case missingFile(URL)
    case invalid(String)

    var errorDescription: String? {
        switch self {
        case .missingFile(let url):
            return "Missing config file at \(url.path(percentEncoded: false))."
        case .invalid(let message):
            return message
        }
    }
}

enum ReplacementMode: String, Sendable {
    case selection
    case fullText
}

struct TextTarget: @unchecked Sendable {
    let element: AXUIElement
    let originalText: String
    let selectedRange: CFRange
    let mode: ReplacementMode
    let applicationProcessID: pid_t
}

struct PolishResult {
    let originalText: String
    let polishedText: String
    let target: TextTarget
}

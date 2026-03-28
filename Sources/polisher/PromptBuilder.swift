import Foundation

enum PromptBuilder {
    static func instructions(from template: String) -> String {
        template.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sanitizedOutput(_ text: String, originalText: String? = nil) -> String {
        var sanitized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        sanitized = sanitized.replacingOccurrences(of: "—", with: "-")

        if let originalText,
           !originalText.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("."),
           sanitized.hasSuffix(".")
        {
            sanitized.removeLast()
        }

        return sanitized
    }
}

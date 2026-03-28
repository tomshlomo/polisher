import Foundation

enum ConfigLoader {
    static let defaultConfigURL: URL = {
        let homeDirectory = FileManager.default.homeDirectoryForCurrentUser
        return homeDirectory
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("polisher", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }()

    static func load(from url: URL = defaultConfigURL) throws -> AppConfig {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            throw ConfigError.missingFile(url)
        }

        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        let config = try decoder.decode(AppConfig.self, from: data)
        try validate(config)
        return config
    }

    static func exampleConfigJSON() -> String {
        """
        {
          "model": "gpt-5-mini",
          "prompt_template": "Polish the English of the following text. Keep the original intent, content, and style. Return only the revised text.",
          "selection_shortcut": "option+e",
          "full_text_shortcut": "option+r",
          "request_timeout_seconds": 20,
          "launch_at_login": false
        }
        """
    }

    private static func validate(_ config: AppConfig) throws {
        guard !config.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ConfigError.invalid("Config field 'model' must not be empty.")
        }

        guard !config.promptTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ConfigError.invalid("Config field 'prompt_template' must not be empty.")
        }

        guard config.requestTimeoutSeconds > 0 else {
            throw ConfigError.invalid("Config field 'request_timeout_seconds' must be greater than zero.")
        }

        guard config.selectionShortcut != config.fullTextShortcut else {
            throw ConfigError.invalid("Selection and full-text shortcuts must be different.")
        }
    }
}
